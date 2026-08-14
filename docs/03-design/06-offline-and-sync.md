# Offline-First & Sync Design

**Doc ID:** DES-006 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Implements:** FR-007, FR-130, FR-131, NFR-020–024, NFR-030–032 · **Depends on:** ADR-003, ADR-004, ADR-010

---

## 0. The promise this design exists to keep

> **NFR-020: no logged expense is ever lost.**

Everything below follows from that one sentence. It is the highest-priority requirement in the
project — above performance, above elegance — because a tracker that loses an entry teaches you
not to trust it, and an untrusted tracker is uninstalled.

The corollary that shapes every decision: **the client is the source of truth for the user's own
edits.** The server is durable storage and a reconciliation point, not an authority.

---

## 1. Local storage schema (IndexedDB via Dexie)

```ts
// src/lib/db/schema.ts
export class PaisaDB extends Dexie {
  expenses!:            Table<LocalExpense, string>;
  categories!:          Table<LocalCategory, string>;
  plans!:               Table<LocalPlan, string>;
  plan_allocations!:    Table<LocalAllocation, string>;
  budgets!:             Table<LocalBudget, string>;
  reminders!:           Table<LocalReminder, string>;
  settings!:            Table<LocalSettings, string>;

  // ---- client-only, never synced upward as entities ----
  outbox!:              Table<OutboxItem, string>;
  local_alert_ledger!:  Table<LocalAlert, string>;
  sync_meta!:           Table<SyncMeta, string>;
  metrics_local!:       Table<Metric, number>;

  constructor() {
    super('paisa');
    this.version(1).stores({
      expenses:   'id, spent_on, category_id, updated_at, _dirty, [spent_on+category_id]',
      categories: 'id, archived_at, sort_order',
      plans:      'id, period_start, period_end',
      plan_allocations: 'id, plan_id, category_id, [plan_id+category_id]',
      budgets:    'id, category_id, period_type',
      reminders:  'id, kind',
      settings:   'user_id',

      outbox:     '++seq, id, entity, op, status, next_attempt_at, [status+next_attempt_at]',
      local_alert_ledger: 'id, [budget_id+period_key+threshold_pct], synced',
      sync_meta:  'key',
      metrics_local: '++id, name, at',
    });
  }
}
```

**Index choices that matter:**
- `[spent_on+category_id]` — the compound index that makes budget evaluation ≤30 ms (NFR-007).
- `[status+next_attempt_at]` on the outbox — the sync loop's only query; without it, every tick
  scans the whole queue.
- `[budget_id+period_key+threshold_pct]` — the client-side mirror of the server's dedupe unique
  index (ADR-011).
- `outbox` uses `++seq` (auto-increment) as its key, **not** the entity id: ordering is the whole
  point of a queue, and one entity can have several queued operations.

---

## 2. The outbox pattern

```
┌─────────────────────────────────────────────────────────────────┐
│  WRITE PATH (synchronous, local, ~5ms — the user's critical path)│
│                                                                 │
│  save() ─► Dexie transaction ─┬─► entity table (with _dirty=1)  │
│                               └─► outbox.add({op, entity, id})  │
│                                    ▲                            │
│                    ONE ATOMIC TRANSACTION — both or neither     │
│                                                                 │
│  ─► commit ─► UI updates ─► budget eval ─► done. Network: no.   │
└─────────────────────────────────────────────────────────────────┘
                                │
                                │  (independent, later)
                                ▼
┌─────────────────────────────────────────────────────────────────┐
│  SYNC LOOP (background, async, failure-tolerant)                │
│                                                                 │
│  trigger ─► claim batch ─► POST ─┬─ 2xx ─► clear _dirty, delete │
│                                  ├─ 4xx ─► dead-letter          │
│                                  └─ 5xx/net ─► backoff, retry   │
└─────────────────────────────────────────────────────────────────┘
```

**The single most important line in this document:** the entity write and the outbox insert happen
in **one Dexie transaction**. If they were separate, a crash between them would produce either an
expense that never syncs (silent data loss on reinstall) or a queued operation for an entity that
does not exist. Atomicity here is what makes NFR-020 achievable at all.

```ts
export async function createExpense(input: NewExpense): Promise<Expense> {
  const now = nowIso();
  const expense: LocalExpense = {
    id: uuidv7(),                       // final identity from birth (ADR-004)
    ...input,
    created_at: now, updated_at: now,
    client_created_at: now,
    deleted_at: null,
    _dirty: 1,
  };

  await db.transaction('rw', db.expenses, db.outbox, async () => {
    await db.expenses.add(expense);
    await db.outbox.add({
      id: expense.id,
      entity: 'expense',
      op: 'create',
      payload: toWire(expense),
      status: 'pending',
      attempts: 0,
      next_attempt_at: 0,
      created_at: now,
    });
  });                                   // ← durability point (NFR-021)

  scheduleSync();                       // debounced, fire-and-forget
  return expense;
}
```

`scheduleSync()` is deliberately **not awaited**. The UI must never wait on the network, even to
start a request (FR-130).

### 2.1 Outbox item

```ts
interface OutboxItem {
  seq: number;                          // auto-increment: FIFO ordering
  id: string;                           // entity id — also the Idempotency-Key
  entity: 'expense' | 'category' | 'plan' | 'budget' | 'reminder' | 'alert';
  op: 'create' | 'update' | 'delete';
  payload: unknown;
  status: 'pending' | 'in_flight' | 'dead';
  attempts: number;
  next_attempt_at: number;              // epoch ms
  last_error?: string;
  created_at: string;
}
```

### 2.2 Coalescing

Editing the same unsent expense three times should send one request, not three.

```ts
async function enqueue(item: NewOutboxItem): Promise<void> {
  const existing = await db.outbox
    .where('id').equals(item.id)
    .filter(o => o.status === 'pending')      // never touch in_flight
    .toArray();

  // create + update  → a single create with the newer payload
  // create + delete  → drop both; the server never heard of it
  // update + update  → keep the last
  // update + delete  → a single delete
  if (existing.some(o => o.op === 'create') && item.op === 'delete') {
    await db.outbox.bulkDelete(existing.map(o => o.seq));
    return;
  }
  if (existing.length) {
    await db.outbox.bulkDelete(existing.map(o => o.seq));
  }
  await db.outbox.add({ ...item, status: 'pending', attempts: 0, next_attempt_at: 0 });
}
```

The `create + delete → drop both` case is not just an optimisation: without it, the client sends a
`DELETE` for an id the server has never seen, which is a 404 — a non-retryable error that would
dead-letter and show the user a scary "failed to sync" badge for an expense they deliberately
removed.

**`in_flight` items are never coalesced.** Their request may already be on the wire; rewriting the
queue underneath it loses the edit.

---

## 3. The sync loop

### 3.1 Triggers

| Trigger | Delay | Why |
| --- | --- | --- |
| After any local write | 2 s debounce | Batch a burst of quick entries into one request |
| App resumes to foreground | immediate | Most likely moment for connectivity to have returned |
| `window.online` event | immediate | The obvious one |
| Periodic while foregrounded | 60 s | Catches pull-side changes from the browser build |
| Manual "Retry now" in Settings | immediate | User agency over dead-lettered items |

No background sync when the app is closed. Capacitor's WebView is not running, and a native
background service would be a large amount of Kotlin for a benefit measured in minutes — the next
foreground sync catches everything.

### 3.2 Push

```ts
const BATCH = 50;

export async function syncPush(): Promise<PushResult> {
  if (!navigator.onLine) return { skipped: 'offline' };
  if (!(await acquireSyncLock())) return { skipped: 'already_running' };

  try {
    for (;;) {
      const batch = await db.outbox
        .where('[status+next_attempt_at]')
        .between(['pending', 0], ['pending', Date.now()])
        .limit(BATCH)
        .sortBy('seq');                              // FIFO — ordering is correctness
      if (!batch.length) return { done: true };

      await db.outbox.bulkUpdate(batch.map(i => ({ key: i.seq, changes: { status: 'in_flight' } })));

      try {
        const res = await api.sync.push({
          operations: batch.map(toOperation),
        }, { idempotencyKey: batchKey(batch) });

        await applyPushResults(batch, res);
      } catch (err) {
        await handlePushFailure(batch, err);
        return { retryScheduled: true };
      }
    }
  } finally {
    releaseSyncLock();
  }
}
```

`acquireSyncLock()` is a row in `sync_meta` with a timestamp and a 60-second staleness timeout. Two
concurrent sync loops (foreground timer racing an online event) would double-send everything —
harmless thanks to idempotency, but it wastes battery and muddies the logs.

### 3.3 Result handling

```ts
async function applyPushResults(batch: OutboxItem[], res: PushResponse): Promise<void> {
  await db.transaction('rw', db.outbox, db.expenses, async () => {
    for (const item of batch) {
      const r = res.results.find(x => x.id === item.id);

      if (!r || r.status === 'ok' || r.status === 'duplicate') {
        // 'duplicate' = the server already had it. Success, not an error. (NFR-022)
        await db.outbox.delete(item.seq);
        await clearDirty(item);
        continue;
      }

      if (r.status === 'invalid') {
        // 4xx: retrying cannot help. Never silently drop it. (NFR-024)
        await db.outbox.update(item.seq, {
          status: 'dead', last_error: r.message, attempts: item.attempts + 1,
        });
        continue;
      }

      await scheduleRetry(item, r.message);
    }
  });
}
```

The **entity is only marked clean after a 2xx**, and the outbox row is only deleted in the same
transaction. An item is never removed from the queue on the optimistic assumption that a request
succeeded.

### 3.4 Backoff (NFR-023)

```ts
const MAX_ATTEMPTS = 5;
const MAX_BACKOFF_MS = 5 * 60_000;

async function scheduleRetry(item: OutboxItem, error: string): Promise<void> {
  const attempts = item.attempts + 1;

  if (attempts >= MAX_ATTEMPTS) {
    await db.outbox.update(item.seq, { status: 'dead', attempts, last_error: error });
    return;
  }

  const base   = Math.min(2 ** attempts * 1000, MAX_BACKOFF_MS);  // 2s 4s 8s 16s 32s
  const jitter = Math.random() * base * 0.3;                      // ±30% full jitter
  await db.outbox.update(item.seq, {
    status: 'pending',
    attempts,
    next_attempt_at: Date.now() + base + jitter,
    last_error: error,
  });
}
```

Jitter matters even for one client: after a backend outage, a queue of 200 items whose retries all
align would hit the server in synchronised waves the moment it recovers.

### 3.5 Dead letters (NFR-024)

A `dead` item is **never deleted automatically**. It surfaces in Settings → About:

```
⚠ 3 items failed to sync
  [ View ]  [ Retry all ]
```

The viewer lists the entity, the amount, and the error. `Retry all` resets `status='pending'` and
`attempts=0`. Silently dropping a dead item would be exactly the data loss NFR-020 forbids — and
it would be invisible, which is worse.

---

## 4. Deletes are tombstones

A hard local delete cannot be synced: there is nothing left to describe. So delete is:

```ts
export async function deleteExpense(id: string): Promise<void> {
  const now = nowIso();
  await db.transaction('rw', db.expenses, db.outbox, async () => {
    await db.expenses.update(id, { deleted_at: now, updated_at: now, _dirty: 1 });
    await enqueue({ id, entity: 'expense', op: 'delete', payload: { deleted_at: now } });
  });
  scheduleSync();
}
```

Every read filters `deleted_at == null`. Tombstones are purged locally after 90 days, well past
any plausible sync window (NFR-032 bounds the outage at 30 days).

**Undo (FR-027)** operates in the 5-second window *before* anything is enqueued: the UI holds the
delete in memory, and only calls `deleteExpense` when the snackbar expires. Undo therefore costs
zero writes and zero sync traffic — and cannot race with the sync loop.

---

## 5. Pull and conflict resolution

### 5.1 Pull

```ts
export async function syncPull(): Promise<void> {
  const cursor = (await db.sync_meta.get('pull_cursor'))?.value ?? '1970-01-01T00:00:00Z';
  const res = await api.sync.pull({ since: cursor, limit: 500 });

  await db.transaction('rw', db.expenses, db.categories, db.outbox, db.sync_meta, async () => {
    for (const remote of res.entities) {
      const pending = await db.outbox.where('id').equals(remote.id).count();
      if (pending > 0) continue;              // ← local edit wins (ADR-010)

      const local = await tableFor(remote.entity).get(remote.id);
      if (!local || remote.updated_at > local.updated_at) {
        await tableFor(remote.entity).put(fromWire(remote));
      }
    }
    await db.sync_meta.put({ key: 'pull_cursor', value: res.cursor });
  });
}
```

### 5.2 The conflict matrix

| Local state | Remote state | Resolution | Rationale |
| --- | --- | --- | --- |
| Pending outbox write | Any | **Local wins**, remote discarded | The user's device is the authority for their own edits (ADR-010) |
| Clean, older `updated_at` | Newer | Remote wins | Standard LWW |
| Clean, newer `updated_at` | Older | Local kept | Standard LWW |
| Absent | Present | Insert | New from another device |
| Present | Tombstone | Apply tombstone | Deletes propagate |
| Tombstone (pending) | Present, newer | **Local tombstone wins** | Deletion is intentional; resurrection is not |

The last row is worth stating explicitly: a naive LWW-by-timestamp would resurrect a deleted
expense whenever the remote copy happened to be edited later. A deleted expense that reappears is
the most alarming bug a tracker can have.

### 5.3 Why LWW is acceptable here (and where it is not)

Acceptable because of assumption A-1: one user, effectively one device. A genuine conflict requires
editing the same record on two devices inside one sync window.

Mitigated by:
- **Whole-record writes.** No field-level merge means no partial-update surprises.
- **`expense_revision`** (data model §3.8) keeps the superseded version for 30 days, so an
  LWW-clobbered edit is recoverable rather than destroyed.
- **Soft deletes**, so nothing is ever truly gone.

If multi-device usage becomes real, this section is where the redesign starts — per-field merge or
CRDTs. ADR-010 records the trade-off deliberately; this is not an oversight.

---

## 6. Alert reconciliation (FR-070)

Alerts fired offline must not fire again when their expenses sync. The client pushes its
`local_alert_ledger` rows **in the same batch** as the expenses that caused them:

```ts
const operations = [
  ...expenseOps,
  ...alertLedgerOps,      // op: 'create', entity: 'alert'
];
```

Server-side, the insert hits `UNIQUE (budget_id, period_key, threshold_pct)` (ADR-011). If the
client already recorded it, the server's own evaluation finds the row present and produces nothing.
No application-level "have I already notified?" check — which would be racy — just a constraint.

Order within the batch does not matter: whichever insert lands first wins, and the second is a
no-op. That is the property a unique index buys.

---

## 7. Storage limits and pressure

| Concern | Reality | Handling |
| --- | --- | --- |
| IndexedDB quota | Typically ≥6% of free disk on Android WebView; our five-year footprint is <10 MB | Not a practical constraint (data model §5) |
| Outbox growth during a long outage | 30 days × ~6 entries/day ≈ 180 items | Trivially within limits (NFR-032) |
| Quota exceeded | Would surface as a `QuotaExceededError` on write | Caught at the write boundary → user-facing "Storage full — free up space", **never a silent failure** |
| Eviction under storage pressure | Android can clear WebView storage | `navigator.storage.persist()` requested at first launch; a nightly server backup is the real defence |

```ts
// Requested once, on first run — best-effort, no prompt on Android
if (navigator.storage?.persist) await navigator.storage.persist();
```

---

## 8. Testing the guarantee

NFR-020 is a claim, and a claim needs an adversarial test. `tests/chaos/` runs these:

| ID | Scenario | Assertion |
| --- | --- | --- |
| TC-SY-01 | 50 expenses created offline, then reconnect | Server has exactly 50; local outbox empty |
| TC-SY-02 | Same batch POSTed 5× (simulated retry storm) | Server has 50, not 250 (NFR-022) |
| TC-SY-03 | Kill the app mid-`in_flight`, relaunch | Item re-sent; exactly one server row |
| TC-SY-04 | Server returns 500 for 4 attempts, then 200 | Item syncs on attempt 5, never dead-lettered |
| TC-SY-05 | Server returns 422 permanently | Item becomes `dead`, visible in Settings, never dropped |
| TC-SY-06 | Create → edit → delete offline, then sync | Server ends with zero rows; one net operation sent |
| TC-SY-07 | Same expense edited on web and phone, both offline | Later `updated_at` wins; the other is in `expense_revision` |
| TC-SY-08 | Delete on phone, edit on web, both offline | Row stays deleted (§5.2 final row) |
| TC-SY-09 | 1,000 queued items | Full drain ≤20 s (NFR-010) |
| TC-SY-10 | Offline 80%-threshold crossing, then sync | Exactly one notification total (FR-070) |

TC-SY-03 and TC-SY-08 are the two that catch real bugs. The rest confirm the design; those two
probe the seams where it could fail.
