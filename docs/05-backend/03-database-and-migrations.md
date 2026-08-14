# Database & Migrations

**Doc ID:** BE-003 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Depends on:** ADR-002 · **Schema:** [03-design/02-data-model.md](../03-design/02-data-model.md)

---

## 1. SQLite configuration

```python
# app/db/engine.py
engine = create_engine(
    settings.database_url,
    connect_args={"check_same_thread": False},
    pool_pre_ping=True,
)

@event.listens_for(Engine, "connect")
def _set_pragmas(dbapi_conn, _record):
    cur = dbapi_conn.cursor()
    cur.execute("PRAGMA journal_mode=WAL")
    cur.execute("PRAGMA foreign_keys=ON")
    cur.execute("PRAGMA busy_timeout=5000")
    cur.execute("PRAGMA synchronous=NORMAL")
    cur.execute("PRAGMA temp_store=MEMORY")
    cur.close()
```

| PRAGMA | Value | Why it matters here |
| --- | --- | --- |
| `journal_mode` | `WAL` | Readers never block the writer. The sync endpoint can read while a write commits. Survives across connections once set. |
| `foreign_keys` | `ON` | **Off by default, per connection.** Without it every FK and `ON DELETE CASCADE` in the schema is decorative. |
| `busy_timeout` | `5000` | Wait 5 s for a lock instead of instantly raising `database is locked`. |
| `synchronous` | `NORMAL` | Safe in WAL mode (a crash can lose the last transaction, not the database). `FULL` is ~3× slower for no benefit at this scale. |
| `temp_store` | `MEMORY` | Sorts and temp b-trees stay in RAM. |

**`foreign_keys=ON` is the one to never forget.** It is set per connection, so a script that opens
its own connection without it can happily insert orphans that the app can never clean up.

### Concurrency

SQLite allows one writer at a time. Consequences, all acceptable under assumption A-1:

- Run uvicorn with `--workers 1`. Multiple workers would produce lock contention and would also run
  the APScheduler jobs once per worker.
- `busy_timeout` absorbs the rare overlap between a request and a background job.
- If this ever becomes multi-user, switch `DATABASE_URL` to Postgres — no query changes required
  (NFR-093), because nothing SQLite-specific has leaked past `engine.py`.

---

## 2. Alembic setup

```ini
# alembic.ini
[alembic]
script_location = alembic
file_template = %%(rev)s_%%(slug)s
sqlalchemy.url =                  ; intentionally empty — injected from settings in env.py
```

```python
# alembic/env.py
from app.core.config import settings
from app.models import *                     # noqa: F403 — registers every table

config.set_main_option("sqlalchemy.url", settings.database_url)
target_metadata = SQLModel.metadata

def run_migrations_online() -> None:
    connectable = create_engine(settings.database_url)
    with connectable.connect() as connection:
        context.configure(
            connection=connection,
            target_metadata=target_metadata,
            render_as_batch=True,            # ← REQUIRED for SQLite
            compare_type=True,
            compare_server_default=True,
        )
        with context.begin_transaction():
            context.run_migrations()
```

`render_as_batch=True` makes autogenerate emit `batch_alter_table` blocks. Without it, any
migration that alters or drops a column produces SQL that SQLite cannot execute — and it will pass
review, because it looks like perfectly normal Alembic.

`from app.models import *` is why `models/__init__.py` must re-export every table (project
structure §2). A table not imported here is invisible to autogenerate.

---

## 3. Migration workflow

```bash
# 1. Change the SQLModel table in app/models/
# 2. Generate
alembic revision --autogenerate -m "add merchant to expense"

# 3. READ THE GENERATED FILE. Every time. Autogenerate is a first draft.
# 4. Preview the SQL without touching the database
alembic upgrade head --sql

# 5. Apply
alembic upgrade head

# 6. Verify the downgrade actually works
alembic downgrade -1 && alembic upgrade head
```

**Step 3 is not optional.** Autogenerate reliably gets wrong:
- Column renames — it emits `drop` + `add`, which silently destroys the data
- Server defaults and `CHECK` constraints
- Index changes on SQLite
- Anything involving a partial index (`WHERE deleted_at IS NULL`)

**Step 6 catches the migration you can never roll back**, at the only time it is cheap to find out.

### Rules

| Rule | Reason |
| --- | --- |
| Every schema change is a revision. No manual `ALTER`, in any environment. | The migration history is the schema's only truth |
| Add columns nullable or with a default | An existing table cannot gain a `NOT NULL` column without one |
| Backfill in a *separate* revision from the `ADD COLUMN` | Keeps each step independently reversible |
| Dropping a column takes two releases: stop writing, then drop | An old client version still in the field will send the field |
| Every revision has a working `downgrade()` or a comment stating why it is one-way | You will need it at 1am, once |
| Renames are `add` + backfill + (later) `drop`, never a rename | Autogenerate turns a rename into data loss |
| Use `op.batch_alter_table` for every alteration to an existing table | SQLite requires it |

```python
def upgrade() -> None:
    with op.batch_alter_table("expense") as batch:
        batch.add_column(sa.Column("merchant", sa.Text(), nullable=True))

def downgrade() -> None:
    with op.batch_alter_table("expense") as batch:
        batch.drop_column("merchant")
```

### How batch mode actually works

For an alteration, SQLite cannot modify a column in place, so Alembic:
1. Creates a new table with the target schema
2. Copies every row across
3. Drops the original
4. Renames the new table into place

Two consequences worth knowing before you need them:
- **It is O(rows).** At ~11,000 rows this is milliseconds. It would not be at 10 million.
- **Indexes and constraints must be re-declared** in the batch block, or they are lost in the copy.
  Always verify with `.schema expense` after a batch migration.

---

## 4. The initial migration

`0001_initial_schema.py` creates all 12 tables, every index from the data model, and seeds:

```python
def upgrade() -> None:
    op.create_table("app_user", ...)
    op.create_table("category", ...)
    op.create_table("expense", ...)
    # … all tables …

    # Partial indexes — autogenerate will NOT produce these; they are hand-written
    op.execute("""
        CREATE INDEX ix_expense_user_spent ON expense(user_id, spent_on DESC)
        WHERE deleted_at IS NULL
    """)
    op.execute("""
        CREATE UNIQUE INDEX ux_alert_dedupe
        ON alert_event(budget_id, period_key, threshold_pct)
    """)
    op.execute("""
        CREATE UNIQUE INDEX ux_budget_user_cat_period
        ON budget(user_id, ifnull(category_id, 'OVERALL'), period_type)
        WHERE deleted_at IS NULL AND is_active = 1
    """)

    op.execute("INSERT INTO schema_meta (key, value) VALUES ('schema_version', '1')")
```

The three hand-written indexes are the ones enforcing correctness rather than speed:
`ux_alert_dedupe` **is** the no-duplicate-notification guarantee (ADR-011), and
`ux_budget_user_cat_period` is what makes "am I over budget?" have exactly one answer.

Seed data (the 9 default categories, the settings row) goes in `app/db/seed.py` and runs at
first-run in lifespan — **not in a migration**. Migrations are schema; data seeding is application
behaviour, and mixing them makes a fresh test database depend on migration history.

---

## 5. Schema versioning for backups

`schema_meta.schema_version` is an integer that increments **only when the backup format changes**,
which is far less often than the Alembic revision changes.

| App version | Alembic head | `schema_version` | Backup compatible with |
| --- | --- | --- | --- |
| 1.0.0 | `0001` | 1 | 1.x |
| 1.1.0 | `0004` | 1 | 1.x — additive columns only |
| 2.0.0 | `0009` | 2 | 2.x, with forward migration from 1 |

```python
def migrate_backup(backup: Backup, target: int) -> Backup:
    """Forward-migrate an old backup document. Never backward."""
    while backup.schema_version < target:
        backup = BACKUP_MIGRATIONS[backup.schema_version](backup)
    return backup
```

Restoring a *newer* backup is refused outright (FR-113). Guessing at a schema you have never seen
is how a restore corrupts data that was previously fine.

---

## 6. Backup and restore

### Automated (nightly, `workers/jobs.py`)

```python
def backup_database() -> Path:
    ts = utcnow().strftime("%Y%m%dT%H%M%SZ")
    target = settings.backup_dir / f"paisa-{ts}.db"
    with engine.connect() as conn:
        conn.exec_driver_sql(f"VACUUM INTO '{target}'")   # atomic, consistent
    _prune_backups(keep=14)
    return target
```

**`VACUUM INTO` rather than `cp`.** A plain file copy of a live SQLite database in WAL mode can
capture a torn state — the `.db` without its matching `-wal`. `VACUUM INTO` produces a fully
consistent, defragmented single file while the database stays online. It is the only correct way to
back up SQLite without stopping the server.

Retention: 14 daily files ≈ 70 MB at year five. Copy `backup_dir` to a synced folder for offsite.

### Pre-migration backup (NFR-103)

```bash
# scripts/migrate.sh — the ONLY sanctioned way migrations run in production
set -euo pipefail
python -c "from app.workers.jobs import backup_database; print(backup_database())"
alembic upgrade head
```

Docker entrypoint calls this script, never `alembic upgrade head` directly. A failed migration on
the only copy of five years of spending data is an unrecoverable outcome, and it costs one second
to make it recoverable.

### Manual restore

```bash
sudo systemctl stop paisa            # stop writers first
cp backups/paisa-20260814T033000Z.db data/paisa.db
rm -f data/paisa.db-wal data/paisa.db-shm     # stale WAL from the old file
sudo systemctl start paisa
curl -s localhost:8000/api/v1/health | jq
```

Deleting the stale `-wal` and `-shm` is essential: SQLite will otherwise try to apply the previous
database's write-ahead log to the restored file.

---

## 7. Integrity checks

```python
def verify_integrity(session: Session) -> list[str]:
    problems = []

    if (r := session.exec(text("PRAGMA integrity_check")).first())[0] != "ok":
        problems.append(f"integrity_check: {r[0]}")

    if fk := session.exec(text("PRAGMA foreign_key_check")).all():
        problems.append(f"foreign_key_check: {len(fk)} violations")

    # Domain invariants that no constraint can express
    if session.exec(text("SELECT COUNT(*) FROM expense WHERE amount_minor <= 0")).one()[0]:
        problems.append("expenses with non-positive amounts")

    if session.exec(text("""
        SELECT COUNT(*) FROM plan a JOIN plan b
          ON a.id < b.id AND a.user_id = b.user_id
         AND a.deleted_at IS NULL AND b.deleted_at IS NULL
         AND a.period_start <= b.period_end AND a.period_end >= b.period_start
    """)).one()[0]:
        problems.append("overlapping plan periods")

    return problems
```

Run after every restore and in the nightly job. The overlapping-plan check exists because FR-058 is
enforced in application code (data model §3.3) and application code can be bypassed by a restore,
a manual fix, or a bug.

---

## 8. Performance verification

Every hot query has an `EXPLAIN QUERY PLAN` assertion, so a missing index fails a test rather than
degrading silently:

```python
def test_expense_list_uses_index(session):
    plan = session.exec(text("""
        EXPLAIN QUERY PLAN
        SELECT * FROM expense
         WHERE user_id = 'u1' AND deleted_at IS NULL
           AND spent_on BETWEEN '2026-08-10' AND '2026-08-16'
         ORDER BY spent_on DESC LIMIT 50
    """)).all()
    detail = " ".join(row[-1] for row in plan)
    assert "ix_expense_user_spent" in detail
    assert "SCAN" not in detail, f"full scan detected: {detail}"
```

The `assert "SCAN" not in detail` is the valuable half. A query can use an index for filtering and
still scan for sorting, and that is exactly the regression that appears when someone adds an
`ORDER BY` column six months from now.

---

## 9. Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `database is locked` | Another writer, or WAL not enabled | Confirm `journal_mode=WAL`, `--workers 1`, `busy_timeout` |
| FK constraints not enforced | `foreign_keys` off on that connection | Verify the `connect` event listener is registered before any engine use |
| Migration works in CI, fails in prod | `render_as_batch` missing, or Postgres in CI vs SQLite in prod | Use SQLite in CI too; keep `render_as_batch=True` |
| Autogenerate produces an empty migration | Table not imported in `models/__init__.py` | Add the re-export |
| Autogenerate wants to drop an index every time | Hand-written partial index Alembic cannot introspect | Add it to `exclude` in `env.py`'s `include_object` |
| `.db` file grows after deletes | Freed pages are not returned to the OS | Weekly `VACUUM` job (backend design §9) |
| Restored DB has yesterday's data | Stale `-wal` applied over the restored file | Delete `-wal` and `-shm` before starting |
