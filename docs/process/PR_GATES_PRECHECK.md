# Gates on each pull request — the pre-check and run budgets — Znalica

This is part of `AGENTS.md` → *Gates on each pull request*, moved here because it is needed only around a
pre-check or a gate run: when a change may need no test run at all, when its log folder is chosen, when it is selected or given a budget, when a pre-check
collects no tests, and when a reviewer reports that a running suite will fail. Open it then. A gate rule the
project records for itself (such as `docs/process/INTEGRATION_BRANCH_GATES.md`) still wins over it, for what it
covers, except the pre-check's selection (second bullet). The user's yes for a full-suite run and the other gates are in `AGENTS.md`; what to do after a failed,
stopped or over-budget run is in `docs/process/PR_GATES_RECOVERY.md`.

- **No test run for a change to no file that a test or the build reads** (0.314.0; the user, 2026-12-27) — no
  pre-check, no full run, and no wait for a CI test run. **Why:** a test shows something new only when a file it
  reads has changed. Otherwise a pass says nothing about the change, a failure comes from somewhere else, and the run
  still costs its minutes and holds up the merge.
  - **Judge every file the pull request changes, by who reads it, not by its extension.** A document counts as code when a
    test or the build reads it (a specification a test parses, a README whose numbers a test checks), or when a generator
    makes from it something they read. A tracker that only a document generator reads does not: it gets that generator's own check.
    Test fixtures, build and test config, the CI workflow file itself, and a hook or script that has tests always count. Not
    sure → search the tests and the build files for the file's name and its folder; still not sure → it counts. One file that
    counts is enough: the pre-check and the gates below apply to the pull request.
  - **Exception: a template delivery** changes agent instructions and the packet's own scripts, not the project's code. The
    delivery runs or skips those scripts' suites itself, so the project's suite is not run for it, unless one of the
    project's tests reads a delivered file.
  - **A cheap check of the text itself stays:** a secrets scan, a link check, a check of generated documents.
  - **Report it as** *"tests not applicable: no file a test or the build reads changed (<N> files looked at)"*, never as *passed*.
  - **CI starts a test run anyway, or a required check waits for one** → do not cancel or bypass it, and start no
    local run beside it. Report the pull request ready without waiting for that run, and say that it is still going; a required check still
    holds the merge itself, and a failure it shows is reported. Tell the user which workflow it is, and offer a change by the **workflow** agent, whose file has the
    pattern that keeps a required check from hanging. A gate rule of this project that asks for the run wins until the user changes it.
- **The pre-check runs the change's own tests, by name, and nothing wider** (0.267.0; the user, 2026-12-16: agents
  spent whole days on wide pre-checks instead of code). It runs the test files the change adds or edits, and the test
  file of each source file it adds or edits — the one the project's layout pairs with it (`test_<module>.py` beside it
  or in the mirrored tests folder, `<name>.test.ts`, the test codeunit or project named for the object). Take the
  pairing from the project's layout or its selection script's by-file mode, never from memory. **Nothing else:** no
  callers, no listing tests, no search for an old value or for tests that loop over a set, no package or folder, and
  never a selection tool's wider plan — also where the project documents that tool or its plan as the pre-check: this
  rule wins over a project's gate rule on the selection (the user, 2026-12-16). A source file with no paired test is named in the gate report as having none. **Three additions, by name:** the tests
  a failed run showed failing that this change fixes (a red batch, a failed gate run) — they prove the fix; and, for a changed
  document that counts as code (the bullet above), the tests found to read it, since it has no paired test (0.314.0);
  and **one version check that the project's gate rule names** (0.349.0; the user, 2026-12-29): a test that takes under a minute and fails when a change under the folder
  that rule names did not raise the version. In one project it failed first in the full run, which cost a fix round, a review and a second full run. A gate rule can
  add no other test this way.
- **What the pre-check does not run is the gate run's.** A changed contract's callers, listing tests that pin what
  the change registers, removes or renames, tests that pin a value it moves, tests that go through a whole set it
  changes, the database tests of a schema change, the readers of a changed shared file (the lock file, root build or test config, CI config): the gate
  report names each kind the change touches as left to the gate run — the full run on the user's yes (`AGENTS.md`),
  CI, or the batch. A change many tests depend on widens neither the pre-check nor, by itself, the ask.
- **Its budget.** A figure the project's gate rule sets wins (`AGENTS.md`); otherwise about 8 minutes, setup
  included. A change's own tests rarely come near it; one that does is named in the report. **Within its budget it needs no yes of its own**, also
  where it holds most of the CPU (0.320.0; `work_while_waiting` asks for one for other heavy jobs); a full suite does, unless a gate rule says that it starts without asking (`AGENTS.md`). A run past its budget is
  stopped: `docs/process/PR_GATES_RECOVERY.md` → *A run past its budget is stopped*. Too slow is never a reason for a full run.
- **A long pre-check is cut into parts before it starts** (0.319.0). A run stopped at its budget gives no complete result; a
  part that is stopped loses only itself. On 2026-12-27 five of one project's longer runs were stopped, about 43 minutes, while
  another's 16 parts, of 2 to 4.5 minutes each, all ended.
  - **Add up the selected tests' times first**, from the newest logs in the run log folder that measured them (setup and
    teardown included), and say how many tests no log measured. Too many without a time to judge the sum → run it whole, with the runner's
    per-test durations on (`pytest --durations=0 -vv`), so that the next one can be cut. A runner prints those at its end, so a stopped run has none: take its
    time divided by the tests it reached for each of them.
  - **Over the budget** → narrow the selection before you start: keep the tests the change adds or edits, then the paired
    tests, as many as fit. Report it as *"passed in part: N of M; left out: <names>"*, never as a plain pass. With no failure it counts
    as passed wherever these files ask for a passed pre-check, so the review and the ask for a gate run may follow. The tests left out go to the gate
    run, the one case where that is their first run; where no gate run is due, the user decides about them before the merge.
  - **Over about 5 minutes, within the budget** → parts, each of whole tests, with about equal time. Name all of them, with
    their tests, before the first one starts. **Count the setup in every part:** a part whose time, setup included, does not fit its share with
    some room → no parts, one run. A shorter pre-check is one run too.
  - **The parts share the pre-check's one budget: their budgets add up to it, never to more**, and each is under 5 minutes.
    With the usual 8 minutes that is two parts of 4. Parts that run side by side count in full, and a worker cap
    covers them together.
  - Each part is a run of its own: its own log, and its own register entry with its share as `-BudgetMinutes`.
  - **A part stopped at its budget:** the other named parts still run; the stopped one is not run or cut again, and the
    tests it did not reach join no other part. The pre-check has not passed: report the unreached tests by name, as below.
- **Under a timeout, and through the run register.** Run every run that has a budget under a timeout
  set to it, never shorter: the shell tool's own timeout setting where it has one (Claude Code's Bash `timeout`),
  and a `timeout N` typed into the command, where one is used, at the budget too. A shorter one stops a run that is
  within its budget, and the exit code it leaves says nothing about the tests: read the run's log file. **Where
  `.claude/scripts/run_register.ps1` is delivered, start every gate run, and every pre-check of more than about a
  minute, through it** (`work-while-waiting`): the command this project documents for the run (its gate script, its
  test runner) goes whole into `-Run` (a shell script: which `bash` that finds is in `work-while-waiting`), with
  `-Heavy` for a full suite and any run that holds most cores. A project's own command never exempts the run: on
  2026-12-08 one project's documented gate script, which names no register, ran beside other sessions' heavy work on a
  loaded PC and went over its budget (0.227.1). A run started through the run register takes its budget as
  `-BudgetMinutes`, counted from its `STARTED` line: its wait for another session's run is not part of the budget. **Give
  `-ExpectMinutes` too:** a run that expects 3 minutes or less starts beside another session's heavy run (0.338.0).
  Where the project's command keeps a budget of its own and documents time it spends beyond it (a probe, a setup
  step), `-BudgetMinutes` is that budget plus that time, so the register never stops a run within its own budget. Run
  in the foreground (a pre-check, a subagent), the tool's timeout is `-MaxWaitMinutes` plus the budget, kept within
  the tool's maximum, `-HardBudget` keeps the register from adding extra time (0.333.0), and no `timeout N` wraps the call; a gate run longer than that maximum starts the register in
  the background, as `work-while-waiting` says.
- **A pre-check stopped at its budget has not passed**, and does not run what it did not reach. Re-run by name only the
  tests its log shows failing, as `docs/process/PR_GATES_RECOVERY.md` says, and report the unreached tests by name.
- **A worker count the brief or a gate rule sets is a cap** (such as `-n 2`, where the runner takes one): never raise it. Add test paths or a by-name
  filter to the command it gives, and the per-test log, durations and run register the other bullets ask for; change
  nothing else that selects or parallelises the tests, and say the count used in the report. The cap holds for every
  run, by name included.
- **Every pre-check and gate run writes each test's result to a log file as it goes**, each run its own new file in
  a folder inside the worktree that git ignores. The main session chooses that folder and names it in the brief:
  `git check-ignore <folder>/` confirms it, and where the project ignores no such folder, it adds one to the file
  `git rev-parse --git-path info/exclude` names. A report the runner writes only when the run ends (`--junitxml`, a
  JSON report) is not that log: write it beside the streamed per-test output, never instead. With only that report,
  the folder does not grow while the run goes, so a long run reads as `STALLED` to the watcher, and a stop loses it.
- **A pre-check that collects no tests.** A pre-check that collects no tests has not passed: check the selection,
  and if the change truly has no tests to select, say so. The gate run confirms: it is never the first run of the
  change's tests, except those a pre-check too long for its budget left out by name (above). A pre-check that cannot run (the runner missing, a test container or server not answering) is not
  a selection problem: `hand-off-a-change` step 2 says how it is reported.
- **The gate run's budget.** The gate run's budget is its measured time (the wall-clock time of the last full local
  run, setup included, as the project's gate file or that run's log records it — never a figure from memory) and
  half again; a budget the gate file states is used as it stands. A run past its budget is stopped and reported, and
  its selection is checked before anything re-runs. A gate run not yet measured has no budget to stop at: one past
  about 20 minutes is reported to the user, who decides. Only the user raises a budget.
- **A full-suite run that is not yet measured or whose budget is over about 8 minutes is the main session's**: on
  the user's yes it starts it in the background — under its timeout where it has a budget; an unmeasured one runs
  without one and is watched — with a watcher, stops it itself when fixes come, and the developer runs only a
  pre-check.
- **A reviewer reports that the running suite will fail.** When a reviewer reports that the running suite will fail,
  send that to the developer with the findings at once, as a fix that touches code, and the run still going is
  stopped by whoever started it. A fix that changes code then follows `AGENTS.md` → *After fixes that change code*;
  with no such fix, the main session reads that run's log, follows any failure there as after a failed run
  (`docs/process/PR_GATES_RECOVERY.md`), and otherwise asks the developer for the pre-check, then the user for the
  gate run where one is due (`AGENTS.md`).
