# Run register - one list, per Windows user, of the test runs, builds and long jobs that agent sessions start, so that
# a run waits its turn instead of colliding with another session's heavy run.
#
# Why (0.223.0): on 2026-12-03 and 2026-12-04 several sessions on one PC (BE-HUB System, BE-terna Retail and others)
# started heavy test runs at the same time; each ran past its budget, and none could see the others' runs. The user
# asked for runs to be watched as a standard rule, in every packet. The work_while_waiting rule now starts a job of
# more than about a minute through this script, which records it, waits while a conflicting run is live, runs it
# within its budget, and removes the record.
#
# Run mode (Windows only):
#   powershell -NoProfile -ExecutionPolicy Bypass -File .claude/scripts/run_register.ps1 `
#     -Job "<label>" [-Heavy] [-NormalPriority "<name>,..."] [-BudgetMinutes N] [-ExpectMinutes N] [-MaxWaitMinutes 60] `
#     [-MostlyWaits] [-CalmWaitMinutes 10] [-HardBudget] [-Ticket <id>] -Run "<cmd.exe command line>" | -RunFile <path to a .ps1, .cmd or .bat>
#   -RunFile (0.262.0, S2026-12-15-6): a command with quotes, a redirect or PowerShell syntax goes in a script file, since
#   -Run reaches cmd.exe and loses them (2026-12-15: a PowerShell redirect, and pytest's -m "..." quotes, in two sessions
#   within an hour). A .ps1 runs under Windows PowerShell -NoProfile -ExecutionPolicy Bypass -Command, a .cmd or .bat through
#   cmd /d /c; exactly one of -Run and -RunFile, and any other extension, a missing file or a % in its path (cmd.exe
#   expands it even in quotes) is exit 64, nothing started. A .ps1 is called as try { & '<path>' } catch { exit 1 }; exit
#   $LASTEXITCODE, so the exit code is the script's own exit N, else its last program's, and 1 for a parse error or a
#   throw, after a RUN FILE ERROR line that says which (0.299.0): under -File a script ending without exit returned 0 after its test runner failed, and without the try a
#   script 5.1 cannot parse (PowerShell 7's &&) returned 0 (both measured in the 0.262.0 reviews).
#   1. Write a QUEUED line with every parameter (0.230.0: no log could say how a lost run was called; a nested call
#      puts them in its own first line, and a refused call prints none). Under the lock:
#      drop dead entries, write this run's entry (state "waiting").
#   2. Wait while another live entry conflicts: a "running" one, or a "waiting" one queued earlier, where this run or
#      that one is heavy (it holds most of the cores or memory while it runs). Two light runs never wait for each
#      other, except in the short lane, which has $ShortLanePlaces (2) places (one until 0.338.0). A short-lane run (0.230.0, S2026-12-09-14), a light run whose -BudgetMinutes
#      is at most $ShortLaneMinutes (3) and that is not -MostlyWaits, waits only while both places are taken and blocks only short runs. It starts beside any
#      heavy run, so a 1-to-9-second job no longer waits half an hour behind other sessions' heavy runs (2026-12-09:
#      three gave up). Its budget stop ends its own processes only; work it hands to a container or a running server
#      goes on (see step 4), so the lane bounds how many such runs overlap a heavy one, not what each one's work takes.
#      (0.334.0) A light run with a longer budget and -ExpectMinutes of at most 3 takes the lane by itself, with a SHORT LANE
#      line, when a heavy run holds it and a place is free; its budget stays. In the history of 27 and 28 December 2026, 19 of the
#      29 light runs that waited over 30 s expected at most 3 min: 83 min of waiting, and 8 of them gave up.
#      (0.338.0) A -Heavy run with -ExpectMinutes of at most 3 passes the same way, one heavy run in the lane at a time, after its
#      wait for a calmer CPU (below), which it then has while another run is still going (lane_wait in its entry, not calm_wait: nothing passes the runs behind it). In the history of 27 to 29 December 2026 eight such runs waited 1.0 h for 0.1 h of work.
#      One RUN-REGISTER: WAITING line per poll (30 s), so a watcher reading the log sees it grow. Behind
#      another run it ends with the probable start (0.341.0, Get-ProbableStart), worked out anew at every poll; so does GAVE UP. Past
#      -MaxWaitMinutes: a GAVE UP line, the entry is removed, exit 75, and the command never starts.
#      That line ends with a ticket (0.239.0, S2026-12-10-7): the same run (project folder, job label and kind) started
#      again with -Ticket <id> within $TicketMinutes (60) keeps its first queue time, so it waits ahead of runs that
#      arrived after it. A ticket works once. One that does not fit is said so, and the run queues as a new one.
#      A -MostlyWaits run (0.239.0) neither waits for another run nor holds one, whatever its length. It is for a run
#      during which THIS machine stays mostly idle (a remote test host, a deploy), so it needs a budget and excludes
#      -Heavy. A container or VM on this machine that computes is not one: it holds the CPU as a local run does.
#      (0.333.0) A -Heavy run that no other run holds back then waits for a calmer CPU: a first reading of 5 s, taken once
#      it is free to start, then one per poll, until the PC averaged under $CalmCpu (60) %. The wait ends -CalmWaitMinutes
#      (10; 0 = no such wait) by the clock after that first moment, or after half of -MaxWaitMinutes, and never later than -MaxWaitMinutes; then it
#      starts anyway with a CPU STILL HIGH line. While only a high CPU holds it, its entry says calm_wait and light runs
#      pass it and the heavy ones queued behind it (copies older than 0.333.0 still wait for it). After that it keeps its
#      place: a light run that passed holds it like any run, until that one ends or -MaxWaitMinutes is over.
#      2026-12-28: a suite started at about 90 % was stopped at its 8-minute budget; on a calm PC it took 56 s.
#   3. Mark the entry "running" and run the command through cmd /c (-RunFile: see above) with this script's output. -Heavy first lowers this
#      process to BelowNormal priority, so every process the command starts inherits it. -NormalPriority (0.226.0)
#      names processes of the run to set back to Normal as they appear (checked five times a second, so a fraction of
#      a second at BelowNormal first; one NORMAL PRIORITY line each): a server the run's own workers wait on with a timeout, such
#      as a throwaway test database, or a timed child named like the test runner (python), which raises the whole
#      run (0.275.0; RUN-REGISTER.md step 4). BE-HUB, 2026-12-07: a -Heavy run at 8 workers started its PostgreSQL under it,
#      and 7 of 1,882 tests timed out connecting (5 s); all passed at 2 workers. Cause unconfirmed. It needs the job
#      object (below); without one it says once that it was not applied. It applies without -Heavy too: a run nested
#      in a heavy one inherits BelowNormal from it (found in review).
#      (0.297.0) A -Heavy run first writes one MEMORY line: how much of the machine's commit limit (RAM plus page file) is
#      left, and how much RAM is free. Below $LowCommitGB (8) or a tenth of the limit, whichever is less, it is a MEMORY LOW line. It
#      only warns: the run starts either way. 2026-12-23: a BE-HUB test database died with Windows at about 93.5 of
#      95.7 GB committed (likely cause, not proven), and nothing in the run's log said so. The 8 is one project's own
#      limit, not a measured one. Memory that cannot be read is one "memory not read" line, never a stopped run.
#   4. -BudgetMinutes counts from STARTED, never from the wait: past it, the script stops the run's processes (the
#      members of its job object, see below; a reusable build server among them is left running), writes BUDGET STOP
#      with how long the stop took and how many WMI reads it made (0.234.2), and exits 124. The stop reads process
#      names without WMI, and reads every member's details through WMI only on a pass where a new member's name could be a build server's (VBCSCompiler, dotnet,
#      msbuild, java, javaw) or a server is already spared and new members appeared (0.223.6: each WMI read took
#      seconds on a loaded PC). After 30 s of passes (one WMI read can add up to 10 s) the stop gives up,
#      stops what is left once more, and says how many processes were still in the job: they end with the job when
#      this script exits, unless a build server was spared or the run is nested, in which case they keep running.
#      (0.333.0) At the budget a run gets half of it again, once, where the PC averaged $BusyCpu (80) % or more since STARTED (the run's own load counts too) and
#      the run's own processes used at least 3 s of processor time in the last minute: a BUDGET EXTENDED line, and the new
#      end in its entry. On 2026-12-28 11 runs were stopped at their budget, 22 % of all run time. Not with -HardBudget (a
#      caller whose own tool ends the call at a fixed time), not nested, not without the job object, which holds that figure.
#      Work in a container or a server that already ran is not in the job, so it does not count as the run's.
#   5. Always remove the entry, and stop the run's processes the same way if this script is interrupted while the
#      command runs; write ENDED with the wait and the run time, and what the run left running (0.299.0; it is not
#      stopped); exit with the command's own exit code.
#   Inside a registered run (RUN_REGISTER_PARENT is set, which this script sets for its command): no second entry,
#   no wait; the command runs at once, budget included. Without this a nested heavy run would wait on its own parent.
# List mode:  ... run_register.ps1 -List    -> one line per live entry; dead entries are removed. Exit 0.
# History mode (0.319.0): ... run_register.ps1 -History [-Days 7]    -> totals per project and per day of the runs that ended. Exit 0.
# Missing -Job, neither or both of -Run and -RunFile, a -RunFile refused as above, a budget or estimate that is not a number above zero, a -Heavy run with no -BudgetMinutes
# (0.230.0, S2026-12-09-15: one held every other session's run 22 to 23 min; a nested call is exempt, it runs inside
# its parent's budget), a -MostlyWaits run with -Heavy or with no -BudgetMinutes, or not Windows -> exit 64. An error of this script's own -> an ERROR line, exit 70 (0.239.0). (A parameter PowerShell cannot bind exits 1 before this runs.)
#
# An entry lives while its process (this script) does, checked by the PID and process start time in its file name,
# so a reused PID never keeps a dead entry alive. A script killed hard (not interrupted) leaves its entry until the
# next read removes it; its command stops with it, by the job object (0.223.2). Without a job object (the one line
# "no job object" says so), a stop reaches the cmd's process tree instead, and a hard kill leaves the command running.
#
# Entries: <temp folder>\agent_runs\<pid>-<start ticks>.json (RUN_REGISTER_DIR overrides the folder, for the tests).
# Each holds the project folder's name (never its full path, which can hold the user's login), the job label, heavy,
# pid, queued/started times, expected end, budget minutes, budget end, short lane (0.230.0), mostly waits (0.239.0) and
# state. A run that gave up leaves <id>.ticket there (project, job, kind, first queue time), removed when it is used or
# by a later run or give-up once it is $TicketMinutes old. history-<yyyy-MM>.tsv holds one line per ended run (0.319.0;
# Save-History below). Nothing else is written, and output never prints the folder's
# full path. ASCII only: Windows PowerShell 5.1 reads a BOM-less script as the ANSI code page.

param(
    [string]$Job,
    [switch]$Heavy,
    [string]$ExpectMinutes = '',
    [string]$BudgetMinutes = '',
    [double]$MaxWaitMinutes = 60,
    [string]$Run,
    [string]$RunFile = '',
    [string]$NormalPriority = '',
    [switch]$MostlyWaits,
    [double]$CalmWaitMinutes = 10,
    [switch]$HardBudget,
    [string]$Ticket = '',
    [switch]$List,
    [switch]$History,
    [string]$Days = '7',
    [double]$PollSeconds = 30
)

function Get-RegisterDir {
    if ($env:RUN_REGISTER_DIR) { $d = $env:RUN_REGISTER_DIR }
    else { $d = Join-Path ([System.IO.Path]::GetTempPath()) 'agent_runs' }
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    return $d
}
# The folder as printed: never the expanded path, which holds the user's login.
function Get-RegisterName { if ($env:RUN_REGISTER_DIR) { return 'RUN_REGISTER_DIR' } else { return '%TEMP%\agent_runs' } }

function Say([string]$text) {
    [Console]::Out.WriteLine('RUN-REGISTER: ' + $text)
    [Console]::Out.Flush()
}

function Get-Minutes([string]$s) {
    $v = 0.0
    if ($s -and [double]::TryParse($s, [System.Globalization.NumberStyles]::Float,
            [System.Globalization.CultureInfo]::InvariantCulture, [ref]$v) -and $v -gt 0) { return $v }
    return 0.0
}

# Is the process that wrote <pid>-<ticks>.json still the one running under that PID?
function Test-Live([int]$procId, [string]$ticks) {
    $p = $null
    try { $p = [System.Diagnostics.Process]::GetProcessById($procId) } catch { return $false }
    try { return ([string]$p.StartTime.ToUniversalTime().Ticks -eq $ticks) }
    catch {
        # start time unreadable (another integrity level): live only if it is a PowerShell, as this script is
        try { return (@('powershell', 'pwsh') -contains $p.ProcessName.ToLowerInvariant()) } catch { return $false }
    }
}

# Reads every entry; removes the dead ones and stray files. Call it under the lock.
function Read-Entries([string]$dir) {
    $live = @()
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        if ($f.Name -notmatch '^(\d+)-(\d+)\.json$') {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue; continue
        }
        if (-not (Test-Live ([int]$Matches[1]) $Matches[2])) {
            # (0.319.0) Its script was killed, so nobody else records it. Only what is really removed is recorded, once.
            $dead = $null
            try { $dead = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction Stop | ConvertFrom-Json } catch { }
            try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop } catch { continue }
            if ($dead -and $dead.queued) { Save-Lost $dir $dead }
            continue
        }
        # A live run's file that cannot be read now (a scanner holding it) is skipped this time, never deleted.
        $e = $null
        try { $e = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction Stop | ConvertFrom-Json } catch { $e = $null }
        if ($null -eq $e) { continue }
        $e | Add-Member -NotePropertyName file -NotePropertyValue $f.FullName -Force
        $live += $e
    }
    return $live
}

function Write-Entry($entry, [string]$path) {
    # Every read and write happens under the lock, so a plain write is never read half-done. Another program (a virus
    # scanner, an indexer) can still hold the file for a moment, as Read-Entries allows for: retry for up to 2 s before the
    # error stands (0.266.0; BE-terna Retail, 2026-12-16: one sharing violation here ended a run's wrapper under load).
    $text = $entry | ConvertTo-Json -Compress
    for ($try = 1; ; $try++) {
        try { Set-Content -LiteralPath $path -Value $text -Encoding ASCII -ErrorAction Stop; return }
        catch [System.IO.IOException] { if ($try -ge 10) { throw }; Start-Sleep -Milliseconds 200 }
    }
}

# This run's own entry. Retried for up to 1 s: one that another program holds would stay, and be recorded again as lost.
function Remove-Entry([string]$path) {
    for ($try = 1; $try -le 5 -and (Test-Path -LiteralPath $path); $try++) {
        if ($try -gt 1) { Start-Sleep -Milliseconds 250 }
        Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    }
}

# The lock: a named mutex in this Windows session, held only while the folder is read or written. Returns the mutex,
# or $null when it could not be taken in time (30 s, a history line 5); the caller then skips this round and never works unlocked. A test
# folder (RUN_REGISTER_DIR) gets a lock of its own, named after the folder, so live sessions never reach the tests.
function Enter-Lock([int]$waitMs = 30000) {
    $m = $null
    try {
        $lockName = 'agent_run_register'
        if ($env:RUN_REGISTER_DIR) { $lockName += '_' + ((Split-Path -Leaf $env:RUN_REGISTER_DIR) -replace '[^A-Za-z0-9_]', '_') }
        $m = New-Object System.Threading.Mutex($false, $lockName)
        try { if ($m.WaitOne($waitMs)) { return $m } } catch [System.Threading.AbandonedMutexException] { return $m }
    } catch { }
    if ($m) { $m.Dispose() }
    return $null
}
function Exit-Lock($m) { if ($m) { $m.ReleaseMutex(); $m.Dispose() } }

# The history (0.319.0, S2026-12-27-5). An entry goes when its run ends, so until then totals came from the sessions'
# logs, which miss a killed run and cannot tell a budget stop from a command that exits 124 itself. One line per run that
# queued: the times (local, with offset), project, job, kind, budget and estimate (minutes), waited and ran (seconds),
# exit code, outcome (ended, budget stop, gave up, interrupted, error, or lost: its script was killed, end unknown). A
# later version adds columns at the end only. Not .json: Read-Entries, older copies included, deletes a .json it does not
# know. A write that fails is one line in the output, never a failed run.
# (0.333.0) cpu_avg: the PC's average load in % while the run ran; extra_min: the minutes of extra time it got. Empty in
# lines of older copies, which read the longer lines as before.
$HistoryHeader = "queued`tstarted`tended`tproject`tjob`tkind`tbudget_min`texpect_min`twaited_s`tran_s`texit`toutcome`tcpu_avg`textra_min"
$HistoryMonths = 3      # whole months kept beside the current one

function Format-Stamp($t) { if ($t) { return ([datetime]$t).ToString('yyyy-MM-ddTHH:mm:sszzz', [System.Globalization.CultureInfo]::InvariantCulture) } else { return '' } }

function Get-Kind($e) {
    $k = 'light'
    if ($e.heavy) { $k = 'heavy' }
    if ($e.short_lane) { $k += ', short lane' }
    if ($e.mostly_waits) { $k += ', mostly waits' }
    return $k
}

# The repository's folder name, also from a worktree, whose .git is a file naming the main folder; else the folder's own.
function Get-Repository {
    $here = (Get-Location).Path
    try {
        for ($d = $here; $d; $d = Split-Path -Parent $d) {
            $g = Join-Path $d '.git'
            if (Test-Path -LiteralPath $g -PathType Container) { return (Split-Path -Leaf $d) }
            if (Test-Path -LiteralPath $g -PathType Leaf) {
                $to = ((Get-Content -LiteralPath $g -Raw -Encoding UTF8) -replace '^gitdir:\s*', '').Trim()
                $to = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($d, $to))     # git can write it relative to the .git file
                if ($to -match '^(.+)\\\.git\\worktrees\\') { return (Split-Path -Leaf $Matches[1]) }
                return (Split-Path -Leaf $d)
            }
        }
    } catch { }
    return (Split-Path -Leaf $here)
}

# Appends one line. Call it under the lock. Throws when it cannot, after $tries tries 0.2 s apart.
function Add-History([string]$dir, [string[]]$fields, [int]$tries) {
    $now = Get-Date
    $path = Join-Path $dir ('history-{0}.tsv' -f $now.ToString('yyyy-MM', [System.Globalization.CultureInfo]::InvariantCulture))
    $text = (@($fields | ForEach-Object { ([string]$_) -replace '[\x00-\x1f]+', ' ' }) -join "`t") + "`r`n"
    if (-not (Test-Path -LiteralPath $path)) {
        $text = $HistoryHeader + "`r`n" + $text
        $first = 'history-{0}.tsv' -f $now.AddDays(1 - $now.Day).AddMonths(-$HistoryMonths).ToString('yyyy-MM', [System.Globalization.CultureInfo]::InvariantCulture)
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter 'history-*.tsv' -File -ErrorAction SilentlyContinue)) {
            if ($f.Name -match '^history-\d{4}-\d\d\.tsv$' -and [string]::CompareOrdinal($f.Name, $first) -lt 0) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
        }
    }
    for ($try = 1; ; $try++) {
        try { [System.IO.File]::AppendAllText($path, $text, (New-Object System.Text.UTF8Encoding($false))); return }
        catch [System.IO.IOException] { if ($try -ge $tries) { throw }; Start-Sleep -Milliseconds 200 }
    }
}

# A run whose script was killed. Under the lock (Read-Entries calls it), and silent: it is another session's run. One try
# only: after a restart many dead entries come at once, and with the file held each retry would keep every session waiting.
function Save-Lost([string]$dir, $e) {
    try {
        $p = $e.repository; if (-not $p) { $p = $e.project }      # an entry of an older copy has no repository
        $from = $e.arrived; if (-not $from) { $from = $e.queued } # with a ticket, queued is an earlier start's, whose wait has a line
        $waited = ''
        if ($e.started) { $waited = [int][math]::Max(0, (([datetime]$e.started) - ([datetime]$from)).TotalSeconds) }
        Add-History $dir @((Format-Stamp $from), (Format-Stamp $e.started), '', $p, $e.job, (Get-Kind $e),
            $(if ($e.budget_minutes) { Format-Minutes ([double]$e.budget_minutes) }), $(if ($e.expect_minutes) { Format-Minutes ([double]$e.expect_minutes) }), $waited, '', '', 'lost') 1
    } catch { }
}

# This run's own line, whatever ended it. $began is null when the command never started.
function Save-History([string]$dir, $entry, [datetime]$queued, $began, [datetime]$end, $code, [string]$outcome) {
    try {
        $waited = $end - $queued; $ran = ''
        if ($began) { $waited = $began - $queued; $ran = [int][math]::Floor(($end - $began).TotalSeconds) }
        $m = Enter-Lock 5000
        if (-not $m) { throw 'the register''s lock stayed taken for 5 s' }
        try {
            Add-History $dir @((Format-Stamp $queued), (Format-Stamp $began), (Format-Stamp $end), $entry.repository, $entry.job, (Get-Kind $entry),
                $(if ($entry.budget_minutes) { Format-Minutes $entry.budget_minutes }), $(if ($entry.expect_minutes) { Format-Minutes $entry.expect_minutes }),
                [int][math]::Floor($waited.TotalSeconds), $ran, $code, $outcome,
                $(if ($script:cpuDuring -ge 0) { $script:cpuDuring }), $(if ($script:extraMinutes -gt 0) { Format-Minutes $script:extraMinutes })) 5
        } finally { Exit-Lock $m }
    } catch { Say ('history not written: {0}' -f ($_.Exception.Message -replace '\s+', ' ' -replace '[A-Za-z]:\\[^'']*\\', '')) }
}

# -History: totals per project and per day. A run counts on the day it ended (a lost one: started, else queued). "Runs"
# are those whose command started, lost ones included, whose run time is unknown and not in the hours.
function Show-History([string]$dir, [int]$days) {
    $files = @(Get-ChildItem -LiteralPath $dir -Filter 'history-*.tsv' -File -ErrorAction SilentlyContinue | Sort-Object Name)
    $from = (Get-Date).Date.AddDays(1 - $days)
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $rows = New-Object System.Collections.Generic.List[object]; $lines = New-Object System.Collections.Generic.List[string]
    $bad = 0; $oldest = $null
    $m = Enter-Lock
    if (-not $m) { Say "history not read: the register's lock stayed taken for 30 s"; return }
    try {
        foreach ($x in $files) {
            # The system's own message holds the full path, so it is not repeated.
            try { $lines.AddRange([string[]][System.IO.File]::ReadAllLines($x.FullName)) }
            catch { Say ('history not read: {0} (held by another program?); the totals below are without it' -f $x.Name) }
        }
    } finally { Exit-Lock $m }
    foreach ($line in $lines) {
        if (-not $line -or $line.StartsWith("queued`t")) { continue }
        $f = $line.Split("`t")
        $at = [datetime]::MinValue
        $when = $f[2]; if (-not $when) { $when = $f[1] }; if (-not $when) { $when = $f[0] }
        if ($f.Count -lt 12 -or -not [datetime]::TryParse($when, $inv, [System.Globalization.DateTimeStyles]::None, [ref]$at)) { $bad++; continue }
        if ($null -eq $oldest -or $at -lt $oldest) { $oldest = $at }
        if ($at -lt $from) { continue }
        $w = 0; $r = 0; $null = [int]::TryParse($f[8], [ref]$w); $null = [int]::TryParse($f[9], [ref]$r)
        $rows.Add([pscustomobject]@{ Project = $f[3]; Day = $at.ToString('yyyy-MM-dd', $inv); Started = [bool]$f[1]; Waited = $w; Ran = $r; Outcome = $f[11]; Extra = ($f.Count -gt 13 -and [bool]$f[13]) })
    }
    if ($bad -gt 0) { Say "$bad history line(s) could not be read and are not counted" }
    if ($null -eq $oldest -and $files.Count -gt 0) { Say 'no history line could be read'; return }
    if ($null -eq $oldest) { Say ('no history yet in {0}: no run has ended since this version came' -f (Get-RegisterName)); return }
    Say ('HISTORY {0} to {1}, {2} entries; the oldest kept is of {3}. Not in it: runs outside the register, and runs of projects whose copy is older than 0.319.0' -f
        $from.ToString('yyyy-MM-dd', $inv), (Get-Date).ToString('yyyy-MM-dd', $inv), $rows.Count, $oldest.ToString('yyyy-MM-dd', $inv))
    foreach ($by in 'Project', 'Day') {
        Say ('| {0} | Runs | Ran (h) | Waited (h) | Stopped at budget | Stopped (h) | Share of run time | Gave up | Lost | Interrupted or error | Got extra time (stopped all the same) |' -f $by)
        Say '|---|---|---|---|---|---|---|---|---|---|---|'
        $sets = @($rows | Group-Object $by | Sort-Object Name | ForEach-Object { , @($_.Name, @($_.Group)) })
        if ($by -eq 'Project' -and $sets.Count -gt 1) { $sets += , @('all', $rows.ToArray()) }
        foreach ($s in $sets) {
            $g = @($s[1]); $stop = @($g | Where-Object { $_.Outcome -eq 'budget stop' })
            $ran = 0; foreach ($x in $g) { $ran += $x.Ran }
            $wait = 0; foreach ($x in $g) { $wait += $x.Waited }
            $lost = 0; foreach ($x in $stop) { $lost += $x.Ran }
            $share = '-'; if ($ran -gt 0) { $share = ('{0} %' -f [int][math]::Round(100 * $lost / $ran)) }
            Say ('| {0} | {1} | {2} | {3} | {4} | {5} | {6} | {7} | {8} | {9} | {10} |' -f $s[0], @($g | Where-Object { $_.Started }).Count,
                ($ran / 3600).ToString('0.0', $inv), ($wait / 3600).ToString('0.0', $inv), $stop.Count, ($lost / 3600).ToString('0.0', $inv), $share,
                @($g | Where-Object { $_.Outcome -eq 'gave up' }).Count, @($g | Where-Object { $_.Outcome -eq 'lost' }).Count,
                @($g | Where-Object { 'interrupted', 'error' -contains $_.Outcome }).Count,
                ('{0} ({1})' -f @($g | Where-Object { $_.Extra }).Count, @($stop | Where-Object { $_.Extra }).Count))
        }
    }
}

function Format-Entry($e) {
    $kind = 'light'
    if ($e.heavy) { $kind = 'heavy' }
    $end = 'unknown'
    if ($e.expected_end) { $end = ([datetime]$e.expected_end).ToString('HH:mm') }
    $since = $e.queued
    if ($e.state -eq 'running' -and $e.started) { $since = $e.started }
    # 0.230.0: the budget too, so a waiting run sees the latest time its blocker can end. Appended after the old text.
    $more = ''
    if ($e.short_lane) { $more += ', short lane' }
    if ($e.mostly_waits) { $more += ', mostly waits' }
    if ($e.state -eq 'waiting' -and $e.calm_wait) { $more += ', waits only for a calmer CPU' }
    if ($e.budget_end) { $more += ', stops by ' + ([datetime]$e.budget_end).ToString('HH:mm') }
    elseif ($e.budget_minutes) { $more += ', budget ' + (Format-Minutes ([double]$e.budget_minutes)) + ' min' }
    return ('{0} {1}/{2} ({3}, pid {4}, since {5}, expected end {6}{7})' -f $e.state, $e.project, $e.job, $kind, $e.pid,
        ([datetime]$since).ToString('HH:mm'), $end, $more)
}

# (0.341.0) When a waiting run will probably start: the queue replayed from now, asking at each moment a run ends what the waiting loop in
# Invoke-RunRegister asks: change the two together. $others: the live entries but this one; $mine: this run's. Returns @(by the estimates, by
# the budgets), each a time or $null where a run ahead that holds this one has no known end. A run past its estimate counts to its budget.
# Left out: a wait for a calmer CPU, extra time, runs queued after this one.
function Get-ProbableStart($others, $mine, [datetime]$now) {
    $never = [datetime]::MaxValue; $mq = [datetime]$mine.queued
    $ahead = @($others | Where-Object { $_.state -eq 'waiting' -and ([datetime]$_.queued -lt $mq -or ([datetime]$_.queued -eq $mq -and [int]$_.pid -lt [int]$mine.pid)) } | Sort-Object { [datetime]$_.queued }, { [int]$_.pid })
    if (-not $mine.heavy) {     # a heavy run that waits only for the CPU, and the heavy ones behind it, hold no light run
        $free = @($ahead | Where-Object { $_.calm_wait } | Select-Object -First 1)
        if ($free.Count) { $fq = [datetime]$free[0].queued; $ahead = @($ahead | Where-Object { -not ($_.heavy -and [datetime]$_.queued -ge $fq) }) }
    }
    foreach ($by in 'estimate', 'budget') {
        $live = New-Object System.Collections.Generic.List[object]
        foreach ($o in @($others | Where-Object { $_.state -eq 'running' }) + @($ahead) + @($mine)) {
            $r = @{ heavy = [bool]$o.heavy; lane = [bool]$o.short_lane; short = ([bool]$o.short_lane -and $o.state -ne 'running'); pass = [bool]$o.may_pass; alone = [bool]$o.mostly_waits
                runs = ($o.state -eq 'running'); mine = $false; expect = $o.expect_minutes; budget = $o.budget_minutes; past = $never; end = $never }
            if ($r.runs) {
                if ($o.budget_end) { $r.end = [datetime]$o.budget_end }
                if ($o.expected_end) {
                    $x = [datetime]$o.expected_end
                    if ($by -eq 'estimate' -and $x -gt $now -and $x -lt $r.end) { $r.end = $x }
                    if ($o.budget_minutes -and [double]$o.budget_minutes -gt $ShortLaneMinutes) { $r.past = $x }     # Test-PastEstimate
                }
            }
            $live.Add($r)
        }
        $live[$live.Count - 1].mine = $true
        $at = $now; $found = $null
        while ($null -eq $found) {
            for ($i = $live.Count - 1; $i -ge 0; $i--) { if ($live[$i].runs -and $live[$i].end -le $at) { $live.RemoveAt($i) } }     # the list stays in queue order
            for ($i = 0; $i -lt $live.Count -and $null -eq $found; $i++) {
                $w = $live[$i]
                if ($w.runs) { continue }
                $held = $false; $inLane = 0; $takers = 0; $heavyTakers = 0
                for ($j = 0; $j -lt $live.Count; $j++) {
                    $o = $live[$j]
                    if ($j -eq $i -or (-not $o.runs -and $j -gt $i)) { continue }
                    if (-not ($w.alone -or $o.alone -or $w.lane -or $o.lane) -and ($w.heavy -or $o.heavy)) { $held = $true }
                    if ($o.lane -and -not ($o.runs -and $o.past -le $at)) { $inLane++ }
                    if ($o.lane -or ($o.pass -and -not $o.runs)) { $takers++; if ($o.heavy) { $heavyTakers++ } }
                }
                if ($w.short) { $held = ($inLane -ge $ShortLanePlaces) }
                if ($held -and $w.pass -and ($takers - [math]::Max(0, $heavyTakers - 1)) -lt $ShortLanePlaces -and -not ($w.heavy -and $heavyTakers -gt 0)) { $held = $false; $w.lane = $true }
                if ($held) { continue }
                if ($w.mine) { $found = $at; break }
                $w.runs = $true
                if ($w.budget) { $w.end = $at.AddMinutes([double]$w.budget) }
                if ($w.expect) {
                    $x = $at.AddMinutes([double]$w.expect)
                    if ($by -eq 'estimate' -and $x -lt $w.end) { $w.end = $x }
                    if ($w.budget -and [double]$w.budget -gt $ShortLaneMinutes) { $w.past = $x }
                }
            }
            if ($null -ne $found) { break }
            $next = $never     # the next moment anything changes: a run ends, or one in the lane passes its estimate
            foreach ($o in $live) {
                if (-not $o.runs) { continue }
                if ($o.end -lt $next) { $next = $o.end }
                if ($o.lane -and $o.past -gt $at -and $o.past -lt $next) { $next = $o.past }
            }
            if ($next -eq $never) { break }
            $at = $next
        }
        $found
    }
}

function Format-ProbableStart($others, $mine) {
    try {
        $t = @(Get-ProbableStart $others $mine (Get-Date))
        if (-not $t[0]) { return '; probable start unknown: a run ahead has no budget, and no estimate or is past it' }
        $text = '; probable start {0}' -f $t[0].ToString('HH:mm')
        if ($t[1] -and $t[1].ToString('HH:mm') -ne $t[0].ToString('HH:mm')) { $text += ', or {0} if each run ahead uses its whole budget' -f $t[1].ToString('HH:mm') }
        elseif (-not $t[1]) { $text += ', by the estimates only: a run ahead gave no budget' }
        $mq = [datetime]$mine.queued
        if (@($others | Where-Object { $_.state -eq 'waiting' -and ($_.lane_wait -or ($_.calm_wait -and $mine.heavy)) -and [datetime]$_.queued -le $mq }).Count) { $text += ', later if a run ahead still waits for a calmer CPU then' }
        return $text
    } catch { return '' }     # a line of information, never a reason to stop
}

function Test-PastEstimate($e) {
    # A run that took the lane by its estimate (its budget is over the lane's) and is still going after that estimate.
    return ($e.state -eq 'running' -and $e.budget_minutes -and [double]$e.budget_minutes -gt $ShortLaneMinutes -and $e.expected_end -and [datetime]$e.expected_end -lt (Get-Date))
}

function Format-Minutes([double]$v) { return [math]::Round($v, 3).ToString([System.Globalization.CultureInfo]::InvariantCulture) }

# Short lane (0.230.0, S2026-12-09-14): a light run whose budget is at most this many minutes runs beside heavy runs,
# $ShortLanePlaces of them at a time (0.338.0, S2026-12-28-16; one before). Since 0.334.0 a light run with a longer budget takes the lane by its
# estimate too, when a heavy run holds it, and since 0.338.0 a heavy one, when any run holds it. An estimate is not enforced, so past it such a run no longer holds the lane against a run with a short budget.
$ShortLaneMinutes = 3
$ShortLanePlaces = 2

# Tickets (0.239.0, S2026-12-10-7): a run that gave up lost its place, and started again it queued behind runs that came
# after it. A ticket file is written once, before its id is printed, and used only under the lock; removing expired ones
# needs none. It is UTF-8, so a label or folder with a letter outside ASCII still matches (found in review). Its
# extension is not .json, because Read-Entries (older copies included) deletes a .json file it does not recognise.
$TicketMinutes = 60

# Memory line (0.297.0): below this many GB left to commit, or a tenth of the limit if that is less, it says LOW.
$LowCommitGB = 8

function Remove-OldTickets([string]$dir) {
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.ticket' -File -ErrorAction SilentlyContinue)) {
        if (((Get-Date) - $f.LastWriteTime).TotalMinutes -gt $TicketMinutes) {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
        }
    }
}

# Returns the new ticket's id, or '' when it could not be written.
function New-Ticket([string]$dir, $entry) {
    Remove-OldTickets $dir
    $id = [guid]::NewGuid().ToString('N').Substring(0, 8)
    try {
        ([ordered]@{ project = $entry.project; job = $entry.job; heavy = $entry.heavy; short_lane = $entry.short_lane; mostly_waits = $entry.mostly_waits; queued = $entry.queued } |
            ConvertTo-Json -Compress) | Set-Content -LiteralPath (Join-Path $dir ($id + '.ticket')) -Encoding UTF8 -ErrorAction Stop
    } catch { return '' }
    return $id
}

# Under the lock: gives $entry the ticket's queue time and removes the ticket. Returns '' when it was used, else why not;
# a ticket that belongs to another run is left for that run.
function Use-Ticket([string]$dir, [string]$id, $entry) {
    if ($id -notmatch '^[0-9a-f]{8}$') { return 'it is not a ticket id' }   # it becomes part of a path
    $p = Join-Path $dir ($id + '.ticket')
    $f = Get-Item -LiteralPath $p -ErrorAction SilentlyContinue
    if (-not $f -or ((Get-Date) - $f.LastWriteTime).TotalMinutes -gt $TicketMinutes) { return ('it was used already, is older than {0} min, or never existed' -f $TicketMinutes) }
    try {
        $t = Get-Content -LiteralPath $p -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
        $first = [datetime]$t.queued     # a DateTime already under pwsh 7, a string under 5.1
    } catch { return 'it cannot be read' }
    if ($t.project -ne $entry.project -or $t.job -ne $entry.job -or [bool]$t.heavy -ne $entry.heavy -or
        [bool]$t.short_lane -ne $entry.short_lane -or [bool]$t.mostly_waits -ne $entry.mostly_waits) {
        return 'it belongs to another run (the project folder, the job label and the kind must be the same)'
    }
    $entry.queued = $first.ToString('o')
    Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    return ''
}

function Format-Span([timespan]$t) { return ('{0}m{1:00}s' -f [int][math]::Floor($t.TotalMinutes), $t.Seconds) }

# The run's job object (0.223.2, S2026-12-04-10). This script puts itself in a new Windows job before it starts the
# command, so the command and everything it starts are in the job from their first instruction. That gives:
# - a stop that reaches exactly the run's processes: the job's own member list, each re-checked as a member on an open
#   handle before it is stopped, never a parent-ID walk that a reused process ID can fool;
# - a command that cannot outlive this script killed hard (a tool timeout): the job is set to kill on close, and
#   Windows closes it when this process dies. Measured 2026-12-07 under Windows PowerShell 5.1 and PowerShell 7.
# At a normal end the kill-on-close flag is cleared first, so a build server the run left behind lives on, as before.
# A nested call (inside a registered run) makes its job without kill-on-close: its processes are already in the
# parent's job, which stops them, and a nested job that killed on close would take a server the parent's stop spared
# down with the nested wrapper the stop ended.
# Add-Type compiles the class at each run start (0.7 to 1.3 s measured under 5.1); -List never pays it.
# The handle is $script:runJob, never $script:job: PowerShell names ignore case, and that one is the -Job parameter.
$script:runJob = [IntPtr]::Zero
$jobSource = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class RunRegisterJob {
    [StructLayout(LayoutKind.Sequential)] struct Basic { public long a; public long b; public uint LimitFlags; public UIntPtr c; public UIntPtr d; public uint e; public UIntPtr f; public uint g; public uint h; }
    [StructLayout(LayoutKind.Sequential)] struct Io { public ulong a, b, c, d, e, f; }
    [StructLayout(LayoutKind.Sequential)] struct Extended { public Basic B; public Io I; public UIntPtr p, j, pp, jp; }
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr a, string n);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetInformationJobObject(IntPtr j, int c, ref Extended i, uint l);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr j, IntPtr p);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool QueryInformationJobObject(IntPtr j, int c, IntPtr i, uint l, IntPtr r);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool IsProcessInJob(IntPtr p, IntPtr j, out bool r);
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr OpenProcess(uint a, bool i, int id);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr p, uint code);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [StructLayout(LayoutKind.Sequential)] struct MemStatus { public uint Length; public uint Load; public ulong TotalPhys, AvailPhys, TotalPageFile, AvailPageFile, TotalVirtual, AvailVirtual, AvailExtended; }
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool GlobalMemoryStatusEx(ref MemStatus m);
    // Bytes left to commit, the commit limit, free RAM. "PageFile" is Windows' name for commit here: RAM plus page file.
    public static double[] Memory() {
        MemStatus m = new MemStatus(); m.Length = (uint)Marshal.SizeOf(typeof(MemStatus));
        if (!GlobalMemoryStatusEx(ref m)) throw new Win32Exception();
        return new double[] { m.AvailPageFile, m.TotalPageFile, m.AvailPhys };
    }
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    // The PC's idle and total processor time since it started; kernel time includes the idle time.
    public static long[] CpuTimes() {
        long i, k, u;
        if (!GetSystemTimes(out i, out k, out u)) throw new Win32Exception();
        return new long[] { i, k + u };
    }
    // Processor time in seconds of every process that is or was in the job, this script's own included.
    public static double CpuSeconds(IntPtr j) {
        IntPtr buf = Marshal.AllocHGlobal(48);
        try {
            if (!QueryInformationJobObject(j, 1, buf, 48, IntPtr.Zero)) throw new Win32Exception();
            return (Marshal.ReadInt64(buf, 0) + Marshal.ReadInt64(buf, 8)) / 1e7;
        } finally { Marshal.FreeHGlobal(buf); }
    }
    // A new job with this process in it; with killOnClose, Windows stops its processes when its last handle closes.
    public static IntPtr Enter(bool killOnClose) {
        IntPtr j = CreateJobObject(IntPtr.Zero, null);
        if (j == IntPtr.Zero) throw new Win32Exception();
        SetKillOnClose(j, killOnClose);
        if (!AssignProcessToJobObject(j, GetCurrentProcess())) { int e = Marshal.GetLastWin32Error(); CloseHandle(j); throw new Win32Exception(e); }
        return j;
    }
    public static void SetKillOnClose(IntPtr j, bool on) {
        // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE only. Never BREAKAWAY_OK (0x800, dropped in 0.265.0): with it, a native program
        // that Git Bash started left the job and outlived a budget stop that called the run stopped (2026-12-16: a ping
        // under bash, alive 75 s after BUDGET STOP; without the flag it was stopped, and bash, uv run and powershell still
        // started inside the job). Without it, a program that demands CREATE_BREAKAWAY_FROM_JOB fails to start instead; none
        // of those three did, and a failure to start is seen, where an escape was not.
        Extended x = new Extended(); x.B.LimitFlags = (on ? 0x2000u : 0u);
        if (!SetInformationJobObject(j, 9, ref x, (uint)Marshal.SizeOf(typeof(Extended)))) throw new Win32Exception();
    }
    public static int[] Members(IntPtr j) {
        int n = 4096; int size = 8 + IntPtr.Size * n;
        IntPtr buf = Marshal.AllocHGlobal(size);
        try {
            if (!QueryInformationJobObject(j, 3, buf, (uint)size, IntPtr.Zero)) throw new Win32Exception();
            int count = Marshal.ReadInt32(buf, 4);
            int[] ids = new int[count];
            for (int i = 0; i < count; i++) ids[i] = (int)Marshal.ReadIntPtr(buf, 8 + i * IntPtr.Size).ToInt64();
            return ids;
        } finally { Marshal.FreeHGlobal(buf); }
    }
    // Stops the process only if, on the handle just opened, it is still in this job: a reused ID never reaches another.
    public static bool Stop(IntPtr j, int id) {
        IntPtr h = OpenProcess(0x0001 | 0x1000, false, id);   // PROCESS_TERMINATE | PROCESS_QUERY_LIMITED_INFORMATION
        if (h == IntPtr.Zero) return false;
        try { bool inJob; return IsProcessInJob(h, j, out inJob) && inJob && TerminateProcess(h, 1); }
        finally { CloseHandle(h); }
    }
}
'@

# Reusable build servers a budget stop or an interrupt leaves running, so that another session's build using one does
# not fail; each ends itself once idle. Matched on process name and command line. Checked 2026-12-07 on .NET SDK
# 9.0.321: the C# compiler server ("dotnet exec ...\VBCSCompiler.dll"), and MSBuild reuse nodes ("... MSBuild.dll
# /nodemode:1 /nodeReuse:true"); a top-level build given -nodeReuse:true never carries /nodemode:, so it is not spared.
# VBCSCompiler.exe (the .NET Framework compiler server) and the Gradle daemon (GradleDaemon) are matched by name and
# were not observed here. A server missing from this list is stopped with the run. The name is checked as well, so a
# cmd or a script whose command line merely mentions a server is never spared.
function Test-SparedServer([string]$name, [string]$commandLine) {
    $n = ([string]$name).ToLowerInvariant()
    $c = ([string]$commandLine).ToLowerInvariant()
    if ($n -eq 'vbcscompiler.exe') { return $true }
    if ($n -eq 'dotnet.exe' -and $c.Contains('vbcscompiler.dll')) { return $true }
    if (@('dotnet.exe', 'msbuild.exe') -contains $n -and $c -match '[/-]nodemode:' -and $c -match '[/-]nodereuse:true') { return $true }
    if (@('java.exe', 'javaw.exe') -contains $n -and $c.Contains('gradledaemon')) { return $true }
    return $false
}

# The line a heavy run writes before it starts (0.297.0). Pure, so the tests can call it with any numbers.
function Format-Memory([double]$left, [double]$limit, [double]$ram) {
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $n = 'MEMORY {0}{1} of {2} GB left to commit, {3} GB RAM free'
    $low = ($left -lt [math]::Min($LowCommitGB * 1GB, $limit / 10))
    $tag = ''; if ($low) { $tag = 'LOW: ' }
    $text = $n -f $tag, ($left / 1GB).ToString('0.0', $inv), ($limit / 1GB).ToString('0.0', $inv), ($ram / 1GB).ToString('0.0', $inv)
    if ($low) { $text += '; this run, or a database or build beside it, can fail for lack of memory. The run starts anyway' }
    return $text
}
function Say-Memory {
    try {
        if (-not ('RunRegisterJob' -as [type])) { Add-Type -TypeDefinition $jobSource -ErrorAction Stop }
        $v = [RunRegisterJob]::Memory()
        Say (Format-Memory $v[0] $v[1] $v[2])
    } catch { Say ('memory not read: {0}' -f $_.Exception.Message) }
}

# (0.333.0) How busy this PC is, in %, between two readings; -1 when it cannot be read. For the tests only, and only with
# a register folder of their own: RUN_REGISTER_TEST_CPU names a file that holds the number instead.
$CalmCpu = 60; $BusyCpu = 80
$script:cpuDuring = -1; $script:extraMinutes = 0.0; $script:noExtra = ''
function Read-CpuTimes {
    try {
        if (-not ('RunRegisterJob' -as [type])) { Add-Type -TypeDefinition $jobSource -ErrorAction Stop }
        return , [RunRegisterJob]::CpuTimes()
    } catch { return $null }
}
function Test-MadeUpCpu { return [bool]($env:RUN_REGISTER_DIR -and $env:RUN_REGISTER_TEST_CPU) }
function Get-CpuBetween($from, $to) {
    if (Test-MadeUpCpu) {
        $n = 0
        if ([int]::TryParse("$(Get-Content -LiteralPath $env:RUN_REGISTER_TEST_CPU -Raw -ErrorAction SilentlyContinue)".Trim(), [ref]$n)) { return $n }
        return -1
    }
    if ($null -eq $from -or $null -eq $to -or $to[1] -le $from[1]) { return -1 }
    return [int][math]::Max(0, [math]::Min(100, [math]::Round(100 * (1 - ($to[0] - $from[0]) / ($to[1] - $from[1])))))
}

# Processor time of the run's own processes so far, without this script's; -1 when it cannot be read.
function Get-RunCpuSeconds {
    if ($script:runJob -eq [IntPtr]::Zero) { return -1.0 }
    try { return [RunRegisterJob]::CpuSeconds($script:runJob) - [System.Diagnostics.Process]::GetCurrentProcess().TotalProcessorTime.TotalSeconds } catch { return -1.0 }
}

# At the budget: the extra minutes this run gets, or 0. $work holds @(seconds since the start, processor seconds) pairs of
# the last minute, oldest first. 0.05 of a core is the 3 seconds in a minute, for a run shorter than a minute too.
function Get-ExtraMinutes([double]$budget, [int]$cpu, $work) {
    if ($HardBudget -or $env:RUN_REGISTER_PARENT -or $cpu -lt $BusyCpu -or $work.Count -lt 2) { return 0.0 }
    $a = $work[0]; $z = $work[$work.Count - 1]
    if ($a[1] -lt 0 -or $z[1] -lt 0 -or $z[0] -le $a[0] -or ($z[1] - $a[1]) -lt 0.05 * ($z[0] - $a[0])) {
        # (0.338.0) Said in the BUDGET STOP line: a run that worked and was refused could not be told from an idle one.
        $used = 'not read'; if ($a[1] -ge 0 -and $z[1] -ge 0) { $used = '{0} s' -f [math]::Round($z[1] - $a[1], 1).ToString([System.Globalization.CultureInfo]::InvariantCulture) }
        $script:noExtra = '; no extra time: its processor time in the last {0} s was {1}' -f [int]($z[0] - $a[0]), $used
        return 0.0
    }
    return $budget / 2
}

# Puts the run's new end in its entry, so that -List and a waiting run show it.
function Set-NewEnd([datetime]$end) {
    if (-not $script:myEntry) { return }
    $m = Enter-Lock 5000
    if (-not $m) { Say 'the new end is not in the register''s list: its lock stayed taken for 5 s'; return }
    try { $script:myEntry.budget_end = $end.ToString('o'); Write-Entry $script:myEntry $script:myPath }
    catch { Say ('the new end is not in the register''s list: {0}' -f $_.Exception.GetType().Name) }
    finally { Exit-Lock $m }
}

# Puts this script in a job of its own; on failure says so once, and the stop falls back to the process tree.
function Enter-Job([bool]$killOnClose) {
    try {
        if (-not ('RunRegisterJob' -as [type])) { Add-Type -TypeDefinition $jobSource -ErrorAction Stop }
        $script:runJob = [RunRegisterJob]::Enter($killOnClose)
    } catch {
        $script:runJob = [IntPtr]::Zero
        Say ('no job object ({0}); a stop reaches the process tree of the command instead' -f $_.Exception.Message)
    }
}

# At any end: clear kill-on-close, so what the stop spared (or a normal end left) outlives this script. Not after a
# stop that gave up with processes left and no server spared: those end with the job when this script exits.
$script:killAtExit = $false
$script:budgetStopped = $false   # a command can exit 124 itself, so the code does not tell
function Exit-Job {
    if ($script:runJob -ne [IntPtr]::Zero -and -not $script:killAtExit) {
        try { [RunRegisterJob]::SetKillOnClose($script:runJob, $false) } catch { }
    }
}

# -NormalPriority: sets each member of the run's job whose name is in $names (lower case, no .exe) to Normal, once,
# and says so. Each member is judged once, by its ID; an ID that a pass no longer finds is forgotten, so one Windows reuses
# for a new member (a postgres after a short-lived ping) is judged afresh. Only an ID reused between two passes, 0.2 s
# apart, would be missed. One whose priority cannot be set is not retried.
function Set-NormalPriority([string[]]$names, [hashtable]$seen) {
    try { $ids = @([RunRegisterJob]::Members($script:runJob) | Where-Object { $_ -ne $PID }) } catch { return }
    # (0.331.0) Get-Process reads only the members not judged yet. Asked for all of them at every pass, it was most of what a
    # waiting register cost: 1.3 s of CPU in 10 s beside a run of two processes, 0.1 s since.
    $live = @{}; foreach ($id in $ids) { $live[[int]$id] = $true }
    foreach ($k in @($seen.Keys)) { if (-not $live.ContainsKey($k)) { $seen.Remove($k) } }
    $new = @($live.Keys | Where-Object { -not $seen.ContainsKey($_) })
    if ($new.Count -eq 0) { return }
    foreach ($p in @(Get-Process -Id $new -ErrorAction SilentlyContinue)) {
        $seen[[int]$p.Id] = $true
        # (0.239.0) The name is null for a process that ended after Get-Process listed it: calling a method on it ended
        # the whole run (BE-HUB, 2026-12-14). Inside quotes a null is ''.
        if ($names -notcontains "$($p.ProcessName)".ToLowerInvariant()) { continue }
        $id = $p.Id
        try {
            $p.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal
            Say ('NORMAL PRIORITY {0} {1}' -f $p.ProcessName, $id)
        } catch { Say ('NORMAL PRIORITY not set on {0} {1}: {2}' -f $p.ProcessName, $id, $_.Exception.Message) }
    }
}

# How busy the PC was while the run ran, for its last line; '' when that was not read.
function Format-Busy {
    $t = ''
    if ($script:cpuDuring -ge 0) { $t = '; the PC averaged {0} % CPU' -f $script:cpuDuring }
    if ($script:extraMinutes -gt 0) { $t += '; {0} min of that were extra time' -f (Format-Minutes $script:extraMinutes) }
    return $t
}

# Runs the command and waits for it within the budget. Returns its exit code, or 124 at the budget.
function Invoke-Command-Within([double]$budget, [int]$parentId) {
    Enter-Job (-not $env:RUN_REGISTER_PARENT)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.UseShellExecute = $false
    $psi.FileName = $env:ComSpec
    if (-not $psi.FileName) { $psi.FileName = 'cmd.exe' }
    $psi.Arguments = '/d /s /c "' + $Run + '"'
    if ($script:runFileFull) {
        if ($script:runFileFull -match '(?i)\.ps1$') {
            $psi.FileName = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            # (0.299.0) The error is said before the exit: until then the catch dropped it, and a run file that failed right
            # after starting four test processes left only "exit 1" in the log (Repo-Atlas, 2026-12-25). The inner try keeps
            # exit 1 where the output is closed. One line: a parse error's own message is several, its path in full first,
            # so its reason is taken alone. No double quotes in it: it is part of a quoted argument.
            $sayError = 'try { $e = $_; $i = $e.InvocationInfo; $w = ''''; $m = $e.Exception.Message; if ($e.Exception.Errors) { $m = @($e.Exception.Errors)[0].Message }; if ($i -and $i.ScriptName) { $w = '' in '' + (Split-Path $i.ScriptName -Leaf) + '' line '' + $i.ScriptLineNumber }; ' +
                '[Console]::Out.WriteLine(''RUN-REGISTER: RUN FILE ERROR'' + $w + '': '' + ($m -replace ''\s+'', '' '')) } catch { }; '
            $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -Command "try { & ''' + ($script:runFileFull -replace "'", "''") + ''' } catch { ' + $sayError + 'exit 1 }; exit $LASTEXITCODE"'
        } else {
            $psi.Arguments = '/d /s /c ""' + $script:runFileFull + '""'
        }
    }
    $psi.EnvironmentVariables['RUN_REGISTER_PARENT'] = [string]$parentId
    # (0.232.0) cmd.exe looks in the working folder before PATH for a bare program name, so a planted python.cmd
    # would run in place of python under a pre-allowed command. This makes it search PATH only; a program in the
    # working folder is named with .\ instead.
    $psi.EnvironmentVariables['NoDefaultCurrentDirectoryInExePath'] = '1'
    $script:child = [System.Diagnostics.Process]::Start($psi)
    $started = Get-Date
    $raise = @()
    if ($NormalPriority) {
        $raise = @($NormalPriority -split ',' | ForEach-Object { ($_.Trim() -replace '(?i)\.exe$', '').ToLowerInvariant() } | Where-Object { $_ })
        if ($raise.Count -gt 0 -and $script:runJob -eq [IntPtr]::Zero) {
            Say '-NormalPriority not applied: no job object'
            $raise = @()
        }
    }
    $seen = @{}
    $limit = $budget; $cpuFrom = Read-CpuTimes; $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $work = New-Object System.Collections.Generic.List[object]; $work.Add(@(0.0, (Get-RunCpuSeconds)))
    while (-not $script:child.WaitForExit($(if ($raise.Count -gt 0) { 200 } else { 1000 }))) {
        if ($raise.Count -gt 0) { Set-NormalPriority $raise $seen }
        $at = $clock.Elapsed.TotalSeconds
        $due = ($budget -gt 0 -and ((Get-Date) - $started).TotalMinutes -ge $limit)
        if ($budget -gt 0 -and ($due -or $at - $work[$work.Count - 1][0] -ge 5)) {
            $work.Add(@($at, (Get-RunCpuSeconds)))
            while ($work.Count -gt 2 -and $at - $work[1][0] -ge 60) { $work.RemoveAt(0) }   # the last minute, at least
        }
        if ($due) {
            $script:cpuDuring = Get-CpuBetween $cpuFrom (Read-CpuTimes)
            $extra = 0.0; if ($limit -eq $budget) { $extra = Get-ExtraMinutes $budget $script:cpuDuring $work }
            if ($extra -gt 0) {
                $limit += $extra; $script:extraMinutes = $extra; $newEnd = $started.AddMinutes($limit)
                Say ('BUDGET EXTENDED {0} {1} by {2} min, once: the PC averaged {3} % CPU and the run is still working ({4} s of processor time in the last {5} s); it stops by {6}' -f
                    (Get-Date).ToString('HH:mm:ss'), $Job, (Format-Minutes $extra), $script:cpuDuring, [int]($work[$work.Count - 1][1] - $work[0][1]), [int]($at - $work[0][0]), $newEnd.ToString('HH:mm:ss'))
                Set-NewEnd $newEnd
                continue
            }
            $how = Stop-ChildTree
            $script:budgetStopped = $true
            Say ('BUDGET STOP {0} {1} after {2} min; {3}{4}' -f (Get-Date).ToString('HH:mm:ss'), $Job, (Format-Minutes $limit), $how, ((Format-Busy) + $script:noExtra))
            return 124
        }
    }
    $script:child.WaitForExit()
    $script:cpuDuring = Get-CpuBetween $cpuFrom (Read-CpuTimes)
    return $script:child.ExitCode
}

# (0.299.0) What a run whose command has ended left running, for the ENDED line; '' when nothing. It stops nothing: a
# server may be meant to stay. Until then ENDED said nothing, and four test processes held the CPU for about 8 minutes
# while the register showed no live run (Repo-Atlas, 2026-12-25). Left out: conhost, and what a budget stop spares too,
# a known build server and what it started. A process on its way out can stay listed for a moment, so what is seen is
# looked at again for up to 2 s. Parents and command lines, read through WMI (up to 10 s), only where a name could be a
# build server's; unread, all but the compiler server is named. Members that cannot be listed are said, never "nothing".
function Get-Leftovers {
    if ($script:runJob -eq [IntPtr]::Zero) { return '; what it left running was not checked (no job object)' }
    $left = @()
    for ($try = 0; $try -lt 5; $try++) {
        if ($try -gt 0) { Start-Sleep -Milliseconds 500 }
        try { $ids = @([RunRegisterJob]::Members($script:runJob) | Where-Object { $_ -ne $PID }) }
        catch { return '; what it left running was not checked (its process list could not be read)' }
        $all = @()
        foreach ($id in $ids) {
            try { $n = [System.Diagnostics.Process]::GetProcessById([int]$id).ProcessName } catch { continue }
            if ($n -and $n -ne 'conhost') { $all += [pscustomobject]@{ Id = [int]$id; Name = $n } }
        }
        $left = @($all | Where-Object { $_.Name -ne 'vbcscompiler' })
        if ($left.Count -eq 0) { return '' }
    }
    if (@($all | Where-Object { @('vbcscompiler', 'dotnet', 'msbuild', 'java', 'javaw') -contains $_.Name }).Count -gt 0) {
        try {
            $query = @{ ClassName = 'Win32_Process'; Property = @('ProcessId', 'ParentProcessId', 'Name', 'CommandLine'); OperationTimeoutSec = 10; ErrorAction = 'Stop' }
            if ($all.Count -le 50) { $query.Filter = (@($all | ForEach-Object { 'ProcessId=' + $_.Id }) -join ' OR ') }
            $rows = @(Get-CimInstance @query | Where-Object { $ids -contains $_.ProcessId })
            $keep = @{}
            foreach ($r in $rows) { if (Test-SparedServer $r.Name $r.CommandLine) { $keep[[int]$r.ProcessId] = $true } }
            do {
                $grew = $false
                foreach ($r in $rows) {
                    if (-not $keep[[int]$r.ProcessId] -and $keep[[int]$r.ParentProcessId]) { $keep[[int]$r.ProcessId] = $true; $grew = $true }
                }
            } while ($grew)
            $left = @($left | Where-Object { -not $keep[$_.Id] })
        } catch { }
        if ($left.Count -eq 0) { return '' }
    }
    $names = (@($left | Select-Object -First 5 | ForEach-Object { '{0} {1}' -f $_.Name, $_.Id }) -join ', ')
    if ($left.Count -gt 5) { $names += ', ...' }
    return ('; STILL RUNNING: {0} process(es) this run started ({1}), no longer listed here or held to its budget' -f $left.Count, $names)
}

# Stops the run's processes while its command still runs (a budget stop, an interrupt), never this script, and returns
# what it did, for the BUDGET STOP line. Once the command has ended it stops nothing: what the run left (a build
# server) lives on, as it always did. With the job: every member but this script, a spared server and what a spared
# server started (a reuse node may be running a tool for another session's build). Without a job, or when its member
# list cannot be read: the process tree of the command's cmd (taskkill /T), the 0.223.1 behaviour, servers included.
function Stop-ChildTree {
    if (-not $script:child -or $script:child.HasExited) { return 'the command had already ended' }
    $ids = $null
    if ($script:runJob -ne [IntPtr]::Zero) {
        try { $ids = @([RunRegisterJob]::Members($script:runJob) | Where-Object { $_ -ne $PID }) } catch { $ids = $null }
    }
    if ($null -eq $ids) {
        & taskkill.exe /T /F /PID $script:child.Id 2>&1 | Out-Null
        return 'the process tree of its command was stopped (no job object, or its member list unreadable)'
    }
    # Passes until no member is left but this script and the spared: a process the run starts while a stop is under way
    # is in the job too, and the next pass reaches it. Names come from the process list, which is quick; parent and
    # command line come from WMI (CIM), which took 1.3 to 5 s per call on a loaded PC (2026-12-07), so they are read
    # only on a pass where a member's name could be a server's, with a 10 s limit. No new pass starts after 30 s.
    # (0.307.2, S2026-12-25-6) Time is the only limit: until then 20 passes were one too, and on a loaded PC a stop gave
    # up after 7.6 s with one process left, most likely one already stopped and still closing.
    $info = @{}; $readOk = $true; $cimReads = 0
    $stopped = @{}; $keep = @{}; $done = $false
    $candidates = @('vbcscompiler.exe', 'dotnet.exe', 'msbuild.exe', 'java.exe', 'javaw.exe')
    $stopClock = [System.Diagnostics.Stopwatch]::StartNew()   # not Get-Date: a clock set back would extend the only limit
    for ($pass = 0; ; $pass++) {
        if ($pass -gt 0) {
            if ($stopClock.Elapsed.TotalSeconds -ge 30) { break }
            try { $ids = @([RunRegisterJob]::Members($script:runJob) | Where-Object { $_ -ne $PID }) } catch { break }
        }
        # Details of a process that left the job are dropped, so an ID reused by a new member is read afresh.
        $member = @{}; foreach ($id in $ids) { $member[[int]$id] = $true }
        foreach ($k in @($info.Keys)) { if (-not $member[[int]$k]) { $info.Remove($k) } }
        $new = @($ids | Where-Object { -not $info.ContainsKey([int]$_) })
        $needCim = @()
        foreach ($id in $new) {
            $n = ''
            try { $n = [System.Diagnostics.Process]::GetProcessById([int]$id).ProcessName + '.exe' } catch { }
            $info[[int]$id] = @{ Name = $n; CommandLine = ''; ParentProcessId = 0 }
            if ($candidates -contains $n.ToLowerInvariant()) { $needCim += $id }
        }
        # A server's descendants are spared too, which needs every member's parent: when a member could be a server, or
        # a server is already spared and new members appeared, read all members' details, not only the candidates'.
        # A read that fails (or passes its 10 s limit) decides nothing: every member new in this pass is held, neither
        # stopped nor spared, and read again on the next, so a slow read stops neither a dotnet or msbuild server nor
        # what one started. A VBCSCompiler.exe is spared by its name alone, so it is not held. Never read, the held are
        # stopped at the give-up below.
        $hold = @{}
        if ($needCim.Count -gt 0 -or ($keep.Count -gt 0 -and $new.Count -gt 0)) {
            $cimReads++
            try {
                $query = @{ ClassName = 'Win32_Process'; Property = @('ProcessId', 'ParentProcessId', 'Name', 'CommandLine'); OperationTimeoutSec = 10; ErrorAction = 'Stop' }
                if ($ids.Count -le 50) { $query.Filter = (@($ids | ForEach-Object { 'ProcessId=' + $_ }) -join ' OR ') }
                foreach ($p in @(Get-CimInstance @query)) {
                    if ($member[[int]$p.ProcessId]) {
                        $info[[int]$p.ProcessId] = @{ Name = $p.Name; CommandLine = $p.CommandLine; ParentProcessId = $p.ParentProcessId; Cim = $true }
                    }
                }
            } catch {
                $readOk = $false
                foreach ($id in $new) {
                    if ($info[[int]$id].Name -ne 'vbcscompiler.exe') { $hold[[int]$id] = $true; $info.Remove([int]$id) }
                }
            }
        }
        # Spared: each server, then every member whose parent, also a member, is spared. Parent IDs are trusted only
        # between members, which are all alive in this job, so a reused ID cannot add an outsider.
        $keep = @{}
        foreach ($id in $ids) { $p = $info[[int]$id]; if ($p -and (Test-SparedServer $p.Name $p.CommandLine)) { $keep[[int]$id] = $true } }
        $grew = $true
        while ($grew) {
            $grew = $false
            foreach ($id in $ids) {
                $p = $info[[int]$id]
                if ($p -and -not $keep[[int]$id] -and $member[[int]$p.ParentProcessId] -and $keep[[int]$p.ParentProcessId]) {
                    $keep[[int]$id] = $true; $grew = $true
                }
            }
        }
        $keep.Remove([int]$script:child.Id)   # the command's own cmd is never spared
        $left = @($ids | Where-Object { -not $keep[[int]$_] -and -not $hold[[int]$_] })
        if ($left.Count -eq 0 -and $hold.Count -eq 0) { $done = $true; break }
        foreach ($id in $left) { if ([RunRegisterJob]::Stop($script:runJob, [int]$id)) { $stopped[[int]$id] = $true } }
        # After a failed WMI read, a longer pause: with no pass limit, a read that fails at once would repeat for 30 s.
        if ($hold.Count -gt 0) { Start-Sleep -Milliseconds 1000 } else { Start-Sleep -Milliseconds 100 }
    }
    $spared = $keep.Count
    # The command's own cmd is never spared; make sure it is down even if the list missed it.
    if (-not $script:child.HasExited) { try { $script:child.Kill() } catch { } }
    $null = $script:child.WaitForExit(5000)
    $note = ''
    if (-not $readOk) { $note = ' (process details unreadable at times, so a server could be missed)' }
    if (-not $done) {
        # Gave up (30 s): one last stop of what is left, now that the command's cmd is down.
        $rest = @()
        try { $rest = @([RunRegisterJob]::Members($script:runJob) | Where-Object { $_ -ne $PID -and -not $keep[[int]$_] }) } catch { }
        foreach ($id in $rest) { if ([RunRegisterJob]::Stop($script:runJob, [int]$id)) { $stopped[[int]$id] = $true } }
        Start-Sleep -Milliseconds 500   # a process just stopped can stay listed for a moment
        $remaining = 0
        try { $remaining = @([RunRegisterJob]::Members($script:runJob) | Where-Object { $_ -ne $PID -and -not $keep[[int]$_] }).Count } catch { }
        # A nested run's job has no kill-on-close (Enter-Job), so nothing ends what is left there at exit.
        if ($remaining -gt 0 -and $keep.Count -eq 0 -and -not $env:RUN_REGISTER_PARENT) {
            $script:killAtExit = $true
            $note += ('; {0} still in the job when the stop gave up, ended with the job when this script exits' -f $remaining)
        } elseif ($remaining -gt 0) {
            $note += ('; {0} still in the job when the stop gave up, left running' -f $remaining)
        }
    }
    # (0.234.2) The WMI read count too: the tests check the quick path by it, not by a time a shared PC can stretch.
    return ('{0} of its processes were stopped; {1} build server process(es) left running{2}; the stop took {3} s, {4} WMI read(s)' -f
        $stopped.Count, $spared, $note,
        $stopClock.Elapsed.TotalSeconds.ToString('0.0', [System.Globalization.CultureInfo]::InvariantCulture), $cimReads)
}

function Invoke-RunRegister {
    if ($env:OS -ne 'Windows_NT') { Say 'the run register runs on Windows only'; return 64 }
    $dir = Get-RegisterDir
    $name = Get-RegisterName

    if ($List) {
        $m = Enter-Lock
        if (-not $m) { Say "not read: the register's lock stayed taken for 30 s"; return 0 }
        try { $entries = @(Read-Entries $dir) } finally { Exit-Lock $m }
        if ($entries.Count -eq 0) { Say "no live runs in $name (runs started without the register are not listed)"; return 0 }
        Say ("{0} live run(s) in {1}" -f $entries.Count, $name)
        foreach ($e in ($entries | Sort-Object queued)) { Say (Format-Entry $e) }
        return 0
    }
    if ($History) {
        if ($Days -notmatch '^\s*[1-9]\d{0,2}\s*$') { Say ('-Days "{0}" is not a whole number from 1 to 999' -f $Days); return 64 }
        Show-History $dir ([int]$Days)
        return 0
    }

    if (-not $Job -or (-not $Run -and -not $RunFile)) {
        Say 'usage: -Job "<label>" [-Heavy] [-NormalPriority "<name>,..."] [-BudgetMinutes N] [-ExpectMinutes N] [-MaxWaitMinutes 60] [-MostlyWaits] [-CalmWaitMinutes 10] [-HardBudget] [-Ticket <id>] -Run "<command line>" | -RunFile <.ps1, .cmd or .bat> | -List | -History [-Days 7]'
        return 64
    }
    $script:runFileFull = ''
    if ($RunFile) {
        if ($Run) { Say ('give -Run or -RunFile, not both; {0} did not start' -f $Job); return 64 }
        if ($RunFile -notmatch '(?i)\.(ps1|cmd|bat)$') {
            Say ('-RunFile takes a .ps1, .cmd or .bat file, not "{0}"; {1} did not start' -f (Split-Path $RunFile -Leaf), $Job); return 64
        }
        if (-not (Test-Path -LiteralPath $RunFile -PathType Leaf)) {
            Say ('-RunFile "{0}" does not exist; {1} did not start' -f (Split-Path $RunFile -Leaf), $Job); return 64
        }
        $script:runFileFull = (Resolve-Path -LiteralPath $RunFile).ProviderPath
        if ($script:runFileFull.Contains('%')) {
            Say ('-RunFile path has a %, which cmd.exe expands; {0} did not start' -f $Job); return 64
        }
    }
    # A value that does not read as minutes is an error, never a silent "no budget". Zero too (0.223.1): it read as a
    # number and then ran with no budget; leaving the argument out is the way to ask for none.
    foreach ($pair in @(@('-BudgetMinutes', $BudgetMinutes), @('-ExpectMinutes', $ExpectMinutes))) {
        if ($pair[1] -and $pair[1] -notmatch '^\s*\d+(\.\d+)?\s*$') {
            Say ('{0} "{1}" is not a number of minutes (use a point: 7.5)' -f $pair[0], $pair[1]); return 64
        }
        if ($pair[1] -and (Get-Minutes $pair[1]) -le 0) {
            Say ('{0} "{1}" is not above zero; leave the argument out for none' -f $pair[0], $pair[1]); return 64
        }
    }
    $budget = Get-Minutes $BudgetMinutes
    $expect = Get-Minutes $ExpectMinutes
    $short = (-not $Heavy) -and (-not $MostlyWaits) -and $budget -gt 0 -and $budget -le $ShortLaneMinutes
    $mayPass = (-not $MostlyWaits) -and (-not $short) -and $budget -gt 0 -and $expect -gt 0 -and $expect -le $ShortLaneMinutes
    $me = [System.Diagnostics.Process]::GetCurrentProcess()
    $script:child = $null

    # Every parameter on the run's first line (0.230.0): the logs of 2026-12-09 could not say what a lost run passed.
    $kind = 'light'
    if ($Heavy) { $kind = 'heavy' }
    if ($short) { $kind += ', short lane' }
    if ($MostlyWaits) { $kind += ', mostly waits' }
    $b = 'none'; if ($budget -gt 0) { $b = (Format-Minutes $budget) + ' min' }
    $x = 'none'; if ($expect -gt 0) { $x = (Format-Minutes $expect) + ' min' }
    $params = '{0}, budget {1}, expect {2}, max wait {3} min' -f $kind, $b, $x, (Format-Minutes $MaxWaitMinutes)
    if ($Heavy -and $CalmWaitMinutes -gt 0) { $params += ', CPU wait {0} min' -f (Format-Minutes $CalmWaitMinutes) }
    if ($HardBudget) { $params += ', hard budget' }
    if ($script:runFileFull) { $params += ', run file ' + (Split-Path $script:runFileFull -Leaf) }

    if ($env:RUN_REGISTER_PARENT) {
        Say ('inside the registered run of pid {0}: {1} runs now, with no entry of its own ({2})' -f $env:RUN_REGISTER_PARENT, $Job, $params)
        if ($Heavy) { Say-Memory }
        try { return (Invoke-Command-Within $budget $me.Id) } finally { $null = Stop-ChildTree; Exit-Job }
    }

    # A heavy run holds every other session's run while it lasts, so it must say when it will stop (0.230.0,
    # S2026-12-09-15). Checked after the nested case, which runs inside its parent's budget.
    if ($Heavy -and $budget -le 0) {
        Say ('-Heavy needs -BudgetMinutes: a heavy run holds every other run on this machine while it lasts, so it must stop by a known time. Pass the run''s budget; {0} did not start' -f $Job)
        return 64
    }
    # (0.239.0) It holds nobody and waits for nobody, so only its budget bounds how long it runs beside heavy ones.
    if ($MostlyWaits -and ($Heavy -or $budget -le 0)) {
        Say ('-MostlyWaits needs -BudgetMinutes and excludes -Heavy: it is for a run during which this machine stays mostly idle; {0} did not start' -f $Job)
        return 64
    }
    Say ('QUEUED {0} {1}: {2}' -f (Get-Date).ToString('HH:mm:ss'), $Job, $params)

    $ticks = $me.StartTime.ToUniversalTime().Ticks
    $path = Join-Path $dir ('{0}-{1}.json' -f $me.Id, $ticks)
    $queued = Get-Date
    $entry = [ordered]@{
        project      = (Split-Path -Leaf (Get-Location).Path)
        job          = $Job
        heavy        = [bool]$Heavy
        pid          = $me.Id
        queued       = $queued.ToString('o')
        arrived      = $queued.ToString('o')     # this start's own time: a ticket moves queued back
        started      = $null
        expected_end = $null
        repository   = (Get-Repository)     # project stays the folder's own name: tickets and the agent watcher match on it
        expect_minutes = $null
        budget_minutes = $null
        budget_end   = $null
        short_lane   = [bool]$short
        mostly_waits = [bool]$MostlyWaits
        calm_wait    = $false
        lane_wait    = $false     # (0.338.0) a short heavy run waiting for the CPU before it takes a place: it keeps none meanwhile
        may_pass     = [bool]$mayPass     # (0.334.0) would take a free place in the short lane when another run holds it
        state       = 'waiting'
    }
    if ($budget -gt 0) { $entry.budget_minutes = $budget }
    if ($expect -gt 0) { $entry.expect_minutes = $expect }
    $began = $null; $end = $null; $code = ''; $saved = $false; $outcome = 'interrupted'     # what the history says unless a line below knows better
    try {
        $deadline = $queued.AddMinutes($MaxWaitMinutes)
        $written = $false
        # The wait for a calmer CPU (heavy runs, 0.333.0). $calm: '' = nothing to wait for, 'read' = no reading yet, 'high'.
        # $cpuFrom is dropped whenever another run holds this one: a reading over that time would be that run's load.
        # $calmClock starts when nothing but the CPU holds this run and is never stopped, so light runs that pass it one
        # after the other cannot stretch the wait.
        $watchCpu = ($Heavy -and -not $MostlyWaits -and $CalmWaitMinutes -gt 0)
        $calmLimit = [math]::Min($CalmWaitMinutes, $MaxWaitMinutes / 2) * 60
        $cpuFrom = $null; if ($watchCpu) { $cpuFrom = Read-CpuTimes }
        $cpuAge = [System.Diagnostics.Stopwatch]::StartNew(); $calmClock = New-Object System.Diagnostics.Stopwatch
        $cpu = -1; $stillHigh = $false
        $firstRead = [math]::Min(5, $PollSeconds)
        while ($true) {
            $blocker = $null; $calm = ''; $seen = $null
            if ($watchCpu) {
                if ((Test-MadeUpCpu) -or ($cpuFrom -and $cpuAge.Elapsed.TotalSeconds -ge $firstRead - 0.1)) {
                    $now = Read-CpuTimes; $cpu = Get-CpuBetween $cpuFrom $now; $cpuFrom = $now; $cpuAge.Restart()
                    if ($cpu -lt 0) { $watchCpu = $false; Say 'CPU not read; the run does not wait for a calmer one' }
                    elseif ($cpu -ge $CalmCpu) { $calm = 'high' }
                } else {
                    $calm = 'read'
                    if (-not $cpuFrom) {
                        $cpuFrom = Read-CpuTimes; $cpuAge.Restart()
                        if (-not $cpuFrom) { $watchCpu = $false; $calm = ''; Say 'CPU not read; the run does not wait for a calmer one' }
                    }
                }
                if ($calm -and ($calmClock.Elapsed.TotalSeconds -ge $calmLimit -or (Get-Date) -ge $deadline)) {
                    if ($cpu -lt 0) { Say 'CPU WAIT OVER with no reading since another run held this one; it no longer waits for a calmer CPU' }
                    $watchCpu = $false; $stillHigh = ($cpu -ge $CalmCpu); $calm = '' }
            }
            $m = Enter-Lock
            if ($m) {
                try {
                    if (-not $written) {
                        if ($Ticket) {
                            $why = Use-Ticket $dir $Ticket $entry
                            if ($why) { Say ('TICKET {0} not used: {1}; queued as a new run' -f $Ticket, $why) }
                            else { Say ('TICKET {0} used: this run keeps its place from {1}' -f $Ticket, ([datetime]$entry.queued).ToString('HH:mm:ss')) }
                        }
                        Remove-OldTickets $dir
                        Write-Entry $entry $path; $written = $true
                    }
                    $others = @(Read-Entries $dir | Where-Object { $_.file -ne $path })
                    # The first heavy run that waits only for the CPU: it and the heavy ones behind it hold no light run (0.333.0).
                    $cpuHeld = $null
                    if (-not $Heavy) { foreach ($o in $others) { if ($o.state -eq 'waiting' -and $o.calm_wait -and ($null -eq $cpuHeld -or [datetime]$o.queued -lt $cpuHeld)) { $cpuHeld = [datetime]$o.queued } } }
                    foreach ($o in $others) {
                        # A short-lane run conflicts with no single run: its places are counted below. A mostly-waits run
                        # conflicts with none (0.239.0); any other pair where either is heavy.
                        if ($MostlyWaits -or $o.mostly_waits -or $short -or $o.short_lane) { $clash = $false } else { $clash = ($Heavy -or $o.heavy) }
                        if (-not $clash) { continue }
                        if ($null -ne $cpuHeld -and $o.heavy -and $o.state -eq 'waiting' -and [datetime]$o.queued -ge $cpuHeld) { continue }
                        if ($o.state -eq 'running') { $blocker = Format-Entry $o; break }
                        # pwsh 7's ConvertFrom-Json turns the time into a DateTime, 5.1 leaves a string: cast both.
                        $oq = [datetime]$o.queued; $mq = [datetime]$entry.queued
                        if ($o.state -eq 'waiting' -and ($oq -lt $mq -or ($oq -eq $mq -and [int]$o.pid -lt $me.Id))) {
                            $blocker = Format-Entry $o; break
                        }
                    }
                    $mq = [datetime]$entry.queued
                    if ($short) {
                        # Few places, so that short runs cannot pile onto a heavy one: it waits while the runs in the lane or queued for it earlier fill them.
                        $ahead = @($others | Where-Object { $_.short_lane -and -not (Test-PastEstimate $_) -and
                            ($_.state -eq 'running' -or [datetime]$_.queued -lt $mq -or ([datetime]$_.queued -eq $mq -and [int]$_.pid -lt $me.Id)) } | Sort-Object { $_.state -ne 'running' })
                        if ($ahead.Count -ge $ShortLanePlaces) { $blocker = Format-Entry $ahead[0] }
                    }
                    # (0.334.0) A run that expects to be short passes the run that holds it: it takes a place in the short lane that is
                    # free and that no such run queued earlier wants. Checked at each poll, so the rest still start together after the heavy run.
                    # (0.338.0) A heavy one too, one heavy run in the lane at a time, and only once its CPU wait is over; while that lasts it keeps no place.
                    $held = [bool]$blocker     # by a run, not only by the CPU
                    if ($blocker -and $mayPass) {
                        $ahead = @($others | Where-Object { $_.short_lane -or ($_.may_pass -and $_.state -eq 'waiting' -and -not $_.calm_wait -and -not $_.lane_wait -and [datetime]$_.queued -lt $mq) })
                        $heavyAhead = @($ahead | Where-Object { $_.heavy }).Count
                        $taken = $ahead.Count - [math]::Max(0, $heavyAhead - 1)     # heavy ones want one place between them, so the other stays free for a light run
                        if ($taken -lt $ShortLanePlaces -and -not ($Heavy -and $heavyAhead -gt 0)) {
                            if (-not $calm) {
                                Say ('SHORT LANE {0}: expected to take {1} min, so it starts beside {2}' -f (Get-Date).ToString('HH:mm:ss'), (Format-Minutes $expect), $blocker)
                                $entry.short_lane = $true
                            }
                            $blocker = $null
                        }
                    }
                    $only = ($null -eq $blocker -and [bool]$calm)     # nothing but the CPU holds this run
                    $passes = ($only -and $calm -eq 'high' -and -not $held)     # light runs may pass
                    $waitsForLane = ($only -and $held)
                    if ($passes -ne $entry.calm_wait -or $waitsForLane -ne $entry.lane_wait) { $entry.calm_wait = $passes; $entry.lane_wait = $waitsForLane; if ($only -or $blocker) { Write-Entry $entry $path } }
                    if ($only) { $blocker = 'a calmer CPU ({0} %, limit {1} %)' -f $cpu, $CalmCpu }
                    elseif ($null -eq $blocker) {
                        $start = Get-Date
                        $entry.started = $start.ToString('o')
                        if ($expect -gt 0) { $entry.expected_end = $start.AddMinutes($expect).ToString('o') }
                        if ($budget -gt 0) { $entry.budget_end = $start.AddMinutes($budget).ToString('o') }
                        $entry.state = 'running'
                        Write-Entry $entry $path
                    } else { $seen = $others }
                } finally { Exit-Lock $m }
            } else {
                $only = $false
                $blocker = "the register's lock, taken for 30 s"
            }
            if ($null -eq $blocker) { break }
            if ($only) {
                $calmClock.Start()
                if ($calm -eq 'high') { Say ('WAITING {0} for {1}' -f (Get-Date).ToString('HH:mm:ss'), $blocker) }
                $nap = $PollSeconds; if ($calm -eq 'read') { $nap = $firstRead }
                # Not past $deadline either: a tool's timeout is set to -MaxWaitMinutes plus the budget.
                $nap = [math]::Min($nap, ($deadline - (Get-Date)).TotalSeconds)
                $nap = [math]::Max(0.2, [math]::Min($nap, $calmLimit - $calmClock.Elapsed.TotalSeconds))
                Start-Sleep -Milliseconds ([int]($nap * 1000))
                continue
            }
            $probable = ''; if ($null -ne $seen) { $probable = Format-ProbableStart $seen $entry }     # outside the lock
            $cpuFrom = $null; $cpu = -1; $stillHigh = $false     # held by a run: what was read before says nothing about the CPU after it
            if ((Get-Date) -ge $deadline) {
                # A run that never got the lock never read its own ticket, which is then still good: name that one.
                $id = ''
                if (-not $written -and $Ticket) { $id = $Ticket } else { $id = New-Ticket $dir $entry }
                $keep = ''
                if ($id) { $keep = '; to keep its place, start the same run again within {0} min with -Ticket {1}' -f $TicketMinutes, $id }
                Say ('GAVE UP {0} after {1} min waiting for {2}; the command did not run{4}{3}' -f (Get-Date).ToString('HH:mm'),
                    $MaxWaitMinutes.ToString([System.Globalization.CultureInfo]::InvariantCulture), $blocker, $keep, $probable)
                $outcome = 'gave up'; $code = 75
                return 75
            }
            Say ('WAITING {0} for {1}{2}' -f (Get-Date).ToString('HH:mm:ss'), $blocker, $probable)
            Start-Sleep -Milliseconds ([int]($PollSeconds * 1000))
        }

        if ($stillHigh) { Say ('CPU STILL HIGH, {0} %, after {1} min of waiting for a calmer one; the run starts anyway' -f $cpu, (Format-Minutes ([math]::Round($calmClock.Elapsed.TotalMinutes, 1)))) }
        if ($Heavy) { Say-Memory }
        if ($Heavy) { try { $me.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { } }
        $began = Get-Date
        Say ('STARTED {0} {1}; waited {2}' -f $began.ToString('HH:mm:ss'), $Job, (Format-Span ($began - $queued)))
        $script:myEntry = $entry; $script:myPath = $path
        $code = Invoke-Command-Within $budget $me.Id
        $end = Get-Date
        $outcome = 'ended'; if ($script:budgetStopped) { $outcome = 'budget stop' }
        $still = ''
        if (-not $script:budgetStopped) {   # a budget stop says itself what it left
            Remove-Entry $path   # first: the check can take seconds, and nobody waits for it
            # Now, not at the very end: a script killed during the check has no entry left to be counted as lost.
            $saved = $true; Save-History $dir $entry $queued $began $end $code $outcome
            $still = Get-Leftovers
        }
        Say ('ENDED {0} {1} exit {2}; waited {3}, ran {4}{5}{6}' -f $end.ToString('HH:mm:ss'), $Job, $code,
            (Format-Span ($began - $queued)), (Format-Span ($end - $began)), (Format-Busy), $still)
        return $code
    } catch {
        if (-not $end) { $outcome = 'error'; $code = 70 }
        throw
    } finally {
        $null = Stop-ChildTree
        Exit-Job
        # Outside the lock: a reader that listed this file a moment ago finds it gone and skips it.
        Remove-Entry $path
        if (-not $end) { $end = Get-Date }
        if (-not $saved) { Save-History $dir $entry $queued $began $end $code $outcome }
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    # (0.239.0) An error of this script's own is never a pass: the run's processes are stopped on the way out (the finally
    # blocks above), and without this catch PowerShell ended with exit 0 (BE-HUB, 2026-12-14).
    try { $exitCode = Invoke-RunRegister }
    catch {
        Say ('ERROR {0} in the run register itself, line {1}: {2}; the run did not finish' -f (Get-Date).ToString('HH:mm:ss'),
            $_.InvocationInfo.ScriptLineNumber, $_.Exception.Message)
        exit 70
    }
    exit $exitCode
}
