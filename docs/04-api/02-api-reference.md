# API Reference

**Doc ID:** API-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Base URL:** `{host}/api/v1` · **Conventions:** [01-api-design-guide.md](01-api-design-guide.md)
**Machine-readable:** [openapi.yaml](openapi.yaml)

All endpoints require `Authorization: Bearer <token>` unless marked 🔓.

---

## Endpoint summary

| Method | Path | Purpose | Req |
| --- | --- | --- | --- |
| GET | `/health` 🔓 | Liveness, version, migration head | NFR-101 |
| POST | `/auth/login` 🔓 | Obtain tokens | NFR-041 |
| POST | `/auth/refresh` 🔓 | Rotate tokens | NFR-041 |
| POST | `/auth/logout` | Revoke refresh token | — |
| GET | `/expenses` | List, filter, search, paginate | FR-020–029 |
| POST | `/expenses` | Create | FR-002, FR-007 |
| GET | `/expenses/{id}` | Read one | FR-026 |
| PATCH | `/expenses/{id}` | Update | FR-026 |
| DELETE | `/expenses/{id}` | Soft delete | FR-027 |
| GET | `/expenses/summary` | Totals for a period | FR-022 |
| GET | `/categories` | List (optionally usage-ordered) | FR-004, FR-040 |
| POST | `/categories` | Create | FR-041 |
| PATCH | `/categories/{id}` | Update / archive | FR-041, FR-042 |
| GET | `/plans/current` | Active plan + envelope status | FR-055, FR-056 |
| GET | `/plans` | List plans | FR-050 |
| POST | `/plans` | Create with allocations | FR-050–052 |
| POST | `/plans/copy` | Copy-forward a plan | FR-053 |
| PATCH | `/plans/{id}` | Edit mid-period | FR-060 |
| DELETE | `/plans/{id}` | Soft delete | — |
| GET | `/budgets` | List budgets | FR-061 |
| GET | `/budgets/status` | All budgets with current-period status | FR-069 |
| POST | `/budgets` | Create | FR-061–063 |
| PATCH | `/budgets/{id}` | Update | FR-061 |
| DELETE | `/budgets/{id}` | Soft delete | — |
| GET | `/reminders` | List reminder settings | FR-080–083 |
| PUT | `/reminders/{kind}` | Replace one reminder | FR-080–083 |
| GET | `/insights/weekly` | Weekly summary + daily series | FR-100–102 |
| GET | `/settings` | Read settings | FR-120 |
| PATCH | `/settings` | Update settings | FR-120 |
| POST | `/sync/push` | Batch upload operations | FR-130 |
| GET | `/sync/pull` | Changes since a cursor | FR-130 |
| POST | `/sync/alerts` | Push client alert ledger | FR-070 |
| GET | `/export/csv` | CSV export | FR-110 |
| GET | `/backup` | Full JSON backup | FR-111 |
| POST | `/restore` | Restore from backup | FR-112, FR-113 |

---

## Health

### `GET /health` 🔓

```jsonc
// 200
{
  "status": "ok",
  "version": "1.0.0",
  "db": { "connected": true, "migration_head": "a1b2c3d4e5f6" },
  "server_time": "2026-08-14T09:31:22Z"
}
```
`503` with `"status": "degraded"` if the DB is unreachable or migrations are pending.

---

## Auth

### `POST /auth/login` 🔓
```jsonc
// request
{ "email": "yogin@example.com", "password": "…" }

// 200
{
  "access_token": "eyJhbGciOi…",
  "refresh_token": "rt_01924f8e7c3a…",
  "token_type": "bearer",
  "expires_in": 1800,
  "user": { "id": "0192…", "email": "yogin@example.com", "display_name": "Yogin" }
}
```
`401 UNAUTHENTICATED` on bad credentials — deliberately identical for unknown email and wrong
password, so the endpoint is not a user enumerator. `429 RATE_LIMITED` after 5 attempts/min.

### `POST /auth/refresh` 🔓
```jsonc
{ "refresh_token": "rt_01924f8e7c3a…" }
```
Returns a new pair and invalidates the presented token. Replaying an already-used refresh token
returns `401 TOKEN_EXPIRED` **and revokes the entire token family** — standard reuse detection.

### `POST /auth/logout`
`{ "refresh_token": "…" }` → `204`.

---

## Expenses

### `GET /expenses`

| Param | Type | Default | Notes |
| --- | --- | --- | --- |
| `from` | date | — | Inclusive |
| `to` | date | — | Inclusive |
| `category_ids` | csv uuid | — | OR-combined (FR-024) |
| `q` | string | — | Substring, case-insensitive, over `note` (FR-025) |
| `payment_method` | enum | — | |
| `limit` | int | 50 | Max 200 |
| `cursor` | string | — | Opaque keyset cursor |

```jsonc
// 200
{
  "items": [
    {
      "id": "01924f8e-7c3a-7f21-9b4d-5e6a7b8c9d0e",
      "amount_minor": 25000,
      "currency": "INR",
      "category_id": "01924f00-0000-7000-8000-000000000001",
      "spent_on": "2026-08-14",
      "note": "Lunch at office",
      "payment_method": "upi",
      "source": "manual",
      "created_at": "2026-08-14T07:31:22.481Z",
      "updated_at": "2026-08-14T07:31:22.481Z",
      "deleted_at": null
    }
  ],
  "next_cursor": "eyJzIjoiMjAyNi0wOC0xMyIsImkiOiIwMTkyLi4uIn0",
  "has_more": true
}
```

Tombstones (`deleted_at != null`) are excluded here. Only `/sync/pull` returns them.

### `POST /expenses`

```http
Idempotency-Key: 01924f8e-7c3a-7f21-9b4d-5e6a7b8c9d0e
```
```jsonc
// request — `id` is client-supplied (ADR-004)
{
  "id": "01924f8e-7c3a-7f21-9b4d-5e6a7b8c9d0e",
  "amount_minor": 25000,
  "category_id": "01924f00-0000-7000-8000-000000000001",
  "spent_on": "2026-08-14",
  "note": "Lunch at office",
  "payment_method": "upi",
  "client_created_at": "2026-08-14T07:31:22.481Z"
}
```

```jsonc
// 201 — the created expense, plus any alerts the write triggered
{
  "expense": { /* … as above … */ },
  "alerts": [
    {
      "budget_id": "01924f11-…",
      "category_id": "01924f00-…-001",
      "period_key": "2026-W33",
      "threshold_pct": 80,
      "spent_minor": 325000,
      "limit_minor": 400000,
      "percent": "81.25",
      "band": "warning"
    }
  ]
}
```

**Alerts are returned inline, not fetched separately.** The client has already evaluated them
locally and fired any notification; this array lets it reconcile its ledger in the same round trip
(FR-070) rather than polling.

- `200` instead of `201` when the same `id` + body is replayed.
- `422 VALIDATION_ERROR` for `amount_minor <= 0` (FR-008) or `spent_on > today + 1 day`.
- `409 IDEMPOTENCY_KEY_REUSE` for the same key with a different body.

### `PATCH /expenses/{id}`
Any subset of `amount_minor`, `category_id`, `spent_on`, `note`, `payment_method`. Omitted fields
are unchanged; explicit `null` clears a nullable field. Returns the same `{expense, alerts}`
envelope — an edit can cross or un-cross a threshold (FR-068).

### `DELETE /expenses/{id}`
`204`. Soft delete. Returns `204` for an already-deleted or unknown id (guide §7). Re-evaluates
budgets and may clear ledger rows (FR-068).

### `GET /expenses/summary`
```
GET /expenses/summary?from=2026-08-10&to=2026-08-16
```
```jsonc
// 200
{
  "period_start": "2026-08-10",
  "period_end": "2026-08-16",
  "total_minor": 642000,
  "count": 23,
  "by_category": [
    { "category_id": "…001", "total_minor": 260000, "count": 9,  "percent": "40.50" },
    { "category_id": "…002", "total_minor": 190000, "count": 6,  "percent": "29.60" }
  ],
  "by_day": [
    { "date": "2026-08-10", "total_minor": 74000, "count": 3 }
  ]
}
```

---

## Categories

### `GET /categories`
| Param | Values | Notes |
| --- | --- | --- |
| `order` | `usage` (default) \| `name` \| `manual` | `usage` = 30-day frequency, desc (FR-004) |
| `include_archived` | bool, default `false` | |

```jsonc
// 200
{ "items": [
  { "id": "…001", "name": "Food", "icon": "utensils", "color": "#E8590C",
    "is_system": false, "sort_order": 0, "pinned_order": null,
    "archived_at": null, "usage_count_30d": 42,
    "created_at": "…", "updated_at": "…" }
] }
```

### `POST /categories`
`{ "id", "name", "icon", "color" }` → `201`. `409 CATEGORY_NAME_TAKEN` on a duplicate name among
non-archived categories.

### `PATCH /categories/{id}`
`{ "name"?, "icon"?, "color"?, "sort_order"?, "pinned_order"?, "archived_at"? }`

Set `archived_at` to a timestamp to archive, `null` to restore (FR-042).
`403 FORBIDDEN` when attempting to archive or rename a category with `is_system: true` (FR-044).

---

## Plans

### `GET /plans/current`
Returns the plan covering today plus computed envelope status (budget engine §3.1).

```jsonc
// 200 — or 404 PLAN_NOT_FOUND when nothing covers today (FR-059)
{
  "plan": {
    "id": "01924f20-…",
    "period_start": "2026-08-10",
    "period_end": "2026-08-16",
    "period_type": "weekly",
    "income_minor": 2000000,
    "rollover_policy": "none",
    "created_at": "…", "updated_at": "…"
  },
  "status": {
    "days_left": 5,
    "income_minor": 2000000,
    "allocated_minor": 600000,
    "unallocated_minor": 1400000,
    "over_allocated_minor": 0,
    "spent_minor": 642000,
    "remaining_minor": 0,
    "envelopes": [
      {
        "category_id": "…001",
        "allocated_minor": 400000,
        "carried_in_minor": 0,
        "effective_minor": 400000,
        "spent_minor": 160000,
        "remaining_minor": 240000,
        "overspent_minor": 0,
        "percent": "40.00",
        "band": "ok",
        "safe_per_day_minor": 48000
      }
    ]
  }
}
```

### `POST /plans`
```jsonc
{
  "id": "01924f20-…",
  "period_start": "2026-08-18",
  "period_end": "2026-08-24",
  "period_type": "weekly",
  "income_minor": 2000000,
  "rollover_policy": "carry",
  "allocations": [
    { "id": "…", "category_id": "…001", "allocated_minor": 400000,
      "is_fixed": false, "creates_budget": true },
    { "id": "…", "category_id": "…008", "allocated_minor": 1000000,
      "is_fixed": true,  "creates_budget": true }
  ]
}
```
```jsonc
// 201
{
  "plan": { /* … */ },
  "warnings": [
    { "code": "OVER_ALLOCATED", "message": "Over-allocated by ₹5,000", "severity": "warning" }
  ],
  "budgets_synced": 2
}
```
Over-allocation is a **warning inside a 201**, never an error (FR-052).
`409 PLAN_PERIOD_OVERLAP` with the conflicting plan's id and range (FR-058).

### `POST /plans/copy`
```jsonc
{ "source_plan_id": "01924f20-…", "new_period_start": "2026-08-18" }
```
Returns an unsaved **`PlanCopyDraft`**, not a persisted plan. The server mints the
draft's ids, so do not send one — `PlanCopyRequest` forbids extra fields and would 422 — `carried_in_minor` is computed, archived categories are
dropped, and the client presents it for editing before `POST /plans` (FR-053).

### `PATCH /plans/{id}`
`{ "income_minor"?, "rollover_policy"?, "allocations"? }`. Supplying `allocations` replaces the set
wholesale. Never recomputes `carried_in_minor` (budget engine §3.6).

---

## Budgets

### `GET /budgets/status`
The screen-shaped endpoint behind the Budgets tab (FR-069).

```jsonc
// 200
{ "items": [
  {
    "budget": {
      "id": "01924f11-…",
      "category_id": "…001",
      "limit_minor": 400000,
      "period_type": "weekly",
      "thresholds": [80, 100],
      "is_active": true,
      "source_plan_id": "01924f20-…"
    },
    "status": {
      "period_key": "2026-W33",
      "period_start": "2026-08-10",
      "period_end": "2026-08-16",
      "limit_minor": 400000,
      "spent_minor": 325000,
      "remaining_minor": 75000,
      "overspent_minor": 0,
      "percent": "81.25",
      "band": "warning",
      "days_left": 5,
      "fired_thresholds": [80]
    }
  }
] }
```
`category_id: null` denotes the overall budget. `fired_thresholds` lets the client reconcile its
local ledger without a second call.

### `POST /budgets`
```jsonc
{ "id": "…", "category_id": "…001", "limit_minor": 400000,
  "period_type": "weekly", "thresholds": [80, 100] }
```
`thresholds` must be ascending ints, ≤5 entries, each ≥1. `409` if an active budget already exists
for that `(category_id, period_type)`.

---

## Reminders

### `GET /reminders`
```jsonc
{ "items": [
  { "id": "…", "kind": "daily_log", "is_enabled": true, "time_local": "21:00",
    "days_of_week": [1,2,3,4,5,6,7], "suppress_if_satisfied": true,
    "last_fired_on": "2026-08-13", "updated_at": "…" },
  { "id": "…", "kind": "weekly_plan", "is_enabled": true, "time_local": "18:00",
    "days_of_week": [7], "suppress_if_satisfied": true,
    "last_fired_on": null, "updated_at": "…" }
] }
```

### `PUT /reminders/{kind}`
`kind` ∈ `daily_log` | `weekly_plan`. Full replace — reminders are settings, not a collection, so
`PUT` is the honest verb.

Note the server **stores** reminder settings; it never delivers them. Scheduling is entirely
client-side (ADR-006). This endpoint exists so settings survive a reinstall.

---

## Insights

### `GET /insights/weekly?week_of=2026-08-14`
```jsonc
// 200
{
  "period_start": "2026-08-10",
  "period_end": "2026-08-16",
  "total_minor": 642000,
  "previous_total_minor": 760000,
  "delta_minor": -118000,
  "delta_percent": "-15.53",
  "daily_average_minor": 91714,
  "plan_income_minor": 2000000,
  "plan_allocated_minor": 600000,
  "by_day": [
    { "date": "2026-08-10", "total_minor": 74000 },
    { "date": "2026-08-11", "total_minor": 120000 }
  ],
  "top_categories": [
    { "category_id": "…001", "total_minor": 260000, "percent": "40.50" },
    { "category_id": "…002", "total_minor": 190000, "percent": "29.60" },
    { "category_id": "…003", "total_minor": 112000, "percent": "17.45" }
  ]
}
```
`by_day` always contains exactly one entry per day in the period, zeros included — so the chart
never has to synthesise missing bars (FR-101).

---

## Sync

### `POST /sync/push`
The batch endpoint the outbox drains into (offline design §3.2).

```jsonc
{
  "operations": [
    { "seq": 1, "entity": "expense", "op": "create", "id": "0192…0e",
      "payload": { "amount_minor": 25000, "category_id": "…001", "spent_on": "2026-08-14" } },
    { "seq": 2, "entity": "expense", "op": "delete", "id": "0192…0f",
      "payload": { "deleted_at": "2026-08-14T08:00:00Z" } },
    { "entity": "alert", "op": "create", "id": "0192…aa",
      "payload": { "budget_id": "0192…11", "period_key": "2026-W33",
                   "threshold_pct": 80, "spent_minor_at_fire": 325000,
                   "fired_at": "2026-08-14T07:31:23Z", "source": "client" } }
  ]
}
```

```jsonc
// 200 — per-operation results; the batch NEVER fails as a whole
{
  "results": [
    { "seq": 1, "id": "0192…0e", "status": "ok" },
    { "seq": 2, "id": "0192…0f", "status": "duplicate" },
    { "id": "0192…aa", "status": "duplicate" }
  ],
  "alerts": [],
  "server_cursor": "2026-08-14T08:00:01.220Z"
}
```

| `status` | Meaning | Client action |
| --- | --- | --- |
| `ok` | Applied | Delete from outbox |
| `duplicate` | Already present — idempotent replay | Delete from outbox (**success**) |
| `invalid` | Permanently rejected; `message` included | Dead-letter (NFR-024) |
| `conflict` | Lost LWW; the server's version is returned | Delete from outbox, apply server version |
| `retry` | Transient server-side failure | Keep, back off |

**Partial success is the design, not a compromise.** One malformed operation must never block the
other 49 — that is precisely how a sync queue jams permanently and the user loses a week of data.

Operations are applied in `seq` order per entity id.

### `GET /sync/pull?since={cursor}&limit=500`
```jsonc
{
  "entities": [
    { "entity": "expense", "id": "0192…", "updated_at": "2026-08-14T08:00:00Z",
      "deleted_at": null, "data": { /* full record */ } },
    { "entity": "expense", "id": "0192…", "updated_at": "2026-08-14T08:05:00Z",
      "deleted_at": "2026-08-14T08:05:00Z", "data": null }
  ],
  "cursor": "2026-08-14T08:05:00Z",
  "has_more": false
}
```
Tombstones **are** included — that is how deletes propagate. Ordered by `updated_at` ascending, so
the cursor is resumable after a partial failure.

---

## Data

### `GET /export/csv?from=&to=`
`200`, `Content-Type: text/csv; charset=utf-8`, `Content-Disposition: attachment`.

```csv
date,category,amount,note,payment_method
2026-08-14,Food,250.00,"Lunch at office",upi
```
Column order is frozen (FR-110) — it is a public contract with every spreadsheet the user has built
on top of it. Amounts render as decimal strings with exactly 2 places; that is the one place minor
units are converted, because the consumer is Excel, not code. UTF-8 BOM prepended so Excel on
Windows renders `₹` and non-ASCII notes correctly.

### `GET /backup`
```jsonc
{
  "schema_version": 1,
  "app_version": "1.0.0",
  "exported_at": "2026-08-14T09:00:00Z",
  "counts": { "expenses": 1204, "categories": 11, "plans": 32, "budgets": 6, "reminders": 2 },
  "data": { "categories": [ /* … */ ], "expenses": [ /* … */ ] }
}
```

### `POST /restore`
```jsonc
{ "mode": "replace", "dry_run": true, "backup": { /* the file above */ } }
```
```jsonc
// 200 — dry run: what WOULD happen. Nothing is written.
{
  "would_create": { "expenses": 1204, "categories": 11 },
  "would_update": { "expenses": 0 },
  "would_delete": { "expenses": 15 },
  "warnings": []
}
```
The client **must** run `dry_run: true` and show the counts before committing (FR-112). A restore
is the single most destructive operation in the product; a confirmation dialog quoting real numbers
is the difference between a recovery and an accident.

`422 SCHEMA_VERSION_UNSUPPORTED` when `schema_version` exceeds the server's (FR-113).
