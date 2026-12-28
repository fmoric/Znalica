# The waiting check

A hook on the end of a turn, for the main session and for subagents: on Claude Code **Stop**, **SubagentStop** (0.188.0)
and the **hand-back** (0.189.1), on GitHub Copilot CLI **agentStop** and **subagentStop** (0.288.0). When an agent ends its turn on a `WAITING:` line that says neither what runs beside the
wait nor why nothing does, the hook sends the agent back into the turn. It then decides from the open items: ready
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

**Why it exists.** The `work_while_waiting` rule asks for that suffix. In the field, the rule text and the user's
own memory both failed repeatedly. The agent wrote its report, listed "next steps" for after the job, and appended a
bare `WAITING:` line, while ready work sat open. The hook turns the rule into a check.

**What it does not do.**
- **It never traps a turn.** It does nothing when the turn already continues because of a Stop hook. Any error, or
  input it cannot read, lets the turn end as before. Claude Code also stops honouring a Stop hook after eight blocks
  in a row.
- **It does not judge whether the work started was the right work.** It checks only that the line says something.
- **For a subagent it is stricter, not absent:** nothing wakes a subagent whose turn has ended, so any `WAITING:`
  line in its report is sent back once, whatever its suffix. The subagent is told to run the command in the
  foreground, or to report that the run is its caller's. A subagent ends in one of two ways, and each has its own
  entry:
  - **in plain text** — the `SubagentStop` entry (0.188.0) checks the final message;
  - **through its hand-back tool (`SubagentHandback`)** — the `PreToolUse` entry (0.189.1) checks the report before it
    is delivered. Before Claude Code 2.1.353 the `SubagentStop` check came too late for this shape. Since then it sees
    the report too, and lets a subagent this entry already sent back finish.
    It sends a subagent back once per run; a small marker file in the temp folder's `waiting_check` folder records that
    it did, and goes when the run ends, so a subagent you resume is checked again.

**On GitHub Copilot CLI** (0.288.0) the entries are in `.github/hooks/waiting-check.json`, and the check judges the same
lines. The main session's final message is read from the end of the session file Copilot names in the hook's input; a
subagent's report comes in the input itself. Differences:
- **Copilot reads hooks when a session starts**, and only in a **trusted** folder. Start it at the repository root: a
  session started in a subfolder with `--trust-folder` ran no repository hook (1.0.128).
- **It costs one PowerShell start at the end of every turn** and of every subagent, whatever the message says.
- Copilot also runs this project's `.claude/settings.json` hooks, in PowerShell, where the `Stop` and `SubagentStop`
  entries fail to parse and are skipped, and the `PreToolUse` entry names a tool Copilot does not have. So a turn is judged once.

**Where it lives.**
- the script: `.claude/scripts/waiting_check.ps1`;
- its tests: `.claude/scripts/tests/test_waiting_check.ps1`, which print `N/N passed`;
- the entries in `.claude/settings.json`: one `hooks.Stop` entry and one `hooks.SubagentStop` entry with the same
  command, and one `hooks.PreToolUse` entry with matcher `SubagentHandback`; and two exact `permissions.allow` rules,
  so an agent can run the tests without a prompt, in auto mode too;
- for Copilot CLI, `.github/hooks/waiting-check.json`.

On Claude Code it needs Git Bash (where Claude Code runs hooks on Windows) and Windows PowerShell. The `Stop` and `SubagentStop`
entries are a bash command that starts PowerShell only when the final message contains `WAITING:`, because PowerShell
can take several seconds to start. Where hooks run without Git Bash, they fail harmlessly: a failing Stop hook never
blocks. The `PreToolUse` entry starts PowerShell on every subagent hand-back, and is written so it parses in both
shells, because a failing tool hook can deny the call.

**To turn it off**, delete `.github/hooks/waiting-check.json`, and the `hooks.Stop`, `hooks.SubagentStop` and `hooks.PreToolUse` (`SubagentHandback`)
entries that name `waiting_check.ps1`, the two allow rules that name `test_waiting_check.ps1` and the `Edit(/.claude/scripts/tests/**)` ask rule too, if no other guard's test is left, from
`.claude/settings.json`, and answer no to the waiting-check question on
the next re-delivery.
