# Tests for statusline.ps1, and for statusline.sh through Git Bash where Git Bash is found. Run from anywhere:
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/statusline/tests/test_statusline.ps1
# Each case pipes a fixed JSON sample to the script and compares what it prints, colour codes removed. Prints one line
# per case and an `N/N passed` total; a case it cannot run prints NOT RUN and is never counted as passed. Exits 1 on
# any failure. ASCII only (see statusline.ps1).

$dir = Split-Path $PSScriptRoot -Parent
$ps1 = Join-Path $dir 'statusline.ps1'
$sh = Join-Path $dir 'statusline.sh'
foreach ($f in $ps1, $sh) { if (-not (Test-Path $f)) { Write-Output "FAIL [setup] not found: $f"; exit 1 } }
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)   # no BOM in what is piped to the script

$B = [string][char]0x2588; $E = [string][char]0x2591
function Bar([int]$f) { return '[' + ($B * $f) + ($E * (10 - $f)) + ']' }

# Git's own bash, in Git's bin folder, never a bare `bash` (on Windows that can be the WSL launcher). git.exe is in
# Git\cmd, or one level deeper in Git\mingw64\bin or Git\ucrt64\bin (a shell started from Git Bash finds that one).
$bash = $null
$git = Get-Command git -ErrorAction SilentlyContinue
if ($git) {
    $up1 = Split-Path (Split-Path $git.Source)
    foreach ($root in $up1, (Split-Path $up1)) {
        $cand = Join-Path $root 'bin\bash.exe'
        if ($root -and (Test-Path $cand)) { $bash = $cand; break }
    }
}

$cases = @(
    @{ Name = 'both lines'; In = '{"context_window":{"total_input_tokens":164000,"context_window_size":1000000,"used_percentage":41}}'
       Out = @(((Bar 4) + ' 41% of auto-compact window (164k of ~400k)'), ((Bar 1) + ' 16% of full window (164k of 1M)')) },
    @{ Name = 'pretty-printed, current_usage first, rate_limits has its own used_percentage'
       In = "{`n  `"rate_limits`": {`"five_hour`": {`"used_percentage`": 77}},`n  `"context_window`": {`n    `"current_usage`": {`"input_tokens`": 5},`n    `"total_input_tokens`": 164000,`n    `"used_percentage`": 41,`n    `"context_window_size`": 1000000`n  }`n}"
       Out = @(((Bar 4) + ' 41% of auto-compact window (164k of ~400k)'), ((Bar 1) + ' 16% of full window (164k of 1M)')) },
    @{ Name = 'a nested object inside current_usage, and an earlier nested context_window key'
       In = '{"workspace":{"context_window":{"used_percentage":5}},"context_window":{"current_usage":{"input_tokens":5,"cache_creation":{"x":1}},"total_input_tokens":20000,"context_window_size":200000,"used_percentage":8}}'
       Out = @(((Bar 0) + ' 8% of auto-compact window (20k)'), ((Bar 1) + ' 10% of full window (20k of 200k)')) },
    @{ Name = 'used_percentage null: full window only'; In = '{"context_window":{"total_input_tokens":50000,"context_window_size":200000,"used_percentage":null}}'
       Out = @(((Bar 2) + ' 25% of full window (50k of 200k)')) },
    @{ Name = 'before the first response (0 tokens): waiting line'; In = '{"context_window":{"total_input_tokens":0,"context_window_size":200000,"used_percentage":null,"current_usage":null}}'
       Out = @('context: waiting for the first response') },
    @{ Name = 'no context_window: waiting line'; In = '{"model":{"display_name":"x"}}'
       Out = @('context: waiting for the first response') },
    @{ Name = 'a number sent as a string is ignored'; In = '{"context_window":{"total_input_tokens":"164000","context_window_size":1000000}}'
       Out = @('context: waiting for the first response') },
    @{ Name = 'a 1.5M window and a red bar'; In = '{"context_window":{"total_input_tokens":1425000,"context_window_size":1500000,"used_percentage":95}}'
       Out = @(((Bar 9) + ' 95% of auto-compact window (1.4M of ~1.5M)'), ((Bar 9) + ' 95% of full window (1.4M of 1.5M)')); Red = $true },
    @{ Name = 'half-way values round up in both scripts (1.25M, 62.5 %)'; In = '{"context_window":{"total_input_tokens":1250000,"context_window_size":2000000,"used_percentage":62.5}}'
       Out = @(((Bar 6) + ' 63% of auto-compact window (1.3M of ~2M)'), ((Bar 6) + ' 63% of full window (1.3M of 2M)')) },
    @{ Name = 'garbage prints nothing'; In = 'not json'; Out = @() }
)

$results = @()
function Check([string]$name, [bool]$ok, [string]$detail) {
    if ($ok) { Write-Output "PASS $name" } else { Write-Output "FAIL $name :: $detail" }
    $script:results += $ok
}

function Invoke-Script([string]$which, [string]$sample) {
    $tmp = [System.IO.Path]::GetTempFileName()
    [System.IO.File]::WriteAllText($tmp, $sample, (New-Object System.Text.UTF8Encoding($false)))
    try {
        if ($which -eq 'ps1') {
            $out = Get-Content -LiteralPath $tmp -Raw | & powershell -NoProfile -ExecutionPolicy Bypass -File $ps1
        } else {
            # An LF copy: a project whose git turns line ends into CRLF on checkout would otherwise break sh.
            $lf = $tmp + '.sh'
            [System.IO.File]::WriteAllText($lf, ([System.IO.File]::ReadAllText($sh) -replace "`r", ''), (New-Object System.Text.UTF8Encoding($false)))
            try { $out = & $bash -c 'sh "$0" < "$1"' ($lf -replace '\\', '/') ($tmp -replace '\\', '/') }
            finally { Remove-Item -LiteralPath $lf -Force -ErrorAction SilentlyContinue }
        }
        return @{ Code = $LASTEXITCODE; Lines = @($out | Where-Object { $_ -ne $null -and $_ -ne '' }) }
    } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
}

$notRun = 0
foreach ($which in 'ps1', 'sh') {
    foreach ($c in $cases) {
        $label = "$which - $($c.Name)"
        if ($which -eq 'sh' -and -not $bash) { Write-Output "NOT RUN $label :: no Git Bash next to git"; $notRun++; continue }
        $r = Invoke-Script $which $c.In
        $plain = @($r.Lines | ForEach-Object { $_ -replace "$([char]27)\[[0-9;]*m", '' })
        $ok = ($r.Code -eq 0) -and ($plain.Count -eq $c.Out.Count)
        for ($i = 0; $ok -and $i -lt $plain.Count; $i++) { if ($plain[$i] -cne $c.Out[$i]) { $ok = $false } }
        if ($c.Red) { $ok = $ok -and ((($r.Lines -join "`n")) -match "$([char]27)\[31m") }
        Check $label $ok ("exit $($r.Code); got: " + ($plain -join ' | '))
    }
}

$passed = @($results | Where-Object { $_ }).Count
Write-Output ("{0}/{1} passed" -f $passed, $results.Count)
if ($notRun -gt 0) { Write-Output ("{0} case(s) NOT RUN: statusline.sh was not tested" -f $notRun) }
if ($passed -ne $results.Count) { exit 1 }
exit 0
