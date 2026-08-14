# Security & Privacy

**Doc ID:** QA-003 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0
**Implements:** NFR-040–050 (security), NFR-060–063 (privacy)

---

## 1. What is actually being protected

A complete record of one person's daily spending. It is not payment data — there are no card
numbers, no bank credentials, no ability to move money. But it is **behavioural data of unusual
richness**: where you go, when, how often, what you spend on health, and how much you earn.

The realistic threats are not attackers after money. They are:

| Threat | Realistic? | Impact |
| --- | --- | --- |
| Someone picks up the unlocked phone | **Yes — the most likely of all** | Full read of spending history |
| Phone lost or stolen | Yes | Same, plus a valid refresh token |
| Server exposed to the internet | Yes — it must be, for sync | Full data access if auth is broken |
| Data leaked to a third party | **Structurally impossible here** | — |
| Targeted attack on this specific person | Unlikely | High, but unmodelled |

The design's answer to the fourth row is architectural rather than procedural: there are no third
parties. No analytics SDK, no crash reporter, no CDN, no push service, no bank aggregator (ADR-006,
NFR-060–061). A leak to a third party cannot occur because no third party is in the system.

---

## 2. Threat model (STRIDE)

| Threat | Vector | Mitigation |
| --- | --- | --- |
| **Spoofing** | Stolen refresh token used elsewhere | 60-day expiry, rotation on every use, family revocation on replay, server-side revocation |
| | Weak password | Argon2id, minimum length, rate limiting (5/min) |
| **Tampering** | Modified request body | HTTPS everywhere; `user_id` never accepted from the body |
| | Malicious backup file on restore | Schema validation, version check, dry-run, pre-restore backup |
| **Repudiation** | "I did not log that" | Single-user; `expense_revision` retains 30 days of history |
| **Information disclosure** | Logs containing amounts/notes | Structured logging of IDs only; bodies never logged (NFR-046) |
| | Lock-screen notification preview | `visibility: PRIVATE` on both channels |
| | Unlocked device | Optional app lock (biometric/PIN), 5-minute grace |
| | Android auto-backup pushing IndexedDB to Drive | `allowBackup="false"` in the manifest |
| **Denial of service** | Request flood | Rate limits (120/min per token) |
| | Sync retry storm | Exponential backoff with jitter, 5-attempt cap |
| **Elevation of privilege** | Mass assignment via extra body fields | Pydantic `additionalProperties: false` → 422 |
| | SQL injection | SQLAlchemy parameterised queries only; no string-built SQL |

---

## 3. Authentication

```
POST /auth/login  (email + password)
        │  Argon2id verify, constant-time
        ▼
  access_token  (JWT, 30 min, in memory only)
  refresh_token (opaque 256-bit, 60 days, OS secure store)
        │
        ├─ every request:  Authorization: Bearer <access>
        │
        └─ on 401:  POST /auth/refresh
                      ├─ valid & unused → new pair, old one invalidated
                      └─ already used   → 401 + REVOKE THE ENTIRE FAMILY
```

### Why a 60-day refresh token

It is long by conventional standards, and it is a deliberate trade-off (NFR-041). The product's
success metric is SM-1: log something on ≥25 of 30 days. A login prompt in the middle of that habit
kills the habit, and a dead tracker protects nothing.

Compensating controls, which is what makes the trade-off defensible rather than lazy:
- **Rotation on every use** — a token is valid exactly once
- **Reuse detection** — a replayed token revokes the whole family, so a stolen token is usable only
  until the legitimate device next refreshes, and the theft becomes visible
- **Server-side revocation** — `POST /auth/logout`, or delete the row
- **OS secure storage** — Android Keystore-backed, not `localStorage`
- **Optional app lock** — the device-level defence for the most likely threat (§1, row 1)

```python
def refresh(session, presented: str) -> TokenPair:
    token = session.get(RefreshToken, hash_token(presented))
    if token is None:
        raise UnauthorizedError("TOKEN_EXPIRED", "Invalid refresh token")

    if token.used_at is not None:
        # Reuse detected. Either a replay attack or a stolen token.
        # Revoke the whole family — the legitimate client will re-login.
        revoke_family(session, token.family_id)
        session.commit()
        raise UnauthorizedError("TOKEN_EXPIRED", "Token reuse detected")

    token.used_at = utcnow()
    return issue_pair(session, token.user_id, family_id=token.family_id)
```

Refresh tokens are stored **hashed** (SHA-256). A database read must not yield usable credentials.

### Password hashing

```python
ph = PasswordHasher(time_cost=3, memory_cost=65536, parallelism=4)   # ~64 MB, ~100 ms
```
Argon2id, the current recommendation for password hashing, with parameters tuned so a single verify
costs ~100 ms — imperceptible to a user, expensive at scale to an attacker.

---

## 4. Transport

| Rule | Enforcement |
| --- | --- |
| HTTPS in any non-local deployment | Caddy with automatic Let's Encrypt |
| No cleartext from the app | `usesCleartextTraffic="false"` in the release manifest |
| HSTS | `Strict-Transport-Security: max-age=31536000` |
| API not directly reachable | Container bound to `127.0.0.1:8000` |
| CORS allowlist | Explicit origins, never `*` (NFR-049) |

```
Strict-Transport-Security: max-age=31536000; includeSubDomains
X-Content-Type-Options: nosniff
X-Frame-Options: DENY
Referrer-Policy: no-referrer
```

The debug build overrides cleartext to reach a LAN backend (MOB-001 §4). The override lives in
`src/debug/AndroidManifest.xml` and therefore **cannot** reach a release build.

---

## 5. Input validation

Three layers, deliberately overlapping:

| Layer | Enforces |
| --- | --- |
| Pydantic schema | Types, ranges, formats, `additionalProperties: false` |
| Service layer | Business invariants: no plan overlap, `Other` not archivable, ascending thresholds |
| Database | `CHECK` constraints, `UNIQUE` indexes, foreign keys |

Overlap is intentional. The DB constraint is the one that holds when a bug bypasses the service
layer, and `ux_alert_dedupe` (ADR-011) is a security-relevant example: it is what makes duplicate
suppression correct under concurrency rather than merely likely.

**Mass assignment is blocked by `additionalProperties: false`.** A request containing `user_id` is
rejected with 422 rather than silently ignored — a silent ignore hides a client bug that might
otherwise be a genuine attempt.

---

## 6. Data at rest

| Location | Protection |
| --- | --- |
| Server SQLite | Filesystem permissions; volume encryption if the host provides it |
| Server backups | Same; encrypt before copying off-host |
| Client IndexedDB | Android app sandbox; **not encrypted at rest** |
| Refresh token (client) | `@capacitor/preferences` → `SharedPreferences` |
| Passwords | Argon2id hashes only, never reversible |

### Honest limitations

**IndexedDB is not encrypted.** On a rooted device, or one with an unlocked bootloader, the app's
data directory is readable. Encrypting it would require holding a key somewhere the app can reach
without user input — which means the key is next to the data, and the encryption is theatre.

The honest mitigations are:
1. The **app lock** (FR-121) — defends the realistic threat: someone picking up an unlocked phone
2. **Device encryption** — on by default since Android 10, which is the `minSdk`
3. `allowBackup="false"` — nothing syncs to Google Drive

`SharedPreferences` for the refresh token is likewise readable on a rooted device. The mitigation is
not storage hardening but **token design**: short-lived, rotating, revocable, and detectable on
reuse.

Stating these limits plainly is the point. A security section that claims encryption-at-rest it does
not have is worse than one that names the gap and the compensating control.

---

## 7. Privacy posture

### What the app does not do

| Not done | Verification |
| --- | --- |
| No analytics or telemetry | No SDK in `package.json`; network capture shows only the configured backend |
| No crash reporting service | Errors go to the local log and the user's own server |
| No advertising IDs | Not requested |
| No location, contacts, camera, storage | Not in the manifest (NFR-062) |
| **No SMS permission** | Not in the manifest |
| No CDN, no external fonts, no remote images | System font stack; bundled icons |
| No data shared with anyone | There is no "anyone" — no third-party endpoint exists |

**The absent SMS permission is a product statement.** It is the permission most Indian expense
trackers request, to parse bank transaction messages, and it grants read access to OTPs, personal
messages, and everything else. Its absence is why the app can be trusted with the data it does hold.

### Permission justification

| Permission | Why | If denied |
| --- | --- | --- |
| `INTERNET` | Sync to your own server | — (install-time) |
| `POST_NOTIFICATIONS` | Reminders and budget alerts | App fully functional; in-app banners only |
| `RECEIVE_BOOT_COMPLETED` | Re-arm reminders after reboot | Reminders lost until next app open |
| `SCHEDULE_EXACT_ALARM` (≤API 32) | Minute-accurate reminders | Falls back to inexact (±10 min) |
| `USE_BIOMETRIC` | Optional app lock | App lock unavailable |

Five permissions, each mapping to one user-visible feature, each degrading gracefully. That is the
whole list.

### Data retention

| Data | Retained |
| --- | --- |
| Expenses | Forever, until the user deletes them |
| `expense_revision` | 30 days |
| `idempotency_key` | 7 days |
| Refresh tokens | Until expiry or revocation |
| Server logs | 14 days, no PII |
| Backups | 14 days rolling |

### User rights

| Right | How |
| --- | --- |
| Access | CSV export, JSON backup (F8) |
| Portability | Documented open formats |
| Erasure | Delete individual expenses; or delete the DB file and uninstall |
| Correction | Every field is editable |

---

## 8. Dependency management (NFR-047)

| Practice | Detail |
| --- | --- |
| Weekly scan | `pip-audit` + `npm audit` in `security.yml` |
| Secret scan | `gitleaks` on every PR and weekly |
| Lockfiles committed | `package-lock.json`, pinned `requirements.txt` |
| Minimal surface | Backend ≤15, frontend ≤20 direct deps (NFR-087) |
| Justification required | New dependencies explained in the PR body |
| Patch SLA | Critical within 7 days; high within 30 |

The dependency count cap is itself a security control. Fourteen frontend dependencies is a
supply-chain surface you can actually review; sixty is not.

---

## 9. Secrets (NFR-048)

| Secret | Storage | Rotation |
| --- | --- | --- |
| `PAISA_JWT_SECRET` | Env var, file mode 600 | Yearly, or on exposure |
| Android keystore | Password manager + encrypted offline copy + GitHub Secret | **Never** — rotation is impossible |
| Keystore passwords | Password manager, GitHub Secrets | With the keystore |
| User password | Never stored | User-initiated |

Enforced by `.gitignore`, `gitleaks` in CI, and a pre-commit hook. Rotating `PAISA_JWT_SECRET`
invalidates all tokens and forces a re-login — a minor inconvenience that should never delay a
rotation after a suspected exposure.

---

## 10. Security testing

| ID | Test | Level |
| --- | --- | --- |
| TC-SEC-01 | Unauthenticated request → 401 | Integration |
| TC-SEC-02 | Expired access token → 401, refresh recovers | Integration |
| TC-SEC-03 | Replayed refresh token → 401 **and family revoked** | Integration |
| TC-SEC-04 | 6 logins in a minute → 429 | Integration |
| TC-SEC-05 | Disallowed CORS origin → rejected | Integration |
| TC-SEC-06 | `user_id` in the body → ignored/422 | Integration |
| TC-SEC-07 | Successful write → no amount/note/token in logs | Integration |
| TC-SEC-08 | Weak or empty `PAISA_JWT_SECRET` → **refuses to start** | Integration |
| — | Manifest review: exactly 5 permissions | Manual, per release |
| — | Network capture: no host other than the backend | Manual, per release |
| — | APK unzip: no secret in the bundle | Manual, per release |

The three manual checks are the ones that verify the privacy claims in §7. They take about ten
minutes per release and are the difference between a stated posture and a verified one.

---

## 11. Incident response

```
1. CONTAIN     Suspected token compromise → rotate PAISA_JWT_SECRET, restart.
               Every client re-logs in. Takes one minute.
               Suspected server compromise → take it offline. The phone keeps working (NFR-030).

2. ASSESS      What data could have been reached? For this app, always:
               the full expense history of one person.

3. RECOVER     Restore from a backup predating the incident if data was altered (runbook §5).
               Re-issue credentials.

4. LEARN       Write it up in a GitHub issue: what happened, root cause,
               what would have caught it earlier.
```

The one genuinely unrecoverable incident is **keystore compromise or loss** (MOB-002 §2). A leaked
keystore lets someone sign an APK that Android treats as a legitimate update to this app. There is
no revocation. The only response is a new `applicationId`, a new key, and a manual reinstall — which
is exactly why it lives in three separate places and is never in the repository.

---

## 12. Deliberate non-goals

| Not done | Why |
| --- | --- |
| End-to-end encryption | The server is the user's own machine. E2EE would prevent server-side budget evaluation and add key management with no threat it actually closes |
| 2FA | Single user, self-hosted, no account recovery flow to attack. The app lock is the second factor that matters |
| Encrypted IndexedDB | The key would have to live next to the data (§6). Theatre, not security |
| Certificate pinning | The user controls both the server and its certificate; pinning would break their own cert renewal |
| Audit log | Single user; `expense_revision` covers the only realistic "what changed" question |
| Penetration test | Disproportionate for a single-user self-hosted app with no payment surface |

Each of these is a defensible decision rather than an omission, and writing them down is what makes
the difference.
