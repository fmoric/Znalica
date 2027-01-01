---
name: hand-off-a-change
description: Use when handing a change through its pull-request gates — the task to the developer, review rounds, findings back, "PR is ready" to the user.
---

# Hand a Change Through Its Gates

The main session uses these blocks when it hands a change on: to the developer, to the code-reviewer, back to the
developer with the findings, and to the user when the pull request is ready. Fill every `<…>`. Delete a line that
does not apply rather than leave it empty. The rules behind each step are in `AGENTS.md` → *Gates on each pull
request* and *Delegating to an agent*, in `docs/process/PR_GATES_PRECHECK.md` for selecting and budgeting a run, and after a failed, stopped or slow run in `docs/process/PR_GATES_RECOVERY.md`; this skill puts them in order, and keeps some of their reasons. **A gate rule the project records for
itself wins over these briefs** (`AGENTS.md`): fill the blocks to match it. Where `docs/process/NOT_LIVE_GATES.md` exists (0.335.0), it
decides how much goes into one pull request, and which tests run again after review fixes (steps 2 to 5, and §3b).

## The order

1. **The developer builds, commits, and rebases once.** Every change the task asks for is committed before any gate
   starts; then the branch is rebased onto the latest default branch, so the review and the runs cover the rebased
   commits. Fix rounds do not rebase; if the PR can no longer merge, a new rebase is the main session's call: it asks
   the developer for one, and the conflicts it resolved are then handled as a fix round's changes (review of only
   those, then the pre-check and the gate run where step 2 asks for them). A branch already pushed then needs a force push: the main session, which
   pushes, names the old commit in the lease (`--force-with-lease=<branch>:<old commit>`), never a bare `--force` or a
   bare lease: after a fetch, a bare lease overwrites a colleague's commit. The git guard, where it runs, asks the user
   first; elsewhere, ask yourself (`discussion_first`). The force push is a call of its own (`git -C <worktree> push ...`,
   no `cd`), with nothing before or after it, so a refusal stops nothing else. **Refused by the permission mode or a
   guard → do not try it another way:** show the user the branch, the old and the new commit, and ask; after their yes,
   run that one command; refused again → give it to the user to run. Declined by the user → stop. **Rejected because the
   remote moved (stale info) → do not fetch and repeat:** show the user what is there now and ask. An answer from
   autopilot is not a yes.
2. **The pre-check first, then code review** (0.229.0). **A change to no file that a test or the build reads has no
   pre-check and no full run** (0.314.0; `docs/process/PR_GATES_PRECHECK.md`, first bullet): the report says *tests not
   applicable* with the files looked at, nothing below waits for a run, and the review the change needs goes ahead.
   For any other change, the developer rebases, runs the pre-check on its final
   commit and reports both in one turn (**final means the developer has reported the change done**, or its brief
   named the commit that ends it: a commit landing is not that signal, and on a branch cut from an unmoved default
   branch the "rebased" test already passes on the first commit). The main session sends round one of the review once
   that report shows the pre-check passed on that commit. **A gap the developer names is settled first** (0.342.0): a case of the
   spec with no test, or a part not built, goes back to the developer, or to the user where leaving it is a choice; one the user has already decided
   goes into the review brief as accepted. After such a commit the developer runs the pre-check again before the review is sent, and that is no fix round. Sent on unsettled, it comes back as a finding and costs a round. A pre-check failure here is handled as after a failed run
   (`docs/process/PR_GATES_RECOVERY.md`: by name; a flaky or pre-existing failure is reported, not fixed; the same
   failure twice is a fix loop) and the pre-check re-run before the review is sent: no review has started, so it is not
   a fix round. A reviewer then reads code that already ran: on 2026-12-08 a review sent with no pre-check beside it
   took three needs-fixes rounds before the first pre-check, 35 seconds long, found two defects that were in the
   commit from the start. **A pre-check that cannot run** (no test runner installed, a test container or server that
   still does not answer after one more try, made after the project's documented start or wait and within
   `tool_retry`'s limit) is reported as *not run*, with each command tried and its error. The developer installs
   nothing and creates or restarts no container or server to make it run, and reports a credential it lacks as
   needed. One narrowed to its budget before it started, with no failure, counts as passed, and its report names what was left out
   (`docs/process/PR_GATES_PRECHECK.md`). One that runs only in part reports what ran, with its numbers, and names what did not. Round one then goes
   out, its brief says so, and the main session asks the user at once, as a question, what would let it run (start
   the container, install the runner, give the credential) or where the unrun tests go (the gate run, the batch, CI).
   Not run is not passed: once the review passes, after fix rounds or none, the main session asks the developer for
   the pre-check again (§3b), the full-suite ask follows only a pre-check that passed or the user's decision, and the
   PR-ready report says which (0.229.2; Parcel-Integration, 2026-12-08). The pre-check (`docs/process/PR_GATES_PRECHECK.md`) runs the change's own tests by
   name — the test files it adds or edits and the paired test of each source file it adds or edits — and nothing wider but that file's named additions. **The full suite after that commit starts only on the user's yes
   for that run** (`AGENTS.md`: no agent starts a full-suite run on its own decision): when the pre-check
   **and the review** have passed (review fixes would void an earlier yes), the main session asks, with the commit,
   the reason, the measured time and what the pre-check covered and left to the gate run. On a no, the PR-ready report says the full suite
   was not run and why, and the ask is not repeated for that commit. No ask where the user approved the pre-check
   as this PR's gate (step 5), or where the project's gate rule says a pull request needs no full run (`AGENTS.md`). Who runs a long or
   unmeasured full suite: `docs/process/PR_GATES_PRECHECK.md`. Check the run started after the last commit against
   `git log -1 --format=%cd` (the commit date; an amend or rebase keeps the author date).
3. **Fixes are collected, then applied together.** **First the main session saves the review** (0.288.1): as soon as a round
   returns findings, however few, its report goes word for word into a new file, because the reviewer cannot write
   and a pause or a compaction leaves only labels. On Claude Code a script copies it (0.342.0), so do not type it again:
   `python -I .claude/scripts/save_report.py <the reviewer's agent id> <file>` (`python3` or `py -3` where that is the
   name) takes the newest report the agent sent, prints which one that is and when it was sent, and stops on a file that exists. On Copilot CLI, with
   no Python, or on a `NOT SAVED` whose reason you cannot settle, write it by hand. A personal value (`no_personal_data_recorded`) or a secret is then replaced in the
   file, and the file says so. It is `review-<branch>-r<round>.md` (a `/` in the branch written `-`) in the main checkout's run log folder, not the
   worktree's, which is deleted with it; with no such folder, a notes file outside the repository, its path told to the
   user. It is also `self-review`'s findings list: each outcome is added to it when the developer reports.
   **Before a finding goes to the developer, test the claim it rests on where one short command or a look at the code settles it** (0.346.0): a
   reviewer without a shell can be wrong about what a program does. A claim that fails is *declined*, with the output.
   **When a finding names a rule, a wording or a pattern, search for its other places first** (0.346.0), in the whole document or the changed code, and send
   them all, with the terms searched; the same holds for a wording you correct yourself. Two reviews cost a further round because only the named places were fixed.
   The developer applies every finding from one review in one go, and
   reports each by its number with its outcome (`self-review`, *A reviewer's findings*). If
   any fix touches code (production code, a test, a fixture, config), the run still going **is stopped by whoever started it** (the developer its own, the main session a
   full suite it runs), because that run is testing code that is about to change, and the main session checks that
   run's processes are gone before calling it stopped (`docs/process/PR_GATES_RECOVERY.md`). A problem the review marks **pre-existing** is not this change's: it is named to
   the user, with the action that reaches it or *none found* (0.347.0), not applied. When a reviewer reports that the running suite will fail (a stale
   expectation, a missing fixture), that counts as a fix touching code in any round: the main session sends the
   findings at once, and the run is stopped as above. If no code fix follows, the main session reads that run's
   log, follows any failure there as after a failed run (`docs/process/PR_GATES_RECOVERY.md`), and otherwise asks the developer for the pre-check and, when it passes, the user for the full run (§3b) (where one is due, `AGENTS.md`). A run predicted to fail is not left to finish. **After fixes
   that change code, the developer compiles with the project's analyzers, commits, proves each new or changed test, repeats the dry run of a script that needs the user at the
PC (§1), commits again if a proof changed something, and runs nothing more:** the
   pre-check and the full run wait until the review of those fixes passes, because that review can bring another
   round, and a run before it may be testing code that changes again.
4. **A second review covers only what the fixes changed**, and only when a fix changed code: a test can pass without
   the fix it claims to guard. For a wording-only fix,
   the developer re-reads it whole. **When the review of the last code fixes passes, the main session asks the
   developer for the pre-check and then, on the user's yes (step 2), runs the full suite itself or gives it to the developer** (§3b);
   none where the project's gate rule says a pull request needs no full run (step 2).
   **A review that returns no verdict has not run**, in any round: a reviewer stopped by an API error (a safeguard
   flag, an overload) leaves no findings and no pass. Report it and ask before sending it again, as `tool_retry` says, or do
   what `AGENTS.md` says for that case, where it has its own rule (0.348.0). The gates
   that wait for a passing review keep waiting.
5. **One full run after the last code commit, behind a passing pre-check.** That run is the local gate, and it is
   never the first run of the change's tests (except those a pre-check too long for its budget left out by name: that file): the pre-check passes on that same commit before it starts (a
   commit holding only what step 8 commits may lie between). The
   pre-check is the change's own tests by name; what it leaves (the kinds that file lists: callers, listing tests,
   a schema change's database tests and more) is the gate run's, named in the report (`docs/process/PR_GATES_PRECHECK.md`). A run past its budget is
   stopped and reported (`docs/process/PR_GATES_RECOVERY.md`); watching a run means checking its elapsed time against that budget. A gate
   run not yet measured has none: the main session reports it to the user once past about 20 minutes. Each run
   writes every test's result as it goes to its own new file in the task's run log folder, because a report written
   at a run's end can be lost with a stop. After a failed run,
   re-run the failing tests by name until they pass. If that took a code change, commit it and treat it as a fix
   round (steps 3–4) once the first review is sent (before it, step 2): it is reviewed, then the pre-check, and the full run on a new yes from the user (where one is due, `AGENTS.md`). A
   test that passes on re-run with nothing changed is not fixed (`docs/process/PR_GATES_RECOVERY.md`: a regression or an old flaky test).
   With no code change, commit any change, then the pre-check, and the full run on a new yes from the user (where one is due, `AGENTS.md`). A test found flaky that fails
   them too ends the repeats: the gate stays open, and the main session reports it to the user, who decides
   (`docs/process/PR_GATES_RECOVERY.md`), as for a test that also fails on the commit before the change.
   **A run stopped before its end, for any reason but fixes, is read before anything re-runs** (`docs/process/PR_GATES_RECOVERY.md`): its
   log gives the failures, a failure printed at the moment of the stop is checked first, and with the names lost a
   narrower selection runs. It is never repeated unchanged to recover names, and that is never recommended; with no
   failure to follow, `docs/process/PR_GATES_RECOVERY.md` says when it runs again and when the user decides.
   The pre-check alone is the gate only when the user approved that for this PR's slow gate (`docs/process/PR_GATES_RECOVERY.md`), and
   then the PR waits for CI's full run to pass. Nobody commits to the branch while a gate run is going: a
   commit made during it means a new run, on a new yes, after that commit's review if it changes code. If the developer was stopped before its run finished —
   for any reason but fixes, which steps 3–5 handle — the main session reads that run's log and follows that rule —
   first checking that the stopped run's processes are gone, as `docs/process/PR_GATES_RECOVERY.md` says, since two runs can share one test
   database.
6. **A wording-only commit after that run** needs `pre-commit`'s checks, not another full run. In a document that a test reads, it also needs the tests that
   read it, by name.
7. **A change to a web UI gets its look in a browser** (`browser-walkthrough`) before the pull request, when a
   browser tool is connected. Where it needs the user (a sign-in, an approval), first say for which steps, and what it shows that the
   tests cannot (0.347.0); on a no, §5's report says *not looked at*, with why.
8. **A new feature brings its manuals** (0.304.0), where `docs/process/FEATURE_MANUALS.md` exists. Once the last code review has
   passed, decide with that file whether anything is due, send §4b, and check the pages it returns against the file. When they
   are committed, and when a later fix sends them back, is that file's *When and by whom*.
9. **Push the finished branch and open the pull request when the user's request named the push or the pull request; otherwise ask first.
   Every later push is asked about** (`pr_merge_approval`). **Watch CI only once its check is listed** (0.346.0): `gh pr checks <n> --watch` started right after a push can end at
   once with *no checks reported*. Look again for up to about a minute; none by then → say so, never that CI passed. Then tell the user. The merge waits for the user's own instruction (`pr_merge_approval`).

Optional review suggestions that would cost another full run may be left undone. When they are, the PR description
names them and says why. In the findings list they are *declined*, with that reason.

## 1. To the developer — the task

**Before writing the brief, when the task builds from a spec or design section with two or more conditions, limits or
exceptions that must hold together** (0.287.0; one, where the project has a `reasonwright-rules.json`, passed as `rules_file`): run `check_rules` on them (`tool_moments`), and put each case it finds
that the spec's tests do not pin into the *Tests* line. A design review's pass does not replace it: a test line can be
necessary and still not sufficient. Not listed, or no such section: say so in one line of your report to the user.

**Read before you write the brief** (0.346.0): line numbers and claims about what the code does come from the code as it stands on this branch, never
copied from a spec, an analysis or an older report. The agent's `tools:` list holds every tool the task needs; one that is missing → another
agent, or that part stays with you. Where `.claude/scripts/run_register.ps1` is delivered, its `-List` says which runs of other sessions are
live, for the *Shared with other work* line. **Every agent you brief gets the *Scratch files* line below**, and no command of your own waits for input either.

```text
Task on branch <branch> (<new | already pushed, PR #<n> open>; push nothing, the main session pushes).
Problem: <what is wrong, in the user's words where they gave them>.
Do: <what to build>. Not in scope: <what to leave alone>.
Decided already: <each decision the user made, in their words, with when they said it; do not reopen them. A decision
no user message stands behind is not listed>.
<When the work may need stopping:> Stop: <the condition on which you stop and report, such as a target other than the
one named here; a later message reaches you only at your next tool call>.
Tools: <each MCP server in the developer's `tools:` list that this task needs, and what to use it for; leave the others out, unmentioned, Recallwright too: its notes go in the next line>.
<With `serena` among them:> If `activate_project` is listed, call it with <the main checkout's path> before your first lookup.
Notes: <the Recallwright notes that fit this task: name, what each says, whether a re-check is due; or "none fits". No Recallwright here: leave this line out>.
Shared with other work: <"nothing: no other run or agent is active" | "nothing shared with <the run or agent>" |
"<what you share> with <the run or agent>; take turns by <the lock or cap a gate rule of the project records>">.
Scratch files: only in <a folder of this agent's own>; run no script you find in another. No command may wait for input (a bare `cat`, a prompt).
Tests: <what each new test proves, and that it fails on a broken implementation>. <When the change says what a document posts or a
record stores: one test starts from a document with a real line, posts or saves it, and checks the stored amounts, not the header alone.>
<For a script whose real run needs the user at the PC (a sign-in, an elevation prompt, a screen to watch) or a long
container run:> Dry run: before you report, run its whole control flow once with every external call stubbed, in the
shell it will run in (never the real run, a container, an elevation or a sign-in), and put that output in your
report, or say *not dry-run* and why. I read it before I ask the user to be at the PC.
Test command: <the runner command, with a worker count only where the project's runner takes one (`uv run pytest -n 2` needs pytest-xdist),
within any cap a gate rule of the project records>. Never raise its worker count; add test paths or a by-name filter, and the per-test log as usual, and say the count in your report.
<Where `.claude/scripts/run_register.ps1` is delivered:> Start every run of more than about a minute, the pre-check
included, as: `powershell -NoProfile -ExecutionPolicy Bypass -File
.claude/scripts/run_register.ps1 -Job "<task>/<run>" [-Heavy] -HardBudget -BudgetMinutes <budget> -ExpectMinutes <estimate> -Run
"<the command>"` (`-Heavy` only when it holds most cores: a one-worker run that starts no per-core work is light; always give the estimate: at 3 minutes or less a run starts beside another session's heavy one, 0.338.0; `-Run` is a cmd.exe
line: a command with double quotes, a redirect or PowerShell syntax goes in a `.ps1` or `.cmd` file run with
`-RunFile <path>` in its place),
in the foreground, from your worktree (`cd "<worktree>"` first, in the same call: the register runs the command there and names the run after that folder, 0.349.0). A run started any other way is one no
other session can see.
Proof runs: select the tests by name (the runner's filter). Commit first, then one mutation at a time, each reported
with the test that failed for it alone, and restore it with `git checkout <that commit> -- <file>`. The test command
with no selection is a full-suite run however fast it is, and needs the user's yes for that run (`AGENTS.md`):
never use it to prove a test.
Review: do not request a code review; the main session sends it once your pre-check on the final rebased commit
has passed or you report it not run, and that review is the one `self_review` asks for on this code.
Rebase: after your last commit for the task, and before the pre-check, rebase onto the latest default branch once;
fix rounds do not rebase (`AGENTS.md`).
<"No test run: this change touches no file that a test or the build reads (`docs/process/PR_GATES_PRECHECK.md`, first
bullet). Report 'tests not applicable' with the files you looked at. If you end up changing a file that one reads, stop and
say so: the gate is then due. Keep every command in the foreground, and never end your turn waiting on one." It replaces
everything from *Gate:* up to *Commit:*, and the Review line then says "once you report tests not applicable".>
Gate: first the pre-check: by name, the test files the change adds or edits and the paired test of each source file
it adds or edits, nothing wider (`docs/process/PR_GATES_PRECHECK.md`) but the version check that the project's gate rule names for a folder you changed, if any; name in your report each source file with no
paired test, and each kind of test it leaves to the gate run (the kinds that file lists: callers of a changed
contract, listing tests, a schema change's database tests and more). Its budget is <minutes, as `docs/process/PR_GATES_PRECHECK.md` → *Its budget* sets it, and
the source used>; run it through the register command above where one is delivered, that
budget as `-BudgetMinutes`, and otherwise under a timeout set to it (one expected to pass about 5 minutes: in parts that share
it, as that file says); a run past it is stopped and reported: it has
not passed; re-run by name only the tests its log shows failing, and name the tests it did not reach. Never run the
full suite in its place. Write each run's per-test results as it goes (the runner's per-test output redirected to a file, such as `pytest -v`) to its own new file in <run log folder, relative to the
worktree and ignored by git>; a report written at a run's end, and the runner's last-failed record, can be lost with a stop. A pre-check that collects no tests has not passed: check the
selection. A pre-check that cannot run (the runner missing, a test container or server that still does not answer
after one more try, made after the project's documented start or wait) is reported *not run* with each command tried
and its error: install nothing, create or restart no container or server, and report a credential you lack as
needed. One that runs only in part: report what ran and name what did not.
<"no full run: the user approved the pre-check as this PR's gate; CI runs the full suite" | "no full run: <the
project's gate rule> says a pull request needs none; the full suite runs in <its batch | CI>" | "no full run from
you: report the pre-check and end your turn. A full run needs the user's yes for that run, and I ask for it once
your pre-check has passed">. Keep every command in the foreground, each step its own call — never chained with `&&` or `;` (the register line's `cd` apart) — and never end your turn waiting on a run: nothing wakes you.
If a run fails,
re-run the failing tests by name until they pass (one that passes with nothing changed is not fixed, `docs/process/PR_GATES_RECOVERY.md`).
The same failure a second time after your edits is a fix loop: follow `diagnose-bug` from step 3
(`docs/process/PR_GATES_RECOVERY.md`) and put its hypothesis in your report; if that next fix fails too, stop, report
with the run log's path and what you tried, and end your turn.
Before the first review is sent, re-run the pre-check after a code change for it, then report; after that, a code
change for it is a fix: commit, report and end your turn; it is reviewed first. Otherwise commit any change,
then the pre-check, and report; if a test found flaky fails it too, stop and report it. While a run of yours is going, change no source or test file. If a run is stopped for any reason
but fixes, read its log and follow `docs/process/PR_GATES_RECOVERY.md`; never repeat it unchanged to recover names.
Commit: as soon as a part works, by <the project's commit convention>. Attribution lines: only those your own session gives you, never mine; none given, none written.
Before each commit run the project's pre-commit checks (<the command, or "none">) and report their result.
Report: the commits, the numbers of each run you made (passed, skipped and why, time) with the commit each run
covered and the log file it wrote and, for the pre-check, what it selected, how many tests it
collected, its time against its budget, what it left to the gate run, any tests a budget stop left unreached, and the worker count
(for a pre-check not run, each command tried and its error), the default-branch commit you rebased onto, the files changed, what you verified and what you left
unverified, each case of the spec with no test and each part not built, and each choice you made that this brief left open, as
"chosen by the developer, not asked".
```

Do not quote the full suite's measured time in the developer's brief: a fast full suite reads as an invitation to
run it. The time belongs in the ask to the user (step 2).

Before you start a developer, or a run of your own, while another run or agent is active (a full suite, a batch, a
second developer in its own worktree), name what the two would share: a test server, a test database, a build output,
the machine's cores. A separate worktree keeps their files apart, not these. The brief's *Shared with other work* line
is never deleted: with nothing else active, or nothing shared, it says so. Otherwise wait for the first to end, or
have the one you are starting take turns the way a gate rule the project records says (a lock, a worker cap), written
into its brief. A run already going cannot be changed, and an agent already running learns of it only from a
message, where your tool can send one, and follows it from its next run on. Where the project records no way to take
turns, ask the user before starting the second. **Where the run register is delivered** (`work_while_waiting`,
0.223.0), a heavy run started through it takes turns for the machine's cores with every other run started through it,
other sessions' included (except two short runs at a time, 0.338.0, and a run that leaves this machine mostly idle, 0.239.0), so for the cores that is a way to take turns, and the brief tells the developer to start its
runs of more than about a minute through it. Runs started without it are not seen, and a shared test server, database
or build output still needs its own way; a lock or cap the project records still decides.

When the developer runs in the background, arm its watcher in the same turn. It wakes you once new commits on its branch
have stopped and the agent has been idle for 2 minutes, after 10 minutes with no commit, no file change, no growth in its
run log and no run of its waiting in the run register, after 30 minutes of changed files with no commit (0.349.0), and at its budget (an hour if it has none) whatever it is doing
(moved from `AGENTS.md` in 0.287.1). The budget is the task's, kept across its follow-up briefs; a follow-up or a larger
budget is told to the user with the minutes so far. If the final commit or file the task asked for is there, stop
waiting: hand the output to its reviewer (a developer's change once its pre-check on that commit has passed or is
reported not run), or run the next gate yourself where it has none. On Claude Code, use `CLAUDE.md`'s
*Starting a subagent that writes in the background*, and give it the task's run log folder, on every re-arm too. Always name that folder in the task brief, for every
run it asks for, a re-run by name included, not only the selection command: the
watcher counts a growing log as progress, and a folder the developer picks itself is one it cannot see. On a tool that cannot wake you, run the developer in the
foreground (`AGENTS.md` → *Delegating to an agent*).

On Claude Code, a notice that the developer *called SubagentHandback again … and was refused* means that report did
not reach you through the hand-back. Read the branch and the run log folder meanwhile. One measured cause: the
developer reported while a background command of its own was still running. **Where the notices say its background
work still runs, or that it cannot answer sooner, don't just ask for the report again** (0.211.1; it was refused
again in BE-terna Retail, 2026-11-30). Unless the developer has messaged it to you since, ask it by message to
write the report to a new file in the run log folder (with none named, a git-ignored path in its worktree that you
name), with each command it still has running: its background task id and what it does. Re-arm its watcher before
you wait for the file, keeping `t0`. Then stop with `TaskStop`, by that id, what only waits (a loop on a file or a
process); with no id, tell the user instead. A test, build or publish is not stopped on this ground: past its budget, whoever
started it stops it (`docs/process/PR_GATES_RECOVERY.md`). Once you have the report, by file or
message, a later refused notice for it needs nothing. Where no notice says either, and you do not have the report,
send it a message asking for it.

## 2. To the code-reviewer — round one

**Hand the reviewer the diff and its sources; a developer's claim below (a pre-check passed, a test proven) goes with
the evidence it rests on, as a claim to weigh** (`self-review`, *What a review brief hands over*).

**Build the caller list before you send it** (0.199.1). The code-reviewer holds no `serena` (it has no read-only
mode), so without your list its caller search is text search or a graph built before the change. Where `serena` is
connected, run `find_referencing_symbols` yourself for each symbol whose signature or behaviour the change alters,
and paste the result. Without it, search the text yourself and write *"text search, a graph query not run"*; where
`graphify` is connected, add that the reviewer queries it and whether its graph predates the change.

**Make the diff file from the whole range:** `git diff <base>..<head>` written to the file, and check that
`git diff --name-only <base>..<head>` lists exactly *Changed files*. **A document that a script rebuilds whole (a system map, a roadmap) goes in as its `git diff --stat` line only**
(0.346.0), marked *generated by <script>, contents left out*; never a snapshot, a golden file, a migration or a lock file, nor a file with hand-written parts. Left out without a word, a regenerated system
map raised a false Warning (BE-terna Retail, 2026-11-20); in full, two of them made a diff of 1.4 MB, of which the reviewer read a part.

```text
Review <commit range> on branch <branch> (PR #<n>). You have no shell: the diff is at <absolute path to the diff
file>.
Changed files: <list; each generated document marked: do not open it, and its absence from the diff is no gap>.
What it is for: <the problem and the fix, two or three sentences>. Already accepted by the user, do not flag: <…>.
Look hard at: <the risky parts>.
Pre-check: <passed on <commit>: <what it covered, N tests>, log at <path>. A "suite will fail" finding on one of these
tests weighs that run's log, the claim's evidence, not the claim. | ran in part on <commit>: <what ran, N tests>; not run: <the rest, and
why> | not run: <why>; what did run: <a compile, proof runs by name, or nothing>; read it for what only a run would
show>.
Tools: <each MCP server in the code-reviewer's `tools:` list that this task needs, and what to use it for; leave the others out, unmentioned, Recallwright too: its notes go in the next line>.
Notes: <the Recallwright notes that bear on this change, each a claim to weigh: name, what it says, whether a re-check is due; or "none fits". No Recallwright here: leave this line out>.
Callers of the changed symbols: <symbol: callers, from <the query, named> | text search, a graph query not run>.
Writers of the data a new check guards: <the developer's list, a claim to weigh | no such check in this change>.
Report findings by severity with file:line, and state what you examined.
```

## 3. To the developer — the findings

```text
The review of <range> <passed with N suggestions | found N findings>. Apply <all | these>: <numbered list, each with
file:line, the reviewer's text quoted, and the fix it names — never an "or" offering a smaller fix than the finding asks.
The main session, not the developer, decides a finding it would narrow: one whose full fix widens the change stays open
for the user (`self-review`), any other is sent whole; this change's findings only; the review's pre-existing problems
go to the user, not to you>.
<If any fix touches code, or the review says the running suite will fail:> If a run of yours is still
going, stop it now <and say so; I stop the full suite I am running>: the gate runs once, after the last fixes are
reviewed. <Wording-only fixes, with a run of yours still going:>
Commit nothing until your runs end.
Then: <if a run failed: re-run the failing tests by name until they pass, and report any that passed with nothing
changed (`AGENTS.md`);> <for code fixes: compile with the project's analyzers and name each new warning, commit, prove each new or changed test — it passes as is and fails with
its fix reverted, each run selected by name, never the unselected test command; a test changed with no fix to revert (a stale expectation, a fixture, a rename) is run once, and
you say why — <for a script that needs the user at the PC: repeat its dry run (§1) and report the output —> and commit again what a proof changed,
as before, without rebasing. Do not run the pre-check or the full suite: these fixes
are reviewed first, and I will ask for the runs when that review passes. | for wording-only fixes: commit, then
pre-commit's checks.>
Write each run's per-test results as it goes to its own new file in <run log folder, as in the task>.
Fix every place a finding applies to in this change's code or in the same document: search for them. Name places elsewhere, and leave them.
Report each finding by its number: applied (each file:line as it now stands, reopened after the edit, and the terms you searched), declined (why) or
open (why), with the counts; then the commits, each test you proved and how, and whether you stopped the
earlier run. Then end your turn: the runs come in a later brief.
```

## 3b. To the developer — the runs, once the last review passes (or, for the full run, once the user has said yes)

```text
<The review of <range> passed. | Your pre-check passed on <commit>, and the user said yes to a full run on it.> Now <the
pre-check only: report it and end your turn; a full run needs the user's yes, and I ask once your pre-check has
passed | the full suite once: the user said yes to this run on <commit>; its budget is <as `docs/process/PR_GATES_PRECHECK.md` sets it> | the pre-check alone, the gate the user approved for this PR | the pre-check only: <the project's gate rule>
says a pull request needs no full run; report it and end your turn | only the tests of the files the fixes changed, by name: <list>
(`docs/process/NOT_LIVE_GATES.md`, point 4; read "the pre-check" below as these tests); report them and end your turn | the pre-check only:
the full suite is long or not yet measured, so I run it, on the user's yes, after
you report>, on <commit>. The pre-check stays the change's own tests by name, as
in the task. Shared with other work: <as in the task brief, checked again now>. Run each as the task brief's Gate line says (through the register where one is delivered, its budget as `-BudgetMinutes`; otherwise under a timeout set to its budget), with per-test durations and its per-test results written as it
goes to its own new file in <run log folder, as in the task>, and commit nothing while it runs. If a run fails,
re-run the failing tests by name until they pass (one that passes with nothing changed is not fixed, `docs/process/PR_GATES_RECOVERY.md`).
The same failure a second time after your edits is a fix loop: follow `diagnose-bug` from step 3
(`docs/process/PR_GATES_RECOVERY.md`) and put its hypothesis in your report; if that next fix fails too, stop, report
with the run log's path and what you tried, and end your turn.
A code change for it is a new fix round: commit, report and end your turn. Otherwise commit any change, run the
pre-check again, then report and end your turn: a second full run is a new ask to the user. If a test found flaky
fails again, stop and report it. If a run is stopped for any
reason but fixes, read its log and follow `docs/process/PR_GATES_RECOVERY.md`; never repeat it unchanged to recover names.
Report the pre-check and gate numbers with the commit each run covered, skipped tests and why, what the pre-check
selected (how many tests) and left to the gate run, any tests a budget stop left unreached, the worker count, each run's time
against its budget and the log file it wrote.
```

## 4. To the code-reviewer — round two

```text
Second round, only what the fixes changed: <range>, diff at <absolute path> (made as §2 says, over this range). Changed files: <list>.
The fixes answer these findings of the previous round, each quoted as that round wrote it, then the developer's outcome and its place:
<numbered list, copied from the file step 3 saved, or from the session record of a paused review; and the failed tests they
answer>. Judge each against its quoted text, not the developer's account.
<Only when a finding's text is in neither place:> Text lost: <labels>. Never call these resolved: review the original
range <base>..<head before the fixes>, diff at <absolute path>, afresh for them.
Not applied, do not raise again: <number: declined and why | pre-existing | open, or "none">.
The developer's proof of each changed test: <how each was shown to fail without its fix, or, for one run once,
why>.
<If a fix changed a symbol's signature or behaviour:> Callers of the symbols a fix changed: <as in round one>.
Notes: <as in round one, written out again. No Recallwright here: leave this line out>.
Check each was done correctly, that each proof holds, and that nothing else changed.
Report findings by severity with file:line, and state what you examined.
```

## 4b. To the doc-writer — a new feature's pages

Only where `docs/process/FEATURE_MANUALS.md` exists and says that something is due.

```text
Write the pages for a new feature, on branch <branch> in <worktree path>. Read docs/process/FEATURE_MANUALS.md first.
The feature: <what someone can now do, in one sentence>. For: <who uses it>.
Due: <manual test steps at <path>> | <user manual page at <path>, in <language>> | <technical page at <path> for <extension point>>.
Existing pages to extend: <paths, or "none found in <folders looked in>">.
Take it from: the code in <files>, the functional spec <path, or "none">, the diff <base>..<commit>.
Notes: <the Recallwright notes that fit, as in the developer's brief; or "none fits". No Recallwright here: leave this line out>.
Change no code and commit nothing: the main session commits the pages when no test run is going.
Report each page's path, the source of each step, what is marked "not carried out yet", and every gap you could not fill.
```

## 5. To the user — the pull request is ready

The user's own actions go last, after the checks.

```text
PR #<n> is ready: <link>. Not merged; the merge waits for you.

Checks:
- Code review: <rounds and results; N findings: applied, declined (numbers and why), pre-existing, open (each named)>.
- <Only for a change to no file that a test or the build reads, in place of the next three lines: "Tests: not applicable:
  no file a test or the build reads changed (<N> files looked at)".>
- Pre-check on that commit (<commit>, rebased onto <default branch>): <what it selected and why>, <left to the gate run: the kinds,
  or "none"; source files with no paired test, or "none">, <N tests> at <worker count> workers, <passed | stopped at its budget: N tests not
  reached, left to <the gate run | the batch | CI> as you decided>, <time> against a budget of <budget> minutes. |
  <not run | ran in part: what ran>: <each command tried and its error>; <ran later on <commit>: <result> | you
  decided on <date>: <left to the gate run | the batch | CI | accepted without it>>.
- Full test run after the last code commit (<commit>): <passed>, <skipped and why>, <time>, on <where> | <"full
  suite not run locally: you approved the pre-check above as this PR's gate; CI's full run passed on <commit>,
  <link>"> | <"full suite not run: you declined it on <date>"> | <"full suite not run: <the project's gate rule>; it runs in <the next batch | CI>"> |
  <"full suite not run: the pre-check could not run; you decided on <date>: <…>">.
- Full-suite time: <measured, from this PR's full run, or the open finding's figure for a scoped gate, or "not run">: <"under
  ~20 minutes" | "over ~20 minutes: <where the time goes>, raised on <date>">.
- pre-commit checks after the wording-only commit <commit>: <result, or "none made">.
- Browser look: <what was walked through, or "not a web UI change" | "no browser tool connected" | "not looked at: <why>">.
- Manuals: <the paths, with "test steps not carried out yet" where that is so> | <no new feature> | <"none: you decided on <date> to go
  without them"> | <the project has no such rule: leave the line out>.
- <Only when the plan or the spec says something comes before this merge:> Before this merge: <each such step: done, how it is known | not done>.
- CI: <result, or why none ran — for a scoped gate, its full run must have passed (above) before this report; for a change no
  test reads: "<workflow> is still running, and this change does not need it">.

Next steps:
- <Anything the user must check by hand, if any.>
- <Only where the git guard denies agents the merge:> Merge: yours to do, in the web UI or with `gh pr merge` (on Azure DevOps, only the web UI).
```

**Where you may merge, ask for the merge with the question tool, right after this report** (0.346.0; `write_for_the_reader`, obligation 6). The user's own yes to it is the instruction to
land, also in the turn that opened the pull request (`pr_merge_approval`). Name in the question each step
that should come before it and is not done. A *say "merge"* in plain text waited 36 minutes in BE-terna Retail (2026-12-26); asked as a question, it was answered at once.

## Why the delegation rules say what they say

Reasons moved out of `AGENTS.md` in 0.212.0. The decisions are there and govern.

- **Naming the MCP servers.** A subagent starts with none of your context and no idea which of its tools you meant it
  to use. That covers a search, an investigation, a mapping job, a review. Text search is the zero-friction path, and
  an agent left to itself takes it. Without the input the roster names, a reviewer returns a verdict over nothing.
- **Never writing that a server is *not needed*** (0.293.1). Measured 2026-12-23 on one PC, Claude Code, 81 agent runs that held
  `recall`: of 12 whose brief said Recallwright was not needed or not to be used, none called it; of 58 whose brief gave no word on using it, 54 did.
  Since 0.316.0 the notes come with the brief, so a missing `recall` is no longer the harm; the same skipping would hit any other server.
- **Naming no tools in a test of the agent's own instructions.** Telling it what to use hands it the answer, and the
  run then measures your prompt rather than the agent. A review starved of its diff is a verdict over nothing whether
  or not it was a test.
- **A condensed result, and the file first.** Whatever a subagent returns lands in your context. Its context limit can
  be smaller than yours, and an agent that runs out before writing anything loses all of its work.
- **Keeping your own context small.** Every line in it is paid for again on each later turn.
- **A separate worktree for overlapping spec work**, so the branches don't collide.
- **Why the delegation lines in `AGENTS.md` are short** *(0.215.1: moved out of the always-loaded text)*:
  - A pull request carries a fixed cost: design grade, review, a full test run, a merge.
  - MCP servers left unnamed in a brief tend to go unused.
  - (Two agents here are reviewers — the other, `design-reviewer`, runs before the code exists.)
- **A finding travels in the reviewer's words, both ways** (0.259.0). On 2026-12-15 a review asked for one shared
  helper for a block added 4 times; the findings brief offered "or" a smaller fix, the developer took it, and round two
  checked the developer's account, so the finding read resolved with 4 copies left until the user saw them.
- **The review is saved to a file** (0.288.1). BE-HUB-System, 2026-12-21: a branch was paused after its fix round
  and the record kept labels and a short summary (W1 to W3, S1 to S7), not the review's text. The next session's developer inferred from a commit which fix
  answered which finding, and said its mapping could be wrong.
- **Reading the run's log at the budget or a repeated failure** *(moved out of `AGENTS.md` in 0.271.1)*: BE-HUB-System,
  2026-12-14, six failing trials read as progress, the cause in the first one's log.
