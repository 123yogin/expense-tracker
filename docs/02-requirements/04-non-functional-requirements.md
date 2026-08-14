# Non-Functional Requirements

**Doc ID:** REQ-004 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

Each NFR has a **target**, a **measurement method**, and a **failure consequence**. An NFR without
a number is an opinion.

Reference device for all mobile figures: a mid-range Android phone (≈Snapdragon 6-series, 6 GB
RAM, Android 13+). If it is fast there, it is fast everywhere that matters.

---

## 1. Performance

| ID | Requirement | Target | Measured by |
| --- | --- | --- | --- |
| NFR-001 | Cold start → log screen interactive (APK) | ≤ 2.0 s p95 | Manual stopwatch ×5 + `performance.now()` marker |
| NFR-002 | Warm start → interactive | ≤ 600 ms p95 | Same |
| NFR-003 | Tap "Save" → row visible in list | ≤ 150 ms p95 | Local timing mark written to `metrics_local` |
| NFR-004 | History scroll frame rate, 5,000 rows | ≥ 55 fps sustained | Chrome DevTools on the web build |
| NFR-005 | API p95 latency for `GET /expenses` (page of 50) | ≤ 120 ms local, ≤ 400 ms over WAN | pytest-benchmark + a manual WAN check |
| NFR-006 | API p95 for `POST /expenses` | ≤ 80 ms local | Same |
| NFR-007 | Budget evaluation after a write | ≤ 30 ms client-side | Unit benchmark |
| NFR-008 | Frontend initial JS bundle, gzipped | ≤ 200 KB | `vite build` report; CI fails above the limit |
| NFR-009 | Total APK size | ≤ 15 MB | CI reports it on every build |
| NFR-010 | Full sync of 1,000 queued outbox items | ≤ 20 s | Integration test |

**Consequence of failure:** NFR-001 and NFR-003 directly determine whether logging becomes a habit
(SM-1, SM-2). They are release blockers. The rest are strong preferences.

---

## 2. Reliability & data integrity

| ID | Requirement | Target | Measured by |
| --- | --- | --- | --- |
| NFR-020 | **No logged expense is ever lost**, under any network, crash or force-stop condition | 0 losses | Chaos test: kill the app mid-sync ×20, assert counts |
| NFR-021 | Every write is durable locally before the UI confirms it | 100% | IndexedDB transaction commits before the success animation |
| NFR-022 | Sync writes are idempotent — a retry never duplicates | 0 duplicates | Integration test replaying the same request 5× |
| NFR-023 | Outbox retries with exponential backoff and jitter, capped | 5 attempts, 2ⁿ s + jitter, max 5 min | Unit test on the backoff function |
| NFR-024 | Items exceeding max retries move to a visible dead-letter state, never silently dropped | Always visible in Settings | UI test |
| NFR-025 | Backup/restore round-trip is lossless | Identical entity set | Round-trip integration test |
| NFR-026 | Database migrations are reversible or explicitly marked one-way | 100% documented | Migration review checklist |
| NFR-027 | Alert dedupe holds under concurrent writes | 0 duplicate notifications | Concurrency test on the ledger |

**NFR-020 is the highest-priority requirement in the entire document.** It outranks every
performance target. If a change makes the app faster but risks an entry, reject the change.

---

## 3. Availability

| ID | Requirement | Target |
| --- | --- | --- |
| NFR-030 | Full app functionality with the backend unreachable | 100% of read and write features |
| NFR-031 | Backend uptime | Best-effort; no SLA — the client is the source of truth for the daily loop |
| NFR-032 | Maximum tolerable backend outage without user-visible impact | 30 days (bounded by outbox capacity and local storage) |
| NFR-033 | Recovery Point Objective (RPO) | 0 for local data; 24 h for server data (nightly backup) |
| NFR-034 | Recovery Time Objective (RTO) | 1 h (restore the SQLite file from backup) |

---

## 4. Security

| ID | Requirement |
| --- | --- |
| NFR-040 | All API traffic over HTTPS in any non-local deployment; HTTP permitted only on `localhost`. |
| NFR-041 | Authentication via JWT: 30-minute access token, 60-day refresh token, rotated on use. Long-lived refresh is a deliberate single-user trade-off — re-authenticating on a phone daily would kill the habit. |
| NFR-042 | Refresh tokens are stored in the OS secure store (Android Keystore via `@capacitor/preferences` backed by EncryptedSharedPreferences), never in `localStorage`. |
| NFR-043 | The auth secret is loaded from the environment. The app refuses to start with a default or empty secret. |
| NFR-044 | Passwords/PINs hashed with Argon2id, never stored or logged in plain text. |
| NFR-045 | Rate limit: 5 auth attempts per minute per IP; 120 requests/minute per token for all other routes. |
| NFR-046 | No PII, amounts, or tokens in server logs. Log request IDs, not bodies. |
| NFR-047 | Dependencies scanned weekly (`pip-audit`, `npm audit`); criticals patched within 7 days. |
| NFR-048 | No secret ever committed. `.gitignore` plus a CI secret-scan step (`gitleaks`). |
| NFR-049 | CORS allowlist is explicit — `capacitor://localhost`, `http://localhost:5173`, plus the configured web origin. Never `*`. |
| NFR-050 | Optional app lock (biometric/PIN) protecting local data at rest on the device. |

Full threat model: [09-quality/03-security-and-privacy.md](../09-quality/03-security-and-privacy.md).

---

## 5. Privacy

| ID | Requirement |
| --- | --- |
| NFR-060 | Zero third-party analytics, crash reporting or advertising SDKs. |
| NFR-061 | No data leaves the user's own infrastructure. No outbound call to any host other than the configured backend. |
| NFR-062 | The Android app requests only `POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED` and `INTERNET`. No storage, contacts, location or SMS permissions. |
| NFR-063 | Data is exportable and deletable by the user at any time, in a documented open format. |

The absence of an SMS permission is a product statement: it is the permission every Indian expense
tracker asks for, and it is the reason many are not trusted.

---

## 6. Usability & accessibility

| ID | Requirement | Target |
| --- | --- | --- |
| NFR-070 | Taps to log a typical expense | ≤ 3 after entering digits |
| NFR-071 | Every interactive target | ≥ 44 × 44 dp |
| NFR-072 | Text contrast | ≥ 4.5:1 body, ≥ 3:1 large text (WCAG 2.2 AA) |
| NFR-073 | Colour is never the sole carrier of meaning — budget bands also carry an icon and a label | 100% |
| NFR-074 | Full keyboard navigation on the web build; visible focus rings | 100% |
| NFR-075 | Screen-reader labels on every control; amounts announced as currency, not digit strings | 100% |
| NFR-076 | Supports OS font scaling to 200% without clipping or overlap | 100% |
| NFR-077 | Respects `prefers-reduced-motion` — animations reduce to opacity fades | 100% |
| NFR-078 | Light and dark themes, both meeting contrast targets, following the system setting by default | 100% |
| NFR-079 | Primary actions reachable one-handed in the lower half of the screen | 100% on the log screen |

---

## 7. Maintainability

| ID | Requirement | Target |
| --- | --- | --- |
| NFR-080 | Backend type coverage (`mypy --strict` on `app/services` and `app/models`) | 100% |
| NFR-081 | Frontend: TypeScript `strict`, zero `any` outside declared third-party shims | 0 violations |
| NFR-082 | Test coverage: `app/services` | ≥ 85% |
| NFR-083 | Test coverage: overall backend | ≥ 70% |
| NFR-084 | Test coverage: frontend `lib/` (money, dates, budget maths, outbox) | ≥ 80% |
| NFR-085 | Cyclomatic complexity per function | ≤ 10 (`ruff C901`) |
| NFR-086 | Module length | ≤ 400 lines; beyond that, split |
| NFR-087 | Direct runtime dependencies | Backend ≤ 15, frontend ≤ 20 |
| NFR-088 | Every architectural decision has an ADR | 100% |

---

## 8. Portability & compatibility

| ID | Requirement |
| --- | --- |
| NFR-090 | Android 10 (API 29) minimum, targeting the current API level. |
| NFR-091 | Web build works on current Chrome, Safari and Firefox (last 2 versions). |
| NFR-092 | Backend runs on Python 3.12+, on Linux and macOS, in Docker and bare. |
| NFR-093 | The database layer stays SQLAlchemy-portable — swapping SQLite for Postgres must not require query rewrites. |
| NFR-094 | The codebase is structured so an iOS target can be added by `npx cap add ios` with no business-logic change. |

---

## 9. Operability

| ID | Requirement |
| --- | --- |
| NFR-100 | Structured JSON logs with a per-request correlation ID. |
| NFR-101 | `/api/v1/health` returns version, DB connectivity and migration head, with no auth required. |
| NFR-102 | A single command produces a full, restorable backup. |
| NFR-103 | Migrations run automatically on container start, but only after a pre-migration backup is written. |
| NFR-104 | The app surfaces its own health to the user: last sync time, pending outbox count, dead-letter count, in Settings → About. |

---

## 10. Priority ordering when NFRs conflict

When two of these fight, resolve in this order:

1. **Data integrity** (NFR-020 – NFR-027)
2. **Security & privacy** (NFR-040 – NFR-063)
3. **Logging-path performance** (NFR-001, NFR-003, NFR-070)
4. **Accessibility** (NFR-070 – NFR-079)
5. **Everything else**

This ordering is itself a requirement. It is what stops "make it snappier" from quietly becoming
"drop the durability check before the success animation".
