# Waiting check - a turn-end hook (Claude Code Stop, Copilot CLI agentStop) that refuses to let a turn end on a bare WAITING: line
# and, on Claude Code, on a question in plain text or after a long test run outside the run register (0.339.0).
#
# Why: the work_while_waiting rule says a turn that ends waiting on a job or a peer session ends with a marked
# WAITING: line, and that the line says what runs beside the wait (`beside it: <what you started>`) or why nothing
# does (`idle by choice: <why>`). Field reports (BE-HUB System, 2026-11-06 and three times on 2026-11-09) showed the
# rule text and a user memory both failing: the agent wrote its report, listed "next steps" for after the job, and
# appended a bare WAITING: line, while ready work sat open. This hook makes the suffix a check instead of a reminder.
#
# Contract (Claude Code, .claude/settings.json hooks.Stop): reads the Stop payload on stdin. If any line of
# `last_assistant_message` starts with WAITING: (upper case; after whitespace, a list marker `-`/`*`/`+`/`1.`, a `#`
# heading, or `*`/`_`/backtick emphasis) and carries none of `beside it:`, `idle by choice:` or `a wake waits on your
# answer`, it prints {"decision":"block","reason":...}, and Claude Code continues the turn with that reason. Lines
# inside a fenced code block and blockquote lines (`>`) are quotations, not the turn's own line, and are skipped.
# 0.214.0: a main session's line that passes that test but ends `idle by choice:` on a clock time after `at` or
# `until`, 30 minutes to 12 hours ahead, is blocked once per time per session (see the far-time branch below).
# 0.265.0: so is a main session's line whose `started` or `since` time is 3 minutes to 6 hours ahead of the clock.
# 0.339.0, Claude Code only, from the turn's own part of the transcript (Get-TurnFacts):
#   - a main session's turn that ends on an offer (`Shall I ...?`, `Do you want me to ...?`) and called no AskUserQuestion is
#     blocked: write_for_the_reader obligation 6. In 4,457 saved turns of 22 to 29 December 2026 44 ended that way, all real
#     offers by one reading. Copilot CLI is left out: its autopilot answers ask_user itself, so there text is right.
#   - a turn or a subagent's run in which a test runner was called without run_register.ps1 and says itself that it took over
#     a minute, in a call that lasted that long, is blocked, where run_register.ps1 is delivered beside this file. A subagent is told of one run once: a second
#     marker, `<agent_id>-run`, holds the id of the call it was told about. After the run, because nothing in a call says how long it will take.
# Otherwise it prints nothing.
# Subagents: nothing wakes a subagent whose turn has ended, so there ANY WAITING: line is sent back, whatever its
# suffix, once. Field report, BE-HUB System 2026-11-12: a developer subagent ended on "WAITING: ... wake me when they
# exit" and the work sat for 20 minutes. A subagent ends in one of two shapes (both seen on Claude Code 2.1.322):
#   - Plain text (0.188.0, hooks.SubagentStop): the payload carries `last_assistant_message`, and a block continues
#     the subagent; stop_hook_active ends the second try.
#   - A SubagentHandback tool call (0.189.1, hooks.PreToolUse, matcher SubagentHandback): the hand-back itself is
#     judged. The message is `tool_input.message`, the answer is a PreToolUse deny, which sends the subagent back to
#     hand back again. Once per run: a marker file named after `agent_id`, in the temp folder, stands in for
#     stop_hook_active. It goes when the run ends (a hand-back with no WAITING: line, or the stop that passes on it), so
#     a subagent resumed later is checked again. Before
#     Claude Code 2.1.353 nothing else could: SubagentStop then carried no `last_assistant_message`, and a block there
#     changed nothing (probed 2026-11-12 on 2.1.322). Since 2.1.353 SubagentStop carries that report and can block, so
#     the same line was sent back twice (probed 2026-12-22 on 2.1.355): SubagentStop now passes once on the marker.
#   - `stop_hook_active` true (this turn already continues because of a Stop hook) -> nothing, so it never loops.
#   - No message, a PreToolUse for another tool or without a usable `agent_id`, unreadable or malformed input, any
#     error -> nothing (the turn or the hand-back goes on as before).
# ALWAYS exits 0. A Stop hook that fails is non-blocking on Claude Code and is skipped on Copilot CLI, so failing
# open costs nothing. The three entries in .claude/settings.json (Stop, SubagentStop, PreToolUse) share the guards'
# two-shell command and set "shell": "powershell" (0.329.0, skills/deliver-packet/waiting-check.md), so no Git Bash is
# started. They do nothing where CLAUDE_PROJECT_DIR is unset, off Windows, and under Copilot CLI, which runs them too.
# Copilot CLI (0.288.0; .github/hooks/waiting-check.json; payloads probed 2026-12-22 on 1.0.129) has its own entries:
#   - agentStop, for the main session: sessionId, stop_hook_active and transcriptPath, no message field. The message is
#     the last turn's text in that events.jsonl. It fires for a subagent too, marked by parentAgentId: nothing then.
#   - subagentStop: the report is in `response`, and a block continues the subagent, so it is judged as SubagentStop is.
#   Both carry stop_hook_active, and both take {"decision":"block","reason":...}.
# Tests: tests/test_waiting_check.ps1 dot-sources this file and calls Invoke-WaitingCheck in its own process (0.221.1:
# a fresh powershell.exe per case took 131 s for 63 cases); a contract group still runs a few cases as the hook runs.
# ASCII only: Windows PowerShell 5.1 can misread a non-ASCII script saved without a BOM.

$ErrorActionPreference = 'Stop'
$GuardRunAsHook = $MyInvocation.InvocationName -ne '.'
trap {
    if ($GuardRunAsHook) { exit 0 }
    break
}

function Get-CopilotLastMessage([string]$Path) {
    # The main session's text in its last turn, from the end of Copilot CLI's events.jsonl; '' when it has none. Copilot
    # keeps the file open, so it is opened shared. Only the last 1 MB is read: a session's file grows for days.
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]'ReadWrite, Delete')
    try {
        $from = [Math]::Max([long]0, $fs.Length - 1MB)
        [void]$fs.Seek($from, [System.IO.SeekOrigin]::Begin)
        $tail = (New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)).ReadToEnd()
    } finally { $fs.Dispose() }
    $lines = $tail -split "`r?`n"
    $first = if ($from -gt 0) { 1 } else { 0 }    # a read from the middle starts inside a line
    $parts = @()
    for ($i = $lines.Count - 1; $i -ge $first; $i--) {
        if ($lines[$i] -notmatch '"assistant\.(message|turn_start)"') { continue }
        try { $e = $lines[$i] | ConvertFrom-Json } catch { continue }
        if ($e.agentId) { continue }              # a subagent's event
        if ($e.type -eq 'assistant.turn_start') { break }
        if ($e.type -eq 'assistant.message' -and $e.data.content) { $parts = @([string]$e.data.content) + $parts }
    }
    return ($parts -join "`n")
}

$RegisterFile = Join-Path $PSScriptRoot 'run_register.ps1'     # delivered beside this file where the run_register option is on

function New-Pattern([string]$Text, [string]$Options = 'None') {
    # Every pattern below runs on text of any length, so each has a time limit; one that is hit ends the check, never the turn.
    return (New-Object System.Text.RegularExpressions.Regex($Text, [System.Text.RegularExpressions.RegexOptions]$Options, [timespan]::FromSeconds(1)))
}
# A test runner where a command starts; heredoc bodies and quoted text are taken out first, but for a quoted path of the runner itself.
# It misses what it cannot see: a runner in a variable, inside bash -c, a script or a Makefile.
$Heredoc = New-Pattern '(?s)<<-?[ \t]*([''"]?)(\w+)\1.*?\n[ \t]*\2(?=\s|$)'
$QuotedRunner = New-Pattern '(["''])([\w./\\:~$-]{0,300}(?:python[\d.]*|pytest)(?:\.exe)?)\1' 'IgnoreCase'
$Quoted = New-Pattern '''[^'']*''|"[^"]*"'
$TestRunner = New-Pattern ('(?:^|[;&|({]|\b(?:do|then)[ \t])[ \t]*(?:[A-Za-z_]\w*=\S*[ \t]+)*(?:(?:time|nohup|timeout[ \t]+(?:-\S+[ \t]+)*\d+\w?)[ \t]+)*' +
    '(?:(?:uv|poetry|pipenv)[ \t]+run[ \t]+(?:--?\w[\w-]*(?:=\S+)?[ \t]+(?:(?!-|\S{0,300}(?:pytest|python))\S+[ \t]+)?)*)?' +
    '(?:[\w./\\:~$-]{0,300}python[\d.]*(?:\.exe)?[ \t]+(?:-(?!m\b)\w+[ \t]+(?:(?!-)\S+[ \t]+)?)*-m[ \t]+)?' +
    '(?:(?:[\w./\\:~$-]{0,300}[\\/])?pytest(?:\.exe)?|unittest|dotnet[ \t]+test|(?:(?:npx|yarn|pnpm)[ \t]+(?:(?:exec|run)[ \t]+)?)?(?:jest|vitest)|(?:npm|yarn|pnpm)[ \t]+(?:run[ \t]+)?test|cargo[ \t]+test|go[ \t]+test)(?![\w.-])') 'IgnoreCase, Multiline'
# What each runner says it took. The first group is seconds; the dotnet one has hours, minutes and seconds.
$TimeSaid = @(
    (New-Pattern '\b(?:passed|failed|errors?|skipped|deselected|warnings?|xfailed|xpassed)\b[^\r\n]{0,40}? in (\d+(?:\.\d+)?)s\b'),     # pytest
    (New-Pattern '^Ran \d+ tests? in (\d+(?:\.\d+)?)s\b' 'Multiline'),                      # unittest
    (New-Pattern '^[ \t]*(?:Time:|Duration)[ \t]+(\d+(?:\.\d+)?)[ \t]*s\b' 'Multiline'),    # jest, vitest
    (New-Pattern '^test result: [^\r\n]{0,200}finished in (\d+(?:\.\d+)?)s\b' 'Multiline'), # cargo test
    (New-Pattern '^(?:ok|FAIL)[ \t]+\S+[ \t]+(\d+(?:\.\d+)?)s\b' 'Multiline'),              # go test
    (New-Pattern '\bduration: (\d+(?:\.\d+)?)s\b'))                                         # dotnet test, the newer summary
$TimeSaidDotnet = New-Pattern '\bDuration: (?=\d)(?:(\d+) h ?)?(?:(\d+) m(?!s) ?)?(?:(\d+) s\b)?'

function Test-DirectRun([string]$Command) {
    if ($Command -match 'run_register\.ps1') { return $false }
    return $TestRunner.IsMatch($Quoted.Replace($QuotedRunner.Replace($Heredoc.Replace($Command, ' '), '$2'), 'Q'))
}

function Get-TestSeconds([string]$Output) {
    # What the runner says it took, in seconds, all its summary lines added; 0 when it says nothing.
    if ($Output.Length -gt 200000) { $Output = $Output.Substring($Output.Length - 200000) }
    $s = 0.0
    foreach ($p in $TimeSaid) { foreach ($m in $p.Matches($Output)) { $s += [double]::Parse($m.Groups[1].Value, [System.Globalization.CultureInfo]::InvariantCulture) } }
    foreach ($m in $TimeSaidDotnet.Matches($Output)) { $s += 3600 * [int]('0' + $m.Groups[1].Value) + 60 * [int]('0' + $m.Groups[2].Value) + [int]('0' + $m.Groups[3].Value) }
    return $s
}

function Get-TurnFacts([string]$Path, [bool]$Sub) {
    # From the end of a Claude Code transcript: did this turn call AskUserQuestion, and which direct test run took over a minute.
    # A main session's turn is every line up to an earlier promptId. A subagent's transcript is read whole: its promptId is the parent session's and
    # changes while it runs; an old run is not named twice, since the caller keeps the id of the last one. The latest run counts. Only the last 4 MB are
    # read: Whole says whether they reach the turn's start, since a question asked before them would not be seen. The file may lag, so
    # a run at the very end can be missed. A run's time is never more than its call took, so an old log in the output or runs side by side add nothing.
    $f = @{ Whole = $false; Asked = $false; Run = ''; Seconds = 0; Id = '' }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $f }
    $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]'ReadWrite, Delete')
    try {
        $from = [Math]::Max([long]0, $fs.Length - 4MB)
        [void]$fs.Seek($from, [System.IO.SeekOrigin]::Begin)
        $lines = (New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)).ReadToEnd() -split "`r?`n"
    } finally { $fs.Dispose() }
    $first = if ($from -gt 0) { 1 } else { 0 }
    $prompt = ''; $results = @{}
    for ($i = $lines.Count - 1; $i -ge $first; $i--) {
        $l = $lines[$i]
        if (-not $Sub -and $l -match '"promptId":"([^"]+)"') {
            if (-not $prompt) { $prompt = $Matches[1] } elseif ($Matches[1] -ne $prompt) { $f.Whole = $true; break }
        }
        # Cheap tests first: only a line that can matter is parsed.
        $isResult = $l.Contains('"tool_result"') -and $l -match '\d ?s\b|\d [hm]\b'
        $isCall = $l.Contains('"tool_use"') -and ($l.Contains('"AskUserQuestion"') -or $l -match 'pytest|unittest|jest|vitest|\btest\b')
        if (-not $isResult -and -not $isCall) { continue }
        try { $e = $l | ConvertFrom-Json } catch { continue }
        if ($e.isSidechain -and -not $Sub) { continue }
        foreach ($b in @($e.message.content)) {
            if ($b.type -eq 'tool_result') {
                $t = if ($b.content -is [string]) { $b.content } else { (@($b.content | ForEach-Object { $_.text }) -join "`n") }
                $results[[string]$b.tool_use_id] = @{ Text = $t; At = $e.timestamp }
            } elseif ($b.type -eq 'tool_use') {
                if ($b.name -eq 'AskUserQuestion') { $f.Asked = $true; continue }
                if ($b.name -ne 'Bash' -and $b.name -ne 'PowerShell') { continue }
                $c = [string]$b.input.command; $r = $results[[string]$b.id]
                if (-not $r -or -not (Test-DirectRun $c)) { continue }
                $sec = Get-TestSeconds $r.Text
                if ($sec -gt 60 -and $r.At -and $e.timestamp) { $sec = [Math]::Min($sec, ([datetime]$r.At - [datetime]$e.timestamp).TotalSeconds) }
                if ($sec -gt 60 -and -not $f.Run) {
                    $c = ($c -replace '\s+', ' ').Trim(); if ($c.Length -gt 160) { $c = $c.Substring(0, 160) + '...' }
                    $f.Seconds = [int]$sec; $f.Run = $c; $f.Id = [string]$b.id
                }
            }
        }
    }
    if ($prompt -and $from -eq 0) { $f.Whole = $true }
    return $f
}

function Test-EndsOnOffer([string]$Message) {
    # The last line that is not empty, outside code fences and quotes, ends on an offer put as a question. What should I ...? asks for
    # something else, and a question inside quotation marks is somebody's words. What would you like (me) to ...? counts too (0.351.0).
    $last = ''; $inFence = $false
    foreach ($line in ($Message -split "`r?`n")) {
        if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence -or $line -match '^\s*>' -or -not $line.Trim()) { continue }
        $last = $line
    }
    if ($last.Length -gt 500) { $last = $last.Substring($last.Length - 500) }     # an offer is short, and the pattern is slow on a long line
    if ($last -match '(?i)\bwhat would you like (?:me )?to\b[^?]*\?(?:\s*\([^)]{1,40}\))?[\s*_`)]*$') { return $true }
    if ($last -notmatch '(?i)(\b(?:what|which|how|where|when|why|who)(?:\s+\w+){0,2}\s+)?\b(?:shall I|should I|(?:do you )?want me to|would you like me to)\b[^?]*\?(?:\s*\([^)]{1,40}\))?[\s*_`)]*$') { return $false }
    return -not $Matches[1]
}

function Get-TurnEndReason($Payload, [string]$Message, [bool]$Subagent, [string]$AgentId) {
    # 0.339.0: the two checks that read the turn's transcript; '' when neither has anything to say.
    try {
        $offer = -not $Subagent -and (Test-EndsOnOffer $Message)
        $register = Test-Path -LiteralPath $RegisterFile
        if (-not $offer -and -not $register) { return '' }
        $path = [string]$Payload.transcript_path
        if ($Subagent) {
            $path = [string]$Payload.agent_transcript_path     # SubagentStop has it; a hand-back does not: beside the session's own
            if (-not $path -and $Payload.transcript_path) { $path = Join-Path (([string]$Payload.transcript_path) -replace '\.jsonl$', '') ('subagents\agent-' + $AgentId + '.jsonl') }
        }
        $f = Get-TurnFacts $path $Subagent
        $run = $register -and $f.Run
        if ($run -and $Subagent) {
            # Each run is named once: a hand-back is followed by a SubagentStop, and stop_hook_active does not cover both. The marker holds the call's id.
            $told = Join-Path (Join-Path ([System.IO.Path]::GetTempPath()) 'waiting_check') ($AgentId + '-run')
            if ((Test-Path -LiteralPath $told) -and ([System.IO.File]::ReadAllText($told)).Trim() -eq $f.Id) { return '' }
            New-Item -ItemType Directory -Force -Path (Split-Path $told) | Out-Null
            [System.IO.File]::WriteAllText($told, $f.Id)
        }
        $r = @()
        if ($offer -and $f.Whole -and -not $f.Asked) {
            $r += 'Your turn ends on a question to the user in plain text (write_for_the_reader obligation 6). Ask it now with the question ' +
                'tool (AskUserQuestion): the offer first and recommended, "not now" second (for an open question, the likely answers), each with its cost, and the question complete in ' +
                'itself. Do not repeat your report. If you have no question tool, or the user said they want questions as text, or a rule or skill has you ask this openly (nothing is pending, a note, a first question about the problem), end the turn as it is.'
        }
        if ($run) {
            $r += ('A test run went outside the run register and took {0} s in all by its own output: {1}. Its result stands; do not run it again. ' -f $f.Seconds, $f.Run) +
                'From now on start a run that can take over a minute through run_register.ps1 (the work-while-waiting skill has the command), so that other ' +
                'sessions on this PC see it and wait their turn. ' + $(if ($Subagent) { 'Hand in your report again, whole, with one line added that names this run and its time.' }
                else { 'Add one line to the user that names this run and its time, and do not repeat your report.' })
        }
        return ($r -join ' ')
    } catch { return '' }     # the checks after this one still run
}

function Invoke-WaitingCheck([string]$Text) {
    # The hook's whole decision: the payload text in, Claude Code's answer out, or '' for none. The tests call it in
    # their own process; the hook below runs it on stdin.
    try {
        # TrimStart: a byte-order mark makes Windows PowerShell 5.1's ConvertFrom-Json fail, and the check then passes
        # everything silently (the test suite's stdin carries one).
        $text = $Text.TrimStart([char]0xFEFF)
        if (-not $text.Trim()) { return '' }
        $payload = $text | ConvertFrom-Json

        if ($payload.PSObject.Properties.Name -contains 'stop_hook_active' -and $payload.stop_hook_active -eq $true) { return '' }
        $event = ''
        if ($payload.PSObject.Properties.Name -contains 'hook_event_name') { $event = [string]$payload.hook_event_name }
        $handback = $event -eq 'PreToolUse'
        $names = @($payload.PSObject.Properties.Name)
        $copilot = -not $event -and $names -contains 'sessionId' -and $names -contains 'stopReason'
        if ($copilot) {
            if ($names -contains 'agentName' -or $names -contains 'response') {
                $event = 'SubagentStop'
                $message = [string]$payload.response
            } elseif ($payload.parentAgentId) {
                return ''    # agentStop for a subagent: its subagentStop follows, with the report
            } else {
                $message = Get-CopilotLastMessage ([string]$payload.transcriptPath)
            }
        } elseif ($handback) {
            # 0.189.1: the subagent's report, read before it is delivered (hooks.PreToolUse, matcher SubagentHandback).
            if ([string]$payload.tool_name -ne 'SubagentHandback') { return '' }
            $agentId = [string]$payload.agent_id
            if ($agentId -notmatch '^[A-Za-z0-9_-]{1,64}$') { return '' }
            if (-not ($payload.PSObject.Properties.Name -contains 'tool_input') -or -not $payload.tool_input) { return '' }
            $message = [string]$payload.tool_input.message
        } else {
            if (-not ($payload.PSObject.Properties.Name -contains 'last_assistant_message')) { return '' }
            $message = [string]$payload.last_assistant_message
            if ($event -eq 'SubagentStop' -and [string]$payload.agent_id -match '^[A-Za-z0-9_-]{1,64}$') {
                $marker = Join-Path (Join-Path ([System.IO.Path]::GetTempPath()) 'waiting_check') ([string]$payload.agent_id)
                if (Test-Path -LiteralPath $marker) {
                    # sent back once in this run, at its hand-back; the run ends here, so a resumed one starts fresh
                    Remove-Item -LiteralPath $marker -Force -ErrorAction SilentlyContinue
                    return ''
                }
            }
        }
        if (-not $message) { return '' }

        $subagent = $handback -or ($event -eq 'SubagentStop')

        $bare = @()
        $inFence = $false
        foreach ($line in ($message -split "`r?`n")) {
            if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
            if ($inFence) { continue }
            # -cmatch: case-sensitive, so prose such as "Waiting: for your reply" is not the marked line
            if ($line -cmatch '^\s*(?:[-*+]\s+|\d+[.)]\s+|#+\s+)?[*_`]*WAITING:') {
                if ($subagent -or $line -notmatch 'beside it:|idle by choice:|a wake waits on your answer') { $bare += $line.Trim() }
            }
        }
        if ($bare.Count -eq 0) {
            # 0.214.0: a main session that ends idle on a clock time far off. BE-HUB System's T-502 (2026-12-02): the
            # work was done at 15:39 and the session waited for an 18:03 run until the user objected, though the rule
            # already said a set time is no reason to idle. A WAITING: line with `idle by choice:` and a time after
            # `at` or `until` (24-hour; a time followed by am/pm is skipped) that is more than 30 minutes and at most 12
            # hours ahead (a time further on reads as one already past) is sent back once per time per session: a marker
            # file named after the session and the time stands in for "asked once". `wakes me by` is not read: that is
            # a watcher's time limit on a job already running, not a set hour; nor is a time after `started`, `expected`
            # or `end` (0.221.0: "expected at 17:00" is a running job's estimate). No session_id -> nothing, so it can
            # never nag. WAITING_CHECK_NOW (HH:MM) pins the clock for the test suite only.
            if ($handback) {
                # a report with no WAITING: line ends the run: its once-marker goes with it
                Remove-Item -LiteralPath (Join-Path (Join-Path ([System.IO.Path]::GetTempPath()) 'waiting_check') $agentId) -Force -ErrorAction SilentlyContinue
            }
            if ($copilot) { $more = '' }
            elseif ($subagent) {
                $id = [string]$payload.agent_id; $more = ''
                if ($id -match '^[A-Za-z0-9_-]{1,64}$') { $more = Get-TurnEndReason $payload $message $true $id }
                if ($more -and $handback) {
                    return (@{ hookSpecificOutput = @{ hookEventName = 'PreToolUse'; permissionDecision = 'deny'; permissionDecisionReason = $more } } | ConvertTo-Json -Compress)
                }
            } else { $more = Get-TurnEndReason $payload $message $false '' }
            if ($more) { return (@{ decision = 'block'; reason = $more } | ConvertTo-Json -Compress) }
            if ($subagent) { return '' }
            $session = if ($copilot) { [string]$payload.sessionId } else { [string]$payload.session_id }
            if ($session -notmatch '^[A-Za-z0-9_-]{1,64}$') { return '' }
            $now = Get-Date
            if ($env:WAITING_CHECK_NOW -match '^([01]\d|2[0-3]):([0-5]\d)$') {
                $now = (Get-Date).Date.AddHours([int]$Matches[1]).AddMinutes([int]$Matches[2])
            }
            $far = $null
            $inFence = $false
            foreach ($line in ($message -split "`r?`n")) {
                if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
                if ($inFence) { continue }
                if ($line -cnotmatch '^\s*(?:[-*+]\s+|\d+[.)]\s+|#+\s+)?[*_`]*WAITING:' -or $line -notmatch 'idle by choice:') { continue }
                foreach ($m in [regex]::Matches($line, '(?i)(?<!(?:started|expected|end|read)\s)\b(?:at|until)\s+([01]?\d|2[0-3]):([0-5]\d)\b(?!\s*[ap]\.?m)')) {
                    $t = $now.Date.AddHours([int]$m.Groups[1].Value).AddMinutes([int]$m.Groups[2].Value)
                    $ahead = ($t - $now).TotalMinutes
                    if ($ahead -lt 0) { $ahead += 1440 }
                    if ($ahead -gt 30 -and $ahead -le 720) { $far = '{0:D2}{1:D2}' -f [int]$m.Groups[1].Value, [int]$m.Groups[2].Value; $farLine = $line.Trim(); break }
                }
                if ($far) { break }
            }
            # 0.265.0 (Knowledge-Documentation AP-48, 2026-12-15): a `started` or `since` time 3 minutes to 6 hours after the
            # clock is a time written ahead of it, not a set hour; any WAITING: line, sent back once per time per session.
            # Further ahead it reads as yesterday's, and is left alone.
            $ahead = $null
            if (-not $far) {
                $inFence = $false
                foreach ($line in ($message -split "`r?`n")) {
                    if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
                    if ($inFence) { continue }
                    if ($line -cnotmatch '^\s*(?:[-*+]\s+|\d+[.)]\s+|#+\s+)?[*_`]*WAITING:') { continue }
                    foreach ($m in [regex]::Matches($line, '(?i)\b(?:started|since)\s+(?:at\s+)?([01]?\d|2[0-3]):([0-5]\d)\b(?!\s*[ap]\.?m)')) {
                        $t = $now.Date.AddHours([int]$m.Groups[1].Value).AddMinutes([int]$m.Groups[2].Value)
                        $by = ($t - $now).TotalMinutes
                        if ($by -gt 2 -and $by -le 360) { $ahead = 'S{0:D2}{1:D2}' -f [int]$m.Groups[1].Value, [int]$m.Groups[2].Value; $farLine = $line.Trim(); break }
                    }
                    if ($ahead) { break }
                }
            }
            if (-not $far -and -not $ahead) { return '' }
            $dir = Join-Path ([System.IO.Path]::GetTempPath()) 'waiting_check'
            $marker = Join-Path $dir ($session + '-' + $(if ($far) { $far } else { $ahead }))
            if (Test-Path -LiteralPath $marker) { return '' }
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            New-Item -ItemType File -Force -Path $marker | Out-Null
            if ($ahead) {
                $reason = 'Your WAITING: line gives a start time later than the clock (' + $now.ToString('HH:mm') + ' now). ' +
                    'Read the time again from the run''s own output or the clock, correct the line, then end the turn. ' +
                    'This check fires once for this time. The line was: ' + $farLine
                return (@{ decision = 'block'; reason = $reason } | ConvertTo-Json -Compress)
            }
            $reason = 'Your turn ends idle on a clock time more than 30 minutes away (work_while_waiting: a run set for ' +
                'a later time is no reason to idle). Before you end the turn: (1) if the work it waits for is done and the ' +
                'user did not say why it must wait for that time, ask them once whether to start it now, with "start now" ' +
                'among the options, with the question tool; ' +
                'a time a project rule sets is that rule''s: say so in the line instead; (2) meanwhile prepare each open ' +
                'item that is PAUSED or waits on the user: read it, research what it turns on and draft its options for a ' +
                'one-pick answer, writing nothing it would change and resuming nothing; then end the turn. This check ' +
                'fires once for this time. The line was: ' + $farLine
            $out = @{ decision = 'block'; reason = $reason } | ConvertTo-Json -Compress
            return $out
        }

        $reason = 'Your turn ends on a WAITING: line that says neither what runs beside the wait nor why nothing does ' +
            '(work_while_waiting). Before you end the turn, decide it from the open items, not from your report''s "next ' +
            'steps" for after the job: (1) ready work of the task you were asked to do that touches nothing the job is ' +
            'testing - do it, and end with "WAITING: ...; beside it: <what you did>"; (2) otherwise a pending item from the ' +
            'tracker, the resume pointer or a follow-up the user named - start it only if the user told you to start such ' +
            'work without asking (then "beside it: <item>"), else ask the user once, with the question tool, under a ' +
            'line ending "a wake waits on your answer" (only with no question tool: in text, ending "idle by choice: ' +
            'awaiting your answer above"); (3) if nothing qualifies, "idle by choice: <each open item and what it waits on, or nothing listed>". ' +
            'The line was: ' + $bare[0]
        if ($subagent) {
            $reason = 'You are a subagent: when your turn ends, nothing wakes you, so a WAITING: line here is a stall ' +
                'nobody sees. Do not end waiting. If the command is yours to run, run it now in the foreground under a ' +
                'timeout set to its budget and report its result. If it is too long for you (a full-suite run), do not ' +
                'start it: report the commit, what you ran, and that the run is your caller''s. If something you ' +
                'started is still going, stop it or wait for it in the foreground first. If you are only quoting such a ' +
                'line, put it in a code block. The line was: ' + $bare[0]
        }
        if ($handback) {
            # Once per run: PreToolUse carries no stop_hook_active, so a marker file stands in for it. A subagent
            # that writes WAITING: again on its second hand-back is let through rather than looped.
            $dir = Join-Path ([System.IO.Path]::GetTempPath()) 'waiting_check'
            $marker = Join-Path $dir $agentId
            if (Test-Path -LiteralPath $marker) { return '' }
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            New-Item -ItemType File -Force -Path $marker | Out-Null
            $reason = $reason -replace 'when your turn ends, nothing wakes you', 'once your report is handed back, nothing wakes you' `
                -replace 'Do not end waiting\.', 'Do not hand back waiting.' `
                -replace 'The line was: ', 'Then hand back your report again. The line was: '
            $out = @{ hookSpecificOutput = @{ hookEventName = 'PreToolUse'; permissionDecision = 'deny';
                permissionDecisionReason = $reason } } | ConvertTo-Json -Compress
        } else {
            $out = @{ decision = 'block'; reason = $reason } | ConvertTo-Json -Compress
        }
        return $out
    } catch {
        # fail open: a broken check must never trap the user in a turn
    }
    return ''
}

if (-not $GuardRunAsHook) { return }

$stdin = [Console]::OpenStandardInput()
$buffer = New-Object System.IO.MemoryStream
$stdin.CopyTo($buffer)
$answer = Invoke-WaitingCheck ([System.Text.Encoding]::UTF8.GetString($buffer.ToArray()))
if ($answer) { [Console]::Out.Write($answer) }
exit 0
