# Changelog

All notable changes to this project are documented here.

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versioning: [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Entries are derived from Conventional Commits (see
[docs/01-sdlc/02-ways-of-working.md](docs/01-sdlc/02-ways-of-working.md) §2).

---

## [Unreleased]

### Added
- Complete SDLC documentation set in `docs/` — requirements, design, API contract,
  backend/frontend design, mobile build, CI/CD, quality and delivery plans (30 documents)
- `docs/04-api/openapi.yaml` — 26 endpoints, 43 schemas; the source of truth for the generated client
- Project scaffold: backend, frontend and CI directory structure
- GitHub Actions workflows: CI, Android debug APK, signed release, weekly security scan

### Notes
- No application code yet. Start at
  [docs/10-delivery/01-roadmap-and-milestones.md](docs/10-delivery/01-roadmap-and-milestones.md) — M0.

---

<!--
Template for each release:

## [1.0.0] - 2026-MM-DD

### Added
### Changed
### Fixed
### Removed
### Security
-->
