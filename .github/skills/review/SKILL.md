---
name: review
description: Use for a structured review of staged or recent changes, findings by severity. A quick in-context pass; for an isolated review, the code-reviewer agent.
---

# Code Review

Review the changes the user specified — a branch, a commit range, or a path. With no argument, review the
staged and recent changes.

## Get the diff

Obtain the diff yourself and read it in full before reviewing:

Run the form for the scope you were given, first with `--stat`, then without:

- **A branch** — `git diff <default>...<branch>` (three dots: what the branch changed since it left the default
  branch). `<default>` is `origin/main` or `origin/master`, whichever `git branch -r` lists; say which you used.
  A plain `git diff <branch>` is the wrong command: on that branch it is empty, and from another it is the change
  reversed plus everything else that differs.
- **A range** (`a..b`, `a...b`) — `git diff <range>`, as given.
- **A path** — `git diff HEAD -- <path>` for uncommitted changes to it. If that is empty, ask which commits to
  review it across, or use the branch form with `-- <path>` added.
- **No scope** — `git diff HEAD` (staged + unstaged). If that is empty, review the most recent commit (`git show`).

**An empty diff is never a review.** Whatever the scope, if the command prints nothing, say so with the exact
command, and stop or ask: do not grade it, and do not hand it to a reviewer.

## Review standard

Apply the same standard as the packet's **code-reviewer** agent. **First, a spec pass of its own** — is
anything asked for missing, anything beyond the ask (judged against the spec's *Out of scope* list where it
has one), anything doing the wrong thing; where the spec is
silent, say what you could not judge. A tracker item the change ticks is done in every part it names, or stays open (0.347.0). **Where Reasonwright is installed (its `check_rules` tool is listed)** and the
spec has two or more conditions, limits or exceptions that must hold together (one, where the project has a
`reasonwright-rules.json`, which the call then gets as `rules_file`), call `check_rules` on them in this
pass, before the code checks: a clash between them is a finding about the spec, since no code satisfies both. A fix
that finding proposes is checked first, by calling it again on the rules as fixed (0.279.0). Not
installed, or too few such rules: say which, in one line. **A review with neither its result nor that line
does not pass** (0.282.0): its verdict is **needs-fixes**, whatever else it found. Then check each changed file across:

- **Correctness** — does it do what the spec says? off-by-one, null/empty, boundary conditions, a value
  used before it is set.
- **Security** — no secrets in source; external input validated; risky operations guarded; queries parameterized,
  never built from user input; a permission check before a sensitive operation; security-relevant operations logged.
  When the change touches input, auth, secrets, files, URLs or queries — in AL, permissions, `IsolatedStorage`,
  events or outbound HTTP — judge each candidate with `references/security-lens.md` beside this file: source →
  sink → missing guard, then a false-positive test.
- **Error handling** — failures surfaced, not swallowed; correct inclusive/exclusive comparisons, on
  date and time ranges too.
- **Tests** — happy path, error, and edge cases covered; the tests actually assert the behavior. A test that
  only restates the implementation, or mocks the thing it claims to test, proves nothing.
  **A test that replaces the project's own code to reach its state** (0.249.1), such as patching the function a guard protects, or
  the one whose result it checks, shows what the guard does in that state, not that real use can reach it. Trace the real input that
  gets there and cite it. Found one → the finding is a test that uses that input. Found none → the finding is that the guard may be
  dead code. Standing in for something outside the project (a timeout, a full disk, a service's error reply) is not a finding.
  Also a finding: a bound where the exact value is knowable; an expected value computed the same way the code
  computes it; a mock that does not check the real signature where the language's mocking library can; and an
  expected value changed with no reason in a comment beside it. A snapshot or golden-file update is reviewed as a
  change in behavior, not as a copied value.
- **Scale** — a query or call per item in a loop, unbounded growth, work repeated per request; name the
  load you assumed.
- **Duplication** — does this add a second copy of something the repo, or this same change, already has?
  Invisible in a diff, obvious in the file — so check the file, not only the diff. Without a search, say this check
  covered only the files you read. Conditions kept in step by hand (the same filters in a new procedure and its
  caller) are a copy too: matching filters are the finding, not proof that nothing was lost.
- **Seams** — where the change calls code that sits behind an abstraction (an interface, a strategy, a
  dispatch table, an enum that picks an implementation), does it call *through* it? A new direct reference to
  one concrete implementation, from outside that implementation, is a finding **even when the surrounding
  code does the same** — and the existing bypass goes under **Pre-existing**, apart from the severities. Not a finding: the implementation's own
  tests, and the one place that picks the implementation.
- **Writers** (0.292.0) — where the change adds a check on shared data (a table, a ledger, a stored state), search for everything that
  writes to that data, and the states it can run in. Report every writer that can still break the rule in this round, not only the first.
  **Such a writer is this change's finding, also where its code is older and outside the diff**: without it the check is incomplete. It is
  not *Pre-existing* and not scope creep. No finding: a writer that reaches the data only through the guarded code, or one the
  developer left out with a reason that holds.
- **Fit** — matches surrounding code and conventions; no dead code; user-facing text externalized.
  **Matching an existing pattern is not evidence the pattern is right**: where the surrounding code bypasses
  its own abstraction, say so rather than grading the copy as fit.

This is the quick, in-context pass. For a thorough, isolated review, delegate to the **code-reviewer**
agent — it owns this standard in full (and keeping the two aligned is why the dimensions are named here,
not re-specified).

**When you delegate, pass the diff you already obtained above, and the list of changed files.** The agent
has no shell and cannot fetch either one for itself; paste the diff for a small change, or write it to a file
and give it the path. **You are the door that already has them** — handing off without them turns a thorough
review into a verdict over nothing. It has no `check_rules` either: run the spec pass's call here first, and pass
what it found.

**Name its MCP servers too** — its `tools:` list is in its agent definition, and a server you don't name
tends not to get used. (Not Recallwright: a reviewer calls it only when its task asks, 0.316.0.) That is the granted half of the same handoff; `AGENTS.md` → *Delegating to an agent*
has it in full, including the one case where you deliberately name no tools — which never suspends the diff
hand-off above.

## Output

For each finding:

- **Severity** — 🔴 Critical (must fix) · 🟡 Warning (should fix) · 🔵 Suggestion (consider)
- **File:line** — location
- **Issue** — one sentence naming the defect
- **Fix** — a concrete resolution (describe it; don't apply it here)

Report nothing you can't point to in the diff, except an unguarded writer (**Writers**) and under **Pre-existing**: a problem that was there before
this change (the existing bypass a new call copies) goes there, apart from the severities, and never makes the verdict
needs-fixes. A finding that says the program does something wrong, pre-existing ones above all, names the user action (in a library, the call) that
reaches it, or says that none was found and where you looked (0.347.0). If you find nothing at a severity, say so. Give one outcome line
per check above: *checked, nothing*, *finding N*, or *not checked: <why>*. End with a one-line verdict, **pass** /
**needs-fixes**, that says what it covered (*"pass — 5 files, read whole"*): a bare verdict reads the same over
forty files or none.
