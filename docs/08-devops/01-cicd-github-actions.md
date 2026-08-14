# CI/CD with GitHub Actions

**Doc ID:** OPS-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Constraint:** C-4 — APK must be built by GitHub Actions, not a laptop

---

## 0. Repository split

**`DECISION`: three independent repos**, matching this account's existing convention
(`X-backend` / `X-frontend` pairs with an umbrella). Workflows are therefore split per repo
rather than sharing one root `.github/`.

| Repo | Workflows | Runs on |
| --- | --- | --- |
| `expense-tracker` (umbrella) | `docs.yml` | Spec validation, link check, secret scan |
| `expense-tracker-backend` | `ci.yml` | Lint, types, layering, migrations, tests, contract, audit |
| `expense-tracker-frontend` | `ci.yml`, `android-debug.yml`, `release.yml` | Build, tests, E2E, APK |

**Consequence to be aware of:** the API contract check now spans two repos. `openapi.yaml`
lives in the umbrella; the backend and frontend CI both clone it shallowly and diff against
it. That is the cost of the split — a monorepo would have made it a local file read. It is
accepted because the split matches how this account already organises every other project,
and a stale spec still fails CI in both consumers.

> If the umbrella repo is private, the sub-repo CI needs a `DOCS_REPO_TOKEN` secret (a
> fine-grained PAT with read access to `expense-tracker`). The default `GITHUB_TOKEN`
> cannot read a different private repo. The workflows fall back to it automatically, so
> public umbrella → no secret needed.

---

## 1. Workflow overview

| Workflow | Repo | Trigger | Purpose |
| --- | --- | --- | --- |
| `docs.yml` | umbrella | PR, push to `main` | `openapi.yaml` parses + all `$ref`s resolve; relative links resolve; gitleaks |
| `ci.yml` | backend | PR, push to `main` | Lint, typecheck, import layering, migrations up/down, tests, coverage gates, contract, `pip-audit` |
| `ci.yml` | frontend | PR, push to `main` | Client-drift check, lint, typecheck, unit, build, size-limit, E2E, `npm audit` |
| `android-debug.yml` | frontend | Push to `main`, manual | Debug APK as an artifact |
| `release.yml` | frontend | Tag `v*.*.*` | Signed APK → GitHub Release |

**Why the release APK is only ever built by CI:** a laptop-built artifact depends on locally
installed SDK versions, an uncommitted `keystore.properties`, and whatever was in `dist/` at the
time. CI builds from a clean checkout at a known tag every time. If it only builds on your machine,
it does not really build.

---

## 2. `ci.yml`

```yaml
name: CI

on:
  pull_request:
  push:
    branches: [main]

concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: true

jobs:
  backend:
    runs-on: ubuntu-latest
    defaults:
      run: { working-directory: backend }
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: '3.12'
          cache: pip
          cache-dependency-path: backend/requirements*.txt

      - run: pip install -r requirements.txt -r requirements-dev.txt

      - name: Lint
        run: ruff check . && ruff format --check .

      - name: Typecheck
        run: mypy app

      - name: Import layering
        run: lint-imports          # services must never import from api

      - name: Migrations apply cleanly from scratch
        run: alembic upgrade head
        env:
          PAISA_DATABASE_URL: sqlite:///./ci.db
          PAISA_JWT_SECRET: ${{ secrets.CI_JWT_SECRET || 'ci-only-secret-value-32-chars-min!' }}

      - name: Migrations are reversible
        run: alembic downgrade base && alembic upgrade head
        env:
          PAISA_DATABASE_URL: sqlite:///./ci.db
          PAISA_JWT_SECRET: 'ci-only-secret-value-32-chars-min!'

      - name: Tests
        run: pytest --cov=app --cov-report=xml --cov-fail-under=70
        env:
          PAISA_JWT_SECRET: 'ci-only-secret-value-32-chars-min!'

      - name: Services coverage gate
        run: |
          coverage report --include="app/services/*" --fail-under=85

  frontend:
    runs-on: ubuntu-latest
    defaults:
      run: { working-directory: frontend }
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: '22'
          cache: npm
          cache-dependency-path: frontend/package-lock.json

      - run: npm ci

      - name: Generated API client is up to date
        run: |
          npm run gen:api
          git diff --exit-code src/lib/api/schema.ts \
            || (echo "::error::openapi.yaml changed but the client was not regenerated. Run npm run gen:api." && exit 1)

      - run: npm run lint
      - run: npx tsc --noEmit
      - run: npm run test -- --coverage
      - run: npm run build

      - name: Bundle size gate
        run: npx size-limit          # NFR-008: index chunk <= 200 KB gz

      - uses: actions/upload-artifact@v4
        with:
          name: web-dist
          path: frontend/dist
          retention-days: 7

  contract:
    runs-on: ubuntu-latest
    needs: [backend]
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with: { python-version: '3.12', cache: pip }
      - run: pip install -r backend/requirements.txt -r backend/requirements-dev.txt
      - name: OpenAPI spec matches the implementation
        working-directory: backend
        run: pytest tests/contract -q
        env:
          PAISA_JWT_SECRET: 'ci-only-secret-value-32-chars-min!'

  e2e:
    runs-on: ubuntu-latest
    needs: [frontend, backend]
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: '22', cache: npm, cache-dependency-path: frontend/package-lock.json }
      - uses: actions/setup-python@v5
        with: { python-version: '3.12', cache: pip }

      - run: pip install -r backend/requirements.txt
      - name: Start backend
        run: |
          cd backend
          alembic upgrade head
          uvicorn app.main:app --port 8000 &
          npx wait-on http://localhost:8000/api/v1/health --timeout 60000
        env:
          PAISA_DATABASE_URL: sqlite:///./e2e.db
          PAISA_JWT_SECRET: 'ci-only-secret-value-32-chars-min!'

      - working-directory: frontend
        run: |
          npm ci
          npx playwright install --with-deps chromium
          npm run test:e2e

      - uses: actions/upload-artifact@v4
        if: failure()
        with:
          name: playwright-report
          path: frontend/playwright-report
```

**Three jobs worth calling out:**

- **"Migrations are reversible"** runs `downgrade base` then `upgrade head`. This catches the
  irreversible migration at the only moment it is cheap to fix (BE-003 §3).
- **"Generated API client is up to date"** fails the PR if `openapi.yaml` changed without
  regenerating the client. Together with the `contract` job, this is what keeps the spec from
  becoming fiction (API guide §1).
- **Import layering** enforces the architecture rule mechanically instead of by memory.

---

## 3. `android-debug.yml`

```yaml
name: Android debug APK

on:
  push:
    branches: [main]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with: { node-version: '22', cache: npm, cache-dependency-path: frontend/package-lock.json }

      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '21'          # AGP 8.x requires JDK 17+; 21 is current LTS

      - uses: android-actions/setup-android@v3

      - uses: gradle/actions/setup-gradle@v4
        with:
          cache-read-only: ${{ github.ref != 'refs/heads/main' }}

      - name: Build web assets
        working-directory: frontend
        run: |
          npm ci
          npm run build

      - name: Capacitor sync
        working-directory: frontend
        run: npx cap sync android

      - name: Assemble debug APK
        working-directory: frontend/android
        run: ./gradlew assembleDebug --no-daemon --stacktrace

      - name: Report APK size
        run: |
          APK=frontend/android/app/build/outputs/apk/debug/app-debug.apk
          SIZE_MB=$(du -m "$APK" | cut -f1)
          echo "### Debug APK: ${SIZE_MB} MB" >> "$GITHUB_STEP_SUMMARY"
          if [ "$SIZE_MB" -gt 15 ]; then
            echo "::warning::APK is ${SIZE_MB} MB, above the 15 MB target (NFR-009)"
          fi

      - uses: actions/upload-artifact@v4
        with:
          name: paisa-debug-${{ github.sha }}
          path: frontend/android/app/build/outputs/apk/debug/app-debug.apk
          retention-days: 14
```

`setup-android@v3` provides the SDK and accepts licences. `gradle/actions/setup-gradle@v4` caches
`~/.gradle` — the difference between a ~7-minute and a ~2-minute build. `cache-read-only` on
non-main branches prevents a PR from polluting the shared cache.

---

## 4. `release.yml`

```yaml
name: Release

on:
  push:
    tags: ['v*.*.*']

permissions:
  contents: write          # required to create the Release

jobs:
  verify-version:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.v.outputs.version }}
    steps:
      - uses: actions/checkout@v4
      - id: v
        run: echo "version=${GITHUB_REF_NAME#v}" >> "$GITHUB_OUTPUT"

      - name: Versions agree across the repo        # US-081
        run: |
          V="${{ steps.v.outputs.version }}"
          PKG=$(node -p "require('./frontend/package.json').version")
          BE=$(grep -oP '(?<=__version__ = ")[^"]+' backend/app/core/version.py)
          echo "tag=$V package.json=$PKG backend=$BE"
          [ "$PKG" = "$V" ] || { echo "::error::package.json is $PKG, expected $V"; exit 1; }
          [ "$BE"  = "$V" ] || { echo "::error::backend version is $BE, expected $V"; exit 1; }

  test:
    uses: ./.github/workflows/ci.yml
    secrets: inherit

  android-release:
    needs: [verify-version, test]
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: '22', cache: npm, cache-dependency-path: frontend/package-lock.json }
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: '21' }
      - uses: android-actions/setup-android@v3
      - uses: gradle/actions/setup-gradle@v4

      - name: Build web assets
        working-directory: frontend
        run: npm ci && npm run build

      - name: Capacitor sync
        working-directory: frontend
        run: npx cap sync android

      - name: Decode keystore
        run: echo "${{ secrets.ANDROID_KEYSTORE_BASE64 }}" | base64 -d > "${RUNNER_TEMP}/release.jks"

      - name: Assemble signed release APK
        working-directory: frontend/android
        env:
          ANDROID_KEYSTORE_PATH:     ${{ runner.temp }}/release.jks
          ANDROID_KEYSTORE_PASSWORD: ${{ secrets.ANDROID_KEYSTORE_PASSWORD }}
          ANDROID_KEY_ALIAS:         ${{ secrets.ANDROID_KEY_ALIAS }}
          ANDROID_KEY_PASSWORD:      ${{ secrets.ANDROID_KEY_PASSWORD }}
          APP_VERSION_NAME:          ${{ needs.verify-version.outputs.version }}
          APP_VERSION_CODE:          ${{ github.run_number }}
        run: ./gradlew assembleRelease --no-daemon --stacktrace

      - name: Verify the signature
        run: |
          APK=frontend/android/app/build/outputs/apk/release/app-release.apk
          BT=$(ls "$ANDROID_HOME/build-tools" | sort -V | tail -1)
          "$ANDROID_HOME/build-tools/$BT/apksigner" verify --print-certs "$APK"
          "$ANDROID_HOME/build-tools/$BT/apksigner" verify --min-sdk-version 29 "$APK"

      - name: Rename APK
        run: |
          mv frontend/android/app/build/outputs/apk/release/app-release.apk \
             "paisa-${{ needs.verify-version.outputs.version }}.apk"

      - name: Remove keystore
        if: always()
        run: rm -f "${RUNNER_TEMP}/release.jks"

      - uses: actions/upload-artifact@v4
        with:
          name: release-apk
          path: paisa-*.apk

  publish:
    needs: [verify-version, android-release]
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with: { fetch-depth: 0 }
      - uses: actions/download-artifact@v4
        with: { name: release-apk }

      - name: Generate release notes
        id: notes
        run: |
          PREV=$(git describe --tags --abbrev=0 "${GITHUB_REF_NAME}^" 2>/dev/null || echo "")
          RANGE=${PREV:+$PREV..}${GITHUB_REF_NAME}
          {
            echo "## What changed"
            echo
            git log --pretty='- %s' --grep='^feat' "$RANGE" | sed 's/^- feat[(:]/- /' || true
            echo
            echo "## Fixes"
            git log --pretty='- %s' --grep='^fix' "$RANGE" | sed 's/^- fix[(:]/- /' || true
            echo
            echo "## Install"
            echo "Download the APK below, open it on your Android device and allow installation from your browser."
            echo
            echo "Requires Android 10 or newer."
          } > notes.md

      - uses: softprops/action-gh-release@v2
        with:
          files: paisa-*.apk
          body_path: notes.md
          draft: false
          prerelease: ${{ contains(github.ref_name, '-rc') }}
```

**The version-consistency gate runs first and cheaply.** Discovering after a nine-minute Android
build that `package.json` still says `0.9.0` is a waste; discovering it in twenty seconds is not.

The full CI suite is re-run via `uses: ./.github/workflows/ci.yml` rather than trusted from the
merge commit — a tag can point at any commit, including one CI never saw.

---

## 5. `security.yml`

```yaml
name: Security

on:
  schedule: [{ cron: '0 6 * * 1' }]      # Mondays 06:00 UTC
  pull_request:
  workflow_dispatch:

jobs:
  secrets:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with: { fetch-depth: 0 }
      - uses: gitleaks/gitleaks-action@v2      # NFR-048
        env: { GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }} }

  python-deps:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with: { python-version: '3.12' }
      - run: pip install pip-audit
      - run: pip-audit -r backend/requirements.txt --strict     # NFR-047

  node-deps:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: '22' }
      - working-directory: frontend
        run: npm ci && npm audit --audit-level=high
```

Weekly rather than daily: a solo project cannot action a finding every morning, and an alert you
routinely ignore is worse than no alert. Monday morning is actionable.

---

## 6. Secrets

| Secret | Used by | Notes |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64` | release | `openssl base64 -A` — single line, no wrapping |
| `ANDROID_KEYSTORE_PASSWORD` | release | |
| `ANDROID_KEY_ALIAS` | release | |
| `ANDROID_KEY_PASSWORD` | release | |
| `CI_JWT_SECRET` | ci (optional) | A literal fallback is used if absent — it is a throwaway |

`GITHUB_TOKEN` is provided automatically; `permissions: contents: write` is scoped to the release
workflow only, and nothing else in the repo gets write access.

**Secrets are unavailable to workflows triggered by a fork PR.** Irrelevant for a private
single-owner repo, but it is why the release workflow is tag-triggered rather than PR-triggered.

---

## 7. Branch protection

```
main
  ├ Require a PR before merging
  ├ Require status checks:  backend · frontend · contract · e2e
  ├ Require branches to be up to date before merging
  ├ Require linear history
  └ No force pushes, no deletions
```

Applied to yourself too. Protection you can bypass is documentation, not a control.

---

## 8. Caching and cost

| Cache | Key | Saves |
| --- | --- | --- |
| pip | `requirements*.txt` hash | ~40 s |
| npm | `package-lock.json` hash | ~50 s |
| Gradle | `gradle/actions/setup-gradle` | ~4–5 min |
| Android SDK | `setup-android` internal | ~1 min |

Approximate runtimes: CI ~4 min · Android debug ~5 min (cached) · Release ~9 min.

Public repo: free. Private repo on the free tier: 2,000 min/month, and this usage sits well inside
it — roughly 40 CI runs plus a handful of releases per month.

---

## 9. Failure playbook

| Failing job | First thing to check |
| --- | --- |
| `backend / Migrations are reversible` | The new revision's `downgrade()`; SQLite needs `batch_alter_table` |
| `frontend / Generated API client is up to date` | Run `npm run gen:api` and commit `schema.ts` |
| `contract` | Implementation drifted from `openapi.yaml` — update the spec, regenerate, re-run |
| `frontend / Bundle size gate` | `npx vite-bundle-visualizer`; usually a barrel import (e.g. `import * as Icons`) |
| `android-release / Decode keystore` | Secret has line breaks — re-encode with `openssl base64 -A` |
| `android-release / assembleRelease` | Read the Gradle stacktrace; often mixed `@capacitor/*` majors |
| `android-release / Verify the signature` | Wrong keystore or wrong password |
| `verify-version` | Bump `package.json` and `version.py` and re-tag |
| `e2e` | Download the `playwright-report` artifact — it has screenshots and traces |

---

## 10. What is deliberately not automated

| Not automated | Why |
| --- | --- |
| Backend deployment | Self-hosted, single instance. A scripted `docker compose pull && up -d` is enough (runbook §4) |
| Play Store publishing | Not publishing to Play in v1.0 (C-5) |
| Device testing | An emulator in CI does not exercise OEM battery optimisation, real notification delivery, or actual haptics — which is where the real defects live |
| Dependency auto-merge | A dependency bump that breaks the WebView surfaces only on a device. Bumps get reviewed |
| Auto-tagging from commits | Releasing should be a decision, not a side effect of a merge |
