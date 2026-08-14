# Ways of Working

**Doc ID:** SDLC-002 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

---

## 1. Branching model

**`DECISION`: Trunk-based with short-lived branches.** GitFlow is overhead for a solo repo.

```
main ─────●────────●────────●────────●──────▶  always releasable, protected
           \      /          \      /
            feat/US-012       fix/alert-dedupe
```

| Branch | Naming | Lifetime |
| --- | --- | --- |
| `main` | — | permanent, protected, always green |
| Feature | `feat/US-012-quick-add-sheet` | ≤ 3 days |
| Fix | `fix/US-031-alert-fires-twice` | ≤ 1 day |
| Chore | `chore/bump-capacitor-7.2` | ≤ 1 day |
| Docs | `docs/api-reference-v1` | ≤ 1 day |

**Branch protection on `main`:** require PR, require CI to pass, no force-push, linear history.
Protect it even from yourself — it is the mechanism that makes CI meaningful.

---

## 2. Commits

Conventional Commits. The changelog and the release notes are derived from them.

```
<type>(<scope>): <imperative summary>

[optional body — the why, not the what]

Refs: US-012
```

**Types:** `feat` `fix` `docs` `refactor` `test` `chore` `perf` `build` `ci`
**Scopes:** `api` `db` `expenses` `plan` `budgets` `reminders` `ui` `native` `ci` `docs`

```
feat(expenses): add quick-add sheet with amount-first keypad

Logging was 5 taps via the full form. Amount-first with a sticky
last-used category brings the common path to 3.

Refs: US-012
```

Rules: imperative mood, no trailing period, ≤72-char subject. A commit that changes behaviour and
does not change a test is suspicious.

---

## 3. Pull requests

Even solo. A PR is the artefact that forces you to read your own diff.

**Template** (`.github/pull_request_template.md`):

```markdown
## What
One-line summary.

## Why
Links to US-### / FR-###.

## How
Notable decisions or trade-offs.

## Verification
- [ ] Unit tests added/updated
- [ ] Ran locally: <command>
- [ ] Device smoke (if it touches native/notifications)

## Docs
- [ ] Docs updated, or: not applicable because <reason>
```

**Review rule for a solo dev:** open the PR, then walk away for at least ten minutes before
reading the diff. You will catch things you cannot see while still holding the intent in your head.

**Merge strategy:** squash-merge. The PR title becomes the commit message, so it must be a valid
Conventional Commit.

---

## 4. Issues

Every unit of work is an issue. Two templates, both in `.github/ISSUE_TEMPLATE/`.

**Story** — user-facing behaviour:
```
Title: US-0XX — <capability in user language>
Labels: type:story, area:<...>, milestone:M<x>
Body: story statement, acceptance criteria (Gherkin), notes, estimate
```

**Bug** — something that behaves wrong:
```
Title: <observed wrong behaviour>
Labels: type:bug, severity:<s1|s2|s3>, area:<...>
Body: steps, expected, actual, environment (web/APK, Android version), evidence
```

**Label taxonomy:**
| Prefix | Values |
| --- | --- |
| `type:` | `story` `bug` `chore` `spike` `docs` |
| `area:` | `backend` `frontend` `native` `ci` `docs` `design` |
| `severity:` | `s1` (data loss / cannot log) · `s2` (feature broken, workaround exists) · `s3` (cosmetic) |
| `milestone:` | `M0`–`M5` |

**Severity policy:** an `s1` stops all other work. Losing a logged expense is the only truly
unacceptable failure in this product — everything else is an inconvenience.

---

## 5. Board

One GitHub Project with five columns:

`Backlog` → `Ready` → `In Progress` (WIP limit **1**) → `In Review` → `Done`

An item enters `Ready` only when it meets the Definition of Ready. This is what stops you from
starting work at 9pm and discovering at 11pm that you never decided how rollover works.

---

## 6. Cadence

| Ritual | When | Duration | Output |
| --- | --- | --- | --- |
| Milestone kickoff | Start of M(x) | 30 min | Stories moved to `Ready`, risks re-read |
| Daily check-in (self) | Each working session | 2 min | Pick exactly one card; note yesterday's blocker |
| Milestone review | End of M(x) | 30 min | Exit criteria checked; APK installed and used for a day |
| Retro | End of M(x) | 15 min | One thing to keep, one to change, written in the milestone issue |
| Backlog triage | Monthly | 20 min | Re-rank; delete anything you have not missed |

The monthly deletion pass matters more than the ranking. A backlog you never prune becomes a
guilt list rather than a plan.

---

## 7. Documentation discipline

- Docs live in `docs/`, in the same repo, changed in the same PR as the code they describe.
- If code and docs disagree, **the code is the bug** until you consciously decide otherwise —
  because the docs were reviewed and the code was typed.
- ADRs are append-only. Superseding an ADR means writing a new one that says
  `Supersedes ADR-00X` and setting the old one's status to `Superseded`.
- `openapi.yaml` is the API source of truth. CI diffs it against FastAPI's generated schema and
  fails on drift.

---

## 8. Working agreements (the ones that actually bind)

1. **`main` is always installable.** If it is not, that is the only thing being worked on.
2. **One card in progress.** Finishing beats starting.
3. **No feature without an acceptance criterion.** If you cannot write the criterion, you do not
   yet understand the feature.
4. **Log an expense in the real app every day from M1 onward.** Dogfooding is the requirements
   process for v1.1.
5. **Every friction you feel while using it becomes an issue that same day**, even a one-liner.
6. **No new dependency without justifying it in the PR body.** Bundle size is a feature here.
7. **Never commit a keystore, `.env`, or database file.** Enforced by `.gitignore` and a CI
   secret-scan step.
