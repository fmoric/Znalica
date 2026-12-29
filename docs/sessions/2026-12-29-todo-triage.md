# Session: to-do triage, importance marks and timetable

**Date**: 2026-12-29 · **Branch**: `docs/todo-triage-2026-12-29` (merged), now `master` · **Version**: agent packet 0.328.0

## What was done

- **Triaged the 19 open items in `TODO.md`** (PR #21, merged on the user's word as `a33a052`). T7 (its PR #18 was merged on
  2026-11-21) and T13 (shipped in the packet library) moved to `TODO_ARCHIVE.md`. The other 17 each got an importance and
  a target date: 1 high (T4), 9 medium, 7 low. A *Timetable* section groups them into 8 pieces of work, from 2027-01-03
  to 2027-02-28. The dates are targets.
- **T18 goes into PR #17**, by the product owner's choice, before the player checks.
- **T13 was closed with one loose end:** `MCP-SETUP.md` is still edited by hand at each delivery, and no open item
  tracks that.
- **Reported T14, T15, T16, T21 and T22 to the ai-agent-templates session**, on the user's yes, after comparing them with
  the installed 0.345.0 by text search and reading the matching passages. That session filed the first four as its
  S2026-12-29-9; nothing is built yet. T22 is covered since 0.207.1 and needs no action.
- **Not started, by the user's answer** ("Just do todo and importance"): the work on PR #17.
- The order of work and the wish for a full shutdown were relayed by the coordinator session; each was asked again in
  this session's window before anything was done.

## PAUSED

```
PAUSED: the roadmap for PR #17 (docs/roadmap.md/.json/.html) — subject: PR #17 — two doc-writer runs were stopped by API safeguards ([reasoning_extraction]; Sonnet req_011ChFrXyNhqA1kfcM8B4rhY, Opus req_011ChFs8PN3VgkomD2kus8oa); the partial files are untracked in the main checkout for the product owner to read; unblocked by the product owner's decision on them.
Do NOT resume without explicit user instruction.
```

Carried over from the previous record. New on 2026-12-29: the template library's archive says it traced such stops to the
description of the `sequential-thinking` tool, removed in 0.206.0. Its test showed this on Sonnet 5.5 only, so the Opus
stop may have another cause.

## Findings filed

- [T23](../../TODO.md) (*Open*, new, packet-owned): check to-do lines that say a pull request is not merged against the
  forge.
- [T14, T15, T16, T21](../../TODO.md) (*Open*): a sub-bullet each: reported, and the state in 0.345.0.
- [T17](../../TODO.md) (*Open*): a sub-bullet on the likely cause of the safeguard stops.

look back: work-monitor + retro, 1 candidate, 1 filed

## Not done / left open

- **T22 is approved for closing.** This record's commit leaves it open; the full shutdown's tidy-up is where it moves to
  the archive.
- **PR #17** (`feat/break-suggestion`) is still a draft, unmerged, and 11 commits behind `master`: it needs a rebase, the T18
  fix, tests and the product owner's 17 player check steps.
- **T12's checks in fresh sessions were not run** (due 2027-01-03), Copilot CLI included. **Serena onboarding is still
  owed.** `/assess-delivery` has not been run on the 0.328.0 delivery.
- **Two notes in the memory index were due for a re-check** (`paused-roadmap-safeguards`, `parent-folder-mcp-json`) and
  were not confirmed.
- **Two merged branches are still on GitHub:** `fix/unity-asset-line-endings` (PR #18) and
  `docs/assess-delivery-2026-11-20` (PR #16).
- **Tidy-up check** (on `master`): done items to archive 0; `TODO.md` under the 256 KB ceiling; missing: changelog, README,
  system map (it is on PR #17's branch) and roadmap (only the untracked files, T17).

## Scope caveat

Written from the whole session; nothing was compacted. No Unity build or test ran: only to-do and session files
changed. PR #21 had no separate reviewer; the session re-read its full diff. The comparison with 0.345.0 is a text search, so a
fix in other words could have been missed.
