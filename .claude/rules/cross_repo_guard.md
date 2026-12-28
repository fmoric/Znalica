---
paths:
  - "**"
---

# Cross-Repo Task Guard

## Rule

**Applies only when this project is a git repository.**

When a task contains a file path outside the current session's git root, **STOP immediately** — before
planning, exploration, or any tool calls — and ask which repository the work should land in: that one, or this
one with that path read as a guide.

Proceed only once the user names the target repo explicitly; "yes" or "proceed" does not count.

## What this covers

**The trigger is where the path LANDS, not how it is written.** Resolve it against the working directory, never by
pattern-matching the string ("starts with a drive letter or `/`", "contains `..`"): it fires when it lands outside the
git root, such as another repo on the same drive or `../other-repo/config.md`. Resolving is reading, not starting the
work. Where a path does not resolve on sight, run the read-only `git rev-parse --show-toplevel` — **never guess to
skip it** — and stop and ask on its answer.

It does not fire for a path that **resolves** inside the git root (`src/../docs/x.md`), or for explicit lookup-only path
flags passed to tools.

## Git operations outside the current repo are always blocked without confirmation

Even after that answer, any `git add`, `git commit`, `git checkout -b`, or `git push` outside the session's
git root needs a second explicit confirmation, naming the repository and branch.

**A linked worktree of this same repository is not another repository** (`git rev-parse --git-common-dir` there
names this one): the `shutdown` skill's temporary worktree does not fire this.
