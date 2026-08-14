# Data Model

**Doc ID:** DES-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

This is the spine of the system. Everything else is a projection of these tables.

---

## 1. Entity–relationship diagram

```
                            ┌──────────────┐
                            │   app_user   │  (exactly 1 row in v1.0)
                            └──────┬───────┘
                                   │ 1
        ┌──────────────────────────┼───────────────────────────┬─────────────┐
        │ N                        │ N                         │ N           │ 1
┌───────▼────────┐        ┌────────▼────────┐         ┌────────▼───────┐  ┌──▼────────┐
│   category     │        │      plan       │         │    budget      │  │ settings  │
│                │        │  (a period)     │         │(standing rule) │  └───────────┘
└───┬────────┬───┘        └────────┬────────┘         └───┬────────────┘
    │ 1      │ 1                   │ 1                    │ 1
    │        │                     │                      │
    │ N      │ N          ┌────────▼──────────┐           │ N
┌───▼────────▼───┐        │  plan_allocation  │   ┌───────▼──────┐
│    expense     │◄───────┤   (an envelope)   │   │ alert_event  │
│                │  N:1   │   category_id ────┼──►│  (ledger)    │
└───┬────────────┘        └───────────────────┘   └──────────────┘
    │ 1
    │ N
┌───▼──────────────┐   ┌──────────────┐   ┌──────────────────┐   ┌─────────────┐
│ expense_revision │   │   reminder   │   │ idempotency_key  │   │ schema_meta │
│ (30-day history) │   │  (schedule)  │   │  (server-side)   │   └─────────────┘
└──────────────────┘   └──────────────┘   └──────────────────┘
```

**Client-only tables** (IndexedDB, never on the server): `outbox`, `local_alert_ledger`,
`sync_meta`, `metrics_local`. Documented in [06-offline-and-sync.md](06-offline-and-sync.md).

---

## 2. Global conventions

| Convention | Rule | Rationale |
| --- | --- | --- |
| Primary key | `id TEXT` — UUIDv7 as a canonical lowercase hyphenated string | ADR-004; client-generatable, time-sortable |
| Money | `*_minor INTEGER` — paise. Never `REAL`, never `NUMERIC` | ADR-005; float money is a bug waiting for a total |
| Timestamps | `created_at`, `updated_at` — `TEXT` ISO-8601 UTC with `Z`, microsecond precision | Sortable as text, unambiguous |
| User-facing dates | `spent_on`, `period_start`, `period_end` — `TEXT` `YYYY-MM-DD`, **no timezone** | "Which day did I spend this" is a calendar question, not an instant |
| Soft delete | `deleted_at TEXT NULL`; all reads filter `deleted_at IS NULL` | Deletes must sync as tombstones (ADR-003) |
| Booleans | `INTEGER` 0/1 | SQLite has no native boolean |
| Enums | `TEXT` + a `CHECK` constraint | Readable in a DB browser; validated at write time |
| Ownership | Every user-scoped table has `user_id` even though there is one user | Removing it later is a migration; adding it later is a rewrite |

**Period boundary rule (critical, applies everywhere):** a period is `[period_start, period_end]`
**inclusive on both ends**, in local calendar dates. A Mon–Sun week is `2026-08-10 .. 2026-08-16`.
Half-open ranges were rejected because every user-facing string says "Aug 10 to Aug 16", and a
mismatch between the label and the query is how off-by-one budget bugs are born.

---

## 3. Tables

### 3.1 `expense` — the core table

| Column | Type | Null | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | TEXT PK | no | — | UUIDv7, client-generated |
| `user_id` | TEXT FK→app_user | no | — | |
| `amount_minor` | INTEGER | no | — | `CHECK (amount_minor > 0 AND amount_minor <= 1000000000)` |
| `currency` | TEXT(3) | no | `'INR'` | ISO-4217; single-currency in v1.0 |
| `category_id` | TEXT FK→category | no | — | `ON DELETE RESTRICT` — categories archive, never delete |
| `spent_on` | TEXT | no | — | `YYYY-MM-DD` local calendar date |
| `note` | TEXT | yes | NULL | ≤140 chars, enforced by CHECK |
| `payment_method` | TEXT | yes | `'upi'` | CHECK IN (`cash`,`upi`,`card`,`netbanking`,`other`) |
| `created_at` | TEXT | no | now | |
| `updated_at` | TEXT | no | now | bumped on every write; drives LWW (ADR-010) |
| `deleted_at` | TEXT | yes | NULL | tombstone |
| `source` | TEXT | no | `'manual'` | CHECK IN (`manual`,`import`,`restore`) |
| `client_created_at` | TEXT | yes | NULL | when the device recorded it; differs from `created_at` for offline entries |

**Indexes**
```sql
CREATE INDEX ix_expense_user_spent      ON expense(user_id, spent_on DESC) WHERE deleted_at IS NULL;
CREATE INDEX ix_expense_user_cat_spent  ON expense(user_id, category_id, spent_on DESC) WHERE deleted_at IS NULL;
CREATE INDEX ix_expense_updated         ON expense(user_id, updated_at);   -- sync pull cursor
CREATE INDEX ix_expense_cursor          ON expense(user_id, spent_on DESC, id DESC); -- keyset pagination
```

The partial indexes (`WHERE deleted_at IS NULL`) matter: every list query filters tombstones, so
without them SQLite scans deleted rows forever.

**Invariants**
- `amount_minor > 0` — refunds and income are *not* negative expenses; they are out of scope for v1.0.
- `spent_on` ≤ today + 1 day.
- A row with `deleted_at` set never appears in any total, chart, or budget calculation.

### 3.2 `category`

| Column | Type | Null | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | TEXT PK | no | — | |
| `user_id` | TEXT FK | no | — | |
| `name` | TEXT | no | — | ≤32 chars, unique per user among non-archived |
| `icon` | TEXT | no | `'tag'` | key into the bundled icon set |
| `color` | TEXT(7) | no | — | `#RRGGBB`, from the accessible palette |
| `is_system` | INTEGER | no | 0 | 1 for `Other`; cannot be archived or renamed |
| `sort_order` | INTEGER | no | 0 | manual ordering fallback |
| `pinned_order` | INTEGER | yes | NULL | 1–3 when pinned (FR-045, v1.1) |
| `archived_at` | TEXT | yes | NULL | archive, never delete (FR-042) |
| `created_at` / `updated_at` | TEXT | no | now | |

```sql
CREATE UNIQUE INDEX ux_category_user_name ON category(user_id, lower(name)) WHERE archived_at IS NULL;
```

**Seed data (FR-040)**

| Name | Icon | Colour |
| --- | --- | --- |
| Food | `utensils` | `#E8590C` |
| Groceries | `shopping-basket` | `#2F9E44` |
| Transport | `bus` | `#1971C2` |
| Bills | `receipt` | `#6741D9` |
| Shopping | `shopping-bag` | `#C2255C` |
| Health | `heart-pulse` | `#0C8599` |
| Entertainment | `film` | `#E67700` |
| Rent | `home` | `#495057` |
| Other (`is_system=1`) | `tag` | `#868E96` |

Palette chosen so every colour meets ≥3:1 against both light and dark surfaces (NFR-072).

### 3.3 `plan` — one budget period's intent

| Column | Type | Null | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | TEXT PK | no | — | |
| `user_id` | TEXT FK | no | — | |
| `period_start` | TEXT | no | — | `YYYY-MM-DD` inclusive |
| `period_end` | TEXT | no | — | `YYYY-MM-DD` inclusive |
| `period_type` | TEXT | no | `'weekly'` | CHECK IN (`weekly`,`monthly`,`custom`) |
| `income_minor` | INTEGER | no | 0 | expected income for the period |
| `rollover_policy` | TEXT | no | `'none'` | CHECK IN (`none`,`carry`) (FR-057) |
| `note` | TEXT | yes | NULL | ≤200 chars |
| `created_at` / `updated_at` / `deleted_at` | TEXT | | | |

**Overlap prevention (FR-058).** SQLite has no exclusion constraints, so this is enforced at two
levels:
```sql
CREATE UNIQUE INDEX ux_plan_user_start ON plan(user_id, period_start) WHERE deleted_at IS NULL;
```
plus a service-layer check inside the write transaction:
```sql
SELECT 1 FROM plan
 WHERE user_id = :uid AND deleted_at IS NULL
   AND period_start <= :new_end AND period_end >= :new_start;
```
The unique index alone is insufficient (two plans could start on different days and still
overlap); the transactional check is the real guard, and the index is the cheap backstop.

**Invariants:** `period_end >= period_start`; span ≤ 366 days.

### 3.4 `plan_allocation` — an envelope

| Column | Type | Null | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | TEXT PK | no | — | |
| `plan_id` | TEXT FK→plan | no | — | `ON DELETE CASCADE` |
| `category_id` | TEXT FK→category | no | — | `ON DELETE RESTRICT` |
| `allocated_minor` | INTEGER | no | 0 | `CHECK >= 0` |
| `carried_in_minor` | INTEGER | no | 0 | leftover carried from the previous period (FR-057) |
| `is_fixed` | INTEGER | no | 0 | rent/EMI — copied verbatim by copy-forward (FR-054) |
| `creates_budget` | INTEGER | no | 1 | auto-sync a matching budget (ADR-009) |
| `created_at` / `updated_at` | TEXT | no | now | |

```sql
CREATE UNIQUE INDEX ux_alloc_plan_category ON plan_allocation(plan_id, category_id);
```

**Derived, never stored:** `spent`, `remaining`, `safe_to_spend_per_day`, `percent`. Storing them
guarantees they will one day disagree with the expense table.
`effective_envelope = allocated_minor + carried_in_minor`.

### 3.5 `budget` — a standing rule

| Column | Type | Null | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | TEXT PK | no | — | |
| `user_id` | TEXT FK | no | — | |
| `category_id` | TEXT FK | yes | NULL | **NULL = overall budget** across all categories |
| `limit_minor` | INTEGER | no | — | `CHECK > 0` |
| `period_type` | TEXT | no | `'weekly'` | CHECK IN (`weekly`,`monthly`) |
| `thresholds` | TEXT | no | `'[80,100]'` | JSON array of ints, ascending, ≤5 entries |
| `is_active` | INTEGER | no | 1 | |
| `source_plan_id` | TEXT FK→plan | yes | NULL | set when auto-created from an allocation |
| `created_at` / `updated_at` / `deleted_at` | TEXT | | | |

```sql
CREATE UNIQUE INDEX ux_budget_user_cat_period
  ON budget(user_id, ifnull(category_id, 'OVERALL'), period_type)
  WHERE deleted_at IS NULL AND is_active = 1;
```
One active budget per (category, period type). Two competing weekly Food budgets would make
"am I over?" unanswerable.

### 3.6 `alert_event` — the dedupe ledger (ADR-011)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT PK | no | |
| `user_id` | TEXT FK | no | |
| `budget_id` | TEXT FK→budget | no | `ON DELETE CASCADE` |
| `period_key` | TEXT | no | canonical period id, e.g. `2026-W33` or `2026-08` |
| `threshold_pct` | INTEGER | no | 80, 100, 125 … |
| `spent_minor_at_fire` | INTEGER | no | audit trail: the total when it fired |
| `fired_at` | TEXT | no | UTC timestamp |
| `channel` | TEXT | no | CHECK IN (`local_notification`,`in_app_banner`,`suppressed`) |
| `source` | TEXT | no | CHECK IN (`client`,`server`) |
| `acknowledged_at` | TEXT | yes | set when tapped/dismissed |

```sql
CREATE UNIQUE INDEX ux_alert_dedupe ON alert_event(budget_id, period_key, threshold_pct);
```

The unique index deliberately **excludes `source`**: that is what stops a client-fired alert from
firing again server-side when the offline expense finally syncs (FR-070). The `source` column
records who won the race, for debugging.

**Reset semantics (FR-068):** when spend drops back below a threshold after a delete or a
downward edit, rows for `threshold_pct > current_percent` in that period are deleted, re-arming
those thresholds.

### 3.7 `reminder`

| Column | Type | Null | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | TEXT PK | no | — | |
| `user_id` | TEXT FK | no | — | |
| `kind` | TEXT | no | — | CHECK IN (`daily_log`,`weekly_plan`) |
| `is_enabled` | INTEGER | no | 1 | |
| `time_local` | TEXT | no | — | `HH:MM` 24h, device-local |
| `days_of_week` | TEXT | no | `'[1,2,3,4,5,6,7]'` | JSON array, ISO-8601 (1=Mon … 7=Sun) |
| `suppress_if_satisfied` | INTEGER | no | 1 | FR-081 / FR-082 |
| `last_fired_on` | TEXT | yes | NULL | `YYYY-MM-DD`, prevents double-fire after re-arm |
| `created_at` / `updated_at` | TEXT | no | now | |

```sql
CREATE UNIQUE INDEX ux_reminder_user_kind ON reminder(user_id, kind);
```

`time_local` is a wall-clock string, not a UTC instant, on purpose: "remind me at 9pm" must mean
9pm wherever the phone is, and must survive a DST or timezone change without rescheduling logic.

### 3.8 `expense_revision` — the LWW safety net (ADR-010)

| Column | Type | Notes |
| --- | --- | --- |
| `id` | TEXT PK | |
| `expense_id` | TEXT FK | `ON DELETE CASCADE` |
| `snapshot` | TEXT | full JSON of the pre-edit row |
| `replaced_at` | TEXT | UTC |
| `replaced_by` | TEXT | CHECK IN (`user_edit`,`sync_lww`,`restore`) |

Written on every update or delete. Purged after 30 days by a nightly job. This is what makes
last-write-wins survivable: a silently overwritten edit is still on disk and recoverable.

### 3.9 `settings` — one row per user

| Column | Type | Default | Notes |
| --- | --- | --- | --- |
| `user_id` | TEXT PK FK | — | |
| `currency` | TEXT(3) | `'INR'` | |
| `currency_symbol` | TEXT | `'₹'` | |
| `week_start` | INTEGER | 1 | ISO day, 1=Mon. Drives **every** weekly boundary (FR-135) |
| `theme` | TEXT | `'system'` | CHECK IN (`system`,`light`,`dark`) |
| `default_payment_method` | TEXT | `'upi'` | |
| `app_lock_enabled` | INTEGER | 0 | |
| `app_lock_grace_seconds` | INTEGER | 300 | |
| `notifications_muted` | INTEGER | 0 | global mute (FR-083) |
| `updated_at` | TEXT | now | |

### 3.10 `app_user`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | TEXT PK | |
| `email` | TEXT UNIQUE | identifier only; nothing is ever sent to it |
| `password_hash` | TEXT | Argon2id (NFR-044) |
| `display_name` | TEXT | |
| `created_at` | TEXT | |
| `last_login_at` | TEXT | |

Single-user in v1.0, but the table exists so multi-user is a feature, not a rewrite.

### 3.11 `idempotency_key` — server-side replay protection

| Column | Type | Notes |
| --- | --- | --- |
| `key` | TEXT PK | value of the `Idempotency-Key` header |
| `user_id` | TEXT FK | |
| `endpoint` | TEXT | method + path |
| `request_hash` | TEXT | SHA-256 of the canonicalised body |
| `response_status` | INTEGER | replayed verbatim |
| `response_body` | TEXT | replayed verbatim |
| `created_at` | TEXT | purged after 7 days |

A repeat of the same key with a **different** body hash returns `409 IDEMPOTENCY_KEY_REUSE` —
that is a client bug, not a retry, and hiding it would hide data loss.

### 3.12 `schema_meta`

| Column | Type | Notes |
| --- | --- | --- |
| `key` | TEXT PK | `schema_version`, `alembic_head`, `last_backup_at` |
| `value` | TEXT | |

Used by backup/restore to refuse or migrate incompatible files (FR-113).

---

## 4. Reference queries

**Spend in a period, by category** (the query behind every budget and envelope):
```sql
SELECT category_id, SUM(amount_minor) AS spent_minor
  FROM expense
 WHERE user_id = :uid
   AND deleted_at IS NULL
   AND spent_on BETWEEN :period_start AND :period_end
 GROUP BY category_id;
```
Served by `ix_expense_user_cat_spent`.

**History page (keyset pagination, not OFFSET):**
```sql
SELECT * FROM expense
 WHERE user_id = :uid AND deleted_at IS NULL
   AND (spent_on, id) < (:cursor_spent_on, :cursor_id)
 ORDER BY spent_on DESC, id DESC
 LIMIT 50;
```
`OFFSET` degrades linearly and, worse, can skip or repeat rows when the list mutates between
pages — which it does constantly in an app whose whole purpose is inserting rows.

**Sync pull:**
```sql
SELECT * FROM expense
 WHERE user_id = :uid AND updated_at > :cursor
 ORDER BY updated_at ASC LIMIT 500;   -- tombstones included deliberately
```

---

## 5. Data volume and growth

| Table | Rows/year (realistic) | 5-year size |
| --- | --- | --- |
| `expense` | ~2,200 (6/day) | ~11,000 rows ≈ 2.5 MB |
| `expense_revision` | ~500 (30-day rolling) | bounded ≈ 0.3 MB |
| `plan` + `plan_allocation` | 52 + ~400 | ~2,300 rows ≈ 0.4 MB |
| `alert_event` | ~150 | ~750 rows ≈ 0.1 MB |
| Everything else | <100 | negligible |
| **Total** | | **< 5 MB after five years** |

SQLite handles this without noticing. Assumption A-6 holds with three orders of magnitude of
headroom, which is the real justification for ADR-002.

---

## 6. Migration policy

- Every schema change is an Alembic revision. No manual `ALTER`, ever, in any environment.
- Adding a column: nullable or with a default, in one revision. Backfill in a separate revision.
- Dropping a column: two releases — stop writing it first, drop it later.
- Every revision has a working `downgrade()`, or a comment stating why it is one-way.
- A pre-migration backup is automatic (see [05-backend/03-database-and-migrations.md](../05-backend/03-database-and-migrations.md)).

**SQLite caveat:** it cannot drop or alter a column in place on older versions, and Alembic needs
batch mode regardless. Every revision touching an existing table must use:
```python
with op.batch_alter_table("expense") as batch:
    batch.add_column(sa.Column("merchant", sa.Text(), nullable=True))
```
Forgetting `batch_alter_table` is the single most common way a migration passes on Postgres in CI
and fails on the SQLite file in production.
