# The context status line

`.claude/scripts/statusline/` holds a Claude Code status line that shows **how full the context is, two ways**
(0.231.0, the `status_line` option):

```
[####......] 41% of auto-compact window (164k of ~400k)
[##........] 16% of full window (164k of 1M)
```

(In the terminal the bars are solid and light blocks, green below 70 %, yellow below 90 %, red from 90 %.)

**Why two.** Since Claude Code 2.1.336 the status line's `used_percentage` is measured against the **auto-compact
window**: about 400k on most current 1M-window models, where Claude Code compacts the conversation. The model's full
window is larger. So a session that reads 90 % has used about 360k of a 1M window: it is near compaction, not near the
model's limit. The first line is that 90 %; the second is the same tokens against the full window, the docs' formula
`total_input_tokens * 100 / context_window_size`. The auto-compact window's size in brackets is derived, so it carries a
`~`: the tokens are `used_percentage` % of it, and a whole-number percentage makes that rough. Below 10 % it is left out,
since there it could be off by a quarter or more.

Until the first response of a session there are no tokens yet (Claude Code sends 0), and it prints *context: waiting
for the first response*. On Windows, PowerShell takes about 2 seconds to start, so a new line can lag that long (one
PC, 2026-12-10). **Use PowerShell 7 where it is installed** (0.332.0): Claude Code starts the script after every assistant message, in each open
session. On one busy PC a status line started 22 times in a minute; a start of the rich form costs 6.8 s of processor time in Windows PowerShell and 2.6 s in PowerShell 7 (2026-12-28). Claude Code only: Copilot CLI documents no status line.

## The rich form (Windows, 0.254.0)

`statusline-plus.ps1` prints two more lines above the context lines, skipping any part Claude Code does not send:

```
Opus high | my-project | feature/x ^2 *3 ?1 | PR #42 approved
time 1h02m (api 14m) | $1.50 est | +120 -30 | 5h 42% resets 11:20 | 7d 81% resets Thu 10:33 | cache warm
```

Model, effort and fast mode; the folder; the branch with commits ahead (`^`) and behind (`v`), changed (`*`) and
untracked (`?`) files; worktree and pull request. Then session time, the estimated cost, lines added and removed, the
account's 5-hour and 7-day usage with their reset times, and the prompt cache. It runs `statusline.ps1` for the
context lines in the same process. PowerShell only: there is no `.sh` twin.

**It also saves the usage** to `%LOCALAPPDATA%\claude-usage\usage.json`: the 5-hour and 7-day percentages, their
reset times and when it read them. A coordinator session reads that file to offer safe mode when the usage runs ahead, and a wind-down before the weekly limit.
It holds numbers only, and is overwritten at every update.

## Nothing runs until you turn it on

The scripts ship with the packet and do nothing on their own. A status line is a personal choice, and a project
setting would replace each teammate's own (in Claude Code, `.claude/settings.local.json` and `.claude/settings.json`
take precedence over `~/.claude/settings.json`). So it is turned on **per person, on their machine**, in the project's
`.claude/settings.local.json`, which git ignores.

`/deliver-packet` asks the person delivering, and writes the setting on a yes, unless they already have a status line.
Anyone else adds this one key to their own `.claude/settings.local.json` (create the file if it is missing), with the
project's full path in forward slashes, inside escaped quotes so a path with a space works:

- **Windows:**
  `"statusLine": { "type": "command", "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"C:/path/to/project/.claude/scripts/statusline/statusline.ps1\"" }`
  With PowerShell 7 installed, write `pwsh` in place of `powershell` (0.332.0); the rest stays, and it prints the same.
- **macOS and Linux:**
  `"statusLine": { "type": "command", "command": "sh \"/path/to/project/.claude/scripts/statusline/statusline.sh\"" }`

For the rich form on Windows, name `statusline-plus.ps1` instead of `statusline.ps1`.

It shows after your next message. **To turn it off,** delete that key. If you already have a status line in
`~/.claude/settings.json`, this key replaces it in this project; copy the two context lines into yours instead if you
want both. **Your own script saves no usage for a coordinator session** (0.293.0): copy the block *The usage file* from `statusline-plus.ps1` too, and the
lines that fill `$usage` above it, with the functions they call. On 2026-12-22 a coordinator's records said *not measured* for this reason.

## Tests

- Windows: `powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/statusline/tests/test_statusline.ps1`
  tests both scripts, `statusline.sh` through Git Bash where Git Bash is installed (otherwise its ten cases print
  `NOT RUN`). 20 cases; 30 s on one PC (2026-12-10).
- macOS and Linux: `sh .claude/scripts/statusline/tests/test_statusline.sh`, 10 cases (11 s under Git Bash on that PC).
- The rich form, Windows: `powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/statusline/tests/test_statusline_plus.ps1`,
  15 checks: both extra lines, the git counts, the optional parts, the usage file (written in a temporary folder, never
  the real one; not written without usage; a path it cannot write does not break the line), and input that is not JSON.

Each feeds fixed JSON samples and compares the printed lines: both lines; pretty-printed with a nested `current_usage`
and a `rate_limits` `used_percentage`; a deeper nested object and an earlier nested `context_window` key; a null
`used_percentage`; 0 tokens before the first response; no `context_window`; a number sent as a string; a 1.5M window
with a red bar; half-way values, which both scripts round up; and input that is not JSON.
