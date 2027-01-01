# Session: developer packet re-delivery to 0.359.0

**Date**: 2027-01-01 · **Branch**: `chore/deliver-packet-0.359.0` (merged), now `master` · **Version**: agent packet 0.359.0

## What was done

- **Re-delivered the developer packet, 0.328.0 → 0.359.0** (`/deliver-packet`), as a changed-paths re-delivery with
  every recorded answer kept: 99 packet files written (5 new, 94 updated or regenerated) and the delivery record
  `.agent-packet.json` updated. The other 135 delivered files matched the last delivery and were not re-rendered.
  Nothing was merged with project text, and nothing was removed.
- **New:** the `tool-updates` skill, and the scripts `roadmap_commit_check.sh` (not switched on), `tracker_order.py` and
  `save_report.py`.
- **`.claude/settings.json`:** six hook entries start PowerShell directly instead of going through Git Bash, and
  `tool-updates` is listed by name only. No permission rule changed.
- **Two new options, both recorded as off:** "project is not live yet" (lighter checks) and the faster command check.
- **Checks:** library verifier 18 checks, 17 pass, 0 fail, 1 report (the knowledge server is personal, so it is not in
  `.mcp.json`); live calls of the hook entries on sample input, 7 of 7 groups pass, 3 off by choice; agent watcher tests
  65/65; always-loaded instructions 95 317 chars against the 120 000 floor. Serena 2.1.0, the latest on PyPI; uv 0.10.6.
- **PR #23** opened and, on the user's word, merged as `b15e91f`; the branch was deleted locally and on GitHub.
- The coordinator session's order of work was followed only where the user confirmed it here; it was sent the result.

## PAUSED

```
PAUSED: the roadmap for PR #17 (docs/roadmap.md/.json/.html) — subject: PR #17 — two doc-writer runs were stopped by API safeguards ([reasoning_extraction]; Sonnet req_011ChFrXyNhqA1kfcM8B4rhY, Opus req_011ChFs8PN3VgkomD2kus8oa); the partial files are untracked in the main checkout for the product owner to read; unblocked by the product owner's decision on them.
Do NOT resume without explicit user instruction.
```

Carried over from the record of 2026-12-28. The three files are still untracked in the checkout, on `master`.

## Findings filed

- [T12](../../TODO.md) (*Open*): a sub-bullet — the hook checks now cover the six changed hook entries.

Closed in PR #23, because this packet version covers them: T14, T15 and T23 ([archive](../../TODO_ARCHIVE.md)). T15's and
T23's fixes have not been seen in a real run yet. T16 and T21 are still open in 0.359.0.

look back: skipped

## Not done / left open

- **The library's other hook and script test suites were not run on this PC.** Its record says they passed before the
  release, on the same files.
- **`/assess-delivery` has not been run** on this delivery.
- **In a new Claude Code session (T12):** `code-reviewer` lists its knowledge tools (five expected); one subagent adds a
  `start` and a `stop` line to `.agent-activity/<date>.jsonl`; a turn ending on a bare `WAITING:` line is sent back.
- **In a new Copilot CLI session, with the folder trusted (T12):** `git status` runs, `find / -name x` is refused, and the
  subagent is logged with `tool: copilot`.
- **Serena onboarding** was listed as owed in the last resume pointer; not checked this session.
- **The Copilot CLI copy of the template plugin is 0.351.0**, older than this delivery: do not deliver from there until
  it is updated.
- **The `knowledge-code` server refused its connection** (ECONNREFUSED) at the end of the session. The cause was not
  checked, and nothing in this session's work used it.
- **PR #17** (`feat/break-suggestion`) is still a draft, unmerged, and 17 commits behind `b15e91f`: it needs a rebase.
- **Tidy-up check** (on `master`): done items to archive 0; `TODO.md` 13 666 bytes before this record's sub-bullet, under
  the 256 KB ceiling; missing: system map (it is on PR #17's branch), changelog, README, and a roadmap (only the
  untracked files, T17).

## Scope caveat

Written from a session whose context was compacted once, after the packet commit; what came before is taken from its
summary and from git. It does not cover the coordinator session's work. No Unity build or test ran: the change was agent
configuration and the to-do list only.
