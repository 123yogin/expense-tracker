# Requirements Traceability Matrix (RTM)

**Doc ID:** REQ-005 · **Owner:** Yogin Parmar · **Status:** Living document · **Version:** 1.0

Every MUST/SHOULD requirement traces from a business goal through design, API, story, test and
milestone. **A gap in a row is a defect in the plan, found for free.**

Status: `✅ specified` (design + API + test defined) · `🔜 planned` · `⏸ deferred`

---

## 1. Business goal → feature coverage

| Goal | Description | Features | Success metric |
| --- | --- | --- | --- |
| BG-1 | Make logging cheap enough to be a habit | F1, F3 | SM-1, SM-2, SM-3 |
| BG-2 | Answer "where did my money go?" | F2, F7 | SM-1 |
| BG-3 | Plan the week's salary before spending it | F4 | SM-4 |
| BG-4 | Warn before overspending | F5, F6 | SM-5 |
| BG-5 | Own the data | F8, NFR-060–063 | SM-7 |

---

## 2. Functional requirement traceability

| Req | Feature | Design section | API endpoint | Story | Test case | Milestone | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| FR-001 | F1 | UX §2.1 Log screen | — | US-012 | TC-F1-01 | M1 | ✅ |
| FR-002 | F1 | Data §3.1 `expense` | `POST /expenses` | US-011, US-012 | TC-F1-02 | M1 | ✅ |
| FR-003 | F1 | UX §2.1 keypad | — | US-012 | TC-F1-03 | M1 | ✅ |
| FR-004 | F1 | UX §2.1; Backend §5 usage ranking | `GET /categories?order=usage` | US-013 | TC-F1-04 | M1 | ✅ |
| FR-005 | F1 | Data §3.1 `payment_method` | `GET /settings` | US-012 | TC-F1-05 | M1 | ✅ |
| FR-006 | F1 | UX §2.1; FE §6 optimistic write | `POST /expenses` | US-012 | TC-F1-06 | M1 | ✅ |
| FR-007 | F1 | Sync §2 outbox | `POST /expenses` | US-014 | TC-SY-01 | M1 | ✅ |
| FR-008 | F1 | API §3 validation | `POST /expenses` | US-015 | TC-F1-07 | M1 | ✅ |
| FR-009 | F1 | UX §2.1 date control | `POST /expenses` | US-016 | TC-F1-08 | M1 | ✅ |
| FR-010 | F1 | FE §7 undo buffer | — | US-017 | TC-F1-09 | M1 | ✅ |
| FR-011 | F1 | UX §2.1 | — | — | — | v1.1 | ⏸ |
| FR-020 | F2 | UX §2.2 History | `GET /expenses` | US-020 | TC-F2-01 | M1 | ✅ |
| FR-021 | F2 | UX §2.2 row anatomy | `GET /expenses` | US-020 | TC-F2-02 | M1 | ✅ |
| FR-022 | F2 | UX §2.2 summary bar | `GET /expenses/summary` | US-021 | TC-F2-03 | M1 | ✅ |
| FR-023 | F2 | Budget engine §2 periods | `GET /expenses?from&to` | US-021 | TC-F2-04 | M1 | ✅ |
| FR-024 | F2 | UX §2.2 filters | `GET /expenses?category_ids` | US-022 | TC-F2-05 | M1 | ✅ |
| FR-025 | F2 | Backend §5 search | `GET /expenses?q` | US-023 | TC-F2-06 | M1 | ✅ |
| FR-026 | F2 | UX §2.3 edit sheet | `PATCH /expenses/{id}` | US-024 | TC-F2-07 | M1 | ✅ |
| FR-027 | F2 | Data §3.1 `deleted_at`; Sync §4 | `DELETE /expenses/{id}` | US-025 | TC-F2-08 | M1 | ✅ |
| FR-028 | F2 | FE §5 virtualisation | — | US-026 | TC-NF-04 | M1 | ✅ |
| FR-029 | F2 | API §6 pagination | `GET /expenses?cursor` | US-026 | TC-F2-09 | M1 | ✅ |
| FR-030 | F2 | UX §5 empty states | — | US-020 | TC-F2-10 | M1 | ✅ |
| FR-040 | F3 | Data §3.2 seed | `GET /categories` | US-030 | TC-F3-01 | M1 | ✅ |
| FR-041 | F3 | UX §2.6 Settings | `POST/PATCH /categories` | US-031 | TC-F3-02 | M1 | ✅ |
| FR-042 | F3 | Data §3.2 `archived_at` | `PATCH /categories/{id}` | US-031 | TC-F3-03 | M1 | ✅ |
| FR-043 | F3 | Design system §4 palette | `POST /categories` | US-031 | TC-F3-04 | M1 | ✅ |
| FR-044 | F3 | Data §3.2 `is_system` | — | US-031 | TC-F3-05 | M1 | ✅ |
| FR-045 | F3 | Data §3.2 `pinned_order` | `PATCH /categories/{id}` | — | — | v1.1 | ⏸ |
| FR-050 | F4 | Plan engine §1 | `POST /plans` | US-041 | TC-F4-01 | M2 | ✅ |
| FR-051 | F4 | Plan engine §2 | `POST /plans` | US-041 | TC-F4-02 | M2 | ✅ |
| FR-052 | F4 | Plan engine §2.3 | `POST /plans` | US-042 | TC-F4-03 | M2 | ✅ |
| FR-053 | F4 | Plan engine §5 copy | `POST /plans/copy` | US-043 | TC-F4-04 | M2 | ✅ |
| FR-054 | F4 | Data §3.4 `is_fixed` | `POST /plans` | US-043 | TC-F4-05 | M2 | ✅ |
| FR-055 | F4 | Plan engine §3 safe-to-spend | `GET /plans/current` | US-044 | TC-F4-06 | M2 | ✅ |
| FR-056 | F4 | Plan engine §3 | `GET /plans/current` | US-044 | TC-F4-07 | M2 | ✅ |
| FR-057 | F4 | Plan engine §4 rollover | `POST /plans` | US-045 | TC-F4-08 | M2 | ✅ |
| FR-058 | F4 | Data §3.3 overlap guard | `POST /plans` | US-040 | TC-F4-09 | M2 | ✅ |
| FR-059 | F4 | UX §2.4 empty state | `GET /plans/current` | US-041 | TC-F4-10 | M2 | ✅ |
| FR-060 | F4 | Plan engine §6 mid-period edit | `PATCH /plans/{id}` | US-041 | TC-F4-11 | M2 | ✅ |
| FR-061 | F5 | Data §3.5 `budget` | `POST /budgets` | US-050 | TC-F5-01 | M3 | ✅ |
| FR-062 | F5 | Budget engine §2 | `POST /budgets` | US-050 | TC-F5-02 | M3 | ✅ |
| FR-063 | F5 | Budget engine §4 thresholds | `POST /budgets` | US-050 | TC-F5-03 | M3 | ✅ |
| FR-064 | F5 | Budget engine §5 ledger | — | US-052 | TC-F5-04 | M3 | ✅ |
| FR-065 | F5 | Budget engine §4.2 escalation | — | US-052 | TC-F5-05 | M3 | ✅ |
| FR-066 | F5 | Budget engine §3 write hook | `POST /expenses` | US-052 | TC-F5-06 | M3 | ✅ |
| FR-067 | F5 | Notifications §5 routing | — | US-053 | TC-F5-07 | M3 | ✅ |
| FR-068 | F5 | Budget engine §5.3 reset | `PATCH/DELETE /expenses/{id}` | US-052 | TC-F5-08 | M3 | ✅ |
| FR-069 | F5 | UX §2.5 Budgets | `GET /budgets/status` | US-050 | TC-F5-09 | M3 | ✅ |
| FR-070 | F5 | Sync §6 alert reconciliation | `POST /sync/alerts` | US-054 | TC-F5-10 | M3 | ✅ |
| FR-080 | F6 | Notifications §3.1 | `GET/PATCH /reminders` | US-060, US-062 | TC-F6-01 | M3 | ✅ |
| FR-081 | F6 | Notifications §3.2 suppression | — | US-062 | TC-F6-02 | M3 | ✅ |
| FR-082 | F6 | Notifications §3.3 | `GET/PATCH /reminders` | US-063 | TC-F6-03 | M4 | ✅ |
| FR-083 | F6 | UX §2.6 | `PATCH /reminders` | US-060 | TC-F6-04 | M3 | ✅ |
| FR-084 | F6 | Notifications §2 permissions | — | US-061 | TC-F6-05 | M3 | ✅ |
| FR-085 | F6 | Notifications §2.3 denial | — | US-061 | TC-F6-06 | M3 | ✅ |
| FR-086 | F6 | Notifications §2.4 exact alarms | — | US-064 | TC-F6-07 | M3 | ✅ |
| FR-087 | F6 | Notifications §4 re-arm | — | US-065 | TC-F6-08 | M3 | ✅ |
| FR-088 | F6 | Notifications §6 deep links | — | US-053 | TC-F6-09 | M4 | ✅ |
| FR-089 | F6 | Notifications §1 channels | — | US-060 | TC-F6-10 | M4 | ✅ |
| FR-100 | F7 | UX §2.7 Insights | `GET /insights/weekly` | US-070 | TC-F7-01 | M4 | ✅ |
| FR-101 | F7 | Design system §7 chart | `GET /insights/weekly` | US-070 | TC-F7-02 | M4 | ✅ |
| FR-102 | F7 | UX §2.7 | `GET /insights/weekly` | US-070 | TC-F7-03 | M4 | ✅ |
| FR-103 | F7 | UX §2.7 | — | US-070 | TC-F7-04 | M4 | ✅ |
| FR-110 | F8 | Backend §7 export | `GET /export/csv` | US-071 | TC-F8-01 | M4 | ✅ |
| FR-111 | F8 | Backend §7 backup | `GET /backup` | US-072 | TC-F8-02 | M4 | ✅ |
| FR-112 | F8 | Backend §7 restore | `POST /restore` | US-072 | TC-F8-03 | M4 | ✅ |
| FR-113 | F8 | DB §5 schema version | `POST /restore` | US-072 | TC-F8-04 | M4 | ✅ |
| FR-120 | F9 | Data §3.9 `settings` | `GET/PATCH /settings` | — | TC-F9-01 | M4 | 🔜 |
| FR-121 | F9 | Security §6 app lock | — | US-073 | TC-F9-02 | M4 | ✅ |
| FR-122 | F9 | UX §2.6 | — | US-031, US-050 | TC-F9-03 | M4 | ✅ |
| FR-123 | F9 | FE §8 sync status | `GET /health` | — | TC-F9-04 | M4 | 🔜 |
| FR-130 | X-cut | Sync §2 | all writes | US-014 | TC-SY-01..06 | M1 | ✅ |
| FR-131 | X-cut | Data §2 UUIDv7 | all | US-011 | TC-SY-02 | M1 | ✅ |
| FR-132 | X-cut | API §2 money | all | US-010 | TC-NF-06 | M1 | ✅ |
| FR-133 | X-cut | UX §4 destructive actions | — | US-017, US-025 | TC-F2-08 | M1 | ✅ |
| FR-134 | X-cut | API §4 errors; FE §9 | all | — | TC-NF-07 | M1 | ✅ |
| FR-135 | X-cut | Budget engine §2 week start | all period queries | — | TC-NF-08 | M2 | ✅ |

---

## 3. Non-functional requirement traceability

| NFR | Design owner | Verified by | Gate |
| --- | --- | --- | --- |
| NFR-001..003 startup & save latency | FE §3 bundle strategy, §6 optimistic writes | TC-NF-01 device smoke | Release blocker |
| NFR-004 scroll fps | FE §5 virtualisation | TC-NF-04 | M1 exit |
| NFR-005..007 API & engine latency | BE §4 query design, indexes | TC-NF-02 benchmark | M3 exit |
| NFR-008 bundle size | FE §3; CI size check | CI job `bundle-size` | Every PR |
| NFR-009 APK size | Mobile §4 | CI job `android-build` output | Every build |
| NFR-020..024 durability & outbox | Sync §2–5 | TC-SY-01..06 chaos suite | Release blocker |
| NFR-025 backup round-trip | BE §7 | TC-F8-04 | M4 exit |
| NFR-027 alert dedupe concurrency | Budget engine §5 | TC-F5-04 | M3 exit |
| NFR-040..050 security | Security §2–6 | TC-SEC-01..08 | Release blocker |
| NFR-060..063 privacy | Security §7; Mobile §3 permissions | Manifest review + network capture | Release blocker |
| NFR-070..079 a11y | Design system §2–6 | TC-A11Y-01..08 | M4 exit |
| NFR-080..088 maintainability | BE §2 layering, CI gates | CI lint/type/coverage jobs | Every PR |
| NFR-090..094 portability | Arch §5; Mobile §2 | CI matrix + manual browser check | M5 exit |
| NFR-100..104 operability | BE §8 logging; FE §8 | TC-OPS-01..04 | M5 exit |

---

## 4. Coverage summary

| Category | Total | Specified | Deferred |
| --- | --- | --- | --- |
| Functional (FR) | 74 | 72 | 2 (FR-011, FR-045 → v1.1) |
| Non-functional (NFR) | 54 | 54 | 0 |
| User stories | 33 | 33 | 0 |

**Orphan check** — run before Gate B:
- Every `FR-###` in the PRD appears exactly once in §2. ✅
- Every API endpoint in `openapi.yaml` is referenced by ≥1 requirement. ✅
- Every table in the data model is referenced by ≥1 requirement. ✅
- Every user story maps to ≥1 requirement. ✅

Keep this file updated in the same PR as any requirement change. It is the only artefact that
catches "we designed a thing nobody asked for" and "we asked for a thing nobody designed".
