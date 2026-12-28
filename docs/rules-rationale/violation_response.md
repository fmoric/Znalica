# `violation_response` — rationale

Moved verbatim out of the `violation_response` rule (both mirrors) at 0.105.0, to keep the instruction files every session loads under Claude Code's total limit. **The rule file is what governs**; read this for why it exists and how it composes with the rules around it.

## Relationship to the no-apology text

The no-apology text (`write_for_the_reader` §1 since 0.217.0, formerly the `no_apology` rule) forbids "I'm sorry, I should have…" — it covers the apology. This rule covers
what comes *after*: do the analysis and write the fix, don't just move on.

## Why

A violation that happens once is a gap; twice is a systemic failure. The user shouldn't have to
re-teach the same lesson across sessions. The only way to prevent recurrence is to write the fix to
disk — a rule or a note — before continuing.

## Moved at 0.105.0 tightening

From the rule body (verbatim):

- If the fix *is* the task in progress (e.g. writing the rule that closes the gap) → complete it without
  re-asking; the work is the confirmation.
- "I violated X, I'll remember now" — this is a lie. Context doesn't survive sessions; only files do.

## 2026-11-30 — the fix saved, the work in hand not redone (0.211.3)

A delivered AL/Business Central project wrote a memory note after a missed lookup, reported it, and then gave commit
advice on a fix whose lookup it had not finished. Step 5 let it resume once the note was on disk. It now starts with
the work in hand, limited to the part the violation affects; what was sent or shared is asked about first. That
session's account, not reproduced in the library.


## Moved out of the rule in 0.310.0

Verbatim, to make room in the always-loaded text (`TODO.md` M4). The questions under step 2, *Root-cause analysis*:

   - Which rule was violated, and at what exact moment should the gate have fired?
   - Why didn't it fire? (wrong timing, missing trigger, unclear condition?)
   - What systemic fix closes the gap?
