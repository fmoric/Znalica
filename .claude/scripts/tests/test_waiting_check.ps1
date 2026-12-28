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
    @{ Name = 'subagent far time keeps its check';   Block = $true;  NoMatch = 'start now'; In = (SubPayload "WAITING: full suite at 18:00; idle by choice: nothing listed") }
)

$passed = 0
# The contract group: these cases again, each through a fresh powershell process reading stdin. The hand-back and
# far-time cases write a once-marker, so their process run gets ids of its own (t<run>p...): the in-process run's
# marker would otherwise turn the second answer into a pass.
$contract = @('bare WAITING line blocks', 'non-ASCII bare line blocks', 'malformed JSON passes', 'subagent bare line blocks',
    'handback bare line denies', 'idle on a far time blocks', 'copilot bare line blocks', 'copilot subagent bare line blocks')
$runs = @($cases | ForEach-Object { $_ }) + @($cases | Where-Object { $contract -contains $_.Name } | ForEach-Object {
    $x = $_.Clone(); $x.Name = '[process] ' + $x.Name; $x.Process = $true; $x.In = $x.In.Replace("t$run", "t${run}p"); $x })
$total = $runs.Count
foreach ($c in $runs) {
    if ($c.Now) { $env:WAITING_CHECK_NOW = $c.Now } else { $env:WAITING_CHECK_NOW = '14:00' }
    $r = if ($c.Process) { Invoke-Check $c.In } else { Invoke-CheckInProcess $c.In }
    $denied = $r.Out -match '"permissionDecision"\s*:\s*"deny"'
    $blocked = ($r.Out -match '"decision"\s*:\s*"block"') -or $denied
    if ($r.Code -ne 0) { Write-Output "FAIL [$($c.Name)] exit code $($r.Code), expected 0"; continue }
    # A hand-back is answered in PreToolUse's form; a Stop-shaped block there would be ignored by Claude Code.
    if ($c.Block -and [bool]$c.Deny -ne $denied) { Write-Output "FAIL [$($c.Name)] deny form=$denied, expected $([bool]$c.Deny): $($r.Out)"; continue }
    if ($c.Match -and $r.Out -notmatch $c.Match) { Write-Output "FAIL [$($c.Name)] output lacks '$($c.Match)': $($r.Out)"; continue }
    if ($c.NoMatch -and $r.Out -match $c.NoMatch) { Write-Output "FAIL [$($c.Name)] output has '$($c.NoMatch)': $($r.Out)"; continue }
    if ($blocked -eq $c.Block) { $passed++; Write-Output "PASS [$($c.Name)]" }
    else { Write-Output "FAIL [$($c.Name)] blocked=$blocked, expected $($c.Block); output: $($r.Out)" }
}
Get-ChildItem -LiteralPath (Join-Path ([System.IO.Path]::GetTempPath()) 'waiting_check') -Filter "t$run*" -ErrorAction SilentlyContinue |
    Remove-Item -Force -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force -LiteralPath $cop -ErrorAction SilentlyContinue
if (@($runs | Where-Object { $_.Process }).Count -ne $contract.Count) { Write-Output "FAIL [setup] a contract case name matches no case"; $total++ }
Write-Output "$passed/$total passed"
if ($passed -ne $total) { exit 1 }
exit 0
