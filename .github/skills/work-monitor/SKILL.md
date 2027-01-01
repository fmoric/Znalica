---
name: work-monitor
description: Use when asked how work is going, where the time or money went, what is stalled, or how much rework a change took — reports runs over budget, stalls, spend and rework from records already on disk. Reports only.
---

# Work monitor

A summary, after the fact, of where time, spend and effort went in this repository. It reads what the tools and the
project already record. It never watches another session live, and it **changes nothing**: no process stopped, no
agent steered, no file written unless the user asks for one.

## 1 — Fix the window and say it

Use the window the user names: today, this pull request, since a commit or a date. With none named, use **this
branch since it left the default branch** (`git merge-base HEAD origin/<default branch>`). On the default branch
itself that window is empty: use today instead. Say which window you used, in the report's first line.

## 2 — Read the sources

**Give each source its own state**, never one state for a whole section: **read** (what was read, how many),
**not run** (the source is not here, say which), or **could not run** (it is here and failed, say how). A source
you did not read is never *nothing found*, and a count is good news only with what it counted.

**Runs over budget.**
- **Find the run log folder.** It is the folder the main session named in each task brief, where the developer
  agent writes each run's per-test results, one new file per run. A brief from an earlier session is not readable
  from here, so look on disk: the folders listed in the file `git rev-parse --git-path info/exclude` names (where
  `docs/process/PR_GATES_PRECHECK.md` has the main session add it), then a git-ignored folder inside the worktree
  that holds test logs, confirmed with `git check-ignore <folder>/`. Ask the user if neither settles it. With no
  folder found: *not run: no run log folder found*.
- **Measure each run file in the window.** A `review-*.md` file there is a saved code review, not a run (0.288.1). A run's start is the first line's time, or else the file's creation time.
  Its end is the last write. *(0.226.0.)* An end before its start, or at it, means the file cannot measure that run:
  a copy keeps the last write and gets a new creation time (`cp -p`, or a run log copied into the main checkout
  before `git worktree remove`), and a log written in one go at the end has no span either. Report it as *not
  measurable from the file* (*likely a copy* when its end is before its start), with the run's length from the
  agent's report where one says it, and never print a negative or zero length.
- **Read all files with one PowerShell command** (0.349.0), never a Git Bash loop that starts `stat` and `tail` per file (about 90 files passed its 90 s limit). It
  prints each file's creation time, minutes to the last write, name, first and last line; a start time on the first line still wins. An error above a
  row: that file was locked, not empty:
  ```powershell
  Get-ChildItem -LiteralPath '<folder>' -Recurse -File | Where-Object { $_.LastWriteTime -ge [datetime]'<window start>' } | Sort-Object CreationTime | ForEach-Object { '{0:MM-dd HH:mm} | {1:N1} min | {2} | {3} | {4}' -f $_.CreationTime, ($_.LastWriteTime - $_.CreationTime).TotalMinutes, $_.Name, (Get-Content -LiteralPath $_.FullName -TotalCount 1), (Get-Content -LiteralPath $_.FullName -Tail 1) }
  ```
- **Compare it with its own budget, from `docs/process/PR_GATES_PRECHECK.md`.**
  - A **pre-check** gets the budget `docs/process/PR_GATES_PRECHECK.md` → *Its budget* sets.
  - A **gate run** gets its measured time and half again, or the budget the gate file states. A gate run not yet
    measured has no budget: past about 20 minutes, it is one to report.
  - Where the file does not say which kind of run it was, say *kind unknown* and give its length against both.
  - Name each budget's source. The one hour in `AGENTS.md` → *When a subagent that writes goes quiet* is a whole
    task's budget, not a test run's: don't use it here.
- A run with a `BUDGET EXTENDED` line (0.333.0) is over budget only past the time that line names; report it as *extra time used*.
- Report, for example: *"runs: 7 files read in `<folder>`; 2 over budget — `<file>`: 14 min, pre-check, <N>-min
  budget"*.

**Stalled or idle.**
- **Stall candidates.** A run file that stopped growing more than 10 minutes ago while no line says the run ended
  is a stall candidate, not a finding: the file cannot say whether its process is still alive.
- **Live processes, on Windows.** Run the report the `leftover-processes` skill describes:
  `powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/leftover_processes.ps1`, alone and
  exactly as written, with no `timeout`, pipe or `2>&1` around it: `.claude/settings.json` allows only that string. With no
  script at that path, the search guard was not delivered: *not run*. On another OS: *not run: Windows only*. Show
  its lists as that skill says.
- **Subagent run times,** where the `activity_log` option is on, which `.claude/scripts/activity_log.ps1` being
  there shows: read `.agent-activity/*.jsonl` for the window, one line per subagent start and stop. A line's keys
  are `t` (UTC time), `tool`, `event` (`start` or `stop`), `session`, `agent_id`, `agent_type` and `parent`, and no
  others: print one line's keys before a script reads them. Pair each `start` with the **last** `stop` of the same
  `session` and `agent_id`; a subagent the waiting check sent back stops twice, and **a resume by `SendMessage`
  writes a stop and no start**. Report each subagent's type and run time, and several stops for one start as one
  run with N resumes. A stop with no start in the window: look for its `agent_id`'s start in the previous day's
  file, which holds a run resumed after midnight, before you report it as unexplained. **A `tool: claude` stop with `agent_type: null`, no `parent` and no start of its own agent id in either file is not a subagent run** (0.207.1): four projects logged such stops (2026-11-21 to -23), and a Prima NAV session that started no subagent wrote two. Count them in one line, *N stop lines from Claude Code with no agent type: not subagent runs*, and leave them out of run times, stalls and resumes. **A subagent stopped by an API error writes no stop line** (two code-reviewer runs, 2026-11-20). So a
  start with no stop, followed by later lines from its session, is *no stop line: still running beside them, or ended by an API error*, never a stall finding: the session's own
  report says which. A start with no stop and no later line from its session is a stall candidate, never a finding:
  the session may have ended, or the subagent died the same way. No script: *not run: activity log off
  (`activity_log` option)*. Script there but no folder yet: *read: no subagent has run since it was delivered*.
- **`web-fetch` runs, on Claude Code, beside the log** (0.307.5): Claude Code sends no start or stop event for its built-in `web-fetch`
  subagent, so the log never holds one. Count them from the names and times of Claude Code's own subagent files, without opening a
  transcript. `<folder>` is the project's full path with every character that is not a letter or a digit written as `-`, and a worktree has a
  folder of its own; the root is `$CLAUDE_CONFIG_DIR` instead of `$HOME/.claude` where that is set. In Git Bash:
  ```bash
  d="$HOME/.claude/projects/<folder>"; [ -d "$d" ] && echo "folder found" || echo "NO FOLDER"
  grep -ls '"agentType":"web-fetch"' "$d"/*/subagents/agent-*.meta.json |
    while read -r m; do stat -c '%w | %y' "${m%.meta.json}.jsonl"; done
  ```
  Each line after the first is one run: its start and its last write. Keep those in the window; these times are local, the log's are
  UTC. The span is the longest the run can have taken: one resumed later includes the idle time between. Report them as *N `web-fetch` runs, from Claude Code's subagent files*, apart from the log's count. Print nothing else
  from the `.meta.json` files: they hold each run's description. `NO FOLDER`: *not run: no Claude Code folder for this
  project*. `folder found` and no other line: *read: 0 `web-fetch` runs*.
- **Watchers.** Name any watcher this session armed and is still running. Another session's watchers and tool calls
  are not visible from here: say so, instead of reporting none.

**Spend.**
- **Copilot CLI:** if `COPILOT_OTEL_FILE_EXPORTER_PATH` is set and the file exists, read its **metric records
  only**, never span or log content: that file can hold prompts when content capture is on. Total the
  counters `gen_ai.client.inference.usage.input_tokens` and `…usage.output_tokens`, per agent where the record names
  one, over the window. Give the cache-read, cache-write and reasoning counters on their own lines, never added in;
  whether they overlap input and output is not documented. Leave out the `…operation.input_tokens` and
  `…operation.output_tokens` histograms, which count the same tokens again. If a
  counter's exported values only grow, it is a running total: take its last value minus its first in the window,
  never the sum of its lines. Otherwise *not measured: Copilot's OpenTelemetry file export is off*. It is turned on
  with `COPILOT_OTEL_ENABLED=true` and `COPILOT_OTEL_FILE_EXPORTER_PATH=<file>` (`copilot help monitoring`).
- **Claude Code:** *not measured: no collector*, unless the user names a collector's output file. Then read it
  for `claude_code.token.usage` and `claude_code.cost.usage`, applying the same running-total rule. Claude Code's
  docs describe usage export through OpenTelemetry (`CLAUDE_CODE_ENABLE_TELEMETRY=1` and an OTLP endpoint) and
  document no file exporter: <https://code.claude.com/docs/en/monitoring-usage.md>.
- Never read session transcripts for spend. Their format is internal to each tool and changes between versions.

**Repeated rework.**
- **Commits.** Run `git log --oneline --name-only <since-commit>..HEAD`, or `--since="<date> 00:00"` for a date window
  (a date alone means that day at the current time, so git leaves out that morning's commits; 0.334.0).
  Count reverts, commits that fix a commit from the same window, and files touched by more than three commits.
  Name the commits.
- **The open pull request,** when `gh` is installed and signed in: `gh pr view --json reviews,commits`. Count
  review rounds that asked for changes, and the commits after each. In this packet most review rounds happen
  in the session (the `code-reviewer` agent) and never reach the forge, so **0 here means none were posted, not
  none happened**: say that with the count. Without `gh`, or on Azure DevOps: *not run*.
- **Re-runs.** Count run files in the run log folder that ran the same tests again after a failure.

## 3 — Report

1. **Open with the window**, then the line that says where most of the time or effort went, naming the sources it
   rests on: *"from rework only — runs not run, spend not measured"*, when that is the case.
2. **Then the four sections**, in the order above, each source with its state and scope.
3. **Then the next steps.** Where anything is over budget, stalled or reworked, give one suggested next step per
   finding, as a question: a narrower test selection, the `retro` skill on the session, or a look at leftover
   processes. On a yes to stopping processes, hand over to the `leftover-processes` skill: it stops only the PIDs
   the user names, and never one from its *possibly a session's background job* list. Take no other step yourself.

The report goes in the reply. Write it to a file only when the user asks, at the path they name.

## What it does not do

Stop, restart or steer an agent; read another repository; send anything off the machine; parse transcripts (the
`web-fetch` count reads file names, times and the agent type only); keep
a log of its own. A recurring check is the user's choice of their tool's own scheduler (Claude Code's `/loop`,
Copilot CLI's experimental `/every`), never something this skill sets up.
