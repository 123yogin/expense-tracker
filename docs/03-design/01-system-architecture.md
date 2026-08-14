# System Architecture

**Doc ID:** DES-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

---

## 1. Context (C4 level 1)

```
                    ┌──────────────────────────────┐
                    │           Yogin              │
                    │  (sole user + operator)      │
                    └───────────────┬──────────────┘
                                    │ logs spend, plans week,
                                    │ receives alerts
                                    ▼
        ┌────────────────────────────────────────────────────┐
        │                    PAISA                           │
        │  Android app (Capacitor)  ·  Web app (browser)     │
        │  FastAPI backend          ·  SQLite database       │
        └──────────────┬──────────────────────┬──────────────┘
                       │                      │
                       ▼                      ▼
          ┌────────────────────┐   ┌────────────────────────┐
          │ Android OS         │   │ Filesystem / backup    │
          │ AlarmManager +     │   │ target (local disk or  │
          │ NotificationMgr    │   │ a synced folder)       │
          └────────────────────┘   └────────────────────────┘
```

There are **no third-party systems**. No FCM, no analytics, no bank aggregator, no error
reporting SaaS. That is the privacy posture (NFR-060–063) expressed as an architecture diagram.

---

## 2. Containers (C4 level 2)

```
┌───────────────────────────── Android device ─────────────────────────────┐
│  ┌────────────────────────────────────────────────────────────────────┐  │
│  │  Capacitor WebView  —  React 19 + Vite build                       │  │
│  │                                                                    │  │
│  │  ┌──────────────┐  ┌───────────────┐  ┌────────────────────────┐   │  │
│  │  │  UI layer    │→ │ Domain hooks  │→ │  Local store (Dexie /  │   │  │
│  │  │ features/*   │  │ TanStack Query│  │  IndexedDB)            │   │  │
│  │  └──────────────┘  └───────┬───────┘  └───────────┬────────────┘   │  │
│  │                            │                      │                │  │
│  │                    ┌───────▼──────────┐   ┌───────▼─────────────┐  │  │
│  │                    │ Budget/plan calc │   │  Outbox queue       │  │  │
│  │                    │ (pure TS, mirrors│   │  (pending writes)   │  │  │
│  │                    │  backend rules)  │   └───────┬─────────────┘  │  │
│  │                    └───────┬──────────┘           │                │  │
│  │                            │                      │                │  │
│  │                    ┌───────▼──────────┐   ┌───────▼─────────────┐  │  │
│  │                    │ Native bridge    │   │  API client (fetch) │  │  │
│  │                    │ src/native/*     │   └───────┬─────────────┘  │  │
│  │                    └───────┬──────────┘           │                │  │
│  └────────────────────────────┼──────────────────────┼────────────────┘  │
│                               ▼                      │                   │
│           @capacitor/local-notifications             │                   │
│           @capacitor/preferences (secure)            │                   │
│           @capacitor/app  (lifecycle)                │                   │
└───────────────────────────────────────────────────────┼──────────────────┘
                                                        │ HTTPS / JSON
                                                        ▼
┌──────────────────────────── Server (VPS, NAS or laptop) ──────────────────┐
│  ┌────────────────────────────────────────────────────────────────────┐   │
│  │  FastAPI (uvicorn)                                                 │   │
│  │  api/v1 routers → services (business logic) → repositories → DB    │   │
│  │  + APScheduler worker (retention, revision purge, backup trigger)  │   │
│  └───────────────────────────────┬────────────────────────────────────┘   │
│                                  ▼                                        │
│                    SQLite (WAL mode)  ·  paisa.db                         │
│                    + nightly file backup                                  │
└───────────────────────────────────────────────────────────────────────────┘
```

**The key structural fact:** the client is not a thin view over the server. It has its own
database, its own copy of the budget rules, and it works indefinitely without the backend.
The backend is durable storage plus a cross-device reconciliation point.

---

## 3. Components — backend (C4 level 3)

```
app/
├── main.py                   FastAPI app, lifespan, middleware wiring. No logic.
├── api/v1/
│   ├── router.py             aggregates the routers below
│   ├── expenses.py           HTTP only: parse → call service → serialise
│   ├── categories.py
│   ├── plans.py
│   ├── budgets.py
│   ├── reminders.py
│   ├── insights.py
│   ├── sync.py               batch push/pull, alert reconciliation
│   ├── data.py               export / backup / restore
│   ├── auth.py
│   └── health.py
├── services/                 ← ALL business logic lives here
│   ├── expense_service.py    create/update/delete + idempotency
│   ├── budget_engine.py      period maths, thresholds, alert ledger
│   ├── plan_engine.py        allocations, safe-to-spend, rollover, copy
│   ├── insight_service.py
│   ├── sync_service.py       batch apply, conflict resolution
│   └── data_service.py       export/backup/restore
├── models/                   SQLModel tables — the DB shape
├── schemas/                  Pydantic DTOs — the wire shape (deliberately separate)
├── db/                       engine, session, base, seed
├── core/                     config, security, errors, logging, time
└── workers/                  APScheduler jobs
```

**Dependency rule** (enforced by review and an import-linter check in CI):

```
api  →  services  →  models/db
 │         │
 └────► schemas ◄──┘        core is importable from anywhere; it imports nothing local
```

`services` must never import from `api`. A service must be callable from a script, a test, or a
scheduled job with no HTTP involved. If a service takes a `Request`, it is written wrong.

---

## 4. Components — frontend

```
src/
├── app/            router, providers (query client, theme, auth), shell, error boundary
├── features/
│   ├── expenses/   QuickAdd screen, keypad, category chips, edit sheet
│   ├── history/    list, day groups, filters, search, summary bar
│   ├── plan/       plan editor, envelope cards, safe-to-spend
│   ├── budgets/    budget list, progress bars, budget detail
│   └── reminders/  reminder settings, permission flow
├── components/     shared dumb UI: Button, Sheet, Chip, Money, ProgressBar, Snackbar
├── hooks/          useOnlineStatus, useAppState, useHaptics, useUndoable
├── lib/
│   ├── api/        typed client generated from openapi.yaml
│   ├── db/         Dexie schema, repositories
│   ├── outbox/     queue, sync engine, backoff
│   ├── money.ts    minor-unit maths and formatting — no floats anywhere
│   ├── dates.ts    week boundaries honouring the week-start setting
│   └── budget.ts   client mirror of budget_engine
├── native/         notifications.ts, lifecycle.ts, secureStore.ts, haptics.ts
└── styles/         tokens.css, globals.css
```

**Feature isolation rule:** a feature folder may import from `components/`, `hooks/`, `lib/`,
`native/` — but **never from another feature folder**. Shared behaviour moves down into `lib/`.
This is what keeps the app from becoming a ball of mud once the fifth feature lands.

---

## 5. Key flows

### 5.1 Logging an expense (the critical path)

```
User taps Save
  │
  ├─► 1. Generate UUIDv7 client-side              (id is final from birth)
  ├─► 2. Write to IndexedDB inside a transaction  ← durability point
  ├─► 3. Commit → update UI optimistically        ← ≤150ms budget (NFR-003)
  ├─► 4. Evaluate budgets locally (pure fn)
  │        └─► threshold crossed & not in local ledger?
  │              ├─ app foregrounded → in-app banner
  │              └─ app backgrounded → local notification
  ├─► 5. Enqueue {op: create, entity: expense, id, payload} into outbox
  └─► 6. Sync engine (debounced 2s, or on regained connectivity)
           └─► POST /api/v1/expenses with Idempotency-Key: <id>
                 ├─ 2xx → mark synced, drop from outbox
                 ├─ 4xx (non-retryable) → dead-letter, surface in Settings
                 └─ 5xx / network → backoff, retry (max 5)
```

Steps 1–4 are entirely local. The network is not in the user's critical path at any point.

### 5.2 Budget alert lifecycle

```
expense written ─► budget_engine.evaluate(budget, period)
                     │
                     ├─ compute spent / limit  →  percent
                     ├─ crossed = [t for t in thresholds
                     │              if percent >= t
                     │              and (budget_id, period_key, t) not in ledger]
                     ├─ for each crossed:
                     │     insert ledger row (unique constraint = the dedupe guarantee)
                     │     emit AlertEvent
                     └─ on expense delete/downward edit:
                           delete ledger rows where t > current percent   ← re-arms them
```

The dedupe guarantee is a **database unique constraint**, not application logic. Application
logic can be raced; a unique index cannot.

### 5.3 Sync (pull)

```
client → GET /api/v1/sync/pull?since=<cursor>
server → entities changed after the cursor (incl. tombstones) + new cursor
client → for each entity: if a pending outbox write exists for that id,
         the LOCAL version wins and the server version is discarded
         (the user's device is the authority for their own edits)
```

---

## 6. Architecture Decision Records

> ADRs are append-only. To change a decision, write a new ADR that supersedes the old one.

### ADR-001 — FastAPI + SQLModel for the backend
**Status:** Accepted · **Date:** 2026-08-14
**Context:** Owner requires Python. Need typed request/response handling, generated OpenAPI (the
client is generated from it), and a small surface area.
**Decision:** FastAPI with SQLModel over SQLAlchemy 2.0; Alembic for migrations.
**Consequences:** OpenAPI generation is free, which makes the typed frontend client free. SQLModel
blurs the table/DTO boundary — mitigated by keeping `models/` and `schemas/` strictly separate,
even when they look duplicative. Django would have brought an admin and an ORM, but far more
framework than a 9-table single-user app needs.

### ADR-002 — SQLite, not Postgres
**Status:** Accepted · **Date:** 2026-08-14
**Context:** One user, <10k rows/year, near-zero ops budget, backup must be trivial.
**Decision:** SQLite in WAL mode. All access via SQLAlchemy so Postgres remains a config change.
**Consequences:** Backup is `cp paisa.db`. No server process, no connection pool tuning, no cost.
Concurrent writers are limited — irrelevant for one user. If this ever becomes multi-user,
ADR-002 is superseded, not patched.

### ADR-003 — Offline-first with an outbox, not online-first with a cache
**Status:** Accepted · **Date:** 2026-08-14
**Context:** NFR-020 (never lose an expense) and NFR-030 (full function offline). Logging happens
in shops, on trains, in basements.
**Decision:** IndexedDB is the client's primary store. Every write goes local-first, then to an
outbox queue synced in the background.
**Consequences:** This is the single largest source of complexity in the system, and it is
non-negotiable. It forces client-generated IDs (ADR-004), idempotent endpoints, soft deletes, and
a conflict policy. Rejected alternative: online-first with a read cache — simpler, but a failed
POST while paying at a counter loses the entry, which violates the product's core promise.

### ADR-004 — UUIDv7 primary keys, generated on the client
**Status:** Accepted · **Date:** 2026-08-14
**Context:** An offline-created row needs its permanent identity immediately; server-assigned
integer IDs would require a fixup pass and break local references.
**Decision:** UUIDv7 everywhere, generated client-side, stored as `TEXT` in SQLite.
**Consequences:** Time-ordered, so index locality is preserved (unlike UUIDv4). Makes `POST`
naturally idempotent — a retry with the same ID is a no-op. Costs 36 bytes per key, which is
irrelevant at this scale.

### ADR-005 — Integer minor units for money
**Status:** Accepted · **Date:** 2026-08-14
**Decision:** Every monetary value is an `INTEGER` count of paise, named `*_minor`, end to end —
database, API, and TypeScript. Formatting to `₹1,234.50` happens only in the render layer.
**Consequences:** `0.1 + 0.2 !== 0.3` can never produce a wrong total. Requires discipline: a lint
rule flags any variable matching `amount|total|limit|allocated` typed as `float`.

### ADR-006 — Local notifications, not push
**Status:** Accepted · **Date:** 2026-08-14
**Context:** All v1.0 alerts are triggered by the user's own action on their own device, or by a
clock. Nothing needs to originate from a server.
**Decision:** `@capacitor/local-notifications` only. No FCM, no push server, no Google dependency.
**Consequences:** Zero server infrastructure for alerts and nothing to leak. Costs: notifications
cannot be triggered from another device, and OEM battery optimisation can delay scheduled alarms
(mitigated by re-arming on foreground and a boot receiver). If server-originated alerts are ever
required, this ADR is superseded.

### ADR-007 — Capacitor over React Native or a plain PWA
**Status:** Accepted · **Date:** 2026-08-14
**Context:** Owner specified Capacitor. Validating the choice: one codebase must serve web and
Android, with native notifications.
**Decision:** Capacitor 8 wrapping the same Vite build served to the web.
**Consequences:** One codebase, one test suite, one design system. Native performance is
WebView-bound — acceptable for a form-and-list app, and NFR-001/003 keep it honest. A plain PWA
was rejected because reliable scheduled notifications on Android are not achievable without a
native alarm scheduler.

### ADR-008 — Weekly envelopes as the primary planning model
**Status:** Accepted · **Date:** 2026-08-14
**Context:** The stated need is a *salary plan for the upcoming week*. Envelope budgeting and
zero-based budgeting share the "every rupee has a job" principle; envelopes are the spending-side
implementation and map directly onto per-category allocations.
**Decision:** A `plan` covering a period, containing per-category `plan_allocation` envelopes.
Monthly is supported as a period type but weekly is the default.
**Consequences:** A 7-day feedback loop, short enough to change behaviour. Adds rollover semantics
as a design obligation (solved in the plan engine doc). Rejected: a strict zero-based monthly
budget — correct in theory, but its feedback loop is 30 days, far too slow.

### ADR-009 — Budgets are separate entities from plan allocations
**Status:** Accepted · **Date:** 2026-08-14
**Context:** Temptation: make the plan allocation *be* the budget. They differ in lifetime — a plan
is one period's intent, a budget is a standing rule that survives across periods.
**Decision:** Separate tables. A plan allocation may optionally auto-create/update a matching
budget (`plan_allocation.creates_budget`).
**Consequences:** Slightly more schema, but weeks without a plan still have working alerts, and
budget history survives plan deletion. Collapsing them would have made "I forgot to plan this
week" silently disable all alerts — the exact moment you most need them.

### ADR-010 — Last-write-wins conflict resolution, with the client as authority
**Status:** Accepted · **Date:** 2026-08-14
**Context:** Assumption A-1 is one user, effectively one device. True conflicts are rare (the same
record edited on phone and browser inside one sync window).
**Decision:** Last-write-wins by `updated_at`, with a local pending write always beating an
incoming server version.
**Consequences:** Simple and adequate. LWW can silently lose a field-level edit, so the mitigation
is: writes are small and whole-record, deletes are soft, and every superseded version is retained
in `expense_revision` for 30 days so nothing is truly unrecoverable. If multi-device usage becomes
real, revisit with per-field merge or CRDTs.

### ADR-013 — Plan-derived budget limits are computed per period, not synced
**Status:** Accepted · **Date:** 2026-08-14 · **Amends:** ADR-009
**Context:** ADR-009 made a plan allocation optionally create a standing `budget`, and
`ux_budget_user_cat_period` permits exactly one active budget per `(category, period_type)`.
`budget.limit_minor` is therefore a single value shared by every period, while plans are
per-period. Syncing the column from each saved plan meant saving **next** week's plan
rewrote **this** week's limit: a Food envelope of ₹90,000 for next week turned this week's
₹4,000 budget into ₹90,000, and the 80% warning stopped arriving. The trigger was the most
ordinary workflow in the product — the Sunday "plan next week" the app itself sends a
reminder for (FR-082). Found by an end-to-end pass through the wired app; every unit test
passed throughout, because each layer was correct in isolation.
**Decision:** Evaluate a per-category budget against the plan covering **that** period.
`budget_service.effective_limit()` resolves the allocation (`allocated + carried_in`) for
the covering plan; `budget.limit_minor` remains the limit for a manually-created budget and
the fallback when no plan covers the period. Overall budgets (`category_id IS NULL`) always
use the stored column — a plan has per-category envelopes and no single allocation that
could stand in for the total.
**Consequences:** One number, owned by the plan, with no second copy to fall out of date;
the whole class of sync-drift bugs disappears rather than being guarded against. Costs a
join per budget evaluation, which is immaterial at this scale and is already inside a query
the evaluation performs anyway. Both the evaluation path (which fires notifications) and
the read path (which draws the Budgets screen) derive — fixing only one would leave the
screen and the notification disagreeing, which is worse than either being wrong alone.
Rejected alternative: period-scoping the unique index. It works, but it makes budgets
multiply per period and leaves two sources of truth for the same number.

### ADR-012 — PyJWT, not python-jose
**Status:** Accepted · **Date:** 2026-08-14
**Context:** The initial dependency pin was `python-jose[cryptography]`, the historically common
choice in FastAPI tutorials. The first `pip-audit --strict` run in CI failed on it:
PYSEC-2024-232 and PYSEC-2024-233 (fixed in 3.4.0), plus **PYSEC-2025-185 with no fix available**.
It also pulls `ecdsa`, which carries its own unfixed PYSEC-2026-1325. The project is effectively
unmaintained.
**Decision:** Use `pyjwt` for JWT encode/decode. Argon2 hashing is unaffected (`argon2-cffi`).
**Consequences:** No known-vulnerable dependency in the auth path, and one fewer transitive
package (`ecdsa` disappears with `python-jose`). The API surface differs slightly —
`jwt.encode/decode` rather than `jose.jwt` — which is confined to `app/core/security.py`.
This is why NFR-047 (weekly `pip-audit`, criticals in 7 days) is a gate rather than a habit:
it caught this before a line of auth code was written.

### ADR-011 — Alert dedupe enforced by a unique index
**Status:** Accepted · **Date:** 2026-08-14
**Decision:** `alert_event` carries `UNIQUE (budget_id, period_key, threshold_pct)`. The insert
either succeeds (send the notification) or violates the constraint (do not send).
**Consequences:** Correct under concurrency and under the offline→online replay path, where the
client already fired locally and the server must not fire again. Application-level "have I sent
this?" checks are racy; a unique index is not.

---

## 7. Quality attribute scenarios

| Scenario | Stimulus | Response | Measure |
| --- | --- | --- | --- |
| Availability | Backend down for 14 days | All logging, history, planning and alerts work; outbox accumulates | 0 features lost; 0 entries lost |
| Performance | User opens app to log a coffee | Keypad interactive | ≤2.0 s cold, ≤600 ms warm |
| Integrity | App force-stopped mid-sync | On relaunch, outbox resumes; no duplicates, no losses | Counts match exactly |
| Modifiability | Add "Recurring transactions" | New service + feature folder + tables | No change to existing services |
| Security | Device stolen | App lock blocks access; refresh token revocable server-side | Data not readable without biometric/PIN |
| Portability | Move to Postgres | Change `DATABASE_URL`, run migrations | No query rewrites |

---

## 8. Deliberately rejected alternatives

| Rejected | Why |
| --- | --- |
| Serverless (Lambda + DynamoDB) | Cold starts hurt sync latency; single-table design for 9 related tables is masochism at this scale |
| GraphQL | One client, ~20 endpoints, generated types already. Its benefits arrive with a client diversity that will never exist here |
| Redux / Zustand as primary state | Server state belongs in TanStack Query; local state in Dexie live queries. A third store would be a cache of a cache |
| Firebase (Firestore + FCM) | Fastest path to shipping, and a direct contradiction of BG-5 and NFR-061 |
| A native Kotlin app | Better performance, but doubles the surface area and abandons the web build for one user's phone |
| Monorepo tooling (Nx/Turborepo) | Two packages. Even `npm` workspaces would be more machinery than the problem deserves |
