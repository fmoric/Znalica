# Tests for statusline-plus.ps1 (the rich status line, PowerShell only). Run from anywhere:
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/statusline/tests/test_statusline_plus.ps1
# Each case pipes a JSON sample to the script in a fresh PowerShell and compares what it prints, colour codes removed,
# and checks the usage file it writes (CLAUDE_USAGE_FILE points it into a temporary folder; the real one is never
# touched). Prints one line per case and an `N/N passed` total. Exits 1 on any failure. ASCII only (see statusline.ps1).

$dir = Split-Path $PSScriptRoot -Parent
$plus = Join-Path $dir 'statusline-plus.ps1'
foreach ($f in $plus, (Join-Path $dir 'statusline.ps1')) { if (-not (Test-Path $f)) { Write-Output "FAIL [setup] not found: $f"; exit 1 } }
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)

$exe = (Get-Process -Id $PID).Path   # the same PowerShell that runs this test: 5.1 or 7
$work = Join-Path ([System.IO.Path]::GetTempPath()) ('slp-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
$plain = Join-Path $work 'plain'          # not a git folder: no branch part
$repo = Join-Path $work 'repo'            # a git folder with one changed and two untracked files
$null = New-Item -ItemType Directory -Path $plain, $repo
$gitOk = $false
if (Get-Command git -ErrorAction SilentlyContinue) {
    git -C $repo init -q -b work 2>$null; git -C $repo -c user.name=t -c user.email=t@t commit -q --allow-empty -m init 2>$null
    Set-Content -LiteralPath (Join-Path $repo 'a.txt') -Value 'a'; Set-Content -LiteralPath (Join-Path $repo 'b.txt') -Value 'b'
    git -C $repo add a.txt 2>$null
    Set-Content -LiteralPath (Join-Path $repo 'c.txt') -Value 'c'
    $gitOk = $LASTEXITCODE -eq 0
}

function Esc([string]$p) { return $p.Replace('\', '\\') }
$results = @()
function Check([string]$name, [bool]$ok, [string]$detail) {
    if ($ok) { Write-Output "PASS $name" } else { Write-Output "FAIL $name :: $detail" }
    $script:results += $ok
}
function Invoke-Plus([string]$sample, [string]$usageFile) {
    $in = Join-Path $work 'in.json'
    [System.IO.File]::WriteAllText($in, $sample)
    $env:CLAUDE_USAGE_FILE = $usageFile
    $out = Get-Content -LiteralPath $in -Raw | & $exe -NoProfile -ExecutionPolicy Bypass -File $plus
    $code = $LASTEXITCODE
    Remove-Item Env:\CLAUDE_USAGE_FILE -ErrorAction SilentlyContinue
    $lines = @($out | ForEach-Object { ($_ -replace "$([char]27)\[[0-9;]*m", '') })
    return @{ Lines = $lines; Code = $code }
}
$ctx = '"context_window":{"total_input_tokens":164000,"context_window_size":1000000,"used_percentage":41}'

# 1. Full sample, outside git: line 1, line 2 with usage and reset times, then the two context lines.
$u1 = Join-Path $work 'u1\usage.json'
$r = Invoke-Plus ('{"model":{"display_name":"Opus"},"effort":{"level":"high"},"workspace":{"current_dir":"' + (Esc $plain) + '"},' +
    '"cost":{"total_duration_ms":3720000,"total_api_duration_ms":61000,"total_cost_usd":1.5,"total_lines_added":10,"total_lines_removed":2},' +
    '"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":1797330000},"seven_day":{"used_percentage":97.6,"resets_at":1797500000}},' + $ctx + '}') $u1
Check 'line 1: model, effort, folder' ($r.Lines[0] -eq 'Opus high | plain') "got: $($r.Lines[0])"
Check 'line 2: time, cost, lines, 5h and 7d with resets' ($r.Lines[1] -match '^time 1h02m \(api 1m\) \| \$1\.50 est \| \+10 -2 \| 5h 42% resets [A-Za-z0-9: ]+ \| 7d 98% resets [A-Za-z0-9: ]+$') "got: $($r.Lines[1])"
Check 'then the context lines of statusline.ps1' ($r.Lines.Count -eq 4 -and $r.Lines[2] -like '*41% of auto-compact window (164k of ~400k)' -and $r.Lines[3] -like '*16% of full window (164k of 1M)') "got $($r.Lines.Count) lines"
Check 'exit 0' ($r.Code -eq 0) "exit $($r.Code)"
$saved = $null; try { $saved = Get-Content -LiteralPath $u1 -Raw | ConvertFrom-Json } catch { }
Check 'usage file: both windows, resets and a read time' ($saved -and $saved.seven_day.used_percentage -eq 97.6 -and $saved.seven_day.resets_at -eq 1797500000 -and $saved.five_hour.used_percentage -eq 42 -and [double]$saved.read_at -gt 1700000000) "got: $(Get-Content -LiteralPath $u1 -Raw -ErrorAction SilentlyContinue)"
Check 'usage file: no temporary file left behind' (@(Get-ChildItem -LiteralPath (Split-Path $u1) -Filter '*.tmp').Count -eq 0) 'a .tmp file remained'

# 2. Git folder: branch, changed and untracked counts (the "?" must survive: "$dim?" would be one variable name).
if ($gitOk) {
    $r = Invoke-Plus ('{"workspace":{"current_dir":"' + (Esc $repo) + '"},' + $ctx + '}') (Join-Path $work 'u2\usage.json')
    Check 'git: branch, 1 changed, 2 untracked' ($r.Lines[0] -eq 'repo | work *1 ?2') "got: $($r.Lines[0])"
} else { Write-Output 'NOT RUN git: branch, 1 changed, 2 untracked :: no git here' }

# 3. Optional parts: PR, worktree, agent, fast mode, spend, cache, >200k.
$r = Invoke-Plus ('{"model":{"display_name":"M"},"fast_mode":true,"agent":{"name":"dev"},"workspace":{"current_dir":"' + (Esc $plain) + '","git_worktree":"wt1"},' +
    '"pr":{"number":7,"review_state":"approved"},"session_name":"s1","exceeds_200k_tokens":true,' +
    '"rate_limits":{"spend_limit":{"used_percentage":50,"used_usd":10,"limit_usd":20}},"prompt_cache":{"warm":false,"hit_ratio":0.8},' + $ctx + '}') (Join-Path $work 'u3\usage.json')
Check 'optional parts on line 1' ($r.Lines[0] -eq 'M fast | agent:dev | plain | wt:wt1 | PR #7 approved | s1') "got: $($r.Lines[0])"
Check 'optional parts on line 2' ($r.Lines[1] -eq 'spend 50% ($10 of $20) | cache cold 80% hit | >200k') "got: $($r.Lines[1])"
Check 'no 5h/7d in the input: no usage file' (-not (Test-Path -LiteralPath (Join-Path $work 'u3\usage.json'))) 'a usage file was written'

# 4. Only the context: no line 1 or 2, the context lines unchanged.
$r = Invoke-Plus ('{' + $ctx + '}') (Join-Path $work 'u4\usage.json')
Check 'context only: two lines' ($r.Lines.Count -eq 2 -and $r.Lines[0] -like '*auto-compact*') "got: $($r.Lines -join ' / ')"

# 5. A usage file it cannot write never breaks the line.
$blocker = Join-Path $work 'blocked'
Set-Content -LiteralPath $blocker -Value 'a file, so no folder can be made here'
$r = Invoke-Plus ('{"rate_limits":{"seven_day":{"used_percentage":12}},' + $ctx + '}') (Join-Path $blocker 'usage.json')
Check 'unwritable usage file: line still printed, exit 0' ($r.Code -eq 0 -and $r.Lines[0] -eq '7d 12%' -and $r.Lines.Count -eq 3) "exit $($r.Code), got: $($r.Lines -join ' / ')"

# 6. Garbage and empty input print nothing.
foreach ($g in @('not json', '', '[1,2]')) {
    $r = Invoke-Plus $g (Join-Path $work 'u6\usage.json')
    Check "input '$g' prints nothing, exit 0" ($r.Code -eq 0 -and (@($r.Lines | Where-Object { $_ }).Count -eq 0)) "exit $($r.Code), got: $($r.Lines -join ' / ')"
}

Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
$pass = @($results | Where-Object { $_ }).Count
Write-Output "$pass/$($results.Count) passed ($($PSVersionTable.PSVersion))"
if ($pass -ne $results.Count) { exit 1 }
exit 0
