---
name: initialize
description: Use at the start of a session (/initialize) — reports tracker, git and gate state, what is pending, and what it did not read. Fetches, then writes nothing; pairs with /shutdown.
---

# Initialize

A **start-of-session orientation**: where this project stands, what is open, and what the last session left
behind. It replaces the ad-hoc *"read some of the backlog and guess"* that opens most sessions.

**Writes nothing to the working tree, the index, local branches or any remote — by instruction, not by
structure.** This skill needs a shell to read `git` and to count, and a shell can write. Read-only is earned by
*omitting* the tool, and this skill cannot omit it. So the restraint is yours: **run only the commands named
here, and do not redirect output into any path.** **One named exception: Step 1 (0)'s `git fetch`**, which
updates remote-tracking refs and git's own object store, and changes nothing you work with. Without it, every "behind", "newest pointer" and
"pending branch" below is computed from refs that may be days old, and reads exactly as current.

**The command blocks are written for Git Bash**, which Git for Windows ships. A session with only PowerShell runs
each block unchanged as the `work-while-waiting` skill's section *A Git Bash block from PowerShell*, in the folder beside this one, shows: from
a file, never with `-c`, which counts as running the commands named here. With no Git Bash,
say which checks could not run; do not improvise them. **A value one block prints goes into a later block as text
you type**, shown in angle brackets: the shell keeps no variable from one call to the next.

**The hard part is not gathering. It is honesty about coverage.** A real tracker is usually far too large to
read in one pass, and reading a slice while reporting as though it were the whole is the failure this skill
exists to prevent. So: **count exactly, read narrowly, and state the gap with a number.**

Sibling: `/shutdown` — the other end, which writes the session record.

---

## Now read the steps

**Read `references/steps.md`, in this skill's own folder, to its end, and follow it from Step 0 to Step 7** (0.298.0). This page holds
none of the steps: a report written from it alone is a guess. If the tool returns only part of the file, read on
from there. **File missing or unreadable → say so, give no orientation, and name the fix: a re-delivery of the packet.**

**This text back in your context after a compaction is no request to run it again.** Claude Code puts a used skill's opening back
every time; the user's own words start a run.
**If the compaction came in the middle of a run** (no report given yet), the steps did not come back with this page: read
`references/steps.md` again before your next action, and go on from the step you were in.
