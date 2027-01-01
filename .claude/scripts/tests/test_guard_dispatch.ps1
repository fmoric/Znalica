# Tests for guard_dispatch.ps1 (0.269.0). Prints PASS/FAIL per case and an `N/N passed` total; exit 1 on any failure.
# Works from the library (packets/developer/hooks/guard-dispatch/tests) and from a delivered project
# (.claude/scripts/tests). Uses throwaway folders under the temp folder only. Keep this file ASCII.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot                       # the folder that holds guard_dispatch.ps1
$dispatcher = Join-Path $here 'guard_dispatch.ps1'
$inProject = ((Split-Path -Leaf $here) -eq 'scripts') -and ((Split-Path -Leaf (Split-Path -Parent $here)) -eq '.claude')
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('guard-dispatch-test ' + [guid]::NewGuid().ToString('N'))
$script:pass = 0; $script:total = 0

function Check([string]$name, [bool]$ok, [string]$detail) {
    $script:total++
    if ($ok) { $script:pass++; Write-Output "PASS $name" } else { Write-Output "FAIL $name :: $detail" }
}

# A guard's files: beside the dispatcher in a project, in its own hooks folder in the library.
$real = @{ 'search_guard.ps1' = 'search-guard'; 'worktree_guard.ps1' = 'worktree-guard'; 'full_suite_guard.ps1' = 'full-suite-guard'
           'shell_write_guard.ps1' = 'shell-write-guard'; 'git_scope_guard.ps1' = 'git-guard'; 'git_scope_guard.py' = 'git-guard' }
function Find-Real([string]$file) {
    foreach ($p in @((Join-Path $here $file), (Join-Path (Join-Path (Split-Path -Parent $here) $real[$file]) $file))) {
        if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
    }
    return $null
}

function Start-Script([string]$file, [string]$payload, [hashtable]$envs) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell'
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $file + '"'
    $psi.UseShellExecute = $false; $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
    $psi.EnvironmentVariables.Remove('COPILOT_HOOK_DEPTH')
    if ($envs) { foreach ($k in $envs.Keys) { $psi.EnvironmentVariables[$k] = $envs[$k] } }
    $p = [System.Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync(); $errTask = $p.StandardError.ReadToEndAsync()
    $b = [System.Text.Encoding]::UTF8.GetBytes($payload)
    $p.StandardInput.BaseStream.Write($b, 0, $b.Length); $p.StandardInput.Close()
    return @{ P = $p; Out = $outTask; Err = $errTask }
}
function Wait-Script($h) {
    if (-not $h.P.WaitForExit(60000)) { try { $h.P.Kill() } catch { }; return @{ Out = ''; Err = 'timeout'; Code = -1 } }
    return @{ Out = $h.Out.Result; Err = $h.Err.Result; Code = $h.P.ExitCode }
}
function Invoke-Script([string]$file, [string]$payload, [hashtable]$envs) { return (Wait-Script (Start-Script $file $payload $envs)) }
function Invoke-Many([object[]]$calls) {
    # Independent calls, @{ File; Payload; Envs }, at most 6 at a time (0.344.0) -> their results, in the order given.
    for ($k = 0; $k -lt $calls.Count; $k += 6) {
        $batch = @($calls[$k..([Math]::Min($k + 5, $calls.Count - 1))] | ForEach-Object { Start-Script $_.File $_.Payload $_.Envs })
        foreach ($h in $batch) { Wait-Script $h }
    }
}

function Payload([string]$cmd, [string]$cwd) {
    return (@{ hook_event_name = 'PreToolUse'; tool_name = 'Bash'; tool_input = @{ command = $cmd }; cwd = $cwd } | ConvertTo-Json -Compress)
}

function Decision([string]$out) {
    if (-not $out.Trim()) { return 'none' }
    try { $o = $out | ConvertFrom-Json } catch { return 'unparsed' }
    if ($o.hookSpecificOutput) { return "$($o.hookSpecificOutput.permissionDecision)|$($o.hookSpecificOutput.permissionDecisionReason)" }
    return "$($o.permissionDecision)|$($o.permissionDecisionReason)"
}

function Kind([string]$decision) { return ($decision -split '\|')[0] }

# A stub guard file: the given body, wrapped the way the real guards are (a trap that exits only when run as a hook).
function Stub([string]$dir, [string]$file, [string]$body) {
    $text = "`$ErrorActionPreference = 'Stop'`n`$GuardRunAsHook = `$MyInvocation.InvocationName -ne '.'`ntrap { if (`$GuardRunAsHook) { exit 0 }; break }`n" + $body + "`nif (`$GuardRunAsHook) { exit 0 }`n"
    [System.IO.File]::WriteAllText((Join-Path $dir $file), $text)
}
function Ask([string]$r) { return "'{`"hookSpecificOutput`":{`"hookEventName`":`"PreToolUse`",`"permissionDecision`":`"ask`",`"permissionDecisionReason`":`"$r`"}}'" }
function Deny([string]$r) { return "'{`"hookSpecificOutput`":{`"hookEventName`":`"PreToolUse`",`"permissionDecision`":`"deny`",`"permissionDecisionReason`":`"$r`"}}'" }
$fn = @{ 'search_guard.ps1' = 'Invoke-SearchGuard'; 'worktree_guard.ps1' = 'Invoke-WorktreeGuard'; 'full_suite_guard.ps1' = 'Invoke-FullSuiteGuard'
         'shell_write_guard.ps1' = 'Invoke-ShellWriteGuard' }
function StubAnswer([string]$dir, [string]$file, [string]$answerExpr) {
    if ($file -eq 'git_scope_guard.ps1') {
        Stub $dir $file ("function Invoke-GitScopeGuard([byte[]]`$payload) { `$a = $answerExpr; if (`$a) { return ,[System.Text.Encoding]::UTF8.GetBytes(`$a) }; return `$null }")
    } else {
        Stub $dir $file ("function $($fn[$file])([string]`$Raw) { return $answerExpr }")
    }
}
function NewDir([string]$name) {
    $d = Join-Path $tmp $name; [void](New-Item -ItemType Directory -Path $d -Force)
    Copy-Item -LiteralPath $dispatcher -Destination $d
    return $d
}

try {
    [void](New-Item -ItemType Directory -Path $tmp -Force)
    $order = @('search_guard.ps1', 'worktree_guard.ps1', 'full_suite_guard.ps1', 'shell_write_guard.ps1', 'git_scope_guard.ps1')

    # 1. The real guards: through the dispatcher, each gives the same answer as its own script run alone. Each runs with a
    # config written here, so that it answers (a guard with no config passes everything, and none = none proves nothing).
    $proj = Join-Path $tmp 'proj'; $scripts = Join-Path $proj '.claude\scripts'
    [void](New-Item -ItemType Directory -Path $scripts -Force)
    # A repository with an agent worktree whose run log is not copied, so the worktree guard has something to refuse.
    $gitOk = $true
    $ErrorActionPreference = 'Continue'   # git writes progress to stderr; 5.1 would make that a terminating error
    try {
        $gitLog = Join-Path $tmp 'git.log'
        foreach ($a in @(@('init', '-q', $proj), @('-C', $proj, 'config', 'user.email', 'test@example.invalid'), @('-C', $proj, 'config', 'user.name', 'test'))) {
            & git @a *> $gitLog; if ($LASTEXITCODE) { throw "git $($a -join ' ') failed" }
        }
        [System.IO.File]::WriteAllText((Join-Path $proj '.gitignore'), ".test-runs/`n.claude/`n")
        & git -C $proj add .gitignore *> $gitLog; & git -C $proj commit -q -m init *> $gitLog; if ($LASTEXITCODE) { throw 'git commit failed' }
        & git -C $proj worktree add -q (Join-Path $tmp 'wtree') *> $gitLog; if ($LASTEXITCODE) { throw 'git worktree add failed' }
        $runs = Join-Path $tmp 'wtree\.test-runs'; [void](New-Item -ItemType Directory -Path $runs -Force)
        [System.IO.File]::WriteAllText((Join-Path $runs 'run.log'), 'log')
    } catch { $gitOk = $false; Write-Output "NOT RUN worktree fixture: $($_.Exception.Message)" }
    $ErrorActionPreference = 'Stop'
    $configs = @{ 'full_suite_guard.config.json' = '{ "runners": [ "pytest" ] }'; 'worktree_guard.config.json' = '{ "run_log_folders": [ ".test-runs" ] }' }
    $have = @{}
    foreach ($f in @($order + 'git_scope_guard.py')) {
        $src = Find-Real $f
        if ($src) { Copy-Item -LiteralPath $src -Destination $scripts; $have[$f] = $true }
    }
    foreach ($c in $configs.Keys) { [System.IO.File]::WriteAllText((Join-Path $scripts $c), $configs[$c]) }
    Copy-Item -LiteralPath $dispatcher -Destination $scripts
    $cwd = $proj -replace '\\', '/'
    $writeProbe = "cat > notes.md <<'EOF'`nhello`nEOF"
    $probes = @('find / -name x', 'git push --force origin main', 'git worktree remove ../wtree', 'pytest', 'ls -la', 'echo hi && git status', $writeProbe)
    # the probe each guard answers, for the checks that need an installed guard to answer
    $fire = [ordered]@{ 'search_guard.ps1' = 'find / -name x'; 'git_scope_guard.ps1' = 'git push --force origin main'
                        'full_suite_guard.ps1' = 'pytest'; 'worktree_guard.ps1' = 'git worktree remove ../wtree'
                        'shell_write_guard.ps1' = $writeProbe }
    $envs = @{ CLAUDE_PROJECT_DIR = $proj }
    $aloneKind = @{}   # "<guard>|<probe>" -> deny / ask / none, as the guard gave it alone
    foreach ($g in $order) {
        if (-not $have[$g]) {
            # In a project the dispatcher skips a guard not installed beside it (guard_dispatch.ps1), so its option
            # is off there: not a gap (0.287.0). In the library every guard is present, so absent stays NOT RUN.
            if ($inProject) { Write-Output "OFF real $g : not installed in this project; the dispatcher skips it" }
            else { Write-Output "NOT RUN real $g : not found beside the dispatcher or in the library" }
            continue
        }
        $one = Join-Path $tmp ('one-' + $g); [void](New-Item -ItemType Directory -Path $one -Force)
        Copy-Item -LiteralPath (Join-Path $scripts $g) -Destination $one; Copy-Item -LiteralPath $dispatcher -Destination $one
        if ($g -eq 'git_scope_guard.ps1') { Copy-Item -LiteralPath (Join-Path $scripts 'git_scope_guard.py') -Destination $one }
        foreach ($c in $configs.Keys) { [System.IO.File]::WriteAllText((Join-Path $one $c), $configs[$c]) }
        $ran = @(Invoke-Many @(foreach ($c in $probes) { foreach ($f in @($g, 'guard_dispatch.ps1')) { @{ File = (Join-Path $one $f); Payload = (Payload $c $cwd); Envs = $envs } } }))
        for ($i = 0; $i -lt $probes.Count; $i++) {
            $c = $probes[$i]; $alone = $ran[2 * $i]; $via = $ran[2 * $i + 1]
            $aloneKind["$g|$c"] = Kind (Decision $alone.Out)
            Check "real $g alone = through the dispatcher: $($c -replace '\r?\n', ' / ')" ((Decision $alone.Out) -eq (Decision $via.Out) -and $via.Code -eq 0) "alone: $(Decision $alone.Out) | via: $(Decision $via.Out) | err: $($via.Err)"
        }
        Check "real $g answers its own probe ($($fire[$g] -replace '\r?\n', ' / ')), so the comparison above can fail" ($aloneKind["$g|$($fire[$g])"] -ne 'none') $aloneKind["$g|$($fire[$g])"]
    }
    $installed = @($order | Where-Object { $have[$_] })
    $firePayload = $null; $fireWant = $null
    if ($installed.Count) {
        # the first installed guard's probe; through all installed guards the strongest of their own answers wins
        $fg = @($fire.Keys | Where-Object { $have[$_] })[0]
        $firePayload = Payload $fire[$fg] $cwd
        $kinds = @($installed | ForEach-Object { $aloneKind["$_|$($fire[$fg])"] })
        $fireWant = if ($kinds -contains 'deny') { 'deny' } elseif ($kinds -contains 'ask') { 'ask' } else { 'none' }
        $all = Invoke-Script (Join-Path $scripts 'guard_dispatch.ps1') $firePayload $envs
        Check "all installed real guards ($($installed.Count)): '$($fire[$fg])' gets the strongest of their answers ($fireWant)" ((Kind (Decision $all.Out)) -eq $fireWant -and $all.Code -eq 0) "$(Decision $all.Out) $($all.Err)"
        $all = Invoke-Script (Join-Path $scripts 'guard_dispatch.ps1') (Payload 'ls -la' $cwd) $envs
        Check 'all installed real guards: a plain ls gets no answer' ((Decision $all.Out) -eq 'none' -and $all.Code -eq 0) "$(Decision $all.Out) $($all.Err)"
    } else { Write-Output 'NOT RUN real-guard cases: no guard found' }

    # 1b. The dispatcher still reaches each real guard: the function it calls exists after loading the guard its way.
    $gdText = [System.IO.File]::ReadAllText($dispatcher)
    foreach ($g in $installed) {
        $m = [regex]::Match($gdText, "File = '" + [regex]::Escape($g) + "'(?s).*?\b(Invoke-\w+Guard)\b")
        if (-not $m.Success) { Check "the dispatcher names a function for $g" $false 'no Invoke-*Guard after its File entry'; continue }
        $fnName = $m.Groups[1].Value
        $path = Join-Path $scripts $g
        $found = & { param($p, $f) . $p; [bool](Get-Command $f -CommandType Function -ErrorAction SilentlyContinue) } $path $fnName
        Check "loaded the dispatcher's way, $g defines $fnName" ($found -eq $true) "$found"
        if ($g -in 'search_guard.ps1', 'worktree_guard.ps1', 'shell_write_guard.ps1') {
            $crash = & { param($p) . $p; [bool](Get-Command Get-GuardCrashAnswer -CommandType Function -ErrorAction SilentlyContinue) } $path
            Check "loaded the dispatcher's way, $g defines Get-GuardCrashAnswer" ($crash -eq $true) "$crash"
        }
    }

    # 2. Precedence, with stubs.
    $d = NewDir 'prec'
    StubAnswer $d 'search_guard.ps1' (Ask 'A'); StubAnswer $d 'worktree_guard.ps1' (Deny 'B'); StubAnswer $d 'full_suite_guard.ps1' (Ask 'C'); StubAnswer $d 'git_scope_guard.ps1' (Deny 'D')
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') (Payload 'x' '.') $null
    Check 'deny beats ask; same-level reasons are joined in guard order' ((Decision $r.Out) -eq 'deny|B | D') (Decision $r.Out)
    StubAnswer $d 'worktree_guard.ps1' "''"; StubAnswer $d 'git_scope_guard.ps1' "''"
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') (Payload 'x' '.') $null
    Check 'two asks: one ask, both reasons' ((Decision $r.Out) -eq 'ask|A | C') (Decision $r.Out)
    StubAnswer $d 'search_guard.ps1' "''"
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') (Payload 'x' '.') $null
    $single = '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"C"}}'
    Check 'one answer is written byte for byte' ($r.Out -ceq $single) $r.Out
    StubAnswer $d 'full_suite_guard.ps1' "''"
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') (Payload 'x' '.') $null
    Check 'no answer from any guard: no output, exit 0' ($r.Out -eq '' -and $r.Code -eq 0) "$($r.Out) $($r.Code)"

    # 2b. Two answers at the winning level where the first has no reason field, and where it is a top-level answer:
    # the decision is never lost.
    $d = NewDir 'noreason'
    StubAnswer $d 'search_guard.ps1' "'{`"hookSpecificOutput`":{`"hookEventName`":`"PreToolUse`",`"permissionDecision`":`"deny`"}}'"
    StubAnswer $d 'git_scope_guard.ps1' (Deny 'G')
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') (Payload 'x' '.') $null
    Check 'a winner with no reason field: still deny, the other reason kept' ((Decision $r.Out) -eq 'deny|G' -and $r.Code -eq 0) "$(Decision $r.Out) / $($r.Err)"
    StubAnswer $d 'search_guard.ps1' "'{`"permissionDecision`":`"deny`",`"permissionDecisionReason`":`"S`"}'"
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') (Payload 'x' '.') $null
    Check 'a top-level winner: still deny, both reasons' ((Decision $r.Out) -eq 'deny|S | G' -and $r.Code -eq 0) "$(Decision $r.Out) / $($r.Err)"

    # 3. Every subset of installed guards: exactly the installed ones answer, in order.
    $names = @{ 'search_guard.ps1' = 's'; 'worktree_guard.ps1' = 'w'; 'full_suite_guard.ps1' = 'f'; 'shell_write_guard.ps1' = 'h'; 'git_scope_guard.ps1' = 'g' }
    $bad = @(); $calls = @(); $expects = @()
    for ($mask = 0; $mask -lt 32; $mask++) {
        $d = NewDir ("sub$mask")
        $want = @()
        for ($i = 0; $i -lt 5; $i++) {
            if ($mask -band (1 -shl $i)) { StubAnswer $d $order[$i] (Ask $names[$order[$i]]); $want += $names[$order[$i]] }
        }
        $calls += @{ File = (Join-Path $d 'guard_dispatch.ps1'); Payload = (Payload 'x' '.'); Envs = $null }
        $expects += $(if ($want.Count) { 'ask|' + ($want -join ' | ') } else { 'none' })
    }
    $ran = @(Invoke-Many $calls)
    for ($mask = 0; $mask -lt 32; $mask++) {
        $r = $ran[$mask]
        if ((Decision $r.Out) -ne $expects[$mask] -or $r.Code -ne 0) { $bad += "mask $mask : $(Decision $r.Out) (wanted $($expects[$mask]))" }
    }
    Check 'all 32 subsets of installed guards: each installed guard answers, none other' ($bad.Count -eq 0) ($bad -join '; ')

    # 4. A guard that throws: its own crash answer where it has one, and the others still decide.
    $d = NewDir 'throw'
    Stub $d 'search_guard.ps1' "function Invoke-SearchGuard([string]`$Raw) { throw 'boom' }`nfunction Get-GuardCrashAnswer([string]`$Raw, [string]`$Message) { return ('{`"hookSpecificOutput`":{`"permissionDecision`":`"ask`",`"permissionDecisionReason`":`"crash: ' + `$Message + '`"}}') }"
    Stub $d 'full_suite_guard.ps1' "function Invoke-FullSuiteGuard([string]`$Text) { throw 'boom2' }"
    StubAnswer $d 'git_scope_guard.ps1' (Ask 'G')
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') (Payload 'x' '.') $null
    Check 'a throwing guard answers through its crash path; one with none is skipped; the rest decide' ((Decision $r.Out) -eq 'ask|crash: boom | G' -and $r.Code -eq 0) "$(Decision $r.Out) / $($r.Err)"

    # 5. A guard file that does not parse, and one that exits at load: the others still decide, exit 0.
    $d = NewDir 'broken'
    [System.IO.File]::WriteAllText((Join-Path $d 'search_guard.ps1'), "function Invoke-SearchGuard( { `n")
    [System.IO.File]::WriteAllText((Join-Path $d 'worktree_guard.ps1'), "throw 'cannot load'`n")
    StubAnswer $d 'git_scope_guard.ps1' (Deny 'G')
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') (Payload 'x' '.') $null
    Check 'a guard that does not parse or load: one stderr line each, the others decide, exit 0' (
        (Decision $r.Out) -eq 'deny|G' -and $r.Code -eq 0 -and ([regex]::Matches($r.Err, 'guard dispatch: the (search|worktree) guard did not run')).Count -eq 2) "$(Decision $r.Out) / $($r.Err)"

    # 6. Empty or broken stdin: no answer from stubs that need nothing, exit 0.
    $r = Invoke-Script (Join-Path $d 'guard_dispatch.ps1') '' $null
    Check 'empty stdin: exit 0' ($r.Code -eq 0) "$($r.Code) $($r.Err)"

    # 7. The delivered entry: in a project, .claude/settings.json; in the library, the guard procedures.
    $entries = @()
    $settings = Join-Path (Split-Path -Parent $here) 'settings.json'
    $repo = $here
    for ($i = 0; $i -lt 4 -and $repo; $i++) { $repo = Split-Path -Parent $repo }
    $docs = @('search-guard.md', 'worktree-guard.md', 'full-suite-guard.md', 'shell-write-guard.md', 'git-guard.md') | ForEach-Object { Join-Path $repo "skills/deliver-packet/$_" }
    if (Test-Path -LiteralPath $settings) {
        $cfg = Get-Content -Raw -LiteralPath $settings | ConvertFrom-Json
        foreach ($grp in @($cfg.hooks.PreToolUse)) { foreach ($h in @($grp.hooks)) { if ("$($h.command)" -match 'guard_dispatch\.ps1') { $entries += $h.command } } }
    } elseif (Test-Path -LiteralPath $docs[0]) {
        foreach ($doc in $docs) {
            $t = [System.IO.File]::ReadAllText($doc)
            foreach ($m in [regex]::Matches($t, '(?s)```json\s*(\{\s*"matcher": "Bash\|PowerShell".*?\})\s*```')) {
                if ($m.Groups[1].Value -match 'guard_dispatch') { $entries += ((($m.Groups[1].Value) | ConvertFrom-Json).hooks[0].command) }
            }
        }
        Check 'all five guard procedures write the same dispatcher entry' ($entries.Count -eq 5 -and @($entries | Select-Object -Unique).Count -eq 1) "$($entries.Count) found"
    }
    if ($entries.Count -eq 0) { Write-Output 'NOT RUN entry cases: no settings.json entry or procedure naming guard_dispatch.ps1 found' }
    else {
        $cmd = $entries[0]
        $ps = $cmd.Substring($cmd.IndexOf("#'; ") + 4)
        $probe = Join-Path $tmp 'entry.ps1'
        [System.IO.File]::WriteAllText($probe, $ps)
        if (-not $firePayload -or $fireWant -eq 'none') { Write-Output 'NOT RUN entry cases: no installed guard answers a probe, so they could not fail' }
        else {
            $r = Invoke-Script $probe $firePayload @{ CLAUDE_PROJECT_DIR = $proj }
            Check "the entry runs the dispatcher: the installed guards' probe gets $fireWant" ((Kind (Decision $r.Out)) -eq $fireWant -and $r.Code -eq 0) "$(Decision $r.Out) $($r.Err)"
            $r = Invoke-Script $probe $firePayload @{ CLAUDE_PROJECT_DIR = $proj; COPILOT_HOOK_DEPTH = '1' }
            Check 'under Copilot (COPILOT_HOOK_DEPTH set) the entry does nothing' ($r.Out -eq '' -and $r.Code -eq 0) "$($r.Out) $($r.Code)"
            $r = Invoke-Script $probe $firePayload @{ CLAUDE_PROJECT_DIR = '' }
            Check 'with no CLAUDE_PROJECT_DIR the entry does nothing' ($r.Out -eq '' -and $r.Code -eq 0) "$($r.Out) $($r.Code)"
        }
    }
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output "$($script:pass)/$($script:total) passed"
if ($script:pass -ne $script:total) { exit 1 }
exit 0
