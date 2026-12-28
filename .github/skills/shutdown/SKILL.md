---
name: shutdown
description: 'Use only when the user ends the session (/shutdown [full]) — never at the end of a task, PR or branch, and never offered unprompted. Asks to push, files findings, writes the session record, then commits and pushes that record alone.'
---

# Shutdown

An **end-of-session hand-off**: write down what happened, file what was discovered, and leave a pointer the
next session can pick up. It closes the loop `/initialize` opens.

**It exists because findings evaporate.** A finding that reaches the screen and not the tracker gets
re-discovered later at full cost, with a person as the transport every time.

**It asks to push what exists only on this PC** (0.241.0). Step 1 looks for it across every local branch, worktree
and stash, and Step 3b asks before the record is written. Only a branch the user said yes to is pushed.

**On its own it commits its own files and nothing else** (0.190.0). A session record is not a code change, so it lands on the
default branch (or the integration branch a project names, Step 1), where the next session looks first: Step 4 writes in a temporary worktree on a session branch cut from
it, and Step 6 commits and pushes **only the files this skill wrote**, and the pages the project's own command rebuilds from
the tracker (Step 4 (f)). The session's own branches and its
uncommitted work are touched only by Step 3b, on the user's yes. **Never force-push, never merge another branch, never
open or merge a pull request, never commit a file this skill did not write without that yes.** That limit is an instruction, not a structural guarantee: the shell
this skill needs for `git log` can do all of it.

**The command blocks are written for Git Bash**, which Git for Windows ships. Each block stands alone: a value one
block prints (the default branch, the worktree path) goes into the next as **literal text you type**, shown as
`<default>` and `<worktree>` — the shell keeps no variable from one call to the next, and an empty one makes git act
on the session's own checkout. A session with only PowerShell runs each block as
the `work-while-waiting` skill's section *A Git Bash block from PowerShell*, in the folder beside this one, shows: from
a file, never with `-c`. With no Git Bash, say which step could not run; do not improvise it.

## Modes — light and full (0.205.0)

Read the text after the skill's name for a mode word: `/shutdown full` → **full**. Nothing, or anything else →
**light**, the run described below. A request in plain words (*"full shutdown"*, *"shut down and tidy up"*) is the
word; a missing one never is.

| invocation | Steps 0–6 (the record) | Step 1c (tidy-up check) | Step 7 (tidy-up) |
|---|---|---|---|
| `/shutdown` | run | run, read-only | **not run**: Step 6's report names what it would do |
| `/shutdown full` | run | run, read-only | run, each part on the user's yes |

Light is the default because Step 7 can take long: a changelog or map rebuilt from history, a triage asked verdict by
verdict. **Full changes nothing in Steps 0–6**: the record is written and landed exactly as in a light run, and
Step 7 starts only after it has landed.

Sibling: `/initialize`.

---

## When this runs — and when it does not

**Once per session, when the user ends the session.** Not at the end of a task, not on a merged PR, not on a
closed branch — those are the `list_pending_work` rule's trigger: list what is pending and carry on.

**The discriminator has to be answerable at the moment it fires, which rules out the obvious one.** *"Am I
stopping work here?"* is not answerable then: at the end of the first of four things the user came to do,
the honest answer is *I do not know — they have not said*, and that is exactly the moment this skill
misfires. The evidence you
actually hold is whether **the user said so**. The boundary is theirs, not yours — **the session ends when
the user ends it.**

**"The user said so" still needs one distinction, and it is the one that misfires:** *"done with this"* is
not *"done for today"*. *"Ok, we're finished — wrap it up"* after the first of four things satisfies "the
user said so" completely and is still the wrong trigger. If what they ended is a **task** and there is more
on the table, that is `list_pending_work` again. **Genuinely ambiguous → ask, in one line, before writing
anything** — never guess toward the branch that writes files.

The corollary, in these words: **if you are wondering whether to run `/shutdown`, the answer is no.** It is
**invoked, not proposed** — do not offer it at the end of a unit of work.

**And if you are already reading this on a task boundary, STOP HERE — do not continue to Step 0.** Write
nothing: no session record, no tracker append, no `RESUME.md`. Say in one line that `/shutdown` was reached
at the end of a unit of work rather than a session, give `list_pending_work`'s answer instead — what is
pending — and hand back. A section that only *describes* the boundary cannot enforce it; this sentence is
the enforcement.

**What an early run costs**, since the failure is quiet: another dated record under `docs/sessions/`, a
second append into the tracker, and `RESUME.md` overwritten with a **narrower** slice of the session than the
previous run held — so the next `/initialize` picks up the smaller hand-off.

**Step 4a's same-day `-2` suffix is not a licence for this, and the distinction is per *session*, not per
day.** Two genuine sessions in one day is normal — that is exactly what Step 4a exists for. Two records for
**one** session is the misfire, and the suffix only keeps them from colliding on disk; it never made the
second one correct.

---

## Now read the steps

**Only when the user ended the session** (above): read `references/steps-gather.md`, in this skill's own folder, to its end and follow Steps 0
to 3b. It then sends you to `references/steps-write.md` for Steps 4 to 7 (0.298.0). This page holds none of the steps: a record
written from it alone is a guess. If the tool returns only part of a file, read on from there. **A file missing or unreadable →
say so, write nothing, and name the fix: a re-delivery of the packet.**

**This text back in your context after a compaction is no request to run it again.** Claude Code puts a used skill's opening back
every time; the user's own words start a run.
**If the compaction came in the middle of a run** (the record is not landed and reported yet), the steps did not come back with
this page: read the steps file for the step you were in again **before your next action**, never go on from the summary alone. Then see what
the run already made: `git worktree list` and `git branch --list "docs/session-*"`. A session worktree or branch of this run is
used again, never made a second time; one you cannot tell is this run's is named to the user, not touched.
