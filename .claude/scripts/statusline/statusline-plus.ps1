# Claude Code status line, rich form (0.254.0): two lines about the session, then the context lines of statusline.ps1.
#
#   Line 1: model, effort, fast mode | agent | folder | branch, ahead/behind, changed and untracked files | worktree |
#           pull request | session name
#   Line 2: session time (API share) | estimated cost | lines added and removed | 5-hour and 7-day usage with reset
#           times | spend limit | prompt cache | over 200k tokens
#   Then:   statusline.ps1 beside this file, run in this process, so PowerShell starts once.
#
# Adapted from the maintainer's own status line (TODO_ARCHIVE.md S2026-12-14-2). Fields as Claude Code's status line docs name
# them; any field that is absent is skipped, so an older Claude Code shows less, never an error.
#
# It also saves the account's usage for the coordinator (coordinate step 8, S2026-12-14-1): when the input carries
# rate_limits, it writes five_hour and seven_day (used_percentage, resets_at) and the time read to
# %LOCALAPPDATA%\claude-usage\usage.json (CLAUDE_USAGE_FILE overrides the path, for the tests), through a temporary file
# and a rename, so a reader never sees half a file. Usage is per account, so any session on this PC can write it.
#
# PowerShell only (Windows PowerShell 5.1 and pwsh 7): statusline.sh has no rich twin. Always exits 0: a status line
# must never disturb the session. ASCII only (Windows PowerShell 5.1 reads a BOM-less script as the ANSI code page).

$ErrorActionPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$raw = $null
try { $raw = [Console]::In.ReadToEnd() } catch { }
if (-not $raw -or -not $raw.Trim()) { exit 0 }
if (-not $raw.TrimStart().StartsWith('{')) { exit 0 }
$j = $null
try { $j = $raw | ConvertFrom-Json -ErrorAction Stop } catch { exit 0 }
if ($null -eq $j) { exit 0 }

$esc = [char]27
$R = "$esc[0m"; $dim = "$esc[2m"; $cyan = "$esc[36m"; $yel = "$esc[33m"; $grn = "$esc[32m"; $red = "$esc[31m"; $mag = "$esc[35m"
$inv = [System.Globalization.CultureInfo]::InvariantCulture
$sep = " $dim|$R "

function Get-Number($v) {
    if ($v -is [double] -or $v -is [int] -or $v -is [long] -or $v -is [decimal]) { return [double]$v }
    return $null
}
function Get-PctColor([double]$p) { if ($p -ge 90) { return $red } elseif ($p -ge 70) { return $yel } else { return $grn } }
function Format-Duration([double]$ms) {
    $s = [int64][Math]::Floor($ms / 1000)
    if ($s -ge 3600) { return ('{0}h{1:00}m' -f [int64][Math]::Floor($s / 3600), [int64][Math]::Floor(($s % 3600) / 60)) }
    if ($s -ge 60) { return ('{0}m' -f [int64][Math]::Floor($s / 60)) }
    return ('{0}s' -f $s)
}
# Epoch seconds -> local time, with the weekday when it is not today.
function Format-ResetAt($epoch) {
    $e = Get-Number $epoch
    if ($null -eq $e) { return '' }
    $t = [DateTimeOffset]::FromUnixTimeSeconds([int64]$e).LocalDateTime
    if ($t.Date -ne (Get-Date).Date) { return $t.ToString('ddd HH:mm', $inv) }
    return $t.ToString('HH:mm', $inv)
}

# ---- Line 1: model, folder, git ---------------------------------------------------------------------------------
$l1 = @()
if ($j.model.display_name) {
    $s = "$cyan$($j.model.display_name)$R"
    if ($j.effort.level) { $s += " $dim$($j.effort.level)$R" }
    if ($j.fast_mode -eq $true) { $s += " ${yel}fast$R" }
    $l1 += $s
}
if ($j.agent.name) { $l1 += "${mag}agent:$($j.agent.name)$R" }
$dir = $j.workspace.current_dir
if (-not $dir) { $dir = $j.cwd }
if ($dir) {
    $l1 += (Split-Path -Leaf $dir)
    # One git call. --no-optional-locks: a status line cut off mid-call leaves no stale index.lock.
    $st = git --no-optional-locks -C $dir status --porcelain=v2 --branch 2>$null
    if ($st) {
        $br = $null; $ab = $null; $chg = 0; $unt = 0
        foreach ($line in @($st)) {
            if ($line.StartsWith('# branch.head ')) { $br = $line.Substring(14) }
            elseif ($line.StartsWith('# branch.ab ')) { $ab = $line.Substring(12) }
            elseif ($line.StartsWith('? ')) { $unt++ }
            elseif (-not $line.StartsWith('#')) { $chg++ }
        }
        if ($br) {
            $s = "$yel$br$R"
            if ($ab -match '^\+(\d+) -(\d+)$') {
                if ([int]$Matches[1] -gt 0) { $s += " ${grn}^$($Matches[1])$R" }
                if ([int]$Matches[2] -gt 0) { $s += " ${red}v$($Matches[2])$R" }
            }
            if ($chg -gt 0) { $s += " ${yel}*$chg$R" }
            if ($unt -gt 0) { $s += " ${dim}?$unt$R" }
            $l1 += $s
        }
    }
}
if ($j.workspace.git_worktree) { $l1 += "${mag}wt:$($j.workspace.git_worktree)$R" }
if ($j.pr.number) {
    $s = "PR #$($j.pr.number)"
    if ($j.pr.review_state) { $s += " $($j.pr.review_state)" }
    $l1 += "$cyan$s$R"
}
if ($j.session_name) { $l1 += "$dim$($j.session_name)$R" }
if ($l1.Count -gt 0) { [Console]::Out.WriteLine($l1 -join $sep) }

# ---- Line 2: time, cost, lines, usage limits, cache --------------------------------------------------------------
$l2 = @()
$c = $j.cost
$dms = Get-Number $c.total_duration_ms
if ($null -ne $dms -and $dms -gt 0) {
    $s = 'time ' + (Format-Duration $dms)
    $api = Get-Number $c.total_api_duration_ms
    if ($null -ne $api -and $api -gt 0) { $s += " $dim(api " + (Format-Duration $api) + ")$R" }
    $l2 += $s
}
$usd = Get-Number $c.total_cost_usd
if ($null -ne $usd) { $l2 += ('$' + $usd.ToString('0.00', $inv) + " ${dim}est$R") }
$add = Get-Number $c.total_lines_added; $rem = Get-Number $c.total_lines_removed
if (($null -ne $add -and $add -gt 0) -or ($null -ne $rem -and $rem -gt 0)) {
    if ($null -eq $add) { $add = 0 }; if ($null -eq $rem) { $rem = 0 }
    $l2 += "$grn+$([int64]$add)$R $red-$([int64]$rem)$R"
}
$rl = $j.rate_limits
$usage = [ordered]@{}
foreach ($w in @(@('five_hour', '5h'), @('seven_day', '7d'))) {
    $win = $rl.($w[0])
    $p = Get-Number $win.used_percentage
    if ($null -ne $p) {
        $s = "$($w[1]) " + (Get-PctColor $p) + [int][Math]::Round($p) + "%$R"
        $rt = Format-ResetAt $win.resets_at
        if ($rt) { $s += " ${dim}resets $rt$R" }
        $l2 += $s
        $usage[$w[0]] = [ordered]@{ used_percentage = $p; resets_at = (Get-Number $win.resets_at) }
    }
}
$sp = $rl.spend_limit
$spp = Get-Number $sp.used_percentage
if ($null -ne $spp) {
    $s = 'spend ' + (Get-PctColor $spp) + [int][Math]::Round($spp) + "%$R"
    $u = Get-Number $sp.used_usd; $lim = Get-Number $sp.limit_usd
    if ($null -ne $u -and $null -ne $lim) { $s += " $dim(" + '$' + $u.ToString('0', $inv) + ' of $' + $lim.ToString('0', $inv) + ")$R" }
    $l2 += $s
}
$pc = $j.prompt_cache
if ($pc) {
    $s = 'cache '
    if ($pc.warm -eq $true) { $s += "${grn}warm$R" } else { $s += "${dim}cold$R" }
    $h = Get-Number $pc.hit_ratio
    if ($null -ne $h) { $s += ' ' + [int][Math]::Round($h * 100) + '% hit' }
    $exp = Format-ResetAt $pc.expires_at
    if ($pc.warm -eq $true -and $exp) { $s += " ${dim}until $exp$R" }
    $l2 += $s
}
if ($j.exceeds_200k_tokens -eq $true) { $l2 += "${yel}>200k$R" }
if ($l2.Count -gt 0) { [Console]::Out.WriteLine($l2 -join $sep) }

# ---- The usage file, for the coordinator ---------------------------------------------------------------------------
if ($usage.Count -gt 0) {
    try {
        $file = $env:CLAUDE_USAGE_FILE
        if (-not $file) { $file = Join-Path $env:LOCALAPPDATA 'claude-usage\usage.json' }
        $folder = Split-Path -Parent $file
        if (-not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop }
        $usage['read_at'] = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $tmp = $file + '.' + $PID + '.tmp'
        [System.IO.File]::WriteAllText($tmp, ($usage | ConvertTo-Json -Depth 4 -Compress))
        Move-Item -LiteralPath $tmp -Destination $file -Force -ErrorAction Stop
    } catch {
        if ($tmp) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
    }
}

# ---- The context lines, in this process ----------------------------------------------------------------------------
$inner = Join-Path $PSScriptRoot 'statusline.ps1'
if (Test-Path -LiteralPath $inner) {
    [Console]::SetIn((New-Object System.IO.StringReader($raw)))
    & $inner
}
exit 0
