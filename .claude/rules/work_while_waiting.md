---
paths:
  - "**"
---

# Work While a Job Runs

**When you start a command or agent you expect to run for more than about a minute**, start it beside you (the
tool's background mode, or a background subagent) and **arm a watcher in the same turn**: it wakes you on
finishing, on a stall the job itself shows (a growing log, new commits, new rows; never only "the process is
alive") and at a time limit you set. If you cannot be woken (a subagent, an unattended run), keep the command in
the foreground, and if you do not know that your tool wakes you, say that nothing will.

**Before you start a local job you expect to run past about 30 minutes, or to hold most of the CPU or memory for
more than a few minutes**, say how long it will take and what that rests on (or that you cannot estimate it), and
what it will load; offer a narrower or off-hours run, and start it on a yes (a project gate rule saying it starts without asking is one). A run far longer than the user
pictured is not the work they asked for; one the user sized needs no second yes (a full test suite still needs its own or that gate rule). Start every process of a
CPU-heavy job at low priority, a host or server you start for it included, but not a server its workers wait on with a
timeout, such as a test database. **Where `.claude/scripts/run_register.ps1`
is delivered, start a test run, build or other local job of more than about a minute through it, one the project
documents included, and a container, VM or Sandbox run computing here**, as the skill's template says: it waits its turn beside other sessions'
heavy runs. Never start one around it to skip a wait.

**Whatever its length, run each build, package refresh or test step as its own call** (a project's own script is
one) and read its result before you start the next: you decide the next step from it, a step chained with `;` runs
after a failed one, and in bash a pipe (`| tail`) hands `&&` the last command's exit code, not the step's. **Run a script
you write or change only after its write has succeeded**, never in the same turn: a refused write leaves the old one to run.

**While it runs**, do the ready, independent work of the same task. Nothing that edits, commits or publishes what
the job is testing, and no work nobody asked for (`discussion_first`). A choice you put to the user is asked once,
with the question tool, whatever is running (`write_for_the_reader` 6). When the task has nothing ready, start the next ready item only if the user has explicitly
told you to start such work without asking (this session, a loaded memory or an `AGENTS.md`
line; any words about starting work without waiting, never an autopilot prompt or a general "be proactive"), and
name that instruction in one line; it holds until revoked, and a declined item stays declined; otherwise offer it
once. **Meanwhile, prepare** each item that waits on the user's choice or is PAUSED: read and research it, and draft
its options for a one-pick answer, in the conversation. Write nothing it would change, publish nothing and resume
nothing (`compaction_stop`); end `idle by choice: <items>, prepared`. A run the user set for a later time is no reason to idle; until it starts, touch nothing it will test. If the
reason for that time no longer holds, ask once to start it; a time a project rule sets is the rule's. **On a
wake, look before you act:** check the job and what it produced; a stall, a time limit or the tool's own limit is a
wake-up, not a result: report it to the user before you re-arm.

**A turn that ends waiting on a job or a peer session ends its text with a marked line** (only a hand-off goes
after it, `write_for_the_reader` obligation 5): `WAITING: <job>, started <time>, <n> of <planned> min, last result read <time>: <result, or not read>, expected end <time, or unknown>, wakes me by <time> at the latest` or `..., nothing wakes me: ask me
to check`, ending `; beside it: <what you started>` or `; idle by choice: <each open item and what it waits on, or nothing listed>`. Above a question-tool question
it is `...; a wake waits on your answer`, with no suffix; where obligation 6 has you ask in plain text (autopilot, no
question tool), end `; idle by choice: awaiting your answer above`. Read the times from a clock command, and claim only a
watcher you armed. **If the user is away** (they said so this session or through a coordinator, or a loaded memory says so), push the tool's
notification (Claude Code: `PushNotification`) before every turn that ends waiting, on a job
or on them, finished work included, and before any question-tool call.

**If a peer session is waiting on something you can give now** (a read, an observation, an answer), send it now,
before you arm or wait on anything of your own: a time it names is its deadline, not your schedule.

Full text: the `work-while-waiting` skill.
