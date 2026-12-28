# Claude Code status line: how full the context is, two ways (0.231.0).
#
# Since Claude Code 2.1.336, context_window.used_percentage is measured against the auto-compact window (about 400k
# on most current 1M-window models), not the model's full window, so a session reads 90 % at about 360k of 1M. This
# prints both, so a reader can see that the context is not really full:
#   [####......] 41% of auto-compact window (164k of ~400k)
#   [##........] 16% of full window (164k of 1M)
# The auto-compact window's size is derived, so it carries a "~": total_input_tokens is used_percentage % of it, and a
# whole-number percentage makes that rough, too rough below 10 %, where it is left out. The full-window share is the
# docs' formula, total_input_tokens * 100 / context_window_size.
#
# Claude Code pipes the session's JSON to stdin and shows what this prints. Until the first response there are no
# tokens (total_input_tokens is 0 or absent): one "waiting" line. Input that is not a JSON object prints nothing. It
# always exits 0: a status line must never disturb the session. statusline.sh prints the same text, by the same
# rounding (half up, on whole units or tenths of a million).
#
# Turned on per person, in .claude/settings.local.json (STATUSLINE.md). Windows PowerShell 5.1 and pwsh 7.
# ASCII only: Windows PowerShell 5.1 reads a BOM-less script as the ANSI code page, so the bar's block characters are
# built from their code points.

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
$full = [string][char]0x2588
$empty = [string][char]0x2591

# A JSON number only: a string is ignored, as statusline.sh ignores it.
function Get-Number($v) {
    if ($v -is [double] -or $v -is [int] -or $v -is [long] -or $v -is [decimal]) { return [double]$v }
    return $null
}

# Half up, as awk's int(x + 0.5) in statusline.sh, so both print the same text.
function Round-Half([double]$x) { return [int64][Math]::Floor($x + 0.5) }

function Format-Tokens([double]$n) {
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    if ($n -ge 1000000) { return ((Round-Half ($n / 100000)) / 10).ToString($inv) + 'M' }
    return (Round-Half ($n / 1000)).ToString($inv) + 'k'
}

function Format-Bar([int]$p) {
    $w = 10
    $f = [Math]::Max(0, [Math]::Min($w, [int][Math]::Floor($p / 10)))
    $c = "$esc[32m"
    if ($p -ge 90) { $c = "$esc[31m" } elseif ($p -ge 70) { $c = "$esc[33m" }
    return $c + '[' + ($full * $f) + ($empty * ($w - $f)) + ']' + "$esc[0m"
}

$cw = $j.context_window
$pct = $null; $tok = $null; $size = $null
if ($cw) {
    $pct = Get-Number $cw.used_percentage
    $tok = Get-Number $cw.total_input_tokens
    $size = Get-Number $cw.context_window_size
}
if ($null -ne $pct -and $pct -lt 0) { $pct = $null }
if ($null -ne $tok -and $tok -le 0) { $tok = $null }
if ($null -ne $size -and $size -le 0) { $size = $null }

$lines = @()
if ($null -ne $tok) {
    if ($null -ne $pct) {
        $p = Round-Half $pct
        $line = (Format-Bar $p) + " $p% of auto-compact window (" + (Format-Tokens $tok)
        if ($pct -ge 10) { $line += ' of ~' + (Format-Tokens ($tok * 100 / $pct)) }
        $lines += $line + ')'
    }
    if ($null -ne $size) {
        $q = Round-Half ($tok * 100 / $size)
        $lines += (Format-Bar $q) + " $q% of full window (" + (Format-Tokens $tok) + ' of ' + (Format-Tokens $size) + ')'
    }
}
if ($lines.Count -eq 0) { $lines += 'context: waiting for the first response' }
foreach ($l in $lines) { [Console]::Out.WriteLine($l) }
exit 0
