# Component Inventory

**Doc ID:** FE-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

Every component, its owner, and its props. **A component enters `components/` only when it is used
by two different features.** Until then it lives inside the feature that needs it — premature
sharing is how a design system becomes a pile of props.

---

## 1. Shared components (`src/components/`)

### Primitives

| Component | Props | Notes |
| --- | --- | --- |
| `Button` | `variant: 'primary'\|'secondary'\|'ghost'\|'danger'`, `size: 'md'\|'lg'`, `disabled`, `loading`, `onClick`, `children` | Min height 44 dp (NFR-071). `loading` disables and shows a spinner **in place** — never resizes |
| `IconButton` | `icon`, `label` (required), `onClick`, `variant` | `label` is required and feeds `aria-label`. A required prop is the cheapest a11y enforcement there is |
| `Sheet` | `open`, `onClose`, `title`, `children`, `snapPoints?` | Bottom sheet. Focus trap, swipe-to-dismiss, `Esc` closes, restores focus on close |
| `Dialog` | `open`, `onConfirm`, `onCancel`, `title`, `body`, `destructive?` | Only for irreversible actions (FR-133) |
| `Chip` | `label`, `icon?`, `color?`, `selected`, `onClick`, `onRemove?` | Category chips and filter chips |
| `Snackbar` | `message`, `action?: {label, onClick}`, `durationMs` | Singleton queue; max 1 visible; 5 s default |
| `Banner` | `tone: 'info'\|'warning'\|'error'`, `title`, `body?`, `action?`, `onDismiss?` | In-app budget alerts (FR-067) |
| `Skeleton` | `variant: 'row'\|'card'\|'text'`, `count?` | Exact dimensions of the real content — no layout shift |
| `EmptyState` | `icon`, `title`, `body`, `action?` | Instructional, never decorative (FR-030) |
| `Switch` | `checked`, `onChange`, `label`, `description?` | 44 dp target; label is clickable |
| `SegmentedControl` | `options`, `value`, `onChange` | Period selector, rollover policy |

### Domain primitives

| Component | Props | Notes |
| --- | --- | --- |
| `Money` | `minor: number`, `size?`, `tone?`, `showSign?` | **The only place money is rendered.** Tabular figures, `en-IN` grouping. Screen readers get "two hundred fifty rupees" via `aria-label` (NFR-075) |
| `DateLabel` | `date: string`, `format: 'relative'\|'short'\|'long'` | `relative` → `Today` / `Yesterday` / `Mon 11 Aug` |
| `CategoryIcon` | `icon`, `color`, `size?` | Colour applied to a tinted background, never to the glyph — a coloured glyph on a coloured surface fails contrast |
| `ProgressBar` | `percent: number`, `band: Band`, `showLabel?` | Caps the fill at 100% but keeps the numeric label truthful (105%). Band drives colour **and** an icon (NFR-073) |
| `BandBadge` | `band: Band` | `✓ On track` / `⚠ Close` / `✕ Over` — the non-colour carrier of meaning |

**`Money` being the sole render path for amounts is a real constraint, not a suggestion.** It is
what guarantees no component ever does `{amount / 100}` inline and quietly produces `₹250.00000001`.

---

## 2. `features/expenses/` — logging (F1)

| Component | Props | Requirement |
| --- | --- | --- |
| `LogScreen` | — | FR-001 |
| `AmountDisplay` | `minor`, `error?` | FR-003, FR-008 |
| `Keypad` | `onDigit`, `onDecimal`, `onBackspace` | FR-003 |
| `CategoryChipRow` | `categories`, `selectedId`, `onSelect` | FR-004 |
| `NoteField` | `value`, `onChange`, `maxLength=140` | FR-002 |
| `PaymentMethodPicker` | `value`, `onChange` | FR-005 |
| `DatePickerControl` | `value`, `onChange`, `maxDate` | FR-009 |
| `SaveButton` | `enabled`, `onSave` | FR-006 |
| `ExpenseEditSheet` | `expense`, `open`, `onSave`, `onDelete`, `onClose` | FR-026 — shared with History |

`ExpenseEditSheet` lives here, not in `components/`, and History imports it via a public barrel
(`features/expenses/index.ts`). Editing an expense is expenses' business; History merely triggers
it. Moving it to `components/` would strip its domain knowledge into props.

### Keypad detail

```tsx
interface KeypadProps {
  onDigit: (d: string) => void;
  onDecimal: () => void;
  onBackspace: () => void;
  onLongBackspace?: () => void;   // clear all
}
```
- Keys are 64 dp tall, full-width thirds — comfortably above the 44 dp minimum
- `touch-action: manipulation` to kill the 300 ms double-tap-zoom delay
- `user-select: none` so a fast repeated tap does not start a text selection
- Repeated presses at the max length are silently ignored, with no error state — a hint that flashes
  on every extra tap is noise

---

## 3. `features/history/` — history (F2)

| Component | Props | Requirement |
| --- | --- | --- |
| `HistoryScreen` | — | FR-020 |
| `SummaryBar` | `totalMinor`, `count`, `period`, `onPeriodChange` | FR-022, FR-023 |
| `FilterChips` | `activeCategoryIds`, `onRemove`, `onClear` | FR-024 |
| `SearchField` | `value`, `onChange`, `debounceMs=250` | FR-025 |
| `DayGroupHeader` | `date`, `subtotalMinor` | FR-020 |
| `ExpenseRow` | `expense`, `category`, `onTap`, `onSwipeDelete` | FR-021, FR-027 |
| `VirtualExpenseList` | `groups`, `onLoadMore`, `hasMore` | FR-028, FR-029 |

```tsx
export const ExpenseRow = memo(function ExpenseRow({ expense, category, onTap, onSwipeDelete }) {
  // memoised: at 5,000 rows an unmemoised row re-renders on every scroll frame
});
```

**Swipe implementation:** pointer events with a 64 px threshold and a 0.3 velocity floor. Left only
(UX §2.2). Below the threshold the row springs back. The delete does not fire until pointer-up, so
an interrupted swipe never destroys anything.

---

## 4. `features/plan/` — weekly plan (F4)

| Component | Props | Requirement |
| --- | --- | --- |
| `PlanScreen` | — | FR-059 |
| `PlanEmptyState` | `periodLabel`, `onCopyLast`, `onStartFresh` | FR-053, FR-059 |
| `PlanEditor` | `draft`, `onChange`, `onSave` | FR-050–052 |
| `IncomeField` | `minor`, `onChange` | FR-050 |
| `UnallocatedSummary` | `incomeMinor`, `allocatedMinor` | FR-051, FR-052 |
| `AllocationRow` | `category`, `allocatedMinor`, `isFixed`, `onChange`, `onToggleFixed` | FR-051, FR-054 |
| `RolloverToggle` | `policy`, `onChange` | FR-057 |
| `EnvelopeCard` | `envelope`, `category` | FR-055 |
| `PlanProgressHeader` | `status` | FR-056 |

`UnallocatedSummary` switches presentation, not just colour, when over-allocated:

```tsx
{overAllocated > 0
  ? <Banner tone="warning" title={`Over-allocated by ${fmt(overAllocated)}`} />
  : <Row label="Unallocated" value={<Money minor={unallocated} />} />}
```
Save stays enabled in both branches (FR-052).

`EnvelopeCard` displays four numbers, and **safe-to-spend is the visually dominant one** — it is the
only figure on the screen that answers "can I buy this?".

---

## 5. `features/budgets/` — budgets (F5)

| Component | Props | Requirement |
| --- | --- | --- |
| `BudgetScreen` | — | FR-069 |
| `BudgetCard` | `budget`, `status`, `category?`, `onTap` | FR-069 |
| `BudgetFormSheet` | `budget?`, `onSave`, `onDelete` | FR-061–063 |
| `ThresholdEditor` | `thresholds`, `onChange` | FR-063 |
| `BudgetDetail` | `budgetId` | FR-088 deep-link target |
| `AlertBanner` | `alert`, `onDismiss`, `onView` | FR-067 |

`ThresholdEditor` enforces the invariants from the API contract in the UI: ascending, ≤5, each ≥1,
no duplicates. Client-side enforcement so the user never submits a request that 422s.

---

## 6. `features/reminders/` — reminders (F6)

| Component | Props | Requirement |
| --- | --- | --- |
| `RemindersScreen` | — | FR-080–083 |
| `ReminderCard` | `reminder`, `onChange` | FR-080, FR-082 |
| `TimePickerRow` | `value: 'HH:MM'`, `onChange` | FR-080 |
| `WeekdayPicker` | `days: number[]`, `onChange` | FR-080 |
| `PermissionNotice` | `state: 'denied'\|'inexact'`, `onOpenSettings` | FR-085, FR-086 |
| `GlobalMuteRow` | `muted`, `onChange` | FR-083 |

`WeekdayPicker` renders `M T W T F S S` starting from the user's `week_start` (FR-135) — a Sunday-
start user seeing a Monday-first picker is a small thing that reads as a bug.

`PermissionNotice` appears **only** in this screen. It is never a global banner; nagging about a
permission the user declined is how an app gets uninstalled.

---

## 7. `features/more/` — settings, insights, data

| Component | Props | Requirement |
| --- | --- | --- |
| `MoreScreen` | — | FR-122 |
| `CategoriesScreen` | — | FR-041, FR-042 |
| `CategoryFormSheet` | `category?`, `onSave`, `onArchive` | FR-041–044 |
| `ColorPicker` | `value`, `onChange` | FR-043 — fixed accessible palette only |
| `IconPicker` | `value`, `onChange` | FR-043 |
| `InsightsScreen` | — | FR-100–103 |
| `WeeklySummaryCard` | `insights` | FR-100 |
| `DailyBarChart` | `byDay`, `averageMinor` | FR-101 |
| `CategoryBreakdownList` | `topCategories` | FR-102 |
| `DataScreen` | — | FR-110–112 |
| `RestoreConfirmDialog` | `dryRunResult`, `onConfirm` | FR-112 |
| `SettingsScreen` | — | FR-120 |
| `AboutScreen` | — | FR-123 |

### `DailyBarChart` — hand-rolled SVG

```tsx
interface DailyBarChartProps {
  byDay: { date: string; totalMinor: number }[];   // always 7 entries, zeros included
  averageMinor: number;
}
```
~60 lines of SVG. A charting library would be ~90 KB gzipped — nearly half the entire bundle
budget (NFR-008) — for one chart that never gains a second series.

Accessibility: `role="img"` with an `aria-label` summarising the series, plus a visually hidden
`<table>` of the same data. A bar chart that is invisible to a screen reader is not accessible
because it has an alt text.

`ColorPicker` offers only the fixed palette (design system §4) — every swatch is pre-verified for
contrast in both themes. Free colour choice would let the user create an unreadable category and
then blame the app.

---

## 8. `app/` — shell

| Component | Responsibility |
| --- | --- |
| `AppShell` | Layout, safe-area insets, tab bar |
| `TabBar` | 5 tabs, active state, badge on More when dead-letters exist |
| `Providers` | QueryClient, theme, snackbar, notification listeners, app lock |
| `AppErrorBoundary` | Catches render errors → `AppCrashScreen` |
| `AppLockGate` | Blocks rendering until biometric passes (FR-121) |
| `NotificationBridge` | Registers listeners, handles deep links, re-arms on foreground |
| `SyncEngine` | Mounts the outbox loop; renders nothing |

`SyncEngine` is a component that returns `null` purely so it participates in the React lifecycle
(mount/unmount, access to providers). A module-level singleton would start syncing before providers
exist and would not stop on unmount in tests.

---

## 9. Hooks (`src/hooks/`)

| Hook | Returns | Used by |
| --- | --- | --- |
| `useOnlineStatus()` | `boolean` | Log context strip, sync engine |
| `useAppState()` | `{isActive}` | Alert routing (FR-067), re-arm (FR-087) |
| `useHaptics()` | `{impactLight, notification}` | Save, threshold crossing |
| `useUndoable(action, ms)` | `{schedule, undo}` | Delete, save undo |
| `useSyncStatus()` | `{pending, dead, lastSyncAt, online}` | About screen |
| `useSnackbar()` | `{show}` | Everywhere |
| `useDebounced(value, ms)` | `T` | Search |
| `useCurrentPeriod()` | `{start, end, daysLeft}` | Plan, budgets, history |
| `useSettings()` | `Settings` | Everything that formats or bounds a period |

`useCurrentPeriod` centralises the week-start dependency (FR-135). Without it, every screen would
compute its own boundaries and one of them would eventually forget `week_start` — producing a
history total that disagrees with the budget total by one day's spending.

---

## 10. Component conventions

| Rule | Reason |
| --- | --- |
| One component per file, named same as the file | Findability |
| Props interface named `<Component>Props`, exported | Reuse in tests |
| No default exports except lazy-loaded route screens | Named exports survive renames and refactors |
| Feature components never import from another feature's internals — only its `index.ts` barrel | Architecture §4 |
| Any component over ~150 lines gets split | Beyond that, it has more than one job |
| Every interactive element has an accessible name | NFR-075 |
| No inline styles except computed values (bar widths, chart geometry) | Tokens live in CSS |
| Every list has an explicit empty state | FR-030 |
