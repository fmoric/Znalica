# Guard dispatcher — one PowerShell start for all the shell-command guards

On Claude Code, one `PreToolUse` entry in `.claude/settings.json` starts `.claude/scripts/guard_dispatch.ps1` before
every shell command. It runs each guard installed beside it: the search guard, the worktree guard, the full-suite
guard, the shell-write guard, then the git guard. A guard that is not there is skipped.

**Why.** Before 0.269.0 each guard had its own entry, so each shell command started one PowerShell per guard. With
three guards that cost 6.8 s of processor time per command on PowerShell 7, against 2.8 s for one start (measured
2026-12-14 on a 20-core PC).

**A project with `GUARD-SERVER.md` beside this file** has another entry: a program that stays open runs the same guards, from this script's table.

## What it answers

- **The strongest answer wins:** deny, then ask, then no answer. When two guards answer at the same level, the first
  one's answer is written and the other reason is added after ` | `. A single answer is passed on unchanged.
- **A guard that fails while judging** answers the way it did when it ran alone: the search and worktree guards ask,
  the full-suite guard asks on a command that looks like a test run, the shell-write guard asks on a command that
  could write a file, and the git guard asks or denies as its launcher always has.
- **A guard script that fails to load** (a syntax error, a missing function) gives no answer and one line on stderr,
  `guard dispatch: the <guard> did not run: …`. The other guards still run.
- **It always exits 0**, so the hook never fails.

## Where it runs

- **Claude Code only.** The entry does nothing on Copilot CLI (it tests `COPILOT_HOOK_DEPTH`), and nothing where
  `CLAUDE_PROJECT_DIR` is not set or the PC is not Windows. Copilot CLI runs each guard from its own
  `.github/hooks/<guard>.json`, as before; the shell-write guard has none and does not run there.
- **Timeout:** 45 s. The guards run one after another under that one limit, and the git guard, last, may wait up to
  22 s for Python: at 30 s a slow git guard could run the entry out of time and lose a faster guard's deny.

## Check it, remove it

- **Tests:** `powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/tests/test_guard_dispatch.ps1`
  prints one line per case and `N/N passed`. It checks that each guard gives the same answer through the dispatcher
  as alone, how answers combine, all 32 sets of installed guards, a guard that throws or does not parse, and the
  entry under Copilot.
- **To remove one guard:** delete that guard's script (and its parts that its own `*-GUARD.md` names). The entry stays
  for the others.
- **To remove all of them:** delete the `PreToolUse` entry naming `guard_dispatch.ps1` from `.claude/settings.json`,
  its `Edit(/.claude/scripts/guard_dispatch.*)` ask rule and the two allow rules naming `test_guard_dispatch.ps1`,
  then each guard as its own `*-GUARD.md` says.
