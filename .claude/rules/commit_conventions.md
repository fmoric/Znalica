---
paths:
  - "**"
---

# Commit Conventions

## Rule

**Applies when this project uses git.**

**Look first.** A commit format named in `AGENTS.md` or `CONTRIBUTING.md` wins. Otherwise, before your first commit,
read the recent subjects (`git log -20 --format=%s`). A consistent style other than the one below (a ticket prefix,
`[Area] Subject`) → **ask** which to use, never switch it silently, and offer to record the answer in `AGENTS.md`.
Mixed or no history → the format below.

**Conventional Commits**: `<type>(<scope>): <subject>`. Type: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`,
`perf`, `build` or `ci`. Scope: optional, the area touched. Subject: imperative mood, lower case, no trailing period,
≤ ~72 characters. A breaking change: `!` after the type/scope.
