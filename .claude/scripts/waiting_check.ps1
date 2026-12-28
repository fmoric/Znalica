# Waiting check - a turn-end hook (Claude Code Stop, Copilot CLI agentStop) that refuses to let a turn end on a bare WAITING: line.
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
# open costs nothing. The Stop and SubagentStop entries in .claude/settings.json are a bash command that starts
# PowerShell only when the message contains WAITING: (skills/deliver-packet/waiting-check.md). Copilot CLI runs those
# entries in PowerShell, where they fail to parse and are skipped. The PreToolUse entry is in the guards' form instead,
# because a failing tool hook denies the call on Copilot: it parses in both shells and does nothing where
# CLAUDE_PROJECT_DIR is unset.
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
