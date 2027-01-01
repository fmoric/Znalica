# Tests for run_register.ps1. Run from anywhere:
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/tests/test_run_register.ps1
# One or more cases alone, by number (0.234.1): add -Case 5 or -Case 5,16. The total then counts those cases' checks
# and the final "no entry left" check.
# Each case starts real run_register.ps1 processes the way an agent does, against a register folder of its own
# (RUN_REGISTER_DIR), with a 1-second poll, and reads their output. A run that must stay live holds until the test
# creates its release file (go.<job>), so the cases do not depend on how fast PowerShell starts. Prints a PASS or
# FAIL line per check (case 15 adds an INFO line) and an `N/N passed` total; exits 1 on any failure.
# The WAITING and GAVE UP cases are what prove the register is live: a script that never sees another entry passes
# every case where nothing waits.
# (0.239.0, S2026-12-11-1) A case this PC was too busy to run prints NOT RUN, not FAIL: only where the case never got as
# far as what it tests, and the host CPU read then is 90 % or more. NOT RUN is not a pass: the total names it and the
# suite exits 2 (1 if anything failed). After one, cases 15 and 16 are not started: each waits minutes on such a PC, and
# together they could pass the suite's own 15-minute budget, which would end it with no total.
# ASCII only (see run_register.ps1).

# A string, not [int[]]: under -File a comma list arrives as one argument.
param([string]$Case = '')
# Anything it cannot read exits here, never falls through to a full run (which holds every core in case 15).
$lastCase = 34
$cases = @($Case -split '[,\s]+' | Where-Object { $_ })
$bad = @($cases | Where-Object { $_ -notmatch '^\d{1,2}$' -or [int]$_ -lt 1 -or [int]$_ -gt $lastCase })
if ($bad.Count -gt 0 -or ($Case.Trim() -and $cases.Count -eq 0) -or $args.Count -gt 0) {
    Write-Output "FAIL [setup] -Case takes case numbers 1 to $lastCase, comma-separated in one argument: $Case $args"; exit 1
}
$cases = @($cases | ForEach-Object { [int]$_ })

$script = Join-Path (Split-Path $PSScriptRoot -Parent) 'run_register.ps1'
if (-not (Test-Path $script)) { Write-Output "FAIL [setup] run_register.ps1 not found at $script"; exit 1 }

$env:RUN_REGISTER_DIR = Join-Path ([System.IO.Path]::GetTempPath()) ('run_register_test_' + [guid]::NewGuid().ToString('N').Substring(0, 12))
$work = Join-Path $env:RUN_REGISTER_DIR 'work'        # the wrappers' working folder: outputs and release files
New-Item -ItemType Directory -Path $work -Force | Out-Null

# (0.333.0) A made-up CPU load for every case, so that a busy PC neither delays the heavy ones nor gives a run extra time.
$env:RUN_REGISTER_TEST_CPU = Join-Path $work 'cpu.txt'
function Set-Cpu([string]$n) { Set-Content -LiteralPath $env:RUN_REGISTER_TEST_CPU -Value $n -Encoding ASCII }
Set-Cpu 10

# Run as if outside any registered run: started through the register itself, every wrapper below would otherwise
# inherit RUN_REGISTER_PARENT, run nested with no entry, and fail every waiting case. Restored at the end.
$savedParent = $env:RUN_REGISTER_PARENT
$script:burners = @()
Remove-Item Env:RUN_REGISTER_PARENT -ErrorAction SilentlyContinue

$exe = (Get-Process -Id $PID).Path                    # the same PowerShell that runs the tests
$isWin = ($env:OS -eq 'Windows_NT')

# A command that holds until go.<job> exists in the working folder (at most 10 minutes). No quotes, so it survives
# being passed as one argument.
function Hold([string]$job) {
    if ($isWin) { return ('for /l %i in (1,1,600) do @if exist go.{0} (exit 0) else ping -n 2 127.0.0.1 >nul' -f $job) }
    return ('n=0; while [ ! -f go.{0} ] && [ $n -lt 3000 ]; do sleep 0.2; n=$((n+1)); done' -f $job)
}
function Release([string]$job) { New-Item -ItemType File -Path (Join-Path $work ('go.' + $job)) -Force | Out-Null }

function Start-Wrapper([string]$name, [string[]]$wrapperArgs, [string]$file = $script) {
    $out = Join-Path $work ($name + '.txt')
    $errOut = Join-Path $work ($name + '.err.txt')
    $all = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $file + '"'), '-PollSeconds', '1') + $wrapperArgs
    $p = Start-Process -FilePath $exe -ArgumentList $all -WorkingDirectory $work -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $errOut
    $null = $p.Handle                                  # keeps the exit code readable after the process ends
    return @{ P = $p; Out = $out; Err = $errOut }
}
function Text($w) { return [string](Get-Content -LiteralPath $w.Out -Raw -ErrorAction SilentlyContinue) }
# A failure's detail shows stderr too: a script PowerShell could not start writes nothing to stdout.
# A wrapper still running after 120 s is stopped and recorded as code -1, so a broken script fails the case instead
# of holding the suite for an hour.
function Finish($w, [int]$seconds = 120) {
    if (-not $w.P.WaitForExit($seconds * 1000)) {
        & taskkill.exe /T /F /PID $w.P.Id 2>&1 | Out-Null
        $null = $w.P.WaitForExit(10000)
        return @{ Text = ((Text $w) + (' [stopped: still running after {0} s]' -f $seconds)); Code = -1 }
    }
    $e = [string](Get-Content -LiteralPath $w.Err -Raw -ErrorAction SilentlyContinue)
    $t = Text $w
    if ($e -and $e.Trim()) { $t += ' [stderr] ' + $e.Trim() }
    return @{ Text = $t; Code = $w.P.ExitCode }
}
# 60 s, not 30 (0.334.0): on 2026-12-28 a heavy run needed 27 s from its QUEUED line to its first WAITING line, and case 5 failed while the run was right.
function Wait-For([scriptblock]$cond, [int]$seconds = 60) {
    $until = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $until) { if (& $cond) { return $true }; Start-Sleep -Milliseconds 200 }
    return $false
}
# 60 s: a wrapper starting on a loaded PC (another suite's processes still ending) once took
# longer, and case 8 failed while the nested run itself was right (Knowledge-Documentation, 2026-12-07).
function Wait-Running([string]$job, [int]$seconds = 60) {
    return (Wait-For -seconds $seconds -cond {
        foreach ($f in @(Get-ChildItem -LiteralPath $env:RUN_REGISTER_DIR -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            $t = [string](Get-Content -LiteralPath $f.FullName -Raw -ErrorAction SilentlyContinue)
            if ($t -match ('"job":"' + $job + '"') -and $t -match '"state":"running"') { return $true }
        }
        return $false
    })
}
function Q([string]$s) { return ('"' + $s + '"') }
# The fake build server of cases 11 to 13 and 26: only the copy in this test's own folder, never a real compiler server. It is
# a renamed copy of ping.exe run from the temp folder; a PC whose policy blocks that fails those cases.
function Get-FakeServers {
    return @(Get-CimInstance Win32_Process -Filter "Name = 'VBCSCompiler.exe'" | Where-Object { $_.ExecutablePath -and $_.ExecutablePath -like ($work + '\*') })
}
function Stop-FakeServers { foreach ($p in @(Get-FakeServers)) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue } }
# Case 16's server, by name and path from the process list, never WMI.
function Get-FakeDb { return @(Get-Process -Name 'fakedb' -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -like ($work + '\*') }) }
function Entries { return @(Get-ChildItem -LiteralPath $env:RUN_REGISTER_DIR -Filter '*.json' -File).Count }

# The pings of cases 24 and 26 carry this run's own mark, a reply timeout no other run uses, and are found and stopped by
# it: until 0.299.0 each suite's cleanup stopped every such ping on the PC, another suite's running case 24 included.
$pingTag = '-w ' + (Get-Random -Minimum 100000 -Maximum 999999)
function Get-TestPings { return @(Get-CimInstance Win32_Process -Filter "Name = 'PING.EXE'" | Where-Object { $_.CommandLine -like ('*' + $pingTag + '*') }) }

$results = @()
$reachedEnd = $false
function Check([string]$name, [bool]$ok, [string]$detail) {
    if ($ok) { Write-Output "PASS $name" } else { Write-Output "FAIL $name :: $detail" }
    $script:results += $ok
}

$script:notRun = 0
function Skip-Starved([string]$name, [int]$cpu, [string]$detail) {
    Write-Output "NOT RUN $name :: host CPU $cpu %: $detail"
    $script:notRun++
}
# Host CPU over 2 s, in percent, from the kernel's own counters: no WMI, which is what stalls on a loaded PC. -1 when it
# cannot be read, so an unreadable CPU never turns a FAIL into NOT RUN. Kernel time includes idle time.
function Get-HostCpu {
    try {
        if (-not ('RunRegisterTestCpu' -as [type])) {
            Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class RunRegisterTestCpu { [DllImport("kernel32.dll")] public static extern bool GetSystemTimes(out long idle, out long kernel, out long user); }' -ErrorAction Stop
        }
        $i1 = [long]0; $k1 = [long]0; $u1 = [long]0; $i2 = [long]0; $k2 = [long]0; $u2 = [long]0
        if (-not [RunRegisterTestCpu]::GetSystemTimes([ref]$i1, [ref]$k1, [ref]$u1)) { return -1 }
        Start-Sleep -Seconds 2
        if (-not [RunRegisterTestCpu]::GetSystemTimes([ref]$i2, [ref]$k2, [ref]$u2)) { return -1 }
        $all = ($k2 - $k1) + ($u2 - $u1)
        if ($all -le 0) { return -1 }
        return [int](100 * ($all - ($i2 - $i1)) / $all)
    } catch { return -1 }
}

# Says when each case starts (0.341.0), so that the parts of the release run can be cut by measured time. Not Write-Output: `if (Want n)` reads that.
$script:suiteClock = [System.Diagnostics.Stopwatch]::StartNew()
function Want([int]$n) {
    $yes = ($cases.Count -eq 0 -or $cases -contains $n)
    if ($yes) { [Console]::Out.WriteLine(('INFO case {0} starts at {1} s' -f $n, [int]$script:suiteClock.Elapsed.TotalSeconds)) }
    return $yes
}
# Cases 11 to 13 and 26 start this fake build server (a copy of ping.exe), and cases 14 and 15 both run the spawner below;
# both are made here so any of them runs alone.
Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\ping.exe') -Destination (Join-Path $work 'VBCSCompiler.exe') -Force
'while ($true) { Start-Process -FilePath ping.exe -ArgumentList ''-n'',''40'',''127.0.0.7'' -NoNewWindow; Start-Sleep -Milliseconds 100 }' |
    Set-Content -LiteralPath (Join-Path $work 'spawner.ps1') -Encoding ASCII

try {
    if (Want 1) {
    # 1. The command's exit code passes through, the run is logged, and its entry is gone afterwards.
    $r = Finish (Start-Wrapper 'exit' @('-Job', 'exitjob', '-Run', (Q 'exit 3')))
    Check 'exit code passes through' ($r.Code -eq 3) "code $($r.Code)"
    Check 'STARTED and ENDED logged' ($r.Text -cmatch 'STARTED' -and $r.Text -match 'ENDED .* exit 3') $r.Text
    Check 'entry removed after the run' ((Entries) -eq 0) "$(Entries) entries left"
    # (0.230.0) The first line carries every parameter: the 2026-12-09 logs could not say what a lost run passed.
    Check 'QUEUED line carries the parameters' ($r.Text -match 'QUEUED [0-9:]+ exitjob: light, budget none, expect none, max wait 60 min') $r.Text
    }

    if (Want 2) {
    # 2. Bad arguments.
    $r = Finish (Start-Wrapper 'usage' @('-Job', 'nojob'))
    Check 'missing -Run exits 64' ($r.Code -eq 64) "code $($r.Code)"
    $r = Finish (Start-Wrapper 'badbudget' @('-Job', 'badbudget', '-BudgetMinutes', '8,5', '-Run', (Q 'exit 0')))
    Check 'an unreadable budget exits 64, command not started' ($r.Code -eq 64 -and $r.Text -cnotmatch 'STARTED') "code $($r.Code): $($r.Text)"
    # 0.223.1: zero read as a number and then ran with no budget.
    $r = Finish (Start-Wrapper 'zerobudget' @('-Job', 'zerobudget', '-BudgetMinutes', '0', '-Run', (Q 'exit 0')))
    Check 'a zero budget exits 64, command not started' ($r.Code -eq 64 -and $r.Text -cnotmatch 'STARTED') "code $($r.Code): $($r.Text)"
    $r = Finish (Start-Wrapper 'zeroexpect' @('-Job', 'zeroexpect', '-ExpectMinutes', '0.0', '-Run', (Q 'exit 0')))
    Check 'a zero estimate exits 64, command not started' ($r.Code -eq 64 -and $r.Text -cnotmatch 'STARTED') "code $($r.Code): $($r.Text)"
    # (0.230.0, S2026-12-09-15) A heavy run with no budget held every other session's run 22 to 23 min.
    $r = Finish (Start-Wrapper 'heavynob' @('-Job', 'heavynob', '-Heavy', '-Run', (Q 'exit 0')))
    Check 'a heavy run with no budget exits 64, command not started' ($r.Code -eq 64 -and $r.Text -match '-Heavy needs -BudgetMinutes' -and $r.Text -cnotmatch 'STARTED' -and (Entries) -eq 0) "code $($r.Code), $(Entries) entries: $($r.Text)"
    }

    if (Want 3) {
    # 3. Dead entries are removed: a PID that does not exist, a live PID whose start time does not match (reuse), and
    #    a file not named <pid>-<ticks>.json. The output never prints the folder's expanded path.
    '{"project":"x","job":"ghost","heavy":true,"pid":999999,"queued":"2026-01-01T00:00:00","state":"running"}' |
        Set-Content -LiteralPath (Join-Path $env:RUN_REGISTER_DIR '999999-1.json') -Encoding ASCII
    ('{"project":"x","job":"reused","heavy":true,"pid":' + $PID + ',"queued":"2026-01-01T00:00:00","state":"running"}') |
        Set-Content -LiteralPath (Join-Path $env:RUN_REGISTER_DIR ('{0}-1.json' -f $PID)) -Encoding ASCII
    'x' | Set-Content -LiteralPath (Join-Path $env:RUN_REGISTER_DIR 'stray.json') -Encoding ASCII
    $r = Finish (Start-Wrapper 'list0' @('-List'))
    Check 'dead, reused-PID and stray entries removed' ((Entries) -eq 0 -and $r.Text -match 'no live runs') "$(Entries) left; $($r.Text)"
    Check 'output never prints the expanded folder' ($r.Text -notmatch [regex]::Escape($env:RUN_REGISTER_DIR)) $r.Text
    }

    if (Want 4) {
    # 4. Two light runs overlap: the second never waits. -List shows the live one.
    $a = Start-Wrapper 'lightA' @('-Job', 'lightA', '-Run', (Q (Hold 'lightA')))
    $okA = Wait-Running 'lightA'
    $b = Finish (Start-Wrapper 'lightB' @('-Job', 'lightB', '-Run', (Q 'exit 0')))
    Check 'light beside light does not wait' ($okA -and -not $a.P.HasExited -and $b.Text -cnotmatch 'WAITING' -and $b.Code -eq 0) "A running=$okA; B: $($b.Text)"
    $r = Finish (Start-Wrapper 'list1' @('-List'))
    Check '-List shows a running entry' ($r.Text -match 'running .*/lightA \(light') $r.Text
    Release 'lightA'; $null = Finish $a
    }

    if (Want 5) {
    # 5. A heavy run waits for a light one, and starts once it ends.
    $a = Start-Wrapper 'lightC' @('-Job', 'lightC', '-Run', (Q (Hold 'lightC')))
    $okA = Wait-Running 'lightC'
    $h = Start-Wrapper 'heavyD' @('-Job', 'heavyD', '-Heavy', '-BudgetMinutes', '10', '-MaxWaitMinutes', '2', '-Run', (Q 'exit 0'))
    $waited = Wait-For { (Text $h) -match 'WAITING .* for running .*/lightC' }
    $notYet = (Text $h) -cnotmatch 'STARTED'
    Release 'lightC'; $null = Finish $a; $rh = Finish $h
    Check 'heavy beside light waits' ($okA -and $waited -and $notYet) (Text $h)
    Check 'heavy starts once the light run ended' ($rh.Code -eq 0 -and $rh.Text -cmatch 'STARTED' -and $rh.Text -match 'ENDED .*; waited \d+m\d\ds, ran') $rh.Text
    }

    if (Want 6) {
    # 6. First come, first served: with a heavy run going, a heavy waiter queued first runs before a light one
    #    queued later, and the light one waits for it.
    $x = Start-Wrapper 'heavyX' @('-Job', 'heavyX', '-Heavy', '-BudgetMinutes', '10', '-Run', (Q (Hold 'heavyX')))
    $okX = Wait-Running 'heavyX'
    #    (0.234.2) 60 s for each first WAITING line, as Wait-Running allows: on a loaded PC Y waited and then ran, but its
    #    first line came after 30 s (Prima NAV, 2026-12-11, "Y waits=False ... Y runs=True"). Y and Z may wait 4 minutes,
    #    not 2, so the two waits cannot use up Y's before X is released (found in review).
    $y = Start-Wrapper 'heavyY' @('-Job', 'heavyY', '-Heavy', '-BudgetMinutes', '10', '-MaxWaitMinutes', '4', '-Run', (Q (Hold 'heavyY')))
    $yWaits = Wait-For -seconds 60 -cond { (Text $y) -match 'WAITING' }
    $z = Start-Wrapper 'lightZ' @('-Job', 'lightZ', '-MaxWaitMinutes', '4', '-Run', (Q 'exit 0'))
    $zWaits = Wait-For -seconds 60 -cond { (Text $z) -match 'WAITING' }
    Release 'heavyX'; $null = Finish $x
    $yRuns = Wait-Running 'heavyY'
    $zBehindY = Wait-For { (Text $z) -match 'WAITING .* for running .*/heavyY \(heavy' }
    $zNotYet = -not $z.P.HasExited
    Release 'heavyY'; $null = Finish $y; $rz = Finish $z
    Check 'the earlier heavy waiter runs first' ($okX -and $yWaits -and $zWaits -and $yRuns) "X=$okX Y waits=$yWaits Z waits=$zWaits Y runs=$yRuns"
    Check 'a later light waiter waits behind it' ($zBehindY -and $zNotYet -and $rz.Code -eq 0) $rz.Text
    }

    if (Want 7) {
    # 7. Past -MaxWaitMinutes it gives up, exits 75 and never starts the command.
    $a = Start-Wrapper 'heavyE' @('-Job', 'heavyE', '-Heavy', '-BudgetMinutes', '10', '-Run', (Q (Hold 'heavyE')))
    $okA = Wait-Running 'heavyE'
    $g = Finish (Start-Wrapper 'giveup' @('-Job', 'giveup', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    Release 'heavyE'; $null = Finish $a
    Check 'gives up with exit 75, command not started' ($okA -and $g.Code -eq 75 -and $g.Text -match 'GAVE UP' -and $g.Text -cnotmatch 'STARTED') "code $($g.Code): $($g.Text)"
    }

    if (Want 8) {
    # 8. Inside a registered run (RUN_REGISTER_PARENT set), a heavy run beside a heavy one starts at once, unregistered.
    $a = Start-Wrapper 'heavyF' @('-Job', 'heavyF', '-Heavy', '-BudgetMinutes', '10', '-Run', (Q (Hold 'heavyF')))
    $okA = Wait-Running 'heavyF'
    $env:RUN_REGISTER_PARENT = '1'
    try { $n = Finish (Start-Wrapper 'nested' @('-Job', 'nested', '-Heavy', '-Run', (Q 'exit 5'))) } finally { Remove-Item Env:RUN_REGISTER_PARENT }
    Release 'heavyF'; $null = Finish $a
    Check 'a nested run does not wait on its parent' ($okA -and $n.Code -eq 5 -and $n.Text -match 'inside the registered run' -and $n.Text -cnotmatch 'WAITING') "holding run heavyF seen running=$okA; code $($n.Code): $($n.Text)"
    }

    if (Want 9) {
    # 9. The budget counts from STARTED: past it the command's processes are stopped, BUDGET STOP, exit 124.
    $t0 = Get-Date
    $s = Finish (Start-Wrapper 'budget' @('-Job', 'budget', '-BudgetMinutes', '0.05', '-Run', (Q (Hold 'budget'))))
    $secs = ((Get-Date) - $t0).TotalSeconds
    Check 'budget stop exits 124' ($s.Code -eq 124 -and $s.Text -match 'BUDGET STOP' -and $secs -lt 60) "code $($s.Code) after $([int]$secs) s: $($s.Text)"
    $left = @(Get-CimInstance Win32_Process -Filter "Name = 'cmd.exe'" | Where-Object { $_.CommandLine -like '*go.budget*' })
    Check 'budget stop stops the command' ($left.Count -eq 0) "$($left.Count) cmd process(es) still holding"
    }

    if (Want 10) {
    # 10. (0.223.2) A wrapper killed hard takes its command with it: the job closes with the wrapper. Under 0.223.1 the
    #     command kept running, unregistered.
    $w = Start-Wrapper 'hard' @('-Job', 'hard', '-Run', (Q (Hold 'hard')))
    #     (0.239.0) 120 s and 30 s, not 60 and 15: at 99 % CPU the wrapper was not running after 60 s (2026-12-11).
    $okH = Wait-Running 'hard' 120
    # The entry says running just before the cmd starts: wait for the cmd itself, or a kill before it starts would pass.
    $held = Wait-For { @(Get-CimInstance Win32_Process -Filter "Name = 'cmd.exe'" | Where-Object { $_.CommandLine -like '*go.hard*' }).Count -ge 1 } 30
    $alive = -not $w.P.HasExited   # a wrapper that ended by itself is a defect, never a busy PC
    $cpu = -1; if ($alive -and -not ($okH -and $held)) { $cpu = Get-HostCpu }
    Stop-Process -Id $w.P.Id -Force -ErrorAction SilentlyContinue
    $gone = Wait-For { @(Get-CimInstance Win32_Process -Filter "Name = 'cmd.exe'" | Where-Object { $_.CommandLine -like '*go.hard*' }).Count -eq 0 } 15
    if ($cpu -ge 90) { Skip-Starved 'a hard-killed wrapper takes its command with it' $cpu "running=$okH; command seen=$held; $(Text $w)" }
    else { Check 'a hard-killed wrapper takes its command with it' ($okH -and $held -and $gone) "running=$okH; command seen=$held; command gone=$gone; $(Text $w)" }
    $null = Finish (Start-Wrapper 'list10' @('-List'))   # removes the killed wrapper's entry, or -Case 10 alone ends with one left
    }

    if (Want 11) {
    # 11. (0.223.2) A budget stop leaves a reusable build server running and stops the rest. The server is a copy of
    #     ping.exe named VBCSCompiler.exe (the C# compiler server's name), started by the command. Under 0.223.1
    #     taskkill /T stopped it with the run. (0.234.2) The budget is 15 s, as in case 13, not 3: on a loaded PC a 3 s
    #     stop came before the command had started the server, "0 build server process(es) left running" (Prima NAV,
    #     2026-12-11).
    $s = Finish (Start-Wrapper 'spare' @('-Job', 'spare', '-BudgetMinutes', '0.25', '-Run', (Q ('start /b VBCSCompiler.exe -n 120 127.0.0.1 >nul & ' + (Hold 'spare')))))
    $servers = @(Get-FakeServers)
    $held = @(Get-CimInstance Win32_Process -Filter "Name = 'cmd.exe'" | Where-Object { $_.CommandLine -like '*go.spare*' })
    Check 'a budget stop leaves a build server running' ($s.Code -eq 124 -and $s.Text -match '1 build server process\(es\) left running' -and $servers.Count -eq 1) "code $($s.Code), $($servers.Count) server(s): $($s.Text)"
    Check 'a budget stop still stops the command beside the server' ($held.Count -eq 0 -and $s.Text -notmatch 'no job object') "$($held.Count) cmd holding: $($s.Text)"
    Stop-FakeServers
    }

    if (Want 12) {
    # 12. (0.223.2) A normal end leaves a server the run started running: kill-on-close is cleared before the wrapper
    #     exits, or Windows would stop the server with the job.
    $r = Finish (Start-Wrapper 'normal' @('-Job', 'normal', '-Run', (Q 'start /b VBCSCompiler.exe -n 120 127.0.0.1 >nul & exit 0')))
    Start-Sleep -Seconds 2
    $servers = @(Get-FakeServers)
    Check 'a normal end leaves a server the run started running' ($r.Code -eq 0 -and $servers.Count -eq 1) "code $($r.Code), $($servers.Count) server(s): $($r.Text)"
    Stop-FakeServers
    }

    if (Want 13) {
    # 13. (0.223.2) A server started inside a nested registered run survives the outer run's budget stop. A nested
    #     job that killed on close took it down with the nested wrapper the stop ended (found in review).
    ('@"' + $exe + '" -NoProfile -ExecutionPolicy Bypass -File "' + $script + '" -Job inner -Run "start /b VBCSCompiler.exe -n 120 127.0.0.1 >nul & ' + (Hold 'inner').Replace('%', '%%') + '"') |
        Set-Content -LiteralPath (Join-Path $work 'inner.cmd') -Encoding ASCII
    #     (0.224.1) The proof the server was up at the stop is the stop's own "N build server process(es) left running"
    #     line with N above 0, not a sighting by the test: its WMI polls once saw nothing in 14 s on a loaded PC while the
    #     stop spared the server and it survived (BE-HUB-System, 2026-12-07, "server up=False, code 124, 1 server(s)
    #     after"). The sighting is still printed when the case fails.
    #     (0.298.1) A stop that came before the nested run had started its server tested nothing (this library, 2026-12-23: PowerShell
    #     starting slowly, budget 15 s, 0 servers). Then once more with a minute; a server that was up and is gone is never retried.
    foreach ($m in '0.25', '1') {
        $o = Start-Wrapper 'outer' @('-Job', 'outer', '-BudgetMinutes', $m, '-Run', (Q 'call .\inner.cmd'))
        $up = Wait-For { @(Get-FakeServers).Count -eq 1 } ([int]([double]::Parse($m, [System.Globalization.CultureInfo]::InvariantCulture) * 60) - 1)
        $ro = Finish $o
        Start-Sleep -Seconds 2
        $servers = @(Get-FakeServers)
        $spared = $ro.Text -match 'BUDGET STOP .*; [1-9][0-9]* build server process\(es\) left running'
        if ($up -or $spared -or $servers.Count -gt 0) { break }
    }
    $cpu = if (-not $up -and -not $spared -and $servers.Count -eq 0) { Get-HostCpu } else { -1 }
    if ($cpu -ge 90) { Skip-Starved 'a server a nested run started survives the outer budget stop' $cpu $ro.Text }
    else {
    Check 'a server a nested run started survives the outer budget stop' ($spared -and $ro.Code -eq 124 -and $servers.Count -eq 1) "stop spared a server=$spared, seen up before the stop=$up, code $($ro.Code), $($servers.Count) server(s) after: $($ro.Text)"
    }
    Stop-FakeServers
    }

    if (Want 14) {
    # 14. (0.223.2) A process the run starts while the stop is under way is stopped too: the stop repeats until the job
    #     holds nothing but the spared. A command starting a ping every 100 ms left 8 to 19 behind in one pass.
    $rs = Finish (Start-Wrapper 'race' @('-Job', 'race', '-BudgetMinutes', '0.1', '-Run', (Q 'powershell -NoProfile -ExecutionPolicy Bypass -File spawner.ps1 >nul')))
    Start-Sleep -Seconds 2
    $pings = @(Get-CimInstance Win32_Process -Filter "Name = 'PING.EXE'" | Where-Object { $_.CommandLine -like '*127.0.0.7*' })
    $spawners = @(Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*spawner.ps1*' -and $_.ProcessId -ne $PID })
    Check 'a stop reaches processes started while it runs' ($rs.Code -eq 124 -and $pings.Count -eq 0 -and $spawners.Count -eq 0) "code $($rs.Code), $($pings.Count) ping(s) and $($spawners.Count) spawner(s) left: $($rs.Text)"
    foreach ($l in $pings + $spawners) { Stop-Process -Id $l.ProcessId -Force -ErrorAction SilentlyContinue }
    }

    if ((Want 15) -and $script:notRun -gt 0) { Skip-Starved 'a stop on a loaded PC reads no WMI' (Get-HostCpu) 'not started, after the NOT RUN above' }
    elseif (Want 15) {
    # 15. (0.223.6) On a loaded PC the stop takes the quick path, with no WMI read: case 14 under one CPU burner per logical core. Each WMI (CIM)
    #     read took 1.3 to 5 s under load, and the 0.223.5 stop made two or more, 4.0 to 8.1 s in all over 4 runs
    #     (2026-12-07); the stop now reads no WMI when no member's name could be a build server's, as here (only
    #     powershell and ping). That WMI path under load is not tested. Each burner ends itself after 90 s, so a test
    #     killed hard does not leave every core busy. (0.232.1, S2026-12-10-6) The limit is 5 s, not 3: with other
    #     sessions' runs on the same PC a correct stop took 3.4 s (2026-12-10). (0.234.2) The proof is the stop line's
    #     "0 WMI read(s)", not a time: a correct stop took 16.9 s on a shared, loaded PC (2026-12-11). Its line must
    #     also not say processes were "still in the job when the stop gave up", in place of a 30 s limit (found in
    #     review: the reported time can pass 30 s without a give-up, and stay under 30 s with one).
    for ($i = 0; $i -lt [Environment]::ProcessorCount; $i++) {
        $script:burners += Start-Process -FilePath $exe -ArgumentList '-NoProfile', '-Command', '$e = [DateTime]::Now.AddSeconds(90); while ([DateTime]::Now -lt $e) { }' -WindowStyle Hidden -PassThru
    }
    #     (0.239.0) 180 s, not 120: at 99 % CPU a correct stop came so late that the wrapper outlived 120 s (2026-12-11).
    $rl = Finish -seconds 180 -w (Start-Wrapper 'raceload' @('-Job', 'raceload', '-BudgetMinutes', '0.1', '-Run', (Q 'powershell -NoProfile -ExecutionPolicy Bypass -File spawner.ps1 >nul')))
    $ended = Get-Date
    foreach ($bp in $script:burners) { Stop-Process -Id $bp.Id -Force -ErrorAction SilentlyContinue }
    $script:burners = @()
    $took = -1
    if ($rl.Text -match 'the stop took ([0-9.]+) s') { $took = [double]::Parse($Matches[1], [System.Globalization.CultureInfo]::InvariantCulture) }
    Start-Sleep -Seconds 2
    $pings = @(Get-CimInstance Win32_Process -Filter "Name = 'PING.EXE'" | Where-Object { $_.CommandLine -like '*127.0.0.7*' })
    $noCim = $rl.Text -match 'the stop took [0-9.]+ s, 0 WMI read\(s\)'
    $gaveUp = $rl.Text -match 'when the stop gave up'
    #     NOT RUN only where the stop was never due: the wrapper had not ended, and STARTED was missing or under 60 s old
    #     (the budget is 6 s, and a stop gives up after about 30 to 40 s). A stop that hangs is a FAIL on any PC, and one that
    #     wrote its line is judged by it, even where the wrapper was too slow to exit. The CPU is read with the burners
    #     gone, so it is other work's load.
    $code = $rl.Code
    if ($code -eq -1 -and $rl.Text -match 'BUDGET STOP') { $code = 124 }
    $runningFor = -1
    if ($rl.Text -cmatch 'STARTED ([0-9]{2}:[0-9]{2}:[0-9]{2})') {
        $runningFor = ($ended - [datetime]::ParseExact($Matches[1], 'HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)).TotalSeconds
        if ($runningFor -lt 0) { $runningFor += 86400 }   # over midnight
    }
    $cpu = -1; if ($code -eq -1 -and $runningFor -lt 60) { $cpu = Get-HostCpu }
    if ($cpu -ge 90) { Skip-Starved 'a stop on a loaded PC reads no WMI' $cpu $rl.Text }
    else { Check 'a stop on a loaded PC reads no WMI' ($code -eq 124 -and $noCim -and -not $gaveUp -and $pings.Count -eq 0) "code $($rl.Code), running for $([int]$runningFor) s, stop took $took s, no WMI read=$noCim, gave up=$gaveUp, $($pings.Count) ping(s) left: $($rl.Text)" }
    # (0.234.2) Printed on a pass too: five projects' passing runs on 2026-12-11 could not say how long their stop took.
    if ($took -ge 0) { Write-Output "INFO case 15: the stop took $took s" } else { Write-Output 'INFO case 15: the stop time was not reported' }
    foreach ($l in $pings) { Stop-Process -Id $l.ProcessId -Force -ErrorAction SilentlyContinue }
    }

    if ((Want 16) -and $script:notRun -gt 0) {
        $cpu = Get-HostCpu
        Skip-Starved '-NormalPriority sets the named server to Normal' $cpu 'not started, after the NOT RUN above'
        Skip-Starved '-NormalPriority leaves the rest of the run BelowNormal' $cpu 'not started, after the NOT RUN above'
    } elseif (Want 16) {
    # 16. (0.226.0) -NormalPriority sets a named process of a -Heavy run back to Normal, and only that one: a server the
    #     run's workers wait on. The server is a copy of ping.exe named fakedb.exe; the command that holds stays
    #     BelowNormal. BE-HUB, 2026-12-07: a -Heavy run's throwaway PostgreSQL inherited BelowNormal.
    #     (0.232.1, S2026-12-10-6) The proof is the script's own "NORMAL PRIORITY fakedb <pid>" line, as case 13 trusts
    #     its stop line: at 98 % CPU the test's WMI reads once saw no fakedb.exe at Normal within 30 s and no holding cmd
    #     while the script printed the line (2026-12-10). The sighting is still printed when the case fails.
    #     (0.239.0, S2026-12-11-4) The rest of the run reports its own priority: a PowerShell the command starts writes its
    #     own to ownprio.txt, which it inherited from the command. The test's WMI search for the holding cmd still found
    #     none in 30 s on a loaded PC (2026-12-11).
    #     (0.307.2, S2026-12-25-6) No WMI here any more: its reads had no time limit, and on a starved PC this case was
    #     still running after 7 minutes (2026-12-25). One 90 s wait covers both signs, then the CPU decides NOT RUN.
    Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\ping.exe') -Destination (Join-Path $work 'fakedb.exe') -Force
    $np = Start-Wrapper 'prio' @('-Job', 'prio', '-Heavy', '-BudgetMinutes', '10', '-NormalPriority', 'FakeDB.exe', '-Run', (Q ('start /b fakedb.exe -n 120 127.0.0.1 >nul & powershell -NoProfile -Command [string](Get-Process -Id $PID).PriorityClass >ownprio.txt & ' + (Hold 'prio'))))
    $prioFile = Join-Path $work 'ownprio.txt'
    $null = Wait-For -seconds 90 -cond {
        ((Text $np) -match 'NORMAL PRIORITY fakedb [0-9]+') -and "$(Get-Content -LiteralPath $prioFile -Raw -ErrorAction SilentlyContinue)".Trim()
    }
    $seen = (@(Get-FakeDb | ForEach-Object { [string]$_.PriorityClass }) -join ', ')
    $restPrio = "$(Get-Content -LiteralPath $prioFile -Raw -ErrorAction SilentlyContinue)".Trim()
    $cpu = -1; if (-not $restPrio -and -not $np.P.HasExited) { $cpu = Get-HostCpu }
    Release 'prio'
    $rp = Finish $np
    Get-FakeDb | Stop-Process -Force -ErrorAction SilentlyContinue
    $raised = $rp.Text -match 'NORMAL PRIORITY fakedb [0-9]+'
    if ($cpu -ge 90 -and -not $raised) { Skip-Starved '-NormalPriority sets the named server to Normal' $cpu 'the run never wrote its own priority, nor raised the server' }
    else { Check '-NormalPriority sets the named server to Normal' (($rp.Code -eq 0 -or $cpu -ge 90) -and $raised) "fakedb's own priority: '$seen', code $($rp.Code): $($rp.Text)" }
    if ($cpu -ge 90) { Skip-Starved '-NormalPriority leaves the rest of the run BelowNormal' $cpu 'the run never wrote its own priority' }
    else { Check '-NormalPriority leaves the rest of the run BelowNormal' ($restPrio -eq 'BelowNormal') "the run's own PowerShell: '$restPrio'" }
    }

    if (Want 17) {
    # 17. (0.230.0, S2026-12-09-14) Short lane: a light run with a budget of at most 3 minutes starts at once beside a
    #     running heavy run; a light run with a budget of 4 still waits. -List shows when the heavy run stops.
    #     2026-12-09: light runs of 1 to 9 s waited 2 to 30 min behind heavy ones, and three gave up.
    $a = Start-Wrapper 'heavyG' @('-Job', 'heavyG', '-Heavy', '-BudgetMinutes', '10', '-Run', (Q (Hold 'heavyG')))
    $okA = Wait-Running 'heavyG'
    $sh = Finish (Start-Wrapper 'shortS' @('-Job', 'shortS', '-BudgetMinutes', '3', '-Run', (Q 'exit 0')))
    $r = Finish (Start-Wrapper 'list2' @('-List'))
    $g = Finish (Start-Wrapper 'light4' @('-Job', 'light4', '-BudgetMinutes', '4', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    Release 'heavyG'; $null = Finish $a
    Check 'a short-lane run starts at once beside a heavy one' ($okA -and $sh.Code -eq 0 -and $sh.Text -match 'QUEUED .*light, short lane, budget 3 min' -and $sh.Text -cnotmatch 'WAITING') "heavyG running=$okA; code $($sh.Code): $($sh.Text)"
    Check '-List shows when a heavy run stops' ($r.Text -match 'running .*/heavyG \(heavy, .*, stops by [0-9]{2}:[0-9]{2}\)') $r.Text
    Check 'a light run with a budget over 3 still waits' ($g.Code -eq 75 -and $g.Text -match 'WAITING .* for running .*/heavyG' -and $g.Text -cnotmatch 'STARTED') "code $($g.Code): $($g.Text)"
    }

    if (Want 32) {
    # 32. (0.334.0) A light run that expects at most 3 minutes takes a place in the lane by itself, two at a time (0.338.0; one before); the others wait as before.
    $a = Start-Wrapper 'passH' @('-Job', 'passH', '-Heavy', '-BudgetMinutes', '10', '-Run', (Q (Hold 'passH')))
    $okA = Wait-Running 'passH'
    $n = Finish (Start-Wrapper 'passNone' @('-Job', 'passNone', '-BudgetMinutes', '8', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    $g = Finish (Start-Wrapper 'passLong' @('-Job', 'passLong', '-BudgetMinutes', '8', '-ExpectMinutes', '3.5', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    $z = Finish (Start-Wrapper 'passZ' @('-Job', 'passZ', '-ExpectMinutes', '2', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    # Past its estimate a run that passed no longer holds the lane against a run with a short budget.
    $e = Start-Wrapper 'passE' @('-Job', 'passE', '-BudgetMinutes', '8', '-ExpectMinutes', '0.02', '-Run', (Q (Hold 'passE')))
    $okE = Wait-Running 'passE'
    $e2 = Start-Wrapper 'passE2' @('-Job', 'passE2', '-BudgetMinutes', '8', '-ExpectMinutes', '0.02', '-Run', (Q (Hold 'passE2')))
    $okE = (Wait-Running 'passE2') -and $okE; Start-Sleep -Seconds 2
    $e1 = Finish (Start-Wrapper 'passE1' @('-Job', 'passE1', '-BudgetMinutes', '1', '-Run', (Q 'exit 0')))
    Release 'passE'; $null = Finish $e
    # One place is taken (passE2). A live run that queued earlier and may pass (an entry of this test's own process, which never takes the lane) goes first.
    $plant = Join-Path $env:RUN_REGISTER_DIR ('{0}-{1}.json' -f $PID, (Get-Process -Id $PID).StartTime.ToUniversalTime().Ticks)
    ([ordered]@{ project = 'x'; job = 'passF1'; heavy = $false; pid = $PID; queued = (Get-Date).AddMinutes(-1).ToString('o'); state = 'waiting'; short_lane = $false; mostly_waits = $false; may_pass = $true } | ConvertTo-Json) |
        Set-Content -LiteralPath $plant -Encoding ASCII
    $f2 = Finish (Start-Wrapper 'passF2' @('-Job', 'passF2', '-BudgetMinutes', '8', '-ExpectMinutes', '2', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    $okF = Test-Path -LiteralPath $plant; Remove-Item -LiteralPath $plant -Force -ErrorAction SilentlyContinue
    Release 'passE2'; $null = Finish $e2
    Check 'an estimate without a budget does not pass' ($z.Code -eq 75 -and $z.Text -cnotmatch 'STARTED|SHORT LANE') $z.Text
    Check 'two runs past their estimate do not hold the lane against a short budget' ($okE -and $e1.Code -eq 0 -and $e1.Text -cnotmatch 'WAITING') $e1.Text
    Check 'of two that may pass, the one queued first goes first' ($okF -and $f2.Code -eq 75 -and $f2.Text -cnotmatch 'STARTED|SHORT LANE') "planted entry kept: $okF; $($f2.Text)"
    $b = Start-Wrapper 'passA' @('-Job', 'passA', '-BudgetMinutes', '8', '-ExpectMinutes', '3', '-Run', (Q (Hold 'passA')))
    $okB = Wait-Running 'passA'
    $r = Finish (Start-Wrapper 'passList' @('-List'))
    $a2 = Start-Wrapper 'passA2' @('-Job', 'passA2', '-BudgetMinutes', '8', '-ExpectMinutes', '3', '-Run', (Q (Hold 'passA2')))
    $okA2 = Wait-Running 'passA2'
    $c = Start-Wrapper 'passB' @('-Job', 'passB', '-BudgetMinutes', '8', '-ExpectMinutes', '2', '-Run', (Q (Hold 'passB')))
    $d = Start-Wrapper 'passC' @('-Job', 'passC', '-BudgetMinutes', '8', '-ExpectMinutes', '2', '-Run', (Q (Hold 'passC')))
    $okC = (Wait-For -seconds 60 -cond { (Text $c) -match 'WAITING .*/passH' }) -and (Wait-For -seconds 60 -cond { (Text $d) -match 'WAITING .*/passH' })
    Release 'passH'; $null = Finish $a
    $both = (Wait-Running 'passB') -and (Wait-Running 'passC')
    $h = Finish (Start-Wrapper 'passH2' @('-Job', 'passH2', '-Heavy', '-BudgetMinutes', '1', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    Release 'passB'; Release 'passC'; $rc = Finish $c; $rd = Finish $d
    $h3 = Finish (Start-Wrapper 'passH3' @('-Job', 'passH3', '-Heavy', '-BudgetMinutes', '1', '-Run', (Q 'exit 0')))
    Release 'passA'; $rb = Finish $b; Release 'passA2'; $ra2 = Finish $a2
    Check 'a run expected to take 3 min or less starts beside a heavy one' ($okA -and $okB -and $rb.Code -eq 0 -and $rb.Text -match 'SHORT LANE [0-9:]+: expected to take 3 min, so it starts beside running .*/passH ' -and $rb.Text -cnotmatch 'WAITING') $rb.Text
    Check 'without an estimate, or with a longer one, it waits' ($n.Code -eq 75 -and $g.Code -eq 75 -and "$($n.Text)$($g.Text)" -cnotmatch 'STARTED|SHORT LANE') "$($n.Text) | $($g.Text)"
    Check '-List shows it in the lane, with its own budget' ($r.Text -match '/passA \(light, .*, short lane, stops by') $r.Text
    Check 'a second one starts beside it' ($okA2 -and $ra2.Code -eq 0 -and $ra2.Text -match 'SHORT LANE' -and $ra2.Text -cnotmatch 'WAITING') $ra2.Text
    Check 'the lane takes two at a time; the others start together after the heavy run' ($okC -and $both -and $rc.Code -eq 0 -and $rd.Code -eq 0 -and "$($rc.Text)$($rd.Text)" -notmatch 'SHORT LANE') "$($rc.Text) | $($rd.Text)"
    Check 'a heavy run waits for those, not in the lane' ($h.Code -eq 75 -and $h.Text -match 'WAITING .*/pass[BC]') $h.Text
    Check 'a heavy run does not wait for those in the lane' ($h3.Code -eq 0 -and $h3.Text -cnotmatch 'WAITING') $h3.Text
    }

    if (Want 33) {
    # 33. (0.338.0) A heavy run that expects at most 3 minutes passes too, one heavy run in the lane at a time, after its CPU wait.
    $a = Start-Wrapper 'hvBig' @('-Job', 'hvBig', '-Heavy', '-BudgetMinutes', '10', '-Run', (Q (Hold 'hvBig')))
    $okA = Wait-Running 'hvBig'
    $n = Finish (Start-Wrapper 'hvLong' @('-Job', 'hvLong', '-Heavy', '-BudgetMinutes', '8', '-ExpectMinutes', '4', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    $b = Start-Wrapper 'hvOne' @('-Job', 'hvOne', '-Heavy', '-BudgetMinutes', '8', '-ExpectMinutes', '1', '-Run', (Q (Hold 'hvOne')))
    $okB = Wait-Running 'hvOne'
    $r = Finish (Start-Wrapper 'hvList' @('-List'))
    $c = Finish (Start-Wrapper 'hvTwo' @('-Job', 'hvTwo', '-Heavy', '-BudgetMinutes', '8', '-ExpectMinutes', '1', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    # A second heavy one that goes on waiting wants the same place, so it must not keep the light one out of the other.
    $w = Start-Wrapper 'hvWait' @('-Job', 'hvWait', '-Heavy', '-BudgetMinutes', '8', '-ExpectMinutes', '1', '-Run', (Q 'exit 0'))
    $okW = Wait-For -seconds 60 -cond { (Text $w) -match 'WAITING .*/hvBig' }
    $l = Finish (Start-Wrapper 'hvLight' @('-Job', 'hvLight', '-BudgetMinutes', '8', '-ExpectMinutes', '1', '-Run', (Q 'exit 0')))
    $tw = Text $w; $stillW = $tw -cnotmatch 'STARTED'
    Release 'hvOne'; $rb = Finish $b; $rw = Finish $w
    Set-Cpu 84
    $d = Start-Wrapper 'hvCpu' @('-Job', 'hvCpu', '-Heavy', '-BudgetMinutes', '8', '-ExpectMinutes', '1', '-Run', (Q 'exit 0'))
    $okD = Wait-For -seconds 60 -cond { (Text $d) -match 'WAITING [0-9:]+ for a calmer CPU' }
    # While it waits for the CPU it keeps no place (two light ones start), and is not marked as held by the CPU alone.
    $r2 = Finish (Start-Wrapper 'hvList2' @('-List'))
    $l1 = Start-Wrapper 'hvL1' @('-Job', 'hvL1', '-BudgetMinutes', '8', '-ExpectMinutes', '1', '-Run', (Q (Hold 'hvL1')))
    $okL1 = Wait-Running 'hvL1'
    $l2 = Finish (Start-Wrapper 'hvL2' @('-Job', 'hvL2', '-BudgetMinutes', '8', '-ExpectMinutes', '1', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    Release 'hvL1'; $null = Finish $l1
    $early = (Text $d) -cmatch 'STARTED|SHORT LANE'
    Set-Cpu 10
    $rd = Finish $d
    Release 'hvBig'; $null = Finish $a
    Check 'a heavy run expected to take 3 min or less starts beside a heavy one' ($okA -and $okB -and $rb.Code -eq 0 -and $rb.Text -match 'SHORT LANE [0-9:]+: expected to take 1 min, so it starts beside running .*/hvBig ') $rb.Text
    Check 'a heavy run with a longer estimate waits' ($n.Code -eq 75 -and $n.Text -cnotmatch 'STARTED|SHORT LANE') $n.Text
    Check '-List shows it as heavy and in the lane' ($r.Text -match '/hvOne \(heavy, .*, short lane, stops by') $r.Text
    Check 'a second heavy run does not join it in the lane' ($okB -and $c.Code -eq 75 -and $c.Text -cnotmatch 'STARTED|SHORT LANE') $c.Text
    Check 'a short light run does, past a heavy one that waits for the place' ($okB -and $okW -and $stillW -and $l.Code -eq 0 -and $l.Text -match 'SHORT LANE' -and $l.Text -cnotmatch 'WAITING') "okB=$okB okW=$okW stillW=$stillW; the heavy one: $tw; $($l.Text)"
    Check 'the waiting heavy one takes the place when it is free' ($rw.Code -eq 0 -and $rw.Text -match 'SHORT LANE .*/hvBig ') $rw.Text
    Check 'one that waits for the CPU keeps no place' ($okD -and $okL1 -and $l2.Code -eq 0 -and $l2.Text -match 'SHORT LANE') $l2.Text
    Check 'nor does it let runs pass those behind it' ($r2.Text -match '/hvCpu ' -and $r2.Text -notmatch 'waits only for a calmer CPU') $r2.Text
    Check 'it waits for a calmer CPU before it takes the place' ($okD -and -not $early -and $rd.Code -eq 0 -and $rd.Text -match '(?s)WAITING .*calmer CPU.*SHORT LANE .*/hvBig .*STARTED') $rd.Text
    }

    if (Want 18) {
    # 18. (0.230.0) A short-lane run blocks no heavy run: one queued while it runs starts at once. A second short-lane
    #     run starts beside it (0.338.0), a third waits.
    $a = Start-Wrapper 'shortH' @('-Job', 'shortH', '-BudgetMinutes', '3', '-Run', (Q (Hold 'shortH')))
    $okA = Wait-Running 'shortH'
    $r = Finish (Start-Wrapper 'list3' @('-List'))
    $hv = Finish (Start-Wrapper 'heavyI' @('-Job', 'heavyI', '-Heavy', '-BudgetMinutes', '1', '-Run', (Q 'exit 0')))
    # Two short-lane runs at a time: a budget stop does not reach container work, so short runs must not pile up.
    $s2 = Start-Wrapper 'shortH2' @('-Job', 'shortH2', '-BudgetMinutes', '3', '-Run', (Q (Hold 'shortH2')))
    $ok2 = Wait-Running 'shortH2'
    $sj = Finish (Start-Wrapper 'shortJ' @('-Job', 'shortJ', '-BudgetMinutes', '1', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    Release 'shortH'; $null = Finish $a; Release 'shortH2'; $r2 = Finish $s2
    Check 'a heavy run starts at once beside a short-lane one' ($okA -and $hv.Code -eq 0 -and $hv.Text -cnotmatch 'WAITING') "shortH running=$okA; code $($hv.Code): $($hv.Text)"
    Check 'a second short-lane run starts beside the first' ($ok2 -and $r2.Code -eq 0 -and $r2.Text -cnotmatch 'WAITING') $r2.Text
    Check 'a third short-lane run waits' ($ok2 -and $sj.Code -eq 75 -and $sj.Text -match 'WAITING .* for running .*/shortH' -and $sj.Text -cnotmatch 'STARTED') "code $($sj.Code): $($sj.Text)"
    Check '-List marks a short-lane run' ($r.Text -match 'running .*/shortH \(light, .*, short lane, stops by [0-9]{2}:[0-9]{2}\)') $r.Text
    }

    if (Want 19) {
    # 19. (0.232.0) The command's cmd.exe finds a bare program name on PATH, never in the working folder, even where the
    #     caller's environment does not say so: a planted hostname.cmd there does not run for "hostname". Named with
    #     .\ it still runs.
    Set-Content -LiteralPath (Join-Path $work 'hostname.cmd') -Value '@echo PLANTED' -Encoding ASCII
    $savedNoCwd = $env:NoDefaultCurrentDirectoryInExePath
    Remove-Item Env:NoDefaultCurrentDirectoryInExePath -ErrorAction SilentlyContinue
    try {
        $pl = Finish (Start-Wrapper 'bareName' @('-Job', 'bareName', '-BudgetMinutes', '1', '-Run', 'hostname'))
        $ex = Finish (Start-Wrapper 'dotName' @('-Job', 'dotName', '-BudgetMinutes', '1', '-Run', (Q '.\hostname.cmd')))
    } finally { if ($savedNoCwd) { $env:NoDefaultCurrentDirectoryInExePath = $savedNoCwd } }
    Check 'a bare program name never runs a file planted in the working folder' ($pl.Code -eq 0 -and $pl.Text -cnotmatch 'PLANTED' -and $pl.Text -match [regex]::Escape($env:COMPUTERNAME)) "code $($pl.Code): $($pl.Text)"
    Check 'a program named with .\ in the working folder still runs' ($ex.Code -eq 0 -and $ex.Text -cmatch 'PLANTED') "code $($ex.Code): $($ex.Text)"
    }

    if (Want 20) {
    # 20. (0.239.0, S2026-12-10-7) A run that gave up keeps its place with the ticket its GAVE UP line printed: started
    #     again, it runs before a heavy run that queued in between. The ticket works once, and only for the same run. The
    #     label holds an s with caron, built by number (this file is ASCII): an ASCII ticket never matched it (review).
    $place = 'place' + [char]0x161
    $a = Start-Wrapper 'heavyK' @('-Job', 'heavyK', '-Heavy', '-BudgetMinutes', '10', '-Run', (Q (Hold 'heavyK')))
    $okA = Wait-Running 'heavyK'
    $g = Finish (Start-Wrapper 'place1' @('-Job', $place, '-Heavy', '-BudgetMinutes', '10', '-MaxWaitMinutes', '0.02', '-Run', (Q (Hold 'place'))))
    $id = 'none'
    if ($g.Text -match 'GAVE UP .* -Ticket ([0-9a-f]{8})') { $id = $Matches[1] }
    $late = Start-Wrapper 'late' @('-Job', 'late', '-Heavy', '-BudgetMinutes', '10', '-MaxWaitMinutes', '8', '-Run', (Q 'exit 0'))
    $lateWaits = Wait-For -seconds 60 -cond { (Text $late) -match 'WAITING' }
    $o = Finish (Start-Wrapper 'wrongrun' @('-Job', 'otherjob', '-MaxWaitMinutes', '0.02', '-Ticket', $id, '-Run', (Q 'exit 0')))
    $p = Start-Wrapper 'place2' @('-Job', $place, '-Heavy', '-BudgetMinutes', '10', '-MaxWaitMinutes', '8', '-Ticket', $id, '-Run', (Q (Hold 'place')))
    $placeWaits = Wait-For -seconds 60 -cond { (Text $p) -match 'WAITING' }
    Release 'heavyK'; $null = Finish $a
    $placeRuns = Wait-For -seconds 60 -cond { (Text $p) -cmatch 'STARTED' }   # not Wait-Running: the entry file is ASCII
    $lateBehind = Wait-For { (Text $late) -match 'WAITING .* for running .*/place.* \(heavy' }
    $lateNotYet = (Text $late) -cnotmatch 'STARTED'
    Release 'place'; $rp = Finish $p; $rl = Finish $late
    $again = Finish (Start-Wrapper 'place3' @('-Job', $place, '-Heavy', '-BudgetMinutes', '10', '-Ticket', $id, '-Run', (Q 'exit 0')))
    Check 'a ticket keeps the place of a run that gave up' ($okA -and $g.Code -eq 75 -and $lateWaits -and $placeWaits -and $placeRuns -and $lateBehind -and $lateNotYet -and $rp.Text -match 'TICKET [0-9a-f]+ used' -and $rl.Code -eq 0) "ticket $id, K=$okA, late waits=$lateWaits, place waits=$placeWaits, place runs=$placeRuns, late behind it=$lateBehind, late not started=$lateNotYet; $($rp.Text) | late: $($rl.Text)"
    Check 'a ticket of another run is refused and kept' ($o.Text -match 'TICKET [0-9a-f]+ not used: it belongs to another run' -and $o.Code -eq 75) "code $($o.Code): $($o.Text)"
    Check 'a ticket works once' ($again.Code -eq 0 -and $again.Text -match 'TICKET [0-9a-f]+ not used: it was used already') "code $($again.Code): $($again.Text)"
    }

    if (Want 21) {
    # 21. (0.239.0, S2026-12-10-7) A -MostlyWaits run starts beside a heavy one and holds none, whatever its budget.
    #     2026-12-10: a 94-minute run that waited on a remote host held heavy runs, and registered light it still would.
    $a = Start-Wrapper 'heavyL' @('-Job', 'heavyL', '-Heavy', '-BudgetMinutes', '10', '-Run', (Q (Hold 'heavyL')))
    $okA = Wait-Running 'heavyL'
    $w = Start-Wrapper 'waits' @('-Job', 'waits', '-MostlyWaits', '-BudgetMinutes', '10', '-Run', (Q (Hold 'waits')))
    $okW = Wait-Running 'waits'
    $beside = $okW -and -not $a.P.HasExited -and (Text $w) -cnotmatch 'WAITING'
    $r = Finish (Start-Wrapper 'list4' @('-List'))
    Release 'heavyL'; $null = Finish $a
    $h = Finish (Start-Wrapper 'heavyM' @('-Job', 'heavyM', '-Heavy', '-BudgetMinutes', '1', '-Run', (Q 'exit 0')))
    $still = -not $w.P.HasExited
    Release 'waits'; $null = Finish $w
    $n1 = Finish (Start-Wrapper 'waitsnob' @('-Job', 'waitsnob', '-MostlyWaits', '-Run', (Q 'exit 0')))
    $n2 = Finish (Start-Wrapper 'waitsheavy' @('-Job', 'waitsheavy', '-MostlyWaits', '-Heavy', '-BudgetMinutes', '5', '-Run', (Q 'exit 0')))
    Check 'a mostly-waits run starts at once beside a heavy one' ($okA -and $beside -and $r.Text -match 'running .*/waits \(light, .*, mostly waits, stops by') "heavyL running=$okA; beside=$beside; $(Text $w) | $($r.Text)"
    Check 'a heavy run starts at once beside a mostly-waits one' ($okW -and $still -and $h.Code -eq 0 -and $h.Text -cnotmatch 'WAITING') "waits running=$okW, still=$still; code $($h.Code): $($h.Text)"
    Check '-MostlyWaits without a budget, or with -Heavy, exits 64' ($n1.Code -eq 64 -and $n2.Code -eq 64 -and ($n1.Text + $n2.Text) -cnotmatch 'STARTED') "codes $($n1.Code), $($n2.Code): $($n1.Text) $($n2.Text)"
    }

    if (Want 22) {
    # 22. (0.239.0) BE-HUB, 2026-12-14: under -NormalPriority a process that ended while it was read had no name, the
    #     script stopped the run on that error, and the caller saw exit 0. The driver puts a Get-Process of its own in front
    #     of the real one: "noname" returns such a process, "boom" fails. The first run must finish with its own exit
    #     code; the second must not look like a pass.
    ('param([string]$PollSeconds, [string]$Mode)' + "`r`n" +
     'function Get-Process { if ($Mode -eq "boom") { throw "boom" }; [pscustomobject]@{ Id = 1; StartTime = (Get-Date); ProcessName = $null } }' + "`r`n" +
     '& "' + $script + '" -Job $Mode -BudgetMinutes 5 -NormalPriority postgres -Run "ping -n 4 127.0.0.1 >nul & exit 3"' + "`r`n" + 'exit $LASTEXITCODE') |
        Set-Content -LiteralPath (Join-Path $work 'driver.ps1') -Encoding ASCII
    $nn = Finish (Start-Wrapper 'noname' @('-Mode', 'noname') (Join-Path $work 'driver.ps1'))
    $bm = Finish (Start-Wrapper 'boom' @('-Mode', 'boom') (Join-Path $work 'driver.ps1'))
    Check 'a process that ends while it is read does not end the run' ($nn.Code -eq 3 -and $nn.Text -match 'ENDED .* exit 3' -and $nn.Text -notmatch 'null-valued') "code $($nn.Code): $($nn.Text)"
    Check 'an error of the script itself exits 70, never 0' ($bm.Code -eq 70 -and $bm.Text -cmatch 'STARTED' -and $bm.Text -cmatch 'ERROR .*boom') "code $($bm.Code): $($bm.Text)"
    }

    if (Want 23) {
    # 23. (0.262.0, S2026-12-15-6) -RunFile: what -Run loses through cmd.exe (double quotes, a PowerShell redirect) survives
    #     in a .ps1, and a .cmd runs too; exit codes pass through. Both -Run and -RunFile, another extension or a missing
    #     file exit 64 with nothing started.
    ('$x = "a b"' + "`r`n" + 'Write-Output "marker: $x" > "$PSScriptRoot\rf.out"' + "`r`n" + 'Get-Content "$PSScriptRoot\rf.out"' + "`r`n" + 'exit 5') |
        Set-Content -LiteralPath (Join-Path $work 'rf.ps1') -Encoding ASCII
    ('@echo cmd says "hi"' + "`r`n" + '@exit /b 6') | Set-Content -LiteralPath (Join-Path $work 'rf.cmd') -Encoding ASCII
    'x' | Set-Content -LiteralPath (Join-Path $work 'rf.txt') -Encoding ASCII
    $r = Finish (Start-Wrapper 'rfps' @('-Job', 'rfps', '-RunFile', (Q (Join-Path $work 'rf.ps1'))))
    Check '-RunFile runs a .ps1 with its quotes and redirect; its exit code passes through' ($r.Code -eq 5 -and $r.Text -match 'marker: a b' -and $r.Text -match 'run file rf\.ps1') "code $($r.Code): $($r.Text)"
    # The review of 0.262.0 measured -File returning 0 for a script whose last program failed with no exit of its own.
    ('$y = "q"' + "`r`n" + 'cmd /c exit 7') | Set-Content -LiteralPath (Join-Path $work 'rflast.ps1') -Encoding ASCII
    $r = Finish (Start-Wrapper 'rflast' @('-Job', 'rflast', '-RunFile', (Q (Join-Path $work 'rflast.ps1'))))
    Check '-RunFile passes back a .ps1''s last program failure when it has no exit' ($r.Code -eq 7) "code $($r.Code): $($r.Text)"
    # A .ps1 Windows PowerShell 5.1 cannot parse (PowerShell 7's &&) returned 0 under the first wrapper.
    ('cmd /c exit 0 && Write-Output ok') | Set-Content -LiteralPath (Join-Path $work 'rfparse.ps1') -Encoding ASCII
    New-Item -ItemType Directory -Path (Join-Path $work 'p%PATH%q') -Force | Out-Null
    'exit 0' | Set-Content -LiteralPath (Join-Path $work 'p%PATH%q\rf.ps1') -Encoding ASCII
    $parse = Finish (Start-Wrapper 'rfparse' @('-Job', 'rfparse', '-RunFile', (Q (Join-Path $work 'rfparse.ps1'))))
    $pct = Finish (Start-Wrapper 'rfpct' @('-Job', 'rfpct', '-RunFile', (Q (Join-Path $work 'p%PATH%q\rf.ps1'))))
    Check 'a .ps1 that does not parse exits 1, never 0; a % in the path exits 64, not started' ($parse.Code -eq 1 -and $pct.Code -eq 64 -and $pct.Text -cnotmatch 'STARTED') "codes $($parse.Code) $($pct.Code): $($pct.Text)"
    $r = Finish (Start-Wrapper 'rfcmd' @('-Job', 'rfcmd', '-RunFile', (Q (Join-Path $work 'rf.cmd'))))
    Check '-RunFile runs a .cmd; its exit code passes through' ($r.Code -eq 6 -and $r.Text -match 'cmd says "hi"') "code $($r.Code): $($r.Text)"
    $both = Finish (Start-Wrapper 'rfboth' @('-Job', 'rfboth', '-Run', (Q 'exit 0'), '-RunFile', (Q (Join-Path $work 'rf.cmd'))))
    $ext = Finish (Start-Wrapper 'rfext' @('-Job', 'rfext', '-RunFile', (Q (Join-Path $work 'rf.txt'))))
    $miss = Finish (Start-Wrapper 'rfmiss' @('-Job', 'rfmiss', '-RunFile', (Q (Join-Path $work 'none.ps1'))))
    Check 'both, another extension or a missing file exit 64, nothing started' (
        $both.Code -eq 64 -and $ext.Code -eq 64 -and $miss.Code -eq 64 -and
        ($both.Text + $ext.Text + $miss.Text) -cnotmatch 'STARTED' -and (Entries) -eq 0) "codes $($both.Code) $($ext.Code) $($miss.Code)"
    }

    if (Want 24) {
    # 24. (0.265.0) A program that asks to leave the job (CREATE_BREAKAWAY_FROM_JOB) is refused, so a budget stop reaches
    #     it. Under 0.264.1 the job allowed leaving, and a program Git Bash started outlived BUDGET STOP (2026-12-14, two
    #     sessions). The run file starts ping -n 89 with that flag; refused, it runs the same ping inside the job.
    @(
        '$src = @'''
        'using System; using System.Runtime.InteropServices;'
        'public static class BreakawayProbe {'
        '    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct SI { public int cb; public string r; public string d; public string t; public int x, y, xs, ys, xc, yc, fa, f; public short sw, r2; public IntPtr r3, i, o, e; }'
        '    [StructLayout(LayoutKind.Sequential)] public struct PI { public IntPtr hp, ht; public int pid, tid; }'
        '    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool CreateProcessW(string a, System.Text.StringBuilder c, IntPtr pa, IntPtr ta, bool inh, uint f, IntPtr env, string dir, ref SI si, out PI pi);'
        '    public static int Start(string c) { SI si = new SI(); si.cb = Marshal.SizeOf(typeof(SI)); PI pi; if (!CreateProcessW(null, new System.Text.StringBuilder(c), IntPtr.Zero, IntPtr.Zero, false, 0x01000000, IntPtr.Zero, null, ref si, out pi)) return -Marshal.GetLastWin32Error(); return pi.pid; }'
        '}'
        '''@'
        'Add-Type -TypeDefinition $src'
        ('$r = [BreakawayProbe]::Start("ping -n 89 ' + $pingTag + ' 127.0.0.1")')
        'if ($r -lt 0) { Write-Output ("breakaway refused: error {0}" -f (-$r)) } else { Write-Output "breakaway allowed: pid $r" }'
        ('ping -n 89 ' + $pingTag + ' 127.0.0.1 > $null')
    ) | Set-Content -LiteralPath (Join-Path $work 'breakaway.ps1') -Encoding ASCII
    $b = Finish (Start-Wrapper 'breakaway' @('-Job', 'breakaway', '-BudgetMinutes', '0.5', '-RunFile', (Q (Join-Path $work 'breakaway.ps1'))))
    Start-Sleep -Seconds 3
    $escaped = @(Get-TestPings)
    # 30 s, not less: the run file compiles C# (0.7 to 1.3 s idle) under BelowNormal. Neither line printed on a busy PC is NOT RUN.
    $cpu = if ($b.Text -notmatch 'breakaway (refused|allowed)') { Get-HostCpu } else { -1 }
    if ($cpu -ge 90) { Skip-Starved 'a program that asks to leave the job is refused, and the budget stop reaches it' $cpu $b.Text }
    else {
    Check 'a program that asks to leave the job is refused, and the budget stop reaches it' (
        $b.Code -eq 124 -and $b.Text -match 'breakaway refused' -and $escaped.Count -eq 0) "code $($b.Code), $($escaped.Count) ping(s) left: $($b.Text)"
    }
    }

    if (Want 25) {
    # 25. (0.297.0) A heavy run says how much memory is left before it starts, and only warns; a light run says nothing.
    $h = Finish (Start-Wrapper 'memheavy' @('-Job', 'memheavy', '-Heavy', '-BudgetMinutes', '2', '-Run', (Q 'exit 4')))
    Check 'a heavy run writes one MEMORY line before STARTED, and runs' (
        $h.Code -eq 4 -and $h.Text -cmatch '(?s)RUN-REGISTER: MEMORY (LOW: )?\d+\.\d of \d+\.\d GB left to commit, \d+\.\d GB RAM free.*STARTED' -and
        [regex]::Matches($h.Text, 'MEMORY').Count -eq 1) "code $($h.Code): $($h.Text)"
    $l = Finish (Start-Wrapper 'memlight' @('-Job', 'memlight', '-Run', (Q 'exit 0')))
    Check 'a light run writes no MEMORY line' ($l.Code -eq 0 -and $l.Text -match 'STARTED' -and $l.Text -notmatch 'memory') $l.Text
    # The numbers of 2026-12-23 (2.2 of 95.7 GB left) and both sides of each limit; the script is only loaded, not run.
    $f = & { . $script; @((Format-Memory (7.9 * 1GB) (95.7 * 1GB) (9 * 1GB)), (Format-Memory (2.2 * 1GB) (95.7 * 1GB) (1 * 1GB)), (Format-Memory (8.1 * 1GB) (95.7 * 1GB) (9 * 1GB)),
        (Format-Memory (3 * 1GB) (20 * 1GB) (1 * 1GB)), (Format-Memory (1.9 * 1GB) (20 * 1GB) (1 * 1GB))) }
    Check 'the memory of 2026-12-23 is LOW, and the line says the run starts anyway' ($f[1] -cmatch '^MEMORY LOW: 2\.2 of 95\.7 GB' -and $f[1] -match 'starts anyway') $f[1]
    Check '7.9 GB left of 95.7 is LOW, 8.1 is not' ($f[0] -cmatch '^MEMORY LOW: 7\.9 of' -and $f[2] -cmatch '^MEMORY 8\.1 of' -and $f[2] -cnotmatch 'LOW|anyway') "$($f[0]) / $($f[2])"
    Check 'on a small PC a tenth of the limit decides: 3 GB left of 20 is not LOW, 1.9 is' ($f[3] -cnotmatch 'LOW' -and $f[4] -cmatch 'LOW') "$($f[3]) / $($f[4])"
    # The live figures are the right ones, in the right order: Windows' own commit limit and free RAM, read here another way.
    $os = Get-CimInstance Win32_OperatingSystem
    $wl = $os.TotalVirtualMemorySize / 1MB; $wr = $os.FreePhysicalMemory / 1MB; $wc = $os.FreeVirtualMemory / 1MB
    $inv = [System.Globalization.CultureInfo]::InvariantCulture; $g = @(0, 0, 0)
    if ($h.Text -match 'MEMORY (?:LOW: )?([\d.]+) of ([\d.]+) GB left to commit, ([\d.]+) GB') { $g = @(1, 2, 3 | ForEach-Object { [double]::Parse($Matches[$_], $inv) }) }
    Check 'the figures agree with Win32_OperatingSystem' (
        [math]::Abs($g[1] - $wl) -lt 2 -and [math]::Abs($g[0] - $wc) -lt 6 -and [math]::Abs($g[2] - $wr) -lt 6) "line $($g -join ', '); Windows $wc, $wl, $wr"
    # A heavy run inside a registered run says it too.
    $env:RUN_REGISTER_PARENT = '1'
    try { $n = Finish (Start-Wrapper 'memnested' @('-Job', 'memnested', '-Heavy', '-Run', (Q 'exit 6'))) } finally { Remove-Item Env:RUN_REGISTER_PARENT -ErrorAction SilentlyContinue }
    Check 'a nested heavy run writes the MEMORY line too' ($n.Code -eq 6 -and $n.Text -match 'inside the registered run' -and $n.Text -cmatch 'MEMORY ') "code $($n.Code): $($n.Text)"
    # Memory that cannot be read never stops the run: a copy of the script whose read throws.
    $broken = Join-Path $work 'run_register_nomem.ps1'
    (Get-Content -LiteralPath $script -Raw).Replace('[RunRegisterJob]::Memory()', '$(throw "no counter")') | Set-Content -LiteralPath $broken -Encoding ASCII
    $u = Finish (Start-Wrapper 'memnone' @('-Job', 'memnone', '-Heavy', '-BudgetMinutes', '2', '-Run', (Q 'exit 5')) $broken)
    Check 'memory that cannot be read is said, and the run still runs' ($u.Code -eq 5 -and $u.Text -match 'memory not read: no counter') "code $($u.Code): $($u.Text)"
    }

    if (Want 26) {
    # 26. (0.299.0) A run file that fails says why, and ENDED names what the run left running. The run file is the mistake of
    #     2026-12-25: the text line is collected into $all with the processes, so the first wait is called on nothing.
    $odd = Join-Path $work "it's a dir"; New-Item -ItemType Directory -Path $odd -Force | Out-Null   # quotes and spaces in the path
    @(
        ('$all = foreach ($n in 1, 2) { "part $n"; Start-Process ping.exe -NoNewWindow -PassThru -ArgumentList "-n 88 ' + $pingTag + ' 127.0.0.1" -RedirectStandardOutput "$PSScriptRoot\left$n.log" }')
        'foreach ($p in $all) { $p.Nothing.WaitForExit() }'
        'exit 0'
    ) | Set-Content -LiteralPath (Join-Path $odd 'left.ps1') -Encoding ASCII
    $o = Finish (Start-Wrapper 'left' @('-Job', 'left', '-BudgetMinutes', '2', '-RunFile', (Q (Join-Path $odd 'left.ps1'))))
    $pings = @(Get-TestPings)
    Check 'a run file that throws says its error and line, and exits 1' (
        $o.Code -eq 1 -and $o.Text -cmatch 'RUN FILE ERROR in left\.ps1 line 2: \S') "code $($o.Code): $($o.Text)"
    $named = @($pings | Where-Object { $o.Text -match ('ENDED .*STILL RUNNING: 2 process.*ping ' + $_.ProcessId + '\b') })
    Check 'ENDED names both processes the run left, and they still run' ($pings.Count -eq 2 -and $named.Count -eq 2) "$($pings.Count) ping(s) left: $($o.Text)"
    foreach ($p in $pings) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
    'ver && ver' | Set-Content -LiteralPath (Join-Path $work 'parse.ps1') -Encoding ASCII
    $o = Finish (Start-Wrapper 'parse' @('-Job', 'parse', '-BudgetMinutes', '2', '-RunFile', (Q (Join-Path $work 'parse.ps1'))))
    Check 'a run file that cannot be parsed says why on one line, and exits 1' ($o.Code -eq 1 -and $o.Text -cmatch 'RUN FILE ERROR in parse\.ps1 line 1: [^\r\n]*&&') "code $($o.Code): $($o.Text)"
    'ping -n 2 127.0.0.1 > $null; exit 3' | Set-Content -LiteralPath (Join-Path $work 'clean.ps1') -Encoding ASCII
    $o = Finish (Start-Wrapper 'clean' @('-Job', 'clean', '-BudgetMinutes', '2', '-RunFile', (Q (Join-Path $work 'clean.ps1'))))
    Check 'a run that leaves nothing says neither' ($o.Code -eq 3 -and $o.Text -match 'ENDED' -and $o.Text -cnotmatch 'STILL RUNNING|RUN FILE ERROR') "code $($o.Code): $($o.Text)"
    # A known build server is meant to stay: the fake one of cases 11 to 13.
    'Start-Process "$PSScriptRoot\VBCSCompiler.exe" -NoNewWindow -ArgumentList "-n 88 127.0.0.1" -RedirectStandardOutput "$PSScriptRoot\srv.log"; exit 0' |
        Set-Content -LiteralPath (Join-Path $work 'server.ps1') -Encoding ASCII
    $o = Finish (Start-Wrapper 'server' @('-Job', 'server', '-BudgetMinutes', '2', '-RunFile', (Q (Join-Path $work 'server.ps1'))))
    $srv = @(Get-FakeServers).Count
    Check 'a build server left running is not named' ($o.Code -eq 0 -and $srv -eq 1 -and $o.Text -match 'ENDED' -and $o.Text -cnotmatch 'STILL RUNNING') "code $($o.Code), $srv server(s): $($o.Text)"
    Stop-FakeServers
    # An MSBuild reuse node, known by its command line, and the tool it runs: a small program named dotnet.exe, which starts a ping.
    ('using System.Diagnostics; class Node { static void Main() { var i = new ProcessStartInfo("ping", "-n 88 ' + $pingTag + ' 127.0.0.1"); i.UseShellExecute = false; Process.Start(i).WaitForExit(); } }') |
        Set-Content -LiteralPath (Join-Path $work 'node.cs') -Encoding ASCII
    $built = & (Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe') /nologo ('/out:' + (Join-Path $work 'dotnet.exe')) (Join-Path $work 'node.cs') 2>&1 | Out-String
    'Start-Process "$PSScriptRoot\dotnet.exe" -NoNewWindow -ArgumentList "/nodemode:1 /nodeReuse:true" -RedirectStandardOutput "$PSScriptRoot\node.log"; exit 0' |
        Set-Content -LiteralPath (Join-Path $work 'node.ps1') -Encoding ASCII
    $o = Finish (Start-Wrapper 'node' @('-Job', 'node', '-BudgetMinutes', '2', '-RunFile', (Q (Join-Path $work 'node.ps1'))))
    $tool = @(Get-TestPings)
    Check 'nor is what a build server started' ($o.Code -eq 0 -and $tool.Count -eq 1 -and $o.Text -match 'ENDED' -and $o.Text -cnotmatch 'STILL RUNNING') "code $($o.Code), $($tool.Count) ping(s): $built $($o.Text)"
    foreach ($p in $tool) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
    # A command that exits 124 itself was not stopped by the budget, so ENDED still names what it left.
    ('Start-Process ping.exe -NoNewWindow -ArgumentList "-n 88 ' + $pingTag + ' 127.0.0.1" -RedirectStandardOutput "$PSScriptRoot\own.log"; exit 124') |
        Set-Content -LiteralPath (Join-Path $work 'own124.ps1') -Encoding ASCII
    $o = Finish (Start-Wrapper 'own124' @('-Job', 'own124', '-BudgetMinutes', '2', '-RunFile', (Q (Join-Path $work 'own124.ps1'))))
    Check 'a command that exits 124 itself still has its leftovers named' ($o.Code -eq 124 -and $o.Text -cmatch 'ENDED .*STILL RUNNING: 1 process') "code $($o.Code): $($o.Text)"
    Get-TestPings | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    }

    # Cases 27 and 28 use register folders of their own, so that no other case's runs are in the history they read.
    $mainDir = $env:RUN_REGISTER_DIR
    function Get-Rows { return @(Get-ChildItem -LiteralPath $env:RUN_REGISTER_DIR -Filter 'history-*.tsv' -File | Sort-Object Name | ForEach-Object { [System.IO.File]::ReadAllLines($_.FullName) } | Where-Object { $_ -notlike 'queued*' } | ForEach-Object { , $_.Split("`t") }) }
    function Get-Row([string]$job) { foreach ($x in @(Get-Rows)) { if ($x[4] -eq $job) { return (@($x | Select-Object -First 12) -join '|') } }; return '' }
    if (Want 27) {
    # 27. (0.319.0) Every run that ends leaves one history line that says how it ended.
    $env:RUN_REGISTER_DIR = Join-Path $work 'reg27'; New-Item -ItemType Directory -Path $env:RUN_REGISTER_DIR -Force | Out-Null
    'gitdir: ../Main Repo/.git/worktrees/some-tree' | Set-Content -LiteralPath (Join-Path $work '.git') -Encoding ASCII   # as in a worktree
    $null = Finish (Start-Wrapper 'hfail' @('-Job', 'hfail', '-ExpectMinutes', '2.5', '-Run', (Q 'exit 3')))
    $r = Get-Row 'hfail'
    Check 'a failed run is recorded, with the main repository as its project' ($r -match '^\d{4}-\d\d-\d\dT[^|]+\|\d[^|]+\|\d[^|]+\|Main Repo\|hfail\|light\|\|2\.5\|\d+\|\d+\|3\|ended$') $r
    Remove-Item -LiteralPath (Join-Path $work '.git') -Force
    $null = Finish (Start-Wrapper 'hstop' @('-Job', 'hstop', '-BudgetMinutes', '0.03', '-Run', (Q 'ping -n 60 127.0.0.1 >nul')))
    $null = Finish (Start-Wrapper 'hown' @('-Job', 'hown', '-BudgetMinutes', '5', '-Run', (Q 'exit 124')))
    $r = (Get-Row 'hstop') + ' ' + (Get-Row 'hown')
    Check 'a budget stop is told apart from a command that exits 124 itself' ($r -match '\|light, short lane\|0\.03\|\|\d+\|[1-9]\d*\|124\|budget stop .*\|5\|\|\d+\|\d+\|124\|ended$') $r
    $label = 'h' + [char]0x10D + "`tx"
    $null = Finish (Start-Wrapper 'hlabel' @('-Job', (Q $label), '-Run', (Q 'exit 0')))
    $r = Get-Row ('h' + [char]0x10D + ' x')
    Check 'a label with a tab and a letter outside ASCII is one field' ($r -match '\|0\|ended$') ((Get-Rows | Select-Object -Last 1) -join '|')
    $h = Start-Wrapper 'hHeavy' @('-Job', 'hHeavy', '-Heavy', '-BudgetMinutes', '9', '-Run', (Q (Hold 'hHeavy')))
    $null = Wait-Running 'hHeavy'
    $g = Finish (Start-Wrapper 'hgave' @('-Job', 'hgave', '-MaxWaitMinutes', '0.03', '-Run', (Q 'exit 0')))
    Release 'hHeavy'; $null = Finish $h
    $r = Get-Row 'hgave'
    Check 'a run that gave up has no start and no run time' ($g.Code -eq 75 -and $r -match '^[^|]+\|\|\d[^|]+\|work\|hgave\|light\|\|\|[1-9]\d*\|\|75\|gave up$') "code $($g.Code): $r"
    $h = Start-Wrapper 'hKill' @('-Job', 'hKill', '-BudgetMinutes', '9', '-Run', (Q (Hold 'hKill')))
    $null = Wait-Running 'hKill'
    Stop-Process -Id $h.P.Id -Force; $null = $h.P.WaitForExit(10000)
    foreach ($n in 1, 2) { $null = Finish (Start-Wrapper "hlist$n" @('-List')) }
    $r = @(Get-Rows | Where-Object { $_[4] -eq 'hKill' })
    Check 'a killed run is recorded once, as lost, with no end' ($r.Count -eq 1 -and ($r[0] -join '|') -match '^\d[^|]+\|\d[^|]+\|\|work\|hKill\|light\|9\|\|\d+\|\|\|lost$') "$($r.Count) line(s): $($r[0] -join '|')"
    ('powershell -NoProfile -ExecutionPolicy Bypass -File "{0}" -Job hinner -Run "exit 0"' -f $script) | Set-Content -LiteralPath (Join-Path $work 'nest.cmd') -Encoding ASCII
    $o = Finish (Start-Wrapper 'houter' @('-Job', 'houter', '-RunFile', (Q (Join-Path $work 'nest.cmd'))))
    Check 'a nested run has no line of its own' ($o.Text -match 'hinner runs now' -and (Get-Row 'houter') -and -not (Get-Row 'hinner')) "$($o.Text)"
    $broken = Join-Path $work 'broken_history.ps1'
    $src = [System.IO.File]::ReadAllText($script); $cut = $src.Replace('$code = Invoke-Command-Within $budget $me.Id', 'throw ''made up''')
    [System.IO.File]::WriteAllText($broken, $cut)
    $o = Finish (Start-Wrapper 'herror' @('-Job', 'herror', '-Run', (Q 'exit 0')) $broken)
    $r = Get-Row 'herror'
    Check 'an error of the register itself is recorded as one' ($cut -ne $src -and $o.Code -eq 70 -and $r -match '\|70\|error$') "code $($o.Code): $r"
    # A history file another program holds: the run's own result stands, and the line names no path.
    $file = @(Get-ChildItem -LiteralPath $env:RUN_REGISTER_DIR -Filter 'history-*.tsv' -File)[0].FullName
    $lock = [System.IO.File]::Open($file, 'Open', 'ReadWrite', 'None')
    try {
        $o = Finish (Start-Wrapper 'hlocked' @('-Job', 'hlocked', '-Run', (Q 'exit 5')))
        $u = Finish (Start-Wrapper 'hheld' @('-History'))
    } finally { $lock.Dispose() }
    Check '-History names a file it cannot read, without its path' ($u.Code -eq 0 -and $u.Text -match 'history not read: history-\d{4}-\d\d\.tsv' -and $u.Text -notmatch 'reg27|:\\') "code $($u.Code): $($u.Text)"
    Check 'a history that cannot be written is said, and the exit code stands' ($o.Code -eq 5 -and $o.Text -match 'history not written: ' -and $o.Text -notmatch 'reg27|:\\') "code $($o.Code): $($o.Text)"
    # Months: this one and the three before it stay. A file that only looks similar is not ours to remove.
    $first = (Get-Date).AddDays(1 - (Get-Date).Day)
    Remove-Item -LiteralPath $file -Force
    $names = @(-3, -4, -30 | ForEach-Object { 'history-' + $first.AddMonths($_).ToString('yyyy-MM') + '.tsv' }) + 'history-old.tsv'
    foreach ($n in $names) { 'x' | Set-Content -LiteralPath (Join-Path $env:RUN_REGISTER_DIR $n) -Encoding ASCII }
    $null = Finish (Start-Wrapper 'hmonth' @('-Job', 'hmonth', '-Run', (Q 'exit 0')))
    $kept = (@($names | Where-Object { Test-Path -LiteralPath (Join-Path $env:RUN_REGISTER_DIR $_) }) -join ',')
    Check 'a new month removes what is older than three months, and nothing else' ($kept -eq ($names[0] + ',history-old.tsv') -and (Get-Row 'hmonth')) $kept
    $env:RUN_REGISTER_DIR = $mainDir
    }

    if (Want 28) {
    # 28. (0.319.0) -History adds up a made-up history: 7 days are today and the 6 before it.
    $env:RUN_REGISTER_DIR = Join-Path $work 'reg28'; New-Item -ItemType Directory -Path $env:RUN_REGISTER_DIR -Force | Out-Null
    $o = Finish (Start-Wrapper 'hnone' @('-History'))
    Check '-History with no history says so' ($o.Code -eq 0 -and $o.Text -match 'no history yet') "code $($o.Code): $($o.Text)"
    $d0 = (Get-Date).ToString('yyyy-MM-dd'); $d6 = (Get-Date).AddDays(-6).ToString('yyyy-MM-dd'); $d7 = (Get-Date).AddDays(-7).ToString('yyyy-MM-dd')
    @(
        "queued`tstarted`tended`tproject`tjob`tkind`tbudget_min`texpect_min`twaited_s`tran_s`texit`toutcome"
        "${d0}T00:00:01`t${d0}T00:00:01`t${d0}T00:00:02`tA`tj`tlight`t`t`t1800`t5400`t0`tended"
        "${d0}T00:00:01`t${d0}T00:00:01`t${d0}T00:00:02`tA`tj`theavy`t30`t`t0`t1800`t124`tbudget stop"
        "${d0}T00:00:01`t${d0}T00:00:01`t${d0}T00:00:02`tA`tj`tlight`t`t`t0`t0`t124`tended"
        "${d0}T00:00:01`t`t${d0}T00:00:02`tB`tj`tlight`t`t`t3600`t`t75`tgave up"
        "${d6}T00:00:01`t${d6}T00:00:01`t`tB`tj`tlight`t`t`t0`t`t`tlost"
        "${d7}T23:59:58`t${d7}T23:59:58`t${d7}T23:59:59`tB`tj`tlight`t`t`t0`t36000`t0`tended"
        "${d0}T00:00:01`t${d0}T00:00:01`t${d0}T00:00:02`tC`tj`tlight`t4`t`t0`t0`t0`tended`t91`t2"
        "${d0}T00:00:01`t${d0}T00:00:01`t${d0}T00:00:02`tC`tj`tlight`t4`t`t0`t0`t124`tbudget stop`t91`t2"
        "${d0}T00:00:01`t${d0}T00:00:01`t${d0}T00:00:02`tC`tj`tlight`t4`t`t0`t0`t124`tbudget stop`t40`t"
        'half a line'
    ) | Set-Content -LiteralPath (Join-Path $env:RUN_REGISTER_DIR 'history-2026-01.tsv') -Encoding ASCII
    $o = Finish (Start-Wrapper 'hsum' @('-History'))
    Check '-History adds up each project, a gave-up run apart' ($o.Text -match '\| A \| 3 \| 2\.0 \| 0\.5 \| 1 \| 0\.5 \| 25 % \| 0 \| 0 \| 0 \|' -and $o.Text -match '\| B \| 1 \| 0\.0 \| 1\.0 \| 0 \| 0\.0 \| - \| 1 \| 1 \| 0 \|' -and $o.Text -match '\| all \| 7 \| 2\.0 \| 1\.5 \|') $o.Text
    Check '-History counts the runs that got extra time, and those stopped all the same' ($o.Text -match '\| C \| 3 \|.*\| 0 \| 2 \(1\) \|' -and $o.Text -match '\| A \| 3 \|.*\| 0 \(0\) \|') $o.Text
    Check '-History has a row per day, and says which line it could not read' ($o.Text -match "\| $d6 \| 1 \|" -and $o.Text -notmatch "\| $d7 \|" -and $o.Text -match "the oldest kept is of $d7" -and $o.Text -match '1 history line') $o.Text
    $o = Finish (Start-Wrapper 'hdays' @('-History', '-Days', '0'))
    Check '-Days 0 exits 64' ($o.Code -eq 64) "code $($o.Code): $($o.Text)"
    $env:RUN_REGISTER_DIR = $mainDir
    }

    if (Want 30) {
    # 30. (0.333.0) A heavy run waits for a calmer CPU, at most -CalmWaitMinutes, and holds no light run meanwhile. The load
    #     is made up (Set-Cpu), but for the last check. Recallwright, 2026-12-28: a suite started at about 90 % ran past its
    #     8 minutes, and took 56 s on a calm PC.
    $r = Finish (Start-Wrapper 'cpuCalm' @('-Job', 'cpuCalm', '-Heavy', '-BudgetMinutes', '5', '-Run', (Q 'exit 0')))
    Check 'a heavy run on a calm PC does not wait' ($r.Code -eq 0 -and $r.Text -match 'CPU wait 10 min' -and $r.Text -cnotmatch 'WAITING|STILL HIGH') $r.Text
    Set-Cpu 84
    $a = Start-Wrapper 'cpuA' @('-Job', 'cpuA', '-Heavy', '-BudgetMinutes', '9', '-Run', (Q (Hold 'cpuA')))
    $okA = Wait-For -seconds 60 -cond { (Text $a) -match 'WAITING [0-9:]+ for a calmer CPU \(84 %, limit 60 %\)' }
    $l = Finish (Start-Wrapper 'cpuLight' @('-Job', 'cpuLight', '-Run', (Q 'exit 0')))
    Check 'a light run passes a heavy one that waits for the CPU' ($okA -and $l.Code -eq 0 -and $l.Text -cnotmatch 'WAITING' -and (Text $a) -cnotmatch 'STARTED') "A: $(Text $a) light: $($l.Text)"
    $b = Start-Wrapper 'cpuB' @('-Job', 'cpuB', '-Heavy', '-BudgetMinutes', '9', '-CalmWaitMinutes', '0', '-Run', (Q (Hold 'cpuB')))
    $okB = Wait-For -seconds 60 -cond { (Text $b) -match 'WAITING [0-9:]+ for waiting [^ ]*/cpuA ' }
    Check 'a later heavy run stays behind it, its own CPU wait off' ($okB -and (Text $b) -cnotmatch 'STARTED') "B: $(Text $b)"
    $l = Finish (Start-Wrapper 'cpuLight2' @('-Job', 'cpuLight2', '-Run', (Q 'exit 0')))
    Check 'a light run passes the heavy one behind it too' ($l.Code -eq 0 -and $l.Text -cnotmatch 'WAITING') $l.Text
    $r = Finish (Start-Wrapper 'cpuList' @('-List'))
    Check '-List says that it waits only for the CPU' ($r.Text -match '/cpuA \(heavy.*waits only for a calmer CPU' -and $r.Text -notmatch '/cpuB \(heavy[^)]*calmer') $r.Text
    Set-Cpu 20
    $okA = Wait-Running 'cpuA'
    Release 'cpuA'; Release 'cpuB'
    $ra = Finish $a; $rb = Finish $b
    Check 'it starts when the reading falls, then the later one' ($okA -and $ra.Code -eq 0 -and $rb.Code -eq 0 -and $ra.Text -notmatch 'STILL HIGH') "A: $($ra.Text) B: $($rb.Text)"
    Set-Cpu 84
    $r = Finish (Start-Wrapper 'cpuCap' @('-Job', 'cpuCap', '-Heavy', '-BudgetMinutes', '5', '-CalmWaitMinutes', '0.05', '-Run', (Q 'exit 6')))
    Check 'after its CPU wait it starts anyway, and says so' ($r.Code -eq 6 -and $r.Text -match 'WAITING .*calmer CPU' -and $r.Text -match 'CPU STILL HIGH, 84 %') $r.Text
    # Held by a run, not by the CPU: it keeps its place, and a later light run waits behind it.
    $l = Start-Wrapper 'cpuL' @('-Job', 'cpuL', '-Run', (Q (Hold 'cpuL')))
    $null = Wait-Running 'cpuL'
    $q = Start-Wrapper 'cpuQ' @('-Job', 'cpuQ', '-Heavy', '-BudgetMinutes', '9', '-CalmWaitMinutes', '0.02', '-Run', (Q (Hold 'cpuQ')))
    $okQ = Wait-For -seconds 60 -cond { (Text $q) -match 'WAITING [0-9:]+ for running [^ ]*/cpuL ' }
    $z = Finish (Start-Wrapper 'cpuZ' @('-Job', 'cpuZ', '-MaxWaitMinutes', '0.03', '-Run', (Q 'exit 0')))
    Check 'held by another run it holds its place, whatever the CPU' ($okQ -and $z.Code -eq 75 -and $z.Text -match 'cpuQ') "Q: $(Text $q) later light: $($z.Text)"
    Release 'cpuL'; Release 'cpuQ'; $null = Finish $l; $rq = Finish $q
    # The limit runs by the clock from the first CPU wait, also while a light run that passed holds the run: without that, light
    # runs one after the other kept a heavy one waiting to its longest wait (review of 0.333.0: ten passed in a minute).
    $q = Start-Wrapper 'cpuQ2' @('-Job', 'cpuQ2', '-Heavy', '-BudgetMinutes', '9', '-CalmWaitMinutes', '0.5', '-Run', (Q 'exit 0'))
    $okQ = Wait-For -seconds 60 -cond { (Text $q) -match 'WAITING [0-9:]+ for a calmer CPU' }
    $l = Start-Wrapper 'cpuL2' @('-Job', 'cpuL2', '-Run', (Q (Hold 'cpuL2')))
    $okL = Wait-Running 'cpuL2'
    Start-Sleep -Seconds 31
    $z = Finish (Start-Wrapper 'cpuZ2' @('-Job', 'cpuZ2', '-MaxWaitMinutes', '0.03', '-Run', (Q 'exit 0')))
    Release 'cpuL2'; $null = Finish $l; $rq = Finish $q
    # Held by a run for 26 s of its 36, then by the CPU: it starts at 36 s, not 18 s (half of 36) after the light run ended.
    $l = Start-Wrapper 'cpuL3' @('-Job', 'cpuL3', '-Run', (Q (Hold 'cpuL3')))
    $okL3 = Wait-Running 'cpuL3'
    $q3 = Start-Wrapper 'cpuQ3' @('-Job', 'cpuQ3', '-Heavy', '-BudgetMinutes', '9', '-MaxWaitMinutes', '0.6', '-Run', (Q 'exit 0'))
    $okQ3 = Wait-For -seconds 60 -cond { (Text $q3) -match 'QUEUED' }
    Start-Sleep -Seconds 26
    Release 'cpuL3'; $null = Finish $l; $r3 = Finish $q3
    $s3 = 999; if ($r3.Text -match 'STARTED [^\r\n]*waited (\d+)m(\d+)s') { $s3 = 60 * [int]$Matches[1] + [int]$Matches[2] }
    Check 'the CPU wait ends with the longest wait' ($okL3 -and $okQ3 -and $r3.Code -eq 0 -and $s3 -ge 26 -and $s3 -le 41) "waited $s3 s: $($r3.Text)"
    Check 'light runs that pass one after the other do not stretch its CPU wait' ($okQ -and $okL -and $z.Code -eq 75 -and $rq.Code -eq 0 -and $rq.Text -notmatch 'STILL HIGH') "heavy: $($rq.Text) later light: $($z.Text)"
    Set-Cpu 'none'
    $r = Finish (Start-Wrapper 'cpuNone' @('-Job', 'cpuNone', '-Heavy', '-BudgetMinutes', '5', '-Run', (Q 'exit 7')))
    Check 'a CPU that cannot be read holds no run' ($r.Code -eq 7 -and $r.Text -match 'CPU not read' -and $r.Text -notmatch 'averaged') $r.Text
    $savedCpu = $env:RUN_REGISTER_TEST_CPU; Remove-Item Env:RUN_REGISTER_TEST_CPU
    $r = Finish (Start-Wrapper 'cpuReal' @('-Job', 'cpuReal', '-Heavy', '-BudgetMinutes', '5', '-CalmWaitMinutes', '0.05', '-Run', (Q 'ping -n 3 127.0.0.1 >nul')))
    $env:RUN_REGISTER_TEST_CPU = $savedCpu
    Check 'the real load is read' ($r.Code -eq 0 -and $r.Text -match 'ENDED .*averaged \d{1,3} % CPU' -and $r.Text -notmatch 'CPU not read') $r.Text
    Set-Cpu 10
    }

    if (Want 31) {
    # 31. (0.333.0) At its budget a run that still works on a busy PC gets half of it again, once. The looping cmd is the
    #     work, the ping the idle run. 2026-12-28: 11 runs were stopped at their budget, 22 % of all run time that day.
    $env:RUN_REGISTER_DIR = Join-Path $work 'reg31'; New-Item -ItemType Directory -Path $env:RUN_REGISTER_DIR -Force | Out-Null
    $loop = 'for /l %i in (1,0,2) do @rem'
    Set-Cpu 95
    $w = Start-Wrapper 'xWork' @('-Job', 'xWork', '-BudgetMinutes', '0.2', '-Run', (Q $loop))
    $script:newEnd = $null
    $null = Wait-For -seconds 60 -cond {
        if ($w.P.HasExited) { return $true }
        if ((Text $w) -notmatch 'BUDGET EXTENDED') { return $false }
        foreach ($f in @(Get-ChildItem -LiteralPath $env:RUN_REGISTER_DIR -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            try { $j = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction Stop | ConvertFrom-Json } catch { continue }
            if ($j) { $script:newEnd = [math]::Round((([datetime]$j.budget_end) - ([datetime]$j.started)).TotalSeconds) }
        }
        return ($script:newEnd -ge 17)
    }
    $r = Finish $w
    # The loop needs a twentieth of one core: on a PC so busy that it got less, no extra time is right, and nothing is tested.
    $cpu = -1; if ($r.Text -notmatch 'BUDGET EXTENDED' -or -not $script:newEnd) { $cpu = Get-HostCpu }
    if ($cpu -ge 90) {
        Skip-Starved 'a working run on a busy PC gets half its budget again, once' $cpu $r.Text
        Skip-Starved 'its new end is in its entry' $cpu 'see above'
    } else {
        Check 'a working run on a busy PC gets half its budget again, once' ($r.Code -eq 124 -and @([regex]::Matches($r.Text, 'BUDGET EXTENDED')).Count -eq 1 -and $r.Text -match 'by 0\.1 min, once' -and $r.Text -match 'BUDGET STOP .* after 0\.3 min; .*averaged 95 % CPU; 0\.1 min of that') "code $($r.Code): $($r.Text)"
        Check 'its new end is in its entry' ($script:newEnd -ge 17) "seconds from start to budget end: $($script:newEnd)"
    }
    $row = @(Get-Rows | Where-Object { $_[4] -eq 'xWork' })
    if ($cpu -ge 90) { Skip-Starved 'its history line has the load and the extra minutes' $cpu 'see above' }
    else { Check 'its history line has the load and the extra minutes' ($row.Count -eq 1 -and $row[0].Count -eq 14 -and $row[0][12] -eq '95' -and $row[0][13] -eq '0.1') "$($row[0] -join '|')" }
    $idle = Start-Wrapper 'xIdle' @('-Job', 'xIdle', '-MostlyWaits', '-BudgetMinutes', '0.2', '-Run', (Q 'ping -n 60 127.0.0.1 >nul'))
    $hard = Start-Wrapper 'xHard' @('-Job', 'xHard', '-MostlyWaits', '-HardBudget', '-BudgetMinutes', '0.2', '-Run', (Q $loop))
    ('powershell -NoProfile -ExecutionPolicy Bypass -File "{0}" -Job xInner -BudgetMinutes 0.1 -Run "for /l %%i in (1,0,2) do @rem"' -f $script) | Set-Content -LiteralPath (Join-Path $work 'nest31.cmd') -Encoding ASCII
    $nest = Start-Wrapper 'xOuter' @('-Job', 'xOuter', '-RunFile', (Q (Join-Path $work 'nest31.cmd')))
    $ri = Finish $idle; $rh = Finish $hard; $rn = Finish $nest
    Check 'an idle run, a hard budget and a nested run get none' ($ri.Code -eq 124 -and $rh.Code -eq 124 -and $rn.Code -eq 124 -and ($ri.Text + $rh.Text + $rn.Text) -notmatch 'EXTENDED' -and $rh.Text -match 'hard budget' -and $ri.Text -match 'BUDGET STOP .*; no extra time: its processor time in the last \d+ s was [\d.]+ s') "idle: $($ri.Text) hard: $($rh.Text) nested: $($rn.Text)"
    Set-Cpu 70
    $r = Finish (Start-Wrapper 'xCalm' @('-Job', 'xCalm', '-BudgetMinutes', '0.1', '-Run', (Q $loop)))
    Check 'on a calmer PC a working run gets none' ($r.Code -eq 124 -and $r.Text -notmatch 'EXTENDED' -and $r.Text -match 'averaged 70 %') $r.Text
    Set-Cpu 10
    $env:RUN_REGISTER_DIR = $mainDir
    }

    if (Want 34) {
    # 34. (0.341.0) The probable start: the function is taken from the script and fed made-up entries, then one real wait shows its line.
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$null, [ref]$null)
    $ShortLanePlaces = 2; $ShortLaneMinutes = 3
    . ([scriptblock]::Create($ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-ProbableStart' }, $true).Extent.Text))
    $t0 = [datetime]'2026-12-29T12:00:00'; $script:nextPid = 0
    # A run: state, minutes it queued before noon, kind (h heavy, s short lane, p may pass, w mostly waits, c waits for the CPU), estimate, budget; for a running one both count from noon.
    function E([string]$state, [int]$ago, [string]$kind, $expect, $budget) {
        $script:nextPid++
        $e = [pscustomobject]@{ state = $state; pid = $script:nextPid; queued = $t0.AddMinutes(-$ago).ToString('o'); heavy = $kind.Contains('h'); short_lane = $kind.Contains('s'); may_pass = $kind.Contains('p')
            mostly_waits = $kind.Contains('w'); calm_wait = $kind.Contains('c'); expect_minutes = $expect; budget_minutes = $budget; expected_end = $null; budget_end = $null }
        if ($state -eq 'running') { if ($null -ne $expect) { $e.expected_end = $t0.AddMinutes($expect).ToString('o') }; if ($null -ne $budget) { $e.budget_end = $t0.AddMinutes($budget).ToString('o') } }
        return $e
    }
    function Starts($others, $mine) { return (@(Get-ProbableStart $others $mine $t0 | ForEach-Object { if ($null -eq $_) { '-' } else { [string][int]($_ - $t0).TotalMinutes } }) -join ' ') }
    $me1 = E 'waiting' 0 '' 5 8
    foreach ($c in @(
        @('a light run behind a heavy one', '10 20', @((E 'running' 9 'h' 10 20)), $me1),
        @('a heavy run behind two light ones takes the later end', '7 9', @((E 'running' 9 '' 7 9), (E 'running' 9 '' 3 9)), (E 'waiting' 0 'h' 5 8)),
        @('the runs queued ahead add up', '14 28', @((E 'running' 9 'h' 10 20), (E 'waiting' 5 'h' 4 8)), $me1),
        @('light runs queued ahead go together', '10 20', @((E 'running' 9 'h' 10 20), (E 'waiting' 5 '' 4 8)), $me1),
        @('a run queued later does not count', '10 20', @((E 'running' 9 'h' 10 20), (E 'waiting' -1 'h' 4 8)), $me1),
        @('past its estimate a run counts to its budget', '20 20', @((E 'running' 9 'h' -2 20)), $me1),
        @('no budget and no estimate: unknown', '- -', @((E 'running' 9 'h' $null $null)), $me1),
        @('no budget: by the estimates only', '10 -', @((E 'running' 9 'h' 10 $null)), $me1),
        @('the lane is full: when the first of two ends', '1 2', @((E 'running' 9 'h' 10 20), (E 'running' 3 's' 2 3), (E 'running' 3 's' 1 2)), (E 'waiting' 0 's' 1 3)),
        @('a run that may pass takes the lane', '1 2', @((E 'running' 9 'h' 10 20), (E 'running' 3 's' 2 3), (E 'running' 3 's' 1 2)), (E 'waiting' 0 'p' 2 8)),
        @('a heavy one that may pass waits for the heavy one there', '2 3', @((E 'running' 9 'h' 10 20), (E 'running' 3 'hs' 2 3)), (E 'waiting' 0 'hp' 2 8)),
        @('a mostly waiting run holds nobody', '0 0', @((E 'running' 9 'w' 10 20)), (E 'waiting' 0 'h' 5 8)),
        @('a heavy passer ahead holds a light run until it starts', '3 9', @((E 'running' 9 '' 8 12), (E 'running' 3 'hs' 3 9), (E 'waiting' 5 'hp' 3 8)), $me1),
        @('past its estimate a passer leaves the lane to a short run', '2 2', @((E 'running' 9 'h' 30 40), (E 'running' 3 's' 2 20), (E 'running' 3 's' 2 20)), (E 'waiting' 0 's' 1 2)),
        @('two heavy passers want one place between them', '2 3', @((E 'running' 9 'h' 30 40), (E 'running' 3 's' 2 3), (E 'running' 3 'hs' 3 20), (E 'waiting' 5 'hp' 2 8)), (E 'waiting' 0 'p' 2 8)),
        @('an estimate over the budget does not count', '10 10', @((E 'running' 9 'h' 30 10)), $me1),
        @('a heavy one that waits for the CPU holds no light run', '0 0', @((E 'waiting' 5 'hc' 10 20)), $me1))) {
        $got = Starts $c[2] $c[3]
        Check $c[0] ($got -eq $c[1]) "minutes after noon, by estimate and budget: $got, expected $($c[1])"
    }
    $a = Start-Wrapper 'psBig' @('-Job', 'psBig', '-Heavy', '-BudgetMinutes', '30', '-ExpectMinutes', '10', '-Run', (Q (Hold 'psBig')))
    $okA = Wait-Running 'psBig'
    $r = Finish (Start-Wrapper 'psWait' @('-Job', 'psWait', '-BudgetMinutes', '8', '-MaxWaitMinutes', '0.05', '-Run', (Q 'exit 0')))
    Release 'psBig'; $null = Finish $a
    Check 'a waiting run says its probable start' ($okA -and $r.Text -match 'WAITING .*/psBig .*; probable start \d\d:\d\d, or \d\d:\d\d if each run ahead uses its whole budget') $r.Text
    # The holder is dead by now, so this entry is made up: a heavy run ahead that waits for the CPU before it takes the lane.
    $f = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Format-ProbableStart' }, $true).Extent.Text
    . ([scriptblock]::Create($f))
    $w = E 'waiting' 5 'hp' 3 8; $w | Add-Member lane_wait $true
    $line = Format-ProbableStart @((E 'running' 9 '' 8 12), $w) $me1
    Check 'the line names a wait for a calmer CPU ahead' ($line -like '*, later if a run ahead still waits for a calmer CPU then') $line
    Check 'and so does one that gives up' ($r.Code -eq 75 -and $r.Text -match 'GAVE UP .*did not run; probable start \d\d:\d\d.*-Ticket') $r.Text
    }

    Check 'no entry left at the end' ((Entries) -eq 0) "$(Entries) entries left"
    if (Want 29) {
    # 29. (0.331.0) The -NormalPriority pass reads each member once, not at every pass, and judges an ID again after it left
    #     the run. The function is taken from the script and fed made-up members; the process is this test's own.
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$null, [ref]$null)
    $fn = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Set-NormalPriority' }, $true).Extent.Text
    ('Add-Type -TypeDefinition "public static class RunRegisterJob { public static int[] Ids; public static int[] Members(System.IntPtr j) { return Ids; } }"' + "`r`n" +
     '$script:runJob = [IntPtr]::Zero; $script:reads = 0; $script:said = 0; $script:asked = @()' + "`r`n" +
     'function Say($t) { $script:said++ }' + "`r`n" +
     'function Get-Process { param($Id, $ErrorAction) $script:reads++; $script:asked += ($Id -join "+"); foreach ($i in $Id) { [pscustomobject]@{ Id = $i; ProcessName = "postgres"; PriorityClass = "BelowNormal" } } }' + "`r`n" +
     $fn + "`r`n" + '$seen = @{}' + "`r`n" +
     'foreach ($step in @(@(7), @(7), @(7), @(7, 8), @(7, 8), @(8), @(7, 8), @())) { [RunRegisterJob]::Ids = [int[]]$step; Set-NormalPriority @("postgres") $seen }' + "`r`n" +
     'Write-Output "reads $script:reads said $script:said asked $($script:asked -join ",")"') | Set-Content -LiteralPath (Join-Path $work 'npunit.ps1') -Encoding ASCII
    $u = [string](& $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $work 'npunit.ps1') 2>&1)
    Check '-NormalPriority reads a member only until it is judged' ($u -match '^reads 3 ') $u
    Check '-NormalPriority judges a late member, and an ID that came back' ($u -match ' said 3 asked 7,8,7$') $u
    }
    $reachedEnd = $true
} finally {
    if ($mainDir) { $env:RUN_REGISTER_DIR = $mainDir }   # cases 27 and 28 point it at folders inside this one
    foreach ($bp in $script:burners) { Stop-Process -Id $bp.Id -Force -ErrorAction SilentlyContinue }
    foreach ($j in 'passH', 'passE', 'passA', 'passB', 'passC', 'lightA', 'lightC', 'heavyX', 'heavyY', 'heavyE', 'heavyF', 'budget', 'hard', 'spare', 'inner', 'prio', 'heavyG', 'shortH', 'heavyK', 'place', 'heavyL', 'waits', 'hHeavy', 'hKill', 'cpuA', 'cpuB', 'cpuL', 'cpuL2', 'cpuL3', 'cpuQ', 'psBig') { Release $j }   # never leave a run holding
    Stop-FakeServers
    Get-TestPings | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }   # case 24's ping, if it escaped; case 26's, on an error path
    Get-FakeDb | Stop-Process -Force -ErrorAction SilentlyContinue   # case 16's server, on an error path
    Start-Sleep -Seconds 2
    Remove-Item -LiteralPath $env:RUN_REGISTER_DIR -Recurse -Force -ErrorAction SilentlyContinue
    if ($savedParent) { $env:RUN_REGISTER_PARENT = $savedParent }
    Remove-Item Env:RUN_REGISTER_TEST_CPU -ErrorAction SilentlyContinue
}

$passed = @($results | Where-Object { $_ }).Count
$total = $results.Count + $script:notRun
if ($script:notRun -gt 0) { Write-Output ("{0}/{1} passed, {2} NOT RUN (this PC was too busy: run those cases again with -Case when the CPU is lower)" -f $passed, $total, $script:notRun) }
else { Write-Output ("{0}/{1} passed" -f $passed, $total) }
# A suite that stopped early is not a pass: every case must have run. (0.239.0) With -Case too: an error inside a case
# ended the suite with "0/0 passed" and exit 0.
if (-not $reachedEnd) { Write-Output 'FAIL [suite] an error stopped the suite before its last check'; exit 1 }
$expected = 142
if ($cases.Count -eq 0 -and $total -ne $expected) { Write-Output ("FAIL [suite] {0} of {1} checks were reached" -f $total, $expected); exit 1 }
if ($passed -ne $results.Count) { exit 1 }
if ($script:notRun -gt 0) { exit 2 }
exit 0
