# Product Requirements Document (PRD)

**Doc ID:** REQ-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Upstream:** [01-vision-and-brd.md](01-vision-and-brd.md) · **Downstream:** [03-user-stories.md](03-user-stories.md)

---

## 0. Product principles

These five rules resolve every design argument in this document. When a decision is contested,
the higher-numbered principle yields to the lower.

1. **Logging is sacred.** No change may add a tap, a wait, or a decision to the logging path.
2. **Offline is the default assumption**, not a degraded mode. The network is a background detail.
3. **Warn early or do not warn.** An alert that arrives after the money is gone is noise.
4. **One screen, one job.** If a screen needs a tab bar inside it, it is two screens.
5. **Never lose an entry.** Correctness of stored data beats every other quality attribute.

---

## 1. Feature summary

| ID | Feature | Priority | Milestone |
| --- | --- | --- | --- |
| F1 | Quick expense logging | MUST | M1 |
| F2 | Expense history & management | MUST | M1 |
| F3 | Categories | MUST | M1 |
| F4 | Weekly salary plan (envelopes) | MUST | M2 |
| F5 | Budgets & threshold alerts | MUST | M3 |
| F6 | Reminders & notifications | MUST | M3–M4 |
| F7 | Insights (single weekly summary) | SHOULD | M4 |
| F8 | Data ownership: export, backup, restore | SHOULD | M4 |
| F9 | Settings & app lock | SHOULD | M4 |
| F10 | Recurring transactions | WON'T (v1.0) | v1.1 |

---

## F1 — Quick expense logging

**Goal (BG-1):** record a spend in ≤3 taps and ≤5 seconds.

### Requirements

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-001 | The app opens directly onto the logging screen with the amount keypad focused. No home screen, no dashboard in between. | MUST |
| FR-002 | An expense captures: amount (required), category (required), date (defaults to today), note (optional, ≤140 chars), payment method (optional, defaults to last used). | MUST |
| FR-003 | Amount is entered on a large custom numeric keypad, not the OS keyboard. Decimal separator supported; max 2 decimal places. | MUST |
| FR-004 | Category is chosen from a horizontal row of chips ordered by **frequency of use in the last 30 days**, most-used first. | MUST |
| FR-005 | The last-used payment method is pre-selected, so the common path never touches it. | MUST |
| FR-006 | Save is a single primary action. On save: haptic tick, the row animates into today's list, the keypad resets — the screen is immediately ready for the next entry. | MUST |
| FR-007 | Saving works with no network. The entry appears instantly and is queued for sync (see FR-130). | MUST |
| FR-008 | Amount must be > 0 and ≤ 10,000,000.00. Zero and negative are rejected inline, without a modal. | MUST |
| FR-009 | Date can be changed to any past date, or up to 1 day in the future. Quick options: Today / Yesterday / pick. | MUST |
| FR-010 | An "undo" affordance is available for 5 seconds after saving. | SHOULD |
| FR-011 | Optional: long-press a category chip to log a repeat of the last amount in that category. | COULD |

### Acceptance criteria
- **AC-F1.1** From a cold start on the logging screen, entering `250`, tapping `Food`, tapping `Save` stores an expense of ₹250 dated today. That is 3 taps after the digits.
- **AC-F1.2** With airplane mode on, the same flow succeeds and the entry is visible in history immediately.
- **AC-F1.3** Entering `0` or `-5` shows an inline message and keeps the keypad focused; nothing is saved.
- **AC-F1.4** After saving, the next entry can begin without any navigation.

### Out of scope for F1
Splitting a bill, attaching a photo, tagging a merchant, geolocation. Each adds a decision to the
sacred path.

---

## F2 — Expense history & management

**Goal (BG-2):** answer "where did my money go?" in one screen.

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-020 | History lists expenses newest-first, grouped by day, with a per-day subtotal in the group header. | MUST |
| FR-021 | Each row shows: category icon + name, amount, note (truncated to one line), and payment method as a subtle marker. | MUST |
| FR-022 | A sticky summary bar shows the total for the selected period and the count of entries. | MUST |
| FR-023 | Period selector: This week (default) / This month / Last month / Custom range. | MUST |
| FR-024 | Filter by one or more categories. Active filters are visible and clearable in one tap. | MUST |
| FR-025 | Free-text search across notes, debounced 250 ms, case-insensitive, substring match. | SHOULD |
| FR-026 | Tapping a row opens edit; every field from FR-002 is editable. | MUST |
| FR-027 | Delete via swipe-left, with a 5-second undo snackbar. Deletion is **soft** (`deleted_at`), so sync can propagate it and a restore can recover it. | MUST |
| FR-028 | The list is virtualised and stays at 60 fps with 5,000 rows. | MUST |
| FR-029 | Infinite scroll, cursor-paginated, 50 rows per page. | MUST |
| FR-030 | The empty state is instructional, not decorative: it tells you to log your first expense and shows how. | SHOULD |

### Acceptance criteria
- **AC-F2.1** With 3 expenses today totalling ₹740, the day header for today reads `Today · ₹740`.
- **AC-F2.2** Selecting category filter `Food` shows only Food expenses, and the summary bar total recalculates to match.
- **AC-F2.3** Swiping a row deletes it, and tapping `Undo` within 5 s restores it in place with the same ID.
- **AC-F2.4** Offline edits appear immediately and reconcile after reconnect without duplicating the row.

---

## F3 — Categories

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-040 | Ships with defaults: Food, Groceries, Transport, Bills, Shopping, Health, Entertainment, Rent, Other. | MUST |
| FR-041 | User can create, rename, recolour and re-icon categories. | MUST |
| FR-042 | A category in use cannot be hard-deleted; it is **archived** — hidden from the chip row, retained in history. | MUST |
| FR-043 | Each category has a colour (from a fixed accessible palette) and an icon (from a bundled set). | MUST |
| FR-044 | The `Other` category is permanent and cannot be archived — it is the fallback target. | MUST |
| FR-045 | Chip order is dynamic (FR-004) but the user may pin up to 3 categories to the front. | COULD |

### Acceptance criteria
- **AC-F3.1** Archiving a category with 12 expenses keeps all 12 visible in history with the original category name.
- **AC-F3.2** An archived category no longer appears in the logging chip row.

---

## F4 — Weekly salary plan (envelopes)

**Goal (BG-3).** This is the feature that turns a tracker into a budget.

### Model
A **plan** covers one period (default: a week, Monday–Sunday). It declares expected **income** and
divides it into **allocations** — one per category, plus an implicit `Unallocated` remainder.
This is envelope budgeting: each envelope is filled at the start of the period and spending draws
it down.

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-050 | User can create a plan for an upcoming period: period start (default next Monday), length (default 7 days), and expected income. | MUST |
| FR-051 | User allocates amounts to categories. The screen continuously shows `Income − Σallocations = Unallocated`. | MUST |
| FR-052 | Over-allocation (Σ > income) is **allowed but flagged** — shown in red with the deficit amount. The app warns; it does not forbid. | MUST |
| FR-053 | One-tap "copy last week's plan" to seed a new plan. | MUST |
| FR-054 | An allocation may be marked *fixed* (rent, EMI) so copy-forward preserves it verbatim. | SHOULD |
| FR-055 | Each envelope shows: allocated, spent, remaining, and **safe-to-spend per remaining day** = `remaining / days_left` (floored to the rupee, never below 0). | MUST |
| FR-056 | The plan-level view shows total allocated, total spent, total remaining, and days remaining in the period. | MUST |
| FR-057 | Rollover policy is a per-plan setting: `none` (default — leftovers vanish) or `carry` (leftovers add to the same envelope next period). | SHOULD |
| FR-058 | Exactly one plan may cover any given day; periods must not overlap. Enforced in the write transaction plus a DB index. | MUST |
| FR-059 | If no plan exists for the current period, the plan screen prompts to create one and offers "copy last plan". | MUST |
| FR-060 | A plan is editable mid-period; edits do not retroactively alter spend, only allocations. | MUST |

### Acceptance criteria
- **AC-F4.1** Income ₹20,000 with allocations Food ₹4,000 / Transport ₹2,000 shows Unallocated ₹14,000.
- **AC-F4.2** Allocating ₹25,000 against ₹20,000 income shows an over-allocation warning of ₹5,000 and still saves.
- **AC-F4.3** On Wednesday of a Mon–Sun plan, Food allocated ₹4,000 with ₹1,600 spent shows remaining ₹2,400 and safe-to-spend ₹480/day (5 days left, including today).
- **AC-F4.4** Creating a plan that overlaps an existing plan's period is rejected with a clear message naming the conflict.

---

## F5 — Budgets & threshold alerts

**Goal (BG-4): warn before the breach.**

A **budget** is a recurring spending limit, distinct from a plan allocation: a plan is *this
week's intent*; a budget is *a standing rule*. A plan allocation may optionally generate a budget
automatically.

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-061 | User can set an overall budget and/or per-category budgets. | MUST |
| FR-062 | Budget period is `weekly` or `monthly`. Weekly is the default and aligns with the plan period. | MUST |
| FR-063 | Alert thresholds are configurable per budget; defaults are **80%** and **100%**. | MUST |
| FR-064 | Each threshold fires **at most once per budget, per period** — the alert ledger guarantees this. | MUST |
| FR-065 | Beyond 100%, one additional alert fires per further 25% (125%, 150%, …), capped at 3 per period, so a runaway budget cannot spam. | SHOULD |
| FR-066 | Alert evaluation runs immediately after every expense write (local, synchronous) — not on a timer — so the warning arrives at the moment of spending. | MUST |
| FR-067 | Alerts are delivered as a native local notification when the app is backgrounded, and as an in-app banner when it is foregrounded. Never both. | MUST |
| FR-068 | Deleting or editing an expense downward does **not** rescind an already-fired alert, but it does reset the ledger so the threshold can fire again if re-crossed. | MUST |
| FR-069 | A budgets screen lists each budget with a progress bar banded: green <80%, amber 80–99%, red ≥100%. | MUST |
| FR-070 | Alerts must fire correctly when the expense was created offline: evaluation is client-side against the local store, and the server re-evaluates on sync without producing a duplicate notification. | MUST |

### Acceptance criteria
- **AC-F5.1** Weekly Food budget ₹4,000. Spending that takes the total from ₹3,100 to ₹3,250 (81%) fires exactly one 80% alert.
- **AC-F5.2** A further expense to ₹3,600 (90%) fires nothing.
- **AC-F5.3** Crossing ₹4,000 fires exactly one 100% alert.
- **AC-F5.4** Deleting an expense back to ₹3,000 then re-crossing ₹3,200 fires the 80% alert once more — not twice.
- **AC-F5.5** With the app open, the alert is an in-app banner and **no** system notification appears.
- **AC-F5.6** With the app backgrounded and offline, the alert still appears as a system notification.

---

## F6 — Reminders & notifications

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-080 | Daily reminder: "Log today's spending" at a user-chosen time (default 21:00), on user-chosen days (default all 7). | MUST |
| FR-081 | The daily reminder is **suppressed** if at least one expense was already logged that day. Nagging is the fastest way to get a notification channel muted. | MUST |
| FR-082 | Weekly plan reminder: "Plan next week" on a chosen day/time (default Sunday 18:00), suppressed if a plan for the upcoming period already exists. | MUST |
| FR-083 | All reminders are individually toggleable, and there is a single global mute. | MUST |
| FR-084 | Notification permission is requested **contextually** — the first time the user enables a reminder — never on first launch. | MUST |
| FR-085 | If permission is denied, reminder settings show an inline explanation and a deep link to system settings. The app remains fully functional. | MUST |
| FR-086 | On Android 14+, exact-alarm capability is checked on every app foreground; if unavailable, the app degrades to inexact alarms and says so once in Settings. | MUST |
| FR-087 | All scheduled notifications are re-armed on app foreground and after device reboot. | MUST |
| FR-088 | Tapping a notification deep-links to the relevant screen: reminder → log screen; budget alert → that budget's detail. | SHOULD |
| FR-089 | Separate Android notification channels: `Reminders` and `Budget alerts`, so they can be muted independently. | SHOULD |

### Acceptance criteria
- **AC-F6.1** With the daily reminder at 21:00 and an expense logged at 13:00, no notification appears at 21:00.
- **AC-F6.2** With no expense logged that day, the notification appears at 21:00 ±1 min (exact alarms) or ±10 min (inexact).
- **AC-F6.3** Denying the permission leaves every other feature working, with no repeated prompts.
- **AC-F6.4** After a device reboot, the next day's reminder still fires.

---

## F7 — Insights (deliberately one screen)

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-100 | A weekly summary: total spent, vs. plan, vs. last week (absolute + %), and the top 3 categories. | SHOULD |
| FR-101 | Exactly one chart: a 7-bar daily-spend chart for the current period, with the daily-average line overlaid. | SHOULD |
| FR-102 | A category breakdown as a ranked list with proportional bars — **not** a pie chart, which is unreadable at small sizes and with many categories. | SHOULD |
| FR-103 | No drill-down, no date compare, no exports from this screen. It answers one question and stops. | MUST |

---

## F8 — Data ownership

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-110 | Export expenses in a date range to CSV with a documented, stable column order. | SHOULD |
| FR-111 | Full backup to a single JSON file (all tables, schema version stamped). | SHOULD |
| FR-112 | Restore from a backup file, with an explicit `merge` or `replace` choice and a confirmation of counts before writing. | SHOULD |
| FR-113 | Backup files are portable between devices and versions; the restore path validates and migrates the schema version. | MUST |

---

## F9 — Settings & app lock

| ID | Requirement | Priority |
| --- | --- | --- |
| FR-120 | Settings: currency symbol, week start day, theme (system/light/dark), default payment method. | SHOULD |
| FR-121 | Optional app lock via device biometric/PIN on launch and on resume after 5 minutes. | SHOULD |
| FR-122 | Manage categories, budgets and reminders from Settings — not from the logging screen. | MUST |
| FR-123 | An "About" section showing app version, backend version, last successful sync time, and pending outbox count. | SHOULD |

---

## 2. Cross-cutting requirements

| ID | Requirement |
| --- | --- |
| FR-130 | Every write is available offline and queued in an outbox; the UI never blocks on the network. |
| FR-131 | All IDs are client-generatable UUIDv7 so an offline-created record has its final ID from birth. |
| FR-132 | All money is stored and transmitted as an integer number of minor units (paise). Floats are forbidden end to end. |
| FR-133 | All destructive actions are undoable for 5 seconds or require confirmation — never both, never neither. |
| FR-134 | The app never shows a raw error string, stack trace, or HTTP status to the user. |
| FR-135 | Every list, chart and total respects the user's week-start setting. |

---

## 3. Release definition

**v1.0 ships when:** F1–F6 are complete, F7–F9 are at least at MUST level, the success metrics in
the BRD can be measured, and a signed APK produced by CI has been installed and used for seven
consecutive days without an `s1` bug.
