# Tests for shell_write_guard.ps1. Run from anywhere:
#   powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/tests/test_shell_write_guard.ps1
# Each case calls the guard's decision function (Invoke-ShellWriteGuard) in this process with a PreToolUse payload and
# checks whether it answered "deny". A contract group then runs a few of them the way Claude Code does - a fresh
# powershell process, payload on stdin, exit code 0. Prints one line per case and an `N/N passed` total; exits 1 on
# any failure. The denying cases prove the guard is live: a guard that cannot read its input passes every allow case.
# ASCII only (see shell_write_guard.ps1).

$script = Join-Path (Split-Path $PSScriptRoot -Parent) 'shell_write_guard.ps1'
if (-not (Test-Path $script)) { Write-Output "FAIL [setup] shell_write_guard.ps1 not found at $script"; exit 1 }

. $script

function Invoke-GuardInProcess([string]$payload) {
    return @{ Out = [string](Invoke-ShellWriteGuard $payload); Code = 0 }
}

function Invoke-Guard([string]$payload) {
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

function Cmd([string]$command, [string]$tool = 'Bash') {
    return (@{ hook_event_name = 'PreToolUse'; tool_name = $tool; cwd = 'C:/work/project'; tool_input = @{ command = $command } } |
        ConvertTo-Json -Compress -Depth 4)
}

# `ps` is a built-in alias of Get-Process, and an alias outranks a function: drop it so PS below is the helper.
Remove-Item -Path Alias:ps -Force -ErrorAction SilentlyContinue
function PS([string]$command) { return (Cmd $command 'PowerShell') }

function Lines([string[]]$L) { return ($L -join "`n") }

# The self-review skill's own check script (packets/_base/skills/self-review/SKILL.md): it reads, so it must pass.
$selfReviewCheck = Lines @(
    'python -c "',
    'import sys, re, subprocess as s',
    "P = re.compile(rb'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]|\r(?!\n)')",
    'B = bytes([92])',
    "git = lambda *a: s.run(['git', *a], capture_output=True).stdout",
    "names = (git('diff', '--name-only', '--diff-filter=d', 'HEAD') + git('ls-files', '--others', '--exclude-standard')).decode().splitlines()",
    'bad = 0',
    'for f in names:',
    "    new = open(f, 'rb').read()",
    "    if b'\0' in new[:8000]:",
    "        print(f, 'binary or UTF-16, not scanned'); continue",
    "    old = git('show', 'HEAD:' + f)",
    '    a, b = len(P.findall(old)), len(P.findall(new))',
    "    print(f, 'backslashes', old.count(B), '->', new.count(B), '| control', a, '->', b)",
    '    bad |= b > a',
    'sys.exit(bad)',
    '"')
$commitHeredoc = "git commit -m `"`$(cat <<'EOF'`nfix: don't (break) the > guard`n`nCo-authored-by: x <x@y>`nEOF`n)`""

$cases = @(
    # --- Bash: typed text into a file is denied
    @{ Name = 'cat > f <<EOF';                        Deny = $true;  In = (Cmd (Lines @("cat > notes.md <<'EOF'", '# Notes', 'EOF'))) },
    @{ Name = 'cat <<EOF > f';                        Deny = $true;  In = (Cmd (Lines @("cat <<'EOF' > notes.md", 'hi', 'EOF'))) },
    @{ Name = 'cat <<EOF >> f, unquoted delimiter';   Deny = $true;  In = (Cmd (Lines @('cat <<EOF >> log.md', 'hi', 'EOF'))) },
    @{ Name = 'cat <<-EOF >f, no space';              Deny = $true;  In = (Cmd (Lines @('cat <<-EOF >f.txt', "`thi", "`tEOF"))) },
    @{ Name = 'echo "text" > f';                      Deny = $true;  In = (Cmd 'echo "hello" > f.txt') },
    @{ Name = 'echo text >> f';                       Deny = $true;  In = (Cmd 'echo hello >> f.txt') },
    @{ Name = 'echo -e text 1> f';                    Deny = $true;  In = (Cmd 'echo -e "a\tb" 1> f.txt') },
    @{ Name = 'echo text &> f';                       Deny = $true;  In = (Cmd 'echo x &> f.txt') },
    @{ Name = 'printf text > f';                      Deny = $true;  In = (Cmd "printf 'a\nb\n' > f.txt") },
    @{ Name = 'echo text | tee f';                    Deny = $true;  In = (Cmd 'echo "x" | tee f.txt') },
    @{ Name = 'tee f <<EOF';                          Deny = $true;  In = (Cmd (Lines @("tee f.txt <<'EOF'", 'x', 'EOF'))) },
    @{ Name = 'cat <<EOF | tee -a f > /dev/null';     Deny = $true;  In = (Cmd (Lines @("cat <<'EOF' | tee -a f.txt > /dev/null", 'x', 'EOF'))) },
    @{ Name = 'sudo tee f <<< text';                  Deny = $true;  In = (Cmd "sudo tee /etc/x.conf <<< 'line'") },
    @{ Name = 'cat <<< text > f';                     Deny = $true;  In = (Cmd "cat <<< 'text' > f.txt") },
    @{ Name = 'after cd &&';                          Deny = $true;  In = (Cmd 'cd sub && echo x > f.txt') },
    @{ Name = 'inside $( )';                          Deny = $true;  In = (Cmd 'x=$(echo y > f.txt)') },
    @{ Name = 'bash -c';                              Deny = $true;  In = (Cmd "bash -c 'echo x > f.txt'") },
    @{ Name = 'a heredoc fed to bash';                Deny = $true;  In = (Cmd (Lines @("bash <<'EOF'", "cat > f.txt <<'INNER'", 'x', 'INNER', 'EOF'))) },
    @{ Name = 'python -c open w';                     Deny = $true;  In = (Cmd "python -c `"open('f.txt', 'w').write('x')`"") },
    @{ Name = 'python -c os.open O_WRONLY';           Deny = $true;  In = (Cmd "python -c `"import os; os.open('f', os.O_WRONLY | os.O_CREAT)`"") },
    @{ Name = 'python - <<EOF write_text';            Deny = $true;  In = (Cmd (Lines @("python - <<'EOF'", 'from pathlib import Path', "Path('f.txt').write_text('x')", 'EOF'))) },
    @{ Name = 'python3 <<EOF open mode=a';            Deny = $true;  In = (Cmd (Lines @("python3 <<'EOF'", "with open('f', mode='a') as h: h.write('x')", 'EOF'))) },
    @{ Name = 'python open(join(..), w)';             Deny = $true;  In = (Cmd "python -c `"import os; open(os.path.join('a', 'b'), 'w').write('x')`"") },
    @{ Name = 'typed code piped to python -';         Deny = $true;  In = (Cmd "echo `"open('f', 'w').write('x')`" | python -") },
    @{ Name = 'node -e writeFileSync';                Deny = $true;  In = (Cmd "node -e `"require('fs').writeFileSync('f.txt', 'x')`"") },
    @{ Name = 'perl -e open >';                       Deny = $true;  In = (Cmd "perl -e 'open(my `$fh, `">`", `"f.txt`"); print `$fh `"x`"'") },
    @{ Name = 'ruby -e File.write';                   Deny = $true;  In = (Cmd "ruby -e 'File.write(`"f.txt`", `"x`")'") },
    @{ Name = 'powershell -Command from bash';        Deny = $true;  In = (Cmd "powershell -NoProfile -Command `"Set-Content f.txt 'x'`"") },

    # --- Bash: allowed
    @{ Name = 'git commit -F - <<EOF';                Deny = $false; In = (Cmd (Lines @("git commit -F - <<'EOF'", 'subject', '', 'body > more', 'EOF'))) },
    @{ Name = 'gh pr create --body-file -';           Deny = $false; In = (Cmd (Lines @("gh pr create --title t --body-file - <<'EOF'", 'body', 'EOF'))) },
    @{ Name = 'cat <<EOF | some-tool';                Deny = $false; In = (Cmd (Lines @("cat <<'EOF' | some-tool --stdin", 'x', 'EOF'))) },
    @{ Name = 'commit -m "$(cat <<EOF ...)"';         Deny = $false; In = (Cmd $commitHeredoc) },
    @{ Name = 'echo > /dev/null';                     Deny = $false; In = (Cmd 'echo x > /dev/null') },
    @{ Name = 'echo > $null';                         Deny = $false; In = (Cmd 'echo x > $null') },
    @{ Name = 'echo > NUL';                           Deny = $false; In = (Cmd 'echo x > NUL') },
    @{ Name = 'echo >&2';                             Deny = $false; In = (Cmd 'echo "error" >&2') },
    @{ Name = '2>&1';                                 Deny = $false; In = (Cmd 'ls missing 2>&1 | head -5') },
    @{ Name = 'git diff > x.patch';                   Deny = $false; In = (Cmd 'git diff > x.patch') },
    @{ Name = 'ls > out.txt';                         Deny = $false; In = (Cmd 'ls > out.txt') },
    @{ Name = 'cat a > b, a copy';                    Deny = $false; In = (Cmd 'cat a.txt > b.txt') },
    @{ Name = 'cat < a > b';                          Deny = $false; In = (Cmd 'cat < a.txt > b.txt') },
    @{ Name = 'echo "$(cmd)" > f, command output';    Deny = $false; In = (Cmd 'echo "$(git rev-parse HEAD)" > head.txt') },
    @{ Name = 'echo $VAR > f';                        Deny = $false; In = (Cmd 'echo $VAR > f.txt') },
    @{ Name = "printf '%s\n' `"`$x`" > f";            Deny = $false; In = (Cmd "printf '%s\n' `"`$x`" > f.txt") },
    @{ Name = 'a quoted > is text';                   Deny = $false; In = (Cmd 'echo "a > b"') },
    @{ Name = 'grep for a write call';                Deny = $false; In = (Cmd "grep -rn `"open(f, 'w')`" src") },
    @{ Name = 'echo | tee /dev/null';                 Deny = $false; In = (Cmd 'echo x | tee /dev/null') },
    @{ Name = 'python -c that reads';                 Deny = $false; In = (Cmd "python -c `"print(open('f.txt').read())`"") },
    @{ Name = 'python -c open rb';                    Deny = $false; In = (Cmd "python -c `"import json; json.load(open('a.json', 'rb'))`"") },
    @{ Name = 'the self-review check script';         Deny = $false; In = (Cmd $selfReviewCheck) },
    @{ Name = 'python - <<EOF that reads';            Deny = $false; In = (Cmd (Lines @("python - <<'EOF'", 'import sys; print(sys.version)', 'EOF'))) },
    @{ Name = 'python script file > out';             Deny = $false; In = (Cmd 'python tools/x.py > out.txt') },
    @{ Name = 'python -m pytest > log';               Deny = $false; In = (Cmd 'python -m pytest -q > log.txt') },
    @{ Name = 'node script file';                     Deny = $false; In = (Cmd 'node script.js > out.txt') },
    @{ Name = 'node -e that reads';                   Deny = $false; In = (Cmd "node -e `"console.log(require('fs').readFileSync('a', 'utf8'))`"") },
    @{ Name = 'perl -ne that reads';                  Deny = $false; In = (Cmd "perl -ne 'print if /x/' f.txt") },
    @{ Name = 'bash -c git diff > x.patch';           Deny = $false; In = (Cmd "bash -c 'git diff > x.patch'") },
    @{ Name = 'python -c print > f, a known gap';     Deny = $false; In = (Cmd "python -c `"print('x')`" > f.txt") },

    # --- PowerShell: denied
    @{ Name = 'Set-Content -Value literal';           Deny = $true;  In = (PS "Set-Content -Path f.txt -Value 'x'") },
    @{ Name = 'Set-Content positional literal';       Deny = $true;  In = (PS 'Set-Content f.txt "line one"') },
    @{ Name = 'Add-Content literal';                  Deny = $true;  In = (PS "Add-Content f.txt 'more'") },
    @{ Name = 'here-string | Set-Content';            Deny = $true;  In = (PS (Lines @("@'", 'line', "'@ | Set-Content f.txt"))) },
    @{ Name = '"text" | Out-File';                    Deny = $true;  In = (PS '"x" | Out-File f.txt') },
    @{ Name = 'Out-File -InputObject literal';        Deny = $true;  In = (PS "Out-File -FilePath f.txt -InputObject 'x'") },
    @{ Name = "'text' > f";                           Deny = $true;  In = (PS "'x' > f.txt") },
    @{ Name = 'echo text >> f';                       Deny = $true;  In = (PS 'echo hi >> f.txt') },
    @{ Name = '[IO.File]::WriteAllText literal';      Deny = $true;  In = (PS "[IO.File]::WriteAllText('f.txt', 'x')") },
    @{ Name = 'WriteAllText of a here-string var';    Deny = $true;  In = (PS (Lines @('$t = @"', 'hello', '"@', '[System.IO.File]::WriteAllText("$PWD\f.txt", $t)'))) },
    @{ Name = 'New-Item -Value literal';              Deny = $true;  In = (PS "New-Item f.txt -Value 'x' -Force") },
    @{ Name = 'Tee-Object fed a literal';             Deny = $true;  In = (PS "'x' | Tee-Object -FilePath f.txt") },
    @{ Name = 'Set-Content of a literal variable';    Deny = $true;  In = (PS "`$c = 'x'; Set-Content f.txt `$c") },
    @{ Name = 'after && (parsed on 5.1 too)';         Deny = $true;  In = (PS "git status && Set-Content f.txt 'x'") },
    @{ Name = 'PS python -c open w';                  Deny = $true;  In = (PS "python -c `"open('f', 'w').write('x')`"") },
    @{ Name = 'PS here-string piped to python -';     Deny = $true;  In = (PS (Lines @("@'", 'from pathlib import Path', "Path('f').write_text('x')", "'@ | python -"))) },
    @{ Name = 'PS bash -c';                           Deny = $true;  In = (PS "bash -c 'echo x > f.txt'") },

    # --- PowerShell: allowed
    @{ Name = 'Get-Content | Set-Content';            Deny = $false; In = (PS 'Get-Content a.txt | Set-Content b.txt') },
    @{ Name = 'git diff | Out-File';                  Deny = $false; In = (PS 'git diff | Out-File x.patch') },
    @{ Name = "empty '' | Out-File (no text)";       Deny = $false; In = (PS "'' | Out-File empty.txt") },
    @{ Name = 'PS git diff > x.patch';                Deny = $false; In = (PS 'git diff > x.patch') },
    @{ Name = "'text' > `$null";                      Deny = $false; In = (PS "'x' > `$null") },
    @{ Name = "'text' > NUL";                         Deny = $false; In = (PS "'x' > NUL") },
    @{ Name = 'Set-Content of command output';        Deny = $false; In = (PS 'Set-Content f.txt (Get-Content a.txt)') },
    @{ Name = 'Set-Content of a read variable';       Deny = $false; In = (PS '$c = Get-Content a.txt -Raw; Set-Content f.txt $c') },
    @{ Name = 'New-Item a directory';                 Deny = $false; In = (PS 'New-Item -ItemType Directory out') },
    @{ Name = 'WriteAllText of command output';       Deny = $false; In = (PS "[IO.File]::WriteAllText('f.txt', (Get-Content a.txt -Raw))") },
    @{ Name = 'Get-ChildItem > list.txt';             Deny = $false; In = (PS 'Get-ChildItem > list.txt') },
    @{ Name = 'PS python script file';                Deny = $false; In = (PS 'python tools/x.py') },
    @{ Name = 'PS python -c that reads';              Deny = $false; In = (PS "python -c `"print(open('f').read())`"") },

    # --- other payloads
    @{ Name = 'another tool gets no answer';          Deny = $false; In = (@{ tool_name = 'Write'; tool_input = @{ file_path = 'f.txt'; content = 'x' } } | ConvertTo-Json -Compress) },
    @{ Name = 'a Copilot payload gets no answer';     Deny = $false; In = (@{ toolName = 'bash'; toolArgs = (@{ command = 'echo x > f.txt' } | ConvertTo-Json -Compress) } | ConvertTo-Json -Compress) },
    @{ Name = 'an unparsable payload';                Deny = $false; In = '{ not json' }
)

$passed = 0
# The contract group: these cases again, each through a fresh powershell process reading stdin.
$contract = @('cat > f <<EOF', 'git commit -F - <<EOF', 'Set-Content -Value literal')
$runs = @($cases | ForEach-Object { $_ }) + @($cases | Where-Object { $contract -contains $_.Name } | ForEach-Object {
        $x = $_.Clone(); $x.Name = '[process] ' + $x.Name; $x.Process = $true; $x })
$total = $runs.Count
foreach ($c in $runs) {
    try {
        $r = if ($c.Process) { Invoke-Guard $c.In } else { Invoke-GuardInProcess $c.In }
    } catch { Write-Output "FAIL [$($c.Name)] threw: $($_.Exception.Message)"; continue }
    $denied = $r.Out -match '"permissionDecision"\s*:\s*"deny"'
    if ($r.Code -ne 0) { Write-Output "FAIL [$($c.Name)] exit code $($r.Code), expected 0"; continue }
    if ($denied -eq $c.Deny) { $passed++; Write-Output "PASS [$($c.Name)]" }
    else { Write-Output "FAIL [$($c.Name)] denied=$denied, expected $($c.Deny); output: $($r.Out)" }
}

# The reason names the way to write instead: the edit/write tool and the self-review skill's script-file route.
$total++
$reason = (Invoke-GuardInProcess (Cmd 'echo x > f.txt')).Out
if ($reason -match 'Edit or Write tool' -and $reason -match 'File content written by a shell command' -and $reason -match 'f\.txt') {
    $passed++; Write-Output 'PASS [the reason names the tool, the skill section and the file]'
} else { Write-Output "FAIL [the reason names the tool, the skill section and the file] $reason" }

# The crash path: a command that could write a file is asked about, anything else is not.
$total++
$crash = Get-GuardCrashAnswer (Cmd 'echo x > f.txt') 'boom'
if ($crash -match '"permissionDecision"\s*:\s*"ask"') { $passed++; Write-Output 'PASS [a crash on a writing command asks]' }
else { Write-Output "FAIL [a crash on a writing command asks] $crash" }
$total++
$crash = Get-GuardCrashAnswer (PS 'Get-Date') 'boom'
if (-not $crash) { $passed++; Write-Output 'PASS [a crash on another command is silent, the tool name PowerShell aside]' }
else { Write-Output "FAIL [a crash on another command is silent] $crash" }

# A pathological line stays quick: 2 000 unclosed $( after a write.
$total++
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$timed = Invoke-GuardInProcess (Cmd ('echo x > f.txt; echo ' + ('$(' * 2000)))
$sw.Stop()
if ($sw.ElapsedMilliseconds -lt 5000 -and $timed.Out -match '"permissionDecision"\s*:\s*"deny"') {
    $passed++; Write-Output "PASS [2 000 unclosed `$( denied in $($sw.ElapsedMilliseconds) ms, under 5 s]"
} else { Write-Output "FAIL [2 000 unclosed `$( took $($sw.ElapsedMilliseconds) ms, expected a deny under 5 s; output: $($timed.Out)]" }

if (@($runs | Where-Object { $_.Process }).Count -ne $contract.Count) { Write-Output 'FAIL [setup] a contract case name matches no case'; $total++ }
Write-Output "$passed/$total passed"
if ($passed -ne $total) { exit 1 }
exit 0
