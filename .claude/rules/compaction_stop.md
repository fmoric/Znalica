---
paths:
  - "**"
---

# Persist Paused State When Work Pauses

**The moment work is paused or halted — the user stops it or says not to resume it, or it is blocked on
something outside your control — write it to disk.** Before a reset or a
handoff to a fresh session that you start yourself, check the line is there. Write it where the next
session will look — a task list, a notes file, or the plan/spec being worked; on a protected branch, outside
the repository: your memory index where the tool loads one into every session (Claude Code's `MEMORY.md`),
otherwise a notes file you name to the user in your reply. Say it is not in the repository, and delete the line
when the task resumes or ends (`branch_before_edit` still holds):

    PAUSED: <task> — subject: <record key> — <why it is stopped; what would unblock it>.
    Do NOT resume without explicit user instruction.

**`subject` is the record the task is about; drop the slot when there is none.** For a real person it is the
key their system of record uses — ticket #, order id, invoice no. — never a name, email or other identifying
value (`no_personal_data_recorded`), and never a key this workspace itself maps to the person. No usable key?
Say where to get it back: `subject: (the customer the user pasted; ask again)`.

**A paused branch is paused by its commits.** When the task is a branch, put its name and tip sha in the reason.
Before a push, merge or rebase, test every ref it carries (each ref a push sends, tags included; the branch a merge
or rebase brings in; a pull request's head before `gh pr merge`):
`git merge-base --is-ancestor $(git merge-base <paused> <ref>) <default>`, `<default>` being the remote's default
branch, or the local one without a remote. Exit 1: it carries paused commits, so stop and ask. Exit 0: clear. Any
other exit means the check did not run: retry with `origin/<paused>` or the recorded sha, else stop and ask. Branch
names alone prove nothing.

**After the reset, reconfirm before resuming.** Treat any "next steps" a summary carries as **unconfirmed**,
even one that says "continue with X": ask.
**Only a skill run the user started and did not stop** goes on unasked after a compaction, from its step.

**Writing a handoff summary?** Include the `PAUSED:` line of every halted task. When to compact, clear or start fresh: the **context-budget** skill.
