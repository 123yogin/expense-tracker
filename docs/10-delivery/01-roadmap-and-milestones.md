# Roadmap & Milestones

**Doc ID:** DEL-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

---

## 1. Sequencing principle

**Every milestone ends with something installed on your phone that you actually use.**

The largest risk in this project is not technical — it is a solo developer losing momentum at 70%
(risk register R-04). The defence is that M1 alone, with no plan and no budgets, is already a
genuinely useful expense tracker. If everything after M1 stalled, the project would still have
delivered its primary business goal (BG-1).

That is why the order is **log → history → plan → budgets → reminders**, and not the more natural
"build the data model, then the API, then all the screens".

---

## 2. Milestone overview

| # | Milestone | Delivers | Est. | Exit signal |
| --- | --- | --- | --- | --- |
| M0 | Walking skeleton | CI green, `/health` reachable from a debug APK | 15 h | The APK opens on your phone |
| M1 | Log + History | A working expense tracker | 68 h | You log every expense for a week |
| M2 | Weekly plan | Envelopes, safe-to-spend | 25 h | You plan a real week before it starts |
| M3 | Budgets + alerts | Threshold warnings | 40 h | An 80% alert fires before a real breach |
| M4 | Reminders + polish | Nudges, insights, backup | 31 h | You go a week without opening it unprompted |
| M5 | Release | Signed APK from a tag | 8 h | Installed from a GitHub Release, used for 7 days |
| | **Total** | | **187 h** | |

At ~10 focused hours/week: ~19 weeks. At ~20 h/week: ~10 weeks. Add 20% for unknowns:
**8–14 weeks of real time.**

---

## 3. M0 — Walking skeleton `15 h`

**Goal:** prove the entire pipeline end to end, with no features in it. Every subsequent milestone
merges into a working system rather than building one.

| Story | Est. |
| --- | --- |
| US-001 Repo + CI skeleton | 4 h |
| US-002 Health endpoint + app shell | 3 h |
| US-003 Capacitor Android wrapper | 4 h |
| US-004 CI builds a debug APK | 4 h |

**Exit criteria**
- [ ] CI runs backend lint/type/test and frontend lint/type/build on every PR
- [ ] `main` protected; merge blocked on green
- [ ] `GET /api/v1/health` returns version and migration head
- [ ] A **CI-built** debug APK installs and shows the backend version
- [ ] `docs/` committed and the RTM is current

**Why the APK comes first, before any feature.** The Capacitor toolchain has a specific set of
one-time traps — `base: './'`, `androidScheme`, notification icon format, Gradle/JDK versions
(MOB-001 §10). Meeting all of them at M0 with nothing else in flight is a two-hour problem. Meeting
them at M4, with five features to debug simultaneously, is a two-day one.

**Risk retired:** the entire mobile build pipeline.

---

## 4. M1 — Log + History `68 h`

**Goal:** a tracker you would use even if nothing else were ever built.

| Epic | Stories | Est. |
| --- | --- | --- |
| Log | US-010 … US-017 | 32 h |
| History | US-020 … US-026 | 29 h |
| Categories | US-030, US-031 | 7 h |

**Build order within M1** — vertical slices, each shippable:
```
1. US-010 model + migration          ─┐
2. US-011 create/list API             ├─ backend slice
3. US-030 seed categories            ─┘
4. US-014 offline write path (Dexie + outbox)   ← the architectural core
5. US-012 quick-add screen                      ← the product's reason to exist
6. US-013 usage-ordered chips
7. US-015/016/017 validation, date, undo
8. US-020..023 history list, period, filter, search
9. US-024/025 edit, soft delete
10. US-026 virtualisation + pagination
11. US-031 manage categories
```

**US-014 before US-012, deliberately.** The offline write path is the architectural spine (ADR-003).
Building the UI first and retrofitting offline behaviour means rewriting every mutation and every
read hook — it is the single most expensive ordering mistake available in this project.

**Exit criteria**
- [ ] Log an expense in ≤3 taps, verified by manual count (FR-070)
- [ ] Airplane-mode logging works; entries sync on reconnect; **none lost** (NFR-020)
- [ ] History grouped by day with correct subtotals
- [ ] Edit, soft-delete with undo, filter, search all work
- [ ] 5,000 seeded rows scroll at ≥55 fps (NFR-004)
- [ ] Chaos suite TC-SY-01..06 green
- [ ] Device smoke DS-01..04, DS-12 pass
- [ ] **You have used it for 7 consecutive days**

That last line is the real exit criterion. Everything else is a proxy for it.

**Risks retired:** offline sync correctness, logging-path performance.

---

## 5. M2 — Weekly plan `25 h`

**Goal:** turn a tracker into a budget.

| Story | Est. |
| --- | --- |
| US-040 plan model + overlap constraint | 4 h |
| US-041 create a weekly plan | 6 h |
| US-042 over-allocation warning | 2 h |
| US-043 copy last week | 3 h |
| US-044 envelope progress + safe-to-spend | 6 h |
| US-045 rollover policy | 4 h |

**Exit criteria**
- [ ] Create a plan for the upcoming week with per-category allocations
- [ ] Unallocated updates live; over-allocation warns but still saves (FR-052)
- [ ] Safe-to-spend correct, including the last day of a period (no divide-by-zero)
- [ ] Overlapping periods rejected with a clear message
- [ ] Copy-forward works, with rollover
- [ ] Engine parity: pytest and vitest both green on `engine_cases.json`
- [ ] **You have planned one real week before it started**

**Risk retired:** period arithmetic. Every date bug in this app lives in `week_bounds`,
`days_left` and `period_key`, and M2 is where all three get exercised against a real calendar.

---

## 6. M3 — Budgets + alerts `40 h`

**Goal:** the feature that changes behaviour (BG-4).

| Story | Est. |
| --- | --- |
| US-050 budget CRUD | 5 h |
| US-051 status calculation | 5 h |
| US-052 threshold evaluation + dedupe ledger | 8 h |
| US-053 alert delivery routing | 5 h |
| US-054 offline alert evaluation | 5 h |
| US-060 reminder settings | 4 h |
| US-061 contextual permission request | 3 h |
| US-062 daily reminder + suppression | 6 h |

**Build order:** budgets first (US-050..054), then the notification plumbing (US-060..062). The
budget engine is pure logic and fully testable in CI; notifications are device-dependent and slow to
verify. Getting the maths right before touching the OS keeps the two debugging problems separate.

**Exit criteria**
- [ ] Threshold sequence exactly per the worked examples: one 80%, one 100%, correct re-arm
- [ ] Concurrent writes produce exactly one alert (unique index holds)
- [ ] Foreground → banner; background → notification; **never both**
- [ ] Offline crossing then sync → exactly one notification total (FR-070)
- [ ] Daily reminder fires; **suppressed** when something was already logged
- [ ] Permission denial leaves the app fully functional, with no re-prompting
- [ ] Device smoke DS-05..DS-10 pass
- [ ] **An 80% alert has fired before a real breach, in real use**

**Risks retired:** alert dedupe correctness, notification permission flow.

---

## 7. M4 — Reminders + polish `31 h`

| Story | Est. |
| --- | --- |
| US-063 weekly plan reminder | 3 h |
| US-064 Android 14 exact-alarm handling | 5 h |
| US-065 re-arm on foreground | 3 h |
| US-070 insights | 6 h |
| US-071 CSV export | 3 h |
| US-072 backup + restore | 6 h |
| US-073 app lock | 4 h |
| Empty states, error states, a11y pass | (in the above) |

**Exit criteria**
- [ ] Reminders survive reboot and force-stop (DS-11)
- [ ] Exact-alarm revocation degrades gracefully with a one-time notice
- [ ] Insights render correctly in both themes
- [ ] Backup → wipe → restore is lossless (TC-F8-04)
- [ ] axe clean on all 5 routes; TalkBack pass; 200% font scale pass
- [ ] Full regression suite green
- [ ] **You have gone a week where the app reminded you, rather than the reverse**

**Risk retired:** OEM alarm reliability — the one that can only be discovered on a real device.

---

## 8. M5 — Release `8 h`

| Story | Est. |
| --- | --- |
| US-080 signed release APK from a tag | 6 h |
| US-081 version consistency check | 2 h |

**Exit criteria**
- [ ] Keystore generated and stored in **three** places (MOB-002 §2)
- [ ] All four `ANDROID_*` secrets configured
- [ ] Tag `v1.0.0` produces a signed APK attached to a GitHub Release
- [ ] `apksigner verify` shows v2 + v3 and the expected certificate
- [ ] Installs on a device with **no** prior version (verifies signing identity)
- [ ] Installs **over** the previous version, data intact (verifies `versionCode`)
- [ ] Backend deployed with TLS; health check green from outside
- [ ] Restore rehearsed once from a real backup
- [ ] **Used for 7 consecutive days with zero `s1` bugs**

---

## 9. Timeline

```
Week    1  2  3  4  5  6  7  8  9 10 11 12 13 14
M0     ██
M1        ████████████████
M2                        ██████
M3                              ██████████
M4                                        ███████
M5                                               ██
                                                  ▲
                                              v1.0.0
```
Assumes ~14 h/week. The two buffer weeks are not slack to be optimised away — they are where the
OEM notification problem and the first real migration will land.

---

## 10. Post-1.0

Ordered by the value of what dogfooding will most likely reveal.

### v1.1 — "the things you missed after a month"
| Feature | Est. | Why |
| --- | --- | --- |
| **Recurring transactions** (F10) | 12 h | Rent, EMIs, subscriptions. The clearest omission from v1.0 |
| Quick-repeat: long-press a chip (FR-011) | 3 h | Removes a tap from the most repetitive entries |
| Pinned categories (FR-045) | 2 h | User intent should outrank inferred frequency |
| Monthly insights | 5 h | Weekly is too short a window for some questions |
| Widget / quick-settings tile | 8 h | Logging without opening the app — the next big tap reduction |

### v1.2
| Feature | Est. |
| --- | --- |
| Receipt photo attachment (no OCR) | 10 h |
| Multi-account (cash / card / wallet balances) | 15 h |
| Search across amounts and categories, not just notes | 4 h |

### v2.0 — only if the premise changes
| Feature | Trigger |
| --- | --- |
| Multi-user + sharing | Someone else wants to use it |
| iOS build | An iPhone to test on exists |
| Multi-currency | Travel or relocation |
| SMS/UPI import | Only if the privacy cost is ever worth it — presently, it is not |

**The v1.1 list is provisional on purpose.** After thirty days of real use, at least two of those
five will look wrong and something not on the list will be obvious. That is the intended outcome of
dogfooding, and the backlog should be rewritten to match rather than followed out of loyalty to a
plan written before the app existed.

---

## 11. Cut list — if time runs short

Cut in this order. Each line keeps the product coherent.

| Order | Cut | Impact |
| --- | --- | --- |
| 1 | Insights (F7) | Zero — it answers a question you can answer from History |
| 2 | App lock (F9, US-073) | Small — device lock still applies |
| 3 | Rollover (FR-057) | Small — plans still work, leftovers just reset |
| 4 | Note search (FR-025) | Small — filters remain |
| 5 | Weekly plan reminder (FR-082) | Moderate — you must remember to plan |
| 6 | CSV export (FR-110) | Moderate — JSON backup still gives you your data |

**Never cut:** offline sync, the alert dedupe ledger, soft deletes, or backup/restore. Each of those
is load-bearing for NFR-020, and every one of them is far more expensive to retrofit than to build.
