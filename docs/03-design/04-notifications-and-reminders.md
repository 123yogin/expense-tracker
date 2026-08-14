# Notifications & Reminders Design

**Doc ID:** DES-004 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Implements:** F6 (FR-080–089), F5 delivery (FR-067) · **Depends on:** ADR-006

---

## 0. The governing principle

**A notification is a debt against the user's attention.** Every one you send that they cannot or
need not act on makes the next one less likely to be read — and the first one they mute silently
disables the feature forever. So:

1. Never notify about something the user already did (suppression, FR-081/082).
2. Never notify twice about the same fact (the dedupe ledger, FR-064).
3. Never notify while the user is looking at the app (in-app banner instead, FR-067).
4. Ask for permission only when the user has asked for the thing that needs it (FR-084).

Expected volume for a typical week: **≤2 reminders + ≤3 budget alerts.** If real usage exceeds
that, the design is wrong, not the user.

---

## 1. Taxonomy and channels

| Type | Trigger | Timing | Android channel | Priority |
| --- | --- | --- | --- | --- |
| `daily_log` reminder | Clock | User's time, default 21:00 | `reminders` | DEFAULT |
| `weekly_plan` reminder | Clock | Sunday 18:00 default | `reminders` | DEFAULT |
| `budget_alert` | Expense write | Immediate | `budget_alerts` | HIGH |
| `sync_failure` | 5 failed retries | Immediate | *(none — in-app only)* | — |

**Two channels, not one (FR-089).** Users have different tolerances for "you forgot to log" and
"you are about to blow your food budget". A single channel forces an all-or-nothing mute, and the
first annoying reminder takes the important alert down with it.

```ts
// src/native/notifications.ts — created once, at first permission grant
await LocalNotifications.createChannel({
  id: 'reminders',
  name: 'Reminders',
  description: 'Nudges to log spending and plan your week',
  importance: 3,              // DEFAULT — no heads-up popup
  visibility: 1,              // PRIVATE on the lock screen: no amounts leak
});

await LocalNotifications.createChannel({
  id: 'budget_alerts',
  name: 'Budget alerts',
  description: 'When you approach or exceed a budget',
  importance: 4,              // HIGH — heads-up; this one is time-critical
  visibility: 1,
  vibration: true,
});
```

`visibility: 1` (PRIVATE) is a privacy requirement, not a preference: a lock-screen notification
reading `Food budget 105% — ₹4,200 spent` shows your finances to anyone glancing at your phone.

### Notification ID allocation

Local notification IDs are 32-bit ints and must be stable so re-arming replaces rather than
duplicates (FR-087).

| Range | Purpose | Formula |
| --- | --- | --- |
| `1000–1006` | Daily log reminder, one per weekday | `1000 + isoWeekday` |
| `2000` | Weekly plan reminder | constant |
| `3000000+` | Budget alerts | `3000000 + hash32(budgetId + periodKey + threshold) % 999999` |

Budget alert IDs are derived from content, so the same alert can never be posted twice even if
the delivery code runs twice.

---

## 2. Permissions

### 2.1 The permission ladder

Three separate grants on modern Android, and the app must handle each independently:

| Permission | API | Needed for | If denied |
| --- | --- | --- | --- |
| `POST_NOTIFICATIONS` | 33+ (Android 13) | Showing anything at all | Reminders and background alerts unavailable; in-app banners still work |
| `SCHEDULE_EXACT_ALARM` / `USE_EXACT_ALARM` | 31+/33+ | Firing at the exact minute | Fall back to inexact — may drift up to ~10 min |
| `RECEIVE_BOOT_COMPLETED` | — (normal) | Re-arming after reboot | Granted at install; no runtime prompt |

### 2.2 Contextual request (FR-084)

**Never on first launch.** The permission prompt is fired only when the user flips a reminder
toggle on for the first time:

```ts
async function enableReminder(kind: ReminderKind): Promise<EnableResult> {
  const status = await LocalNotifications.checkPermissions();

  if (status.display === 'granted') {
    await scheduleReminder(kind);
    return { ok: true };
  }

  if (status.display === 'denied') {
    // Already refused once — the OS will not show the dialog again.
    // Do NOT call requestPermissions(); it returns silently and the toggle
    // would appear to work while nothing is ever delivered.
    return { ok: false, reason: 'permanently_denied' };
  }

  // 'prompt' or 'prompt-with-rationale': explain first, then ask.
  const req = await LocalNotifications.requestPermissions();
  if (req.display !== 'granted') return { ok: false, reason: 'denied' };

  await ensureChannels();
  await scheduleReminder(kind);
  return { ok: true };
}
```

The one-line rationale shown immediately before the system dialog:
> *"Paisa will remind you once a day to log your spending. Nothing else."*

That sentence roughly doubles grant rates in practice, and — more importantly — it is true.

### 2.3 Denial handling (FR-085)

On denial the toggle **reverts to off** (never leave a toggle on that does nothing) and an inline
explanation appears in Reminders:

```
⚠ Notifications are turned off for Paisa.
  Reminders can't be delivered until you allow them.
  [ Open system settings ]
```

The app never re-prompts automatically. Everything else keeps working. A user who declined
notifications did not decline the app.

### 2.4 Android 14 exact alarms (FR-086)

From Android 14, `SCHEDULE_EXACT_ALARM` is **denied by default**, even when declared in the
manifest, and the user can revoke it at any time in system settings. When they do, the app process
is restarted and **any already-scheduled exact alarms are dropped.** So this must be re-checked on
every foreground, not once at startup.

```xml
<!-- android/app/src/main/AndroidManifest.xml -->
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>

<!-- SCHEDULE_EXACT_ALARM: 31–32, user-grantable, denied by default on 33+ -->
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"
                 android:maxSdkVersion="32"/>
<!-- USE_EXACT_ALARM: 33+, auto-granted, but ONLY for apps where exact timing is
     core functionality. A daily reminder does not qualify — Google Play rejects
     this justification for reminder apps. We therefore do NOT declare it and
     accept inexact timing as the default. See §2.5. -->
```

```ts
// Called from the App 'resume' handler on every foreground (FR-086)
export async function reconcileExactAlarmCapability(): Promise<AlarmMode> {
  const { exact_alarm } = await LocalNotifications.checkExactNotificationSetting();
  const mode: AlarmMode = exact_alarm === 'granted' ? 'exact' : 'inexact';

  if (mode !== getStoredAlarmMode()) {
    setStoredAlarmMode(mode);
    await rearmAllReminders();          // re-schedule under the new mode
    if (mode === 'inexact') showSettingsNotice('exact_alarms_unavailable');
  }
  return mode;
}
```

### 2.5 `DECISION`: default to inexact alarms

**A daily spending reminder does not need minute precision.** Requesting `USE_EXACT_ALARM` for it
would be a policy violation on Play (the permission is reserved for alarm clocks, calendar events
and similar), and requesting `SCHEDULE_EXACT_ALARM` sends the user into a settings screen for a
benefit of ±10 minutes.

So: **schedule inexactly by default; use exact only if the user has already granted it.**
Settings shows the ±10 min caveat once, and never nags. Budget alerts are unaffected — they are
event-driven, fired the instant an expense is saved, and involve no alarm at all.

---

## 3. Reminder scheduling

### 3.1 Daily log reminder (FR-080)

Capacitor's `LocalNotifications` supports a repeating `on` schedule. One notification per selected
weekday, each repeating weekly, gives stable IDs and lets the user pick arbitrary days:

```ts
export async function scheduleDailyReminder(r: Reminder): Promise<void> {
  const [hour, minute] = r.time_local.split(':').map(Number);
  const exact = getStoredAlarmMode() === 'exact';

  await LocalNotifications.schedule({
    notifications: r.days_of_week.map((weekday) => ({
      id: 1000 + weekday,                        // stable per weekday
      channelId: 'reminders',
      title: 'Log today’s spending',
      body: 'Takes about five seconds.',
      schedule: {
        on: { weekday: toCapacitorWeekday(weekday), hour, minute },
        allowWhileIdle: true,                    // survive Doze
        ...(exact ? {} : { allowWhileIdle: true }),
      },
      extra: { kind: 'daily_log', route: '/log' },  // deep link (FR-088)
      smallIcon: 'ic_stat_paisa',
    })),
  });
}
```

> **Weekday mapping trap.** The domain model uses ISO-8601 (1 = Monday … 7 = Sunday). Capacitor's
> `schedule.on.weekday` uses `1 = Sunday … 7 = Saturday`. A single conversion function
> `toCapacitorWeekday()` exists precisely so this off-by-one lives in exactly one place — and it
> has a unit test covering all seven days.

### 3.2 Suppression (FR-081) — the hardest part

A scheduled local notification fires from the OS. **JavaScript is not running**, so the app cannot
decide at fire time whether to suppress it. Three options were considered:

| Option | Verdict |
| --- | --- |
| Native `NotificationExtender` to cancel at fire time | Correct, but requires custom Kotlin — abandons the "one codebase" benefit of ADR-007 |
| Server-side push instead | Contradicts ADR-006, needs FCM |
| **Cancel-ahead: after every write, cancel today's pending reminder** | **Chosen** |

**Cancel-ahead** works because suppression is only needed *after* the user logs something, and the
app is necessarily running at that moment:

```ts
// Hooked into expense_service.create() on the client, after the local write
export async function onExpenseLogged(spentOn: string): Promise<void> {
  if (spentOn !== todayLocalDate()) return;         // only today's entry suppresses today

  const reminder = await db.reminders.get('daily_log');
  if (!reminder?.is_enabled || !reminder.suppress_if_satisfied) return;

  const weekday = isoWeekday(new Date());
  await LocalNotifications.cancel({ notifications: [{ id: 1000 + weekday }] });

  // Re-arm for NEXT week's same weekday so the weekly repeat is not lost.
  await scheduleSingleWeekday(reminder, weekday, { skipNextOccurrence: true });
}
```

**The subtlety that makes or breaks this:** cancelling a *repeating* notification cancels the
whole series, not just today's occurrence. So the cancel must always be paired with a re-schedule
that skips exactly one occurrence. `rearmAllReminders()` on foreground (§4) is the safety net that
repairs the schedule if this pairing ever fails.

Same mechanism for `weekly_plan` (FR-082), triggered on plan creation:
```ts
export async function onPlanCreated(plan: Plan): Promise<void> {
  if (!coversUpcomingPeriod(plan)) return;
  await LocalNotifications.cancel({ notifications: [{ id: 2000 }] });
  await scheduleWeeklyPlanReminder({ skipNextOccurrence: true });
}
```

### 3.3 Weekly plan reminder (FR-082)

Identical mechanics, ID `2000`, default Sunday 18:00. Copy:
> **Plan next week's spending** — *Copy last week's plan in one tap.*

Naming the one-tap escape route in the body is deliberate: the reason people skip weekly planning
is that it feels like a chore, and the notification's job is to communicate that it is not one.

---

## 4. Re-arming (FR-087)

Scheduled alarms are lost on: device reboot, app update, force-stop, exact-alarm permission
revocation, and OEM battery-optimisation kills. The defence is to treat the OS schedule as
**derived state that is rebuilt from the database**, not as a source of truth.

```ts
// src/app/providers/NotificationProvider.tsx
App.addListener('appStateChange', async ({ isActive }) => {
  if (!isActive) return;
  await reconcileExactAlarmCapability();   // §2.4
  await rearmAllReminders();               // idempotent: cancel-all then re-schedule
});
```

```ts
export async function rearmAllReminders(): Promise<void> {
  const pending = await LocalNotifications.getPending();
  const reminderIds = pending.notifications
    .filter(n => n.id >= 1000 && n.id < 3000000)
    .map(n => ({ id: n.id }));
  if (reminderIds.length) await LocalNotifications.cancel({ notifications: reminderIds });

  const reminders = await db.reminders.where('is_enabled').equals(1).toArray();
  const settings  = await db.settings.get();
  if (settings.notifications_muted) return;         // global mute (FR-083)

  for (const r of reminders) {
    if (r.kind === 'daily_log')   await scheduleDailyReminder(r);
    if (r.kind === 'weekly_plan') await scheduleWeeklyPlanReminder(r);
  }
  // Re-apply suppression for the current day/period after re-arming
  await applyPendingSuppressions();
}
```

**Cancel-all-then-reschedule, never incremental patching.** Incremental updates need to know the
previous state, which is exactly the thing that gets lost. Idempotent full rebuild is the only
approach that converges from an unknown state.

**Boot:** the Capacitor plugin registers a `BOOT_COMPLETED` receiver that restores scheduled
notifications automatically, provided `RECEIVE_BOOT_COMPLETED` is in the manifest. The foreground
re-arm covers everything the receiver misses.

**OEM battery optimisation is the real-world risk** (see the risk register): Xiaomi, Oppo, Vivo and
OnePlus devices aggressively kill background alarms. Mitigations, in order of cost:
1. `allowWhileIdle: true` on every schedule (done above)
2. Foreground re-arm (done above)
3. The in-app banner backstop — an unactioned reminder shows as a card on the Log screen next open
4. Settings link to the OEM's battery-optimisation exemption screen, shown only if the user reports
   missed reminders

---

## 5. Budget alert delivery (FR-067)

Budget alerts are **event-driven, never scheduled** — produced synchronously by the budget engine
inside the expense write path (see [05-budget-and-plan-engine.md](05-budget-and-plan-engine.md) §5).

```ts
export async function deliverAlert(alert: AlertEvent): Promise<void> {
  const settings = await db.settings.get();

  // The ledger row is ALWAYS written, even when nothing is delivered (UX §3.4).
  // Otherwise unmuting would release a flood of alerts about money long since spent.
  if (settings.notifications_muted) {
    await db.local_alert_ledger.add({ ...alert, channel: 'suppressed' });
    return;
  }

  const isForeground = getAppState().isActive;

  if (isForeground) {
    showInAppBanner({
      title: alertTitle(alert),
      body: alertBody(alert),
      action: { label: 'View', route: `/budgets/${alert.budget_id}` },
    });
    await db.local_alert_ledger.add({ ...alert, channel: 'in_app_banner' });
    return;                              // never both (FR-067)
  }

  await LocalNotifications.schedule({
    notifications: [{
      id: budgetAlertId(alert),          // content-derived; see §1
      channelId: 'budget_alerts',
      title: alertTitle(alert),
      body: alertBody(alert),
      schedule: { at: new Date(Date.now() + 500) },   // ~immediate
      extra: { kind: 'budget_alert', route: `/budgets/${alert.budget_id}` },
      smallIcon: 'ic_stat_paisa',
    }],
  });
  await db.local_alert_ledger.add({ ...alert, channel: 'local_notification' });
}
```

### Copy

Copy is specified here rather than left to implementation, because the difference between a useful
alert and an ignorable one is entirely in the wording.

| Threshold | Title | Body |
| --- | --- | --- |
| 80% | `Food budget 81% used` | `₹750 left for 4 more days — about ₹187/day.` |
| 100% | `Food budget reached` | `₹4,000 of ₹4,000 spent, with 4 days left this week.` |
| 125%+ | `Food budget over by ₹1,000` | `₹5,000 of ₹4,000 spent this week.` |
| Overall | `Weekly budget 81% used` | `₹12,150 of ₹15,000 · ₹2,850 left.` |

**Rules the copy follows:**
- Lead with the fact, not an interjection. No "Careful!", no "Uh oh!", no emoji in the title.
- Always include **what remains and over how long** — that is the actionable half.
- Never scold. `Food budget over by ₹1,000` is information; `You overspent again!` is a reason to
  uninstall the app.

---

## 6. Deep links (FR-088)

Every notification carries a `route` in `extra`. A single global handler consumes it:

```ts
LocalNotifications.addListener('localNotificationActionPerformed', ({ notification }) => {
  const route = notification.extra?.route ?? '/log';
  navigateWhenReady(route);            // queues if the router has not mounted yet
  markAlertAcknowledged(notification.id);
});
```

`navigateWhenReady` matters: a notification tap can cold-start the app, and the listener fires
before the React router exists. Navigating directly on a cold start silently no-ops — a bug that
only appears on a real device, never in `npm run dev`.

| Notification | Route | Lands on |
| --- | --- | --- |
| `daily_log` | `/log` | Log screen, keypad focused |
| `weekly_plan` | `/plan/new` | Plan editor, pre-seeded from last week |
| `budget_alert` | `/budgets/{id}` | That budget's detail, this period's expenses listed |

---

## 7. Offline and sync interaction (FR-070)

The client fires alerts from its own local ledger while offline. When those expenses later sync,
the server re-evaluates the same budgets and must **not** produce a second notification.

```
Client (offline)                          Server (on sync)
────────────────                          ─────────────────
expense saved                             receives expense batch
  ↓                                          ↓
local eval → 80% crossed                  re-evaluates budget → 80% crossed
  ↓                                          ↓
local_alert_ledger.insert(...)            INSERT INTO alert_event
  ↓                                        (budget_id, period_key, 80, source='client')
notification delivered                       ↓
  ↓                                        client had already pushed this ledger row in
outbox: push ledger row too                the same batch → UNIQUE constraint means the
                                           server insert is a no-op → no second alert
```

The client pushes its `local_alert_ledger` rows in the same sync batch as the expenses that caused
them, via `POST /api/v1/sync/alerts`. The `UNIQUE (budget_id, period_key, threshold_pct)` index
(ADR-011) does the rest — no application-level "did I already send this?" check, which would be
racy across two devices and a delayed sync.

---

## 8. Testing notes

Notification behaviour is where emulator testing lies to you most. Required checks on a **physical
device** before M4 exit:

| # | Scenario | Expected |
| --- | --- | --- |
| 1 | Set reminder to now + 2 min, lock the phone, wait | Fires within ±10 min (inexact) |
| 2 | Log an expense, then wait for the reminder time | No notification (FR-081) |
| 3 | Log an expense, then delete it before the reminder time | Notification still suppressed — **known, accepted limitation**; documented, not fixed |
| 4 | Reboot the device, wait for the next reminder | Fires (FR-087) |
| 5 | Force-stop the app, reopen, check pending | `getPending()` matches enabled reminders |
| 6 | Revoke exact-alarm permission, foreground the app | Mode flips to inexact, Settings notice appears once |
| 7 | Cross 80% with the app open | In-app banner only, no system notification |
| 8 | Cross 80% with the app backgrounded | System notification only |
| 9 | Cross 80% offline, then reconnect | Exactly one notification total |
| 10 | Cross 80%, delete back below, cross again | Exactly two notifications total |
| 11 | Mute globally, cross a threshold, unmute | No notification, then no backlog on unmute |
| 12 | Lock screen with an alert pending | Content hidden (PRIVATE visibility) |

Scenario 3 is listed as an accepted limitation on purpose: fixing it would require re-scheduling
on delete, and the failure mode (one unnecessary reminder in a rare case) is far cheaper than the
complexity of getting cancel/re-arm right on every mutation path.
