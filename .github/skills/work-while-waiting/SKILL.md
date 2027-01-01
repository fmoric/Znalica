---
name: work-while-waiting
description: Use when a command or agent will run for more than about a minute — how to run it in the background, arm a watcher, work beside it, write the marked WAITING line, and notify an away user. Also when a peer session is waiting on something you can give now.
---

# Work While a Job Runs

*The always-on `work_while_waiting` rule carries the trigger and the decision. This is its full text, moved here verbatim in 0.196.0 so it loads only when needed.*

## Rule

- **Start a command or agent you expect to run for more than about a minute beside you, not in front of
  you** — the tool's background or async mode where it has one, or a background subagent. A foreground
  wait on a long job is time you cannot spend.
- **While it runs, do the independent work of the same task that is ready**: write the report sections you
  can already write, draft its PR description and commit message, prepare the next prompt, read the next
  file. Nothing that edits, commits or publishes what the job is testing. When the result arrives, fold it
  into the work already drafted.
- **Not a licence for new work.** Only work the user already asked for counts (`discussion_first`); "a job
  is running" never justifies starting something else, unless a standing instruction covers it (the *nothing left* bullet below).
- *(Added in 0.221.0 — not part of the rule's former text.)* **Size a long local job before you start it.** For a
  job you expect to run past about 30 minutes, or to hold most of the CPU or memory for more than a few minutes,
  say first:
  - **how long**, and what the estimate rests on: time a small sample (50 of the chunks, one batch) and
    extrapolate, or name the last comparable run (where the run register is delivered, the `history-*.tsv` files in
    `%TEMP%\agent_runs` hold each run's job, budget, time and outcome since 0.319.0); with neither, say the duration is unknown;
  - **what it loads**: CPU, memory, disk, and that every other session on this machine shares them;
  - **the options**: a narrower run (a sample, one slice), an off-hours run, or the full run now, asked once with
    the question tool. Start it on a yes; a project gate rule that says in those words that the run starts without asking
    is one, for a full test suite too (0.355.0). A run far longer than
    the user pictured is not the work they asked for (`discussion_first`); a job the user already sized (*"run all
    3,900 tonight"*) needs no second yes; a full test suite still needs its own, and a batch window a gate rule
    sets is that rule's standing yes, as the packet's gates are for a pre-check within its budget (0.320.0). About 30 minutes is a starting threshold, not a measured one.

  **Start every process of a CPU-heavy job at low priority**: a host or server you start for it as well as its
  client, and name a shared one you did not start in the estimate. A child takes its parent's priority only when
  it is created, so set it at launch: `nice`/`ionice`, or on Windows `cmd /c start "" /belownormal /b <command>`
  (PowerShell's `Start-Process` has no priority setting; a `PriorityClass` set afterwards misses children already
  running). Then read every process of the job (`Get-Process <name> | Select Name, PriorityClass`).
  *(Added in 0.226.0.)* **Except a server the job's own workers wait on with a timeout**, such as a throwaway test
  database: it runs at Normal and its clients stay low. Started separately, start it at Normal. Started by the
  command itself (a test runner that runs `pg_ctl start`), name the server's own process in the run register's
  `-NormalPriority` (`postgres`, not `pg_ctl`). Where that process has the test runner's own name (a pytest suite
  whose tests start a `python` host and time out waiting for it), name it anyway: the whole run goes to Normal and keeps
  `-Heavy`, so it still waits its turn (0.275.0; `RUN-REGISTER.md` step 4 has the 2026-12-18 measurement).
  On 2026-12-07 a heavy BE-HUB run at 8 workers started its PostgreSQL below normal and 7 of 1,882 tests timed out
  connecting (5 s); all 7 passed at 2 workers. The cause is unconfirmed: plain load is the other explanation. The
  embedding host in the example below is different: it was the load itself, not a server the job waited on.
  - ❌ The user asks for a threshold measurement *"like a test, now"*; the agent starts a 3,900-chunk CPU embedding
    job, never says it runs 5 hours or more, leaves the embedding host at Normal priority, and reports its watcher's
    10-hour limit as *"wakes me by 23:56"*. Three other sessions' test runs on that PC exceeded their budgets.
  - ✅ *"A 50-chunk sample took 4 minutes, so all 3,900 would take about 5 hours and hold the CPU. Options: the 400
    chunks of one category (about 30 minutes), the full run tonight, or the full run now. Each runs at low
    priority."*
- *(Added in 0.223.0 — not part of the rule's former text.)* **Start it through the run register where one is
  delivered** (`.claude/scripts/run_register.ps1`, the `run_register` option, Windows; `.claude/scripts/RUN-REGISTER.md`):
  a test run, build or other local job of more than about a minute. A shorter one runs directly. **A registered run must finish without a prompt** (0.270.0): the register runs it in a hidden window, so a prompt in it
  (a sign-in, `Get-Credential`, `Read-Host`, a `y/N`) waits unseen until someone stops it or its budget ends. Before you register a run that
  signs in, check that the sign-in is saved, and pass the tool's no-prompt switch (`-NonInteractive`, `--yes`,
  `GIT_TERMINAL_PROMPT=0`). Knowledge-Documentation, 2026-12-16: a probe hung at a hidden `Get-Credential` for about 6 of
  its 20 minutes. **The packet's own
  run-register and git guard test suites go through it too** (0.232.0), in the exact wrapped forms delivery pre-allows
  (`RUN-REGISTER.md`, *The packet's own suites*): the run-register suite holds every core in one case, and the git
  guard suite runs for about 7 minutes. Until 0.232.0 they ran directly, and on 2026-12-10 two runs of the
  run-register suite held the PC at 98 to 100 % CPU where no register read could see them. **A command the project documents for that job is no exception** (0.227.1): its gate script,
  test runner or build (a shell script, `uv run …`) goes whole into `-Run`. On 2026-12-08 a gate script that a
  project's own docs name, with no register, ran beside other sessions' heavy work and went over its budget. Sessions
  on one PC ran heavy test runs at the same time on 2026-12-03 and 2026-12-04, and each ran past its budget; none
  could see the others' runs.
  ```
  powershell -NoProfile -ExecutionPolicy Bypass -File .claude/scripts/run_register.ps1 -Job "<what it runs>" [-Heavy] -BudgetMinutes <budget> -ExpectMinutes <estimate> -Run "<the command>"
  ```
  **`-Run` is a cmd.exe command line** (0.256.0): a bare PowerShell command fails there (*"'Write-Output' is not
  recognized"*), and a double quote inside the `-Run` argument ends it early in the calling shell. **A command with
  double quotes, a redirect or PowerShell syntax goes in a script file instead**, run with `-RunFile <path>` in place
  of `-Run` (0.262.0): a `.ps1` runs under Windows PowerShell 5.1, a `.cmd` or `.bat` under cmd.exe. The exit code that
  comes back is the script's own `exit N`, else its last program's. Write a `.ps1` for 5.1: no `&&`, `||` or `??`, ASCII
  only (5.1 reads a file with no BOM in the ANSI code page), and a log through `| Out-File -Encoding utf8`, since its
  `>` writes UTF-16. On 2026-12-15 two sessions lost runs within an hour this way: a PowerShell redirect, and pytest's `-m "…"`
  quotes, which collected 0 tests. A plain command line with no quotes stays `-Run`.
  - **`-Heavy` is about load, not length**: a run that holds most of the cores or memory while it runs (a parallel
    test run, a full build), however short. A one-worker test run that starts no per-core work (no worker per core,
    no database or parallel build) is light (0.256.0: on 2026-12-15 one marked heavy held two other sessions' runs
    while the CPU read 38 %). A long run that mostly waits (on a network, a server) is light, and gets `-MostlyWaits` (below). A light
    run never waits for another light one; any run waits for a heavy one, and a heavy one for any run, except the
    short lane and `-MostlyWaits` below. **The low priority reaches only the processes the command itself starts (its children).** Work
    done in a container or VM
    (Docker, WSL), or by a database or app server already running that the command calls, is outside the run's job
    object and keeps its own priority (from how job objects work; not measured): there `-Heavy` helps by making other
    runs wait their turn.
  - **`-BudgetMinutes`** for a run that has a budget, and **always with `-Heavy`** (0.230.0): a heavy run without
    one is refused, exit 64, since one held every other session's run 22 to 23 minutes on 2026-12-09. It counts from
    the `STARTED` line, never from the wait, and at the budget the script stops the command's own processes, writes
    `BUDGET STOP` and exits 124. That is the run stopping at its budget; the wait before it is not. **Give `-ExpectMinutes` whenever
    you can estimate:** a run with a budget that expects 3 minutes or less starts beside another session's heavy run, two at a time and one of them heavy at most (0.338.0).
  - *(Added in 0.333.0.)* **On a busy PC the register does two things by itself.** A `-Heavy` run that no other run holds back, or that has a free place in the short lane,
    waits up to 10 minutes (at most half of `-MaxWaitMinutes`) for the CPU to fall under 60 %, letting light runs pass (only short ones where it waits for the lane), and then starts anyway
    (`CPU STILL HIGH` or `CPU WAIT OVER`): say so when you report its time or a timeout in it. At its budget, a run that still computes while
    the PC averaged 80 % or more, its own load included, gets half the budget again, once (`BUDGET EXTENDED`), so a watcher's time limit on a registered run is the
    wait plus 1.5 times the budget. **Pass `-HardBudget` where your shell tool ends the call itself** (a subagent, any run in the
    foreground): extra time past that limit would lose the run without its `BUDGET STOP` line. Pass `-CalmWaitMinutes 0` for a run whose time the user has
    set (*now*, a time, a *go*). A budget is still your honest estimate, never cut because extra time may come. On 2026-12-28 11 runs were stopped at their budget, 22 % of
    that day's run time, and a suite stopped after 8 minutes on a PC at about 90 % took 56 s on a calm one.
  - *(Added in 0.230.0.)* **A light job of 1 to 3 minutes goes in the short lane: `-BudgetMinutes 3` or less,
    without `-Heavy`.** It starts beside other sessions' heavy runs, and they beside it; short-lane runs go two at a
    time. A job that holds most cores is heavy however short: never leave out `-Heavy` to get the lane. The budget
    stop ends the run's own processes, not work it hands to a container or a running server, so set the budget to
    what the job needs, never 3 by habit. On 2026-12-09 light runs of 1 to 9 seconds waited 2 to 30 minutes behind
    heavy runs, and three gave up and never ran.
  - *(Added in 0.239.0.)* **A run during which this machine stays mostly idle takes `-MostlyWaits`, with a budget**: a
    deploy, a remote build, a test that waits on a remote host. It starts at once beside any run and holds none,
    however long. **Judge it by this machine's load, never by where the work runs:** a container, WSL, a VM or Windows
    Sandbox that computes here loads this machine like any local run, and is `-Heavy` when it holds most cores. Unsure,
    start it without the switch and read the host CPU in its first minutes for the next time. On 2026-12-10 a run held
    the heavy slot for 94 minutes while the host CPU read 14 to 24 %; on 2026-12-11 a Windows Sandbox run held the CPU
    for 15 minutes, outside the register. **`-Run` must wait for that work to end, not for its launcher:** opening a
    `.wsb` file or `docker run -d` returns at once, so the register would show the run ended while it still computes.
    Have the `-Run` script wait for the sandbox's or container's own end file or exit.
  - *(Added in 0.253.0.)* **Under `-Heavy`, a test that times out on a child process (a `git` call, a CLI) may fail
    for the low priority, not for a defect.** Re-run the failing tests by name without `-Heavy` before you call them
    defects, and say which run they passed in. Repo-Atlas, 2026-12-13: git starts took 1.3 to 1.8 s at BelowNormal
    against 0.5 to 0.8 s, three tests passed the 10 s limit, and all three passed without `-Heavy` (the cause likely,
    not proven).
  - **`-Run` is a `cmd.exe` command line**, whatever shell you call it from: `./x`, `VAR=1 cmd`, single quotes and
    `source` do not work there, and `%` is special. A command with any of those, or with quotes of its own, goes in a
    script file run with `-RunFile`. From a PowerShell shell, keep `$` out of the `-Run` string, or that shell expands it.
    **A shell script needs its own shell** (0.227.1): `bash` under `cmd` is found on the caller's `PATH`, so from Git
    Bash it is Git's, but from PowerShell (and Copilot CLI's shell) it can be WSL's launcher, which runs a different
    Linux, or fails. There, name Git Bash in full in a `.cmd` file run with `-RunFile`
    (`"C:\Program Files\Git\bin\bash.exe" scripts/<script> <its arguments>`): a `-RunFile` script is given no arguments.
  - **Start it from the folder the run belongs to** (0.349.0): the register runs the command in the folder it was started from and names its entry after it. For a worktree,
    `cd "<worktree>"` first, in the same call. Started from the main checkout, relative paths point there, and the worktree's watcher does not see that the run waits.
  - **Run `-List` before you size a job**: a run already going on this machine belongs in your estimate.
  - **Where you can be woken, start the script itself in the background**, its output into the run log your watcher
    reads. Where you cannot (a subagent, an unattended run), keep it in the foreground with `-HardBudget`, the tool's timeout set to
    the wait plus the budget, and `-MaxWaitMinutes` set so that the two fit the tool's longest timeout.
  - *(Added in 0.334.0.)* **In bash, put no pipe and no `; <command>` after it:** the call then returns the last command's exit code, and a run stopped at
    its budget looked passed in one project. For less output, send it to a file and read that with a second command. The search guard, where it is delivered, refuses the pipe.
  - **Read its lines** (they start `RUN-REGISTER:`). The first, `QUEUED` (in a nested call, the `inside the registered
    run` line), repeats the parameters it was given: check them, and quote them when a run gave up or was stopped.
    **`MEMORY LOW`** (0.297.0, a heavy run) means the run started with little memory left on the PC: tell the user in one line,
    with the numbers, and that closing idle virtual machines or programs is theirs to do. If the run, or a database it
    uses, then fails or loses its connection, name low memory as a possible cause before you call it a defect.
    `WAITING` lines are progress, not a stall: do the work beside it
    as for any running job. Behind another run they end with its `probable start` (0.341.0), an estimate that moves: use the newest line's. `GAVE UP` (exit 75, after `-MaxWaitMinutes`, 60 by default) means the command never ran: a
    wake to report, not a result, and you ask before you try again. **On a yes, start the same command again with the
    `-Ticket <id>` that line prints** (0.239.0): for 60 minutes it keeps the run's place ahead of those that arrived
    later, once, for the same folder, label and kind; without it the run goes to the back of the queue. A subagent whose run gave up hands
    the ticket to its caller. The ticket is spent once the new run queues, so give that run a wait your tool's limit allows. `ENDED … exit <code>; waited …, ran …` carries the
    command's own exit code; a command that itself exits 75 or 124 is told apart by these lines. `STILL RUNNING` at its end (0.299.0) names processes the
    run started that go on with no budget and no entry: the run is not over, so find out why before you use its result. An `ERROR` line (exit 70, 0.239.0) is
    the register's own failure, never a test result.
  - **Never start the command directly to skip a wait, and never stop another session's run.** A project gate rule
    that records its own lock or worker cap still applies beside it. `-Heavy` lowers the priority of what the command
    starts; a build server or host it reuses keeps its own, so the priority bullet above still covers that. At
    `BUDGET STOP` the script stops every process the command started and leaves the known reusable build servers
    running, which another session's build may be using; a server it does not know is stopped (`RUN-REGISTER.md`).
  - A call made inside a registered run (a script `-Run` started) runs at once, without a second entry. On Copilot
    CLI, use the same command from its shell tool. The label names the job, never a person.
  - Where the register is not delivered, the sizing step above is the whole of it.
  - *(Added in 0.232.0.)* **Where a coordinator session has sent you its role note** (*"What this coordinator session
    does"*), **tell it before a heavy run or one you expect to take 10 minutes or more**, and wait for the user's
    answer: send it what the run is, how long you expect it to take and that it goes through the register. Keep doing
    other ready work, with a 10-minute timer as your wake. Then follow the answer it relays: now, a time the user
    names, or its later *go* when the CPU is lower. **No answer within the 10 minutes:** start through the register,
    and say in your report that you did. A subagent does not send this: its caller does, before giving the brief.
    The coordinator's answer times the run; the register still queues it. Until 0.232.0 the role note made this an
    offer, and on 2026-12-10 a busy session skipped it: its two runs held the PC at 98 to 100 % CPU unseen.
  - *(Added in 0.229.6.)* **A brief that asks a subagent for a test run, build or loop of more than about a minute
    says to run it through the register**, and says so for **every** run of that length, never for a list of run
    forms (0.232.0: on 2026-12-10 a brief named the register for a pre-check and for runs by name, and the subagent
    started the project's gate, a third form, directly, for 8 minutes at 98 % CPU), with `-Heavy` and `-BudgetMinutes` where it holds most cores, and never
    calls the host free because no other run of *your* session is active: other sessions share it. If the register is out of the work's
    scope, say *do not change it*, never bare *out of scope*. A loop goes in round by round; load made on purpose (two
    copies at once) is one round, one `-Run` whose script waits for both. On 2026-12-09 a brief suggested a
    developer run two `pytest -n 8` copies at once as load, said no other run of its session was active, and listed
    *the run register* under *Not in scope*; the loop ran outside it, and another session's full suite ran out of
    its budget (as that session reported). The developer's body already named the register.
- *(Added in 0.228.1.)* **One step per call, whatever its length, and read its result before the next.** A build, a
  package refresh and a test run are separate calls, through the register or not; a project's own script that runs its
  steps in order is one step, but a script you write for this call to chain them is not. On 2026-12-04 a main session
  ran `python scripts/refresh_packages.py 2>&1 | tail -5 && <compile>`: the refresh failed and copied nothing, `&&`
  saw `tail`'s exit code 0, and the compile ran again on the same stale symbol. The developer agent's body already
  said this (0.206.5), but the main session never loads it.
- *(Added in 0.307.1.)* **Run a script you write or change only after its write has succeeded, in a later turn.** Calls sent
  together do not wait for each other's result: a refused write ("File has not been read yet") does not stop the command
  beside it. On 2026-12-24 that command ran the old script of the same name again and doubled a bullet in an article; the same
  project reported it a second time on 2026-12-25. Have an edit script write nothing unless every text it replaces is found exactly once.
- **Arm a watcher in the same turn you start a background job.** A notice on exit never comes from a hung job.
  The watcher wakes you on finishing, on a stall and at a time limit you set. A stall signal is something the job
  produces (a growing log, new commits, new rows), never only "the process is alive". A job that produces nothing
  visible gets the time limit alone. A watcher a packet already ships for that job counts. A background subagent that
  only reads needs none: its report is its result. **One that writes gets one, and its stall signal is the narrowest
  folder it writes to** (0.234.0), which its brief names, even outside the repo (an extraction or download folder,
  or the subfolder its change lives in), never the whole repo, where any session's `git status` looks like progress:
  on 2026-12-09 a research writer busy in an extraction folder outside the repo raised a false
  `STALLED` after 10 minutes of a watch on the repo.
  - *(Added in 0.234.0.)* **A brief that lets a subagent extract or download source names a new, empty folder made
    for this task alone** (never the repo, a temp or home root, or a folder that already holds anything), and says to
    delete that folder and nothing else before it reports, and to say so, unless the extracted files are the output
    the user asked for. Before you report the work done, check that the folder is gone or empty; an extraction left
    behind is a finding: report its size. The same folder is the writer's stall signal. On 2026-12-09 a research
    writer left 266 MB of extracted source on disk in one day, and no packet text mentioned extraction.
  - *(Added in 0.229.7.)* **A script that writes a log gets this watcher, and so does a writing subagent's folder**
    (0.234.0), started in the background in the same
    turn (the tool's background mode). From PowerShell, run it as *A Git Bash block from PowerShell* shows, below. Put the variables first,
    with forward slashes: `f=C:/runs/x.log; x=C:/runs/x-exit.txt; p=; m=90; s=10; t0=;`. `f` is the
    log file, or the folder a writing subagent writes to (0.234.0: any file added, removed or resized in it is
    progress, and a change of date to the minute; a tick on tens of thousands of files can take many seconds, so name
    the narrowest folder), `x` the file the script writes when it ends (empty if none), `p` the process ID of what you launched (0.239.0; empty
    if you have none; Windows only), `m` the time limit in minutes counted from
    the first arm, `s` the minutes without log growth (or folder change) that count as a stall (10 unless the job is known to go quiet
    longer), and `t0` the number after `ARMED` in the last watcher's output (empty on the first arm). A re-arm keeps
    `t0`, so to wait 45 minutes past a 90-minute limit, set `m=135`. **Move or delete an end file left by an earlier
    run before you start the script**, or the first tick reads it as this run's end.

    ```sh
    for v in "$m" "$s"; do case "$v" in ""|0*|*[!0-9]*) echo "NOLIMIT m=$m s=$s"; exit 1;; esac; done
    case "$t0" in ""|*[!0-9]*) t0=$(date +%s);; esac
    e() { echo "$* ($(( ($(date +%s) - t0) / 60 )) of $m min)"; }
    z=-1; n=0; echo "ARMED $t0"
    while :; do sleep 30
      [ -n "$x" ] && [ -s "$x" ] && { e "ENDED $(head -c 200 "$x" | tr '\r\n' '  ')"; exit 0; }
      if [ -n "$p" ]; then q=$(tasklist //FI "PID eq $p" //NH 2>/dev/null); case "$q" in ""|*" $p "*) ;; *) sleep 2
        [ -n "$x" ] && [ -s "$x" ] && { e "ENDED $(head -c 200 "$x" | tr '\r\n' '  ')"; exit 0; }; e "GONE process $p, no end file"; exit 0;; esac; fi
      [ $(($(date +%s) - t0)) -ge $((m * 60)) ] && { e TIMELIMIT; exit 0; }
      if [ -d "$f" ]; then k=$(ls -lR "$f" 2>/dev/null | cksum); elif [ -f "$f" ]; then k=$(wc -c < "$f"); else k=-1; fi
      if [ "$k" != "$z" ]; then z=$k; n=0; else n=$((n+1)); fi
      [ "$n" -ge $((s * 2)) ] && { e "STALLED ${s} min, no change in $f"; exit 0; }
    done
    ```

    `STALLED` is a wake, not a verdict: look at the log's last lines and the process (for a subagent, its folder and
    its own status), tell the user, and re-arm only with what you found. A log or folder that never appears, an empty end file and a script stopped
    before it writes one read as `STALLED` too. On 2026-12-08 a BE-terna Retail session waited on an elevated container script with an exit-file loop and a 90-minute limit and no log check; the log
    stopped growing at 15:09, the limit woke it at 15:40, and a re-armed 45-minute wait, which printed growth but
    never stopped on its absence, woke it at 16:27. It asked the user then, and the run was stopped at 16:32.
  - *(Added in 0.239.0.)* **A script you launch elevated, or in a window of its own, logs from its first moment, and its
    watcher gets its process ID.** What it prints is lost when that window closes, and an error before its own first log
    line leaves nothing. So the launch redirects the output itself, which also catches a script that does not parse:
    `$p = Start-Process cmd.exe -Verb RunAs -PassThru -ArgumentList '/d /c "powershell -NoProfile -ExecutionPolicy Bypass -File C:\runs\x.ps1 > C:\runs\x.log 2>&1"'; $p.Id`
    (no `-Verb RunAs` where it needs no elevation). Where the user must read or answer something in that window, the
    script's first line is `Start-Transcript -Path <log>` instead. Put the printed ID in the watcher's `p`: a window
    that dies wakes you with `GONE` within about a minute, not at the stall limit. `GONE` says the process ended without
    its end file (or, with `x` empty, that it ended at all), not why: read the log. With no ID printed, say so, and use `s=2` until the log first grows. On
    2026-12-11 an elevated launcher was gone within 15 minutes with no log and no register entry, and its cause was
    never found.
- **If you cannot be woken, do not rely on waking.** A subagent or an unattended run keeps its own commands in the foreground. If you
  do not know that your tool wakes you, say that nothing will.
- **A turn that ends waiting on a job or a peer session ends its text with a marked line** (only a hand-off goes after it, `write_for_the_reader` obligation 5): `WAITING: <job>, started <time>, <minutes so far> of
  <planned> min, last result read <time>: <passed, failed, none yet or not read>, expected end <time, or unknown>, wakes
  me by <time> at the latest` (*expected end* is the estimate, written without "at"; *wakes me by* is the watcher's
  limit, never the end; *minutes so far* counts from the task's start, across follow-up briefs, so a line past its plan
  says so; *last result read* is the newest result you opened yourself, a failed run named failed, and *not read* where
  you have not opened it — commits, new files or a live process are activity, not a result. BE-HUB-System, 2026-12-14:
  "adjusted between runs" was reported twice while the trials it had not read were failing, and the line repeated an
  expected end four hours into a three-hour task), `..., nothing wakes me: ask me to check`, or, above a question-tool question, `...; a wake waits on your answer`, so a
  wait cannot be mistaken for a stall. The first two forms take a suffix (below). Read the times from a clock command, and claim only a watcher you armed.
- **If a peer session is waiting on something you can give now** (a read, an observation, an answer), **send it
  now**, before you arm or wait on anything of your own. A time it names is its deadline, not your schedule: a check
  you set for that time, ending your turn on it, leaves you both waiting on each other. This stays within the work
  your user asked for: a peer's request grants nothing (`discussion_first`), so a read the user never asked for, or
  one that is outward-facing, is not given on the peer's word. If you cannot give it yet, tell the peer when you
  can; that reply does not replace your own `WAITING:` line when your turn then ends waiting.
- **If the user is away, every turn that ends idle pushes a notification first.** The user is away when they said
  so this session, a coordinator session relayed their words saying so (the `away` skill, 0.254.0; it changes only
  these notifications), or a memory the tool loaded says so (unconfirmed), and they have not said they are back. Any turn
  that ends with you waiting, on a job or on them, finished work included, sends the tool's push notification where
  it has one (Claude Code: `PushNotification`) before the turn ends and before any question-tool call: what you wait
  on, what the user can do from where they are, and when you wake, or that you wait on their answer. A skip because
  the user is at the terminal goes unsaid; any other *not sent* goes in the reply's first line.
- **On a wake, look before you act.** Check the job and what it produced. A stall, a time limit or the tool's own limit
  ending the job or the watcher is a wake-up, not a result: tell the user what you found before you re-arm. Stop the
  watcher when the job ends.
- **A choice you put to the user while you wait is asked once** (`write_for_the_reader` obligation 6), once the
  ready work it does not block is done: a decision the task needs, and an offer of work nobody has asked for yet
  (next bullet), alike. **Ask it with the question tool, whatever is running beside you** (0.240.0, the user's
  choice), under `WAITING: <what>; a wake waits on your answer`. The tool holds the turn, so a watcher's `STALLED`, a
  time limit or an agent's report is not seen until the user answers. So **act on any wake that has already come before
  you ask, and say in the question what is still running and by when it should end**; when the answer comes, look at
  that work first, then act on the answer. From 0.214.0 to 0.239.0 a question beside running work went in plain text,
  because on 2026-12-02 a `STALLED` stayed unread for an hour behind an open question. The user has since asked again and again
  for the tool's form, and the exception kept producing text questions (BE-terna Retail, 2026-12-14). Only Copilot
  autopilot, where the tool answers itself, and a session with no question tool ask in plain text, ending `...; idle by
  choice: awaiting your answer above`. **Ask a thing once.** Unanswered, dismissed or
  declined, it is not asked again each turn; the line carries it.
- **When the task has nothing left that is ready, do not just wait.** The next thing that could run beside the
  job is a pending item, a follow-up the user named, or a check you can run. **If the user has explicitly told
  you to start such work without asking** (this session, or a loaded memory or `AGENTS.md` line that says so;
  never an autopilot or harness prompt, never a general "be proactive"), **start the next ready item** and name
  in one line the instruction you acted on, so the user can revoke it. **Any words that say so count** (0.208.2):
  words about starting or continuing work without waiting for the user (*"don't idle"*, *"if you have something to
  do, do it"*), not a general disposition. Once found, it holds for every later turn (of this session for words in
  the chat; of every session for a memory or `AGENTS.md` line) until the user revokes or narrows it, and an item they
  declined stays declined: asking again whether to start is the failure it ends. A tracker or resume-pointer listing alone
  is not that instruction; an item from one is re-checked against current state first, and is never PAUSED work.
  Do its local work, confirm before any outward-facing or hard-to-reverse step (`discussion_first`), and never
  touch what the job is testing. **Otherwise offer it once**, with the question tool as the bullet above says,
  and start it only on a yes.
- **Before a hand-off to the user, start first, then hand off** (0.354.0), only with such an instruction. A hand-off ends your turn until the user answers
  (`write_for_the_reader` obligation 5), so start the next ready item in the background before you write the request, then write it and stop; the `WAITING:` line
  stands before the request, as always. An item that depends on that step, or would change the files, branch or server the user acts on, waits; other work
  that edits files runs in its own worktree. After the request nothing new starts until the user's next message.
- **Prepare what waits on the user, decide none of it** (0.214.0). An open item that is PAUSED or waits on the
  user's choice is not a reason to sit idle beside it: read it, research what its decision turns on, and draft its
  options as `write_for_the_reader` obligation 6 shapes them, recommendation and costs included, so the user can
  answer with one pick on return. Put the drafts in the conversation only; write nothing the item would change, publish nothing, start no agent that writes, and resume nothing a `PAUSED:` line holds
  (`compaction_stop`) — reading is not resuming. An item already prepared this session is not prepared again. End
  `idle by choice: <items>, prepared`. *(The user's choice, 2026-12-02: four standby sessions sat idle that day, each
  with every open item PAUSED or waiting on the user, so starting ready work alone would have changed nothing.)*
- **A wait for a clock time is not a wait on the job** (0.208.2). A run the user set for a later time (*"tonight"*)
  has a reason for that time (a shared test server, a quiet window): check whether that reason still holds, and
  if it no longer does, say so and ask once whether to start it now. A time a project rule sets is that rule's: say when it is, and do
  not re-judge it. Until the run starts, the hours are beside-time like any other (the *nothing left* bullet above
  applies), with one limit: nothing done in them touches what the run will test, or the yes for that run lapses.
  Never end turn after turn idle on a clock time while an item is ready. **When the work is done and the time is far
  off, ask once whether to start it now**, *start now* among the options, unless the user already said why it must
  wait (an off-hours time the user picked from your sizing options counts) (BE-HUB System's T-502, on 0.211.3: the last queued work merged at 15:39 after the user had called it a day, and
  the session waited for an 18:03 run until the user objected). Where the waiting-check hook is delivered, a turn ending `idle by choice` on a time
  more than 30 minutes away is sent back once per time for this (0.214.0).
- **Every `WAITING:` line ends with what runs beside the wait or why nothing does:** `...; beside it: <what you
  started>` or `...; idle by choice: <why>` (`nothing listed`, `declined`, `every next step needs the result`; after a
  question, `awaiting your answer above` or `asked <item> earlier, no answer`). The question form needs no suffix. Decide it before you write the line, from
  the open items, not your report's next steps: `idle by choice` names each open item and what it waits on (a
  person, this job's result), each wait on the user re-checked since the session last changed (`list-pending-work`,
  *A blocked item, and ending the session*), and `nothing listed` comes only after reading the project's tracker and resume pointer, or finding it keeps
  none (0.208.2). Where the waiting-check hook is delivered, a line without one sends
  you back.

## A Git Bash block from PowerShell (0.243.0)

*The one copy of this recipe: the other skills and `CLAUDE.md` point here.* A skill's `bash` or `sh` block needs Git Bash, which Git
for Windows ships. A session with only PowerShell saves the block to a file and runs the file:

```powershell
$f = Join-Path ([IO.Path]::GetTempPath()) ('block-' + [guid]::NewGuid().ToString('N') + '.sh')
[IO.File]::WriteAllText($f, (@'
<block>
'@ -replace "`r`n", "`n"))
& (Join-Path (git --exec-path) '..\..\..\bin\bash.exe') $f; Remove-Item $f
```

- **Never pass the block with `-c`.** Windows PowerShell 5.1 drops the double quotes inside it, and the block then runs as something
  else, sometimes with no output and exit 0, which reads as a clean check. PowerShell 7 does pass it whole, but which of the two a
  session has is not always visible. Measured 2026-12-14: 12 of 19 blocks in four delivered files arrived broken.
- **Variables the block needs go on the line before it**, inside the same quotes: `f=C:/runs/x.log; m=90; ...`. The shell keeps
  none from one call to the next.
- **For a watcher, run all of it as one background command**, so that its exit wakes you.
- **Never a bare `bash`**, which on Windows can be the WSL launcher.
- `bash.exe` not found there → there is no Git Bash to use: say which check or watcher could not run, and do not improvise it.
- The file goes to the temp folder and is removed when the block ends; a watcher you stop leaves its small file there. A skill that calls itself read-only may write it.
