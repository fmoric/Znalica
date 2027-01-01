# Tests for waiting_check.ps1. Run from anywhere:
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/tests/test_waiting_check.ps1
# Each case calls the check's decision function (Invoke-WaitingCheck) in this process with a Stop, SubagentStop or
# hand-back payload, and checks whether it answered with a block. A contract group then runs a few of them the way
# Claude Code does - a fresh powershell process, payload on stdin, exit code 0 (0.221.1: one process per case took
# 131 s for 63 cases). Prints one line per case and an `N/N passed` total; exits 1 on any failure.
# The blocking cases are what prove the check is live: a script that fails to parse its input passes every
# allow case too (found while writing this suite: a byte-order mark on stdin did exactly that).
# ASCII only (see waiting_check.ps1).

$script = Join-Path (Split-Path $PSScriptRoot -Parent) 'waiting_check.ps1'
if (-not (Test-Path $script)) { Write-Output "FAIL [setup] waiting_check.ps1 not found at $script"; exit 1 }

. $script

function Invoke-CheckInProcess([string]$payload) {
    return @{ Out = [string](Invoke-WaitingCheck $payload); Code = 0 }
}

function Invoke-Check([string]$payload) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell'
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $script + '"'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
    $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $p.StandardInput.Close()
    $out = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()
    return @{ Out = $out; Code = $p.ExitCode }
}

function Payload([string]$message, [bool]$active = $false, [string]$event = 'Stop') {
    return (@{ hook_event_name = $event; stop_hook_active = $active; last_assistant_message = $message } |
        ConvertTo-Json -Compress)
}
function SubPayload([string]$message, [bool]$active = $false) { return (Payload $message $active 'SubagentStop') }
# Claude Code 2.1.353 and later: SubagentStop after a hand-back carries the report as last_assistant_message.
function SubIdPayload([string]$message, [string]$agent) {
    return (@{ hook_event_name = 'SubagentStop'; stop_hook_active = $false; agent_id = $agent; last_assistant_message = $message } |
        ConvertTo-Json -Compress)
}
# A hand-back (0.189.1): a PreToolUse payload for the SubagentHandback tool. Each run uses its own agent ids, so a
# marker left by an earlier run cannot turn a deny case into a pass; the markers are removed at the end.
$run = [guid]::NewGuid().ToString('N').Substring(0, 12)
function HbPayload([string]$message, [string]$agent, [string]$tool = 'SubagentHandback') {
    $p = @{ hook_event_name = 'PreToolUse'; tool_name = $tool; tool_input = @{ message = $message } }
    if ($agent) { $p.agent_id = "t$run$agent" }
    return ($p | ConvertTo-Json -Compress)
}

# 0.214.0: a main-session Stop carrying a session id, for the far-clock-time check. The clock is pinned to 14:00
# through WAITING_CHECK_NOW, which each case's powershell inherits, so the cases do not depend on the hour they run.
$env:WAITING_CHECK_NOW = '14:00'
function SPayload([string]$message, [string]$session) {
    return (@{ hook_event_name = 'Stop'; stop_hook_active = $false; session_id = "t$run$session"; last_assistant_message = $message } |
        ConvertTo-Json -Compress)
}

# 0.288.0: Copilot CLI's payloads, in the shape probed on 1.0.129. Each agentStop case writes its own events.jsonl.
$cop = Join-Path ([System.IO.Path]::GetTempPath()) ('waiting-check-test-' + $run)
New-Item -ItemType Directory -Force -Path $cop | Out-Null
function Ev([string]$type, $data = @{}, [string]$agent = '') {
    $e = @{ type = $type; data = $data }
    if ($agent) { $e.agentId = $agent }
    return ($e | ConvertTo-Json -Compress -Depth 5)
}
function Turn([string]$message, [string]$agent = '') {
    return @((Ev 'assistant.turn_start' @{ turnId = '0' } $agent), (Ev 'assistant.message' @{ content = $message } $agent), (Ev 'assistant.turn_end' @{ turnId = '0' } $agent))
}
# 0.339.0: Claude Code transcripts for the offer and the direct-run check. Each case writes its own .jsonl; a turn is the lines
# of one promptId. The register's file is this test's own, so the cases do not depend on whether it is delivered here.
function TUser([string]$prompt, [string]$text = 'go') { return (@{ type = 'user'; promptId = $prompt; message = @{ role = 'user'; content = $text } } | ConvertTo-Json -Compress -Depth 6) }
function TTool([string]$prompt, [string]$name, $in, [string]$output, [int]$wall = 700) {
    $id = 'tu' + ($name + ($in | ConvertTo-Json -Compress) + $prompt).GetHashCode()     # the same call has the same id in each case
    $t0 = [datetime]'2026-12-29T10:00:00Z'; $at = $t0.ToUniversalTime().ToString('o'); $done = $t0.ToUniversalTime().AddSeconds($wall).ToString('o')
    return @((@{ type = 'assistant'; timestamp = $at; message = @{ content = @(@{ type = 'tool_use'; id = $id; name = $name; input = $in }) } } | ConvertTo-Json -Compress -Depth 6),
        (@{ type = 'user'; promptId = $prompt; timestamp = $done; message = @{ content = @(@{ type = 'tool_result'; tool_use_id = $id; content = $output }) } } | ConvertTo-Json -Compress -Depth 6))
}
function TRun([string]$command, [string]$output, [string]$prompt = 'p2', [int]$wall = 700, [string]$tool = 'Bash') { return (TTool $prompt $tool @{ command = $command } $output $wall) }
$defaultRegister = $RegisterFile
$RegisterFile = Join-Path $cop 'run_register.ps1'; Set-Content -LiteralPath $RegisterFile -Value '#' -Encoding ASCII
function CcPayload([string]$name, [string]$message, [string[]]$lines, [string]$event = 'Stop', [bool]$active = $false) {
    # The files are written when the cases are built, so each case needs a name of its own; cases of one subagent share what stands before the dash.
    $who = ($name -split '-')[0]; $f = Join-Path $cop "$name.jsonl"
    $p = @{ hook_event_name = $event; stop_hook_active = $active; last_assistant_message = $message; transcript_path = $f }
    if ($event -ne 'Stop') {
        $p.agent_id = "t$run$who"; $sub = Join-Path $cop "$name\subagents"; New-Item -ItemType Directory -Force -Path $sub | Out-Null
        $f = Join-Path $sub "agent-t$run$who.jsonl"
        if ($event -eq 'SubagentStop') { $p.agent_transcript_path = $f } else { $p.Remove('last_assistant_message'); $p.tool_name = 'SubagentHandback'; $p.tool_input = @{ message = $message } }
    }
    if ($lines) { [System.IO.File]::WriteAllLines($f, $lines) }
    return ($p | ConvertTo-Json -Compress -Depth 5)
}
$offer = "Done: 12 passed.`n`n**Shall I merge pull request #12 into main?**"
$long = '===== 40 passed, 2 warnings in 75.31s (0:01:15) ====='
$pu = TUser 'p2'
function CopPayload([string]$name, [string[]]$events, [bool]$active = $false, $extra = @{}) {
    $file = Join-Path $cop "$name.jsonl"
    [System.IO.File]::WriteAllText($file, (($events -join "`n") + "`n"))
    $p = @{ sessionId = "t$run$name"; timestamp = 1; cwd = $cop; transcriptPath = $file; stopReason = 'end_turn'; stop_hook_active = $active }
    foreach ($k in $extra.Keys) { $p[$k] = $extra[$k] }
    return ($p | ConvertTo-Json -Compress)
}
function CopSub([string]$response, [bool]$active = $false) {
    return (CopPayload 'sub' (Turn 'WAITING: the parent') $active @{ agentId = 'a1'; agentType = 'x'; agentName = 'x'; parentAgentId = 'p1'; response = $response })
}
$filler = Ev 'tool.execution_complete' @{ result = ('x' * 1200000) }

$filler4 = @((TUser 'p2' ('x' * 1100000)) -replace '"promptId":"p2",?', '') * 4
$cases = @(
    @{ Name = 'bare WAITING line blocks';            Block = $true;  In = (Payload "Report.`n`nWAITING: the batch, started 14:06, wakes me by 15:00") },
    @{ Name = 'bold bare WAITING line blocks';       Block = $true;  In = (Payload "Report.`n**WAITING:** the batch, started 14:06") },
    @{ Name = 'one bare among two lines blocks';     Block = $true;  In = (Payload "WAITING: a; beside it: fix T-1`nWAITING: b, started 14:00") },
    @{ Name = 'beside it passes';                    Block = $false; In = (Payload "Report.`nWAITING: the batch, started 14:06; beside it: T-375 fix") },
    @{ Name = 'idle by choice passes';               Block = $false; In = (Payload "WAITING: the review, started 14:06; idle by choice: every next step needs it") },
    @{ Name = 'question form passes';                Block = $false; In = (Payload "WAITING: the batch, started 14:06; a wake waits on your answer") },
    @{ Name = 'stop_hook_active passes';             Block = $false; In = (Payload "WAITING: the batch, started 14:06" $true) },
    @{ Name = 'no WAITING line passes';              Block = $false; In = (Payload "Done. PR #12 is merged.") },
    @{ Name = 'WAITING quoted mid-line passes';      Block = $false; In = (Payload "The rule asks for a ``WAITING:`` line with a suffix.") },
    @{ Name = 'missing last_assistant_message';      Block = $false; In = '{"hook_event_name":"Stop","stop_hook_active":false}' },
    @{ Name = 'malformed JSON passes';               Block = $false; In = '{"hook_event_name":' },
    @{ Name = 'empty input passes';                  Block = $false; In = '' },
    @{ Name = 'list item bare line blocks';          Block = $true;  In = (Payload "- WAITING: the batch, started 14:06") },
    @{ Name = 'numbered bare line blocks';           Block = $true;  In = (Payload "1. WAITING: the batch, started 14:06") },
    @{ Name = 'heading bare line blocks';            Block = $true;  In = (Payload "## WAITING: the batch") },
    @{ Name = 'rule example in a code fence passes'; Block = $false; In = (Payload "The form is:`n``````n WAITING: <job>, started <time>`n``````n`nDone.") },
    @{ Name = 'blockquote passes';                   Block = $false; In = (Payload "> WAITING: the batch, quoted from the rule") },
    @{ Name = 'lower-case Waiting passes';           Block = $false; In = (Payload "Waiting: for your reply on the plan.") },
    @{ Name = 'old offer suffix still passes';       Block = $false; In = (Payload "Shall I fix T-1?`nWAITING: the batch; idle by choice: awaiting an answer to the offer above") },
    @{ Name = 'non-ASCII bare line blocks';          Block = $true;  In = (Payload ("Gotovo " + [char]0x0161 + [char]0x0107 + ".`nWAITING: batch " + [char]0x017E)) },
    @{ Name = 'subagent bare line blocks';           Block = $true;  In = (SubPayload "Fixes applied.`nWAITING: the quick checks (started now) wake me when they exit") },
    @{ Name = 'subagent beside-it line blocks';      Block = $true;  In = (SubPayload "WAITING: the run, started 09:36; beside it: the report") },
    @{ Name = 'subagent idle-by-choice blocks';      Block = $true;  In = (SubPayload "WAITING: the run; idle by choice: every next step needs it") },
    @{ Name = 'subagent block names the subagent';   Block = $true;  Match = 'You are a subagent'; In = (SubPayload "WAITING: the run") },
    @{ Name = 'main-session reason is not subagent'; Block = $true;  NoMatch = 'You are a subagent'; In = (Payload "WAITING: the run") },
    @{ Name = 'reason sends an offer to the question tool'; Block = $true; Match = 'question tool'; In = (Payload "WAITING: the run") },
    @{ Name = 'reason no longer says in prose';      Block = $true;  NoMatch = 'in prose'; In = (Payload "WAITING: the run") },
    # 0.240.0: running work is no reason for a text question any more.
    @{ Name = 'reason allows no plain text for running work'; Block = $true; NoMatch = 'plain text|only you can act on'; In = (Payload "WAITING: the run") },
    @{ Name = 'reason names the wake-waits line';    Block = $true;  Match = 'a wake waits on your answer'; In = (Payload "WAITING: the run") },
    @{ Name = 'subagent with no WAITING passes';     Block = $false; In = (SubPayload "Done: 278 tests passed in 72 s on 59316d02.") },
    @{ Name = 'subagent stop_hook_active passes';    Block = $false; In = (SubPayload "WAITING: the run" $true) },
    @{ Name = 'no hook_event_name is main session';  Block = $false; In = '{"stop_hook_active":false,"last_assistant_message":"WAITING: the run; beside it: the report"}' },
    @{ Name = 'no hook_event_name bare blocks';      Block = $true;  NoMatch = 'You are a subagent'; In = '{"stop_hook_active":false,"last_assistant_message":"WAITING: the run"}' },
    @{ Name = 'subagent fenced quote passes';        Block = $false; In = (SubPayload "The brief said:`n``````n WAITING: <job>`n``````n`nDone.") },
    @{ Name = 'handback bare line denies';           Block = $true;  Deny = $true; Match = 'You are a subagent'; In = (HbPayload "Fixes applied.`nWAITING: the checks wake me" 'a') },
    @{ Name = 'handback deny says hand back again';  Block = $true;  Deny = $true; Match = 'hand back your report again'; In = (HbPayload "WAITING: the run" 'b') },
    @{ Name = 'handback same agent second passes';   Block = $false; In = (HbPayload "WAITING: the run" 'b') },
    @{ Name = 'stop after a denied handback passes'; Block = $false; In = (SubIdPayload "WAITING: the run" "t${run}b") },
    # The marker lasts one run: a subagent resumed after that stop, or after a clean hand-back, is checked again.
    @{ Name = 'resumed subagent handback denies';    Block = $true;  Deny = $true; In = (HbPayload "WAITING: the run" 'b') },
    @{ Name = 'clean second handback passes';        Block = $false; In = (HbPayload "Done: 12 passed." 'b') },
    @{ Name = 'resumed subagent stop blocks';        Block = $true;  In = (SubIdPayload "WAITING: the run" "t${run}b") },
    @{ Name = 'stop of another subagent blocks';     Block = $true;  Match = 'You are a subagent'; In = (SubIdPayload "WAITING: the run" "t${run}z") },
    @{ Name = 'stop with a path-like id blocks';     Block = $true;  In = (SubIdPayload "WAITING: the run" "../waiting_check/t${run}b") },
    @{ Name = 'handback beside-it line denies';      Block = $true;  Deny = $true; In = (HbPayload "WAITING: the run; beside it: the report" 'c') },
    @{ Name = 'handback with no WAITING passes';     Block = $false; In = (HbPayload "Done: 278 tests passed." 'd') },
    @{ Name = 'handback fenced quote passes';        Block = $false; In = (HbPayload "The brief said:`n``````n WAITING: <job>`n``````n`nDone." 'e') },
    @{ Name = 'handback without agent_id passes';    Block = $false; In = (HbPayload "WAITING: the run" '') },
    @{ Name = 'PreToolUse for another tool passes';  Block = $false; In = (HbPayload "WAITING: the run" 'f' 'Bash') },
    @{ Name = 'handback without tool_input passes';  Block = $false; In = ('{"hook_event_name":"PreToolUse","tool_name":"SubagentHandback","agent_id":"t' + $run + 'g"}') },
    # 0.190.5: an agent id that is not a plain name never becomes a file name, and a cut-off payload is not judged.
    @{ Name = 'handback path-like agent id passes';  Block = $false; In = ('{"hook_event_name":"PreToolUse","tool_name":"SubagentHandback","agent_id":"../../t' + $run + 'h","tool_input":{"message":"WAITING: the run"}}') },
    @{ Name = 'handback dotted agent id passes';     Block = $false; In = ('{"hook_event_name":"PreToolUse","tool_name":"SubagentHandback","agent_id":"t' + $run + '.i","tool_input":{"message":"WAITING: the run"}}') },
    @{ Name = 'handback truncated payload passes';   Block = $false; In = ('{"hook_event_name":"PreToolUse","tool_name":"SubagentHandback","agent_id":"t' + $run + 'j","tool_input":{"message":"WAITING: the') },
    # 0.214.0: idle on a clock time far off is sent back once per time per session.
    @{ Name = 'idle on a far time blocks';           Block = $true;  Match = 'start now'; In = (SPayload "Done.`nWAITING: full suite at 18:00, nothing wakes me: ask me to check; idle by choice: nothing listed" 'k') },
    @{ Name = 'same session and time again passes';  Block = $false; In = (SPayload "WAITING: full suite at 18:00, nothing wakes me: ask me to check; idle by choice: nothing listed" 'k') },
    @{ Name = 'same session, another time blocks';   Block = $true;  In = (SPayload "WAITING: the batch until 20:30; idle by choice: nothing listed" 'k') },
    @{ Name = 'another session, same time blocks';   Block = $true;  In = (SPayload "WAITING: full suite at 18:00; idle by choice: nothing listed" 'p') },
    @{ Name = 'a time under 30 minutes passes';      Block = $false; In = (SPayload "WAITING: the batch at 14:20; idle by choice: nothing listed" 'l') },
    @{ Name = 'a watcher time limit passes';         Block = $false; In = (SPayload "WAITING: dev agent T-1, started 14:00, wakes me by 15:30; idle by choice: awaiting your answer above" 'q') },
    @{ Name = 'expected end and limit pass';         Block = $false; In = (SPayload "WAITING: embedding job, started 11:50, expected end 17:00, wakes me by 21:50 at the latest; idle by choice: nothing listed" 'v') },
    @{ Name = 'expected at a far time passes';       Block = $false; In = (SPayload "WAITING: embedding job, started 11:50, expected at 17:00, wakes me by 21:50 at the latest; idle by choice: nothing listed" 'w') },
    @{ Name = 'expected end at a far time passes';   Block = $false; In = (SPayload "WAITING: embedding job, started 11:50, expected end at 17:00; idle by choice: nothing listed" 'x') },
    # 0.253.0: the last-result slot names a past time, never a set hour.
    @{ Name = 'last result read at a time passes';   Block = $false; In = (SPayload "WAITING: dev agent T-1, started 11:50, 130 of 180 min, last result read at 09:00: failed, expected end unknown; idle by choice: nothing listed" 'ra') },
    # 0.265.0 (AP-48): a start time written ahead of the clock (14:00 here) is sent back once; a past one is not.
    @{ Name = 'a start time ahead of the clock blocks'; Block = $true; Match = 'later than the clock'; In = (SPayload "WAITING: the suite, started 15:10; beside it: T-1" 'fa') },
    @{ Name = 'the same start time again passes';   Block = $false; In = (SPayload "WAITING: the suite, started 15:10; beside it: T-1" 'fa') },
    @{ Name = 'a start time 2 minutes ahead passes'; Block = $false; In = (SPayload "WAITING: the suite, since 14:02; beside it: T-1" 'fb') },
    @{ Name = 'a start time 7 hours ahead passes';   Block = $false; In = (SPayload "WAITING: the suite, started 21:00; beside it: T-1" 'fc') },
    @{ Name = 'started at a time passes';            Block = $false; In = (SPayload "WAITING: the run, started at 01:30; idle by choice: nothing listed" 'u') },
    @{ Name = 'a 12-hour clock time passes';         Block = $false; In = (SPayload "WAITING: the run at 6:30 pm; idle by choice: nothing listed" 'r') },
    @{ Name = 'a time past midnight blocks';         Block = $true;  Now = '23:00'; In = (SPayload "WAITING: the batch at 01:00; idle by choice: nothing listed" 's') },
    @{ Name = 'a far time in a code fence passes';   Block = $false; In = (SPayload "The form:`n``````nWAITING: x at 18:00; idle by choice: y`n``````" 't') },
    @{ Name = 'a start time alone passes';           Block = $false; In = (SPayload "WAITING: the review, started 21:00; idle by choice: every next step needs it" 'm') },
    @{ Name = 'a time already past passes';          Block = $false; In = (SPayload "WAITING: the batch, at 09:00; idle by choice: nothing listed" 'n') },
    @{ Name = 'beside it on a far time passes';      Block = $false; In = (SPayload "WAITING: full suite at 18:00; beside it: T-504 fix" 'o') },
    @{ Name = 'far time with no session id passes';  Block = $false; In = (Payload "WAITING: full suite at 18:00; idle by choice: nothing listed") },
    @{ Name = 'copilot bare line blocks';            Block = $true;  NoMatch = 'You are a subagent'; In = (CopPayload 'ca' (Turn "Report.`nWAITING: the batch")) },
    @{ Name = 'copilot beside it passes';            Block = $false; In = (CopPayload 'cb' (Turn 'WAITING: the batch; beside it: T-1')) },
    @{ Name = 'copilot stop_hook_active passes';     Block = $false; In = (CopPayload 'cc' (Turn 'WAITING: the batch') $true) },
    @{ Name = 'copilot earlier turn is not judged';  Block = $false; In = (CopPayload 'cd' ((Turn 'WAITING: the batch') + (Turn 'Done.'))) },
    @{ Name = 'copilot turn with no text passes';    Block = $false; In = (CopPayload 'ce' ((Turn 'WAITING: the batch') + (Turn ''))) },
    @{ Name = 'copilot subagent text is not the main'; Block = $false; In = (CopPayload 'cf' ((Turn 'Done.') + (Turn 'WAITING: x' 'a1'))) },
    @{ Name = 'copilot main text before a subagent'; Block = $true;  In = (CopPayload 'cg' ((Turn 'WAITING: the batch') + (Turn 'Done.' 'a1'))) },
    @{ Name = 'copilot long transcript blocks';      Block = $true;  In = (CopPayload 'ch' (@($filler) + (Turn 'WAITING: the batch'))) },
    @{ Name = 'copilot broken lines are skipped';    Block = $true;  In = (CopPayload 'ci' (@('{"type":"assistant.message",') + (Turn 'WAITING: the batch') + @('{"type":"assistant.message","da'))) },
    @{ Name = 'copilot no transcript file passes';   Block = $false; In = (CopPayload 'cj' (Turn 'WAITING: x') $false @{ transcriptPath = 'Z:\none\events.jsonl' }) },
    @{ Name = 'copilot subagent agentStop passes';   Block = $false; In = (CopPayload 'ck' (Turn 'WAITING: the batch') $false @{ agentId = 'a1'; agentType = 'x'; parentAgentId = 'p1' }) },
    @{ Name = 'copilot far time blocks';             Block = $true;  Match = 'start now'; In = (CopPayload 'cl' (Turn 'WAITING: full suite at 18:00; idle by choice: nothing listed')) },
    @{ Name = 'copilot same far time again passes';  Block = $false; In = (CopPayload 'cl' (Turn 'WAITING: full suite at 18:00; idle by choice: nothing listed')) },
    @{ Name = 'copilot subagent bare line blocks';   Block = $true;  Match = 'You are a subagent'; In = (CopSub 'WAITING: the run; beside it: the report') },
    @{ Name = 'copilot subagent second try passes';  Block = $false; In = (CopSub 'WAITING: the run' $true) },
    @{ Name = 'copilot subagent report passes';      Block = $false; In = (CopSub 'Done: 12 passed.') },
    @{ Name = 'offer in text blocks';                Block = $true;  Match = 'AskUserQuestion'; In = (CcPayload 'q1' $offer @($pu)) },
    @{ Name = 'offer after the question tool passes'; Block = $false; In = (CcPayload 'q2' $offer (@($pu) + (TTool 'p2' 'AskUserQuestion' @{ questions = @() } 'answered'))) },
    @{ Name = 'question tool in an earlier turn does not count'; Block = $true; In = (CcPayload 'q3' $offer (@(TUser 'p1') + (TTool 'p1' 'AskUserQuestion' @{ questions = @() } 'answered') + @($pu))) },
    @{ Name = 'offer second try passes';             Block = $false; In = (CcPayload 'q4' $offer @($pu) 'Stop' $true) },
    @{ Name = 'offer with no transcript passes';     Block = $false; In = (CcPayload 'q5' $offer @()) },
    @{ Name = 'a question that offers nothing passes'; Block = $false; In = (CcPayload 'q6' "Go ahead. What's the first one?" @($pu)) },
    @{ Name = 'an offer that is not the end passes'; Block = $false; In = (CcPayload 'q7' "Shall I merge it?`n`nI merged it, as you said." @($pu)) },
    @{ Name = 'a quoted or fenced offer passes';     Block = $false; In = (CcPayload 'q8' "Its text:`n> Shall I merge it?`n``````n Do you want me to go?`n``````" @($pu)) },
    @{ Name = 'a subagent offer passes';             Block = $false; In = (CcPayload 'q9' $offer @($pu) 'SubagentStop') },
    @{ Name = 'direct run over a minute blocks';     Block = $true;  Match = '75 s in all by its own output: cd x'; In = (CcPayload 'r1' 'Done.' (@($pu) + (TRun 'cd x && uv run --directory p pytest tests/a.py -q' $long))) },
    @{ Name = 'direct dotnet run blocks';            Block = $true;  Match = '65 s'; In = (CcPayload 'r2' 'Done.' (@($pu) + (TRun 'dotnet test A.csproj' 'Passed!  - Failed: 0, Passed: 9, Duration: 1 m 5 s - A.dll'))) },
    @{ Name = 'direct run and offer give both';      Block = $true;  Match = 'AskUserQuestion.*outside the run register'; In = (CcPayload 'r3' $offer (@($pu) + (TRun 'pytest tests/a.py' $long))) },
    @{ Name = 'short direct run passes';             Block = $false; In = (CcPayload 'r4' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' '3 passed in 12.10s'))) },
    @{ Name = 'registered run passes';               Block = $false; In = (CcPayload 'r5' 'Done.' (@($pu) + (TRun 'powershell -File .claude/scripts/run_register.ps1 -Job a -Run "pytest tests/a.py"; pytest --version' $long))) },
    @{ Name = 'reading a log passes';                Block = $false; In = (CcPayload 'r6' 'Done.' (@($pu) + (TRun 'grep -E "passed|pytest " run.log; tail -3 pytest.log' $long))) },
    @{ Name = 'a commit message that names pytest passes'; Block = $false; In = (CcPayload 'r7' 'Done.' (@($pu) + (TRun "git commit -F - <<'EOF'`npytest took long`nEOF`ncat run.log" $long))) },
    @{ Name = 'direct run in an earlier turn passes'; Block = $false; In = (CcPayload 'r8' 'Done.' (@(TUser 'p1') + (TRun 'pytest tests/a.py' $long 'p1') + @($pu))) },
    @{ Name = 'direct run second try passes';        Block = $false; In = (CcPayload 'r9' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long)) 'Stop' $true) },
    @{ Name = 'direct run with no register passes';  Block = $false; NoRegister = $true; In = (CcPayload 'ra' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long))) },
    @{ Name = 'subagent direct run blocks';          Block = $true;  Match = 'Hand in your report again'; In = (CcPayload 'rb' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long)) 'SubagentStop') },
    @{ Name = 'handback direct run denies';          Block = $true;  Deny = $true; Match = 'Hand in your report again'; In = (CcPayload 'rc-1' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long)) 'PreToolUse') },
    @{ Name = 'its second handback passes';          Block = $false; In = (CcPayload 'rc-2' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long)) 'PreToolUse') },
    @{ Name = 'the stop after it passes';            Block = $false; In = (CcPayload 'rc-3' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long)) 'SubagentStop') },
    @{ Name = 'a resumed run with no new test passes'; Block = $false; In = (CcPayload 'rc-4' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long) + @(TUser 'p3')) 'PreToolUse') },
    @{ Name = 'a resumed run with a new test denies'; Block = $true; Deny = $true; In = (CcPayload 'rc-5' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long) + @(TUser 'p3') + (TRun 'pytest tests/b.py' $long 'p3')) 'PreToolUse') },
    @{ Name = 'the prompt id changes while a subagent runs'; Block = $true; Deny = $true; In = (CcPayload 'ru' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long) + (TTool 'p3' 'Read' @{ file_path = 'a' } 'x')) 'PreToolUse') },
    @{ Name = 'a newer, shorter run is named';       Block = $true;  Match = 'took 75 s'; In = (CcPayload 'rv' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' '3 passed in 99.00s') + (TRun 'pytest tests/b.py' $long)) 'SubagentStop') },
    @{ Name = 'an offer after a when clause blocks'; Block = $true;  In = (CcPayload 'qg' 'When CI is green should I merge it?' @($pu)) },
    @{ Name = 'an offer after how in the sentence blocks'; Block = $true; In = (CcPayload 'qh' 'The PR that fixes how X parses is green - shall I merge it?' @($pu)) },
    @{ Name = 'what do you want me to is no offer';  Block = $false; In = (CcPayload 'qi' 'What do you want me to do?' @($pu)) },
    @{ Name = 'a very long last line is quick';      Block = $false; Quick = 3000; In = (CcPayload 'qj' ('path/a b ' * 6000) @($pu)) },
    @{ Name = 'a stop blocks first';                 Block = $true;  In = (CcPayload 'rd-1' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long)) 'SubagentStop') },
    @{ Name = 'the handback after it passes';        Block = $false; In = (CcPayload 'rd-2' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long)) 'PreToolUse') },
    @{ Name = 'an offer whose turn start is not read passes'; Block = $false; In = (CcPayload 'qa' $offer (@($pu) + (TTool 'p2' 'AskUserQuestion' @{ questions = @() } 'answered') + @($filler4) + @($pu))) },
    @{ Name = 'an earlier turn past 4 MB does not matter'; Block = $true; In = (CcPayload 'qb' $offer (@(TUser 'p1') + @($filler4) + @(TUser 'p1') + @($pu))) },
    @{ Name = 'what should I is no offer';           Block = $false; In = (CcPayload 'qc' 'Done. What should I do first?' @($pu)) },
    @{ Name = 'which one should I is no offer';      Block = $false; In = (CcPayload 'qd' 'Which one should I start with?' @($pu)) },
    @{ Name = 'what would you like to change blocks'; Block = $true; Match = 'AskUserQuestion'; In = (CcPayload 'qk' 'Two points are open. What would you like to change, or should this wait for the new session?' @($pu)) },
    @{ Name = 'an open question with a quoted name blocks'; Block = $true; Match = 'nothing is pending'; In = (CcPayload 'qp' 'What would you like to change in "Title"?' @($pu)) },
    @{ Name = 'what would you like me to change blocks'; Block = $true; In = (CcPayload 'ql' '**What would you like me to change?**' @($pu)) },
    @{ Name = 'an open question asked with the tool passes'; Block = $false; In = (CcPayload 'qm' 'What would you like to change?' (@($pu) + (TTool 'p2' 'AskUserQuestion' @{ questions = @() } 'answered'))) },
    @{ Name = 'a quoted open question passes';       Block = $false; In = (CcPayload 'qn' 'The page asks "What would you like to change?"' @($pu)) },
    @{ Name = 'an open question that is not the end passes'; Block = $false; In = (CcPayload 'qo' "What would you like to change?`n`nI changed the title, as you said." @($pu)) },
    @{ Name = 'a quoted question passes';            Block = $false; In = (CcPayload 'qe' 'The button asks "Would you like me to save?"' @($pu)) },
    @{ Name = 'an offer with yes or no blocks';      Block = $true;  In = (CcPayload 'qf' 'When it is green, shall I merge it? (yes/no)' @($pu)) },
    @{ Name = 'copilot offer passes';                Block = $false; In = (CopPayload 'cq' (Turn 'Shall I merge it?')) },
    @{ Name = 'a sidechain run in the main file passes'; Block = $false; In = (CcPayload 're' 'Done.' (@($pu) + @((TRun 'pytest tests/a.py' $long) | ForEach-Object { $_ -replace '^\{', '{"isSidechain":true,' }))) },
    @{ Name = 'a run in the PowerShell tool blocks'; Block = $true;  Match = 'took 75 s'; In = (CcPayload 'rf' 'Done.' (@($pu) + (TRun '& .venv\Scripts\python.exe -X utf8 -m pytest tests' $long 'p2' 700 'PowerShell'))) },
    @{ Name = 'an old log in a short call passes';   Block = $false; In = (CcPayload 'rg' 'Done.' (@($pu) + (TRun 'pytest --collect-only -q; cat full.log' $long 'p2' 9))) },
    @{ Name = 'the time is no more than the call took'; Block = $true; Match = 'took 80 s'; In = (CcPayload 'rh' 'Done.' (@($pu) + (TRun 'pytest a.py | tee o.log; tail -1 o.log' "$long`n$long" 'p2' 80))) },
    @{ Name = 'unittest time is read';               Block = $true;  Match = 'took 75 s'; In = (CcPayload 'ri' 'Done.' (@($pu) + (TRun 'python -m unittest' "Ran 40 tests in 75.3s`n`nOK"))) },
    @{ Name = 'vitest time is read';                 Block = $true;  Match = 'took 75 s'; In = (CcPayload 'rj' 'Done.' (@($pu) + (TRun 'pnpm vitest run' '   Duration  75.31s (transform 1s)'))) },
    @{ Name = 'jest time is read';                   Block = $true;  Match = 'took 75 s'; In = (CcPayload 'rk' 'Done.' (@($pu) + (TRun 'npm test' 'Time:        75.31 s, estimated 80 s'))) },
    @{ Name = 'cargo time is read';                  Block = $true;  Match = 'took 75 s'; In = (CcPayload 'rl' 'Done.' (@($pu) + (TRun 'cargo test' 'test result: ok. 4 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 75.31s'))) },
    @{ Name = 'go time is read';                     Block = $true;  Match = 'took 75 s'; In = (CcPayload 'rm' 'Done.' (@($pu) + (TRun 'go test ./...' "ok  `texample.com/a`t75.312s"))) },
    @{ Name = 'dotnet minutes alone are read';       Block = $true;  Match = 'took 120 s'; In = (CcPayload 'rn' 'Done.' (@($pu) + (TRun 'dotnet test A.sln' 'Passed: 9, Total: 9, Duration: 2 m - A.dll'))) },
    @{ Name = 'dotnet milliseconds are not minutes'; Block = $false; In = (CcPayload 'ro' 'Done.' (@($pu) + (TRun 'dotnet test A.sln' 'Passed: 9, Total: 9, Duration: 120 ms - A.dll'))) },
    @{ Name = 'a quoted runner path blocks';         Block = $true;  In = (CcPayload 'rp' 'Done.' (@($pu) + (TRun '"C:/p/.venv/Scripts/python.exe" -m pytest a.py' $long))) },
    @{ Name = 'long odd input is quick';             Block = $false; Quick = 6000; In = (CcPayload 'rq' 'Done.' (@($pu) + (TRun ('uv run ' + ('--flag ' * 40) + ("`n" * 5000) + ('f(' * 5000) + ' pytest-x') ($long + ("`n" * 50000))))) },
    @{ Name = 'subagent far time keeps its check';   Block = $true;  NoMatch = 'start now'; In = (SubPayload "WAITING: full suite at 18:00; idle by choice: nothing listed") }
)

$passed = 0
# The contract group: these cases again, each through a fresh powershell process reading stdin. The hand-back and
# far-time cases write a once-marker, so their process run gets ids of its own (t<run>p...): the in-process run's
# marker would otherwise turn the second answer into a pass.
$contract = @('offer in text blocks', 'bare WAITING line blocks', 'non-ASCII bare line blocks', 'malformed JSON passes', 'subagent bare line blocks',
    'handback bare line denies', 'idle on a far time blocks', 'copilot bare line blocks', 'copilot subagent bare line blocks')
$runs = @($cases | ForEach-Object { $_ }) + @($cases | Where-Object { $contract -contains $_.Name } | ForEach-Object {
    $x = $_.Clone(); $x.Name = '[process] ' + $x.Name; $x.Process = $true; $x.In = $x.In.Replace("t$run", "t${run}p"); $x })
$total = $runs.Count
foreach ($c in $runs) {
    if ($c.Now) { $env:WAITING_CHECK_NOW = $c.Now } else { $env:WAITING_CHECK_NOW = '14:00' }
    $RegisterFile = Join-Path $cop $(if ($c.NoRegister) { 'none.ps1' } else { 'run_register.ps1' })
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $r = if ($c.Process) { Invoke-Check $c.In } else { Invoke-CheckInProcess $c.In }
    $denied = $r.Out -match '"permissionDecision"\s*:\s*"deny"'
    $blocked = ($r.Out -match '"decision"\s*:\s*"block"') -or $denied
    if ($r.Code -ne 0) { Write-Output "FAIL [$($c.Name)] exit code $($r.Code), expected 0"; continue }
    # A hand-back is answered in PreToolUse's form; a Stop-shaped block there would be ignored by Claude Code.
    if ($c.Block -and [bool]$c.Deny -ne $denied) { Write-Output "FAIL [$($c.Name)] deny form=$denied, expected $([bool]$c.Deny): $($r.Out)"; continue }
    if ($c.Quick -and $clock.ElapsedMilliseconds -gt $c.Quick) { Write-Output "FAIL [$($c.Name)] took $($clock.ElapsedMilliseconds) ms, limit $($c.Quick)"; continue }
    if ($c.Match -and $r.Out -notmatch $c.Match) { Write-Output "FAIL [$($c.Name)] output lacks '$($c.Match)': $($r.Out)"; continue }
    if ($c.NoMatch -and $r.Out -match $c.NoMatch) { Write-Output "FAIL [$($c.Name)] output has '$($c.NoMatch)': $($r.Out)"; continue }
    if ($blocked -eq $c.Block) { $passed++; Write-Output "PASS [$($c.Name)]" }
    else { Write-Output "FAIL [$($c.Name)] blocked=$blocked, expected $($c.Block); output: $($r.Out)" }
}
Get-ChildItem -LiteralPath (Join-Path ([System.IO.Path]::GetTempPath()) 'waiting_check') -Filter "t$run*" -ErrorAction SilentlyContinue |
    Remove-Item -Force -ErrorAction SilentlyContinue
if (@($runs | Where-Object { $_.Process }).Count -ne $contract.Count) { Write-Output "FAIL [setup] a contract case name matches no case"; $total++ }
# The script finds the register beside itself: the real file name, through a copy run as the hook runs it.
$total++
Copy-Item -LiteralPath $script -Destination (Join-Path $cop 'waiting_check.ps1'); $script = Join-Path $cop 'waiting_check.ps1'
$r = Invoke-Check (CcPayload 'rz' 'Done.' (@($pu) + (TRun 'pytest tests/a.py' $long)))
if ((Split-Path $defaultRegister -Leaf) -eq 'run_register.ps1' -and $r.Out -match 'outside the run register') { $passed++; Write-Output 'PASS [[process] register found beside the script]' }
else { Write-Output "FAIL [[process] register found beside the script] $defaultRegister; output: $($r.Out)" }
Remove-Item -Recurse -Force -LiteralPath $cop -ErrorAction SilentlyContinue
Write-Output "$passed/$total passed"
if ($passed -ne $total) { exit 1 }
exit 0
