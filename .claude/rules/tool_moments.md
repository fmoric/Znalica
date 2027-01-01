---
paths:
  - "**"
---

# Call Each Tool at Its Moment

Skip a line whose tool **this session does not list**, except a review's one-line reason below. A listed tool not
loaded yet: load it by tool search.

**Repo-Atlas**:

- **Before searching the disk for a repository**, call `find_repo`. Search drives only if it finds
  no match or near match, or names a folder that did not answer.
- **Before deleting or moving a branch, worktree or repository folder**, call `check_unsaved_work` on it. Not safe to
  lose: stop and ask.

**Reasonwright**:

- **Before building from, or passing a review of, a ticket, specification or design** with two or more conditions,
  limits or exceptions that must hold together (one with a `reasonwright-rules.json`), call `check_rules` and report what
  it found. Merging a change to agent instructions, check old and new text together. Not applicable or not listed:
  say why in one line; a review passes only with a result or that line.

**Recallwright** (Claude Code only):

- **Main session.** At its start, act on the message of what is due; without one, or if it could not check, call `due` once.
  **Before using a remembered fact, work on a topic, saying what is left, next or decided, or passing on another
  session's claim**, call `recall` once per topic, with subject words. **Before proposing the next work**, call `check_todo`.
  **In a subagent's brief**, give the notes that fit (name, content, re-check due) or say none fits, in place of naming this server.
- **Subagent.** Follow your own file; if it is silent on this, call `recall` only when the brief says nothing of notes.
- Check a `recheck_due` result against its source, then `confirm` it (ended: mark it `replaced`); one about another PC
  is not changed from here (`answer-before-you-ask`, *The facts list*). `report_use` only when it is clear whether a recall
  helped; a note a subagent used did.
