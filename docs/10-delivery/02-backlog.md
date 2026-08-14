# Backlog

**Doc ID:** DEL-002 · **Owner:** Yogin Parmar · **Status:** Living document · **Version:** 1.0

Ordered, estimated, ready to paste into GitHub Issues. **Order is build order** — dependencies
resolved, so you can work top-down without stalling.

Labels: `type:` story|chore|spike · `area:` backend|frontend|native|ci|docs · `milestone:` M0–M5

---

## How to use this

```bash
# Create the milestones once
for m in M0 M1 M2 M3 M4 M5; do gh api repos/:owner/:repo/milestones -f title="$m"; done

# Then create each issue from the tables below
gh issue create --title "US-012 — Quick-add screen" \
  --label "type:story,area:frontend,milestone:M1" \
  --milestone M1 --body-file .github/story-templates/US-012.md
```

Acceptance criteria for every `US-###` live in
[02-requirements/03-user-stories.md](../02-requirements/03-user-stories.md) — copy the Gherkin
block into the issue body rather than rewriting it.

---

## M0 — Walking skeleton · 15 h

| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 1 | US-001 | Repository + CI skeleton | 4 h | chore, ci | — |
| 2 | CH-001 | `.gitignore`, `.env.example`, pre-commit hook | 1 h | chore, ci | US-001 |
| 3 | US-002 | Health endpoint + React app shell | 3 h | story, backend, frontend | US-001 |
| 4 | US-003 | Capacitor Android wrapper | 4 h | story, native | US-002 |
| 5 | US-004 | CI builds a debug APK | 4 h | chore, ci, native | US-003 |
| 6 | CH-002 | Branch protection + PR/issue templates | 1 h | chore, ci | US-001 |

---

## M1 — Log + History · 68 h

### Backend slice first
| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 7 | US-010 | Expense + category models, initial migration | 3 h | story, backend | US-002 |
| 8 | US-030 | Seed the 9 default categories | 2 h | story, backend | US-010 |
| 9 | US-011 | Create/list expense API + idempotency | 4 h | story, backend | US-010 |
| 10 | CH-003 | Generated TS client + contract test in CI | 2 h | chore, ci | US-011 |

### The architectural core — before any UI
| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 11 | US-014 | Dexie schema + outbox + sync engine | 8 h | story, frontend | US-011 |
| 12 | CH-004 | Chaos test harness (`fake-indexeddb`, mocked fetch) | 3 h | chore, frontend | US-014 |

### Logging UI
| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 13 | CH-005 | Design tokens + base components | 4 h | chore, frontend | US-002 |
| 14 | US-012 | **Quick-add screen** — the keystone story | 8 h | story, frontend | US-014, CH-005 |
| 15 | US-015 | Amount validation | 2 h | story, frontend | US-012 |
| 16 | US-013 | Usage-ordered category chips | 4 h | story, frontend, backend | US-012 |
| 17 | US-016 | Date selection | 3 h | story, frontend | US-012 |
| 18 | US-017 | Save confirmation + undo | 3 h | story, frontend | US-012 |

### History
| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 19 | US-020 | Grouped history list | 6 h | story, frontend | US-014 |
| 20 | US-021 | Period selector + summary bar | 4 h | story, frontend, backend | US-020 |
| 21 | US-022 | Category filter | 3 h | story, frontend | US-020 |
| 22 | US-023 | Note search | 3 h | story, frontend, backend | US-020 |
| 23 | US-024 | Edit an expense | 4 h | story, frontend, backend | US-020 |
| 24 | US-025 | Soft delete with undo | 4 h | story, frontend, backend | US-024 |
| 25 | US-026 | Virtualisation + cursor pagination | 5 h | story, frontend, backend | US-020 |
| 26 | US-031 | Manage categories | 5 h | story, frontend, backend | US-030 |
| 27 | CH-006 | Seed script: 5,000 realistic expenses | 2 h | chore, backend | US-010 |

---

## M2 — Weekly plan · 25 h

| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 28 | US-040 | Plan + allocation models, overlap guard | 4 h | story, backend | US-010 |
| 29 | CH-007 | `engine_cases.json` + parity tests both sides | 3 h | chore, backend, frontend | US-040 |
| 30 | US-041 | Create a weekly plan | 6 h | story, frontend, backend | US-040 |
| 31 | US-042 | Over-allocation warning | 2 h | story, frontend | US-041 |
| 32 | US-044 | Envelope progress + safe-to-spend | 6 h | story, frontend, backend | US-041 |
| 33 | US-043 | Copy last week's plan | 3 h | story, frontend, backend | US-041 |
| 34 | US-045 | Rollover policy | 4 h | story, backend | US-043 |

CH-007 lands **before** the plan UI: the engine parity harness is what stops the two
implementations drifting, and retrofitting it after both exist means reconciling two sets of
already-wrong numbers.

---

## M3 — Budgets + alerts · 40 h

| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 35 | US-050 | Budget model + CRUD | 5 h | story, backend | US-040 |
| 36 | US-051 | Budget status calculation | 5 h | story, backend, frontend | US-050 |
| 37 | US-052 | **Threshold evaluation + dedupe ledger** | 8 h | story, backend, frontend | US-051 |
| 38 | CH-008 | Budget auto-sync from plan allocations | 3 h | chore, backend | US-050, US-045 |
| 39 | US-060 | Reminder settings screen + API | 4 h | story, frontend, backend | CH-005 |
| 40 | US-061 | Contextual permission request | 3 h | story, native | US-060 |
| 41 | US-053 | Alert delivery routing (banner vs notification) | 5 h | story, native, frontend | US-052, US-061 |
| 42 | US-062 | Daily reminder scheduling + suppression | 6 h | story, native | US-061 |
| 43 | US-054 | Offline alert evaluation + reconciliation | 5 h | story, frontend, backend | US-053 |

US-052 is the highest-risk story in the project. It is where the unique-index dedupe, the re-arm
semantics, and the offline replay path all meet. Budget a full session, and write the tests first —
the worked examples in the budget engine doc §6 are already the test cases.

---

## M4 — Reminders + polish · 31 h

| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 44 | US-063 | Weekly plan reminder | 3 h | story, native | US-062 |
| 45 | US-065 | Re-arm reminders on foreground | 3 h | story, native | US-062 |
| 46 | US-064 | Android 14 exact-alarm handling | 5 h | story, native | US-065 |
| 47 | US-070 | Insights: weekly summary + daily chart | 6 h | story, frontend, backend | US-021 |
| 48 | US-071 | CSV export | 3 h | story, backend, frontend | US-011 |
| 49 | US-072 | Backup + restore with dry run | 6 h | story, backend, frontend | US-050 |
| 50 | US-073 | App lock (biometric) | 4 h | story, native | CH-005 |
| 51 | CH-009 | Empty + error states across every screen | 3 h | chore, frontend | all UI |
| 52 | CH-010 | Accessibility pass: axe, TalkBack, 200% font | 4 h | chore, frontend | CH-009 |

---

## M5 — Release · 8 h

| # | ID | Title | Est. | Labels | Depends |
| --- | --- | --- | --- | --- | --- |
| 53 | CH-011 | Generate keystore, store in 3 places, set secrets | 2 h | chore, ci | — |
| 54 | US-081 | Version consistency check in CI | 2 h | chore, ci | — |
| 55 | US-080 | Signed release APK from a tag | 6 h | story, ci, native | CH-011, US-081 |
| 56 | CH-012 | Deploy backend with TLS; rehearse a restore | 3 h | chore, ci | US-080 |
| 57 | CH-013 | `CHANGELOG.md` + release notes automation | 1 h | chore, ci | US-080 |

CH-011 can be done at any time and has no dependencies — do it early, on an evening when you have
no energy for code. Generating a keystore takes ten minutes; discovering at release time that you
need one and that its passwords must be stored properly takes an hour you did not plan for.

---

## Spikes

| ID | Question | Timebox | When |
| --- | --- | --- | --- |
| SP-001 | Does the daily reminder survive 24 h on **your specific phone** (OEM battery optimisation)? | 2 h | Early M3 |
| SP-002 | Dexie `useLiveQuery` performance with 5,000 rows and an active filter | 2 h | Early M1 |
| SP-003 | Is R8 minification safe with the Capacitor keep-rules? | 1 h | Early M5 |

**SP-001 is the most valuable two hours in this plan.** It tests risk R-01 (the highest-rated risk
in the register) on the actual device, before US-062 is built around an assumption. Set a reminder,
leave the phone alone for a day, see whether it fires. If it does not, the mitigation strategy —
and possibly the reminder feature's design — changes while it is still cheap.

---

## Backlog hygiene

**Monthly triage, 20 minutes:**
1. Delete anything you have not missed. A backlog you never prune becomes a guilt list.
2. Re-rank by what dogfooding has actually revealed, not by what you planned in August.
3. Split anything now estimated above 8 h.
4. Promote friction issues logged during real use — those are the highest-signal items in the list.

**The one-in-one-out rule (SDLC §6):** adding a feature to v1.0 requires removing one. This is the
mechanism that protects "very, very minimalistic" from good intentions, which is the only thing that
ever threatens it.

---

## Estimation reference

| Size | Hours | Looks like |
| --- | --- | --- |
| XS | 1–2 | Config change, a copy fix, a single validation rule |
| S | 3–4 | One screen with no new backend, or one endpoint with tests |
| M | 5–6 | A screen plus its endpoint, plus tests |
| L | 8 | New architectural pattern, or high uncertainty. **Split anything larger.** |

Only three stories are L: US-012 (quick-add), US-014 (offline write path), US-052 (threshold
ledger). That is deliberate — they are the three that define whether the product works, and each
deserves an undistracted session rather than being sliced into pieces that hide their difficulty.
