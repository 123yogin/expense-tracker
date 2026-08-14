# API Design Guide

**Doc ID:** API-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

Conventions every endpoint follows. Read this once; then
[02-api-reference.md](02-api-reference.md) is just a list.

---

## 1. Principles

1. **`openapi.yaml` is the source of truth.** The TypeScript client is generated from it. CI diffs
   it against FastAPI's runtime schema and fails on drift — the spec cannot rot.
2. **Resource-oriented, boringly REST.** Nouns, standard verbs, standard status codes.
3. **Every write is idempotent.** Not "should be" — is. This is a hard requirement of the offline
   design (ADR-003).
4. **The client may generate IDs.** The server accepts a client-supplied `id` on create (ADR-004).
5. **No endpoint requires the client to be online to be correct.** Every write can arrive late,
   out of order, or twice.

---

## 2. Money and numbers

**Every monetary value is an integer count of minor units (paise), with a `_minor` suffix.**

```jsonc
{ "amount_minor": 25000 }   // ₹250.00   ✅
{ "amount": 250.00 }        //           ❌ never
{ "amount": "250.00" }      //           ❌ never
```

| Rule | Detail |
| --- | --- |
| Field naming | Always `*_minor`. The suffix is the type annotation. |
| JSON type | `integer`. Not string, not number-with-decimals. |
| Range | `0 <= *_minor <= 1_000_000_000` (₹10,000,000.00) generally. **`ExpenseCreate.amount_minor` overlays `minimum: 1`** (FR-008) — an expense must be strictly positive, but a zero total, a zero remaining and a zero allocation are all legal. |
| Percentages | `string` decimal with 2 dp: `"81.25"`. A string, so no float rounding survives transport. |
| Currency | `currency: "INR"` (ISO-4217). Present on every money-bearing resource for future-proofing, single-valued in v1.0. |

JSON numbers are IEEE-754 doubles in every JavaScript client. `0.1 + 0.2 !== 0.3` is not a
curiosity here — it is a wrong weekly total. Integers sidestep it entirely (ADR-005).

---

## 3. Dates and times

Two distinct concepts, deliberately different types:

| Concept | Type | Format | Example | Used for |
| --- | --- | --- | --- | --- |
| **Calendar date** | `string` (`format: date`) | `YYYY-MM-DD` | `2026-08-14` | `spent_on`, `period_start`, `period_end` |
| **Instant** | `string` (`format: date-time`) | RFC 3339 UTC with `Z` | `2026-08-14T09:31:22.481Z` | `created_at`, `updated_at`, `deleted_at`, `fired_at` |
| **Wall-clock time** | `string` | `HH:MM` | `21:00` | `reminder.time_local` |

**`spent_on` has no timezone, on purpose.** "I spent this on Thursday" is a statement about a
calendar, not an instant. Storing it as a UTC timestamp means an expense logged at 11pm IST lands
on the previous day in UTC — and the week it belongs to changes with the user's location. That is
a class of bug you cannot debug from a stack trace.

Ranges are **inclusive on both ends**: `?from=2026-08-10&to=2026-08-16` is a full 7-day week.

---

## 4. Errors

Every non-2xx response has the same body shape. The client never has to guess.

```jsonc
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Amount must be greater than zero.",
    "details": [
      { "field": "amount_minor", "code": "GT_ZERO", "message": "Must be greater than 0" }
    ],
    "request_id": "01J5X8K2M9Q3R7T1V4W6Y8Z0AB"
  }
}
```

| Field | Purpose |
| --- | --- |
| `code` | Stable machine-readable enum. The client branches on this, never on `message`. |
| `message` | Human sentence, safe to log. **Never** rendered raw to the user (FR-134). |
| `details` | Optional per-field breakdown for form errors. |
| `request_id` | Correlates with the server log line. The only thing worth showing a user, and only in Settings → About. |

### Error codes

| HTTP | Code | Meaning | Client action |
| --- | --- | --- | --- |
| 400 | `MALFORMED_REQUEST` | Unparseable body | Dead-letter — retrying cannot help |
| 401 | `UNAUTHENTICATED` | Missing/expired access token | Refresh once, then re-auth |
| 401 | `TOKEN_EXPIRED` | Refresh token expired | Full re-login |
| 403 | `FORBIDDEN` | Not the owner | Dead-letter |
| 404 | `NOT_FOUND` | No such resource | Dead-letter (but see §7 on deletes) |
| 409 | `PLAN_PERIOD_OVERLAP` | Plan overlaps an existing one | Show the conflict inline |
| 409 | `CATEGORY_NAME_TAKEN` | Duplicate name | Show inline |
| 409 | `IDEMPOTENCY_KEY_REUSE` | Same key, different body | **Client bug** — dead-letter and surface it |
| 422 | `VALIDATION_ERROR` | Failed field validation | Dead-letter; show details |
| 429 | `RATE_LIMITED` | Too many requests | Back off; honour `Retry-After` |
| 500 | `INTERNAL_ERROR` | Unhandled | Retry with backoff |
| 503 | `SERVICE_UNAVAILABLE` | Down / migrating | Retry with backoff |

**Retryable vs not is the distinction the outbox depends on.** 5xx, 429 and network failures
retry. Every 4xx except 401 dead-letters, because retrying a malformed request forever is how a
sync queue jams silently.

---

## 5. Idempotency

**Every mutating request carries an `Idempotency-Key` header.**

```http
POST /api/v1/expenses
Idempotency-Key: 01924f8e-7c3a-7f21-9b4d-5e6a7b8c9d0e
Content-Type: application/json

{ "id": "01924f8e-7c3a-7f21-9b4d-5e6a7b8c9d0e", "amount_minor": 25000, ... }
```

For single-entity writes the key **is** the entity's UUIDv7 — no separate value to track.

Server behaviour:

| Situation | Response |
| --- | --- |
| Key unseen | Process normally; store `(key, request_hash, status, body)` |
| Key seen, same body hash | Replay the stored status and body verbatim. `201` becomes `200`. |
| Key seen, **different** body hash | `409 IDEMPOTENCY_KEY_REUSE` |
| Key older than 7 days | Purged; treated as unseen |

The third row is important. Silently accepting a different body under a used key would hide a
genuine client bug behind a success response — and the lost write would never be noticed.

`GET`, `PUT` and `DELETE` are naturally idempotent and do not require the header.

---

## 6. Pagination

**Cursor (keyset), never offset.**

```http
GET /api/v1/expenses?limit=50&cursor=eyJzIjoiMjAyNi0wOC0xNCIsImkiOiIwMTkyLi4uIn0
```

```jsonc
{
  "items": [ /* … */ ],
  "next_cursor": "eyJzIjoiMjAyNi0wOC0wMSIsImkiOiIwMTkxLi4uIn0",
  "has_more": true
}
```

The cursor is base64url-encoded `{"s": spent_on, "i": id}` — opaque to the client, which must
treat it as a token and never construct one.

`OFFSET` was rejected because it degrades linearly *and*, more seriously, it skips or repeats rows
when the underlying list mutates between page fetches. In an app whose entire purpose is inserting
rows into that list, that is not a theoretical concern.

`limit`: default 50, max 200.

---

## 7. HTTP semantics

| Verb | Use | Idempotent | Success |
| --- | --- | --- | --- |
| `GET` | Read | ✔ | 200 |
| `POST` | Create (client supplies `id`) | ✔ via key | 201, or 200 on replay |
| `PATCH` | Partial update | ✔ | 200 |
| `PUT` | Full replace (settings, reminders only) | ✔ | 200 |
| `DELETE` | Soft delete | ✔ | 204 |

**`DELETE` on an already-deleted or unknown resource returns `204`, not `404`.** The desired state
is "gone", and it is gone. Returning 404 would dead-letter a legitimate retry of a delete whose
response was lost — a guaranteed occurrence on mobile networks.

**`POST` with an existing `id` and matching body returns `200`** with the existing resource, not
`409`. Same reasoning: a retried create is the single most common event in this system.

---

## 8. Auth

```http
Authorization: Bearer <access_token>
```

| Token | Lifetime | Storage |
| --- | --- | --- |
| Access (JWT) | 30 min | Memory only — never persisted |
| Refresh (opaque) | 60 days, rotated on use | OS secure store (NFR-042) |

Rotation: each refresh returns a new refresh token and invalidates the old one. A replayed old
refresh token invalidates the entire family — the standard reuse-detection defence against a stolen
token.

Sixty days is long, and it is a deliberate single-user trade-off (NFR-041): a tracker that demands
re-login destroys the daily habit it exists to build. The compensating controls are rotation, reuse
detection, server-side revocation, and the optional device app lock.

Unauthenticated endpoints: `POST /auth/login`, `POST /auth/refresh`, `GET /health`.

---

## 9. Versioning

- URL-based: `/api/v1/…`. Obvious in logs, trivial to route, no content negotiation to get wrong.
- **Additive changes only** within `v1`: new optional fields, new endpoints, new enum values that
  clients may ignore.
- Breaking changes create `/api/v2` and run in parallel.
- The client sends `X-Client-Version: 1.2.0`; the server may respond `426 Upgrade Required` if a
  client is below the minimum supported version. Sideloaded APKs cannot be force-updated, so this
  is the only lever available.

---

## 10. Request/response conventions

| Convention | Rule |
| --- | --- |
| Casing | `snake_case` everywhere in JSON. Matches Python; the TS client is generated, so nobody types it by hand. |
| Nulls | Explicit `null` means "no value". Omitting a field in `PATCH` means "do not change". These are different, and the distinction is load-bearing. |
| Booleans | Real JSON `true`/`false` on the wire, even though SQLite stores 0/1. |
| Enums | Lowercase snake strings: `"weekly"`, `"upi"`, `"daily_log"`. |
| Empty collections | `[]`, never `null`. |
| Timestamps in responses | Always present on every entity: `created_at`, `updated_at`. |
| Unknown fields in requests | Rejected with `422`. Silent ignoring hides client bugs. |

---

## 11. Rate limits (NFR-045)

| Scope | Limit | On exceed |
| --- | --- | --- |
| `POST /auth/login` | 5/min per IP | `429` + `Retry-After` |
| All authenticated routes | 120/min per token | `429` + `Retry-After` |
| `POST /sync/push` | 30/min per token | `429` + `Retry-After` |

Headers on every response: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`.

For a single user these limits will never be reached in normal use. They exist so that a client bug
— an infinite retry loop, a runaway `useEffect` — cannot flatten the server or fill the disk with
logs.

---

## 12. Health

`GET /api/v1/health` is unauthenticated and returns quickly (NFR-101):

```jsonc
{
  "status": "ok",
  "version": "1.0.0",
  "db": { "connected": true, "migration_head": "a1b2c3d4e5f6" },
  "server_time": "2026-08-14T09:31:22Z"
}
```

`503` with `status: "degraded"` if the DB is unreachable or migrations are pending. The client
surfaces `version` and `migration_head` in Settings → About (FR-123), which is what makes
"is my phone talking to the server I think it is?" a five-second question.
