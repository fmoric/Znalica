# Znalica — TODO archive

Completed and dropped items moved out of [TODO.md](TODO.md), verbatim. **Nothing in this file is actionable**;
live work is in `TODO.md`.

## Done

<!-- archived 2027-01-01 -->
- [x] **Say which review a re-delivery pull request gets.** *(T14. Done 2027-01-01. New 2026-11-20. packet-owned.)* `self_review`
  sends code to the code-reviewer agent, and `/deliver-packet` §4 does not say whether a re-delivery's packet text
  counts. PR #14 (0.205.6) merged with no review; its check was the byte-for-byte reproduction of 0.199.3 and the §4
  checks.
  - **Fix direction:** one line in `/deliver-packet` §4 naming the review a re-delivery PR needs, or that its §4
    checks stand in for it.
  - **2026-12-29:** reported to the ai-agent-templates session (filed there as S2026-12-29-9); still open in
    0.345.0 (text search).
  - **Closed 2027-01-01:** covered in packet 0.351.0, delivered here with 0.359.0. `/deliver-packet` §4 now says that its
    checks stand in for a code review, and that a reviewer reads only the files where project text and packet text
    were joined.
- [x] **Make `/assess-delivery` branch before it writes its report.** *(T15. Done 2027-01-01. New 2026-11-20. packet-owned.)* Its §5
  says where to write `<slug>.md` (`docs/assessments/`, else the project root) but has no branch step, so the
  2026-11-20 assessment wrote the report on `master`, against `branch_before_edit`; it was caught after the write and
  moved to `docs/assess-delivery-2026-11-20` before any commit. The 2026-11-18 assessment branched by itself.
  - **Fix direction:** one line in `/assess-delivery` §5: before writing, check the branch and create
    `docs/assess-delivery-<date>` when it is the protected one.
  - **2026-12-29:** reported to the ai-agent-templates session (filed there as S2026-12-29-9); still open in
    0.345.0 (text search).
  - **Closed 2027-01-01:** covered in packet 0.351.0, in the plugin's skill at 0.359.0. `/assess-delivery` now looks at the
    branch before it writes its report, and offers a work branch on a protected one. Not yet seen in a real run.
- [x] **Check to-do lines that say a pull request is not merged against the forge.** *(T23. Done 2027-01-01. New 2026-12-29.
  packet-owned.)* T7 said PR #18 was "not merged" until the 2026-12-29 triage, though it was merged on 2026-11-21; the
  two session records in between did not correct it.
  - **Fix direction:** in `/shutdown` Step 1c or `/initialize`, read the state of each pull request that an open item
    names, and report the items whose text disagrees.
  - **Closed 2027-01-01:** covered in packet 0.356.0, delivered here with 0.359.0. `/housekeeping` looks up the issues and
    pull requests that open items wait for, and reports each item whose text disagrees. Not yet seen in a real run.

<!-- archived 2026-12-29 -->
- [x] **Find out why the activity log records stops with no start and no agent type.** *(T22. Done 2026-12-29. New 2026-11-21.
  packet-owned.)* The 2026-11-21 re-delivery session started no subagent, yet `.agent-activity/2026-11-21.jsonl` holds
  four `stop` lines for it (19:40–19:45 UTC) with `agent_type: null` and no matching `start`. The likely source is the
  harness's own background agents firing `SubagentStop`; not traced.
  - **Fix direction:** once the cause is confirmed, have `activity_log.ps1` skip or label a stop whose agent type is
    empty, so `work-monitor` does not count it.
  - **Closed 2026-12-29:** covered since packet 0.207.1, delivered here with 0.328.0. `ACTIVITY-LOG.md` names these
    stops as no subagent run, and `work-monitor` counts them apart. Which call sends them is still not measured.
- [x] **Stop the Unity build from rewriting two asset files with line-ending-only changes.** *(T7. Done 2026-11-21. New 2026-11-17.)*
  Each batch build rewrote `LiberationSans SDF - Fallback.asset` and `VoiceLibrary.asset` with only line-ending
  changes, and both were reverted by hand. The repository has no `.gitattributes`.
  - **Fix direction:** a `.gitattributes` that fixes the line endings of Unity's text assets, so a build leaves them
    unchanged.
  - **2026-11-21:** fixed by a `.gitattributes` in PR #18 (`fix/unity-asset-line-endings`, `73f9876`): review
    passed, full suite 563/563; not merged.
  - **Merged 2026-11-21** as PR #18 (merge `20b53f2`); closed at the 2026-12-29 triage.
- [x] **Ship a tested renderer with `/deliver-packet`, so a full re-scaffold does not improvise one.** *(T13. Done 2026-12-28. New
  2026-11-20. packet-owned.)* `/deliver-packet` is instruction-driven with no bundled runtime, so the 0.205.6
  re-delivery built its own renderer for the copy, assemble and comment-stripping rules. Rendering the 0.199.3 library
  with it first and comparing with the delivered files caught four defects before anything was written: a comment
  holding backticks emptied `testing.md`; read-only agents were not recognised, which granted them the whole knowledge
  server; doc-writer's quoted `description:` was lost; the no-op `Run: none` line came back. The first two would have
  shipped silently. `MCP-SETUP.md` had to be patched by hand, since it is prose generated from `servers.yaml`.
  - **Fix direction:** a library script for §2's `copy` and `assemble` handlers, plus a step that renders the
    manifest's own version and compares with the recorded hashes before rendering the new one.
  - **Again at 0.206.6 (2026-11-21).** The changed-paths re-delivery built the renderer a second time. Rendering
    0.205.6 first and comparing with the manifest's hashes caught three misses: a `description:` holding `"` was not
    quoted, the `Run: none` line came back, and an apostrophe alone was quoted when the delivery does not. `MCP-SETUP.md`
    was again patched by hand.
  - **Shipped (seen at 0.328.0, 2026-12-28).** `/deliver-packet` now brings `render_copies.ps1` and `plan_update.ps1`,
    which re-render the last delivery and compare it before writing: 97 of 97 plain copies matched. `MCP-SETUP.md` is
    still edited by hand. Ready to close at the next triage.
  - **Closed at the 2026-12-29 triage.** What is left, editing `MCP-SETUP.md` by hand, was not kept as an item.

<!-- archived 2026-11-20 -->
- [x] **Send the hand-off-a-change proof-run fix to the agent-packet library.** *(T8. Done 2026-11-18.)* Commit
  `abb78a9` (merged in PR #7) told the developer to prove tests with runs selected by name, never the unselected
  suite, after the step 5 developer had run the unselected EditMode suite about 22 times. The library merged the same
  fix in its PR #411 as version 0.197.2 on 2026-11-18, so the next re-delivery brings the same text; the local copy
  stays until then.
  - **Citation corrected 2026-11-20:** `abb78a9` is not on `master`; the merged commit is `eb51686` (PR #7,
    merge `16ffdf2`).
- [x] **Trust the project folder in Copilot CLI.** *(T2. Done 2026-11-16.)* Added
  `C:\Users\filip.moric\Documents\GitHub\Znalica` to `~/.copilot/config.json` `trustedFolders`.
- [x] **~~Rename the project folder to `znalica`.~~** *(T1. Dropped 2026-11-16.)* The folder keeps `Znalica`,
  matching the GitHub repository `fmoric/Znalica`; names start with a capital letter.
