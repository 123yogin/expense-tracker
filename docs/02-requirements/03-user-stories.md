# User Stories & Acceptance Tests

**Doc ID:** REQ-003 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

Estimates are ideal focused hours (`E`). Stories are ordered by build sequence, not priority — a
story's position is where it should be built, given its dependencies.

---

## Epic 1 — Foundation (M0)

### US-001 — Repository and CI skeleton `E: 4h`
**As** the developer, **I want** a repo with backend, frontend and CI in place, **so that** every
later story merges into a working pipeline.

```gherkin
Given a fresh clone of the repository
When I push a branch and open a PR
Then CI runs backend lint, typecheck and tests, and frontend lint, typecheck and build
And the PR cannot merge while any job fails
```

### US-002 — Health endpoint and app shell `E: 3h`
```gherkin
Given the backend is running
When the frontend loads
Then it displays the backend version and status from /api/v1/health
And when the backend is unreachable it shows an offline indicator instead of an error page
```

### US-003 — Capacitor Android wrapper `E: 4h`
```gherkin
Given the frontend builds to dist/
When I run npm run build && npx cap sync android && ./gradlew assembleDebug
Then an APK is produced
And installing it on a device shows the app shell full-screen with correct safe-area insets
```

### US-004 — CI builds a debug APK `E: 4h`
```gherkin
Given a push to main
When the android workflow runs
Then a debug APK is uploaded as a workflow artifact
And the artifact installs and launches on a physical device
```

---

## Epic 2 — Log an expense (M1) · covers F1

### US-010 — Expense data model and migration `E: 3h`
```gherkin
Given a clean database
When I run alembic upgrade head
Then tables expense, category and settings exist with the columns in the data model doc
And expense.amount_minor is an INTEGER, never a REAL
```

### US-011 — Create/list expense API `E: 4h`
```gherkin
Given an authenticated client
When it POSTs a valid expense with a client-supplied UUID
Then the API returns 201 with the created resource

Given the same POST is retried with the same id and Idempotency-Key
Then the API returns 200 with the identical resource and does not create a duplicate

When it POSTs amount_minor = 0
Then the API returns 422 with error code VALIDATION_ERROR and a field-level message
```

### US-012 — Quick-add screen `E: 8h` · **the most important story in this project**
```gherkin
Given I open the app
Then the log screen is shown with the numeric keypad visible and the amount field focused
And no other screen is shown first

Given I type 250, tap the Food chip, and tap Save
Then an expense of ₹250 in Food dated today is stored
And that is 3 taps after entering the digits
And the keypad resets ready for the next entry within 300ms
And a short haptic tick is emitted
```

### US-013 — Category chips ordered by usage `E: 4h`
```gherkin
Given Food was used 20 times and Transport 3 times in the last 30 days
When the log screen renders
Then Food appears before Transport in the chip row

Given a category is archived
Then it does not appear in the chip row
```

### US-014 — Offline-first write path `E: 8h`
```gherkin
Given the device has no network
When I save an expense
Then it is written to IndexedDB and appears in the list immediately
And it is enqueued in the outbox with status pending
And no error is shown to me

Given the network returns
When the sync runs
Then the outbox entry is POSTed, the server accepts it, and its status becomes synced
And the expense is never duplicated in the list
```

### US-015 — Amount validation `E: 2h`
```gherkin
When I enter 0 and tap Save
Then an inline message "Enter an amount above zero" is shown, the keypad stays focused, and nothing is saved

When I enter more than 2 decimal places
Then further decimal input is ignored
```

### US-016 — Date selection `E: 3h`
```gherkin
Given the log screen
Then the date defaults to today
When I tap the date control
Then I can choose Today, Yesterday, or a specific date
And dates more than 1 day in the future are not selectable
```

### US-017 — Save confirmation and undo `E: 3h`
```gherkin
When an expense is saved
Then a snackbar appears with an Undo action for 5 seconds
When I tap Undo within 5 seconds
Then the expense is removed locally and its pending outbox entry is cancelled before it is sent
```

---

## Epic 3 — History (M1) · covers F2

### US-020 — Grouped history list `E: 6h`
```gherkin
Given expenses on 2026-08-14 (₹250, ₹490) and 2026-08-13 (₹1,200)
When I open History
Then I see a group header "Today · ₹740" above the two entries
And a group header "Yesterday · ₹1,200" above the third
And groups are ordered newest first
```

### US-021 — Period selector and summary bar `E: 4h`
```gherkin
Given the period is "This week"
Then the summary bar shows the sum and count of expenses in the current week using my week-start setting
When I switch to "Last month"
Then both the list and the summary bar update to that range
```

### US-022 — Category filter `E: 3h`
```gherkin
When I select the Food and Transport filters
Then only those categories are listed and the summary total matches their sum
And the active filters are shown as removable chips
```

### US-023 — Note search `E: 3h`
```gherkin
When I type "uber" in search
Then after 250ms only expenses whose note contains "uber" (case-insensitive) are shown
```

### US-024 — Edit an expense `E: 4h`
```gherkin
When I tap an expense row
Then an edit sheet opens with every field pre-filled
When I change the amount and save
Then the list, the day subtotal and the period total all update
And budget alert state is re-evaluated for the affected period
```

### US-025 — Soft delete with undo `E: 4h`
```gherkin
When I swipe an expense left
Then it is removed from the list and a 5-second Undo snackbar appears
When the 5 seconds elapse
Then deleted_at is set locally and a delete is queued in the outbox
When I tap Undo instead
Then the row returns in its original position with the same id
```

### US-026 — Pagination and virtualisation `E: 5h`
```gherkin
Given 5,000 expenses exist
When I scroll the history list
Then scrolling stays above 55 fps
And rows load 50 at a time by cursor as I approach the end
```

---

## Epic 4 — Categories (M1) · covers F3

### US-030 — Seed default categories `E: 2h`
```gherkin
Given a first run with an empty database
Then the 9 default categories exist with their icons and colours
And "Other" is marked permanent
```

### US-031 — Manage categories `E: 5h`
```gherkin
When I create a category with a name, colour and icon
Then it is available on the log screen immediately

When I archive a category that has expenses
Then it disappears from the chip row
And its existing expenses still display its name and colour in history
And no expense is orphaned

When I try to archive "Other"
Then the action is unavailable and the reason is shown
```

---

## Epic 5 — Weekly plan (M2) · covers F4

### US-040 — Plan and allocation model `E: 4h`
```gherkin
Given the plan tables exist
When I insert two plans with overlapping periods
Then the write is rejected
```

### US-041 — Create a weekly plan `E: 6h`
```gherkin
When I open Plan with no plan for next week
Then I am prompted to create one, with period start defaulting to next Monday and length 7 days
When I enter income 20000 and allocate Food 4000 and Transport 2000
Then Unallocated shows ₹14,000 and updates on every keystroke
When I save
Then the plan is active for that period
```

### US-042 — Over-allocation warning `E: 2h`
```gherkin
Given income ₹20,000
When allocations total ₹25,000
Then a warning shows "Over-allocated by ₹5,000" in red
And saving is still allowed
```

### US-043 — Copy last week's plan `E: 3h`
```gherkin
Given a plan exists for the previous period
When I tap "Copy last week"
Then income and all allocations are pre-filled from it
And allocations marked fixed are copied verbatim and flagged as such
```

### US-044 — Envelope progress and safe-to-spend `E: 6h`
```gherkin
Given a Mon–Sun plan with Food allocated ₹4,000 and ₹1,600 spent, and today is Wednesday
Then the Food envelope shows allocated ₹4,000, spent ₹1,600, remaining ₹2,400
And safe-to-spend shows ₹480 per day for 5 remaining days

Given an envelope is fully spent
Then remaining shows ₹0, safe-to-spend shows ₹0, and the bar is red — never a negative per-day figure
```

### US-045 — Rollover policy `E: 4h`
```gherkin
Given a plan with rollover = carry and ₹500 unspent in Food
When the next period's plan is created by copy
Then Food's effective envelope is its allocation plus ₹500, shown as a distinct "carried" line

Given rollover = none
Then nothing is carried and no carried line is shown
```

---

## Epic 6 — Budgets and alerts (M3) · covers F5

### US-050 — Budget model and CRUD `E: 5h`
```gherkin
When I create a weekly budget of ₹4,000 for Food with thresholds 80 and 100
Then it appears on the Budgets screen with a progress bar reflecting current-period spend
```

### US-051 — Budget status calculation `E: 5h`
```gherkin
Given a weekly Food budget of ₹4,000 and ₹3,250 spent this week
When I request budget status
Then it returns spent 325000, limit 400000, percent 81.25, band "warning", remaining 75000
And the period boundaries respect my week-start setting
```

### US-052 — Threshold evaluation with a dedupe ledger `E: 8h`
```gherkin
Given a ₹4,000 weekly Food budget with spend at ₹3,100
When an expense of ₹150 is saved, taking spend to ₹3,250 (81%)
Then exactly one 80% alert is produced and recorded in the alert ledger

When another ₹350 is saved (90%)
Then no alert is produced

When spend crosses ₹4,000
Then exactly one 100% alert is produced

When I delete expenses back to ₹3,000
Then the 80% ledger entry for this period is cleared
When spend crosses ₹3,200 again
Then the 80% alert is produced once more, not twice
```

### US-053 — Alert delivery routing `E: 5h`
```gherkin
Given the app is in the foreground
When an alert is produced
Then an in-app banner is shown and no system notification is posted

Given the app is backgrounded
When an alert is produced
Then a system notification is posted on the "Budget alerts" channel
And tapping it opens that budget's detail screen
```

### US-054 — Offline alert evaluation `E: 5h`
```gherkin
Given the device is offline
When I save an expense that crosses 80%
Then the alert is evaluated locally and delivered
When the device reconnects and the expense syncs
Then the server records the same alert as already delivered and no second notification appears
```

---

## Epic 7 — Reminders (M3–M4) · covers F6

### US-060 — Reminder settings `E: 4h`
```gherkin
When I open Reminders in Settings
Then I can toggle the daily log reminder, set its time and its days
And I can toggle the weekly plan reminder and set its day and time
And a global mute switch disables all of them without losing my settings
```

### US-061 — Contextual permission request `E: 3h`
```gherkin
Given a fresh install
When I first open the app
Then no notification permission prompt appears
When I enable the daily reminder for the first time
Then the permission prompt appears with a preceding one-line explanation
When I deny it
Then the toggle reverts, an inline explanation with a link to system settings is shown, and I am never auto-prompted again
```

### US-062 — Daily reminder scheduling and suppression `E: 6h`
```gherkin
Given the daily reminder is set to 21:00
And I logged an expense at 13:00 today
Then no notification is delivered at 21:00

Given I have logged nothing today
Then a notification is delivered at 21:00

Given the app is force-stopped and the device is rebooted
Then tomorrow's reminder still fires
```

### US-063 — Weekly plan reminder `E: 3h`
```gherkin
Given the weekly reminder is Sunday 18:00 and no plan exists for the coming week
Then a notification "Plan next week's spending" is delivered on Sunday at 18:00
Given a plan for the coming week already exists
Then no notification is delivered
```

### US-064 — Android 14 exact-alarm handling `E: 5h`
```gherkin
Given the device runs Android 14+
When the app comes to the foreground
Then it checks whether exact alarms are permitted
And if they are not, reminders are scheduled inexactly and Settings shows a one-time explanation with a link
And no functionality other than timing precision is lost
```

### US-065 — Re-arm on foreground `E: 3h`
```gherkin
When the app comes to the foreground
Then all enabled reminders are cancelled and rescheduled from current settings
And no duplicate notification is ever delivered as a result
```

---

## Epic 8 — Insights, data and settings (M4) · covers F7–F9

### US-070 — Weekly summary and daily bar chart `E: 6h`
```gherkin
When I open Insights
Then I see this period's total, the delta vs last period in ₹ and %, and my top 3 categories
And a 7-bar daily chart with a dashed daily-average line
And the chart is readable in both light and dark themes
```

### US-071 — CSV export `E: 3h`
```gherkin
When I export a date range to CSV
Then a file downloads with header: date,category,amount,note,payment_method
And amounts are written as decimal strings with exactly 2 places
And the file opens correctly in a spreadsheet with non-ASCII notes intact
```

### US-072 — Backup and restore `E: 6h`
```gherkin
When I create a backup
Then a single JSON file containing every table and a schema_version is produced

When I restore that file into an empty install with mode "replace"
Then every expense, category, plan, budget and reminder is recreated with identical ids
And a summary of counts is shown for confirmation before anything is written
```

### US-073 — App lock `E: 4h`
```gherkin
Given app lock is enabled
When I launch the app
Then I must pass device biometric or PIN before any data is visible
When I return to the app within 5 minutes
Then I am not challenged again
```

---

## Epic 9 — Release (M5)

### US-080 — Signed release APK from a tag `E: 6h`
```gherkin
Given secrets ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD are set
When I push tag v1.0.0
Then CI builds a signed release APK
And attaches it to a GitHub Release with notes generated from the commit history
And the APK installs on a device with no prior version present
```

### US-081 — Version consistency check `E: 2h`
```gherkin
When the release workflow runs for tag vX.Y.Z
Then it fails if package.json version, backend version, or Android versionName disagree with X.Y.Z
```

---

## Estimate roll-up

| Epic | Milestone | Hours |
| --- | --- | --- |
| 1 Foundation | M0 | 15 |
| 2 Log | M1 | 32 |
| 3 History | M1 | 29 |
| 4 Categories | M1 | 7 |
| 5 Plan | M2 | 25 |
| 6 Budgets & alerts | M3 | 28 |
| 7 Reminders | M3–M4 | 24 |
| 8 Insights/data/settings | M4 | 19 |
| 9 Release | M5 | 8 |
| **Total** | | **187 h** |

At ~10 focused hours a week that is roughly 19 weeks; at ~20 hours a week, about 10.
Add 20% for unknowns you have not met yet — call it **8 to 14 weeks of real time.**
