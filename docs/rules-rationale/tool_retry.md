# `tool_retry` — rationale

Moved verbatim out of the `tool_retry` rule (both mirrors) at 0.215.1, to keep the instruction files every session loads under the budget. **The rule file is what governs**; read this for why it says what it says.

## Moved out of the rule in 0.215.1

These sentences were in the always-loaded rule until 0.215.1. They moved here verbatim to keep the delivered instructions under the 100,000-character budget (`TODO.md` S2026-11-20-7); the rule keeps the trigger and the decision.

## Common cause

If attempt 1 returns a non-useful result, the first hypothesis should be **wrong tool**, not wrong query.
