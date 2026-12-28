# Shell-write guard - a PreToolUse check that refuses a shell command which writes text typed into the command into a
# file. Claude Code only: guard_dispatch.ps1 runs it from the guards' shared .claude/settings.json entry (matcher
# Bash|PowerShell). It has no entry and no Copilot CLI file of its own.
#
# Why: the MSYS runtime behind Git Bash halves each doubled backslash in a quoted argument, a quoted heredoc included,
# and in a PowerShell double-quoted string or here-string $ expands and backtick escapes become control characters. So
# text typed into a command reaches the file changed: an edit script meant to write \\agent_runs wrote a bell
# character into CHANGELOG.md (the self-review skill, "File content written by a shell command"). The edit and write
# tools take the text as it is.
#
# Refused, in every simple command of a command line - inside $( ), backticks, bash -c, a heredoc fed to bash and
# powershell -Command too:
#   - typed text sent to a file with >, >>, >|, &>, &>> or >& file: from echo or printf with literal text, or from cat
#     reading a heredoc, a here-string or typed text piped to it (cat > f <<EOF, cat <<'EOF' > f, echo x >> f);
#   - tee fed typed text, with a file operand (echo x | tee f, tee f <<EOF);
#   - an inline python, node, perl or ruby program (-c, -e, a heredoc or here-string, typed text piped in) that opens a
#     file for writing or calls a file-writing function (write_text, writeFileSync, open(f, 'w'), File.write, ...);
#   - in PowerShell: Set-Content, Add-Content, Out-File, Tee-Object and New-Item -Value given literal text or a
#     here-string (or a variable assigned one in the same command), a literal sent to a file with >, and
#     [IO.File]::WriteAllText, WriteAllLines, AppendAllText and AppendAllLines with literal content.
# Not refused: a heredoc fed to a command that writes no file (git commit -F - <<EOF, gh pr create --body-file -),
# output sent to /dev/null, $null or NUL, 2>&1, a command's own output sent to a file (git diff > x.patch), an inline
# program that only reads, and running a script file. Known gaps are listed in SHELL-WRITE-GUARD.md.
#
# Contract: reads the hook payload on stdin; prints a deny decision in Claude Code's format, or nothing. ALWAYS exits
# 0. A Copilot CLI payload gets no answer. If the guard itself fails on a command that could write a file, it answers
# "ask" rather than passing it silently. Not a security boundary: a command built in a variable, a script file, or a
# program that writes on its own is not seen. It stops the habit, not a determined agent.
#
# Source: the ai-agent-templates developer packet (packets/developer/hooks/shell-write-guard/), shell_write_guard
# option. Tests: tests/test_shell_write_guard.ps1. Needs Windows PowerShell 5.1 or later and nothing else. Keep this
# file ASCII.

$ErrorActionPreference = 'Stop'

# Run as a hook (not dot-sourced by the tests or the dispatcher): whatever fails, exit 0. Dot-sourced, an error still
# surfaces, so a test sees it.
$GuardRunAsHook = $MyInvocation.InvocationName -ne '.'
trap {
    if ($GuardRunAsHook) { exit 0 }
    break
}

# A command line that names none of these cannot write a file the way this guard judges, so it is not parsed at all.
$SwNames = [regex]'(?i)>|::\s*(write|append)all|(^|[^\w.-])(tee|python[\d.]*w?|py|pypy3?|node|nodejs|perl|ruby|bash|sh|zsh|dash|ksh|powershell|pwsh|set-content|add-content|out-file|new-item|tee-object|sc|ac|ni)(\.exe)?($|[^\w-])'
$SwMaxDepth = 8
$SwSpecials = [char[]]@(' ', "`t", "`r", "`n", '\', "'", '"', '$', '`', '(', ')', ';', '&', '|', '<', '>', '#')
$SwQuotedSpecials = [char[]]@('"', '\', '$', '`')
$SwHeredocDelimiter = [regex]'\G([''"]?)\\?([A-Za-z_][^\s;|&<>()''"\\]*)\1'
$SwVarName = [regex]'\G([A-Za-z_][A-Za-z0-9_]*|[0-9?@*#!$-])'
$SwKeywords = @{}
foreach ($k in 'if', 'then', 'else', 'elif', 'do', 'while', 'until', '!', '{') { $SwKeywords[$k] = 1 }
$SwWrappers = @{}
foreach ($k in 'sudo', 'doas', 'gsudo', 'env', 'command', 'builtin', 'exec', 'nohup', 'time', 'nice', 'ionice', 'timeout', 'stdbuf', 'winpty', 'chronic') { $SwWrappers[$k] = 1 }
$SwShells = @{}
foreach ($k in 'bash', 'sh', 'zsh', 'dash', 'ksh') { $SwShells[$k] = 1 }
$SwSinks = @{}
foreach ($k in '/dev/null', '/dev/stdout', '/dev/stderr', '/dev/tty', 'nul', 'nul:', '$null', '\\.\nul', 'con', 'con:') { $SwSinks[$k] = 1 }
# PowerShell switch parameters of the writers below: they take no value, so the word after them is positional.
$SwPsSwitches = @{}
foreach ($k in 'force', 'nonewline', 'append', 'passthru', 'noclobber', 'whatif', 'confirm', 'asbytestream', 'raw') { $SwPsSwitches[$k] = 1 }

# What an inline program does to write a file. A read (open(f), open(f, 'rb'), readFileSync) matches none of these.
$SwWriteCode = [regex]('(?i)' + (@(
            '\.write_(text|bytes)\s*\(',
            '\b(open|openSync|fdopen)\s*\((?:[^()\n;]|\([^()\n]*\))*?,\s*(?:mode\s*=\s*)?[rbfu]?[''"][rbtU]*[wax+][rbtU+]*[''"]',
            '\.open\s*\(\s*(?:mode\s*=\s*)?[''"][rbtU]*[wax+][rbtU+]*[''"]',
            '\bO_(WRONLY|RDWR|CREAT|APPEND|TRUNC)\b',
            '\binplace\s*=\s*True\b',
            '\b(writeFile|writeFileSync|appendFile|appendFileSync|createWriteStream|outputFile|outputFileSync|writeJson|writeJsonSync|outputJson|outputJsonSync)\s*\(',
            '\bopen\s*\(?\s*(?:my\s+)?[$\w]+\s*,\s*[''"]\s*(\+<|\+?>)',
            '\b(File|IO)\.(write|binwrite)\s*\('
        ) -join '|'))

# ------------------------------------------------------------------------------------------- findings

function New-SwContext {
    return [pscustomobject]@{ Findings = [System.Collections.Generic.List[string]]::new() }
}

function Add-SwFinding($Ctx, [string]$Text) {
    if (-not $Ctx.Findings.Contains($Text)) { $Ctx.Findings.Add($Text) }
}

function Test-SwSink([string]$Target) {
    $t = $Target.Trim().Trim('"', "'").ToLowerInvariant()
    if ($t -eq '') { return $true }
    if ($SwSinks.ContainsKey($t)) { return $true }
    return ($t -match '^/dev/fd/\d+$')
}

function Get-SwName([string]$W) {
    $b = $W.Trim('(', ')', '@', '{', '}', '&', ' ')
    $k = [Math]::Max($b.LastIndexOf('/'), $b.LastIndexOf('\'))
    if ($k -ge 0) { $b = $b.Substring($k + 1) }
    $b = $b.ToLowerInvariant()
    if ($b -match '^(.+)\.(exe|com)$') { $b = $Matches[1] }
    return $b
}

function Get-SwInterpreterKind([string]$Name) {
    if ($Name -match '^(python[\d.]*w?|py|pypy3?)$') { return 'python' }
    if ($Name -eq 'node' -or $Name -eq 'nodejs') { return 'node' }
    if ($Name -eq 'perl') { return 'perl' }
    if ($Name -eq 'ruby') { return 'ruby' }
    return $null
}

function Get-SwInterpreterCode([string]$Kind, [string[]]$A, $InText) {
    # -> the program text an interpreter runs from this command line, or $null when it runs a file or a module.
    $codes = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $A.Count; $i++) {
        $w = $A[$i]
        if ($w -eq '-') { return $InText }
        if ($w -eq '--') { if ($codes.Count -gt 0) { break }; if ($i + 1 -lt $A.Count) { return $null }; return $InText }
        if (-not $w.StartsWith('-')) {
            if ($codes.Count -gt 0) { break }
            return $null
        }
        if ($Kind -eq 'python') {
            if ($w -cmatch '^-[A-Za-z]*c$') { if ($i + 1 -lt $A.Count) { return $A[$i + 1] }; return $null }
            if ($w -cmatch '^-[A-Za-z]*c(.+)$' -and $w -cnotmatch '^-[A-Za-z]*[XW]') { return $Matches[1] }
            if ($w -cmatch '^-[A-Za-z]*m') { return $null }
            if ($w -ceq '-X' -or $w -ceq '-W' -or $w -eq '--check-hash-based-pycs') { $i++ }
        } elseif ($Kind -eq 'node') {
            if ($w -eq '-e' -or $w -eq '--eval' -or $w -eq '-p' -or $w -eq '--print' -or $w -eq '-pe') { if ($i + 1 -lt $A.Count) { $codes.Add($A[$i + 1]); $i++ }; continue }
            if ($w -match '^--(eval|print)=(.*)$') { $codes.Add($Matches[2]); continue }
            if ($w -eq '-r' -or $w -eq '--require' -or $w -eq '--import' -or $w -eq '--input-type') { $i++ }
        } elseif ($Kind -eq 'perl') {
            if ($w -cmatch '^-[A-Za-z]*[eE]$') { if ($i + 1 -lt $A.Count) { $codes.Add($A[$i + 1]); $i++ }; continue }
            if ($w -cmatch '^-[A-Za-df-z]*[eE](.+)$') { $codes.Add($Matches[1]); continue }
        } elseif ($Kind -eq 'ruby') {
            if ($w -ceq '-e') { if ($i + 1 -lt $A.Count) { $codes.Add($A[$i + 1]); $i++ }; continue }
            if ($w -ceq '-r' -or $w -ceq '-I' -or $w -ceq '-C') { $i++ }
        }
    }
    if ($codes.Count -gt 0) { return ($codes -join "`n") }
    return $InText
}

function Test-SwInterpreter($Ctx, [string]$Name, [string[]]$A, $InText) {
    $kind = Get-SwInterpreterKind $Name
    if (-not $kind) { return $false }
    $code = Get-SwInterpreterCode $kind $A $InText
    if ($code -and $SwWriteCode.IsMatch($code)) {
        Add-SwFinding $Ctx "an inline $Name program that writes a file ('$($SwWriteCode.Match($code).Value.Trim())')"
    }
    return $true
}

function Get-SwShellCode([string[]]$A, $InText) {
    # bash -c 'text' runs text; bash <<'EOF' (no -c, no script file) runs the heredoc.
    for ($i = 0; $i -lt $A.Count; $i++) {
        $w = $A[$i]
        if ($w -cmatch '^-[A-Za-z]*c[A-Za-z]*$') { if ($i + 1 -lt $A.Count) { return $A[$i + 1] }; return $null }
        if ($w -ceq '-s' -or $w -ceq '--' -or $w -ceq '-') { return $InText }
        if (@('-o', '+o', '-O', '+O', '--rcfile', '--init-file') -ccontains $w) { $i++; continue }
        if ($w.StartsWith('-') -or $w.StartsWith('+')) { continue }
        return $null   # a script file
    }
    return $InText
}

function Get-SwPsCode([string[]]$A, $InText) {
    # powershell -Command text (or the words after the options, which Windows PowerShell runs as one).
    $withValue = @('-executionpolicy', '-ep', '-ex', '-exec', '-workingdirectory', '-wd', '-configurationname', '-outputformat', '-of', '-o', '-inputformat', '-if', '-windowstyle', '-w', '-version', '-v', '-psconsolefile', '-settingsfile', '-custompipename')
    for ($i = 0; $i -lt $A.Count; $i++) {
        $w = $A[$i].ToLowerInvariant()
        if ($w -match '^-(c|co|com|comm|comma|comman|command)$') {
            if ($i + 1 -ge $A.Count) { return $null }
            if ($A[$i + 1] -eq '-') { return $InText }
            return ($A[($i + 1)..($A.Count - 1)] -join ' ')
        }
        if ($w -match '^-(f|fi|fil|file|e|ec|en|enc|encodedcommand|encodedarguments)$') { return $null }
        if ($withValue -contains $w) { $i++; continue }
        if ($w.StartsWith('-')) { continue }
        return ($A[$i..($A.Count - 1)] -join ' ')
    }
    return $null
}

# ----------------------------------------------------------------------------------------- posix shells

function New-SwCommand {
    return [pscustomobject]@{
        Words     = [System.Collections.Generic.List[string]]::new()
        Lits      = [System.Collections.Generic.List[bool]]::new()
        Redirs    = [System.Collections.Generic.List[object]]::new()
        Stdin     = $null   # the text a heredoc or here-string feeds it
        StdinFile = $false  # < file
    }
}

function New-SwState {
    return [pscustomobject]@{
        Pipes      = [System.Collections.Generic.List[object]]::new()
        Pipe       = [System.Collections.Generic.List[object]]::new()
        Cmd        = (New-SwCommand)
        Sb         = [System.Text.StringBuilder]::new()
        InWord     = $false
        Lit        = $false   # the word holds text typed in the command, not only $ expansions
        Redir      = $null    # a redirection waiting for its target word
        HereString = $false   # <<< waiting for its word
        Nested     = [System.Collections.Generic.List[string]]::new()
    }
}

function Add-SwText($St, [string]$S, [bool]$Lit) {
    $null = $St.Sb.Append($S)
    $St.InWord = $true
    if ($Lit -and $S.Length -gt 0) { $St.Lit = $true }
}

function Complete-SwWord($St) {
    if ($St.InWord) {
        $w = $St.Sb.ToString()
        if ($St.Redir) { $St.Redir.Target = $w; $St.Redir = $null }
        elseif ($St.HereString) { if ($St.Lit) { $St.Cmd.Stdin = $w }; $St.HereString = $false }
        else { $St.Cmd.Words.Add($w); $St.Cmd.Lits.Add($St.Lit) }
    }
    $null = $St.Sb.Clear()
    $St.InWord = $false
    $St.Lit = $false
}

function Complete-SwCommand($St) {
    Complete-SwWord $St
    $c = $St.Cmd
    if ($c.Words.Count -gt 0 -or $c.Redirs.Count -gt 0 -or $null -ne $c.Stdin) { $St.Pipe.Add($c) }
    $St.Cmd = New-SwCommand
    $St.Redir = $null
    $St.HereString = $false
}

function Complete-SwPipe($St) {
    Complete-SwCommand $St
    if ($St.Pipe.Count -gt 0) {
        $St.Pipes.Add($St.Pipe)
        $St.Pipe = [System.Collections.Generic.List[object]]::new()
    }
}

function Read-SwHeredoc([string]$T, [int]$I, [string]$Delim, [bool]$Strip) {
    # -> @(body, index after the delimiter line)
    $n = $T.Length
    $sb = [System.Text.StringBuilder]::new()
    while ($I -lt $n) {
        $e = $T.IndexOf("`n", $I)
        if ($e -lt 0) { $e = $n }
        $line = $T.Substring($I, $e - $I).TrimEnd("`r")
        if ($Strip) { $line = $line.TrimStart("`t") }
        $I = $e + 1
        if ($line -ceq $Delim) { return @($sb.ToString(), [Math]::Min($I, $n)) }
        $null = $sb.Append($line).Append("`n")
    }
    return @($sb.ToString(), $n)
}

function Find-SwClose([string]$T, [int]$Open) {
    # $T[$Open] is '('. -> the index of the matching ')', or -1. Quotes, backslashes, comments and heredoc bodies
    # (a commit message with "don't" in it) are skipped.
    $depth = 0; $i = $Open; $n = $T.Length
    $here = [System.Collections.Generic.List[object]]::new()
    while ($i -lt $n) {
        $c = $T[$i]
        if ($c -eq "`n" -and $here.Count -gt 0) {
            $i++
            foreach ($h in $here) { $i = (Read-SwHeredoc $T $i $h[0] $h[1])[1] }
            $here.Clear()
            continue
        }
        if ($c -eq "'") {
            $j = $T.IndexOf("'", $i + 1)
            if ($j -lt 0) { return -1 }
            $i = $j + 1; continue
        }
        if ($c -eq '"') {
            $i++
            while ($i -lt $n -and $T[$i] -ne '"') { if ($T[$i] -eq '\') { $i++ }; $i++ }
            $i++; continue
        }
        if ($c -eq '\') { $i += 2; continue }
        if ($c -eq '#' -and ($i -eq 0 -or " `t`n(;&|".Contains([string]$T[$i - 1]))) {
            $j = $T.IndexOf("`n", $i)
            if ($j -lt 0) { return -1 }
            $i = $j; continue
        }
        if ($c -eq '<' -and $i + 1 -lt $n -and $T[$i + 1] -eq '<' -and -not ($i + 2 -lt $n -and $T[$i + 2] -eq '<')) {
            $j = $i + 2; $strip = $false
            if ($j -lt $n -and $T[$j] -eq '-') { $strip = $true; $j++ }
            while ($j -lt $n -and ($T[$j] -eq ' ' -or $T[$j] -eq "`t")) { $j++ }
            $m = $SwHeredocDelimiter.Match($T, $j)
            if ($m.Success) { $here.Add(@($m.Groups[2].Value, $strip)); $i = $j + $m.Length } else { $i = $j }
            continue
        }
        if ($c -eq '(') { $depth++ }
        elseif ($c -eq ')') { $depth--; if ($depth -eq 0) { return $i } }
        $i++
    }
    return -1
}

function Find-SwBacktick([string]$T, [int]$Open) {
    $i = $Open + 1
    while ($i -lt $T.Length) {
        if ($T[$i] -eq '\') { $i += 2; continue }
        if ($T[$i] -eq '`') { return $i }
        $i++
    }
    return -1
}

function Read-SwDollar([string]$T, [int]$I, $St, [bool]$Quoted) {
    # $T[$I] is '$'. Appends the expansion to the word (not typed text), queues a $( ) body, returns the next index.
    $n = $T.Length
    if ($I + 1 -lt $n -and $T[$I + 1] -eq '(') {
        $j = Find-SwClose $T ($I + 1)
        if ($j -lt 0) { $j = $n - 1 }
        if (-not ($I + 2 -lt $n -and $T[$I + 2] -eq '(')) { $St.Nested.Add($T.Substring($I + 2, [Math]::Max(0, $j - $I - 2))) }
        Add-SwText $St $T.Substring($I, $j - $I + 1) $false
        return ($j + 1)
    }
    if ($I + 1 -lt $n -and $T[$I + 1] -eq '{') {
        $j = $T.IndexOf('}', $I + 2)
        if ($j -lt 0) { $j = $n - 1 }
        Add-SwText $St $T.Substring($I, $j - $I + 1) $false
        return ($j + 1)
    }
    if (-not $Quoted -and $I + 1 -lt $n -and $T[$I + 1] -eq "'") {   # $'...' with backslash escapes
        $j = $I + 2
        while ($j -lt $n -and $T[$j] -ne "'") { if ($T[$j] -eq '\') { $j++ }; $j++ }
        $j = [Math]::Min($j, $n)
        Add-SwText $St $T.Substring($I + 2, [Math]::Max(0, $j - $I - 2)) $true
        return ($j + 1)
    }
    $m = $SwVarName.Match($T, $I + 1)
    if ($m.Success) {
        Add-SwText $St ('$' + $m.Value) $false
        return ($I + 1 + $m.Length)
    }
    Add-SwText $St '$' $true
    return ($I + 1)
}

function Read-SwDoubleQuoted([string]$T, [int]$I, $St) {
    # $I is just after an opening ". -> the index after the closing quote.
    $n = $T.Length
    $St.InWord = $true
    while ($I -lt $n) {
        $k = $T.IndexOfAny($SwQuotedSpecials, $I)
        if ($k -lt 0) { Add-SwText $St $T.Substring($I) $true; return $n }
        if ($k -gt $I) { Add-SwText $St $T.Substring($I, $k - $I) $true }
        $c = $T[$k]
        if ($c -eq '"') { return ($k + 1) }
        if ($c -eq '\') {
            if ($k + 1 -lt $n) {
                $nx = [string]$T[$k + 1]
                if ($nx -eq '"' -or $nx -eq '\' -or $nx -eq '$' -or $nx -eq '`') { Add-SwText $St $nx $true }
                elseif ($nx -ne "`n") { Add-SwText $St ('\' + $nx) $true }
            }
            $I = $k + 2; continue
        }
        if ($c -eq '$') { $I = Read-SwDollar $T $k $St $true; continue }
        # a backtick
        $j = Find-SwBacktick $T $k
        if ($j -lt 0) { $j = $n }
        $St.Nested.Add($T.Substring($k + 1, [Math]::Max(0, [Math]::Min($j, $n) - $k - 1)))
        Add-SwText $St '`' $false
        $I = $j + 1
    }
    return $n
}

function Get-SwPosixParse([string]$Text) {
    # -> the parse state: .Pipes (pipelines of simple commands, each with its words, redirections and heredoc text)
    # and .Nested (the bodies of $( ), backticks, ( ) and <( ), judged on their own).
    $st = New-SwState
    $here = [System.Collections.Generic.List[object]]::new()
    $T = $Text; $n = $T.Length; $i = 0
    while ($i -lt $n) {
        $k = $T.IndexOfAny($SwSpecials, $i)
        if ($k -lt 0) { Add-SwText $st $T.Substring($i) $true; break }
        if ($k -gt $i) { Add-SwText $st $T.Substring($i, $k - $i) $true; $i = $k }
        $c = $T[$i]
        if ($c -eq ' ' -or $c -eq "`t" -or $c -eq "`r") { Complete-SwWord $st; $i++; continue }
        if ($c -eq "`n") {
            Complete-SwPipe $st
            $i++
            foreach ($h in $here) {
                $r = Read-SwHeredoc $T $i $h.Delim $h.Strip
                $h.Cmd.Stdin = $r[0]
                $i = $r[1]
            }
            $here.Clear()
            continue
        }
        if ($c -eq '#') {
            if ($st.InWord) { Add-SwText $st '#' $true; $i++; continue }
            $j = $T.IndexOf("`n", $i)
            if ($j -lt 0) { $i = $n } else { $i = $j }
            continue
        }
        if ($c -eq '\') {
            if ($i + 1 -ge $n) { $i++; continue }
            $nx = $T[$i + 1]
            if ($nx -eq "`n") { $i += 2; continue }
            if ($nx -eq "`r" -and $i + 2 -lt $n -and $T[$i + 2] -eq "`n") { $i += 3; continue }
            Add-SwText $st ([string]$nx) $true; $i += 2; continue
        }
        if ($c -eq "'") {
            $j = $T.IndexOf("'", $i + 1)
            if ($j -lt 0) { Add-SwText $st $T.Substring($i + 1) $true; $i = $n }
            else { Add-SwText $st $T.Substring($i + 1, $j - $i - 1) $true; $i = $j + 1 }
            continue
        }
        if ($c -eq '"') { $i = Read-SwDoubleQuoted $T ($i + 1) $st; continue }
        if ($c -eq '$') { $i = Read-SwDollar $T $i $st $false; continue }
        if ($c -eq '`') {
            $j = Find-SwBacktick $T $i
            if ($j -lt 0) { $j = $n }
            $st.Nested.Add($T.Substring($i + 1, [Math]::Max(0, [Math]::Min($j, $n) - $i - 1)))
            Add-SwText $st '`' $false
            $i = $j + 1; continue
        }
        if ($c -eq '(') {
            $j = Find-SwClose $T $i
            if ($j -lt 0) { $j = $n }
            $st.Nested.Add($T.Substring($i + 1, [Math]::Max(0, [Math]::Min($j, $n) - $i - 1)))
            $i = $j + 1; continue
        }
        if ($c -eq ')' -or $c -eq ';') { Complete-SwPipe $st; $i++; continue }
        if ($c -eq '&') {
            if ($i + 1 -lt $n -and $T[$i + 1] -eq '&') { Complete-SwPipe $st; $i += 2; continue }
            if ($i + 1 -lt $n -and $T[$i + 1] -eq '>') {   # &> file, &>> file
                Complete-SwWord $st
                $op = '&>'; $i += 2
                if ($i -lt $n -and $T[$i] -eq '>') { $op = '&>>'; $i++ }
                $r = [pscustomobject]@{ Op = $op; Fd = ''; Target = $null }
                $st.Cmd.Redirs.Add($r); $st.Redir = $r
                continue
            }
            Complete-SwPipe $st; $i++; continue
        }
        if ($c -eq '|') {
            if ($i + 1 -lt $n -and $T[$i + 1] -eq '|') { Complete-SwPipe $st; $i += 2; continue }
            Complete-SwCommand $st
            if ($i + 1 -lt $n -and $T[$i + 1] -eq '&') { $i += 2 } else { $i++ }
            continue
        }
        # what is left is < or >
        if ($i + 1 -lt $n -and $T[$i + 1] -eq '(') {   # process substitution <( ) / >( )
            Complete-SwWord $st
            $j = Find-SwClose $T ($i + 1)
            if ($j -lt 0) { $j = $n }
            $st.Nested.Add($T.Substring($i + 2, [Math]::Max(0, [Math]::Min($j, $n) - $i - 2)))
            $i = $j + 1; continue
        }
        $fd = ''
        if ($st.InWord -and $st.Sb.ToString() -match '^\d+$') { $fd = $st.Sb.ToString(); $null = $st.Sb.Clear(); $st.InWord = $false; $st.Lit = $false }
        else { Complete-SwWord $st }
        if ($c -eq '<' -and $i + 2 -lt $n -and $T[$i + 1] -eq '<' -and $T[$i + 2] -eq '<') {
            $st.HereString = $true; $i += 3; continue
        }
        if ($c -eq '<' -and $i + 1 -lt $n -and $T[$i + 1] -eq '<') {
            $j = $i + 2; $strip = $false
            if ($j -lt $n -and $T[$j] -eq '-') { $strip = $true; $j++ }
            while ($j -lt $n -and ($T[$j] -eq ' ' -or $T[$j] -eq "`t")) { $j++ }
            $m = $SwHeredocDelimiter.Match($T, $j)
            if ($m.Success) {
                $st.Cmd.Stdin = ''
                $here.Add([pscustomobject]@{ Cmd = $st.Cmd; Delim = $m.Groups[2].Value; Strip = $strip })
                $i = $j + $m.Length
            } else { $i = $j }
            continue
        }
        $j = $i + 1
        while ($j -lt $n -and ($T[$j] -eq '<' -or $T[$j] -eq '>' -or $T[$j] -eq '|')) { $j++ }
        $op = $T.Substring($i, $j - $i)
        $r = [pscustomobject]@{ Op = $op; Fd = $fd; Target = $null }
        $st.Cmd.Redirs.Add($r)
        if ($j -lt $n -and $T[$j] -eq '&') {   # >&2, <&-, or >& file
            $r.Op = $op + '&'
            $j++
            $s = $j
            while ($j -lt $n -and ([string]$T[$j] -match '[0-9-]')) { $j++ }
            if ($j -gt $s) { $r.Target = $T.Substring($s, $j - $s) } else { $st.Redir = $r }
        } else { $st.Redir = $r }
        if ($op.StartsWith('<') -and $op -ne '<>') { $st.Cmd.StdinFile = $true }
        $i = $j
    }
    Complete-SwPipe $st
    return $st
}

function Get-SwStart([string[]]$W) {
    # -> the index of the command name: past assignments, keywords and wrappers (sudo, env X=1, timeout 60, nice -n 5).
    $o = 0
    while ($o -lt $W.Count) {
        $word = $W[$o]
        if ($word -cmatch '^[A-Za-z_][A-Za-z0-9_]*(\[[^\]]*\])?\+?=') { $o++; continue }
        if ($SwKeywords.ContainsKey($word)) { $o++; continue }
        $nm = Get-SwName $word
        if (-not $SwWrappers.ContainsKey($nm)) { break }
        $o++
        while ($o -lt $W.Count -and $W[$o].StartsWith('-') -and $W[$o] -ne '-') {
            if (($nm -eq 'nice' -and $W[$o] -eq '-n') -or (($nm -eq 'sudo' -or $nm -eq 'doas') -and @('-u', '-g', '-C', '-D', '-h', '-p', '-U') -ccontains $W[$o]) -or ($nm -eq 'timeout' -and @('-s', '-k', '--signal', '--kill-after') -contains $W[$o])) { $o++ }
            $o++
        }
        if ($nm -eq 'timeout' -and $o -lt $W.Count -and $W[$o] -match '^[\d.]+[smhd]?$') { $o++ }
    }
    return $o
}

function Test-SwFileOutput($R) {
    # -> $true when the redirection sends standard output to a file (not a descriptor, not a sink)
    if ($null -eq $R.Target) { return $false }
    $op = $R.Op
    if ($op -eq '&>' -or $op -eq '&>>') { return -not (Test-SwSink $R.Target) }
    if ($R.Fd -ne '' -and $R.Fd -ne '1') { return $false }
    if ($op -eq '>' -or $op -eq '>>' -or $op -eq '>|') { return -not (Test-SwSink $R.Target) }
    if ($op -eq '>&' -and $R.Target -notmatch '^[0-9-]+$') { return -not (Test-SwSink $R.Target) }
    return $false
}

function Test-SwPrintfTyped([string[]]$A, [bool[]]$L) {
    # printf '%s\n' "$x" types nothing; printf 'done\n' does.
    $i = 0
    while ($i -lt $A.Count -and $A[$i].StartsWith('-') -and $A[$i] -ne '-') { if ($A[$i] -eq '-v') { $i++ }; $i++ }
    if ($i -ge $A.Count) { return $false }
    if ($L[$i] -and ($A[$i] -replace '%[-+ #0]*(\d+|\*)?(\.(\d+|\*))?[a-zA-Z%]', '' -replace '\\[abefnrtv\\0]', '').Trim().Length -gt 0) { return $true }
    for ($q = $i + 1; $q -lt $A.Count; $q++) { if ($L[$q]) { return $true } }
    return $false
}

function Test-SwPosixCommand($Ctx, [string]$Name, [string[]]$A, [bool[]]$L, $InText, [int]$Depth) {
    # -> @(typed output?, that text) for one simple command; adds a finding for tee or an inline program that writes.
    $inTyped = $null -ne $InText
    if ($Name -eq 'echo') {
        $i = 0
        while ($i -lt $A.Count -and $A[$i] -cmatch '^-[neE]+$') { $i++ }
        for ($q = $i; $q -lt $A.Count; $q++) { if ($L[$q]) { return @($true, ($A[$i..($A.Count - 1)] -join ' ')) } }
        return @($false, $null)
    }
    if ($Name -eq 'printf') {
        if (Test-SwPrintfTyped $A $L) { return @($true, ($A -join ' ')) }
        return @($false, $null)
    }
    if ($Name -eq 'cat') {
        $ops = @($A | Where-Object { $_ -eq '-' -or -not $_.StartsWith('-') })
        if ($inTyped -and ($ops.Count -eq 0 -or $ops -contains '-')) { return @($true, $InText) }
        return @($false, $null)
    }
    if ($Name -eq 'tee') {
        if (-not $inTyped) { return @($false, $null) }
        $after = $false
        foreach ($word in $A) {
            if (-not $after -and $word -eq '--') { $after = $true; continue }
            if (-not $after -and $word.StartsWith('-')) { continue }
            if (-not (Test-SwSink $word)) { Add-SwFinding $Ctx "'tee $word' fed typed text" }
        }
        return @($true, $InText)
    }
    if ($SwShells.ContainsKey($Name)) {
        $code = Get-SwShellCode $A $InText
        if ($code) { Test-SwPosix $Ctx $code ($Depth + 1) }
        return @($false, $null)
    }
    if ($Name -eq 'powershell' -or $Name -eq 'pwsh') {
        $code = Get-SwPsCode $A $InText
        if ($code) { Test-SwPowerShell $Ctx $code ($Depth + 1) }
        return @($false, $null)
    }
    $null = Test-SwInterpreter $Ctx $Name $A $InText
    return @($false, $null)
}

function Test-SwPosix($Ctx, [string]$Text, [int]$Depth) {
    if ($Depth -gt $SwMaxDepth -or [string]::IsNullOrWhiteSpace($Text)) { return }
    $st = Get-SwPosixParse $Text
    foreach ($b in $st.Nested) { Test-SwPosix $Ctx $b ($Depth + 1) }
    foreach ($pipe in $st.Pipes) {
        $prevTyped = $false; $prevText = $null
        for ($p = 0; $p -lt $pipe.Count; $p++) {
            $c = $pipe[$p]
            $w = [string[]]$c.Words.ToArray()
            $l = [bool[]]$c.Lits.ToArray()
            $o = Get-SwStart $w
            $name = ''
            $rest = [string[]]@(); $restLit = [bool[]]@()
            if ($o -lt $w.Count) {
                $name = Get-SwName $w[$o]
                if ($o + 1 -lt $w.Count) { $rest = [string[]]$w[($o + 1)..($w.Count - 1)]; $restLit = [bool[]]$l[($o + 1)..($w.Count - 1)] }
            }
            $inText = $null
            if ($null -ne $c.Stdin) { $inText = $c.Stdin }
            elseif ($p -gt 0 -and $prevTyped -and -not $c.StdinFile) { $inText = $prevText }
            $typed = $false; $outText = $null
            if ($name) {
                $r = Test-SwPosixCommand $Ctx $name $rest $restLit $inText $Depth
                $typed = $r[0]; $outText = $r[1]
            }
            foreach ($rd in $c.Redirs) {
                if (Test-SwFileOutput $rd) {
                    if ($typed) { Add-SwFinding $Ctx "'$name ... $($rd.Op) $($rd.Target)' writes typed text into $($rd.Target)" }
                    $typed = $false
                }
            }
            $prevTyped = $typed
            $prevText = $outText
            if ($typed -and $null -eq $prevText) { $prevText = '' }
        }
    }
}

# ------------------------------------------------------------------------------------------- powershell

function ConvertTo-SwPs5Text([string]$T) {
    # Windows PowerShell 5.1 cannot parse && and ||; for finding the commands, ; is equivalent.
    if ($T.IndexOf('&&') -lt 0 -and $T.IndexOf('||') -lt 0) { return $T }
    $sb = [System.Text.StringBuilder]::new(); $q = $null; $i = 0; $n = $T.Length
    while ($i -lt $n) {
        $c = $T[$i]
        if ($q) {
            $null = $sb.Append($c)
            if ($c -eq '`' -and $q -eq '"' -and $i + 1 -lt $n) { $null = $sb.Append($T[$i + 1]); $i += 2; continue }
            if ($c -eq $q) { $q = $null }
            $i++; continue
        }
        if ($c -eq "'" -or $c -eq '"') { $q = $c; $null = $sb.Append($c); $i++; continue }
        if ($i + 1 -lt $n -and (($c -eq '&' -and $T[$i + 1] -eq '&') -or ($c -eq '|' -and $T[$i + 1] -eq '|'))) {
            $null = $sb.Append('; '); $i += 2; continue
        }
        $null = $sb.Append($c); $i++
    }
    return $sb.ToString()
}

function Get-SwPsStatementExpr($S) {
    # -> the one expression a statement is, or $null
    if ($S -is [System.Management.Automation.Language.CommandExpressionAst]) { return $S.Expression }
    if ($S -is [System.Management.Automation.Language.PipelineAst] -and $S.PipelineElements.Count -eq 1 -and
        $S.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst]) {
        return $S.PipelineElements[0].Expression
    }
    return $null
}

function Test-SwPsLiteral($E, $Lits) {
    # -> $true when the expression is text typed into the command: a string, a here-string, an array or sum of them,
    # or a variable this command line assigned one to.
    if ($null -eq $E) { return $false }
    # An empty string carries no text to change, like echo -n > f in bash.
    if ($E -is [System.Management.Automation.Language.StringConstantExpressionAst]) { return ($E.Value.Length -gt 0) }
    if ($E -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
        return (($E.Value -replace '\$\{[^}]*\}|\$\([^)]*\)|\$[\w:]+', '').Trim().Length -gt 0)
    }
    if ($E -is [System.Management.Automation.Language.ConstantExpressionAst]) { return $true }
    if ($E -is [System.Management.Automation.Language.VariableExpressionAst]) {
        return $Lits.ContainsKey($E.VariablePath.UserPath.ToLowerInvariant())
    }
    if ($E -is [System.Management.Automation.Language.ArrayLiteralAst]) {
        foreach ($x in $E.Elements) { if (-not (Test-SwPsLiteral $x $Lits)) { return $false } }
        return $true
    }
    if ($E -is [System.Management.Automation.Language.ArrayExpressionAst]) {
        $sts = @($E.SubExpression.Statements)
        if ($sts.Count -eq 0) { return $false }
        foreach ($s in $sts) { if (-not (Test-SwPsLiteral (Get-SwPsStatementExpr $s) $Lits)) { return $false } }
        return $true
    }
    if ($E -is [System.Management.Automation.Language.ParenExpressionAst]) { return (Test-SwPsLiteral (Get-SwPsStatementExpr $E.Pipeline) $Lits) }
    if ($E -is [System.Management.Automation.Language.ConvertExpressionAst]) { return (Test-SwPsLiteral $E.Child $Lits) }
    if ($E -is [System.Management.Automation.Language.BinaryExpressionAst]) {
        $op = [string]$E.Operator
        if ($op -eq 'Plus') { return ((Test-SwPsLiteral $E.Left $Lits) -and (Test-SwPsLiteral $E.Right $Lits)) }
        if ($op -eq 'Format') { return (Test-SwPsLiteral $E.Left $Lits) }
    }
    return $false
}

function Get-SwPsText($E) {
    if ($E -is [System.Management.Automation.Language.StringConstantExpressionAst]) { return $E.Value }
    if ($E -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) { return $E.Value }
    if ($E -is [System.Management.Automation.Language.CommandParameterAst]) {
        $t = '-' + $E.ParameterName
        if ($E.Argument) { $t += ':' + (Get-SwPsText $E.Argument) }
        return $t
    }
    return $E.Extent.Text
}

function Get-SwPsArgs($Cmd) {
    # -> named arguments (lower-case parameter name -> argument, or $true for a switch) and positional ones
    $named = @{}
    $pos = [System.Collections.Generic.List[object]]::new()
    $els = $Cmd.CommandElements
    $i = 1
    while ($i -lt $els.Count) {
        $e = $els[$i]
        if ($e -is [System.Management.Automation.Language.CommandParameterAst]) {
            $n = $e.ParameterName.ToLowerInvariant()
            if ($e.Argument) { $named[$n] = $e.Argument }
            elseif ($SwPsSwitches.ContainsKey($n)) { $named[$n] = $true }
            elseif ($i + 1 -lt $els.Count -and $els[$i + 1] -isnot [System.Management.Automation.Language.CommandParameterAst]) { $named[$n] = $els[$i + 1]; $i++ }
            else { $named[$n] = $true }
        } else { $pos.Add($e) }
        $i++
    }
    return [pscustomobject]@{ Named = $named; Pos = $pos }
}

function Get-SwPsNamed($Pa, [string[]]$Names) {
    # -> the argument of the first parameter written as one of $Names or a prefix of one (-Val for -Value)
    foreach ($k in $Pa.Named.Keys) {
        $v = $Pa.Named[$k]
        if ($v -is [bool]) { continue }
        foreach ($nm in $Names) { if ($nm.StartsWith($k)) { return $v } }
    }
    return $null
}

function Test-SwPsWriter($Ctx, [string]$Name, $Path, [bool]$Typed) {
    if (-not $Typed -or $null -eq $Path) { return }
    $t = Get-SwPsText $Path
    if (Test-SwSink $t) { return }
    Add-SwFinding $Ctx "'$Name' writes typed text into $t"
}

function Test-SwPsCommand($Ctx, $Cmd, $Lits, [bool]$PrevTyped, $PrevText, [int]$Depth) {
    # -> @(typed output?, that text)
    $raw = $Cmd.GetCommandName()
    if (-not $raw) { return @($false, $null) }
    $name = Get-SwName $raw
    $pa = Get-SwPsArgs $Cmd
    if (@('set-content', 'sc', 'add-content', 'ac') -contains $name) {
        $path = Get-SwPsNamed $pa @('path', 'literalpath', 'lp', 'pspath')
        $at = 0
        if ($null -eq $path -and $pa.Pos.Count -gt 0) { $path = $pa.Pos[0]; $at = 1 }
        $val = Get-SwPsNamed $pa @('value')
        if ($null -eq $val -and $pa.Pos.Count -gt $at) { $val = $pa.Pos[$at] }
        if ($null -ne $val) { $typed = Test-SwPsLiteral $val $Lits } else { $typed = $PrevTyped }
        Test-SwPsWriter $Ctx $raw $path $typed
        return @($false, $null)
    }
    if ($name -eq 'out-file' -or $name -eq 'tee-object' -or $name -eq 'tee') {
        $path = Get-SwPsNamed $pa @('filepath', 'path', 'literalpath', 'lp', 'pspath')
        if ($null -eq $path -and $pa.Pos.Count -gt 0) { $path = $pa.Pos[0] }
        $in = Get-SwPsNamed $pa @('inputobject')
        if ($null -ne $in) { $typed = Test-SwPsLiteral $in $Lits } else { $typed = $PrevTyped }
        Test-SwPsWriter $Ctx $raw $path $typed
        if ($name -eq 'out-file') { return @($false, $null) }
        return @($typed, $PrevText)
    }
    if ($name -eq 'new-item' -or $name -eq 'ni') {
        $val = Get-SwPsNamed $pa @('value')
        if ($null -ne $val -and (Test-SwPsLiteral $val $Lits)) {
            $path = Get-SwPsNamed $pa @('path', 'name')
            if ($null -eq $path -and $pa.Pos.Count -gt 0) { $path = $pa.Pos[0] }
            Test-SwPsWriter $Ctx $raw $path $true
        }
        return @($false, $null)
    }
    if (@('echo', 'write', 'write-output') -contains $name) {
        foreach ($e in $pa.Pos) {
            if (Test-SwPsLiteral $e $Lits) { return @($true, ((@($pa.Pos | ForEach-Object { Get-SwPsText $_ })) -join ' ')) }
        }
        return @($false, $null)
    }
    if ($name -eq 'out-string') { return @($PrevTyped, $PrevText) }
    $words = [string[]]@($Cmd.CommandElements | Select-Object -Skip 1 | ForEach-Object { Get-SwPsText $_ })
    $inText = $null
    if ($PrevTyped) { $inText = $PrevText; if ($null -eq $inText) { $inText = '' } }
    if ($SwShells.ContainsKey($name)) {
        $code = Get-SwShellCode $words $inText
        if ($code) { Test-SwPosix $Ctx $code ($Depth + 1) }
        return @($false, $null)
    }
    if ($name -eq 'powershell' -or $name -eq 'pwsh') {
        $code = Get-SwPsCode $words $inText
        if ($code) { Test-SwPowerShell $Ctx $code ($Depth + 1) }
        return @($false, $null)
    }
    $null = Test-SwInterpreter $Ctx $name $words $inText
    return @($false, $null)
}

function Test-SwPowerShell($Ctx, [string]$Text, [int]$Depth) {
    if ($Depth -gt $SwMaxDepth -or [string]::IsNullOrWhiteSpace($Text)) { return }
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput((ConvertTo-SwPs5Text $Text), [ref]$tokens, [ref]$errors)
    $lits = @{}
    foreach ($a in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
        $left = $a.Left
        if ($left -is [System.Management.Automation.Language.ConvertExpressionAst]) { $left = $left.Child }
        if ($left -isnot [System.Management.Automation.Language.VariableExpressionAst]) { continue }
        $vn = $left.VariablePath.UserPath.ToLowerInvariant()
        if ([string]$a.Operator -eq 'Equals' -and (Test-SwPsLiteral (Get-SwPsStatementExpr $a.Right) $lits)) { $lits[$vn] = $true }
        elseif ([string]$a.Operator -ne 'PlusEquals' -or -not (Test-SwPsLiteral (Get-SwPsStatementExpr $a.Right) $lits)) { $lits.Remove($vn) }
    }
    foreach ($pl in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.PipelineAst] }, $true)) {
        $prevTyped = $false; $prevText = $null
        foreach ($el in $pl.PipelineElements) {
            $typed = $false; $outText = $null
            if ($el -is [System.Management.Automation.Language.CommandExpressionAst]) {
                if (Test-SwPsLiteral $el.Expression $lits) { $typed = $true; $outText = Get-SwPsText $el.Expression }
            } elseif ($el -is [System.Management.Automation.Language.CommandAst]) {
                $r = Test-SwPsCommand $Ctx $el $lits $prevTyped $prevText $Depth
                $typed = $r[0]; $outText = $r[1]
            }
            foreach ($rd in $el.Redirections) {
                if ($rd -isnot [System.Management.Automation.Language.FileRedirectionAst]) { continue }
                $from = [string]$rd.FromStream
                if ($from -ne 'Output' -and $from -ne 'All') { continue }
                $t = Get-SwPsText $rd.Location
                if ($typed -and -not (Test-SwSink $t)) { Add-SwFinding $Ctx "'$($el.Extent.Text.Split("`n")[0].Trim()) > $t' writes typed text into $t" }
                $typed = $false
            }
            $prevTyped = $typed; $prevText = $outText
        }
    }
    foreach ($m in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) {
        if (-not $m.Static -or $m.Expression -isnot [System.Management.Automation.Language.TypeExpressionAst]) { continue }
        if ($m.Expression.TypeName.FullName -notmatch '^(System\.)?IO\.File$') { continue }
        if ($m.Member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { continue }
        if ($m.Member.Value -notmatch '^(WriteAllText|WriteAllLines|AppendAllText|AppendAllLines)$') { continue }
        $argv = @($m.Arguments)
        if ($argv.Count -lt 2 -or -not (Test-SwPsLiteral $argv[1] $lits)) { continue }
        $t = Get-SwPsText $argv[0]
        if (-not (Test-SwSink $t)) { Add-SwFinding $Ctx "'[IO.File]::$($m.Member.Value)' writes typed text into $t" }
    }
}

# ---------------------------------------------------------------------------------------------- the answer

function Get-SwPayload([string]$Raw) {
    # -> @{ Command; PowerShell } for a Claude Code Bash or PowerShell call, $null for anything else (Copilot CLI too)
    try { $data = $Raw | ConvertFrom-Json } catch { return $null }
    if ($null -eq $data -or $data.PSObject.Properties.Match('toolName').Count -gt 0) { return $null }
    $tool = [string]$data.tool_name
    if ($tool -ne 'Bash' -and $tool -ne 'PowerShell') { return $null }
    $cmd = ''
    if ($data.tool_input -and $data.tool_input.command -is [string]) { $cmd = [string]$data.tool_input.command }
    return [pscustomobject]@{ Command = $cmd; PowerShell = ($tool -eq 'PowerShell') }
}

function Format-SwReason($Findings) {
    $shown = @($Findings | Select-Object -First 3)
    $more = ''
    if ($Findings.Count -gt 3) { $more = " (and $($Findings.Count - 3) more)" }
    return ('Blocked by the shell-write guard: ' + ($shown -join '; ') + $more + '. Write file content with the Edit ' +
        'or Write tool, not as text typed into a shell command: Git Bash halves each doubled backslash in a quoted ' +
        'argument, a heredoc included, and in a PowerShell double-quoted string or here-string $ expands and backtick ' +
        'escapes become control characters, so the file gets other text than you typed. For a longer edit, write a ' +
        'script file with the Write tool and run it (python <file>) - the self-review skill, section "File content ' +
        'written by a shell command". A command''s own output sent to a file (git diff > x.patch) and a heredoc fed ' +
        'to a command that writes no file (git commit -F - <<EOF) are not blocked.')
}

function Format-SwAnswer([string]$Decision, [string]$Reason) {
    $inner = [ordered]@{ hookEventName = 'PreToolUse'; permissionDecision = $Decision; permissionDecisionReason = $Reason }
    return (ConvertTo-Json -Compress -Depth 3 -InputObject ([ordered]@{ hookSpecificOutput = $inner }))
}

function Invoke-ShellWriteGuard([string]$Raw) {
    # The whole decision: the JSON answer to print, or '' for none. The tests and guard_dispatch.ps1 call this.
    $p = Get-SwPayload $Raw
    if ($null -eq $p -or [string]::IsNullOrWhiteSpace($p.Command)) { return '' }
    if (-not $SwNames.IsMatch($p.Command)) { return '' }
    $ctx = New-SwContext
    if ($p.PowerShell) { Test-SwPowerShell $ctx $p.Command 0 } else { Test-SwPosix $ctx $p.Command 0 }
    if ($ctx.Findings.Count -eq 0) { return '' }
    return (Format-SwAnswer 'deny' (Format-SwReason $ctx.Findings))
}

function Get-GuardCrashAnswer([string]$Raw, [string]$Message) {
    # -> "ask" when the command could write a file the way this guard judges, '' otherwise. Only the command is
    # tested, never the whole payload: that holds the tool's name ("PowerShell"), which $SwNames matches.
    $probe = ''
    try {
        $d = $Raw | ConvertFrom-Json
        if ($d.PSObject.Properties.Match('toolName').Count -gt 0) { return '' }
        if ($d.PSObject.Properties.Match('tool_input').Count -gt 0 -and $d.tool_input.command -is [string]) { $probe = [string]$d.tool_input.command }
    } catch {
        if ($Raw -match '"toolName"') { return '' }
        $probe = $Raw -replace '"(tool_name|hook_event_name)"\s*:\s*"[^"]*"', ''
    }
    if (-not $SwNames.IsMatch($probe)) { return '' }
    $msg = $Message -replace '[^\x20-\x7E]', '?'
    return (Format-SwAnswer 'ask' ("The shell-write guard could not check this command ($msg). Approve it only if " +
            'it writes no text typed into the command into a file; file content goes through the Edit or Write tool.'))
}

function Invoke-ShellWriteGuardMain {
    $raw = ''
    $answer = ''
    try {
        $buffer = New-Object System.IO.MemoryStream
        [Console]::OpenStandardInput().CopyTo($buffer)
        $raw = [System.Text.Encoding]::UTF8.GetString($buffer.ToArray()).TrimStart([char]0xFEFF)
        $answer = Invoke-ShellWriteGuard $raw
    } catch {
        try { $answer = Get-GuardCrashAnswer $raw $_.Exception.Message } catch { $answer = '' }
        try { [Console]::Error.WriteLine('shell-write guard: ' + $_.Exception.Message) } catch { }
    }
    if ($answer) {
        try {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($answer)
            $out = [Console]::OpenStandardOutput()
            $out.Write($bytes, 0, $bytes.Length)
            $out.Flush()
        } catch {
            try { Write-Output $answer } catch { }
        }
    }
}

if ($GuardRunAsHook) {
    Invoke-ShellWriteGuardMain
    exit 0
}
