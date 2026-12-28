# `compaction_stop` — rationale

Moved verbatim out of the `compaction_stop` rule (both mirrors) at 0.105.0, to keep the instruction files every session loads under Claude Code's total limit. **The rule file is what governs**; read this for why it exists and how it composes with the rules around it.

## Why

A context reset is goal-oriented: it preserves planned tasks and next steps but discards conversational
state — including "do not proceed." Making halt state file-based is the only reliable fix. Pairs with
`write_for_the_reader`'s hand-off stop (obligation 5, formerly `agent_handoff`), `list_pending_work` (surface what's pending), and `focus_mode`
(a task paused by a mid-task interruption is one kind of halt state to persist before a reset).

## The `subject` slot (0.117.0)

Added to settle a collision with `no_personal_data_recorded` (review O4): a pause note about a real person
either named them — a forbidden write — or pointed at nobody, which is the failure this rule exists to
prevent. The slot carries the record's key instead, which resumes the task without holding the person. It is
optional because most paused work has no subject; `/shutdown`'s PAUSED block and the session docs copy the
line verbatim, and `/initialize` matches on the word `PAUSED`, not the full shape.

## When it fires (0.139.0)

The trigger moved from *"before an action that resets the context"* to *the moment work pauses*. The old
wording could fire only when the agent itself started the reset: a user's `/compact` or `/clear`, an
automatic compaction, or a Copilot context reset gives the model no turn first, so the line it was meant
to write was never written. Found in the library's 0.139.0 review of public skill libraries — the
planning-with-files project keeps its plan state current on disk for the same reason. A reset or handoff
the agent starts itself keeps a check, so the old moment is still covered.

## Moved out of the rule in 0.215.1

These sentences were in the always-loaded rule until 0.215.1. They moved here verbatim to keep the delivered instructions under the 100,000-character budget (`TODO.md` S2026-11-20-7); the rule keeps the trigger and the decision.

Halt state ("do not resume X", "blocked on Y") is
conversational and does **not** survive a reset, and **you get no turn before one**: a user's `/compact` or
`/clear`, an automatic compaction, or a Copilot context reset arrives without warning.

## Paused by its commits (0.216.0)

A field session (2026-12-02) held a branch with a `PAUSED` memory note, then pushed two other branches built on
its commits. It checked the hold by branch name only, so the paused commits reached the remote and stayed there for
about ten minutes before the user had both branches deleted. The note said to check the hold before any push, but not
how. Git moves commits, not names: a push, merge or rebase of any ref that contains paused commits carries them, and a
branch cut from the paused one before its last commit carries some of them too. So the test asks whether the ref
and the paused branch share a commit the default branch does not have: `git merge-base <paused> <ref>`, then
`--is-ancestor` of that against the default branch. Exit 1 means they do. Testing the paused tip directly
(`--is-ancestor <paused> <ref>`) misses that early branch-off and fires on every ref when the paused branch has no
commits of its own; both were measured in a scratch repository on 2026-12-03. An exit other than 0 or 1 (an
unknown name made it exit 129 in that test) is a check that did not run, never a clear. **Known limit:** a cherry-picked or rebased copy
of a paused commit has a new sha and passes; `git cherry <default> <ref>` lists such copies when that matters.
The incident details (the by-name check, about ten minutes on the remote) are from the field session's own report,
relayed by the coordinator session on 2026-12-03.

## Moved out of the rule in 0.320.0

Verbatim, to make room in the always-loaded text (issue #775). The `PAUSED:` line already holds the name, the reason and "do not resume":

- the user's last instruction may have been to pause it. Ask: "the
summary shows <task> as next — continue with that, or is something else first?"
- **Writing a handoff summary?** Include an explicit paused-work section for any halted task (name · status ·
"do not resume without confirmation").

## A skill run the user started goes on (0.320.0)

The rule asked before resuming anything after a reset, while `/initialize` says to "go on from the step you were in" when a compaction
cuts it in the middle. The contradiction check of 2026-12-27 named the pair, and the user decided: a skill run they started and did not
stop goes on without a question. Everything else a summary names as next is still confirmed, and a `PAUSED:` item stays paused.
