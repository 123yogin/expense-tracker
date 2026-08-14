# SDLC Plan

**Doc ID:** SDLC-001 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

---

## 1. Lifecycle model

**`DECISION`: Iterative-incremental (Agile) with a documentation-first spine.**

Waterfall is wrong here — requirements will shift the moment you use the app for a week.
Pure "just build it" is also wrong, because this project has three runtimes (API, web, Android)
and a release pipeline; without written contracts you will rewrite the client three times.

The compromise this project runs on:

- **Requirements and design are written once, up front, and are cheap to amend.** They live in
  `docs/` next to the code, in Git, and change via PR.
- **Delivery is incremental** — six milestones (M0–M5), each producing something installable.
- **A milestone is not "done" because the code exists.** It is done when it passes the exit
  criteria in [03-definition-of-done.md](03-definition-of-done.md).

Team size is one. So the ceremonies are collapsed into checklists, not meetings.

---

## 2. Phases, activities and artefacts

| # | Phase | Key activities | Artefacts produced | Gate to exit |
| --- | --- | --- | --- | --- |
| 1 | **Requirements gathering** | Journal your own spending for 5 days; list frustrations; define the scope boundary | Vision/BRD, PRD, user stories, NFRs | Every MUST requirement has an ID and an acceptance criterion |
| 2 | **Analysis** | Model the domain; decide money/time representation; identify invariants | Data model, traceability matrix | ERD reviewed; no requirement lacks a table or field |
| 3 | **Design** | Architecture, API contract, UX flows, notification and budget engines | Architecture doc + ADRs, `openapi.yaml`, wireframes, engine specs | `openapi.yaml` validates; every screen mapped to endpoints |
| 4 | **Implementation** | Build per milestone, backend-first per vertical slice | Code, migrations, unit tests | CI green; DoD met per story |
| 5 | **Testing** | Unit → integration → E2E → device smoke on a real phone | Test strategy, test cases, CI reports | Coverage gates met; device smoke passed |
| 6 | **Deployment** | Tag → signed APK → GitHub Release; backend to host or local | CI/CD workflows, runbook | APK installs and runs offline on your device |
| 7 | **Maintenance & evolution** | Use it daily; log friction as issues; monthly triage | Backlog, risk register, changelog | — continuous — |

---

## 3. Phase 1 — Requirements gathering: how it was actually done

This is documented because it explains *why* the scope is what it is.

**Method:** self-ethnography + competitor teardown.

1. **Self-observation (the primary source).** The stated need, in the owner's words:
   *log every day expense, have the history, set the salary plan for the upcoming week, have the
   reminders and notification alerts on the budget I set — and make it very, very minimalistic.*
   That sentence decomposes into exactly five capabilities, which became F1–F5.

2. **Competitor teardown.** Mainstream trackers (Mint-likes, YNAB-likes, Wallet-likes) were
   assessed against one metric: **taps-to-log**. Findings that shaped the design:
   - Most apps cost 5–9 taps to record a coffee. Abandonment follows within about two weeks.
   - Bank-sync is the headline feature and the top source of breakage and privacy anxiety.
   - Budget alerts are usually *after the fact* ("you overspent"), which is useless.
   → Design responses: **3-tap logging**, **no bank sync at all**, **alerts at 80% before breach**.

3. **Budgeting method selection.** Envelope budgeting and zero-based budgeting share one
   principle — every unit of income gets a job — but envelope budgeting is the spending-side
   implementation, and it maps naturally onto *per-category weekly allocations*.
   **`DECISION`: weekly envelopes over a monthly zero-based budget**, because the stated need is a
   *salary plan for the upcoming week*, and a 7-day horizon gives feedback fast enough to change
   behaviour. Monthly budgets are supported as a secondary period type but are not the default.

4. **Elicitation techniques applied:** user-story writing, MoSCoW prioritisation, an in/out scope
   table, and a Kano-style sanity check (logging = basic expectation; the 80% pre-breach alert =
   delighter; charts = performance/indifferent → deferred).

**Output:** [02-requirements/01-vision-and-brd.md](../02-requirements/01-vision-and-brd.md) and
[02-requirements/02-prd.md](../02-requirements/02-prd.md).

---

## 4. Phase gates

A gate is a short checklist you answer honestly before spending effort on the next phase.

**Gate A — Requirements → Design**
- [ ] Every MUST feature has an `FR-###` ID and a testable acceptance criterion
- [ ] Out-of-scope list written down and non-negotiable for v1.0
- [ ] Success metrics defined and measurable without extra tooling

**Gate B — Design → Implementation**
- [ ] ERD covers every field named in the PRD, with no orphan tables
- [ ] `openapi.yaml` parses and covers every user action
- [ ] Notification permission and Android exact-alarm behaviour explicitly designed
- [ ] Offline behaviour specified for every write operation

**Gate C — Implementation → Release**
- [ ] CI green on `main`: lint, typecheck, unit, integration, build
- [ ] Coverage: backend services ≥85%, overall ≥70%
- [ ] Manual device smoke test passed ([09-quality/02-test-cases.md](../09-quality/02-test-cases.md) §Device smoke)
- [ ] Signed APK produced by the tag workflow, not from a laptop
- [ ] Backup/restore verified once against a real database file

---

## 5. Traceability

Every requirement carries an ID from creation to test. The chain is enforced by
[02-requirements/05-requirements-traceability-matrix.md](../02-requirements/05-requirements-traceability-matrix.md):

```
Business goal → FR-### → design section → API endpoint → test case ID → milestone
```

If a row in that matrix has a gap, either the requirement is unimplementable as written or the
design missed it. Both are cheap to fix on paper and expensive to fix in Kotlin.

---

## 6. Change control

Team of one, so this is lightweight but not absent:

| Change type | Process |
| --- | --- |
| Bug in existing behaviour | Issue → fix → test → merge. No doc change. |
| Clarification of a requirement | Edit the doc in the same PR as the code. Note it in the PR body. |
| New requirement inside the current milestone | Only if it removes work elsewhere. Otherwise → backlog. |
| Architectural change | New ADR appended to [03-design/01-system-architecture.md](../03-design/01-system-architecture.md). Never edit a past ADR — supersede it. |
| Scope addition to v1.0 | Requires explicitly cutting something else. Written in the backlog. |

**Scope-creep rule:** v1.0 ships with five features. If a sixth is added, one of the five is
deferred. This rule exists because "minimalistic" is the top-line requirement, and minimalism is
the first thing lost to good intentions.

---

## 7. Estimation and cadence

- **Unit of estimation:** ideal focused hours, Fibonacci-capped at 8h. Anything larger is split.
- **Cadence:** one milestone ≈ one to two weekends of evening work. See the roadmap for numbers.
- **WIP limit: 1.** One story in progress at a time. This is the single highest-leverage rule for
  a solo project.

---

## 8. Roles (all held by one person, worn deliberately)

| Hat | When you wear it | Responsibility |
| --- | --- | --- |
| Product Manager | Before a milestone | Guards scope, says no, owns the PRD |
| Architect | Start of a milestone | Owns ADRs, data model, API contract |
| Engineer | Most of the time | Implements, tests, keeps CI green |
| QA | End of every story | Runs the test cases, especially device smoke |
| Release manager | End of a milestone | Tags, verifies the APK, writes release notes |

Wearing them one at a time is the point. Do not architect while implementing.

---

## 9. Tooling

| Concern | Tool |
| --- | --- |
| Source control | Git + GitHub |
| Planning | GitHub Issues + one Project board (`Backlog / Ready / Doing / Review / Done`) |
| CI/CD | GitHub Actions |
| Backend quality | `ruff`, `mypy`, `pytest`, `pytest-cov` |
| Frontend quality | `eslint`, `tsc --noEmit`, `vitest`, `@testing-library/react` |
| E2E | Playwright (web build) + manual device smoke (APK) |
| API contract | `openapi.yaml` + FastAPI's generated schema, diffed in CI |
| Docs | Markdown in `docs/`, reviewed in the same PR as the code |
