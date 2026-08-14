# Frontend Design

**Doc ID:** FE-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Depends on:** ADR-003, ADR-007 · **Offline contract:** [03-design/06-offline-and-sync.md](../03-design/06-offline-and-sync.md)

---

## 1. Stack

| Concern | Choice | Why |
| --- | --- | --- |
| Framework | React 19 | Owner's preference (C-3); `useOptimistic` and Actions fit the write path |
| Build | Vite 6 | Fast HMR; `dist/` is exactly what Capacitor wants |
| Language | TypeScript 5.6, `strict` | NFR-081 |
| Styling | Tailwind CSS 4 | No runtime CSS-in-JS; tokens live in one file |
| Routing | React Router 7 | Five routes; a framework router would be overkill |
| Server state | TanStack Query 5 | Caching, retries, invalidation — solved |
| Local DB | Dexie 4 + `dexie-react-hooks` | `useLiveQuery` gives reactive IndexedDB reads |
| Forms | Native + `zod` | Two real forms exist. A form library is not warranted |
| Charts | Hand-rolled SVG | One chart (FR-101). Recharts is ~90 KB gzipped for one bar chart |
| Icons | `lucide-react`, tree-shaken | Only the ~20 icons used are bundled |
| Native | `@capacitor/*` | Notifications, preferences, haptics, app lifecycle |
| Tests | Vitest + Testing Library + Playwright | |

**Direct runtime dependencies: 15** (6 of them `@capacitor/*`). Budget is 20 (NFR-087).

The two conspicuous absences — a chart library and a form library — are the difference between a
~180 KB bundle and a ~400 KB one, against a budget of 200 KB gzipped (NFR-008).

---

## 2. State: three stores, each with one job

The most common React mistake in an offline app is putting everything in one store. There are three
distinct kinds of state here and conflating them creates cache-invalidation bugs:

```
┌────────────────────────────────────────────────────────────────┐
│ 1. LOCAL PERSISTENT STATE  —  Dexie (IndexedDB)                │
│    Expenses, categories, plans, budgets, reminders, outbox.    │
│    THE source of truth for the UI. Read via useLiveQuery.      │
│    Survives restart. Works offline. Never blocks on network.   │
├────────────────────────────────────────────────────────────────┤
│ 2. SERVER STATE  —  TanStack Query                             │
│    ONLY for things the client cannot compute: /health,         │
│    server version, sync status. NOT for expenses.              │
├────────────────────────────────────────────────────────────────┤
│ 3. EPHEMERAL UI STATE  —  useState / useReducer, colocated     │
│    Keypad buffer, sheet open, active filter, snackbar queue.   │
│    Dies with the component. Never persisted, never global.     │
└────────────────────────────────────────────────────────────────┘
```

**`DECISION`: expenses are read from Dexie, never from TanStack Query.**

This is the single most important frontend decision. The naive approach — `useQuery(['expenses'])`
hitting the API, with Dexie as a fallback cache — produces a system with two sources of truth that
disagree whenever the network is slow, which on mobile is always. Reads come from Dexie; the sync
engine writes *into* Dexie in the background; the UI observes Dexie. There is exactly one source of
truth and it is local.

```ts
// features/history/useExpenses.ts
export function useExpenses(filter: ExpenseFilter) {
  return useLiveQuery(
    () => queryExpenses(filter),     // pure Dexie — no network, no loading state
    [filter.from, filter.to, filter.categoryIds.join(','), filter.q],
    undefined                        // undefined = "still loading" on first tick only
  );
}
```

No `isLoading` spinner on the history list. Dexie resolves in single-digit milliseconds; a spinner
that flashes for 4 ms is worse than no spinner.

---

## 3. Bundle strategy (NFR-008: ≤200 KB gzipped)

```ts
// app/routes.tsx
const LogScreen     = lazy(() => import('@/features/expenses/LogScreen'));      // eager-ish
const HistoryScreen = lazy(() => import('@/features/history/HistoryScreen'));
const PlanScreen    = lazy(() => import('@/features/plan/PlanScreen'));
const BudgetScreen  = lazy(() => import('@/features/budgets/BudgetScreen'));
const MoreScreen    = lazy(() => import('@/features/more/MoreScreen'));
```

| Chunk | Contents | Target gz |
| --- | --- | --- |
| `index` | React, router, shell, Dexie, tokens, **LogScreen** | ≤130 KB |
| `history` | List, virtualiser, filters | ≤25 KB |
| `plan` | Plan editor, envelopes | ≤20 KB |
| `budgets` | Budget list, progress | ≤15 KB |
| `more` | Settings, insights, chart, data | ≤30 KB |

**LogScreen is in the initial chunk, deliberately.** It is the landing screen (FR-001) and lazy-
loading it would add a network round trip — or at least a chunk parse — to the one path that has a
2.0 s cold-start budget (NFR-001).

CI enforces the limit:
```yaml
- run: npm run build
- run: npx size-limit          # fails the build above 200 KB gz for the index chunk
```

---

## 4. Routing

```
/                    → redirect to /log
/log                 LogScreen        (default landing, FR-001)
/history             HistoryScreen
/plan                PlanScreen       (current plan, or empty state)
/plan/new            PlanEditor
/plan/:id            PlanEditor
/budgets             BudgetScreen
/budgets/:id         BudgetDetail     (notification deep-link target, FR-088)
/more                MoreScreen
/more/categories     CategoriesScreen
/more/reminders      RemindersScreen
/more/insights       InsightsScreen
/more/data           DataScreen
/more/settings       SettingsScreen
/more/about          AboutScreen      (sync health, FR-123)
```

Hash routing is **not** needed — Capacitor serves from `capacitor://localhost` with a proper
history API. But `vite.config.ts` must set `base: './'` so asset URLs resolve inside the WebView.

---

## 5. The logging screen (the critical path)

Everything here serves NFR-003 (≤150 ms tap-to-visible) and FR-070 (≤3 taps).

```tsx
export function LogScreen() {
  const [amountMinor, setAmountMinor] = useState(0);      // integer paise, always (ADR-005)
  const [categoryId, setCategoryId]   = useState<string | null>(lastUsedCategory());
  const [spentOn, setSpentOn]         = useState(todayLocal());
  const [note, setNote]               = useState('');

  const categories = useLiveQuery(() => queryCategoriesByUsage(), []);
  const canSave    = amountMinor > 0 && categoryId !== null;

  async function handleSave() {
    if (!canSave) return;
    const mark = performance.now();

    await haptics.impactLight();                          // fire-and-forget, not awaited for UI
    const expense = await createExpense({ amountMinor, categoryId, spentOn, note });

    setAmountMinor(0);                                    // category deliberately PERSISTS
    setNote('');
    showUndoSnackbar(expense);

    const alerts = await evaluateBudgets(expense);        // pure, local, ≤30ms (NFR-007)
    for (const a of alerts) await deliverAlert(a);

    recordMetric('save_latency_ms', performance.now() - mark);   // feeds SM-2
  }
  // …
}
```

Three details that matter:

1. **The category selection is not reset after save.** Consecutive expenses are usually in the same
   category, and re-selecting it would silently turn a 2-tap flow into a 3-tap one.
2. **`createExpense` awaits only the Dexie transaction**, never the network (offline design §2).
3. **`recordMetric` writes to `metrics_local`** — this is how SM-2 is measured without any analytics
   SDK (NFR-060).

### The keypad

A custom component, not `<input type="number">` (UX §2.1). Beyond the reasons given there, it also
prevents the iOS/Android autocorrect bar and lets the buffer be a **string of digits** converted to
minor units exactly once:

```ts
// lib/money.ts — parse at the boundary, never in the middle
export function digitsToMinor(buffer: string): number {
  const [rupees = '0', paise = ''] = buffer.split('.');
  return Number(rupees) * 100 + Number(paise.padEnd(2, '0').slice(0, 2));
}
```
No `parseFloat` anywhere in the path. `parseFloat("0.29") * 100` is `28.999999999999996`, and
`Math.round` on top of it is a fix that works until the day it does not.

---

## 6. Optimistic writes

Every mutation is local-first, so "optimistic" is a slight misnomer — the write has genuinely
happened before the UI updates. The sequence:

```
handleSave()
  → createExpense()            Dexie transaction: entity + outbox, atomic
  → transaction commits        ← durability point (NFR-021)
  → useLiveQuery re-fires      list updates automatically, no manual invalidation
  → scheduleSync()             not awaited
```

There is **no rollback path**, because there is nothing to roll back: the local write is the truth.
If the server later rejects it, the item dead-letters and surfaces in Settings (NFR-024) — it is
never silently removed from the user's list.

This is the structural advantage of the offline-first design: the class of "optimistic update
reverted and the user's entry vanished" bugs cannot occur.

---

## 7. Undo (FR-010, FR-027, FR-133)

```ts
export function useUndoable<T>(action: () => Promise<T>, delayMs = 5000) {
  const timer = useRef<number>();
  const cancelled = useRef(false);

  function schedule() {
    cancelled.current = false;
    timer.current = window.setTimeout(() => {
      if (!cancelled.current) void action();       // commit only after the window
    }, delayMs);
  }
  function undo() {
    cancelled.current = true;
    clearTimeout(timer.current);
  }
  return { schedule, undo };
}
```

**Delete defers the write for 5 s rather than writing and reversing it.** Undo therefore costs zero
Dexie writes and zero sync traffic, and — critically — cannot race the sync engine. Writing then
un-writing would risk the delete reaching the server in that 5-second window.

The row is hidden from the list optimistically via a client-side filter, so the UI is immediate.

---

## 8. Sync status surface (FR-123, NFR-104)

```ts
export function useSyncStatus() {
  const pending = useLiveQuery(() => db.outbox.where('status').equals('pending').count(), []);
  const dead    = useLiveQuery(() => db.outbox.where('status').equals('dead').count(), []);
  const lastAt  = useLiveQuery(() => db.sync_meta.get('last_success_at'), []);
  const online  = useOnlineStatus();
  return { pending, dead, lastSyncAt: lastAt?.value, online };
}
```

Where it is shown, and where it is not:

| Surface | Shows | Rationale |
| --- | --- | --- |
| Log screen context strip | `● Offline` dot only | The user cannot act on sync failures while paying for coffee |
| More → About | Last sync, pending count, failed count, `Retry all` | The place you go when you want to know |
| Nowhere else | — | A persistent sync banner trains the user to ignore banners |

`dead > 0` is the only condition that surfaces proactively, as a single line in More. It is the one
state that can mean data has not reached the server.

---

## 9. Errors

```tsx
<ErrorBoundary fallback={<AppCrashScreen />}>
  <Suspense fallback={<ScreenSkeleton />}>
    <Routes />
  </Suspense>
</ErrorBoundary>
```

| Layer | Handling |
| --- | --- |
| Validation | Inline, next to the field, on the same frame (FR-008) |
| Network | Invisible. The outbox handles it. |
| Dexie write failure | The only true error path. `QuotaExceededError` → "Storage full — free up space" |
| Unexpected render error | Boundary → "Something went wrong" + Reload. Your data is safe in IndexedDB. |

The client never renders `error.message` from the API (FR-134). It maps `error.code` to a sentence
it owns:

```ts
const MESSAGES: Record<ErrorCode, string> = {
  PLAN_PERIOD_OVERLAP: 'A plan already covers those dates.',
  CATEGORY_NAME_TAKEN: 'You already have a category with that name.',
  VALIDATION_ERROR:    'Check the highlighted fields.',
  // …
};
```

---

## 10. Performance techniques

| Target | Technique |
| --- | --- |
| NFR-001 cold start ≤2.0 s | LogScreen in the initial chunk; fonts `preload` + `font-display: swap`; no blocking network call before first paint |
| NFR-003 save ≤150 ms | Local write only; haptics not awaited; no layout-shifting animation |
| NFR-004 scroll ≥55 fps | `@tanstack/react-virtual`; fixed row height; `content-visibility: auto` on day groups |
| NFR-007 budget eval ≤30 ms | Dexie compound index `[spent_on+category_id]`; pure reduce |
| Re-render control | `React.memo` on `ExpenseRow`; `useCallback` on list handlers; keypad buffer state kept local so it never re-renders the list |

**Deliberately not done:** no `React.memo` sprinkled everywhere, no premature `useMemo`. Both are
applied where a profiler showed a problem — in the virtualised list — and nowhere else.

---

## 11. Native integration (`src/native/`)

Every Capacitor call is wrapped, never imported directly into a component. Two reasons: the web
build must run without the native plugins, and tests must be able to substitute a fake.

```ts
// src/native/haptics.ts
import { Haptics, ImpactStyle } from '@capacitor/haptics';
import { Capacitor } from '@capacitor/core';

export const haptics = {
  async impactLight() {
    if (!Capacitor.isNativePlatform()) return;     // no-op on web, no crash
    try { await Haptics.impact({ style: ImpactStyle.Light }); } catch { /* non-critical */ }
  },
};
```

The `try/catch` that swallows is correct **only** for genuinely non-critical effects like haptics.
`src/native/notifications.ts` propagates its errors, because a silently failed notification schedule
is a feature that appears to work and does not.

| Module | Wraps | Web fallback |
| --- | --- | --- |
| `notifications.ts` | `@capacitor/local-notifications` | Notification API, or no-op |
| `secureStore.ts` | `@capacitor/preferences` | `localStorage` (dev only) |
| `haptics.ts` | `@capacitor/haptics` | no-op |
| `lifecycle.ts` | `@capacitor/app` | `visibilitychange` |
| `appLock.ts` | biometric plugin | no-op |

---

## 12. Testing

| Layer | Tool | What |
| --- | --- | --- |
| Pure logic | Vitest | `money.ts`, `dates.ts`, `budget.ts`, outbox backoff, coalescing. **≥80% (NFR-084)** |
| Engine parity | Vitest | Runs `tests/fixtures/engine_cases.json` — the same file pytest uses (budget engine §8) |
| Components | Testing Library | LogScreen tap count, keypad, undo, empty states |
| Offline | Vitest + `fake-indexeddb` | Full write→outbox→sync cycle with a mocked fetch |
| E2E | Playwright | Log→history→plan→budget on the web build |
| Device | Manual | Everything in `src/native/` (test cases §Device smoke) |

The engine-parity test is the one that earns its keep: two implementations of the same maths in two
languages will drift, and this test is what makes the drift a red CI run rather than a wrong
notification six weeks later.
