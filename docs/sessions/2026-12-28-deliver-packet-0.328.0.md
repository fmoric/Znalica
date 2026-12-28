# Session: developer packet re-delivery to 0.328.0

**Date**: 2026-12-28 · **Branch**: `chore/deliver-packet-0.328.0` (merged), now `master` · **Version**: agent packet 0.328.0

## What was done

- **Re-delivered the developer packet, 0.206.6 → 0.328.0** (`/deliver-packet`), as a changed-paths re-delivery with
  every recorded answer kept: 199 packet files written (51 new, 148 overwritten) and the delivery record
  `.agent-packet.json` updated.
- **Four retired files deleted, on the user's word:** the `no_apology` and `agent_handoff` rules and their rationale
  pages. Nothing else in the project names them.
- **New and switched on:** the shell-write guard, the run register, the feature manuals process and the status line
  scripts. The search guard and the shell-write guard now start from one shared entry, `guard_dispatch.ps1`. Both
  reviewer agents also get Microsoft Learn. The user's own status line was left as it is.
- **The first self-check could not run**, because the plugin cache holds no 0.206.6. The 0.206.6 sources were exported
  from the library's own git repository and passed with `-Old`; then 97 of 97 plain copies matched. Six agent files
  still read as not matching; the only difference was quotes around the `description:` line, so they were rendered
  with the library's renderer.
- **Checks:** library verifier 18 checks, 17 pass, 0 fail, 1 report (the knowledge server is personal, so it is not in
  `.mcp.json`); 12 of 12 live calls to the hooks and the status line; agent watcher test 42/42; always-loaded
  instructions 94 480 chars against the 120 000 floor. Serena 2.1.0, the latest on PyPI; uv 0.10.6.
- **PR #20** opened and, on the user's word, merged as `a6412b4`; the branch was deleted locally and on GitHub.
- Status requests from the coordinator session were answered. It relayed the wish to merge and to close; both were
  asked again in this session and confirmed here before anything was done.

## PAUSED

```
PAUSED: the roadmap for PR #17 (docs/roadmap.md/.json/.html) — subject: PR #17 — two doc-writer runs were stopped by API safeguards ([reasoning_extraction]; Sonnet req_011ChFrXyNhqA1kfcM8B4rhY, Opus req_011ChFs8PN3VgkomD2kus8oa); the partial files are untracked in the main checkout for the product owner to read; unblocked by the product owner's decision on them.
Do NOT resume without explicit user instruction.
```

Carried over from the previous record. The three files are still untracked in the checkout, on `master`.

## Findings filed

- [T12](../../TODO.md) (*Open*): a sub-bullet — the hook checks now cover the shared guard entry.
- [T13](../../TODO.md) (*Open*): a sub-bullet — the library now ships the tested renderer; ready to close.
- [T19](../../TODO.md) (*Open*): a sub-bullet — the developer agent's text now covers it; not yet seen in a real run.

look back: skipped

## Not done / left open

- **The library's other hook and script test suites were not run on this PC.** Its record says they passed on the same
  files: 9 before the release, 1 confirmed by 3 deliveries.
- **No separate review of the delivered text** was run before PR #20 was merged (T14 is about this).
- **In a new Claude Code session:** `code-reviewer` lists its knowledge tools (five expected); one subagent adds a
  `start` and a `stop` line to `.agent-activity/<date>.jsonl`; a turn ending on a bare `WAITING:` line continues.
- **In a new Copilot CLI session, with the folder trusted:** `git status` runs, `find / -name x` is refused, and the
  subagent and `WAITING:` checks as above.
- **Serena onboarding is owed:** only its `memory_maintenance` memory exists; call its `onboarding` tool once.
- **The Copilot CLI copy of the template plugin was 0.270.0**, older than this delivery: do not deliver from there
  until it is updated.
- **PR #17** (`feat/break-suggestion`) is still a draft, unmerged, and 8 commits behind `master`: it needs a rebase.
- **Tidy-up check** (on `master`): done items to archive 0; `TODO.md` under the 256 KB ceiling; missing: system map (it
  is on PR #17's branch), changelog, README, and a roadmap (only the untracked files, T17).

## Scope caveat

Written from a session whose context was compacted once, during the delivery; what came before is taken from its summary
and from git. It does not cover the coordinator session's work. No Unity build or test ran: the change was agent
configuration only.
