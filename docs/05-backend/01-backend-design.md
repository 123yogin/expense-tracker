# Backend Design

**Doc ID:** BE-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Depends on:** ADR-001, ADR-002 · **Contract:** [04-api/openapi.yaml](../04-api/openapi.yaml)

---

## 1. Runtime stack

| Concern | Choice | Version | Why |
| --- | --- | --- | --- |
| Language | Python | 3.12 | Owner's stated preference (C-3); good typing story |
| Framework | FastAPI | 0.141 | Typed, async, generates the OpenAPI the client is built from |
| Server | uvicorn | 0.52 | Standard ASGI; `--workers 1` is correct for SQLite |
| ORM | SQLModel over SQLAlchemy 2.0 | 0.0.39 | One class per table, Pydantic-native (ADR-001) |
| Migrations | Alembic | 1.19 | The only sanctioned way the schema changes |
| Validation | Pydantic v2 | 2.13 | Rust-backed; validation is not a bottleneck |
| Auth | `pyjwt` + `argon2-cffi` | 2.13 / 25.1 | JWT + Argon2id (NFR-044). **Not** `python-jose` — see ADR-012 |
| Scheduler | APScheduler | 3.11 | In-process; no Celery, no broker, no Redis |
| Testing | pytest, pytest-asyncio, httpx | — | |
| Lint/format | ruff | ≥0.7 | Replaces black + isort + flake8 |
| Types | mypy | ≥1.13 | `--strict` on `services/` and `models/` |

**Total direct runtime dependencies: 11.** The budget is 15 (NFR-087). Every addition needs a
justification in the PR.

`--workers 1` is deliberate: SQLite permits one writer, and multiple uvicorn workers would produce
`database is locked` errors under concurrent writes. One worker is ample for one user, and it also
means the APScheduler jobs run exactly once rather than once per worker.

---

## 2. Layering

```
   HTTP
    │
    ▼
┌─────────────────────────────────────────────────────────┐
│  api/v1/*.py        ROUTERS                             │
│  • parse & validate via schemas/                        │
│  • resolve dependencies (session, current_user)         │
│  • call ONE service function                            │
│  • serialise the result                                 │
│  • NO business logic, NO queries, NO branching on data  │
└───────────────────────┬─────────────────────────────────┘
                        ▼
┌─────────────────────────────────────────────────────────┐
│  services/*.py      BUSINESS LOGIC                      │
│  • all rules, all invariants, all transactions          │
│  • raises domain errors (core/errors.py)                │
│  • takes a Session; NEVER a Request, Response or Header │
│  • callable from a test, a script, or a cron job        │
└───────────────────────┬─────────────────────────────────┘
                        ▼
┌─────────────────────────────────────────────────────────┐
│  models/*.py        SQLModel TABLES — shape only        │
│  db/*.py            engine, session, seed               │
└─────────────────────────────────────────────────────────┘
```

**The rule that keeps this honest:** `services/` must not import from `api/`. It is enforced in CI:

```toml
# pyproject.toml — import-linter
[[tool.importlinter.contracts]]
name = "Layers"
type = "layers"
layers = ["app.api", "app.services", "app.models"]
```

A service that needs the request's IP or headers is a service that has leaked HTTP into the domain.
Pass the value in as an argument instead.

### Why `models/` and `schemas/` are separate despite SQLModel

SQLModel lets one class be both table and DTO. That is a trap. The table represents storage; the
schema represents the wire contract. They diverge immediately:

| Concern | `models.Expense` | `schemas.ExpenseCreate` |
| --- | --- | --- |
| `user_id` | Required column | Absent — derived from the token, never client-supplied |
| `deleted_at` | Column | Absent — deletion is an endpoint, not a field |
| `amount_minor` | `int` | `int` with `gt=0` and a custom message |
| `id` | Server-visible | Client-supplied, `format: uuid` |

Sharing one class would let a client set `user_id` by including it in a request body — a
mass-assignment vulnerability that is trivially avoided by having two classes.

---

## 3. Request lifecycle

```
Request
  │
  ├─ RequestIdMiddleware       generate/propagate X-Request-ID
  ├─ LoggingMiddleware         structured start/end log, duration (NFR-100)
  ├─ CORSMiddleware            explicit allowlist, never "*" (NFR-049)
  ├─ RateLimitMiddleware       token bucket per client (NFR-045)
  │
  ├─ Depends(get_session)      one Session per request, closed in finally
  ├─ Depends(get_current_user) decode JWT → user, or 401
  ├─ Depends(idempotency)      replay-or-record for mutating routes
  │
  ├─ Router handler ─► Service ─► DB
  │
  └─ ExceptionHandlers         DomainError → ErrorResponse (guide §4)
Response
```

### Idempotency dependency

```python
async def idempotent(
    request: Request,
    session: Session = Depends(get_session),
    user: User = Depends(get_current_user),
    key: str | None = Header(None, alias="Idempotency-Key"),
) -> IdempotencyContext:
    if key is None:
        return IdempotencyContext(key=None)

    body_hash = sha256(await request.body()).hexdigest()
    existing = session.get(IdempotencyKey, key)

    if existing:
        if existing.request_hash != body_hash:
            # Same key, different body: a client bug, not a retry.
            # Accepting it silently would hide a lost write.
            raise ConflictError("IDEMPOTENCY_KEY_REUSE", "Key already used with a different body")
        raise ReplayResponse(existing.response_status, json.loads(existing.response_body))

    return IdempotencyContext(key=key, request_hash=body_hash)
```

`ReplayResponse` is an exception, not a return value — it must short-circuit before the handler
body runs, and an exception is the only mechanism a FastAPI dependency has to do that.

---

## 4. Transactions

**One transaction per request, owned by the service, committed once at the end.**

```python
def create_expense(session: Session, user_id: str, data: ExpenseCreate,
                   idem: IdempotencyContext) -> ExpenseWriteResult:
    existing = session.get(Expense, data.id)
    if existing:
        if not _matches(existing, data):
            raise ConflictError("IDEMPOTENCY_KEY_REUSE", "Id exists with different content")
        return ExpenseWriteResult(expense=existing, alerts=[])   # 200, not 201 (guide §7)

    expense = Expense(**data.model_dump(), user_id=user_id, source="manual")
    session.add(expense)
    session.flush()                       # assign defaults; still inside the transaction

    alerts = evaluate_after_write(session, user_id,
                                  AffectedScope(data.category_id, data.spent_on))

    if idem.key:
        _record_idempotency(session, idem, 201, result)

    session.commit()                      # ← the ONLY commit
    return ExpenseWriteResult(expense=expense, alerts=alerts)
```

The expense, the alert ledger rows and the idempotency record commit **together**. If alert
evaluation raises, the expense is not written either — and the client retries the whole thing
safely, because the write is idempotent. A partial commit here would produce an expense whose
threshold alert silently never fires.

**SAVEPOINTs** (`session.begin_nested()`) are used in exactly one place: the alert-ledger insert,
where an `IntegrityError` is an expected, meaningful outcome rather than a failure (budget engine
§5.2). Without the SAVEPOINT the `IntegrityError` would poison the outer transaction and take the
expense down with it.

---

## 5. Query design

All hot queries are documented in [03-design/02-data-model.md](../03-design/02-data-model.md) §4.
The rules here:

| Rule | Reason |
| --- | --- |
| Every list query has a covering index and an `EXPLAIN QUERY PLAN` assertion in tests | Prevents a silent full scan appearing when the schema changes |
| Aggregate in SQL, never in Python | `SUM()` over 5,000 rows in SQLite is sub-millisecond; pulling them into Python is not |
| Keyset pagination only | Guide §6 |
| No N+1, ever | Fetch grouped spend once and pass it into the pure engine functions (budget engine §9) |
| No lazy-loaded relationships in response paths | `selectinload` explicitly, so the query count is visible in the code |

**Usage-ordered categories (FR-004):**
```sql
SELECT c.*, COALESCE(u.cnt, 0) AS usage_count_30d
  FROM category c
  LEFT JOIN (
        SELECT category_id, COUNT(*) AS cnt
          FROM expense
         WHERE user_id = :uid AND deleted_at IS NULL
           AND spent_on >= date('now', '-30 days')
         GROUP BY category_id
  ) u ON u.category_id = c.id
 WHERE c.user_id = :uid AND c.archived_at IS NULL
 ORDER BY COALESCE(c.pinned_order, 999), usage_count_30d DESC, c.sort_order;
```
`pinned_order` first, then frequency: an explicit user choice always outranks an inferred one.

**Note search (FR-025)** uses `LIKE '%term%'`, which cannot use an index. Accepted deliberately:
at ~11,000 rows over five years a scan is ~2 ms. FTS5 would be the right answer at 100× the data
and is unjustifiable complexity here. Revisit if the row count ever exceeds ~200k.

---

## 6. Error handling

```python
# core/errors.py
class DomainError(Exception):
    status_code: int = 400
    code: str = "INTERNAL_ERROR"
    def __init__(self, code=None, message="", details=None): ...

class ValidationError(DomainError):  status_code, code = 422, "VALIDATION_ERROR"
class NotFoundError(DomainError):    status_code, code = 404, "NOT_FOUND"
class ConflictError(DomainError):    status_code, code = 409, "CONFLICT"
class ForbiddenError(DomainError):   status_code, code = 403, "FORBIDDEN"
```

```python
@app.exception_handler(DomainError)
async def domain_error_handler(request: Request, exc: DomainError) -> JSONResponse:
    return JSONResponse(
        status_code=exc.status_code,
        content={"error": {
            "code": exc.code,
            "message": exc.message,
            "details": exc.details,
            "request_id": request.state.request_id,
        }},
    )

@app.exception_handler(Exception)
async def unhandled_handler(request: Request, exc: Exception) -> JSONResponse:
    logger.exception("unhandled", extra={"request_id": request.state.request_id})
    return JSONResponse(status_code=500, content={"error": {
        "code": "INTERNAL_ERROR",
        "message": "Something went wrong.",          # never the exception text
        "request_id": request.state.request_id,
    }})
```

The catch-all never leaks the exception string to the client. It goes to the log, correlated by
`request_id`, which is the only thing the user ever sees (guide §4).

---

## 7. Export, backup and restore (F8)

### CSV (FR-110)
Streamed with `StreamingResponse` so a large range never materialises in memory. UTF-8 **BOM**
prepended — without it, Excel on Windows mangles `₹` and every non-ASCII note, which makes the
export useless to the person most likely to open it in Excel.

### Backup (FR-111)
Every table **except `app_user` and `refresh_token`** serialised into one JSON document with
`schema_version`. Excluding them is deliberate and corrects an earlier "every table" instruction:
a backup is a file the user copies to a cloud drive, and including `app_user` would put the
Argon2id password hash there. It would also let a restore overwrite the credentials of the very
account performing it. On restore, `user_id` is forced from the authenticated caller rather than
read from the document — a backup file is client-supplied input and must be treated as such.

Includes soft-deleted rows —
a backup that silently drops tombstones would resurrect deleted expenses on restore.

### Restore (FR-112, FR-113)

```python
def restore(session, user_id, backup: Backup, mode: str, dry_run: bool) -> RestoreResult:
    if backup.schema_version > CURRENT_SCHEMA_VERSION:
        raise ValidationError("SCHEMA_VERSION_UNSUPPORTED",
                              "This backup is from a newer app version.")
    if backup.schema_version < CURRENT_SCHEMA_VERSION:
        backup = migrate_backup(backup, CURRENT_SCHEMA_VERSION)

    plan = _plan_restore(session, user_id, backup, mode)
    if dry_run:
        return RestoreResult(dry_run=True, **plan.counts)      # nothing written

    _write_pre_restore_backup(session)                          # always, no exception
    _apply(session, plan)
    session.commit()
    return RestoreResult(dry_run=False, applied=True, **plan.counts)
```

Three non-negotiables:
1. **Dry run first.** The client must show real counts before committing (API ref §Data).
2. **A pre-restore backup is always taken**, even for `mode: merge`. Restore is the most
   destructive operation in the product and it is used exactly when the user is already in trouble.
3. **Forward migration of old backups.** A backup that cannot be restored after an app update is
   not a backup.

---

## 8. Logging and observability (NFR-100, NFR-046)

```python
logger.info("request.complete", extra={
    "request_id": rid,
    "method": "POST",
    "path": "/api/v1/expenses",
    "status": 201,
    "duration_ms": 23.4,
    "user_id": user.id,
})
```

**Never logged:** amounts, notes, category names, tokens, passwords, request or response bodies
(NFR-046). An expense tracker's logs are a spending diary; treat them as such.

`GET /health` is excluded from access logs. A 60-second poll would otherwise be 99% of the log
volume and bury everything worth reading.

---

## 9. Scheduled jobs (`workers/`)

APScheduler, in-process, started in the FastAPI lifespan. No Celery — there is no queue, no fan-out
and no second machine.

| Job | Schedule | Purpose |
| --- | --- | --- |
| `purge_revisions` | Daily 03:00 | Delete `expense_revision` rows older than 30 days |
| `purge_idempotency` | Daily 03:10 | Delete `idempotency_key` rows older than 7 days |
| `backup_database` | Daily 03:30 | `VACUUM INTO` a timestamped file; keep 14 (NFR-033) |
| `vacuum` | Weekly Sun 04:00 | Reclaim space after purges |

All jobs are **idempotent and safe to run twice**. A missed run is caught by the next one;
`misfire_grace_time` is set so a server that was asleep does not fire a backlog all at once.

No job sends notifications. That is entirely client-side (ADR-006), which is why the backend can be
down for a month without the user noticing (NFR-032).

---

## 10. Configuration (`core/config.py`)

```python
class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_prefix="PAISA_")

    environment: Literal["dev", "test", "prod"] = "dev"
    database_url: str = "sqlite:///./paisa.db"
    jwt_secret: SecretStr
    jwt_algorithm: str = "HS256"
    access_token_ttl_seconds: int = 1800
    refresh_token_ttl_days: int = 60
    cors_origins: list[str] = ["http://localhost:5173", "capacitor://localhost"]
    log_level: str = "INFO"
    backup_dir: Path = Path("./backups")

    @field_validator("jwt_secret")
    @classmethod
    def _reject_weak_secret(cls, v: SecretStr) -> SecretStr:
        s = v.get_secret_value()
        if len(s) < 32 or s in {"changeme", "secret", "dev"}:
            raise ValueError("PAISA_JWT_SECRET must be a strong value of 32+ chars")
        return v
```

`jwt_secret` has **no default**, and the validator rejects weak values (NFR-043). The app refuses
to start rather than run insecurely — a placeholder default is how development secrets reach
production.

---

## 11. SQLite specifics

```python
@event.listens_for(Engine, "connect")
def _set_sqlite_pragmas(dbapi_conn, _):
    cur = dbapi_conn.cursor()
    cur.execute("PRAGMA journal_mode=WAL")      # readers don't block the writer
    cur.execute("PRAGMA foreign_keys=ON")       # OFF by default — the biggest SQLite footgun
    cur.execute("PRAGMA busy_timeout=5000")     # wait, don't fail, on a brief lock
    cur.execute("PRAGMA synchronous=NORMAL")    # safe with WAL; much faster than FULL
    cur.close()
```

**`PRAGMA foreign_keys=ON` is per-connection and off by default.** Forget it and every
`ON DELETE CASCADE` and FK constraint in the schema silently does nothing — the database will
happily accept orphaned rows and no test will notice until data is already corrupt.

---

## 12. What is deliberately absent

| Not built | Why |
| --- | --- |
| Redis / cache layer | Queries are sub-millisecond on a 5 MB database. A cache would add an invalidation bug class for no gain. |
| Celery / task queue | Four cron jobs, one machine, one user. |
| WebSockets | Nothing is real-time. The client polls on foreground; that is sufficient. |
| Repository pattern over SQLAlchemy | SQLAlchemy is already the abstraction. A second one would be ceremony. |
| Multi-tenancy middleware | One user (A-1). `user_id` columns exist so this stays possible, not so it is pre-built. |
| Server-side rendering | The client is a WebView app. |
