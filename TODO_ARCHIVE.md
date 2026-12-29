# Znalica — TODO archive

Completed and dropped items moved out of [TODO.md](TODO.md), verbatim. **Nothing in this file is actionable**;
live work is in `TODO.md`.

## Done

<!-- archived 2026-12-29 -->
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
