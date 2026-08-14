# Budget & Plan Engine Design

**Doc ID:** DES-005 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Implements:** F4 (FR-050–060), F5 (FR-061–070) · **Depends on:** ADR-005, ADR-008, ADR-009, ADR-011

This engine is implemented **twice** — once in Python (`app/services/budget_engine.py`,
`plan_engine.py`) and once in TypeScript (`src/lib/budget.ts`) — because the client must evaluate
budgets offline (FR-070). Both implementations are pure functions over the same inputs, and both
are tested against **the same fixture table in §8**. If the two ever disagree, that table is the
arbiter.

---

## 1. Domain vocabulary

| Term | Definition |
| --- | --- |
| **Period** | An inclusive date range `[start, end]` in local calendar dates |
| **Plan** | One period's intent: expected income + allocations |
| **Allocation / envelope** | A per-category amount set aside within a plan |
| **Effective envelope** | `allocated_minor + carried_in_minor` — what is actually available |
| **Budget** | A standing per-period limit, independent of any plan (ADR-009) |
| **Spend** | `SUM(amount_minor)` of non-deleted expenses in the period, optionally per category |
| **Threshold** | A percentage of a budget limit at which an alert fires |
| **Period key** | A canonical string identifying a period: `2026-W33` or `2026-08` |
| **Band** | `ok` (<80%) · `warning` (80–99%) · `over` (≥100%) |

---

## 2. Period arithmetic

Every bug in a budgeting app that is not a money bug is a date bug. This section is the single
source of truth for period boundaries.

### 2.1 Weekly periods honour the user's week start (FR-135)

```python
def week_bounds(on: date, week_start: int) -> tuple[date, date]:
    """Inclusive [start, end] of the week containing `on`.

    week_start: ISO weekday that begins the week (1=Mon .. 7=Sun).
    """
    # date.isoweekday(): Mon=1 .. Sun=7
    offset = (on.isoweekday() - week_start) % 7
    start = on - timedelta(days=offset)
    return start, start + timedelta(days=6)
```

The `% 7` is what makes an arbitrary week start work. With `week_start=7` (Sunday) and
`on=Wednesday (3)`: `(3 - 7) % 7 == 3`, so the week began 3 days earlier, on Sunday. Correct.
A naive `on.isoweekday() - week_start` yields `-4` and silently produces a period four days in the
future — a bug that only manifests for non-Monday users, i.e. never in the developer's own testing.

### 2.2 Monthly periods

```python
def month_bounds(on: date) -> tuple[date, date]:
    start = on.replace(day=1)
    last_day = calendar.monthrange(on.year, on.month)[1]
    return start, on.replace(day=last_day)
```
Calendar months, not 30-day windows. `2026-02-01 .. 2026-02-28`. Never `start + 30 days`.

### 2.3 Period keys

```python
def period_key(period_type: str, start: date, week_start: int) -> str:
    if period_type == "weekly":
        # ISO year-week of the period's Thursday — the ISO 8601 rule, which
        # keeps the key stable for weeks that straddle a year boundary.
        thursday = start + timedelta(days=(3 - start.isoweekday() + week_start) % 7)
        iso = thursday.isocalendar()
        return f"{iso.year}-W{iso.week:02d}"
    if period_type == "monthly":
        return f"{start.year}-{start.month:02d}"
    return f"custom-{start.isoformat()}"
```

**Why the Thursday rule:** the week of 2026-12-28 to 2027-01-03 must have exactly one key. Naming
it by `start.year` gives `2026-W53`; naming it by `end.year` gives `2027-W01`. Either is fine
alone, but a mixture across code paths would let the same week hold two ledger identities — and
the same alert would fire twice. ISO 8601 resolves this by the Thursday, so that is the rule.

### 2.4 Days remaining (inclusive of today)

```python
def days_left(period_end: date, today: date) -> int:
    return max(0, (period_end - today).days + 1)
```

**The `+ 1` is load-bearing.** On the last day of a period there is 1 day left, not 0 — you can
still spend today. Without it, safe-to-spend divides by zero on the final day, which is precisely
the day the number matters most.

---

## 3. Plan engine

### 3.1 Plan status computation

```python
@dataclass(frozen=True)
class EnvelopeStatus:
    category_id: str
    allocated_minor: int
    carried_in_minor: int
    effective_minor: int        # allocated + carried
    spent_minor: int
    remaining_minor: int        # max(0, effective - spent)
    overspent_minor: int        # max(0, spent - effective)
    percent: Decimal            # 0..∞, 2dp
    band: Band
    safe_per_day_minor: int     # remaining // days_left, floored at 0


def compute_plan_status(plan, allocations, spend_by_category, today, ) -> PlanStatus:
    left = days_left(plan.period_end, today)
    envelopes = []

    for a in allocations:
        effective = a.allocated_minor + a.carried_in_minor
        spent     = spend_by_category.get(a.category_id, 0)
        remaining = max(0, effective - spent)

        envelopes.append(EnvelopeStatus(
            category_id      = a.category_id,
            allocated_minor  = a.allocated_minor,
            carried_in_minor = a.carried_in_minor,
            effective_minor  = effective,
            spent_minor      = spent,
            remaining_minor  = remaining,
            overspent_minor  = max(0, spent - effective),
            percent          = pct(spent, effective),
            band             = band_for(pct(spent, effective)),
            # floor division: never promise money that isn't there
            safe_per_day_minor = remaining // left if left > 0 else 0,
        ))

    total_allocated = sum(a.allocated_minor for a in allocations)
    total_spent     = sum(e.spent_minor for e in envelopes)

    return PlanStatus(
        period_start     = plan.period_start,
        period_end       = plan.period_end,
        days_left        = left,
        income_minor     = plan.income_minor,
        allocated_minor  = total_allocated,
        unallocated_minor= plan.income_minor - total_allocated,   # may be negative
        over_allocated_minor = max(0, total_allocated - plan.income_minor),
        spent_minor      = total_spent,
        remaining_minor  = max(0, total_allocated - total_spent),
        envelopes        = envelopes,
    )
```

**Three deliberate choices:**

1. **`remaining` is floored at 0, `overspent` is a separate field.** A single signed number forces
   every consumer to re-decide how to render a negative, and someone eventually renders
   `₹-100 remaining` or, worse, `-25 per day`. Two non-negative fields make the wrong rendering
   impossible.
2. **`safe_per_day` uses floor division** (`//`). Rounding up would suggest spending more than
   exists. On the last day, `remaining // 1 == remaining`, which is exactly right.
3. **`unallocated` may be negative** (that is the over-allocation signal, FR-052), while
   `over_allocated_minor` gives the UI the positive magnitude it wants to display.

### 3.2 Over-allocation is a warning, never a block (FR-052)

```python
def validate_plan(plan, allocations) -> list[Warning]:
    warnings = []
    total = sum(a.allocated_minor for a in allocations)
    if total > plan.income_minor:
        warnings.append(Warning(
            code="OVER_ALLOCATED",
            message=f"Over-allocated by {fmt(total - plan.income_minor)}",
            severity="warning",     # NOT "error" — the save proceeds
        ))
    return warnings
```
Rejecting the save would mean the app refuses to record reality when reality is inconvenient.
That is the moment users stop opening a budgeting app.

### 3.3 Overlap guard (FR-058)

```python
def assert_no_overlap(session, user_id, start, end, exclude_plan_id=None) -> None:
    q = select(Plan).where(
        Plan.user_id == user_id,
        Plan.deleted_at.is_(None),
        Plan.period_start <= end,      # classic interval-overlap test:
        Plan.period_end   >= start,    # A.start <= B.end AND A.end >= B.start
    )
    if exclude_plan_id:
        q = q.where(Plan.id != exclude_plan_id)

    if (conflict := session.exec(q).first()):
        raise ConflictError(
            code="PLAN_PERIOD_OVERLAP",
            message=f"A plan already covers {conflict.period_start} to {conflict.period_end}",
            conflict_id=conflict.id,
        )
```
Runs **inside the same transaction as the insert**, with SQLite's write lock held. Checking before
opening a transaction is a TOCTOU race — narrow here (one user), but free to avoid.

`exclude_plan_id` is required for edits (FR-060), otherwise a plan always conflicts with itself.

### 3.4 Rollover (FR-057)

```python
def compute_carry_in(prev_plan, prev_allocations, prev_spend) -> dict[str, int]:
    """Leftover per category from the previous period, if policy = carry."""
    if prev_plan.rollover_policy != "carry":
        return {}
    return {
        a.category_id: leftover
        for a in prev_allocations
        if (leftover := max(0, a.allocated_minor + a.carried_in_minor
                               - prev_spend.get(a.category_id, 0))) > 0
    }
```

**Only positive leftovers carry.** Carrying a *deficit* forward was considered and rejected: it
compounds silently, so a bad week quietly poisons the following three, and the user cannot see why
their envelope is small. Overspend is shown in the period where it happened and then closed out.

Carried amounts are stored in `plan_allocation.carried_in_minor` at plan-creation time — a
**snapshot, not a live computation**. Editing a past plan therefore does not retroactively change
the current period's envelopes. A live computation would make this week's budget change whenever
you corrected last week's typo, which is indefensible.

### 3.5 Copy-forward (FR-053, FR-054)

```python
def copy_plan(source: Plan, allocations, new_start: date, carry: dict[str, int]) -> PlanDraft:
    length = (source.period_end - source.period_start).days
    return PlanDraft(
        period_start = new_start,
        period_end   = new_start + timedelta(days=length),   # preserve period length
        period_type  = source.period_type,
        income_minor = source.income_minor,
        rollover_policy = source.rollover_policy,
        allocations = [
            AllocationDraft(
                category_id      = a.category_id,
                allocated_minor  = a.allocated_minor,   # fixed and variable alike
                carried_in_minor = carry.get(a.category_id, 0),
                is_fixed         = a.is_fixed,
                creates_budget   = a.creates_budget,
            )
            for a in allocations
            if not is_archived(a.category_id)          # skip archived categories
        ],
    )
```
`is_fixed` (FR-054) does not change what copy does — it changes what the **UI** does: fixed rows
are shown collapsed and marked 📌, so the user's attention goes only to the variable ones. That is
the whole point: reduce a weekly planning session to editing two or three numbers.

### 3.6 Mid-period edits (FR-060)

Editing a plan changes allocations only. It never touches expenses, and it never recomputes
`carried_in_minor` (that was snapshotted at creation, §3.4). After any edit, budgets derived from
allocations are re-synced (§4.4) and the alert ledger is re-evaluated (§5.3) — because raising an
envelope should re-arm a threshold that is no longer crossed.

---

## 4. Budget engine

### 4.1 Status computation

```python
def compute_budget_status(budget, spend_minor: int, today: date, week_start: int) -> BudgetStatus:
    start, end = (week_bounds(today, week_start) if budget.period_type == "weekly"
                  else month_bounds(today))

    percent = pct(spend_minor, budget.limit_minor)
    return BudgetStatus(
        budget_id      = budget.id,
        period_key     = period_key(budget.period_type, start, week_start),
        period_start   = start,
        period_end     = end,
        limit_minor    = budget.limit_minor,
        spent_minor    = spend_minor,
        remaining_minor= max(0, budget.limit_minor - spend_minor),
        overspent_minor= max(0, spend_minor - budget.limit_minor),
        percent        = percent,
        band           = band_for(percent),
        days_left      = days_left(end, today),
    )
```

### 4.2 Percentage and bands

```python
TWO_DP = Decimal("0.01")

def pct(spent: int, limit: int) -> Decimal:
    """Integer minor units in, Decimal percentage out. Never a float.

    Always quantized to 2dp, including the zero-limit case: the API contract types
    Percent as a string matching ^-?\\d+\\.\\d{2}$, and a bare Decimal(0) serialises
    as "0", which fails that pattern.
    """
    if limit <= 0:
        return Decimal("0.00")                  # a zero-limit budget is never 'over'
    return (Decimal(spent) * 100 / Decimal(limit)).quantize(TWO_DP)

def band_for(percent: Decimal) -> Band:
    if percent >= 100: return "over"
    if percent >= 80:  return "warning"
    return "ok"
```

`Decimal`, not `float`, for the percentage: comparing `79.99999999` against a threshold of `80`
decides whether a notification fires, and floating point makes that comparison unreliable at
exactly the boundary the whole feature is built around. The band thresholds are display-only
constants; the *alert* thresholds are per-budget (FR-063).

### 4.3 Escalation beyond 100% (FR-065)

```python
def effective_thresholds(configured: list[int], percent: Decimal) -> list[int]:
    """Configured thresholds plus capped escalation steps past 100%."""
    out = sorted(set(configured))
    step, count = 125, 0
    while step <= percent and count < 3:        # cap: 125, 150, 175
        out.append(step)
        step += 25
        count += 1
    return sorted(set(out))
```
The cap of 3 exists because someone who is at 400% of a budget does not need sixteen
notifications; they need one, and then silence.

### 4.4 Budget auto-sync from allocations (ADR-009)

When `plan_allocation.creates_budget = 1`, saving a plan upserts a matching budget:

```python
def sync_budgets_from_plan(session, plan, allocations) -> None:
    for a in allocations:
        if not a.creates_budget or a.allocated_minor <= 0:
            continue
        budget = find_active_budget(session, plan.user_id, a.category_id, plan.period_type)
        if budget:
            budget.limit_minor  = a.allocated_minor + a.carried_in_minor
            budget.source_plan_id = plan.id
            budget.updated_at   = utcnow()
        else:
            session.add(Budget(
                id=uuid7(), user_id=plan.user_id, category_id=a.category_id,
                limit_minor=a.allocated_minor + a.carried_in_minor,
                period_type=plan.period_type, thresholds=json.dumps([80, 100]),
                source_plan_id=plan.id,
            ))
```

**Budgets are updated, never deleted, when a plan changes.** Deleting and recreating would cascade
away the `alert_event` rows for the current period (FK `ON DELETE CASCADE`), silently re-arming
every threshold — so editing a plan mid-week would re-fire alerts the user already saw.

---

## 5. Threshold evaluation and the alert ledger

The most correctness-sensitive code in the product.

### 5.1 Evaluation runs on every expense write (FR-066)

```python
def evaluate_after_write(session, user_id, affected: AffectedScope) -> list[AlertEvent]:
    """Called synchronously inside expense create/update/delete."""
    alerts: list[AlertEvent] = []
    settings = get_settings(session, user_id)

    for budget in budgets_covering(session, user_id, affected.category_id, affected.spent_on):
        status = compute_budget_status(
            budget,
            spend_for_budget(session, budget, affected.spent_on, settings.week_start),
            today=affected.spent_on,
            week_start=settings.week_start,
        )
        alerts += reconcile_thresholds(session, budget, status)

    return alerts
```

Note it evaluates for the period containing **`affected.spent_on`**, not today. Back-dating an
expense to last Tuesday must evaluate last week's budget, not this week's. Using `today` here is a
subtle bug that only surfaces when someone catches up on logging — which is exactly when the
reminder feature has just told them to.

### 5.2 Reconcile — fire and re-arm in one pass

```python
def reconcile_thresholds(session, budget, status) -> list[AlertEvent]:
    configured = json.loads(budget.thresholds)
    thresholds = effective_thresholds(configured, status.percent)

    fired = {
        row.threshold_pct: row
        for row in session.exec(
            select(AlertEvent).where(
                AlertEvent.budget_id == budget.id,
                AlertEvent.period_key == status.period_key,
            )
        )
    }

    # --- Re-arm: spend dropped back below a threshold (FR-068) ---
    for t, row in fired.items():
        if status.percent < t:
            session.delete(row)

    # --- Fire: newly crossed thresholds ---
    new_alerts = []
    for t in thresholds:
        if status.percent < t or (t in fired and status.percent >= t):
            continue
        event = AlertEvent(
            id=uuid7(), user_id=budget.user_id, budget_id=budget.id,
            period_key=status.period_key, threshold_pct=t,
            spent_minor_at_fire=status.spent_minor,
            fired_at=utcnow(), source="server", channel="local_notification",
        )
        try:
            with session.begin_nested():        # SAVEPOINT
                session.add(event)
                session.flush()                 # forces the UNIQUE check now
            new_alerts.append(event)
        except IntegrityError:
            # UNIQUE(budget_id, period_key, threshold_pct) — the client already
            # fired this one offline and pushed its ledger row. Correct: skip. (FR-070)
            pass

    return new_alerts
```

**The `begin_nested()` + `IntegrityError` pattern is the dedupe mechanism** (ADR-011), not the
`fired` dict lookup above it. The dict is a fast path; the constraint is the guarantee. Without the
SAVEPOINT, one `IntegrityError` would abort the whole outer transaction and lose the expense that
triggered it — turning a duplicate-notification annoyance into data loss.

### 5.3 Re-arm semantics (FR-068)

| Event | Ledger effect | Notification effect |
| --- | --- | --- |
| Spend crosses 80% | Insert `(budget, period, 80)` | Fire once |
| Spend rises 81% → 95% | No change | Nothing |
| Spend crosses 100% | Insert `(budget, period, 100)` | Fire once |
| Expense deleted, back to 75% | Delete rows for 80 and 100 | Nothing (no "un-alert") |
| Spend crosses 80% again | Insert `(budget, period, 80)` | Fire once |
| New period begins | Old rows remain (different `period_key`) | All thresholds armed afresh |

Deleting an expense never sends a "good news" notification. The alert already did its job at the
moment of spending; a retraction would just be a second interruption.

---

## 6. Worked examples

**Setup:** week Mon 2026-08-10 → Sun 2026-08-16, `week_start=1`, today = Wed 2026-08-12.
Food: allocated ₹4,000 (400000 paise), carried ₹0, spent ₹1,600 (160000).

```
days_left       = (2026-08-16 − 2026-08-12).days + 1 = 4 + 1 = 5
effective_minor = 400000 + 0                         = 400000
remaining_minor = max(0, 400000 − 160000)            = 240000        → ₹2,400
percent         = 160000 × 100 / 400000              = 40.00
band            = ok
safe_per_day    = 240000 // 5                        = 48000         → ₹480/day   ✓ AC-F4.3
```

**Overspent envelope:** allocated ₹2,000, spent ₹2,100.
```
remaining_minor = max(0, 200000 − 210000) = 0
overspent_minor = max(0, 210000 − 200000) = 10000    → ₹100 over
percent         = 105.00 → band "over"
safe_per_day    = 0 // 5 = 0        ← never negative                 ✓ US-044
```

**Last day of the period:** today = Sun 2026-08-16, remaining ₹500.
```
days_left    = (16 − 16).days + 1 = 1        ← the +1 prevents ZeroDivisionError
safe_per_day = 50000 // 1 = 50000  → ₹500     ✓ correct: spend it all today
```

**Threshold sequence (AC-F5.1–5.4):** Food budget ₹4,000, thresholds [80, 100].
```
spend ₹3,100 (77.50%)  → no ledger rows                      → 0 alerts
+₹150  → ₹3,250 (81.25%) → insert (80)                       → 1 alert   ✓ AC-F5.1
+₹350  → ₹3,600 (90.00%) → 80 already fired                  → 0 alerts  ✓ AC-F5.2
+₹450  → ₹4,050 (101.25%)→ insert (100)                      → 1 alert   ✓ AC-F5.3
delete ₹1,050 → ₹3,000 (75.00%) → delete rows 80 and 100     → 0 alerts
+₹250  → ₹3,250 (81.25%) → insert (80)                       → 1 alert   ✓ AC-F5.4
```

---

## 7. Money arithmetic rules (ADR-005)

| Rule | Reason |
| --- | --- |
| All amounts are `int` minor units end to end | Floats cannot represent 0.1 exactly; totals drift |
| Only `Decimal` for percentages, never `float` | Boundary comparisons against thresholds must be exact |
| Division always floors (`//`) for user-facing "safe to spend" | Never promise money that is not there |
| Never sum in the presentation layer | The engine returns totals; the UI formats them |
| Formatting happens once, in `money.ts` / `format.py` | One place to get Indian digit grouping right |

```ts
// src/lib/money.ts
export const toMinor = (rupees: string): number =>
  Math.round(parseFloat(rupees) * 100);          // parse once, at the input boundary

export const formatMinor = (minor: number, symbol = '₹'): string =>
  symbol + (minor / 100).toLocaleString('en-IN', {
    minimumFractionDigits: 0, maximumFractionDigits: 2,
  });
```
`en-IN` grouping is not cosmetic: `₹1,20,000` and `₹120,000` are read differently at a glance by
the person this app is for.

---

## 8. Shared test fixtures — the contract between the two implementations

`tests/fixtures/engine_cases.json` is consumed by **both** the pytest and vitest suites. Adding a
case here obliges both implementations to satisfy it.

```json
[
  { "name": "midweek_food_envelope",
    "input": { "allocated_minor": 400000, "carried_in_minor": 0, "spent_minor": 160000,
               "period_start": "2026-08-10", "period_end": "2026-08-16",
               "today": "2026-08-12", "week_start": 1 },
    "expect": { "remaining_minor": 240000, "overspent_minor": 0, "percent": "40.00",
                "band": "ok", "days_left": 5, "safe_per_day_minor": 48000 } },

  { "name": "overspent_envelope",
    "input": { "allocated_minor": 200000, "carried_in_minor": 0, "spent_minor": 210000,
               "period_start": "2026-08-10", "period_end": "2026-08-16",
               "today": "2026-08-12", "week_start": 1 },
    "expect": { "remaining_minor": 0, "overspent_minor": 10000, "percent": "105.00",
                "band": "over", "days_left": 5, "safe_per_day_minor": 0 } },

  { "name": "last_day_no_division_by_zero",
    "input": { "allocated_minor": 100000, "carried_in_minor": 0, "spent_minor": 50000,
               "period_start": "2026-08-10", "period_end": "2026-08-16",
               "today": "2026-08-16", "week_start": 1 },
    "expect": { "remaining_minor": 50000, "days_left": 1, "safe_per_day_minor": 50000 } },

  { "name": "sunday_week_start",
    "input": { "today": "2026-08-12", "week_start": 7 },
    "expect": { "period_start": "2026-08-09", "period_end": "2026-08-15",
                "period_key": "2026-W33" } },

  { "name": "year_boundary_week_key",
    "input": { "today": "2026-12-30", "week_start": 1 },
    "expect": { "period_start": "2026-12-28", "period_end": "2027-01-03",
                "period_key": "2026-W53" } },

  { "name": "zero_limit_budget_never_over",
    "input": { "limit_minor": 0, "spent_minor": 5000 },
    "expect": { "percent": "0.00", "band": "ok" } },

  { "name": "carried_envelope",
    "input": { "allocated_minor": 250000, "carried_in_minor": 50000, "spent_minor": 0,
               "period_start": "2026-08-10", "period_end": "2026-08-16",
               "today": "2026-08-10", "week_start": 1 },
    "expect": { "effective_minor": 300000, "remaining_minor": 300000,
                "days_left": 7, "safe_per_day_minor": 42857 } }
]
```

---

## 9. Performance

| Operation | Budget | Approach |
| --- | --- | --- |
| Client-side evaluation after a write | ≤30 ms (NFR-007) | Dexie compound-index range query on `[spent_on+category_id]`, then a pure reduce |
| Server-side evaluation | ≤50 ms | Single `GROUP BY` on `ix_expense_user_cat_spent` |
| Plan status for 15 envelopes | ≤20 ms | One grouped spend query, then in-memory joins — never N+1 per category |

The N+1 trap is the realistic failure here: computing spend per envelope inside the loop turns one
query into fifteen. `spend_by_category` is fetched once and passed **in** to `compute_plan_status`
— which is also why that function is pure and trivially testable.
