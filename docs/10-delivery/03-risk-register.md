# Risk Register

**Doc ID:** DEL-003 · **Owner:** Yogin Parmar · **Status:** Living document · **Version:** 1.0

Score = Likelihood (1–5) × Impact (1–5). Reviewed at every milestone kickoff.

| Score | Response |
| --- | --- |
| 15–25 | Active mitigation now; a spike or a design decision before the dependent work starts |
| 8–14 | Mitigation planned, with a named trigger to watch |
| 1–7 | Accept and monitor |

---

## Active risks

### R-01 · OEM battery optimisation kills scheduled notifications
**L 4 × I 4 = 16** · Owner: dev · Milestone: M3

Xiaomi, Oppo, Vivo, OnePlus and Samsung apply aggressive background restrictions beyond stock
Android. A scheduled `AlarmManager` alarm can be silently dropped when the app has not been opened
recently — which is precisely the situation a "you forgot to log today" reminder exists for.

*Impact:* the reminder feature appears to work in testing and silently stops in real use. SM-5
fails. F6 is effectively absent.

*Mitigation:*
1. **SP-001 spike in early M3** — set a reminder on your actual device, leave it 24 h, verify.
   Do this **before** building US-062 around the assumption.
2. `allowWhileIdle: true` on every schedule
3. Re-arm on every foreground (US-065) — the app self-heals whenever you open it
4. In-app backstop: an unactioned reminder appears as a card on the Log screen next open
5. If SP-001 fails: add a Settings link to the OEM battery-optimisation exemption screen

*Trigger:* SP-001 result, or any missed reminder in real use.
*Accepted residual:* on a hostile OEM, reminders may be best-effort. The app is still fully
functional; only the nudge degrades.

---

### R-02 · Scope creep destroys the "minimal" premise
**L 4 × I 4 = 16** · Owner: dev (PM hat) · Milestone: all

The stated top-line requirement is "very, very minimalistic". Every feature will feel individually
reasonable. Twelve reasonable features later, the product is the thing it was built to replace.

*Impact:* logging slows past 3 taps, the habit dies, and the entire premise fails.

*Mitigation:*
1. **One-in-one-out rule** (SDLC §6): adding to v1.0 requires cutting from v1.0
2. The scope boundary table (BRD §6) is explicit about what is out, and why
3. Product principle #1 as the test for every proposal: *does this make logging slower?*
4. New ideas go to the v1.1 backlog, never into the current milestone
5. Monthly backlog deletion pass

*Trigger:* any proposal to add a field to the log screen, or a story appearing mid-milestone.
*Early warning:* if taps-to-log ever measures above 3, scope has already crept.

---

### R-03 · A sync bug loses an expense
**L 2 × I 5 = 10** · Owner: dev · Milestone: M1

*Impact:* the most serious possible failure. NFR-020 and SM-7 both violated; trust destroyed; the
product becomes worse than a notes app.

*Mitigation:*
1. Entity write and outbox insert in **one atomic Dexie transaction** (offline design §2)
2. Client-generated UUIDv7 (ADR-004) + idempotent endpoints → retries cannot duplicate
3. Outbox items deleted **only** after a 2xx
4. Soft deletes; `expense_revision` retains 30 days of superseded versions
5. Dead-letters visible in Settings, never silently dropped (NFR-024)
6. **Chaos suite TC-SY-01..13** — kill mid-sync, replay batches, concurrent loops
7. Nightly server backup + user-initiated JSON backup

*Trigger:* any discrepancy between local and server counts; any non-zero dead-letter count.
*Escalation:* an expense loss is an automatic `s1` — all other work stops.

---

### R-04 · Solo-developer momentum drops mid-build
**L 3 × I 4 = 12** · Owner: dev · Milestone: all

187 hours over ~10 weeks of evenings. The classic failure is abandonment at ~70%, with a codebase
too incomplete to use and too complex to resume.

*Impact:* nothing ships; the effort is wasted.

*Mitigation:*
1. **Milestone ordering is the primary defence** — M1 alone is a genuinely useful tracker
2. Every milestone ends with something installed and used, not just merged
3. WIP limit 1 — finishing beats starting
4. Dogfood from M1; using it daily is what sustains the motivation to improve it
5. The cut list (roadmap §11) — six things that can be dropped while keeping the product coherent
6. `docs/` is comprehensive enough to resume after a gap of weeks

*Trigger:* two weeks with no commits.
*Response:* ship whatever the current milestone has, install it, use it. Then decide.

---

### R-05 · Keystore lost or leaked
**L 2 × I 5 = 10** · Owner: dev · Milestone: M5

*Impact:* **unrecoverable.** A lost key means no future update can be installed over the current
app — every user (you) must uninstall, losing unsynced local data. A leaked key means someone else
can sign an APK Android accepts as a legitimate update. There is no revocation mechanism.

*Mitigation:*
1. Stored in **three** places: password manager, encrypted offline copy, GitHub Secret (MOB-002 §2)
2. Never in the repository — `.gitignore` + `gitleaks` in CI
3. 30-year validity, so it cannot expire
4. Yearly check that the encrypted offline copy is still readable (runbook §10)
5. Certificate SHA-256 recorded, so a future build's provenance can be verified

*Trigger:* any signing failure, or an unexpected certificate fingerprint.
*Accepted residual:* none. This is the one failure with no recovery path, which is why it gets three
copies rather than two.

---

### R-06 · Engine drift between Python and TypeScript
**L 3 × I 3 = 9** · Owner: dev · Milestone: M2

The budget/plan maths exists twice (client for offline, server for authority). Two implementations
of the same rules will diverge.

*Impact:* the app shows one number and the server computes another. Alerts fire at the wrong point.
Worst case: a silent, gradual disagreement nobody notices for weeks.

*Mitigation:*
1. **`tests/fixtures/engine_cases.json`** consumed by both pytest and vitest (engine §8)
2. CH-007 lands **before** the plan UI, not after
3. Adding a case to the fixture obliges both implementations
4. Both engines are pure functions — no I/O, no hidden state, trivially testable

*Trigger:* a parity test failing, or any observed client/server number mismatch.

---

### R-07 · Capacitor toolchain friction
**L 3 × I 3 = 9** · Owner: dev · Milestone: M0

Gradle/JDK/AGP version mismatches, `base: './'`, `androidScheme`, notification icon format, plugin
major-version alignment. Each is a small trap; collectively they can consume days.

*Impact:* schedule slip; in the worst case, the mobile build is abandoned.

*Mitigation:*
1. **M0 does the entire mobile pipeline first**, with zero features in flight
2. MOB-001 §10 troubleshooting table written in advance from known failure modes
3. Capacitor versions pinned and aligned across all `@capacitor/*` packages
4. `android/` committed, so a working configuration is never regenerated away
5. CI builds the APK from M0 — no "works on my machine"

*Trigger:* any Gradle failure that takes over an hour.
*Note:* the mitigation is entirely in the sequencing. Meeting these traps at M0 is a two-hour
problem; meeting them at M4 alongside five features is a two-day one.

---

### R-08 · Android 14+ exact-alarm restrictions worsen
**L 3 × I 2 = 6** · Owner: dev · Milestone: M3

Android has tightened alarm scheduling in each recent release, and Play policy restricts
`USE_EXACT_ALARM` to alarm-clock-class apps.

*Impact:* reminders drift by up to ~10 minutes. Low impact for a "log your spending" nudge.

*Mitigation:*
1. **Design already defaults to inexact alarms** (notifications §2.5) — this risk is largely
   pre-mitigated by choosing the degraded mode as the default
2. Capability re-checked on every foreground; graceful degradation with a one-time notice
3. No dependency on minute precision anywhere in the product

*Accepted:* ±10 minutes on a daily reminder is not a defect.

---

### R-09 · IndexedDB evicted under storage pressure
**L 2 × I 4 = 8** · Owner: dev · Milestone: M1

Android can clear WebView storage when the device is low on space.

*Impact:* local data loss. Synced expenses recover on the next pull; **unsynced ones do not.**

*Mitigation:*
1. `navigator.storage.persist()` requested at first launch
2. Sync promptly — the outbox drains within seconds of connectivity
3. Nightly server backup is the real recovery path
4. `QuotaExceededError` surfaced to the user, never swallowed (TC-SY-13)

*Accepted residual:* an expense created offline, on a device with critically low storage, that is
evicted before the next sync, could be lost. Narrow, and the alternative (a native store) costs the
entire one-codebase benefit of ADR-007.

---

### R-10 · Backend unavailable for an extended period
**L 3 × I 1 = 3** · Owner: dev · Milestone: —

*Impact:* **almost none, by design.** Every feature works offline (NFR-030). The outbox accumulates
for 30+ days (NFR-032).

*Mitigation:* the offline-first architecture is the mitigation. Sync status is visible in
More → About.

*Accepted.* Listed to record that the architecture already absorbs it — which is what ADR-003 bought.

---

## Closed / pre-mitigated

| ID | Risk | Why it is not open |
| --- | --- | --- |
| R-11 | Third-party data leak | Structurally impossible — no third party exists in the system (ADR-006, NFR-061) |
| R-12 | Floating-point money errors | Integer minor units end to end (ADR-005), enforced by types and a lint rule |
| R-13 | Duplicate notifications | DB unique constraint, not application logic (ADR-011) |
| R-14 | SQLite outgrown | <5 MB after five years (data model §5); Postgres is a config change (NFR-093) |
| R-15 | Play Store policy rejection | Not publishing to Play in v1.0 (C-5) |

---

## Risk matrix

```
        IMPACT →
    L   1     2     3     4     5
    ↓ ┌─────┬─────┬─────┬─────┬─────┐
    5 │     │     │     │     │     │
      ├─────┼─────┼─────┼─────┼─────┤
    4 │     │     │     │R-01 │     │
      │     │     │     │R-02 │     │
      ├─────┼─────┼─────┼─────┼─────┤
    3 │R-10 │R-08 │R-06 │R-04 │     │
      │     │     │R-07 │     │     │
      ├─────┼─────┼─────┼─────┼─────┤
    2 │     │     │     │R-09 │R-03 │
      │     │     │     │     │R-05 │
      ├─────┼─────┼─────┼─────┼─────┤
    1 │     │     │     │     │     │
      └─────┴─────┴─────┴─────┴─────┘
```

---

## Review protocol

At each milestone kickoff, for every open risk:

1. **Has the likelihood changed?** New evidence usually moves this, not the impact.
2. **Did a trigger fire?**
3. **Is the mitigation actually implemented**, or still a plan?
4. **Can it be closed?**
5. **Any new risk?** Every unexpected difficulty encountered is a candidate.

Record the review in the milestone issue. A risk register nobody re-reads is a document, not a
control.

**The two to watch hardest are R-01 and R-02.** R-01 because it can only be discovered on real
hardware over real time, which no amount of CI will surface. R-02 because it is the only risk whose
mitigation requires saying no to yourself, repeatedly, about things that each seem individually
sensible.
