# The run register

`.claude/scripts/run_register.ps1` keeps one list of the test runs, builds and long jobs that agent sessions on this
Windows machine start through it, Claude Code and Copilot CLI alike, so that **a run waits its turn** instead of
running beside another session's heavy run (0.223.0, the `run_register` option), except two short runs at a time
(the short lane, step 2) and a run that leaves this machine mostly idle (`-MostlyWaits`, step 2).

**Why it exists.** On 2026-12-03 and 2026-12-04 several sessions on one PC started heavy test runs at the same time,
and each ran past its budget. No session could see the others' runs: process lists show them only afterwards, by name
and start time. The `work_while_waiting` rule now starts a job of more than about a minute through this script.

## What it does

```
powershell -NoProfile -ExecutionPolicy Bypass -File .claude/scripts/run_register.ps1 -Job "<label>" [-Heavy] [-NormalPriority "<name>,..."] [-BudgetMinutes N] [-ExpectMinutes N] [-MaxWaitMinutes 60] [-MostlyWaits] [-CalmWaitMinutes 10] [-HardBudget] [-Ticket <id>] -Run "<cmd.exe command line>"
```

or, with `-RunFile <path>` in place of `-Run` (0.262.0), a script file: a `.ps1` runs under Windows PowerShell
5.1, a `.cmd` or `.bat` under `cmd /d /c`. The exit code is the script's own `exit N`, else its last program's. A
`.ps1` that throws or cannot be parsed exits 1 after a `RUN FILE ERROR in <file> line <n>: <error>` line (0.299.0). Write a
`.ps1` for 5.1: no `&&`, `||` or `??`, ASCII only (5.1 reads a file with no BOM in the ANSI code page), and a log through
`| Out-File -Encoding utf8`, since its `>` writes UTF-16. A path with `%` in it is refused, as cmd.exe would expand it. Use it for any command with double
quotes, a redirect or PowerShell syntax, which `-Run` loses on its way through cmd.exe (2026-12-15: a redirect, and
pytest's `-m "…"` quotes, in two sessions within an hour). Exactly one of the two; both, another extension, a missing
file or a `%` in its path is exit 64 with nothing started. The QUEUED line names the file.

1. It writes a `QUEUED` line with every parameter it was given (heavy or light, short lane, budget, estimate, longest
   wait), so a log says afterwards how the run was called (0.230.0), and an entry for the run into your temp folder,
   `%TEMP%\agent_runs`. **A `-Heavy` run with no `-BudgetMinutes` is refused** (exit 64, nothing started; 0.230.0):
   a heavy run holds every other run on the machine, and one with no budget held them 22 to 23 minutes on 2026-12-09.
   A call nested in a registered run is exempt; it runs inside its parent's budget.
2. **It waits while a conflicting run is live**: one already running, or one queued before it, where either run is
   heavy. *Heavy* is about load: the run holds most of the cores or memory while it runs, however short. Two light runs
   never wait for each other, except in the short lane. **The short lane** (0.230.0): a light run with `-BudgetMinutes`
   of 3 or less and no `-MostlyWaits` waits only
   while the lane's two places are taken (0.338.0; one place before), and starts beside any heavy run, which in turn never waits for it. On
   2026-12-09 light runs of 1 to 9 seconds waited 2 to 30 minutes behind other sessions' heavy runs, and three gave up.
   Its budget stop ends its own processes (step 5); work it hands to a container or a running server goes on, so the
   lane limits how many such runs overlap a heavy one, not what each one's work takes. **A light run with a longer budget takes the lane by itself** (0.334.0) when it has a `-BudgetMinutes` and `-ExpectMinutes` of 3 or less, a heavy run holds it and
   a place is free; of several, the one queued first, a ticket's place counting. It writes `SHORT LANE <time>: ... starts beside ...` and keeps its budget. The others go on waiting and start together after the heavy run.
   Before that only a budget of 3 or less gave the lane, because only the budget is enforced: so a wrong estimate can keep a light run beside a heavy one until its budget
   ends. Past its estimate it no longer holds the lane against a run with a budget of 3 or less, so that one still waits about 3 minutes at most for it. In the history of 27 and 28 December 2026, 19 of the 29 light runs that waited over 30 seconds expected 3 minutes or less: 83 minutes of waiting, and 8 gave up.
   **A heavy run that expects 3 minutes or less passes too** (0.338.0), whatever run holds it, light or heavy: one heavy run in the lane at a time, and only after its wait for a calmer CPU (below). It has that wait while the other run is still going and keeps no place meanwhile, so beside a run that loads the PC it usually starts after the full 10 minutes, on a loaded PC. In the history of
   27 to 29 December 2026, 8 such runs waited 1.0 hours for 0.1 hours of work; one waited 30 minutes and ran 49 seconds. A replay of that history gave 4.3 hours of waiting for all short runs with one place and 1.0 with two, short heavy runs
   included. It took every run to be as fast beside others as alone and left out a heavy run's CPU wait, so expect less. While it waits it writes a line every 30 seconds, `RUN-REGISTER: WAITING <time> for
   <state> <project>/<job> (...)`, its blocker's budget included (`stops by <time>` once it runs), so the agent's watcher sees its log grow.
   **The line ends with the probable start** (0.341.0): `; probable start 11:52, or 12:05 if each run ahead uses its whole budget`, and so does `GAVE UP`. It plays the queue forward
   from the estimates and budgets the runs ahead gave, and is worked out anew at every look. It is no promise: it leaves out extra time at a budget, runs queued after this one, and how long a wait for a calmer CPU takes (where a run ahead
   is in one, the line says so). A run with no estimate, or past it, counts to its budget; one that then has no budget makes the start `unknown`.
   **`-MostlyWaits`** (0.239.0) marks a run during which this machine stays mostly idle, such as a deploy or a test on
   a remote host: it waits for no run and holds none, whatever its length. It needs a budget and excludes `-Heavy`
   (exit 64 otherwise). The script takes the agent's word for it. A container or VM that computes on this machine is
   not such a run: it loads the CPU like a local one, and its budget stop does not reach the work inside.
   **A heavy run also waits for a calmer CPU** (0.333.0), once no other run holds it back (one that takes the short lane: once a place is free): until the PC averaged under 60 %, read first over 5
   seconds and then over 30, with a line per look, `WAITING <time> for a calmer CPU (84 %, limit 60 %)`. The wait ends 10 minutes by the clock after it began
   (`-CalmWaitMinutes`, `0` for no such wait), or after half of `-MaxWaitMinutes` where that is shorter, and never later than `-MaxWaitMinutes` after the run queued; then the run starts anyway and writes `CPU STILL HIGH`. While
   only a high CPU holds it, light runs start past it and past the heavy runs behind it. (A run that waits this way for a place in the short lane lets only short runs pass.) Where the time ran out while another run held it, the line is `CPU WAIT OVER` instead: there was no new reading. One that passed then holds it like any other run, so with a short
   `-MaxWaitMinutes` it can still give up. A CPU that cannot be read is one `CPU not read` line and no wait. On 2026-12-28 a full suite started at about 90 % was
   stopped at its 8-minute budget; on a calm PC it took 56 s.
3. Past `-MaxWaitMinutes` (60 by default) it writes `RUN-REGISTER: GAVE UP ...`, removes its entry and exits **75**
   without starting the command. The agent reports that to you; it is not a test result. **The line ends with a
   ticket** (0.239.0): the same run started again with `-Ticket <id>` within 60 minutes keeps its first queue time, so
   it goes ahead of runs that queued after it. *The same run* means the same project folder, job label and kind (heavy
   or light, short lane, mostly waits). A ticket works once; one that does not fit gets a `TICKET <id> not used: <why>` line, and the
   run queues as a new one. While the run is away, others may start. Its longest wait counts from the new start.
4. Otherwise it runs the command through `cmd /c` (a `-RunFile` script as above) and writes `STARTED`, then `ENDED ... exit <code>; waited <time>, ran
   <time>`. A heavy run's processes start at **below-normal priority**: the processes the command itself
   starts (its children) only. Work done in a container or VM (Docker, WSL), or by a server already running that the
   command calls, is outside the job object at its own priority, so there the register helps by queueing, not by
   priority (0.227.1; from how job objects work, not measured). **`-NormalPriority "<name>,..."`** (0.226.0)
   sets the run's processes with those names back to Normal within a fraction of a second of their start, with one
   `NORMAL PRIORITY <name> <pid>` line each: for a server the run's own workers wait on with a timeout, such as a
   throwaway test database the test runner starts (`-NormalPriority postgres`), never for a process that does the
   run's work. On 2026-12-07 a heavy BE-HUB run at 8 workers started its PostgreSQL below normal, and 7 of 1,882 tests
   timed out connecting; all 7 passed at 2 workers. The cause is unconfirmed. It needs the job object (below); without
   one it writes `-NormalPriority not applied: no job object`. It applies without `-Heavy` too, since a run nested in a
   heavy one inherits below normal. Name the server's process (`postgres`), not the tool that starts it (`pg_ctl`).
   **Except where the timed process has the test runner's own name** (0.275.0): a pytest suite whose tests start a
   `python` host or child and wait for it with a timeout names `-NormalPriority python`, which raises pytest too, so
   the whole run is at Normal. Keep `-Heavy` on it: the run still waits for, and holds, other heavy runs. On 2026-12-18
   such a suite's host missed its 30 s start on two cores loaded at Normal (failed after 47.8 s and 55.4 s at
   BelowNormal; ready in 1.6 s at Normal). Name the runner only for that, never to make a suite faster.
   **A heavy run first writes how much memory is left** (0.297.0): `RUN-REGISTER: MEMORY 21.4 of 95.7 GB left to commit, 12.0 GB
   RAM free`. *Left to commit* is what Windows can still promise to programs, RAM and page file together; at zero, programs
   fail. Under 8 GB, or a tenth of the limit where that is less, the line starts `MEMORY LOW:`. It only warns, and the
   run starts. On 2026-12-23 a test database died with Windows at about 93.5 of 95.7 GB (the likely cause, not proven).
   The 8 GB is one project's own limit, not a measured one. A read that fails is one `memory not read` line.
5. **`-BudgetMinutes` counts from `STARTED`**, never from the wait: at the budget it stops the run's own processes,
   writes `BUDGET STOP ... <n> of its processes were stopped; <n> build server process(es) left running; the stop
   took <s> s, <n> WMI read(s)` and exits **124**. After 30 s of passes (a slow process lookup can add up
   to 10 s) the stop gives up, stops what is left once more, and says how many processes were still in the job: those end with the job
   when the script exits, unless it spared a build server or the run is nested, in which case they keep running. It
   stops them the same way if it is interrupted while the command runs. Which processes are the run's,
   and which build servers it leaves, is below.
   **On a busy PC a run that still works gets half its budget again, once** (0.333.0): where the PC averaged 80 % or more since `STARTED`, the run's own load included,
   and the run's own processes used at least 3 seconds of processor time in the last minute, it writes `BUDGET EXTENDED ... it stops by <time>`, and `-List`
   shows the new end. A run that hangs without computing is stopped at its budget; one that computes in an endless loop gets the extra time too. None
   with `-HardBudget`, for a nested run or without a job object. Work in a container or a server that already ran does not count as the run's own.
   On 2026-12-28 11 runs were stopped at their budget, 22 % of that day's run time; how many the extra time would have saved is not known.
   `ENDED` and `BUDGET STOP` say how busy the PC was (`the PC averaged 91 % CPU`) and how much extra time was used. On a busy PC `BUDGET STOP` also says why a run got none: `no extra time: its processor time in the last 60 s was 0.4 s`.
6. It always removes the entry, and exits with the command's own exit code. **A process the run started that is still
   running then is named at the end of the `ENDED` line** (0.299.0): `STILL RUNNING: 4 process(es) this run started (cmd
   1234, ...)`, known build servers and what they started left out. Where that cannot be checked, the line says so. It is not stopped, the register no longer lists it, and no budget ends it. On
   2026-12-25 a run file failed right after starting four test processes, which ran on for about 8 minutes unseen.

A call made inside a registered run (a script the command starts calls it again) runs at once with no entry of its
own, so it never waits on its own parent. `run_register.ps1 -List` prints the live entries, running and waiting; the
coordinator's `fleet-status` shows them.

**The history** (0.319.0): each run that queued leaves one line when it ends. `run_register.ps1 -History [-Days 7]` adds
them up per project and per day: runs, hours run and waited, runs stopped at their budget with their hours and share, runs
that gave up, and runs lost because their script was killed, and since 0.333.0 the runs that got extra time, with those stopped all the same. It starts nothing. A run counts on the day it ended.

## What it does not do

- **Its history is not every run** (0.319.0). It holds only runs started through a copy of 0.319.0 or later, so totals grow
  complete project by project; an older copy leaves the file alone and writes nothing to it, also when it is the one that
  removes a killed run's entry: that run is then missing. A nested call has no line,
  since the outer run has one. A killed run is recorded only when a later run or `-List` finds its dead entry, without an end or
  a run time. The temp folder can be cleaned by Windows or a person, and the history goes with it.
- **It does not judge a budget.** A warning when a budget is below what the same job took before was considered and left out:
  of 51 runs stopped at their budget from 2026-12-21 to 27, it would have fired for at most one, because job labels rarely repeat.
- **It cannot start before its own call is allowed** (0.307.4). A call the tool asks permission for waits, unseen by the
  register, until the user answers, also one from a background agent; nothing is written before that, not even `QUEUED`. So a
  start minutes late, or several released together, can be an unanswered prompt, not a fault here. Delivery pre-approves only
  a few fixed calls, on purpose: `-Run` takes any command, so a wider allow rule would approve every command.
- **It cannot answer a prompt** (0.270.0). The run's window is hidden, so a sign-in, `Get-Credential`, `Read-Host` or
  `y/N` in it waits unseen until the budget stops it. Register only a run that finishes without one: a saved sign-in,
  and the tool's no-prompt switch (`-NonInteractive`, `--yes`, `GIT_TERMINAL_PROMPT=0`).
- **In copies older than 0.338.0 the lane has one place, and a short heavy run waits like any heavy one:** such a copy's short run waits while either place is taken, so a newer one can start before it, and while it waits it counts as one of the two places.
- **In copies older than 0.334.0, a run with a budget of 3 or less waits for one that took the lane by its estimate** until that run ends, also past its estimate.
- **In copies older than 0.333.0, light runs too wait behind a heavy run that waits for the CPU:** at most its 10 minutes longer.
- **Copies older than 0.239.0 know no `-MostlyWaits`:** a heavy run started by one still waits for such a run.
- **Copies older than 0.230.0 in other projects on the same PC share the folder.** They know no short lane (an old
  heavy waiter waits for a running short-lane run, at most its budget) and still accept a `-Heavy` run with no budget,
  until each project is re-delivered.
- **It sees only runs started through it.** A run started any other way, by a person, by an agent that skipped it, or
  under a minute, is invisible to it.
- **It does not outlive its own process.** An entry lives as long as the script's process does, checked by process
  ID and start time, so a reused ID never keeps a dead entry alive. A script killed hard (not interrupted, a tool
  timeout for example) leaves its entry until the next read removes it, and its command stops with it (below).
- **It does not judge how heavy a run is.** That is the agent's call. It reads the PC's CPU (steps 2 and 5), and low memory is a warning, never a wait. The
  limits, 60 %, 10 minutes, 80 % and half the budget, are chosen from one day, not proven; the history's figures are there to check them.
- **It never stops another run**, and the coordinator only reports what it shows.
- **It does not replace a project's own lock or worker cap**: where a gate rule records one, that rule still decides.
- **Its lock is per Windows session.** Two logons of the same user at once (a remote session beside the console)
  can share the folder but not the lock, so a race between them is possible, though rare; where remote sessions get
  temp folders of their own, they do not share the register at all.
- **It stops only the run's own processes, and leaves known build servers** (0.223.2). Before it starts the command,
  the script puts itself in a Windows job object, so the command and everything it starts belong to that job. A
  budget stop or an interrupt stops the job's members, each checked as a member just before it is stopped, so a
  process that reused an old process ID is never reached, and it repeats until none is left (or it gives up, step
  5), so a process the run starts while the stop is under way is reached too. It leaves running the reusable build servers other builds
  may be using: the C# compiler server (`VBCSCompiler`) and MSBuild reuse nodes (`/nodemode:` with
  `/nodeReuse:true`), both seen on .NET SDK 9, and a Gradle daemon (`GradleDaemon`, matched by name, not observed).
  Each ends itself once idle. The register does not stop what a spared server started either, though MSBuild nodes
  stopped their own work by themselves when their build was stopped (seen once). A server not on that list is
  stopped with the run. A server started inside a nested registered run is left the same way.
  **A script killed hard** takes the whole job with it, servers included: Windows closes the job when the script
  dies. **At a normal end** nothing is stopped, and what the run started keeps running, named in the `ENDED` line unless
  it is a known build server (step 6). **A tool that asks to
  leave the job** (`CREATE_BREAKAWAY_FROM_JOB`) may not since 0.265.0: until then the job allowed it, and a program
  that Git Bash started outlived a budget stop that called the run stopped (2026-12-14 in two sessions, reproduced
  2026-12-16). Git Bash, `uv run` and PowerShell now start inside the job and are stopped with it (measured
  2026-12-16); a program that insists on leaving fails to start, which shows, where an escape did not.
- **Without a job object** (a host that refuses one), the script says `no job object (<reason>)` once. A stop then
  reaches the process tree of the `cmd` it started (`taskkill /T`), servers included, `ENDED` says that what the run left was not checked, and a hard kill leaves the
  command running: find those processes by command line and start time (the developer packet's
  `PR_GATES_RECOVERY.md` says how). A stop whose job member list cannot be read uses the same process tree.
- **Not on macOS or Linux.**

## What it writes

One small JSON file per live run in `%TEMP%\agent_runs`, named after the script's process ID and start time: the
project folder's name (never its full path, which can hold your login), the job label, whether it is heavy, the
process ID, when it queued and started, the expected end, its budget and the time the budget ends, whether it is in the
short lane or mostly waits, whether it waits only for the CPU, and its state. A run that gave up leaves a `<id>.ticket` file with its project folder's name,
job label, kind and first queue time; it is removed when used, or by the next run that queues or gives up once it
is 60 minutes old. **The history** is one file per month, `history-<yyyy-MM>.tsv`, tab-separated with a header: when the run queued,
started and ended, the repository's folder name (from a worktree too), the job label, its kind, budget and estimate in minutes,
seconds waited and ran, the exit code, the outcome, and since 0.333.0 the PC's average CPU while it ran and the extra minutes it got. The outcome is `ended`, `budget stop`, `gave up`, `interrupted`, `error` (the
register's own) or `lost` (its script was killed). `budget stop` tells a stop from a command that exits 124 itself. The current
month and the three before it are kept. A line that cannot be written is one `history not written` line in the run's
output; the run and its exit code stand. Nothing else, and nothing outside that folder.
Its output never prints the folder's expanded path either. A run's file is removed when the run ends.

## Exit codes

| Code | Meaning |
|---|---|
| the command's own | it ran (a command that itself exits 75 or 124 is told apart by the `ENDED` line) |
| 75 | gave up waiting; the command did not run |
| 124 | stopped at `-BudgetMinutes`, extra time included |
| 70 | an error in the script itself (0.239.0): an `ERROR` line says where, and the run's processes were stopped. Until 0.239.0 such an error ended with exit 0 |
| 64 | `-Job` missing, neither or both of `-Run` and `-RunFile`, a `-RunFile` that is missing, has a `%` in its path or is not a `.ps1`, `.cmd` or `.bat`, a `-BudgetMinutes` or `-ExpectMinutes` that is not a number above zero (use a point: `7.5`; leave it out for none), a `-Days` that is not a whole number from 1 to 999, a `-Heavy` run with no `-BudgetMinutes`, a `-MostlyWaits` run with none or with `-Heavy`, or not Windows (a parameter PowerShell cannot bind exits 1) |

## To turn it off

Re-deliver and answer **no** to the run register question, or delete `.claude/scripts/run_register.ps1`: the rule
applies only where that file is. Its entries in `%TEMP%\agent_runs` disappear with their runs; the `history-*.tsv` files there stay until you delete them.

## The packet's own suites (0.232.0)

Two of the packet's test suites run through the register, in these exact forms, which delivery pre-allows (an allow
rule matches the whole string only, so run each alone, as written, in the shell tool's background mode: a wait in the
queue plus the run can pass the tool's 10-minute limit):

- **This register's suite, heavy** (case 15 starts one CPU-bound process per logical core):
  `powershell -NoProfile -ExecutionPolicy Bypass -File .claude/scripts/run_register.ps1 -Job "run register tests" -Heavy -BudgetMinutes 15 -ExpectMinutes 8 -Run "powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/tests/test_run_register.ps1"`
- **The git guard's suite, light** (one case at a time, about 7 minutes; delivered with the `git_guard` option):
  `powershell -NoProfile -ExecutionPolicy Bypass -File .claude/scripts/run_register.ps1 -Job "git guard tests" -BudgetMinutes 15 -ExpectMinutes 8 -Run "python -I -B .claude/scripts/tests/test_git_scope_guard.py"`

The suite's own result line (`N/N passed`) comes before the register's `ENDED` line. A `GAVE UP` (exit 75) means the
suite did not run: say *not run*, with what it waited behind; a `BUDGET STOP` (exit 124) means it did not finish:
quote the line. Neither is a pass. The developer packet's agent
watcher suite is a heavy run too (0.358.0): its command is in `AGENT-WATCHER.md`, *Test it*, and is not pre-allowed. The other packet
suites are short and run directly, by their pre-allowed commands; on a busy PC one can take longer than a minute. The command runs under `cmd.exe`, which looks for a bare program name on `PATH`
only (0.232.0): a program in the working folder is named `.\name`. Until 0.232.0 every packet suite ran directly, so that the delivered allow rules kept
matching; on 2026-12-10 two runs of this register's suite held a PC at 98 to 100 % CPU where no register read could
see them, and the user chose to send the two long suites through the register.

## Tests

The suite (run it in its wrapped form above; the bare command below is what that form runs)
`powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/tests/test_run_register.ps1` starts real
runs against a register folder of its own and checks waiting, first come first served, giving up, the budget stop,
nested calls, dead entries, exit codes, `-List`, the ticket that keeps a place, the mostly-waits run, an error in the script itself, the `QUEUED` line, the refused budgetless heavy run, `-RunFile` (a `.ps1` with quotes and a redirect, a `.cmd`, a last program's failure, and the refusals), the short lane, that a bare program name is never taken from the working folder, a hard-killed wrapper, the build servers a stop leaves (a nested
run's included), a process started while a stop runs, and that stop under one CPU-bound process per logical core
reading no process details through WMI and leaving nothing behind when it gives up, and that a program asking to leave the job is refused and stopped with the run (0.265.0), and that a failed run file says its error and `ENDED` names what a run left (0.299.0), and the history's lines and totals (0.319.0), and the wait for a calmer CPU and the extra time, under a made-up CPU load (0.333.0), and the lane a short expected run takes by itself (0.334.0), its two places and the short heavy run in it (0.338.0), and the probable start (0.341.0) (0.234.2: no longer a time limit,
since a correct stop took 16.9 s on a shared, loaded PC; the case prints the stop time as an `INFO` line). On one PC it took 53 to 58 s for 24 of those cases, and
138 s for all 26 with other sessions' runs going (both 2026-12-07), and 5 min 14 s for all 36 on 2026-12-10, with no
registered run live afterwards (load from unregistered work was not measured): its cases wait, so a busy PC takes longer. Cases
11 to 13 run a renamed copy of `ping.exe`, and case 26 that and a small program it compiles, from the temp folder, which a PC's policy may block. To run cases alone, add
`-Case 5` or `-Case 5,16` (0.234.1, numbered as in the script) inside the wrapped form's `-Run`, never bare: case 15
holds every core. Neither form with `-Case` is pre-allowed, so it asks first.
Run wrapped, the whole suite runs at BelowNormal, like any `-Heavy` run, so while other work at Normal priority holds
every core its cases get little or no CPU and wait as long as that work does; on 2026-12-09 one most likely hung past
120 s at 100 % CPU that way (0.234.1). Run the suite when the CPU is lower. A case that stops there is not a defect in
`run_register.ps1`: rerun it with `-Case` when the CPU is lower. Since 0.239.0 cases 10, 15 and 16 say so themselves:
where one never got as far as what it tests and the host CPU reads 90 % or more, it prints `NOT RUN` (cases 15 and 16
are then not started, so the suite ends within its budget), the total says
`<n>/<n> passed, <n> NOT RUN`, and the suite exits 2. That is not a pass.
