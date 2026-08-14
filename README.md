# Paisa — Minimal Daily Expense Tracker

A deliberately tiny, single-user, offline-first expense tracker.
Log spend in under five seconds. Plan next week's salary. Get told **before** you overspend.

> **Working name:** Paisa. Rename freely — it appears only in `docs/`, `package.json`,
> `capacitor.config.ts` and the Android `applicationId`.

---

## What it does (and firmly does not)

| In scope (v1.0) | Out of scope (v1.0) |
| --- | --- |
| Log a daily expense in ≤3 taps | Bank / UPI / card auto-import |
| History with edit, delete, search, filters | Receipt photo OCR |
| Weekly salary plan + envelope allocation | Multi-user, sharing, households |
| Budget limits with 80% / 100% / breach alerts | Investments, net worth, loans |
| Daily log reminder + weekly plan reminder | Multi-currency conversion |
| Works fully offline, syncs when online | Web dashboards, exports beyond CSV |

The single most important product rule: **every feature must survive the "does this make logging
an expense slower?" test.** If it does, it goes to Settings or gets cut.

---

## Stack

| Layer | Choice | Why |
| --- | --- | --- |
| Backend | Python 3.12 + FastAPI + SQLModel + Alembic | Typed, fast, auto-generated OpenAPI |
| Database | SQLite (WAL) — Postgres-ready via SQLAlchemy | Single user; a file you can back up anywhere |
| Frontend | React 19 + Vite 6 + TypeScript + Tailwind | Fast HMR, tiny bundle, one codebase for web + APK |
| Local store | Dexie (IndexedDB) + outbox queue | True offline-first; the app never blocks on network |
| Mobile | Capacitor 7 (Android first) | Wraps the same Vite build into an APK, native notifications |
| Notifications | `@capacitor/local-notifications` | On-device — no push server, no Firebase |
| CI/CD | GitHub Actions | Tests + signed APK on tag, attached to a GitHub Release |

---

## Documentation map

All planning, design and SDLC artefacts live in [docs/](docs/). Start at
[docs/00-index.md](docs/00-index.md).

| Phase | Folder | Key documents |
| --- | --- | --- |
| Process | [docs/01-sdlc/](docs/01-sdlc/) | SDLC plan, ways of working, Definition of Done |
| Requirements | [docs/02-requirements/](docs/02-requirements/) | Vision/BRD, PRD, user stories, NFRs, traceability |
| Design | [docs/03-design/](docs/03-design/) | Architecture, data model, UX flows, notifications, budget engine, offline sync |
| API | [docs/04-api/](docs/04-api/) | API design guide, endpoint reference, `openapi.yaml` |
| Backend | [docs/05-backend/](docs/05-backend/) | Backend design, project structure, DB & migrations |
| Frontend | [docs/06-frontend/](docs/06-frontend/) | Frontend design, component inventory, design system |
| Mobile | [docs/07-mobile/](docs/07-mobile/) | Capacitor setup, Android build & release |
| DevOps | [docs/08-devops/](docs/08-devops/) | GitHub Actions CI/CD, environments, deployment runbook |
| Quality | [docs/09-quality/](docs/09-quality/) | Test strategy, test cases, security & privacy |
| Delivery | [docs/10-delivery/](docs/10-delivery/) | Roadmap, backlog, risk register |

---

## Repository layout

Three independent repos, following this account's existing convention. `backend/` and
`frontend/` sit inside this folder for convenience but are **gitignored here** — each has
its own git repo and remote.

| Repo | Contents | Visibility |
| --- | --- | --- |
| **`expense-tracker`** (this one) | Docs, API spec, planning, shared compose config | private |
| **`expense-tracker-backend`** | FastAPI + SQLModel + SQLite API | private |
| **`expense-tracker-frontend`** | React + Vite + Capacitor client, Android build | private |

```
expense-tracker/                 ← umbrella repo (this)
├── docs/                        # Every planning + design artefact (read this first)
├── .github/workflows/docs.yml   # spec validation, link check, secret scan
├── scripts/                     # bootstrap, seed, backup helpers
├── .env.example                 # docker-compose config for deployment
├── SECURITY.md                  # carried over from v1 — see note below
└── CHANGELOG.md

backend/                         ← expense-tracker-backend (separate repo)
├── app/
│   ├── api/v1/                  # HTTP routers — thin, no business logic
│   ├── core/                    # config, security, errors, time, ids
│   ├── db/                      # engine + PRAGMAs, session, seed
│   ├── models/                  # SQLModel tables
│   ├── schemas/                 # Pydantic request/response DTOs
│   ├── services/                # business logic (budget engine, plan engine)
│   └── workers/                 # scheduled jobs
├── alembic/                     # migrations
├── tests/fixtures/              # engine_cases.json — SHARED with the frontend
└── .github/workflows/ci.yml

frontend/                        ← expense-tracker-frontend (separate repo)
├── src/
│   ├── app/                     # routing, providers, shell
│   ├── components/              # shared dumb UI
│   ├── features/                # expenses | history | plan | budgets | reminders
│   ├── lib/                     # api client, dexie db, outbox, money/date utils
│   ├── native/                  # Capacitor bridges (notifications, haptics)
│   └── styles/
├── android/                     # generated by `npx cap add android` (committed)
└── .github/workflows/           # ci.yml · android-debug.yml · release.yml
```

### Prior generation (archived)

A v1 of this project exists and is archived read-only. It was Flask + PostgreSQL +
AWS Cognito, with both a Capacitor and a React Native (Expo) client:

`expensetracker-backend` · `expense-tracker-frontend-v1` · `expense-tracker-mobile`

`SECURITY.md` in this repo is a **v1 remediation checklist** listing credentials to rotate
(AWS IAM key, Cognito client secret, Postgres password, Flask secret, EC2 SSH key). Those
leaked into a local working tree, not into the pushed repos — a history scan of both public
v1 repos found no live secrets. Confirm the rotations are done, then the file can go.

---

## Quick start

```bash
# Backend
cd backend
python3.12 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
alembic upgrade head
uvicorn app.main:app --reload --port 8000     # docs at http://localhost:8000/docs

# Frontend (new terminal)
cd frontend
npm install
cp .env.example .env
npm run dev                                    # http://localhost:5173

# Android APK (local)
npm run build && npx cap sync android
npx cap open android                           # or: cd android && ./gradlew assembleDebug
```

Full first-run and release procedure:
[docs/08-devops/03-deployment-runbook.md](docs/08-devops/03-deployment-runbook.md).

---

## Build order

Follow [docs/10-delivery/01-roadmap-and-milestones.md](docs/10-delivery/01-roadmap-and-milestones.md).
Six milestones, each independently shippable:

1. **M0 Walking skeleton** — repo, CI green, `/health` reachable from a debug APK on your phone.
2. **M1 Log + History** — the only two screens that matter. Offline-first from day one.
3. **M2 Weekly plan** — income, envelope allocations, safe-to-spend per day.
4. **M3 Budgets + alerts** — thresholds, the alert dedupe ledger, local notifications.
5. **M4 Reminders + polish** — daily nudge, weekly plan nudge, insights, CSV export, backup.
6. **M5 Release** — signed APK from a tag, install on your own device, use it for a week.

---

## Note on this folder's name

This directory is literally named `Expense tracker ` — with a **trailing space**. Harmless for
docs, but it will bite you in shell scripts and Gradle paths. Before `git init`:

```bash
cd ~/Desktop/OtherStuff && mv "Expense tracker " "expense-tracker"
```
