# Test Strategy

**Doc ID:** QA-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

---

## 1. What this strategy optimises for

A solo project cannot afford a test suite that is slow, flaky, or expensive to maintain. So the
strategy is not "test everything" — it is **test the things whose failure is expensive, at the
cheapest level that can catch them.**

Ranked by cost of failure:

| # | Failure | Cost | Primary defence |
| --- | --- | --- | --- |
| 1 | An expense is lost | Trust destroyed; the product's premise fails (NFR-020) | Chaos suite + idempotency tests |
| 2 | A total or budget number is wrong | Decisions made on false data | Shared-fixture engine tests, both languages |
| 3 | An alert fires twice, or never | The feature is either ignored or absent (FR-064) | Ledger tests + device smoke |
| 4 | Logging becomes slow | The habit dies (SM-1, SM-2) | Device performance smoke |
| 5 | A screen looks wrong | Annoying | Manual review |

Effort is allocated in that order. Row 5 gets no automated coverage on purpose.

---

## 2. The pyramid

```
              ╱╲          Device smoke — ~12 manual cases, per milestone
             ╱  ╲         Real phone. Notifications, permissions, reboot, perf.
            ╱────╲
           ╱ E2E  ╲       ~8 Playwright flows on the web build, every PR
          ╱────────╲
         ╱Integration╲    ~60 tests: router → service → DB, every PR
        ╱────────────╲
       ╱     Unit      ╲  ~200 tests: engines, money, dates, outbox. Every save.
      ╱────────────────╲
```

| Level | Count | Runtime | Where |
| --- | --- | --- | --- |
| Unit (py + ts) | ~200 | <5 s | Local + CI |
| Integration | ~60 | ~20 s | CI |
| Contract | 1 | ~2 s | CI |
| E2E | ~8 | ~90 s | CI |
| Chaos | ~10 | ~30 s | CI |
| Device smoke | ~12 | ~20 min | Manual, per milestone |

Total CI time budget: **under 5 minutes.** Past that, you start skipping it, and a suite you skip
is worse than no suite because it produces false confidence.

---

## 3. Unit tests

### Backend (pytest)

Targets `services/` and `core/` — all pure logic, no I/O.

```python
@pytest.mark.parametrize("case", load_fixtures("engine_cases.json"), ids=lambda c: c["name"])
def test_engine_matches_shared_fixtures(case):
    result = compute_envelope_status(**case["input"])
    for field, expected in case["expect"].items():
        assert getattr(result, field) == expected, f"{case['name']}: {field}"
```

**Coverage gate: `app/services/` ≥85%, overall ≥70%** (NFR-082, NFR-083).

Highest-value unit tests, in order:
1. `budget_engine` threshold sequences — every transition in the worked examples
2. `week_bounds` for **all seven** `week_start` values (the `% 7` bug, engine §2.1)
3. `days_left` on the last day of a period (the `+1`, engine §2.4)
4. `period_key` across a year boundary (the ISO Thursday rule, engine §2.3)
5. Money conversion at boundaries: `0.01`, `0.29`, `99999999.99`

### Frontend (vitest)

Targets `lib/` — money, dates, budget mirror, outbox backoff and coalescing (**≥80%**, NFR-084).

```ts
describe('engine parity', () => {
  const cases = JSON.parse(readFileSync('../backend/tests/fixtures/engine_cases.json', 'utf8'));
  it.each(cases)('$name', (c) => {
    const result = computeEnvelopeStatus(c.input);
    for (const [k, v] of Object.entries(c.expect)) expect(result[k]).toEqual(v);
  });
});
```

**Both suites read the same JSON file** (engine §8). Two implementations of the same maths in two
languages will drift; this makes the drift a red CI run instead of a wrong notification six weeks
later. It is the single highest-leverage test in the project.

---

## 4. Integration tests

Router → service → real (in-memory) SQLite, with production PRAGMAs.

```python
@pytest.fixture
def client(session):
    app.dependency_overrides[get_session] = lambda: session
    with TestClient(app) as c:
        yield c
    app.dependency_overrides.clear()

def test_duplicate_post_is_idempotent(client, auth):
    body = {"id": str(uuid7()), "amount_minor": 25000, "category_id": FOOD, "spent_on": "2026-08-14"}
    r1 = client.post("/api/v1/expenses", json=body, headers={**auth, "Idempotency-Key": body["id"]})
    r2 = client.post("/api/v1/expenses", json=body, headers={**auth, "Idempotency-Key": body["id"]})

    assert r1.status_code == 201
    assert r2.status_code == 200                     # replay, not conflict
    assert r1.json()["expense"] == r2.json()["expense"]
    assert client.get("/api/v1/expenses", headers=auth).json()["items"] == [r1.json()["expense"]]
```

**In-memory SQLite with the same PRAGMAs as production**, particularly `foreign_keys=ON`. Testing
with FKs off means every FK violation is a production-only discovery.

Priorities: idempotency, plan overlap rejection, budget threshold sequences through the API, sync
push partial success, restore dry-run correctness.

---

## 5. Contract test

One test, high value (BE-002 §5):

```python
def test_generated_openapi_matches_committed_spec():
    generated = app.openapi()
    committed = yaml.safe_load(Path("../docs/04-api/openapi.yaml").read_text())
    diff = diff_openapi(committed, generated)
    assert not diff, f"openapi.yaml has drifted:\n{diff}"
```

This is what makes it safe to generate the TypeScript client from the spec. Without it, the spec is
documentation — and documentation is wrong within a month.

---

## 6. Chaos tests — proving NFR-020

NFR-020 ("no expense is ever lost") is a claim, and a claim needs an adversarial test. The full
matrix is in [02-test-cases.md](02-test-cases.md) §Sync; the shape:

```ts
it('survives a kill mid-flight without duplicating or losing', async () => {
  const ids = await createExpensesOffline(50);

  let sent = 0;
  mockFetch.mockImplementation(async (req) => {
    if (++sent === 3) throw new Error('process killed');   // die mid-batch
    return okResponse(req);
  });

  await syncPush().catch(() => {});
  await simulateAppRestart();                              // fresh Dexie, fresh sync engine
  mockFetch.mockImplementation(okResponse);
  await syncPush();

  expect(await serverExpenseIds()).toEqual(new Set(ids));  // exactly 50, no more, no fewer
  expect(await db.outbox.count()).toBe(0);
});
```

Ten such tests, ~30 s. They are the only tests that directly validate the product's core promise.

---

## 7. E2E tests (Playwright, web build)

Eight flows, no more. E2E is the most expensive and most flaky level, so it covers only journeys
that cross several features.

| # | Flow |
| --- | --- |
| 1 | Log an expense; it appears in history with the right day subtotal |
| 2 | Edit an expense; totals update everywhere |
| 3 | Delete with undo; row returns with the same id |
| 4 | Filter history by category; summary recalculates |
| 5 | Create a plan; envelopes show correct safe-to-spend |
| 6 | Create a budget; cross 80%; in-app banner appears |
| 7 | Go offline; log 3 expenses; go online; all 3 sync |
| 8 | Export CSV; verify header and one row |

```ts
test('offline expenses sync when connectivity returns', async ({ page, context }) => {
  await page.goto('/log');
  await context.setOffline(true);

  for (const amt of ['250', '490', '120']) {
    await logExpense(page, amt, 'Food');
  }
  await expect(page.getByTestId('expense-row')).toHaveCount(3);
  await expect(page.getByTestId('offline-indicator')).toBeVisible();

  await context.setOffline(false);
  await expect(page.getByTestId('pending-count')).toHaveText('0', { timeout: 15_000 });
  expect(await apiExpenseCount()).toBe(3);
});
```

**Anti-flake rules:** no `waitForTimeout`, ever; assert on user-visible state, not implementation;
`data-testid` only where a role/label selector is genuinely ambiguous; each test seeds and tears
down its own data.

---

## 8. Device smoke — the one that cannot be automated

**Everything in `src/native/` is untested by CI.** An emulator does not reproduce OEM battery
optimisation, real alarm delivery, haptics, or biometric prompts — which is exactly where this
app's hardest defects live.

Twelve manual cases, run once per milestone on a physical phone. Full list in
[02-test-cases.md](02-test-cases.md) §Device smoke. Summary:

| Area | What is verified |
| --- | --- |
| Performance | Cold start ≤2.0 s; save ≤150 ms; 5,000-row scroll |
| Notifications | Delivery, suppression, dedupe, foreground vs background routing |
| Permissions | Denial path, exact-alarm degradation, no re-prompting |
| Persistence | Survives reboot and force-stop |
| Offline | Airplane-mode logging, then sync |
| Install | Clean install and upgrade install |

Roughly 20 minutes. It is the highest-value 20 minutes in the whole process.

---

## 9. Accessibility testing

| Layer | Tool | Frequency |
| --- | --- | --- |
| Automated | `axe-playwright` on all 5 routes | Every PR |
| Contrast | Documented ratios (design system §2, §4) + axe | Every PR |
| Keyboard | Playwright tab-order assertion | Every PR |
| Screen reader | Manual TalkBack pass | Per milestone |
| Font scaling 200% | Manual device check | Per milestone |

axe catches roughly 30–40% of real accessibility issues. The manual TalkBack pass catches the rest,
particularly announcement quality — a money-heavy UI fails there in ways no linter detects.

---

## 10. Performance testing

| NFR | Method | Gate |
| --- | --- | --- |
| NFR-001 cold start ≤2.0 s | Stopwatch ×5 on device, take p95 | Release blocker |
| NFR-003 save ≤150 ms | `metrics_local` p95 over a week of real use | Release blocker |
| NFR-004 scroll ≥55 fps | DevTools on the web build, 5,000 seeded rows | M1 exit |
| NFR-005/006 API latency | `pytest-benchmark` | M3 exit |
| NFR-008 bundle ≤200 KB gz | `size-limit` in CI | Every PR |
| NFR-009 APK ≤15 MB | CI step summary | Every build |

NFR-003 is measured from **real usage data**, not a synthetic benchmark, because the p95 that
matters is on a warm-ish device with a real database — not a fresh one with ten rows.

---

## 11. What is deliberately not tested

| Not tested | Why |
| --- | --- |
| Visual regression / screenshot diffs | High maintenance, high false-positive rate, low value for one designer-developer |
| Third-party libraries | React and Dexie have their own suites |
| Every CRUD permutation | Covered structurally; combinatorial tests add runtime, not confidence |
| Load / stress | One user. NFR-010 (1,000-item drain) is the only volume test that means anything |
| Cross-browser matrix | The APK is one WebView. The web build is a development convenience |
| Mutation testing | Would be excellent for the engines; not worth the CI minutes at this scale |

Writing this list down matters as much as the strategy. It converts "we didn't get to it" into "we
decided not to", which is a defensible position rather than a gap.

---

## 12. CI wiring

| Trigger | Runs | Budget |
| --- | --- | --- |
| Local pre-commit | ruff, eslint, changed unit tests | <10 s |
| PR | Everything except device smoke | <5 min |
| Push to `main` | PR suite + debug APK | <8 min |
| Tag | Full suite + signed release APK | <12 min |
| Weekly | `pip-audit`, `npm audit`, `gitleaks` | <2 min |

Merge is blocked on: `backend`, `frontend`, `contract`, `e2e` (OPS-001 §7).

---

## 13. Test data

```python
# backend/tests/factories.py
def make_expense(**overrides) -> Expense:
    return Expense(**{
        "id": str(uuid7()),
        "user_id": TEST_USER_ID,
        "amount_minor": 25000,
        "category_id": FOOD_ID,
        "spent_on": date(2026, 8, 14),
        **overrides,
    })
```

Fixed IDs and a fixed reference date (`2026-08-14`, a Thursday) across both suites. **Never
`datetime.now()` in a test** — a period-boundary test that passes on a Tuesday and fails on a Sunday
is the most demoralising kind of flake, and it is entirely self-inflicted.

`scripts/seed_dev_data.py` generates 5,000 realistic expenses across 12 months for performance
testing and for looking at a UI that has real data in it.
