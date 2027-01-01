---
name: housekeeping
description: Use when asked for housekeeping, a cleanup, a workspace or tracker health check — audits git state, worktrees, to-do lists, their order, instruction files; reports unless asked to act.
---

# Workspace Housekeeping

Run a health check on the project and fix what is safe to fix. Work through the steps in order.

> **Scope note:** this skill does tool-agnostic git + list hygiene only. If the project adds its own
> session-log, spec-index, or changelog/version files, extend the relevant step to cover them — **and when
> you do, self-test the check you added against something it should catch.** Two downstream projects
> extended this skill with steps whose "nothing found" output was byte-identical to "the check is broken",
> and both reported a clean pass for an unknown number of runs. See the `report_what_you_examined` rule.

**The command blocks are written for Git Bash**, which Git for Windows ships. A session with only PowerShell runs
each block unchanged as the `work-while-waiting` skill's section *A Git Bash block from PowerShell*, in the folder beside this one, shows: from
a file, never with `-c`. With no Git Bash,
say which checks could not run; do not improvise them. **A value one block prints goes into a later block as text
you type**, shown in angle brackets: the shell keeps no variable from one call to the next.

## Modes — what a bare run does, and what it does NOT do

Read the text after the skill's name in the user's message for a mode word (`/housekeeping archive` → `archive`).
**If there is none, you are in the default mode** — the destructive work is opt-in, and a missing argument must never be read as
permission to sweep.

| invocation | Steps 1–4 | Step 5 (triage, incl. 5f; 5g, the importance, only in `triage`) | Step 6 (archive) |
|---|---|---|---|
| `/housekeeping` | run | **report candidates only** | **report candidates only** |
| `/housekeeping triage` | run | run | report candidates only |
| `/housekeeping archive` | run | run | run |

**Step 4 always runs in full, 4d included** — it is read-only, and it is what Steps 5 and 6 work
from. Only the adjudicating steps are opt-in. **4e is its one question** (0.318.0): a tracker too large to read in one pass is measured, and the user is asked what
to do. Nothing is changed before the answer.

A request in plain words — *"housekeeping, and archive the finished items"* — is the argument. The mode
words are a convenience, not a grammar.

**Steps 5 and 6 edit the project's highest-blast-radius file, and Step 6 moves history.** That is why they
are not in the routine run: a gate that fires on every tidy-up is a gate that gets clicked through.
**5f raises that ceiling again** — it edits the *rules themselves*, and a wrongly narrowed rule stops
loading with no error anywhere. Same reasoning, one step further: it is opt-in, and it is confirmed
per-rule rather than applied in a batch.

**Branch first, and the check belongs HERE — not at Step 7.** `branch_before_edit` fires at the **first file
change**, and in a triage or archive run that is Step 5, not the commit step. Before the first edit in either
step, or for an answer to 4e, verify the current branch is not the protected/primary one and create `housekeeping-YYYY-MM-DD` if it
is. Reaching Step 7 and branching there would be a gate that fires after the act it guards.

## Now read the steps

Read `references/steps-check.md`, in this skill's own folder, to its end and follow Steps 1 to 4, then 7 and 8. **Only in a triage or
archive run, or for what the user picks in 4e,** it sends you to `references/steps-triage.md` for Steps 5 and 6 (0.306.0). This page holds none of the steps: a
report written from it alone is a guess. If the tool returns only part of a file, read on from there. **A file missing or unreadable → say so,
change nothing, and name the fix: a re-delivery of the packet.**

**This text back in your context after a compaction is no request to run it again.** Claude Code puts a used skill's opening back
every time; the user's own words start a run.
**If the compaction came in the middle of a run** (the report is not given yet), the steps did not come back with this page: read the
steps file for the step you were in again **before your next action**, never go on from the summary alone. Then see what the run already
changed: `git status --short`, `git branch --list "housekeeping-*"`, and `git log --oneline -5` for a `docs: housekeeping` commit of this run. A verdict counts as confirmed only if the user's yes to it is in your
context; ask again for any other.

## Related

Surfaces the same pending/uncommitted state the `list_pending_work` rule expects you to report instead of
asking "what's next?", audits the file the `note` skill writes to, and performs the **archive sweep** that
`/shutdown` names as out of its own scope. `/initialize` counts these same lists read-only at session
start; this skill is the only one that removes anything from them.

**§4d and §5f are the only steps that ACT on the instruction files' size and scope** (6f's split adds one line to `AGENTS.md`). `/shutdown` Step 5 and a delivery's
Verify step now **measure** the same two numbers and point here, but neither narrows a scope or trims a file
— so if a measurement turns up an overrun, this is where it gets resolved. That is also why §4d
runs on a bare invocation: the other measurements only report, so an opt-in step here would leave every
overrun reported and none resolved.
