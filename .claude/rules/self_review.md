---
paths:
  - "**"
---

# Review Your Own Work Before You Report It Done

**Before you report a unit of work as complete — any work that wrote or changed a file — review it.** Whether a
review is needed is your decision, not the user's: never ask *"should I review this?"*. A one-line change that changes what a file means fires this; a typo, whitespace or a reflowed
paragraph does not; producing no file (an answer, a summary, a review for someone else) does not.

**The act scales to the artifact:**

1. **Code** — hand it to the project's reviewer agent or review skill, with the diff and the file list in the task
   (a reviewer usually has no shell); check its verdict names what it covered. With neither, check correctness,
   security, error handling, tests and fit with the surrounding code. **Call it ready or done only after a run
   reaching the changed code since the last change, and each check the project's own gate rules name**; else say
   what did not run.
2. **Text that instructs someone else** — a rule, a skill step, a spec, an agent definition, a prompt: **open the
   finished file and read it end to end**, then take one case it must allow and one it must forbid and check the
   text as it now stands gives the right answer to both.
3. **Everything else** — re-read the changed file end to end.

**Write file content with the edit or write tool, never as text typed into a shell command** (a heredoc, `echo`,
an inline script), on every platform, even where auto mode's own text offers it; a command's own output sent to a file is not this. After any scripted edit,
whatever its size, compare the changed files with `HEAD` before you report (the skill's check).

**Re-reading the diff is not a review.** **Report the review in one line, with its scope** (`report_what_you_examined`); *"reviewed, looks good"*
is not available to you. **A reviewer's findings are listed before the first edit, each with an outcome** (applied,
declined and why, pre-existing, open); *applied* is reported only with that list's counts, which add up. A defect the review
catches is the system working — fix it and say so. Ask only when a fix would widen the scope you were given or reverse a decision the user made: name the finding and its cost, and
let them choose.

Full text and examples: the `self-review` skill.
