# Guard dispatcher (0.269.0) - one PowerShell start for every shell-command guard this project has, on Claude Code.
#
# Before 0.269.0 each guard had its own PreToolUse entry, so one shell command started one PowerShell per guard: three
# guards cost 6.8 s of processor time per command on PowerShell 7, against 2.8 s for one start (2026-12-14, 20 logical
# cores, TODO.md S2026-12-03-11). Every guard's delivery now writes this same entry, and it runs each guard that is
# installed beside it in .claude/scripts/, in this order: search, worktree, full-suite, shell-write, git (the git guard
# may start Python, so it goes last). The shell-write guard has no entry of its own on either tool: it only ever ran
# here.
#
# Each guard runs in a scope of its own: its script is dot-sourced inside a script block (so it defines its functions
# and skips its own hook main part) and its judging function is called with the payload. A guard that fails to load
# gives no answer and one stderr line, as its own entry's `; exit 0` did before. A guard that fails while judging answers
# the way its own hook main part did (its Get-GuardCrashAnswer, or the git launcher's own fallback).
#
# The answers combine as deny > ask > no answer. The first answer at the winning level is written, with the reasons of
# the other answers at that level appended to its permissionDecisionReason. A single answer is written byte for byte.
#
# Claude Code only: the entry's gate keeps it off Copilot CLI, which keeps one .github/hooks file per guard.
# It ALWAYS exits 0: a hook that fails is a refused tool call on Copilot, and Claude Code shows the error each time.
# Keep this file ASCII: Windows PowerShell 5.1 reads a BOM-less script as the ANSI code page.

# The one table of guards. Judge runs where the guard's script is loaded already: Invoke-GuardDispatch loads it for each
# command, guard_server.ps1 (option guard_server, 0.344.0) once per session.
$gdGuards = @(
    @{ File = 'search_guard.ps1'; Name = 'search guard'; Judge = {
            param($gdText, $gdBytes)
            try { Invoke-SearchGuard $gdText } catch { $m = $_.Exception.Message; try { Get-GuardCrashAnswer $gdText $m } catch { '' } }
        } },
    @{ File = 'worktree_guard.ps1'; Name = 'worktree guard'; Judge = {
            param($gdText, $gdBytes)
            try { Invoke-WorktreeGuard $gdText } catch { $m = $_.Exception.Message; try { Get-GuardCrashAnswer $gdText $m } catch { '' } }
        } },
    @{ File = 'full_suite_guard.ps1'; Name = 'full-suite guard'; Judge = {
            param($gdText, $gdBytes)
            Invoke-FullSuiteGuard $gdText
        } },
    @{ File = 'shell_write_guard.ps1'; Name = 'shell-write guard'; Judge = {
            param($gdText, $gdBytes)
            try { Invoke-ShellWriteGuard $gdText } catch { $m = $_.Exception.Message; try { Get-GuardCrashAnswer $gdText $m } catch { '' } }
        } },
    @{ File = 'git_scope_guard.ps1'; Name = 'git guard'; Judge = {
            param($gdText, $gdBytes)
            $b = Invoke-GitScopeGuard $gdBytes
            if ($b) { [System.Text.Encoding]::UTF8.GetString($b) } else { '' }
        } }
)

function Get-GdDecision([string]$Answer) {
    # -> @(rank, parsed object or $null): deny 2, ask 1, anything else 0
    try { $o = $Answer | ConvertFrom-Json -ErrorAction Stop } catch { return @(0, $null) }
    $d = $null
    if ($o.PSObject.Properties['hookSpecificOutput'] -and $o.hookSpecificOutput) { $d = $o.hookSpecificOutput.permissionDecision }
    elseif ($o.PSObject.Properties['permissionDecision']) { $d = $o.permissionDecision }
    switch ("$d") { 'deny' { return @(2, $o) } 'ask' { return @(1, $o) } default { return @(0, $o) } }
}

function Get-GdReason($o) {
    if ($o.PSObject.Properties['hookSpecificOutput'] -and $o.hookSpecificOutput) { return [string]$o.hookSpecificOutput.permissionDecisionReason }
    return [string]$o.permissionDecisionReason
}

function Join-GdAnswers([object[]]$Answers) {
    # $Answers: the non-empty answer strings, in guard order -> the one answer to write, or ''
    $rated = @(foreach ($a in $Answers) { $r = Get-GdDecision $a; ,@($r[0], $r[1], $a) })
    if ($rated.Count -eq 0) { return '' }
    $top = ($rated | ForEach-Object { $_[0] } | Measure-Object -Maximum).Maximum
    $winners = @($rated | Where-Object { $_[0] -eq $top })
    if ($top -eq 0 -or $winners.Count -eq 1) { return [string]$winners[0][2] }
    # Joining the reasons must never cost the decision: on any failure, write the first winner as it came.
    try {
        $first = $winners[0][1]
        $extra = @($winners | Select-Object -Skip 1 | ForEach-Object { Get-GdReason $_[1] } | Where-Object { $_ })
        $reason = ((@(Get-GdReason $first) + $extra) | Where-Object { $_ }) -join ' | '
        $holder = if ($first.PSObject.Properties['hookSpecificOutput'] -and $first.hookSpecificOutput) { $first.hookSpecificOutput } else { $first }
        if ($holder.PSObject.Properties['permissionDecisionReason']) { $holder.permissionDecisionReason = $reason }
        else { $holder | Add-Member -NotePropertyName permissionDecisionReason -NotePropertyValue $reason -ErrorAction Stop }
        $joined = $first | ConvertTo-Json -Compress -Depth 8
        if ($joined) { return $joined }
    } catch { }
    return [string]$winners[0][2]
}

function Invoke-GuardDispatch([byte[]]$Payload, [string]$Dir) {
    $text = [System.Text.Encoding]::UTF8.GetString($Payload).TrimStart([char]0xFEFF)
    $answers = New-Object System.Collections.ArrayList
    foreach ($g in $gdGuards) {
        $path = Join-Path $Dir $g.File
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }   # not installed in this project
        try {
            $a = & { param($gdPath, $gdJudge, $gdText, $gdBytes) . $gdPath; . $gdJudge $gdText $gdBytes } $path $g.Judge $text $Payload
            $a = (@($a) | Where-Object { $_ -is [string] -and $_ }) -join ''
            if ($a) { [void]$answers.Add($a) }
        } catch {
            try { [Console]::Error.WriteLine("guard dispatch: the $($g.Name) did not run: $($_.Exception.Message)") } catch { }
        }
    }
    return (Join-GdAnswers $answers.ToArray())
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        $gdBuffer = New-Object System.IO.MemoryStream
        [Console]::OpenStandardInput().CopyTo($gdBuffer)
        $gdAnswer = Invoke-GuardDispatch $gdBuffer.ToArray() $PSScriptRoot
        if ($gdAnswer) {
            $gdOut = [System.Text.Encoding]::UTF8.GetBytes($gdAnswer)
            $gdStdout = [Console]::OpenStandardOutput()
            $gdStdout.Write($gdOut, 0, $gdOut.Length)
            $gdStdout.Flush()
        }
    } catch {
        try { [Console]::Error.WriteLine("guard dispatch: $($_.Exception.Message)") } catch { }
    }
    exit 0
}
