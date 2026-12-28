#!/bin/sh
# Tests for statusline.sh on macOS and Linux (on Windows, test_statusline.ps1 tests both scripts). Run from anywhere:
#   sh .claude/scripts/statusline/tests/test_statusline.sh
# Each case pipes a fixed JSON sample to the script and compares what it prints, colour codes removed. Prints one line
# per case and an `N/N passed` total; exits 1 on any failure. The same cases as test_statusline.ps1.

here=$(cd "$(dirname "$0")" && pwd)
script="$here/../statusline.sh"
[ -f "$script" ] || { echo "FAIL [setup] not found: $script"; exit 1; }

B=$(printf '\342\226\210'); E=$(printf '\342\226\221')
bar() { i=0; s='['; while [ $i -lt 10 ]; do if [ $i -lt "$1" ]; then s="$s$B"; else s="$s$E"; fi; i=$((i+1)); done; printf '%s]' "$s"; }
esc=$(printf '\033')

pass=0; total=0
check() {  # name, input, expected (lines joined by |), optional: red
  out=$(printf '%s' "$2" | sh "$script"); code=$?
  plain=$(printf '%s' "$out" | sed "s/$esc\[[0-9;]*m//g" | awk 'NF' | paste -sd '|' -)
  ok=1
  [ "$code" -eq 0 ] || ok=0
  [ "$plain" = "$3" ] || ok=0
  if [ "$4" = red ]; then printf '%s' "$out" | grep -q "$esc\[31m" || ok=0; fi
  total=$((total+1))
  if [ $ok -eq 1 ]; then pass=$((pass+1)); echo "PASS $1"; else echo "FAIL $1 :: exit $code; got: $plain"; fi
}

two="$(bar 4) 41% of auto-compact window (164k of ~400k)|$(bar 1) 16% of full window (164k of 1M)"
wait='context: waiting for the first response'
check 'both lines' '{"context_window":{"total_input_tokens":164000,"context_window_size":1000000,"used_percentage":41}}' "$two"
check 'pretty-printed, current_usage first, rate_limits has its own used_percentage' '{
  "rate_limits": {"five_hour": {"used_percentage": 77}},
  "context_window": {
    "current_usage": {"input_tokens": 5},
    "total_input_tokens": 164000,
    "used_percentage": 41,
    "context_window_size": 1000000
  }
}' "$two"
check 'a nested object inside current_usage, and an earlier nested context_window key' '{"workspace":{"context_window":{"used_percentage":5}},"context_window":{"current_usage":{"input_tokens":5,"cache_creation":{"x":1}},"total_input_tokens":20000,"context_window_size":200000,"used_percentage":8}}' "$(bar 0) 8% of auto-compact window (20k)|$(bar 1) 10% of full window (20k of 200k)"
check 'used_percentage null: full window only' '{"context_window":{"total_input_tokens":50000,"context_window_size":200000,"used_percentage":null}}' "$(bar 2) 25% of full window (50k of 200k)"
check 'before the first response (0 tokens): waiting line' '{"context_window":{"total_input_tokens":0,"context_window_size":200000,"used_percentage":null,"current_usage":null}}' "$wait"
check 'no context_window: waiting line' '{"model":{"display_name":"x"}}' "$wait"
check 'a number sent as a string is ignored' '{"context_window":{"total_input_tokens":"164000","context_window_size":1000000}}' "$wait"
check 'a 1.5M window and a red bar' '{"context_window":{"total_input_tokens":1425000,"context_window_size":1500000,"used_percentage":95}}' "$(bar 9) 95% of auto-compact window (1.4M of ~1.5M)|$(bar 9) 95% of full window (1.4M of 1.5M)" red
check 'half-way values round up in both scripts (1.25M, 62.5 %)' '{"context_window":{"total_input_tokens":1250000,"context_window_size":2000000,"used_percentage":62.5}}' "$(bar 6) 63% of auto-compact window (1.3M of ~2M)|$(bar 6) 63% of full window (1.3M of 2M)"
check 'garbage prints nothing' 'not json' ''

echo "$pass/$total passed"
[ "$pass" -eq "$total" ] || exit 1
exit 0
