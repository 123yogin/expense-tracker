# Vision & Business Requirements Document (BRD)

**Doc ID:** REQ-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

---

## 1. Problem statement

Money leaves in small amounts and disappears without a trace. By the end of a pay period the
balance is lower than expected and there is no answer to *"where did it go?"* — not because the
information is unavailable, but because **recording it costs more effort than it is worth in the
moment.**

Existing trackers fail in a specific, repeatable way:

| Failure | Consequence |
| --- | --- |
| 5–9 taps to record a coffee | Logging is skipped; data goes stale; the app is deleted in ~2 weeks |
| Bank/UPI sync as the headline feature | Breaks constantly, needs credentials, raises privacy concerns |
| Alerts fire *after* the budget is blown | Information arrives too late to change any decision |
| Monthly budgets only | The feedback loop is 30 days long — far too slow to change behaviour |
| Feature sprawl (investments, net worth, bill splitting) | The one action you perform daily is buried behind five you never perform |

## 2. Vision statement

> **For** a salaried individual who wants control over daily spending
> **who** finds existing trackers too slow and too heavy to use every day,
> **Paisa is** a personal expense tracker
> **that** records a spend in under five seconds, plans the coming week's salary into envelopes,
> and warns *before* a budget is breached.
> **Unlike** Mint-style aggregators and YNAB-style systems,
> **it** does one loop — *log → see → plan → be warned* — with no bank connections, no accounts
> to manage, and no features that slow down logging.

## 3. Business goals

| ID | Goal | Rationale |
| --- | --- | --- |
| BG-1 | Make logging so cheap it becomes a habit | Every downstream feature is worthless without complete data |
| BG-2 | Give an honest, immediate answer to "where did my money go?" | The core felt need |
| BG-3 | Turn the weekly salary into an explicit plan before it is spent | Planning after the fact is bookkeeping, not budgeting |
| BG-4 | Intervene *before* overspending, not after | An alert at 100% is a receipt; an alert at 80% is a decision point |
| BG-5 | Own the data outright | Self-hosted, exportable, no third party, works on a plane |

## 4. Success metrics

Measured on the owner's own usage, from the app's own data. No analytics SDK.

| ID | Metric | Target (30 days after M4) | How measured |
| --- | --- | --- | --- |
| SM-1 | Days with ≥1 expense logged | ≥ 25 of 30 | `COUNT(DISTINCT spent_on)` |
| SM-2 | Median time from app open → expense saved | ≤ 5 s | In-app timing, written to `metrics_local` |
| SM-3 | Taps to log a typical expense | ≤ 3 | Manual count during the device smoke test |
| SM-4 | Weeks with a plan created before the week starts | ≥ 3 of 4 | `plan.created_at < period_start` |
| SM-5 | Budget breaches that had an 80% alert first | 100% | `alert_event` joined to breach events |
| SM-6 | Cold start → interactive on device | ≤ 2.0 s | Device smoke test, mid-range Android |
| SM-7 | Expenses lost to sync failures | **0** | Outbox dead-letter count must remain 0 |

**SM-7 is the one that matters.** A tracker that loses an entry is worse than no tracker,
because it teaches you not to trust it.

## 5. Stakeholders

| Stakeholder | Interest | Influence |
| --- | --- | --- |
| Yogin Parmar (user) | Wants speed and truthfulness | Absolute — sole user |
| Yogin Parmar (owner/dev) | Wants maintainability, low ops cost | Absolute |
| Future self (6 months on) | Wants to reopen this code and understand it | High — the reason `docs/` exists |
| Potential future users | Would need multi-user auth and hosting | None for v1.0; must not be designed for now |

## 6. Scope boundary

### In scope — v1.0
1. Log an expense: amount, category, optional note, date, payment method
2. History: chronological list, filter by date range and category, search notes, edit, delete
3. Weekly salary plan: declare income for an upcoming week, allocate it across categories
4. Budgets: per-category and overall limits, per week or per month
5. Alerts: notification at 80%, 100% and on each further breach step
6. Reminders: daily "log your spend" nudge; weekly "plan next week" nudge
7. Full offline operation with background sync
8. Android APK, installable from a GitHub Release
9. CSV export and full JSON backup/restore

### Explicitly out of scope — v1.0
| Excluded | Reason | Revisit? |
| --- | --- | --- |
| Bank / UPI / SMS auto-import | Fragile, privacy-heavy, the #1 source of support burden | v2.0, maybe never |
| Receipt photo / OCR | Slows the logging path; low value for small daily spend | v1.2 |
| Multi-user, sharing, households | Single-user is the entire premise; multi-tenancy would infect every table | No |
| iOS build | No device to test on; Capacitor keeps the door open | When a device exists |
| Investments, net worth, loans, EMIs | Different problem domain | No |
| Multi-currency conversion | One currency, one country | v2.0 |
| Charts beyond a single weekly bar | Analysis is not the felt need; logging is | v1.1 |
| Recurring / scheduled transactions | Real value, but adds a scheduler and edit-series semantics | **v1.1 — first in line** |
| Cloud push notifications (FCM) | Local notifications cover every v1.0 case with no server or Google dependency | Only if server-side alerts are ever needed |

**Scope rule:** adding anything to the "in scope" list requires removing something from it.

## 7. Assumptions

| ID | Assumption | If false |
| --- | --- | --- |
| A-1 | Single user, single device (plus occasional browser) | Sync conflict strategy must move beyond last-write-wins |
| A-2 | Income is roughly weekly, or is allocated weekly | Plan engine needs arbitrary period lengths (already partly supported) |
| A-3 | One currency (INR), stored as paise | Money type needs a currency column everywhere |
| A-4 | Backend reachable on a home network or a cheap VPS | Sync interval and retry policy need widening |
| A-5 | Android 10+ target device | Notification code paths need older-API fallbacks |
| A-6 | Transaction volume < 10k rows/year | SQLite remains correct well past this; no change needed |

## 8. Constraints

| ID | Constraint | Impact |
| --- | --- | --- |
| C-1 | One developer, evenings and weekends | Milestones must each be independently shippable |
| C-2 | Near-zero running cost | SQLite over managed Postgres; local notifications over FCM |
| C-3 | Python/FastAPI backend, React+Vite frontend (owner's stated preference) | Settled; not re-litigated |
| C-4 | Capacitor for mobile, APK built by GitHub Actions (owner's stated preference) | Settled; drives the CI design |
| C-5 | No Play Store submission for v1.0 | Sideload an APK; no store review, no policy constraints |
| C-6 | Must remain usable with no network | Offline-first is architectural, not a feature flag |

## 9. Risks (summary — full register in [10-delivery/03-risk-register.md](../10-delivery/03-risk-register.md))

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Android kills scheduled notifications (OEM battery optimisation) | Alerts silently stop; SM-5 fails | Re-arm on app foreground; verify on the real OEM; in-app banner as backstop |
| Scope creep destroys the "minimal" premise | The product becomes what it was built to replace | One-in-one-out rule; DoR gate |
| A sync bug loses an expense | Trust destroyed; violates SM-7 | Client-generated UUIDs, idempotent writes, outbox never deletes before a 2xx |
| Solo-dev motivation drops mid-build | Project abandoned at 70% | M1 alone (log + history) is genuinely useful; ship it and use it |

## 10. Acceptance of this document

This BRD is accepted when the scope boundary in §6 is agreed and the success metrics in §4 are
accepted as the definition of a successful v1.0.

**Downstream:** [02-prd.md](02-prd.md) turns these goals into specified features.
