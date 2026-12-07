# Paisa — Minimal Daily Expense Tracker

Architecture, OpenAPI 3.1.0 contract, and SDLC engineering blueprint for an offline-first daily expense tracker with weekly salary envelopes and proactive budget alerts.

[![Docs](https://github.com/123yogin/expense-tracker/actions/workflows/docs.yml/badge.svg)](https://github.com/123yogin/expense-tracker/actions/workflows/docs.yml)

---

## What This Repository Is

This umbrella repository (`123yogin/expense-tracker`) is the single source of truth for **Paisa**'s product specification, system architecture, API contract, and delivery plan. As noted in [CHANGELOG.md](CHANGELOG.md), runtime application code lives in separate sub-repositories (`backend/` and `frontend/`, gitignored here) and begins at Milestone `M0`.

---

## Features

### Engineered in This Repository

- **Machine-readable API contract** ([docs/04-api/openapi.yaml](docs/04-api/openapi.yaml)): OpenAPI `3.1.0` specification defining 26 paths and 47 schemas across health, JWT auth, expenses, categories, plans, budgets, reminders, weekly insights, settings, offline sync, and backup/restore. Uses integer minor units (`*_minor`) for money and `Idempotency-Key` headers for safe retries.
- **Automated CI validation** ([.github/workflows/docs.yml](.github/workflows/docs.yml)): Runs on pull requests and pushes to `main` to parse `openapi.yaml`, verify all `$ref` pointers resolve, validate every relative Markdown link across [docs/](docs/) and `README.md`, and run a full-history `gitleaks` secret scan ([.gitleaks.toml](.gitleaks.toml)).
- **Complete SDLC & architecture documentation** ([docs/00-index.md](docs/00-index.md)): 34 Markdown documents covering product requirements (`F1`–`F10`), user stories, C4 architecture and 13 Architecture Decision Records (`ADR-001`–`ADR-013`), relational data model, backend/frontend/mobile design, CI/CD & deployment runbooks, test strategy, threat model, and a six-milestone roadmap (`M0`–`M5`).
- **Bootstrap & environment tooling** ([scripts/bootstrap.sh](scripts/bootstrap.sh), [.env.example](.env.example)): Environment template for the v2 stack and an idempotent local setup script that provisions a Python 3.12 virtualenv, generates `PAISA_JWT_SECRET`, runs Alembic migrations, installs frontend packages, and generates the typed API client from `openapi.yaml` once `backend/` and `frontend/` are present.
- **Repository governance** ([.github/pull_request_template.md](.github/pull_request_template.md), [.github/ISSUE_TEMPLATE/](.github/ISSUE_TEMPLATE/)): PR and issue templates enforcing acceptance-criteria test mapping, offline write checks, OpenAPI parity, and root-cause analysis.

### Specified Product Scope (`v1.0`)

Documented in [docs/02-requirements/02-prd.md](docs/02-requirements/02-prd.md) and [docs/03-design/01-system-architecture.md](docs/03-design/01-system-architecture.md):

- **Fast expense logging**: Opens directly to a custom numeric keypad with category chips ordered by recent usage frequency and last-used payment method pre-selected.
- **Offline-first persistence & sync**: Client-side IndexedDB (Dexie) local store paired with an outbox queue, cursor-based sync (`/sync/push`, `/sync/pull`), and soft-delete recovery.
- **Weekly salary envelope planning**: Period plans dividing expected income into per-category envelopes with rollover and daily safe-to-spend calculations.
- **Proactive budget alerts**: Standing per-category and overall budgets with 80%, 100%, and breach threshold notifications deduplicated across client and server.
- **Data ownership**: Weekly summary insights, CSV export, and full JSON backup/restore.

---

## Tech Stack

### Active in This Repository

| Area | Tooling | Source |
| --- | --- | --- |
| API Specification | OpenAPI `3.1.0` | [docs/04-api/openapi.yaml](docs/04-api/openapi.yaml) |
| CI Validation | GitHub Actions, Python `3.12`, `pyyaml` | [.github/workflows/docs.yml](.github/workflows/docs.yml) |
| Secret Scanning | `gitleaks` `8.24.3` | [.gitleaks.toml](.gitleaks.toml) |
| Local Bootstrap | Bash, `openssl` | [scripts/bootstrap.sh](scripts/bootstrap.sh) |

### Target Application Stack (Sub-Repositories)

No `package.json`, `requirements.txt`, or `Dockerfile` exists in this umbrella repo yet; the target stack is specified in [docs/05-backend/01-backend-design.md](docs/05-backend/01-backend-design.md), [docs/06-frontend/01-frontend-design.md](docs/06-frontend/01-frontend-design.md), and [docs/07-mobile/01-capacitor-setup.md](docs/07-mobile/01-capacitor-setup.md):

- **Backend (`expense-tracker-backend`)**: Python `3.12`, FastAPI, SQLModel over SQLAlchemy `2.0`, Alembic, SQLite (WAL mode), Pydantic `v2`, `pyjwt`, `argon2-cffi`, APScheduler, Uvicorn, `ruff`, `mypy`, `pytest`.
- **Frontend & Android (`expense-tracker-frontend`)**: React `19`, Vite `8`, TypeScript `5.9`, Tailwind CSS `4`, React Router `7`, TanStack Query `5`, Dexie `4`, `zod`, `lucide-react`, Capacitor `8`, Vitest, Playwright.

---

## Architecture

```mermaid
flowchart LR
  Specs["SDLC Docs and OpenAPI 3.1 Spec"] --> CI["GitHub Actions docs.yml"]
  CI --> SpecCheck["Parse Spec and Resolve Refs"]
  CI --> LinkCheck["Verify Markdown Links"]
  CI --> SecretScan["Gitleaks History Scan"]
  Specs --> Bootstrap["scripts/bootstrap.sh"]
  EnvFile[".env.example"] --> Bootstrap
  Bootstrap --> Backend["backend sub-repo: FastAPI and SQLite"]
  Bootstrap --> Frontend["frontend sub-repo: React, Dexie, Capacitor"]
  Frontend -->|Push and Pull Sync| Backend
  Backend -->|API Responses| Frontend
```

---

## Project Structure

```text
expense-tracker/
├── .github/
│   ├── ISSUE_TEMPLATE/          # Bug and story templates
│   ├── workflows/
│   │   └── docs.yml             # OpenAPI, Markdown link, and gitleaks CI checks
│   └── pull_request_template.md
├── docs/
│   ├── 00-index.md              # Documentation sitemap and conventions
│   ├── 01-sdlc/                 # SDLC plan, ways of working, Definition of Done
│   ├── 02-requirements/         # Vision/BRD, PRD, user stories, NFRs, traceability matrix
│   ├── 03-design/               # C4 architecture, ADRs, ERD, UX flows, engines, sync
│   ├── 04-api/                  # API design guide, endpoint reference, openapi.yaml
│   ├── 05-backend/              # Backend layering, module map, SQLite/Alembic workflow
│   ├── 06-frontend/             # State strategy, component inventory, design system
│   ├── 07-mobile/               # Capacitor setup and Android build/release docs
│   ├── 08-devops/               # GitHub Actions design, env matrix, deployment runbook
│   ├── 09-quality/              # Test strategy, test cases, security & privacy
│   └── 10-delivery/             # M0-M5 roadmap, backlog, risk register
├── scripts/
│   └── bootstrap.sh             # Idempotent setup script for sibling sub-repos
├── .env.example                 # Environment variable template
├── .gitleaks.toml               # Secret-scanning rules and doc allowlist
├── .gitignore                   # Ignores .env, keys, DB files, and sibling sub-repos
├── CHANGELOG.md
└── SECURITY.md                  # v1 credential rotation checklist
```

---

## Run Locally

Because `backend/` and `frontend/` are separate repositories excluded in [.gitignore](.gitignore), this umbrella repository holds documentation, the OpenAPI specification, and bootstrap automation.

### 1. Prepare Environment Variables

Copy [.env.example](.env.example) to `.env` and populate values before running any deployment or sub-repo services:

```bash
cp .env.example .env
```

Environment variables defined in [.env.example](.env.example):

| Variable | Example / Placeholder | Notes |
| --- | --- | --- |
| `PAISA_ENVIRONMENT` | `prod` | Runtime environment (`dev`, `test`, or `prod`) |
| `PAISA_DATABASE_URL` | `sqlite:////data/paisa.db` | SQLite database path |
| `PAISA_JWT_SECRET` | `your-jwt-secret-here` | Required; no default (generate 32 random bytes, e.g. `openssl rand -hex 32`) |
| `PAISA_CORS_ORIGINS` | `https://localhost,capacitor://localhost,https://your-domain-here` | Explicit origin allowlist |
| `PAISA_LOG_LEVEL` | `INFO` | Logging verbosity |
| `PAISA_BACKUP_DIR` | `/data/backups` | Backup output directory |
| `PAISA_BACKUP_RETENTION_DAYS` | `14` | Retention window in days |
| `PAISA_DOMAIN` | `your-domain-here` | Domain for TLS reverse proxy |

### 2. Bootstrap Sibling Sub-Repositories

Once `backend/` and `frontend/` are cloned into the repository root, run the setup script:

```bash
./scripts/bootstrap.sh
```

Then start the services in two terminals (as printed by [scripts/bootstrap.sh](scripts/bootstrap.sh)):

```bash
cd backend && source .venv/bin/activate && uvicorn app.main:app --reload --port 8000
cd frontend && npm run dev
```

---

## Related Repositories

Referenced across this repository's documentation, [.env.example](.env.example), [.gitignore](.gitignore), and [SECURITY.md](SECURITY.md):

- **v2 sub-repositories (separate/private)**: `123yogin/expense-tracker-backend`, `123yogin/expense-tracker-frontend`
- **Archived v1 repositories**: [123yogin/expensetracker-backend](https://github.com/123yogin/expensetracker-backend), `123yogin/expense-tracker-frontend-v1`, [123yogin/expense-tracker-mobile](https://github.com/123yogin/expense-tracker-mobile)
