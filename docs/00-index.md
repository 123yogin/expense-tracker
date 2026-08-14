# Documentation Index

**Project:** Paisa — minimal daily expense tracker
**Owner:** Yogin Parmar (product owner, engineer, and sole user)
**Doc set version:** 1.0 · **Last updated:** 2026-08-14

---

## How to read this doc set

These documents are ordered the way the work happens. Picking this up cold, read in this order
and stop when you have enough to start:

1. **[02-requirements/01-vision-and-brd.md](02-requirements/01-vision-and-brd.md)** — why this exists, what "done" means.
2. **[02-requirements/02-prd.md](02-requirements/02-prd.md)** — the product, feature by feature, with acceptance criteria.
3. **[03-design/01-system-architecture.md](03-design/01-system-architecture.md)** — how the pieces fit, and every decision record.
4. **[03-design/02-data-model.md](03-design/02-data-model.md)** — the tables. This is the spine of the system.
5. **[04-api/02-api-reference.md](04-api/02-api-reference.md)** — the contract between frontend and backend.
6. Then build, following **[10-delivery/01-roadmap-and-milestones.md](10-delivery/01-roadmap-and-milestones.md)**.

---

## Full contents

### 01 — SDLC & process
| Doc | Purpose |
| --- | --- |
| [01-sdlc-plan.md](01-sdlc/01-sdlc-plan.md) | Lifecycle model, phases, gates, artefacts per phase |
| [02-ways-of-working.md](01-sdlc/02-ways-of-working.md) | Branching, commits, PRs, issues, cadence |
| [03-definition-of-done.md](01-sdlc/03-definition-of-done.md) | DoR / DoD checklists per work-item type |

### 02 — Requirements
| Doc | Purpose |
| --- | --- |
| [01-vision-and-brd.md](02-requirements/01-vision-and-brd.md) | Problem, goals, success metrics, scope boundary |
| [02-prd.md](02-requirements/02-prd.md) | Feature specs F1–F10 with acceptance criteria |
| [03-user-stories.md](02-requirements/03-user-stories.md) | Epics → stories with Gherkin acceptance tests |
| [04-non-functional-requirements.md](02-requirements/04-non-functional-requirements.md) | Performance, reliability, security, a11y budgets |
| [05-requirements-traceability-matrix.md](02-requirements/05-requirements-traceability-matrix.md) | Requirement → design → API → test → milestone |

### 03 — Design
| Doc | Purpose |
| --- | --- |
| [01-system-architecture.md](03-design/01-system-architecture.md) | Context, containers, components, ADR-001..011 |
| [02-data-model.md](03-design/02-data-model.md) | ERD, table-by-table schema, indexes, invariants |
| [03-ux-flows-and-wireframes.md](03-design/03-ux-flows-and-wireframes.md) | Screen map, wireframes, interaction rules |
| [04-notifications-and-reminders.md](03-design/04-notifications-and-reminders.md) | Notification taxonomy, scheduling, permissions, Android 14 |
| [05-budget-and-plan-engine.md](03-design/05-budget-and-plan-engine.md) | Period maths, envelopes, safe-to-spend, threshold logic |
| [06-offline-and-sync.md](03-design/06-offline-and-sync.md) | Outbox pattern, idempotency, conflict resolution |

### 04 — API
| Doc | Purpose |
| --- | --- |
| [01-api-design-guide.md](04-api/01-api-design-guide.md) | Conventions: money, time, errors, pagination, versioning |
| [02-api-reference.md](04-api/02-api-reference.md) | Every endpoint with request/response examples |
| [openapi.yaml](04-api/openapi.yaml) | Machine-readable spec — source of truth for the client |

### 05 — Backend
| Doc | Purpose |
| --- | --- |
| [01-backend-design.md](05-backend/01-backend-design.md) | Layering, dependency rules, error handling, jobs |
| [02-project-structure.md](05-backend/02-project-structure.md) | File-by-file map with responsibilities |
| [03-database-and-migrations.md](05-backend/03-database-and-migrations.md) | SQLite config, Alembic workflow, backup/restore |

### 06 — Frontend
| Doc | Purpose |
| --- | --- |
| [01-frontend-design.md](06-frontend/01-frontend-design.md) | State strategy, routing, data flow, offline UX |
| [02-component-inventory.md](06-frontend/02-component-inventory.md) | Every component, its props and owner feature |
| [03-design-system.md](06-frontend/03-design-system.md) | Tokens, type scale, spacing, colour, dark mode |

### 07 — Mobile
| Doc | Purpose |
| --- | --- |
| [01-capacitor-setup.md](07-mobile/01-capacitor-setup.md) | Capacitor install, config, plugins, permissions |
| [02-android-build-and-release.md](07-mobile/02-android-build-and-release.md) | Keystore, signing, versioning, APK vs AAB |

### 08 — DevOps
| Doc | Purpose |
| --- | --- |
| [01-cicd-github-actions.md](08-devops/01-cicd-github-actions.md) | All workflows, secrets, caching, release automation |
| [02-environments-and-config.md](08-devops/02-environments-and-config.md) | Env matrix, every config var, secret handling |
| [03-deployment-runbook.md](08-devops/03-deployment-runbook.md) | First run, release, rollback, backup, disaster recovery |

### 09 — Quality
| Doc | Purpose |
| --- | --- |
| [01-test-strategy.md](09-quality/01-test-strategy.md) | Test pyramid, tooling, coverage gates, CI wiring |
| [02-test-cases.md](09-quality/02-test-cases.md) | Concrete cases per feature incl. edge cases |
| [03-security-and-privacy.md](09-quality/03-security-and-privacy.md) | Threat model, auth, data-at-rest, dependency policy |

### 10 — Delivery
| Doc | Purpose |
| --- | --- |
| [01-roadmap-and-milestones.md](10-delivery/01-roadmap-and-milestones.md) | M0–M5 with exit criteria and estimates |
| [02-backlog.md](10-delivery/02-backlog.md) | Ordered, estimated ticket list ready to paste into Issues |
| [03-risk-register.md](10-delivery/03-risk-register.md) | Risks, likelihood/impact, mitigation, trigger |

---

## Conventions used across these docs

- **Requirement IDs** — `FR-###` functional, `NFR-###` non-functional, `F#` feature, `US-###` story,
  `TC-###` test case, `ADR-###` decision. These IDs are stable; the traceability matrix depends on them.
- **Money** is always an **integer count of minor units** (paise). Never a float. See
  [04-api/01-api-design-guide.md](04-api/01-api-design-guide.md).
- **Timestamps** are UTC ISO-8601 with `Z`. **Dates a user sees** (`spent_on`, `period_start`) are
  local calendar dates with no timezone — "what day did I spend this" is a human question, not a UTC one.
- **Periods** are inclusive on both ends: a Mon–Sun week is `2026-08-10 .. 2026-08-16`.
- **MoSCoW** priorities: `MUST` / `SHOULD` / `COULD` / `WON'T (this release)`.
- Anything marked **`DECISION`** is settled; reopen it only with a new ADR in
  [03-design/01-system-architecture.md](03-design/01-system-architecture.md).
