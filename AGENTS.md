# Znalica — Agent Instructions

Znalica is an educational game with a learning program for Croatian primary school pupils, grades 1–8. It is written in C# / Unity.

## Commands

- Build: `Unity.exe -batchmode -quit -projectPath . -buildTarget Win64 -executeMethod BuildScript.Build`
- Test: `Unity.exe -batchmode -projectPath . -runTests -testPlatform EditMode -testResults TestResults.xml`

## Working principles (always on)

- **Verify before "done".** Do not report success without proof — the build ran, the tests passed, the
  file is on disk. If it didn't run clean, say so and give the cause. A change to a web UI also gets a look
  in a browser when a browser tool is connected (the `browser-walkthrough` skill).
- **A step refuses because only agent-memory files (`.claude/agent-memory/`) are uncommitted?** Ask to commit them alone, or run it
  from a clean worktree.
- **Small commits, pull requests sized to their cost.** Keep each commit small, coherent and verifiable.
  Group small, related steps into one PR, and keep a large or risky step in a PR of its own.
- **Stop and ask** when blocked, or when scope grows beyond the original task.
- **Read the system map first.** If `docs/system-map.md` (or a map named here) exists, read it before
  searching the code. A change that moves structure refreshes it (`/system-map`, or hand it to doc-writer).
- **Find a symbol with `serena` where it is connected:** `find_symbol` for its definition and
  `find_referencing_symbols` for its callers come before text search. On either tool its tools may sit behind a tool
  search: load them first. Text search is the fallback, and a report that used it for a symbol says so. An error
  or an empty result for a symbol you know exists means the server is bound to no project: `activate_project`,
  then retry. Serena sees the checkout it started in, so for a branch in a worktree, correct its callers by the diff.

## Standards

- Where a value genuinely is a constant (`look_before_you_write` decides that):
  prefer enums/constants over magic strings; externalize user-facing text.
- **Change only what the task needs.** Every changed line traces to the request; no speculative features or
  abstractions; name an unrelated problem rather than fixing it. A bug fix finds every caller and fixes the
  shared cause once.

## Agents in this packet

What each does is in its own description. Here: what to hand it, and where its result goes.

- **architect** — upstream of the developer; writes no implementation code.
- **design-reviewer** — runs **before** the developer builds; fixes go back to the architect. **It has no shell — hand it the spec paths**, the functional spec's too: without that one it grades code-fit only.
  **It does not grade a functional spec:** `spec-reviewer` does, where this project has it, and a grade the spec came with stands.
  With neither, the user's go-ahead (`plan_quality_gate`) is the review; say that no agent graded it.
- **developer** — delegates a finished change to the **code-reviewer**, never the implementation itself.
- **code-reviewer** — reviews the diff **it is given** (no shell — hand it one); never fixes. Fixes go back to the developer.
- **reader** — never edits, no shell. **Give it the question and the
  folders to search, or a log file's full path.**
- **translator** — never code.
  **Give it the language and the files** (C/AL: and whether the object files are UTF-8).
- **workflow** — GitHub Actions and CI/CD.
- **doc-writer** — documentation, user manuals and manual test steps; keeps the system map and roadmap current.

## Delegating to an agent

A subagent inherits your **tool list, not your routing decision**. So whenever the task is to **find, read or judge
code**, **name the MCP servers in that agent's `tools:` list and say what each is for**. **Leave out a server the task does not need; never write that it is *not needed* or not to be used** (0.293.1).
The roster above names the input each reviewer needs. **Name the system map too**, where there is one, for a
question about where something lives or what depends on what: its path, and the `system-map.json` beside it for an
exact dependency. In a worktree, say that the code-navigation server reads the main checkout, so the map and a text
search of the worktree come first.

**Exception — when the delegation is a test of whether the agent's own instructions work, name no tools.**
Pass the task as written, and record that the prompt named no tools. **This suspends the tool-naming above and
nothing else:** the diff, the file list and the task itself are still yours to hand over.

**Output no reviewer reads is unread until you read it**. Before you commit, send or build on rows, data, a
spec or a note a subagent wrote, read it, or have `reader` check it against its source, with its hand-back's caveats.
A claim it did not mark as read from a source is checked, or marked unverified.

**When a subagent that writes goes quiet, check the work, not the agent.** *Writes* means the task: one that changes
no files and starts no test run needs no watcher. Otherwise arm a watcher as you start it (when it wakes you:
`hand-off-a-change`, *arm its watcher*); it wakes you at the task's budget, an hour if it has none. **At the budget, and when its run
log shows the same step failing a second time,** read that run's log (below), ask the agent what blocks it, and tell
the user in one line before anything runs again. Where your tool cannot wake you, run
the agent in the foreground. Before saying it is "still working", or waiting on its report, look at what it produces: `git log` on its branch,
the files it writes; once the output the task asked for is there, stop waiting (`hand-off-a-change`). A suite run the agent starts after that commit is still its own: take it over
only when the agent ended without reporting it, and read its log before anything starts again
(`docs/process/PR_GATES_RECOVERY.md` → *A run stopped before its end*). When its run goes over the run's budget, stop
the agent where your tool can, check the run's processes, and report it, as *Gates on each pull request* says.
A grade stays the reviewer's.
A writing agent's final report is a summary, not a gate; a reviewer's is its output: wait for it, or run it again.

**Ask for a condensed result, and on long work for the file first:** findings with paths and line numbers, not pasted
content. For a long job given to an agent that writes, have it create its output file first and fill it as it goes.

**Keep your own context small.** Send finding and reading code to `reader` — a whole file, several files, a search
across folders — not to a general-purpose agent, which runs on your own model. **Wherever a gate says to read a run's
log, give `reader` the log's full path:** it lists every failure, and the decision stays yours. Read yourself only the
lines you are about to change, and open the lines a reader cites before you edit on them. Code changes go to `developer`;
translating texts, captions kept in source included, goes to `translator`.

**Never run on another project's environment** (its interpreter, venv, `node_modules` or tools; this repository's
own worktrees are not another project). A refused or failed install or setup is reported, not worked around. The
user, or a subagent's caller, may allow it only read-only (nothing installed, no cache or bytecode written), and
only after that project's session, or the user, was told what will run.

## Gates on each pull request

Keep every gate; repeat one only for a reason. **A gate rule this project records for itself** — in a section of
this file it added, or a file such a section names — **wins over the bullets below and over the
`hand-off-a-change` briefs**, for what it covers (when the full run is due, what a fix round re-runs); it replaces the ask below only as that bullet says. **Open it
before a pre-check or gate run and take the budget and log command from it** (never a wider pre-check): a time in agent memory or a note is a
pointer to check there, never the budget. Where `docs/process/INTEGRATION_BRANCH_GATES.md` exists, it is such a rule. So is `docs/process/NOT_LIVE_GATES.md`:
where it exists, read it before you plan or split work.

- **Code review: one round, then only what the fixes changed.** The developer fixes the findings. A fix
  that changes code — production code, a test, a fixture, config — is re-reviewed, as `self_review`
  requires. A fix that changes no code (wording,
  comments, docs) is met by the developer re-reading it whole.
- **A change to no file that a test or the build reads gets no test run, local or CI, and waits for none:** a pass
  would say nothing about it. What counts: `docs/process/PR_GATES_PRECHECK.md`.
- **No agent starts a full-suite run on its own decision.** That is the test command with no selection, or one
  selecting the whole suite, run locally (not CI's). It needs the
  user's yes **for that run**. These are not that yes: a rule saying a run is due or required, or that a pre-check
  is the full suite; a standing "start without asking"; an autopilot answer; an earlier yes. Only a gate rule saying
  in those words that a run starts without asking replaces the ask. **A gate rule saying a pull request needs no full
  run of its own settles it:** none is asked for on that pull request, whatever the change touches; the pre-check is
  its test gate, and the report says the full suite was not run and where it runs (the rule's batch, CI). A change
  many tests depend on is never by itself a reason to ask (`docs/process/PR_GATES_PRECHECK.md`). Where no gate rule settles it, ask after the pre-check passes: commit, reason,
  measured time, what the pre-check covered and left. A re-run is a new ask. On a no, report the gate as scoped and do not ask again for that commit.
- **One full suite run after the last code commit gates the PR**, and reports per-test durations. Nobody commits to
  the branch while it runs; a commit made during it means a new run, after that commit's review if it changes code. If
  review fixes will touch code, stop a run still going. The pre-check on the final rebased commit runs before the first
  review, which waits for it to pass or be reported not run. **Once the first review is sent, after fixes that change
  code — a review's, or a failed run's — the pre-check and the gate run wait until the review of those fixes passes**
  (`hand-off-a-change`, steps 2 and 3).
- **Rebase onto the latest default branch once: after the last commit the task asks for, before the pre-check and
  the review**, so these and the gate run cover the rebased commits. Fix rounds do not rebase, and the default branch moving later
  restarts no run by itself; a later rebase and its force push are the main session's (`hand-off-a-change`, step 1):
  `--force-with-lease`, never `--force`.
- **A pre-check of the change's own tests, by name, comes before each gate run** — nothing wider, never the full
  suite in its place. **Before you choose a run's log folder, or select or budget a run — and when a reviewer
  reports that a running suite will fail — open `docs/process/PR_GATES_PRECHECK.md` and follow it.**
- **After a failed, stopped or over-budget run, or a gate run over about 20 minutes — before anything re-runs or
  you stop or report a run — open `docs/process/PR_GATES_RECOVERY.md` and follow it.** **The same failure twice
  after your edits is a fix loop:** stop patching and follow `diagnose-bug` from step 3.
- **A gate report names the commit it ran on and what it covered.** A scoped run says so, in the form
  *"pre-check gate: <what ran>, N tests, on <commit>; left: <kinds>; full suite not run"*, never *"tests pass"*.
- **Where `docs/process/FEATURE_MANUALS.md` exists and the change adds a feature or an extension point**, open it once the
  code review has passed: the pull request is not called ready until the pages it names exist or the user goes without them.
- **Use the `hand-off-a-change` skill** whenever you hand a change to the developer or the code-reviewer,
  route review findings back, or tell the user a PR is ready: it has the gate order and a block for each.
- **Overlap is allowed.** While a PR waits for merge, the next PR's spec work may start, in a separate worktree. A
  linked worktree of this repository, beside the project too, is not another repository (`cross_repo_guard`): spec work and
  commits on its own branch need no extra confirmation. Name the worktree in the task.

## Rules

Topic- and path-scoped rules live alongside these instructions (`.claude/rules/`, plus
`.github/instructions/` copies if delivered). They extend — and where stricter, override — the standards above. Why a rule exists, where it has a
rationale file: `docs/rules-rationale/<rule>.md`. A skill named in these
instructions, a rule or an agent's lives at `.claude/skills/<name>/SKILL.md` (Copilot: `.github/skills/<name>/SKILL.md`):
an agent with no skill tool reads it there. **Asked how work is going** — where the time or spend went, what
stalled, how much rework → the `work-monitor` skill.
