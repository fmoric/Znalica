# A new feature comes with its manuals — Znalica

This is the project's rule for the pages a new feature needs before its pull request is called ready. It was chosen at
delivery (`feature_manuals`). To stop using it, delete this file and answer no to that question on the next re-delivery.
The main session follows it; the **doc-writer** agent writes the pages.

## Does it apply?

Decide from what the change lets someone do, never from its size or its branch name.

- **A new feature** is something people can use that was not there before: a page, an action, a report, a command, a setting,
  an integration.
- **A new extension point** is a place other code can plug into that was not there before: an event, an interface, a hook, a
  public API.
- **Neither:** a bug fix, a refactoring, a speed-up, a wording change, a test, internal code that nobody outside it calls.
  Nothing is due; the report says *"Manuals: no new feature"*.
- **A change to a feature that exists** needs no new page. Where a page describes that feature, it is corrected
  (`documentation` rule).

In doubt, ask whether the product was **meant** to offer this before the change. *"You can now approve an invoice from the
list"*: it was never offered, so it is a new feature. *"You can now save without an error"*: it was meant to work, so it is a
fix. *"You can now export files over 10 MB"*: the export was there and reaches further, so it is a change to a feature that exists.

## What is due

| The change adds | Page | Default place | It holds at least |
|---|---|---|---|
| a new feature | manual test steps | `docs/test-steps/<feature>.md` | what must be in place first; numbered steps, each with its expected result; one error case and one edge case |
| a new feature | a user manual page | `docs/manuals/<feature>.md` | what it is for; who may use it; the steps; what to do when it fails |
| a new extension point | a technical page | `docs/<area>.md` or the area's folder | what can be extended; how; one example taken from the code; the limits |

- **The project's own place wins** where it already keeps such pages, and a page on the same subject is extended, not
  doubled. Several features that belong together may share one page.
- **A feature used only from code or a command line** still gets its test steps; its user manual page is the page its users
  read, such as the `README.md` section on that command.

## When and by whom

1. **After the last code review passes**, so the pages describe the behaviour that stays. The main session hands the task to the
   doc-writer with the block in `hand-off-a-change` (§4b).
2. **The main session commits the pages, once it has checked them (below) and no test run is going**; the doc-writer commits nothing,
   because it cannot see a run that starts while it writes. A commit that holds only such pages, and the language line of point 3, needs `pre-commit`'s checks and nothing more: the code review, the pre-check
   and the full run before it stay valid. **A later code fix that changes what a page describes** (after a failed run, for
   example): correct the page once that fix has passed its review.
3. **Language:** the user manual is written in the language of the existing manuals. Where there are none, ask the user once,
   and record the answer in `AGENTS.md` as one line (*"User manuals are written in <language>"*). Test steps and technical
   pages follow the language of the other files in `docs/`.
4. **Screenshots** are not required. Where the page asks for one, the main session takes it with `browser-walkthrough`, on demo data.

## Check the pages before you call the pull request ready

The main session opens every page and compares it with the last column above. **A heading with nothing under it, a step with no
expected result, or a page that says only that the feature exists is a missing page.** Then it checks two things in the
doc-writer's report: each step names the code or the specification it was taken from, and the steps nobody has carried out are
marked *not carried out yet* in the page. Written test steps are not a passed test.

## A page is missing

The pull request is **not reported as ready**. Ask the user one question, with the question tool:

- **Write it now** (recommended) — one more doc-writer run.
- **Go without it** — for this pull request only. Write the decision and its date in the pull request description (*"No user manual
  page: decided by the user on <date>"*).

An answer from autopilot is not the user's. An earlier *go without* does not cover the next feature.
