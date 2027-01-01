# Search guard — no unbounded file search from a root

Before an agent (Claude Code or GitHub Copilot CLI, subagents included on Claude Code) runs a shell command, the
search guard reads it and **refuses a file search that walks a filesystem root, the Windows registry or a whole
drive**. The refusal tells the agent the bounded way to search instead. It also refuses `python -` and `node -` when
nothing feeds them, and a pipe after the run register (both below). Everything else passes untouched.

**Why.** In Git Bash, `/` is Git's install folder plus `/proc/registry` — the whole Windows registry — and not the C:
drive, which is `/c`. So `find / -name x.dll` can never find a file on `C:\`, and Git Bash's `find` holds a handle
for every registry key it visits. When the agent's shell goes away, `find` keeps running. On one laptop, four such
searches ran for up to 18 hours and held 13.3 million handles and about 8.6 GB of kernel memory, until memory was
96 % committed and the machine lagged (October 2026).

## What it refuses

| Command | Refused when it starts at |
|---|---|
| `find` | `/`, `/proc` or anything below it, at any depth; a drive root (`/c`, `C:\`, `/cygdrive/c`, `/mnt/c`) unless `-maxdepth` is 3 or less |
| `ls -R`, `du`, `grep -r` / `-R` | `/`, `/proc` or a drive root |
| `rg` | `/` or `/proc`; a drive root unless `--max-depth` is 3 or less |
| `Get-ChildItem` (`gci`, `dir`, `ls`) with `-Recurse` (or its alias `-s`) or `-Depth` | a drive root (`C:\`, `\`, `$env:SystemDrive\`) unless `-Depth` is 3 or less — or a name directly under one that is not a folder: with `-Recurse`, `Get-ChildItem C:\x.dll` searches all of `C:` for `x.dll` |
| `cmd /c dir … /s`, `where /r` | a drive root, or (for `dir`) a name directly under one that is not a folder: `dir C:\x.dll /s` |
| `Get-ChildItem -Recurse` on the registry | a hive root (`HKLM:\`, `HKCU:\`, `Registry::HKEY_…`) or `Registry::` itself, unless `-Depth` is 3 or less |

- **Every part of a command line counts:** after `&&`, `;` or `|`, behind `timeout`, `sudo` or `xargs`, inside
  `$( )` or backticks, inside `bash -c`, `cmd /c`, `powershell -Command`, `wsl` (including `wsl bash -c "…"`) and
  `eval`, and in a heredoc fed to a shell (`bash <<'EOF'`). `find -- /` counts as `find /`.
- **A program PowerShell computes** (`& (Join-Path …) -c "…"`, `& $bash -c "…"`) cannot be named, so its arguments
  are read as a shell's (a `-c` string, a `/c` command line, a `-Command` string) and as a command line of their own:
  `& $busybox ls -R /` is refused whatever `$busybox` is (0.190.31).
- **A `cd` earlier on the same line counts:** `cd / && find . -name x` is refused. A `cd` inside a subshell does not
  reach past it: `(cd / && ls); find . -name x` passes.
- **Text is not a command:** `echo "find / …"`, a heredoc fed to anything but a shell, or a commit message that
  mentions a search passes.
- A whole-drive search with a depth limit of 3 or less passes, for example `find /c -maxdepth 2 -name bcartifacts.cache`.

What it tells the agent to do instead: search the folder the file should be in, with a depth and a time limit —
`timeout 60 find /c/<folder> -maxdepth 6 -name '<pattern>'` or `Get-ChildItem <folder> -Recurse -Depth 6 -Filter
<pattern>` — or ask the system first: `(Get-Command <name>).Source`, `(Get-Module -ListAvailable <name>).ModuleBase`.
The `bounded_search` rule teaches the same thing before any command is written.

## An interpreter that waits for a program nobody sends (0.250.0)

`python -` and `node -` read their program from standard input. An agent that starts one without sending a program gets
a command that waits until its time limit. On Windows it can be worse: in a test on 2026-12-14, Python 3.14 took the empty
input for a console, failed, and wrote over 40 MB of the same error in under two minutes.

- **Refused:** `python -`, `python3 -`, `py -`, `uv run python -` and `node -`, with common options or behind `timeout`, when
  nothing on the command line can feed them. `< /dev/null` counts as nothing.
- **Passes:** `python - <<'EOF'`, `python - < script.py`, `cat script.py | python -`, `python -c "…"`, a script file.
- **Whatever is unclear passes too:** any other `<` on the line, a pipe before the last lone `-`, a function, an array, a `case`,
  a PowerShell script block, an option the guard does not know, and a command over 2,000 characters. So some waiting commands
  still get through. A bare `python` is not judged.
- **Claude Code only.** Copilot CLI can send input to a running shell later, so the guard cannot tell there.

## A pipe after the run register (0.334.0)

In bash, `run_register.ps1 ... -Run "<tests>" | tail` returns the exit code of `tail`. A run stopped at its budget (124), or one that
never started (75), then looks passed. Two projects reported it in December 2026; in one a stopped run was first taken as passed.

- **Refused:** a call of `run_register.ps1` with `-Run` or `-RunFile`, followed by `|` or `|&`, in Claude Code's Bash tool and Copilot CLI's `bash`.
- **Passes:** `-List` and `-History` with a pipe, a pipe inside the quoted `-Run` text, `||`, output sent to a file, a line that names `pipefail` or
  `PIPESTATUS`, and PowerShell, where the exit code stays the register's (measured in Claude Code on 2026-12-28).
- **Not seen, though the code is hidden the same way:** `; echo done` after the run; the call inside `powershell -Command`, `cmd /c`, a loop, an `if`, a
  heredoc or a script file; the script's path in a variable; Copilot CLI's `shell` tool, whose syntax the guard cannot tell.

## The leftover-process report

`leftover_processes.ps1` lists processes agent tools start — `find`, `grep`, `du`, `rg`, `bash`, `sh`, `node` and the
AL language server — that are still running more than 10 minutes after their parent process is gone, grouped by
tree, with their handle count, memory and command line, and prints the one command that stops exactly those. **It
never stops anything itself:** some may be yours, and a process started elevated can only be stopped from an
elevated shell.

A tree that runs from a Claude Code session folder (`Temp\claude\...`), or has a live child outside those names
(console hosts aside), is listed apart as *possibly a session's background job* and left out of that command: a
background command whose launching shell exited looks exactly like an orphan, and on 2026-10-20 the report offered to
stop another project's live test run that way (fixed in 0.153.2). An agent watcher (`watch_agent.sh`) is listed there too (0.301.0): on
2026-12-25 the report offered to stop one still in use. It ends by itself at its budget.

- **Claude Code** runs it when a session starts (since 0.329.0 in PowerShell directly, with no Git Bash) and shows the report when it finds something; it prints nothing
  when it finds nothing.
- **Copilot CLI** ignores a session-start hook's output, so ask the agent to run the `leftover-processes` skill, or
  run it yourself: `powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/leftover_processes.ps1`.
- **To check a stopped test run** (0.197.4): add `-Also python,postgres` (any names; `.exe` is added) to watch them
  too for that run. The session-start hook watches only the default names.

## Where it runs

- **Claude Code:** two hooks in `.claude/settings.json` — `PreToolUse` with matcher `Bash|PowerShell` for the guard,
  and `SessionStart` with matcher `startup` for the report — plus two `permissions.deny` rules as a backstop that
  works even if the hook cannot start, `Bash(find / *)` and `Bash(find /proc*)`, and `permissions.ask` rules so that
  an agent asks before editing the guard, `.github/hooks/` or `.claude/settings.json`. Exact `permissions.allow`
  rules let an agent run the tests below and the leftover report without a prompt, in auto mode too; an edit to
  either script, or to anything under `.claude/scripts/tests/`, still asks.
- **Copilot CLI:** `.github/hooks/search-guard.json`, matcher `bash|powershell|shell`. Copilot ignores a
  repository's hooks in a folder it does not trust, so trust the folder. Start Copilot at the repository root: started in a subfolder with `--trust-folder`, it ran no repository hook (measured 2026-12-21, Copilot CLI 1.0.128). **Copilot CLI 1.0.12 and later also runs
  the hooks in `.claude/settings.json`**, before 1.0.112 without `CLAUDE_PROJECT_DIR`; 1.0.112 sets it and adds `COPILOT_HOOK_DEPTH`, which the gate tests (0.199.2). So both of this guard's entries there start PowerShell and stop at once; the guard itself runs from
  `.github/hooks/search-guard.json`. If Copilot ever refuses an ordinary command with *"Denied by preToolUse hook
  from "repo settings" (hook errored)"*, an entry in `.claude/settings.json` is failing: run the tests below.
  **In autopilot** (Copilot CLI 1.0.97 and later), the guard's one **ask** — when it could not check a command — is
  answered as a deny: nobody is prompted, and the command is refused with that reason.
- **Requirements:** Windows and Windows PowerShell 5.1, which every Windows 10 and 11 machine has; PowerShell 7 is optional. No Python. On
  macOS and Linux the guard does nothing (without PowerShell there, Claude Code may show a hook error; the command still
  runs); there is no registry walk to stop, and the `bounded_search` rule
  still applies. Where PowerShell runs scripts in Constrained Language Mode (WDAC or AppLocker), the guard cannot
  read commands and lets every one through, rather than blocking them all.
- **Cost:** a new PowerShell process before each shell command. Claude Code starts PowerShell 7 where it is installed
  (since 0.252.0, by the entry's `shell` key; what it starts without 7 was not measured). An empty start took 0.6 s of processor time
  on 7 and 3.0 s on 5.1, on one busy Windows 11 PC, so **installing PowerShell 7 makes every guard cheaper**.
  Copilot CLI runs both registrations, so there it is more: the `.claude/settings.json` one alone took about 1.2 s
  in a test outside Copilot. The report adds about 2 s to the start of a Claude Code session, in the background.

## Check it, change it, remove it

- **Tests:** `powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/tests/test_search_guard.ps1`
  prints one line per case and `N/N passed`. Run it after any change to the guard.
- **To remove it:** delete `.claude/scripts/search_guard.ps1` and the `leftover_processes.ps1` entry from
  `.claude/settings.json` (the shared `guard_dispatch.ps1` entry only if no other guard is left: `GUARD-DISPATCH.md`),
  the two `find` deny rules, the `search_guard.*` and `leftover_processes.ps1` ask rules, the four allow rules that
  name `test_search_guard.ps1` or `leftover_processes.ps1`, the `Edit(/.claude/scripts/tests/**)` ask rule too, if no other guard's test is left, and `.github/hooks/search-guard.json`. A re-delivery
  asks the question again.

## What it is not

It catches the forms an agent writes by habit, to stop a mistake. It is **not a security boundary**: a search built
in a variable, run from a script file, or done by a program that walks the disk on its own is not seen. Commands you
type yourself are not covered.
