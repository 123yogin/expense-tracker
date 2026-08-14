# UX Flows & Wireframes

**Doc ID:** DES-003 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

---

## 1. Screen map

Five tabs. Not six. The bottom bar is the entire navigation model — no nested tabs, no hamburger,
no drawer.

```
┌──────────────────────────────────────────────────────────────┐
│                        APP SHELL                             │
│  ┌────────────────────────────────────────────────────────┐  │
│  │                    active screen                       │  │
│  └────────────────────────────────────────────────────────┘  │
│  ┌────────────────────────────────────────────────────────┐  │
│  │  [ Log* ]  [ History ]  [ Plan ]  [ Budget ]  [ More ]  │  │
│  └────────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────┘
        * = default landing screen, always (FR-001)

Log ──────────► (save) ─► stays on Log, list updates
History ──────► tap row ─► Edit sheet ──► save/delete ─► back to History
Plan ─────────► no plan? ─► Create plan ──► Plan detail (envelopes)
Budget ───────► tap budget ─► Budget detail (this period's expenses)
More ─────────► Categories | Reminders | Insights | Data | Settings | About
```

**Why Log is the landing screen and not a dashboard:** a dashboard is a screen you look at; the
logging screen is a screen you use. The app is opened to *do* one thing, ~6 times a day. Every
competitor that lands on a dashboard costs its user two taps per log, forever.

---

## 2. Screens

### 2.1 Log (the critical path)

```
┌────────────────────────────────────────────┐
│  Today, Thu 14 Aug            ₹740 spent   │ ← context strip: tap date to change
├────────────────────────────────────────────┤
│                                            │
│              ₹ 2 5 0                       │ ← amount display, 56px, tabular figures
│              ───────                       │
│                                            │
├────────────────────────────────────────────┤
│  🍽 Food   🚌 Transport   🛒 Groceries  ›  │ ← chips, usage-ordered (FR-004),
│                                            │   horizontally scrollable, selected = filled
├────────────────────────────────────────────┤
│  📝 Add a note (optional)                  │ ← collapsed; expands on tap only
├────────────────────────────────────────────┤
│    1        2        3                     │
│    4        5        6                     │ ← custom keypad, NOT the OS keyboard
│    7        8        9                     │
│    .        0        ⌫                     │
├────────────────────────────────────────────┤
│  💳 UPI ▾           ┌──────────────────┐   │ ← payment method: last-used, pre-set
│                     │      SAVE        │   │ ← thumb zone, 56px tall
│                     └──────────────────┘   │
├────────────────────────────────────────────┤
│  [ Log* ]  [History]  [Plan]  [Budget]  [More]
└────────────────────────────────────────────┘
```

**Tap accounting for "₹250 on Food" (FR-070, ≤3 taps):**
`2` `5` `0` (digits — the input, not interaction taps) → tap `Food` → tap `Save`. **2 taps.**
Adding a note or changing the date costs more, and both are opt-in.

**Why a custom keypad and not `<input type="number">`:** the OS keyboard takes 200–400 ms to
animate in, occupies unpredictable height causing layout shift, and puts the decimal key in a
different place on every Android skin. A custom keypad is instant, fixed-layout, and lets the
digit keys be 64 dp tall.

**Save interaction sequence (all local, ≤150 ms — NFR-003):**
1. Haptic `impactLight`
2. Amount collapses upward; the row slides into the day list behind the sheet
3. Keypad clears; category selection **persists** (the next expense is often the same category)
4. Snackbar: `Saved ₹250 · Food` with `Undo` for 5 s
5. If a budget threshold was crossed → in-app banner appears *above* the snackbar, never instead of it

**States**
| State | Treatment |
| --- | --- |
| Amount empty | Save disabled at 38% opacity — visible but inert, so its position is learnable |
| Amount `0` or `-` | Inline red hint under the amount: "Enter an amount above zero". No modal, no toast (FR-008) |
| No category selected | Save disabled; the chip row pulses on the first Save attempt only |
| Offline | A small dot on the context strip: `●  Offline` — informational, never blocking |
| Saving | No spinner. The write is local and instant; a spinner would imply the network matters |

### 2.2 History

```
┌────────────────────────────────────────────┐
│  History                          🔍  ⚙   │
├────────────────────────────────────────────┤
│  ┌──────────────────────────────────────┐  │
│  │ This week ▾   │  ₹6,420  ·  23 items │  │ ← sticky summary (FR-022)
│  └──────────────────────────────────────┘  │
│  [ Food ✕ ]  [ Transport ✕ ]     Clear     │ ← active filters, only when filtering
├────────────────────────────────────────────┤
│  Today · Thu 14 Aug                  ₹740  │ ← day group header w/ subtotal (FR-020)
│  ┌──────────────────────────────────────┐  │
│  │ 🍽  Food                       ₹250  │  │
│  │     Lunch at office            · UPI │  │
│  ├──────────────────────────────────────┤  │
│  │ 🚌  Transport                  ₹490  │  │
│  │     Airport cab              · Card  │  │
│  └──────────────────────────────────────┘  │
│  Yesterday · Wed 13 Aug            ₹1,200  │
│  ┌──────────────────────────────────────┐  │
│  │ 🛒  Groceries                ₹1,200  │  │
│  └──────────────────────────────────────┘  │
│                    ⋮                       │ ← infinite scroll, 50/page (FR-029)
├────────────────────────────────────────────┤
│  [Log]  [History*]  [Plan]  [Budget]  [More]
└────────────────────────────────────────────┘
```

- **Swipe left** on a row → deletes with a 5 s `Undo` snackbar (FR-027). Swipe right does nothing,
  deliberately: two-directional swipe on a vertically scrolled list produces accidental actions,
  and an accidental delete violates the product's core promise.
- **Tap** a row → edit sheet (§2.3).
- **Search** (🔍) slides a field under the summary bar; 250 ms debounce (FR-025).
- **Empty state:** `No expenses this week.` + `Log your first one →` which switches to the Log tab
  with the keypad focused. Instructional, not decorative (FR-030).

### 2.3 Edit expense (bottom sheet)

```
┌────────────────────────────────────────────┐
│  ───                                       │ ← drag handle; swipe down = cancel
│  Edit expense                        Delete│
├────────────────────────────────────────────┤
│  Amount      ₹ 250                         │
│  Category    🍽 Food ▾                     │
│  Date        Thu 14 Aug 2026 ▾             │
│  Note        Lunch at office               │
│  Paid with   UPI ▾                         │
├────────────────────────────────────────────┤
│         Cancel        │       Save         │
└────────────────────────────────────────────┘
```
A sheet, not a full screen: editing modifies something visible behind it, and keeping the list in
view preserves context. `Delete` sits top-right, far from `Save`.

### 2.4 Plan

**Empty (no plan for the upcoming period — FR-059):**
```
┌────────────────────────────────────────────┐
│  Plan                                      │
├────────────────────────────────────────────┤
│                                            │
│              📅                            │
│      No plan for 18–24 Aug                 │
│   Decide where your salary goes before     │
│           the week starts.                 │
│                                            │
│      ┌────────────────────────────┐        │
│      │    Copy last week's plan   │        │ ← primary: the 1-tap path (FR-053)
│      └────────────────────────────┘        │
│      ┌────────────────────────────┐        │
│      │      Start from scratch    │        │
│      └────────────────────────────┘        │
└────────────────────────────────────────────┘
```

**Editor:**
```
┌────────────────────────────────────────────┐
│  ← Plan · Mon 18 – Sun 24 Aug              │
├────────────────────────────────────────────┤
│  Income for this week                      │
│  ₹ 20,000                                  │
├────────────────────────────────────────────┤
│  Unallocated              ₹14,000          │ ← live on every keystroke (FR-051)
│  ████████████░░░░░░░░░░░░░░░░ 30% assigned │
├────────────────────────────────────────────┤
│  🍽 Food                    ₹  4,000    📌 │ ← 📌 = fixed (FR-054)
│  🚌 Transport               ₹  2,000       │
│  🏠 Rent                    ₹      0    📌 │
│  ＋ Add category                            │
├────────────────────────────────────────────┤
│  Leftovers:  ( ) Carry over   (•) Reset    │ ← rollover policy (FR-057)
├────────────────────────────────────────────┤
│              Save plan                     │
└────────────────────────────────────────────┘
```
Over-allocated (FR-052) replaces the Unallocated row with `⚠ Over-allocated by ₹5,000` in red —
and **Save remains enabled**. The app's job is to inform, not to refuse. A budget tool that blocks
you when reality disagrees with the plan is a tool you stop opening.

**Active plan view:**
```
┌────────────────────────────────────────────┐
│  This week · Mon 11 – Sun 17 Aug           │
│  ₹6,420 of ₹20,000        4 days left      │
│  ██████████░░░░░░░░░░░░░░░░░░░░░ 32%       │
├────────────────────────────────────────────┤
│  🍽 Food                                   │
│  ₹1,600 of ₹4,000        ₹480/day safe     │ ← FR-055
│  ████████████░░░░░░░░░░░░░░░░░░  40%       │
├────────────────────────────────────────────┤
│  🚌 Transport                              │
│  ₹2,100 of ₹2,000     ⚠ over by ₹100       │
│  ████████████████████████████████ 105%     │ ← red, capped bar, explicit overage
├────────────────────────────────────────────┤
│  🛒 Groceries      + ₹500 carried          │ ← carried-in shown as a distinct line
│  ₹0 of ₹2,500            ₹625/day safe     │
└────────────────────────────────────────────┘
```

**Safe-to-spend is the number this screen exists for.** "₹2,400 remaining" is arithmetic;
"₹480 a day for 5 days" is a decision you can act on at the counter.

### 2.5 Budgets

```
┌────────────────────────────────────────────┐
│  Budgets                              ＋   │
├────────────────────────────────────────────┤
│  Overall · weekly                          │
│  ₹6,420 of ₹15,000                    43%  │
│  ██████████████░░░░░░░░░░░░░░░  ✓ On track │
├────────────────────────────────────────────┤
│  🍽 Food · weekly                          │
│  ₹3,250 of ₹4,000                     81%  │
│  ██████████████████████████░░░  ⚠ Close    │ ← amber band
├────────────────────────────────────────────┤
│  🚌 Transport · weekly                     │
│  ₹2,100 of ₹2,000                    105%  │
│  ████████████████████████████  ✕ Over      │ ← red band
└────────────────────────────────────────────┘
```

Bands carry an **icon and a word** as well as colour (NFR-073): `✓ On track` / `⚠ Close` /
`✕ Over`. Roughly 1 in 12 men has a colour vision deficiency; a red-vs-green-only progress bar is
unreadable to them, and it also fails in bright sunlight for everyone.

### 2.6 More → Settings

```
More
├── Categories          manage, archive, reorder      (FR-041)
├── Reminders           daily log · weekly plan       (FR-080–083)
├── Insights            weekly summary                (F7)
├── Data                export CSV · backup · restore (F8)
├── Preferences         currency · week start · theme · default payment
├── Security            app lock
└── About               app version · backend version
                        last sync · pending · failed  (FR-123)
```

**Reminders sub-screen:**
```
┌────────────────────────────────────────────┐
│  ← Reminders                               │
├────────────────────────────────────────────┤
│  Daily log reminder              [ ●──]    │
│  At  21:00                                 │
│  On  M T W T F S S   (all selected)        │
│  ☑ Skip if I already logged today          │ ← FR-081
├────────────────────────────────────────────┤
│  Plan next week                  [ ●──]    │
│  Sunday at 18:00                           │
│  ☑ Skip if next week is already planned    │
├────────────────────────────────────────────┤
│  Mute all notifications          [──○ ]    │
├────────────────────────────────────────────┤
│  ⓘ Exact timing is off on this device.     │ ← only when Android 14+ denies exact
│    Reminders may arrive up to 10 minutes   │   alarms (FR-086)
│    late.  Fix in system settings →         │
└────────────────────────────────────────────┘
```

### 2.7 Insights (one screen, one chart — FR-103)

```
┌────────────────────────────────────────────┐
│  This week · Mon 11 – Sun 17 Aug           │
├────────────────────────────────────────────┤
│  ₹6,420 spent                              │
│  ↓ ₹1,180 (15%) less than last week        │
├────────────────────────────────────────────┤
│   ₹                                        │
│  2k ┤    ▇                                 │
│  1k ┤ ▇  ▇     ▇  ▇                        │
│   ─ ┼─▇──▇──▇──▇──▇──░──░─  ← avg line     │
│     M  T  W  T  F  S  S                    │
├────────────────────────────────────────────┤
│  Where it went                             │
│  🍽 Food        ₹2,600  ████████████  40%  │
│  🛒 Groceries   ₹1,900  █████████     30%  │
│  🚌 Transport   ₹1,120  █████         17%  │
└────────────────────────────────────────────┘
```
Ranked bars, not a pie chart (FR-102): angle is the hardest visual channel to compare accurately,
and pie slices become unreadable below ~8% — which is where most categories live.

---

## 3. Core flows

### 3.1 First run (onboarding — three screens, skippable)
```
Launch → "Track spending in 3 taps."      [Next]
       → "What's your weekly income?"     [₹____] [Skip]
       → "Pick your usual categories"     (defaults pre-selected) [Done]
       → Log screen, keypad focused
```
No account creation, no permission prompts, no tour. Notification permission is requested later,
in context (FR-084). Total time to first logged expense: under 30 seconds, including onboarding.

### 3.2 The daily loop
```
21:00  notification "Log today's spending"  (only if nothing logged — FR-081)
   └─► tap → app opens on Log, keypad focused
         └─► ₹250 → Food → Save
               └─► crossed 80% of the Food budget?
                     └─► in-app banner: "Food budget 81% used · ₹750 left this week"
```

### 3.3 The weekly loop
```
Sunday 18:00  "Plan next week"  (only if unplanned — FR-082)
   └─► tap → Plan tab, empty state
         └─► "Copy last week's plan"
               └─► adjust one or two numbers → Save
                     └─► budgets auto-sync from allocations (ADR-009)
```

### 3.4 Budget alert decision tree
```
expense saved
   └─ threshold crossed?
        ├─ no  → nothing
        └─ yes → already in ledger for this budget+period+threshold?
                   ├─ yes → nothing              (FR-064)
                   └─ no  → notifications muted globally?
                              ├─ yes → record in ledger (channel=suppressed), deliver nothing
                              └─ no  → app in foreground?
                                         ├─ yes → in-app banner       (FR-067)
                                         └─ no  → local notification
```
The ledger is written **even when muted**. Otherwise, unmuting would unleash a backlog of stale
alerts about money already spent.

---

## 4. Interaction rules

| Rule | Detail |
| --- | --- |
| Thumb zone | Every primary action sits in the bottom third. Destructive ones sit at the top. |
| Confirmations | Reversible actions get a 5 s Undo; irreversible ones get a dialog. Never both, never neither (FR-133). |
| Loading | Local reads render synchronously. Network reads show a skeleton of the correct dimensions — never a spinner that reflows the layout. |
| Errors | Human sentence + one action. Never a status code, never a stack trace (FR-134). |
| Motion | 150 ms for feedback, 250 ms for transitions, `ease-out`. Zero motion under `prefers-reduced-motion` (NFR-077). |
| Haptics | On save, on threshold crossing, on delete. Nowhere else — haptics stop meaning anything if everything buzzes. |
| Numbers | Tabular figures everywhere, so digits do not shift as totals change. |
| Currency | Symbol always attached, grouped by Indian convention (`₹1,20,000`). |

---

## 5. Error and edge-case states

| Situation | Treatment |
| --- | --- |
| Offline | `●  Offline` dot in the context strip. Nothing is disabled. |
| Sync failing repeatedly | A one-line banner in More → About only. Never on the Log screen — the user cannot act on it while paying for coffee. |
| Dead-lettered item | More → About shows `3 items failed to sync` with a `Retry` action and a viewer (NFR-024). |
| Notification permission denied | Inline in Reminders, with a system-settings link. Asked once, never again (FR-085). |
| Category archived while selected | Selection falls back to `Other`, with a toast explaining why. |
| Plan period already exists | Inline message on the date field, naming the conflicting range (FR-058). |
| Clock changed / DST | Reminders are wall-clock scheduled, so nothing needs to happen (Data model §3.7). |
| Restore file from a newer schema | Refuse: "This backup is from a newer version. Update the app first." |

---

## 6. Accessibility checklist (per screen)

- [ ] Every interactive element ≥44×44 dp (NFR-071)
- [ ] Contrast ≥4.5:1 body, ≥3:1 large text and UI boundaries (NFR-072)
- [ ] Meaning never carried by colour alone (NFR-073)
- [ ] Screen-reader labels: amounts announced as "two hundred fifty rupees", not "2-5-0"
- [ ] Focus order matches visual order; visible focus ring on the web build
- [ ] Layout survives 200% font scaling without clipping (NFR-076)
- [ ] Both themes verified (NFR-078)
- [ ] Keypad usable one-handed, either hand
