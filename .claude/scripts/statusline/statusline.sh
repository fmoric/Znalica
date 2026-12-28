#!/bin/sh
# Claude Code status line: how full the context is, two ways (0.231.0). The same output as statusline.ps1, for
# macOS and Linux (and Git Bash): POSIX sh and awk only, since neither jq nor Python is on every machine.
#
# Since Claude Code 2.1.336, context_window.used_percentage is measured against the auto-compact window (about 400k
# on most current 1M-window models), not the model's full window. This prints both:
#   [####......] 41% of auto-compact window (164k of ~400k)
#   [##........] 16% of full window (164k of 1M)
# Until the first response there are no tokens (total_input_tokens is 0 or absent): one "waiting" line. Input that is
# not a JSON object prints nothing. It always exits 0: a status line must never disturb the session.
# ASCII only: the bar's block characters are written as UTF-8 octal escapes.

input=$(cat 2>/dev/null) || exit 0
[ -n "$input" ] || exit 0

# A small scanner, not a pattern: it tracks strings and nesting, so it reads used_percentage, total_input_tokens and
# context_window_size only as direct keys of the top-level context_window object. (rate_limits has used_percentage
# keys too, and a nested object anywhere must not end the match early.) The JSON arrives as one string.
printf '%s' "$input" | tr '\r\n\t' '   ' | awk '
function tokens(n,   t) {
  n += 0   # a value read from the JSON is a string: compare it as a number
  if (n >= 1000000) { t = int(n / 100000 + 0.5) / 10; return t "M" }
  return int(n / 1000 + 0.5) "k"
}
function bar(p,   f, i, s, c) {
  f = int(p / 10); if (f < 0) f = 0; if (f > 10) f = 10
  c = "\033[32m"; if (p >= 90) c = "\033[31m"; else if (p >= 70) c = "\033[33m"
  s = c "["
  for (i = 0; i < 10; i++) s = s (i < f ? "\342\226\210" : "\342\226\221")
  return s "]\033[0m"
}
{ js = js $0 }
END {
  n = length(js); i = 1
  while (i <= n && substr(js, i, 1) == " ") i++
  if (substr(js, i, 1) != "{") exit 0
  depth = 0; inctx = 0; ctxdepth = 0; key = ""; lastkey = ""; expectval = 0
  pct = ""; tok = ""; size = ""
  for (; i <= n; i++) {
    ch = substr(js, i, 1)
    if (ch == "\"") {
      j = i + 1; s = ""
      while (j <= n) { c = substr(js, j, 1); if (c == "\\") { s = s substr(js, j, 2); j += 2; continue } if (c == "\"") break; s = s c; j++ }
      i = j
      if (!expectval) lastkey = s
      expectval = 0
      continue
    }
    if (ch == ":") { expectval = 1; key = lastkey; continue }
    if (ch == "{" || ch == "[") {
      depth++
      if (ch == "{" && depth == 2 && key == "context_window" && expectval) { inctx = 1; ctxdepth = 2 }
      expectval = 0; continue
    }
    if (ch == "}" || ch == "]") { if (inctx && depth == ctxdepth) inctx = 0; depth--; expectval = 0; continue }
    if (ch == ",") { expectval = 0; continue }
    if (expectval && ch ~ /[-0-9]/) {
      j = i; while (j <= n && substr(js, j, 1) ~ /[-+0-9.eE]/) j++
      v = substr(js, i, j - i); i = j - 1; expectval = 0
      if (inctx && depth == ctxdepth) {
        if (key == "used_percentage") pct = v
        else if (key == "total_input_tokens") tok = v
        else if (key == "context_window_size") size = v
      }
      continue
    }
    if (expectval && ch != " ") expectval = 0
  }
  if (pct != "" && pct + 0 < 0) pct = ""
  if (tok != "" && tok + 0 <= 0) tok = ""
  if (size != "" && size + 0 <= 0) size = ""
  lines = 0
  if (tok != "") {
    if (pct != "") {
      p = int(pct + 0.5)
      line = bar(p) " " p "% of auto-compact window (" tokens(tok)
      if (pct + 0 >= 10) line = line " of ~" tokens(tok * 100 / pct)
      print line ")"; lines++
    }
    if (size != "") {
      q = int(tok * 100 / size + 0.5)
      print bar(q) " " q "% of full window (" tokens(tok) " of " tokens(size) ")"; lines++
    }
  }
  if (lines == 0) print "context: waiting for the first response"
}'
exit 0
