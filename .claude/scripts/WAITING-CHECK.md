# The waiting check

A hook on the end of a turn, for the main session and for subagents: on Claude Code **Stop**, **SubagentStop** (0.188.0)
and the **hand-back** (0.189.1), on GitHub Copilot CLI **agentStop** and **subagentStop** (0.288.0). When an agent ends its turn on a `WAITING:` line that says neither what runs beside the
wait nor why nothing does, the hook sends the agent back into the turn. On Claude Code it also sends back a turn that ends on a question to you
in plain text, and one with a long test run outside the run register (0.339.0; both below). After a `WAITING:` line the agent then decides from the open items: ready
work of the task it was asked to do; a pending item only if you told it to start such work without asking, or else a
question to you, with the question tool (since 0.240.0 whatever is running; from 0.214.0 to 0.239.0 in plain text beside
some running work); or a reason. It ends with one of these:

- `WAITING: <job>, started <time>, <minutes so far> of <planned> min, last result read <time>: <passed, failed, none
  yet or not read>, expected end <time, or unknown>, wakes me by <time> at the latest; beside it: <what it started>`
  (the expected end is the job's estimate, the *wakes me by* time the watcher's limit, since 0.221.0; the time so far
  and the last result read, since 0.253.0. The hook checks only the ending)
- `WAITING: …; idle by choice: <each open item and what it waits on, or nothing listed>`, but only when nothing
  qualifies.

A `WAITING:` line above a question (`…; a wake waits on your answer`) passes as it is.

**Idle on a clock time far off** (0.214.0). A main session's `WAITING:` line that says `idle by choice:` and names a
24-hour time after *at* or *until* that is more than 30 minutes and at most 12 hours away is sent back
**once per time per session**: the agent asks you once whether to start the run now (*start now* among the options),
unless a project rule sets that time, and meanwhile prepares the items that wait on you, deciding none of them. A
small marker file in the temp folder's `waiting_check` folder, named after the session and the time, records that it
asked. *Wakes me by* is not read: that is a watcher's limit on a job already running. The check needs the
`session_id` Claude Code's hook docs list for every event; without one it does nothing. *(BE-HUB System's T-502, 2026-12-02: the work was done at 15:39 and the session waited for an 18:03 run until
you objected, though the rule text already said a set time is no reason to idle.)*

**A start time ahead of the clock** (0.265.0). A main session's `WAITING:` line whose *started* or *since* time is 3
minutes to 6 hours later than now is sent back once per time per session, to read the time again and correct the line;
a time further ahead reads as yesterday's and is left alone. The check reads clock times only, so a run that really
started 18 to 24 hours ago looks ahead and is sent back once too. *(Knowledge-Documentation, 2026-12-15: a WAITING line gave a time ahead of the
clock.)*

**A question to you in plain text** (0.339.0, Claude Code only). A main session's turn whose last line is an offer (*Shall I …?*,
*Should I …?*, *Do you want me to …?*) and in which the question tool was not used is sent back once, to ask it with that tool. In 4,457 saved
turns of 22 to 29 December 2026, 44 ended that way, and by one reading all were real offers. It misses an offer with another sentence after it, and any
question put in other words. Since 0.351.0 *What would you like to …?* and *What would you like me to …?* count too: in 7,571 saved turns of the 14 days to 30 December 2026 they ended two without the
question tool, both real questions. The message lets an open question stand where a rule or skill asks for one. A question quoted between backticks at the end of the line counts as the agent's own. It does not judge a turn whose start lies more than 4 MB back in the transcript. Copilot CLI is left out: its autopilot answers the question tool itself, so there a question in text is right.

**A test run outside the run register** (0.339.0, Claude Code only, where `run_register.ps1` is delivered). When a test runner (pytest, unittest, dotnet test,
jest, vitest, npm test, cargo test, go test) was called directly in this turn, or in this subagent's run, and its own output says over a
minute in all, and the call itself took that long too, the agent is sent back once: it names the run in one line and uses the register from then on. The run is not repeated. The check acts after the run, because
nothing in a call says how long it will take: of 1,350 direct calls in that week 62 printed times of over a minute in all, and the best sign visible beforehand would have stopped 282 to catch
40 of them. Replayed on those calls, this check stops 46, each of which lasted over a minute; most of the others printed times that add up to more than the call took. It misses a run whose output shows no time in the call's own result (a background run, one sent to a file), a runner named through a variable or inside a script, a runner not listed here or started in an unusual form (`python -mpytest`, `uv --directory p run pytest`), and one in a part of the transcript not yet written when the hook runs.

**Why it exists.** The `work_while_waiting` rule asks for that suffix. In the field, the rule text and the user's
own memory both failed repeatedly. The agent wrote its report, listed "next steps" for after the job, and appended a
bare `WAITING:` line, while ready work sat open. The hook turns the rule into a check.

**What it does not do.**
- **It never traps a turn.** It does nothing when the turn already continues because of a Stop hook. So after one send-back a bare
  `WAITING:` line later in the same turn may pass. Any error, or
  input it cannot read, lets the turn end as before. Claude Code also stops honouring a Stop hook after eight blocks
  in a row.
- **It does not judge whether the work started was the right work.** For a `WAITING:` line it checks only that the line says something.
- **For a subagent it is stricter, not absent:** nothing wakes a subagent whose turn has ended, so any `WAITING:`
  line in its report is sent back once, whatever its suffix. The subagent is told to run the command in the
  foreground, or to report that the run is its caller's. A subagent ends in one of two ways, and each has its own
  entry:
  - **in plain text** — the `SubagentStop` entry (0.188.0) checks the final message;
  - **through its hand-back tool (`SubagentHandback`)** — the `PreToolUse` entry (0.189.1) checks the report before it
    is delivered. Before Claude Code 2.1.353 the `SubagentStop` check came too late for this shape. Since then it sees
    the report too, and lets a subagent this entry already sent back finish.
    It sends a subagent back once per run; a small marker file in the temp folder's `waiting_check` folder records that
    it did, and goes when the run ends, so a subagent you resume is checked again. A test run outside the register has a marker of its own
    (`<agent id>-run`), which holds the call it named, so each such run is named once. A subagent with both faults can be sent back for each.

**On GitHub Copilot CLI** (0.288.0) the entries are in `.github/hooks/waiting-check.json`, and the check judges the same
lines. The main session's final message is read from the end of the session file Copilot names in the hook's input; a
subagent's report comes in the input itself. Differences:
- **Copilot reads hooks when a session starts**, and only in a **trusted** folder. Start it at the repository root: a
  session started in a subfolder with `--trust-folder` ran no repository hook (1.0.128).
- **It costs one PowerShell start at the end of every turn** and of every subagent, whatever the message says.
- Copilot also runs this project's `.claude/settings.json` hooks. The entries there do nothing under Copilot (they test
  `COPILOT_HOOK_DEPTH`, which it sets), so a turn is judged once.

**Where it lives.**
- the script: `.claude/scripts/waiting_check.ps1`;
- its tests: `.claude/scripts/tests/test_waiting_check.ps1`, which print `N/N passed`;
- the entries in `.claude/settings.json`: one `hooks.Stop` entry, one `hooks.SubagentStop` entry
  and one `hooks.PreToolUse` entry with matcher `SubagentHandback`, all with the same command; and two exact `permissions.allow` rules,
  so an agent can run the tests without a prompt, in auto mode too;
- for Copilot CLI, `.github/hooks/waiting-check.json`.

On Claude Code it needs PowerShell and no Git Bash (0.329.0): each entry sets `"shell": "powershell"`, so Claude Code starts
PowerShell itself. That costs one PowerShell start at every turn end, subagent stop and hand-back, whatever the message says: about 1.2 s
with PowerShell 7 and 2.3 s with Windows PowerShell 5.1 on one busy PC (2026-12-28). Reading the turn's transcript (its last 4 MB) adds 0.2 to 0.6 s on files of 11 to 28 MB (0.339.0). Until 0.328.0 the entries started through Git
Bash, and on that day Git Bash hung on that PC, so an entry that needs it could not run. The command also parses in bash, for a tool that ignores the
`shell` key. On a Mac or Linux PC the check does nothing; without PowerShell there Claude Code cannot start the entry, which blocks no turn.

**To turn it off**, delete `.github/hooks/waiting-check.json`, and the `hooks.Stop`, `hooks.SubagentStop` and `hooks.PreToolUse` (`SubagentHandback`)
entries that name `waiting_check.ps1`, the two allow rules that name `test_waiting_check.ps1` and the `Edit(/.claude/scripts/tests/**)` ask rule too, if no other guard's test is left, from
`.claude/settings.json`, and answer no to the waiting-check question on
the next re-delivery.
