# Test Cases

**Doc ID:** QA-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Traceability:** each case maps to an `FR-###` in the [RTM](../02-requirements/05-requirements-traceability-matrix.md)

Level: `U` unit · `I` integration · `E` E2E · `C` chaos · `D` device (manual)

---

## F1 — Logging (FR-001–010)

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-F1-01 | D | Cold start | Log screen shown, keypad visible, amount focused. No other screen first. |
| TC-F1-02 | I | `POST` valid expense | 201; body matches; row persisted |
| TC-F1-03 | E | Enter `250`, tap Food, tap Save | Expense ₹250 / Food / today. **2 taps after the digits** |
| TC-F1-04 | I | Categories ordered by usage | Food (20 uses) precedes Transport (3). Archived absent |
| TC-F1-05 | E | Payment method default | Pre-set to the last used; untouched on the common path |
| TC-F1-06 | E | Post-save state | Keypad cleared; **category still selected**; ready in <300 ms |
| TC-F1-07 | I | `amount_minor = 0` | 422 `VALIDATION_ERROR`; nothing persisted |
| TC-F1-07b | U | `amount_minor = -500` | Rejected |
| TC-F1-07c | I | `amount_minor = 1000000001` | 422 (exceeds max) |
| TC-F1-08 | E | Date control | Today / Yesterday / picker; today + 2 days not selectable |
| TC-F1-09 | E | Undo within 5 s | Expense removed; **outbox item cancelled before send** |
| TC-F1-10 | U | Input `250.456` | Third decimal ignored; result `25045` minor |
| TC-F1-11 | U | Input `.5` | Interpreted as `0.50` → `50` minor |
| TC-F1-12 | U | Input `0.29` | Exactly `29` minor (**not** `28`; the `parseFloat` trap) |

---

## F2 — History (FR-020–030)

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-F2-01 | E | 3 today (₹250+₹490), 1 yesterday (₹1,200) | Headers `Today · ₹740`, `Yesterday · ₹1,200`, newest first |
| TC-F2-02 | E | Row anatomy | Icon, name, amount, one-line note, payment marker |
| TC-F2-03 | I | Summary for the week | Sum and count match; respects `week_start` |
| TC-F2-04 | I | Switch to "Last month" | List and summary both update to that range |
| TC-F2-05 | E | Filter Food + Transport | Only those; summary recalculates; chips removable |
| TC-F2-06 | I | Search `uber` | Case-insensitive substring on `note` only |
| TC-F2-07 | E | Edit amount | List, day subtotal, period total all update; alerts re-evaluated |
| TC-F2-08 | E | Swipe-delete then Undo | Row returns in place, **same id** |
| TC-F2-08b | I | Delete, let the window expire | `deleted_at` set; delete queued; excluded from totals |
| TC-F2-08c | I | `DELETE` an already-deleted id | **204**, not 404 |
| TC-F2-09 | I | Paginate 120 expenses | 50 / 50 / 20; no duplicates, no gaps |
| TC-F2-09b | I | Insert a row between page fetches | Keyset cursor: no skipped or repeated row |
| TC-F2-10 | E | No expenses in period | Instructional empty state with an action to the Log tab |

---

## F3 — Categories (FR-040–044)

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-F3-01 | I | First run | 9 defaults with icons and colours; `Other` is `is_system` |
| TC-F3-02 | E | Create category | Available on the log screen immediately |
| TC-F3-03 | I | Archive a category with 12 expenses | Absent from chips; all 12 still show its name/colour; none orphaned |
| TC-F3-04 | U | Colour palette | Only the 9 approved values selectable |
| TC-F3-05 | I | Archive `Other` | 403; UI disables the action with a reason |
| TC-F3-06 | I | Duplicate name among non-archived | 409 `CATEGORY_NAME_TAKEN` |
| TC-F3-07 | I | Reuse an archived category's name | Allowed |

---

## F4 — Plan (FR-050–060)

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-F4-01 | I | Create plan with allocations | 201; allocations persisted |
| TC-F4-02 | E | Income ₹20,000; Food ₹4,000; Transport ₹2,000 | Unallocated ₹14,000, live per keystroke |
| TC-F4-03 | E | Allocate ₹25,000 vs ₹20,000 | Warning "Over-allocated by ₹5,000"; **save still succeeds (201)** |
| TC-F4-04 | I | Copy last week | Income and allocations pre-filled; archived categories dropped |
| TC-F4-05 | I | Fixed allocation copied | `is_fixed` preserved and flagged |
| TC-F4-06 | U | Wed, Food ₹4,000 allocated, ₹1,600 spent | remaining ₹2,400; `days_left` 5; safe ₹480/day |
| TC-F4-06b | U | Envelope overspent (₹2,100 of ₹2,000) | remaining 0; overspent ₹100; safe 0; band `over` |
| TC-F4-06c | U | Last day of period | `days_left` 1; **no ZeroDivisionError**; safe = remaining |
| TC-F4-07 | I | Plan-level totals | allocated, spent, remaining, days_left all correct |
| TC-F4-08 | U | Rollover `carry`, ₹500 unspent | Next period `carried_in_minor` 500 00; shown separately |
| TC-F4-08b | U | Rollover `none` | Nothing carried |
| TC-F4-08c | U | Rollover `carry` with an overspent envelope | Nothing carried (deficits never propagate) |
| TC-F4-09 | I | Overlapping period | 409 `PLAN_PERIOD_OVERLAP`, names the conflicting range |
| TC-F4-09b | I | Edit a plan without changing dates | Does **not** conflict with itself |
| TC-F4-10 | E | No plan for the upcoming period | Empty state with "Copy last week" primary |
| TC-F4-11 | I | Mid-period allocation edit | Allocations change; spend untouched; `carried_in` unchanged; budgets re-synced |

---

## F5 — Budgets & alerts (FR-061–070)

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-F5-01 | I | Create weekly Food budget ₹4,000 | Appears with correct current-period progress |
| TC-F5-02 | U | Weekly vs monthly boundaries | Correct inclusive ranges for both |
| TC-F5-03 | I | Thresholds `[100, 80]` | Normalised ascending; >5 rejected; duplicates rejected |
| TC-F5-04 | I | **₹3,100 → ₹3,250 (81%)** | Exactly one 80% alert; one ledger row |
| TC-F5-04b | I | → ₹3,600 (90%) | **No** alert |
| TC-F5-04c | I | → ₹4,050 (101%) | Exactly one 100% alert |
| TC-F5-04d | C | Two concurrent writes both crossing 80% | Exactly one alert (unique index holds) |
| TC-F5-05 | U | Spend at 130% | 125% escalation fires; capped at 3 per period |
| TC-F5-06 | I | Alert produced synchronously on write | Present in the `POST /expenses` response body |
| TC-F5-06b | I | Back-dated expense into last week | Evaluates **last week's** budget, not this week's |
| TC-F5-07 | D | App foregrounded, threshold crossed | In-app banner; **no** system notification |
| TC-F5-07b | D | App backgrounded, threshold crossed | System notification; no banner |
| TC-F5-08 | I | Delete back to 75%, then re-cross 80% | Ledger cleared then re-inserted; **exactly one** new alert |
| TC-F5-09 | E | Budgets screen | Bands correct; icon + word present alongside colour |
| TC-F5-10 | C | Cross 80% offline, then sync | Exactly one notification total; server insert is a no-op duplicate |

---

## F6 — Reminders (FR-080–089)

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-F6-01 | D | Daily reminder at 21:00, nothing logged | Fires at 21:00 (±1 min exact / ±10 min inexact) |
| TC-F6-02 | D | Expense logged at 13:00 | **No** notification at 21:00 |
| TC-F6-02b | U | Cancel-ahead re-arm | Cancelling today re-schedules next week's occurrence |
| TC-F6-03 | D | Sunday 18:00, no plan for next week | "Plan next week" fires |
| TC-F6-03b | D | Plan already exists | No notification |
| TC-F6-04 | E | Global mute | All reminders disabled; individual settings preserved |
| TC-F6-05 | D | Fresh install, first launch | **No** permission prompt |
| TC-F6-05b | D | Enable the first reminder | Rationale line, then the system prompt |
| TC-F6-06 | D | Deny permission | Toggle reverts; inline notice + settings link; app fully functional; never re-prompted |
| TC-F6-07 | D | Android 14, exact alarms revoked while running | Foreground detects it; switches to inexact; one-time notice |
| TC-F6-08 | D | Reboot the device | Next day's reminder still fires |
| TC-F6-08b | D | Force-stop, reopen | `getPending()` matches enabled reminders; no duplicates |
| TC-F6-09 | D | Tap a budget alert | Opens that budget's detail (deep link) |
| TC-F6-09b | D | Tap a notification from a cold start | Navigates correctly once the router mounts |
| TC-F6-10 | D | Notification settings | Two channels: `Reminders`, `Budget alerts`, mutable independently |
| TC-F6-11 | D | Lock screen with an alert | Content hidden (PRIVATE visibility) |

---

## Sync & offline (FR-130, NFR-020–024)

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-SY-01 | C | 50 expenses offline, then reconnect | Server has exactly 50; outbox empty |
| TC-SY-02 | C | Replay the same batch 5× | 50 rows, not 250 |
| TC-SY-03 | C | Kill mid-`in_flight`, restart | Re-sent; exactly one server row; none lost |
| TC-SY-04 | C | 500 ×4 then 200 | Syncs on attempt 5; never dead-lettered |
| TC-SY-05 | C | Permanent 422 | Becomes `dead`, visible in Settings, **never dropped** |
| TC-SY-06 | C | Create → edit → delete offline | Coalesced; server ends with zero rows; one net op sent |
| TC-SY-06b | C | Create then delete before sending | Both outbox items dropped; **no** DELETE sent for an unknown id |
| TC-SY-07 | C | Same expense edited on two clients | Later `updated_at` wins; loser retained in `expense_revision` |
| TC-SY-08 | C | Deleted locally, edited remotely | **Stays deleted** — no resurrection |
| TC-SY-09 | C | 1,000 queued items | Drains in ≤20 s (NFR-010) |
| TC-SY-10 | C | Offline threshold crossing, then sync | Exactly one notification (see TC-F5-10) |
| TC-SY-11 | U | Backoff schedule | 2/4/8/16/32 s ±30% jitter; capped at 5 min; dead at 5 attempts |
| TC-SY-12 | C | Two concurrent sync loops | Lock prevents double-send |
| TC-SY-13 | U | `QuotaExceededError` on write | Surfaced as "Storage full"; **never silent** |

---

## F7–F9 — Insights, data, settings

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-F7-01 | I | Weekly insights | Total, delta vs last week in ₹ and %, top 3 categories |
| TC-F7-02 | E | Daily chart | Exactly 7 bars incl. zeros; average line; readable in both themes |
| TC-F7-03 | E | Category breakdown | Ranked list with proportional bars, not a pie |
| TC-F7-04 | E | Insights interactions | No drill-down, no compare, no export |
| TC-F8-01 | I | CSV export | Header `date,category,amount,note,payment_method`; 2-dp amounts; UTF-8 BOM |
| TC-F8-01b | I | Note containing a comma and a quote | Correctly escaped; opens cleanly in a spreadsheet |
| TC-F8-02 | I | Backup | All tables + `schema_version`; includes tombstones |
| TC-F8-03 | I | Restore `dry_run: true` | Returns counts; **writes nothing** |
| TC-F8-03b | I | Restore `replace` | Everything recreated with identical ids; pre-restore backup taken |
| TC-F8-04 | I | Round-trip backup → wipe → restore | Identical entity set |
| TC-F8-04b | I | Restore a newer `schema_version` | 422 `SCHEMA_VERSION_UNSUPPORTED` |
| TC-F8-04c | I | Restore an older `schema_version` | Forward-migrated, then applied |
| TC-F9-01 | E | Change `week_start` to Sunday | Every period boundary shifts consistently |
| TC-F9-02 | D | App lock | Biometric on launch; no re-challenge within 5 min |
| TC-F9-03 | E | Settings navigation | Categories, budgets, reminders reachable from More |
| TC-F9-04 | E | About screen | Version, backend version, last sync, pending, failed counts |

---

## Cross-cutting

| ID | Level | Case | Expected |
| --- | --- | --- | --- |
| TC-NF-06 | U | Sum 1,000 amounts of `0.01` | Exactly `₹10.00` — integer maths, no drift |
| TC-NF-07 | E | Backend returns 500 | Human sentence shown; no status code, no stack trace |
| TC-NF-08 | U | `week_bounds` for all 7 `week_start` values | Correct start/end for each |
| TC-NF-08b | U | `period_key` for 2026-12-30 | `2026-W53` (ISO Thursday rule) |
| TC-NF-09 | U | Currency formatting | `₹1,20,000` — Indian grouping |
| TC-A11Y-01..05 | E | axe on all 5 routes | Zero violations |
| TC-A11Y-06 | E | Keyboard navigation | Focus order matches visual order; ring visible |
| TC-A11Y-07 | D | TalkBack | `₹3,250` announced as "three thousand two hundred fifty rupees" |
| TC-A11Y-08 | D | 200% font scale | No clipping or overlap on any screen |
| TC-SEC-01 | I | No token | 401 `UNAUTHENTICATED` |
| TC-SEC-02 | I | Expired access token | 401; refresh succeeds |
| TC-SEC-03 | I | Replay a used refresh token | 401; **entire family revoked** |
| TC-SEC-04 | I | 6 login attempts in a minute | 429 with `Retry-After` |
| TC-SEC-05 | I | Disallowed CORS origin | Rejected |
| TC-SEC-06 | I | `user_id` in a request body | Ignored; ownership comes from the token |
| TC-SEC-07 | I | Log output on a successful write | No amount, note, or token present |
| TC-SEC-08 | I | Start with `PAISA_JWT_SECRET` empty or weak | **App refuses to start** |
| TC-OPS-01 | I | `/health` | Version, DB connectivity, migration head |
| TC-OPS-02 | I | `/health` with the DB down | 503 `degraded` |
| TC-OPS-03 | I | `alembic downgrade base && upgrade head` | Clean both ways |
| TC-OPS-04 | I | `verify_integrity` after a restore | No problems reported |

---

## Device smoke suite (manual, per milestone)

Run on a **physical** mid-range Android phone. ~20 minutes. Record results in the milestone issue.

```
Setup: fresh install of the CI-built APK, backend reachable.

PERFORMANCE
[ ] DS-01  Cold start → keypad interactive          ≤2.0 s (5 runs, take p95)   NFR-001
[ ] DS-02  Tap Save → row visible                   ≤150 ms, feels instant      NFR-003
[ ] DS-03  Scroll 5,000 seeded rows                 smooth, no stutter          NFR-004
[ ] DS-04  Log 3 expenses in a row                  ≤3 taps each; no navigation FR-070

NOTIFICATIONS
[ ] DS-05  Reminder set to now+2 min, phone locked   fires                      FR-080
[ ] DS-06  Log an expense first, then wait           does NOT fire              FR-081
[ ] DS-07  Cross 80% with the app open              banner only                FR-067
[ ] DS-08  Cross 80% with the app backgrounded      notification only          FR-067
[ ] DS-09  Tap the alert                            opens that budget          FR-088

PERMISSIONS & PERSISTENCE
[ ] DS-10  First launch                             no permission prompt       FR-084
[ ] DS-11  Reboot, wait for the next reminder       still fires                FR-087
[ ] DS-12  Airplane mode: log 3, then reconnect     all 3 sync, none lost      NFR-020
```

DS-11 is the one that fails on real OEM devices (Xiaomi, Oppo, Vivo aggressively kill alarms) and
passes on every emulator. It is the reason this suite exists at all.

---

## Coverage summary

| Feature | Cases | Automated | Manual |
| --- | --- | --- | --- |
| F1 Logging | 14 | 12 | 2 |
| F2 History | 13 | 13 | 0 |
| F3 Categories | 7 | 7 | 0 |
| F4 Plan | 15 | 15 | 0 |
| F5 Budgets & alerts | 14 | 12 | 2 |
| F6 Reminders | 15 | 2 | **13** |
| Sync & offline | 13 | 13 | 0 |
| F7–F9 | 14 | 12 | 2 |
| Cross-cutting | 20 | 17 | 3 |
| Device smoke | 12 | 0 | 12 |
| **Total** | **137** | **103 (75%)** | **34 (25%)** |

**F6 is 87% manual, and that is correct, not a gap.** Notification delivery, permission dialogs,
OEM alarm behaviour and reboot persistence cannot be meaningfully automated in CI. Attempting to
would produce tests that pass while the feature is broken on a real phone — which is worse than
having no test, because it stops you from checking manually.
