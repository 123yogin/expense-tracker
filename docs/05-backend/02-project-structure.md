# Backend Project Structure

**Doc ID:** BE-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

A file-by-file map. Every file has one responsibility; if you cannot state it in one line, split it.

---

## 1. Tree

```
backend/
├── app/
│   ├── __init__.py
│   ├── main.py                     FastAPI app, lifespan, middleware. No logic.
│   │
│   ├── api/
│   │   ├── __init__.py
│   │   ├── deps.py                 shared Depends: session, current_user, idempotency
│   │   └── v1/
│   │       ├── __init__.py
│   │       ├── router.py           aggregates every router below
│   │       ├── health.py           GET /health
│   │       ├── auth.py             login, refresh, logout
│   │       ├── expenses.py         CRUD + summary
│   │       ├── categories.py       CRUD + archive
│   │       ├── plans.py            CRUD + current + copy
│   │       ├── budgets.py          CRUD + status
│   │       ├── reminders.py        list + put
│   │       ├── insights.py         weekly
│   │       ├── settings.py         get + patch
│   │       ├── sync.py             push, pull, alerts
│   │       └── data.py             export, backup, restore
│   │
│   ├── services/                   ← ALL business logic
│   │   ├── __init__.py
│   │   ├── expense_service.py      create/update/delete, idempotency, revisions
│   │   ├── category_service.py     CRUD, archive rules, usage ranking
│   │   ├── plan_engine.py          allocations, safe-to-spend, rollover, copy, overlap
│   │   ├── budget_engine.py        periods, thresholds, alert ledger
│   │   ├── insight_service.py      weekly aggregation
│   │   ├── sync_service.py         batch apply, LWW, tombstones
│   │   ├── data_service.py         csv, backup, restore
│   │   └── auth_service.py         hashing, tokens, rotation, reuse detection
│   │
│   ├── models/                     SQLModel tables — shape only, no methods
│   │   ├── __init__.py             re-exports so Alembic autogenerate sees every table
│   │   ├── base.py                 TimestampMixin, UUIDPrimaryKey
│   │   ├── user.py                 app_user
│   │   ├── category.py             category
│   │   ├── expense.py              expense, expense_revision
│   │   ├── plan.py                 plan, plan_allocation
│   │   ├── budget.py               budget, alert_event
│   │   ├── reminder.py             reminder
│   │   ├── settings.py             settings
│   │   └── system.py               idempotency_key, refresh_token, schema_meta
│   │
│   ├── schemas/                    Pydantic DTOs — the wire contract
│   │   ├── __init__.py
│   │   ├── common.py               ErrorResponse, Page, Warning, MinorAmount
│   │   ├── auth.py
│   │   ├── expense.py              ExpenseCreate/Update/Read/WriteResult/Summary
│   │   ├── category.py
│   │   ├── plan.py                 + EnvelopeStatus, PlanStatus
│   │   ├── budget.py               + BudgetStatus, AlertEvent
│   │   ├── reminder.py
│   │   ├── insight.py
│   │   ├── settings.py
│   │   ├── sync.py                 SyncOperation, SyncPushResult, SyncPullResult
│   │   └── data.py                 Backup, RestoreResult
│   │
│   ├── db/
│   │   ├── __init__.py
│   │   ├── engine.py               engine + PRAGMAs (backend design §11)
│   │   ├── session.py              get_session dependency
│   │   └── seed.py                 default categories, first-run settings
│   │
│   ├── core/
│   │   ├── __init__.py
│   │   ├── config.py               Settings (pydantic-settings)
│   │   ├── version.py              __version__ — single source, checked by CI
│   │   ├── security.py             argon2, JWT encode/decode
│   │   ├── errors.py               DomainError hierarchy
│   │   ├── logging.py              structlog JSON config
│   │   ├── middleware.py           request id, logging, rate limit
│   │   ├── ids.py                  uuid7()
│   │   └── time.py                 utcnow(), today_local(), week_bounds()
│   │
│   └── workers/
│       ├── __init__.py
│       ├── scheduler.py            APScheduler setup, started in lifespan
│       └── jobs.py                 purge_revisions, purge_idempotency, backup, vacuum
│
├── alembic/
│   ├── env.py
│   ├── script.py.mako
│   └── versions/
│       └── 0001_initial_schema.py
│
├── tests/
│   ├── conftest.py                 fixtures: engine, session, client, seeded user
│   ├── factories.py                test data builders
│   ├── fixtures/
│   │   └── engine_cases.json       SHARED with the frontend (budget engine §8)
│   ├── unit/
│   │   ├── test_budget_engine.py
│   │   ├── test_plan_engine.py
│   │   ├── test_time.py            week_bounds across all 7 week starts
│   │   └── test_money.py
│   ├── integration/
│   │   ├── test_expenses_api.py
│   │   ├── test_idempotency.py
│   │   ├── test_plans_api.py
│   │   ├── test_budgets_api.py
│   │   ├── test_sync.py
│   │   └── test_data_api.py
│   └── contract/
│       └── test_openapi_matches_spec.py    fails on drift from docs/04-api/openapi.yaml
│
├── alembic.ini
├── pyproject.toml                  deps, ruff, mypy, pytest, import-linter config
├── requirements.txt                pinned, generated from pyproject
├── Dockerfile
├── .env.example
└── README.md
```

---

## 2. Responsibilities, file by file

### `main.py` — assembly only
```python
@asynccontextmanager
async def lifespan(app: FastAPI):
    configure_logging(settings.log_level)
    init_db()                       # PRAGMAs, create engine
    seed_if_empty()                 # default categories on first run
    scheduler = start_scheduler()
    yield
    scheduler.shutdown(wait=False)

app = FastAPI(title="Paisa API", version=__version__, lifespan=lifespan,
              docs_url="/docs" if settings.environment != "prod" else None)

app.add_middleware(RequestIdMiddleware)
app.add_middleware(LoggingMiddleware)
app.add_middleware(RateLimitMiddleware)
app.add_middleware(CORSMiddleware, allow_origins=settings.cors_origins,
                   allow_credentials=True, allow_methods=["*"], allow_headers=["*"])

app.include_router(api_v1_router, prefix="/api/v1")
register_exception_handlers(app)
```
Interactive docs are disabled in production: the schema describes every endpoint and is not
something a self-hosted single-user deployment needs to publish.

### `api/deps.py`
```python
def get_session() -> Iterator[Session]: ...
def get_current_user(token = Depends(oauth2), session = Depends(get_session)) -> User: ...
def idempotent(...) -> IdempotencyContext: ...            # backend design §3
```
Everything shared across routers, and nothing else.

### `api/v1/expenses.py` — the shape every router follows
```python
router = APIRouter(prefix="/expenses", tags=["expenses"])

@router.post("", response_model=ExpenseWriteResult, status_code=201)
def create_expense(
    body: ExpenseCreate,
    session: Session = Depends(get_session),
    user: User = Depends(get_current_user),
    idem: IdempotencyContext = Depends(idempotent),
) -> ExpenseWriteResult:
    return expense_service.create(session, user.id, body, idem)
```
One line of body. If a router grows an `if`, that `if` belongs in the service.

### `core/time.py` — every date decision in one file
```python
def utcnow() -> datetime: ...
def today_local(tz: str) -> date: ...
def week_bounds(on: date, week_start: int) -> tuple[date, date]: ...   # engine §2.1
def month_bounds(on: date) -> tuple[date, date]: ...
def period_key(period_type: str, start: date, week_start: int) -> str: ...
def days_left(period_end: date, today: date) -> int: ...
```
Centralised because date bugs are the second-largest bug family in a budgeting app (money is
first), and both are eliminated by having exactly one implementation to test.

### `core/ids.py`
```python
def uuid7() -> str:
    """Time-ordered UUIDv7 as a canonical lowercase string (ADR-004)."""
```
Server-side generation exists only for server-created rows (seed data, auto-created budgets).
Client-supplied ids are accepted as-is.

### `models/__init__.py`
```python
from app.models.user import AppUser
from app.models.expense import Expense, ExpenseRevision
# … every table …
__all__ = ["AppUser", "Expense", "ExpenseRevision", ...]
```
This file exists for one reason: Alembic's `--autogenerate` only sees tables that have been
imported. A table missing from here silently never gets a migration — and the failure appears
much later, as a missing-table error in production.

---

## 3. Naming conventions

| Thing | Convention | Example |
| --- | --- | --- |
| Module | `snake_case`, singular | `expense_service.py` |
| Table class | `PascalCase`, singular | `Expense`, `PlanAllocation` |
| Table name | `snake_case`, singular | `expense`, `plan_allocation` |
| Schema class | `<Entity><Action>` | `ExpenseCreate`, `ExpenseUpdate`, `ExpenseRead` |
| Service function | Verb-first | `create`, `list_for_period`, `evaluate_after_write` |
| Money field | `*_minor` | `amount_minor`, `limit_minor` |
| Date field | `*_on` / `*_start` / `*_end` | `spent_on`, `period_start` |
| Timestamp field | `*_at` | `created_at`, `fired_at` |
| Boolean field | `is_*` / `has_*` | `is_active`, `is_fixed` |
| Test | `test_<unit>_<scenario>_<expected>` | `test_week_bounds_sunday_start_returns_sun_to_sat` |

Singular table names are a deliberate choice: `expense.category_id` reads as a fact about one row,
which is what a row is.

---

## 4. `pyproject.toml` essentials

```toml
[tool.ruff]
line-length = 100
target-version = "py312"

[tool.ruff.lint]
select = ["E", "F", "I", "N", "UP", "B", "C90", "S", "T20", "RUF"]
ignore = ["S101"]                       # assert is fine in tests
[tool.ruff.lint.mccabe]
max-complexity = 10                     # NFR-085

[tool.mypy]
python_version = "3.12"
strict = true
[[tool.mypy.overrides]]
module = ["app.services.*", "app.models.*", "app.core.*"]
disallow_any_explicit = true            # NFR-080

[tool.pytest.ini_options]
addopts = "-q --cov=app --cov-report=term-missing --cov-fail-under=70"
testpaths = ["tests"]

[tool.coverage.report]
exclude_lines = ["pragma: no cover", "if TYPE_CHECKING:"]

[[tool.importlinter.contracts]]
name = "Layers"
type = "layers"
layers = ["app.api", "app.services", "app.models"]
```

`T20` bans `print()`. Structured logging or nothing — a stray `print` in a service is how an
amount ends up in a log file, violating NFR-046.

---

## 5. Test organisation

| Directory | Scope | Speed | DB |
| --- | --- | --- | --- |
| `tests/unit/` | Pure functions: engines, time, money | <1 ms each | none |
| `tests/integration/` | Router → service → DB | ~10 ms each | in-memory SQLite |
| `tests/contract/` | Generated OpenAPI vs `docs/04-api/openapi.yaml` | one test | none |

```python
# tests/contract/test_openapi_matches_spec.py
def test_generated_schema_matches_committed_spec():
    generated = app.openapi()
    committed = yaml.safe_load(Path("../docs/04-api/openapi.yaml").read_text())
    diff = diff_openapi(committed, generated)
    assert not diff, f"openapi.yaml has drifted from the implementation:\n{diff}"
```

This single test is what makes the spec trustworthy enough to generate the frontend client from
(guide §1). Without it, the spec becomes documentation — which is to say, wrong within a month.

**In-memory SQLite for integration tests, with the same PRAGMAs as production.** Testing against a
different engine (or with `foreign_keys=OFF`) means FK violations only surface in production.

---

## 6. Adding a new endpoint — the checklist

1. Add the path and schemas to `docs/04-api/openapi.yaml` **first**
2. Add/extend the Pydantic schema in `app/schemas/`
3. Write the service function in `app/services/` with its unit tests
4. Add the thin router in `app/api/v1/`
5. Add an integration test
6. Regenerate the frontend client (`npm run gen:api`)
7. Confirm `tests/contract/` passes — no drift
8. Update `docs/04-api/02-api-reference.md` and the RTM row

Steps 1 and 7 are what stop the spec from rotting. They are also the two most tempting to skip.
