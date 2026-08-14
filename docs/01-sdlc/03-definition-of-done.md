# Definition of Ready / Definition of Done

**Doc ID:** SDLC-003 · **Owner:** Yogin Parmar · **Status:** Approved · **Version:** 1.0

These are checklists, not aspirations. An item that fails one line is not done — it is
"nearly done", which is a state that does not exist on the board.

---

## 1. Definition of Ready (DoR) — a story may enter `In Progress`

- [ ] Written as a user story with a clear actor, action and benefit
- [ ] Has a stable `US-###` ID and links to at least one `FR-###`
- [ ] Acceptance criteria written in Given/When/Then, each one observable from the UI or API
- [ ] Offline behaviour stated (what happens with no network — for every write)
- [ ] Affected API endpoints identified, and they exist in `openapi.yaml`
- [ ] Affected tables/fields identified; a migration is needed → yes/no
- [ ] Estimated at ≤8 ideal hours (larger → split before starting)
- [ ] Dependencies are `Done`, not "in progress"
- [ ] Design decided: which screen, which component, what the empty and error states look like

---

## 2. Definition of Done — story level

### Code
- [ ] Implements every acceptance criterion, with nothing extra added opportunistically
- [ ] Backend: business logic in `services/`, routers stay thin, no logic in `main.py`
- [ ] Frontend: feature code under `src/features/<feature>/`; shared UI only if reused twice
- [ ] No `TODO` left without a linked issue number
- [ ] No new dependency without a justification in the PR body

### Quality gates
- [ ] `ruff check` and `mypy app` clean (backend)
- [ ] `eslint` and `tsc --noEmit` clean (frontend)
- [ ] Unit tests added for the new logic; **every acceptance criterion maps to at least one test**
- [ ] Integration test added if the story crosses the API boundary
- [ ] Coverage did not drop; backend `services/` ≥85%
- [ ] CI green on the PR

### Behaviour
- [ ] Works with the network disabled (writes queue, reads serve from cache)
- [ ] Error state designed and implemented — not a raw exception string on screen
- [ ] Empty state designed and implemented
- [ ] Loading state does not shift layout
- [ ] Touch targets ≥44×44 dp; contrast ≥4.5:1; works in light and dark

### Native (only if the story touches `src/native/`, plugins, or permissions)
- [ ] Verified on a real Android device, not only the emulator
- [ ] Permission-denied path handled with a non-blocking, non-nagging fallback
- [ ] Behaviour verified after force-stop and after device reboot (for anything scheduled)

### Documentation
- [ ] `openapi.yaml` updated and matches the implementation
- [ ] Relevant `docs/` page updated in the same PR
- [ ] Traceability matrix row updated with the test case ID
- [ ] `CHANGELOG.md` entry under `Unreleased`

---

## 3. Definition of Done — milestone level

- [ ] Every story in the milestone meets story-level DoD
- [ ] The milestone's exit criteria in [10-delivery/01-roadmap-and-milestones.md](../10-delivery/01-roadmap-and-milestones.md) are met
- [ ] Full regression pass of [09-quality/02-test-cases.md](../09-quality/02-test-cases.md)
- [ ] Device smoke suite passed on a physical phone
- [ ] A debug APK built **by CI** (not locally) installs and runs
- [ ] Backup export produced and successfully restored into a clean database
- [ ] Retro written into the milestone issue
- [ ] Backlog re-ranked with anything learned

---

## 4. Definition of Done — release (tagged version)

- [ ] Milestone DoD met for every milestone in the release
- [ ] Version bumped consistently: `package.json`, `backend/app/core/version.py`,
      Android `versionName` / `versionCode`
- [ ] Tag pushed (`vX.Y.Z`) and the release workflow produced a **signed** APK
- [ ] The signed APK installed on a clean device profile and used to log a real expense
- [ ] Release notes generated from Conventional Commits and edited for humans
- [ ] Database backup taken immediately before any production migration
- [ ] Rollback path confirmed (previous APK still available on the Releases page)

---

## 5. Bug-specific DoD

- [ ] Root cause written in the issue in one sentence — not just the fix
- [ ] A regression test exists that **fails before the fix and passes after**
- [ ] Checked whether the same class of bug exists elsewhere in the codebase
- [ ] Severity re-confirmed after the fix; if it was `s1`, note what would have caught it earlier

---

## 6. Spike-specific DoD

- [ ] Timebox respected (state it up front; stop when it expires, even unfinished)
- [ ] A written conclusion in the issue: what was learned, and the recommendation
- [ ] All throwaway code deleted, or explicitly promoted with a follow-up story
- [ ] If it settles an architectural question → an ADR is added
