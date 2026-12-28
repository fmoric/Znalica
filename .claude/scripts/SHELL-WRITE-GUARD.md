# Shell-write guard — file content goes through the edit and write tools

The self-review skill says: write file content with the edit or write tool, never as text typed into a shell command
(section *File content written by a shell command*). On Windows the text changes on its way: the MSYS runtime behind
Git Bash halves each doubled backslash in a quoted argument, a quoted heredoc included, and in a PowerShell
double-quoted string or here-string `$` expands and backtick escapes become control characters. An edit script meant to
write `\\agent_runs` once wrote a bell character into a changelog. This guard turns the instruction into a refusal in
Claude Code, so an agent that forgets it gets told before the file is written.

## What it refuses

`.claude/scripts/shell_write_guard.ps1` runs before every Bash and PowerShell tool command and **denies** one that
writes text typed into the command into a file. The deny reason names the edit and write tools and the script-file
route: write a script file with the write tool, then run it (`python <file>`). It looks into every simple command of
the line, inside `$( )`, backticks, `bash -c`, a heredoc fed to `bash` and `powershell -Command` too:

- typed text sent to a file with `>`, `>>`, `>|`, `&>`, `&>>` or `>& file`: from `echo` or `printf` with literal text,
  or from `cat` reading a heredoc, a here-string or typed text piped to it (`cat > f <<EOF`, `cat <<'EOF' > f`,
  `echo x >> f`);
- `tee` fed typed text, with a file operand (`echo x | tee f`, `tee f <<EOF`);
- an inline `python`, `node`, `perl` or `ruby` program (`-c`, `-e`, a heredoc or here-string, typed text piped in)
  that opens a file for writing or calls a file-writing function: `open(f, 'w')`, `.write_text(`, `writeFileSync`,
  `createWriteStream`, perl `open(F, '>f')`, ruby `File.write`, and the like;
- in PowerShell: `Set-Content`, `Add-Content`, `Out-File`, `Tee-Object` and `New-Item -Value` given literal text or a
  here-string (or a variable assigned one earlier in the same command), a literal sent to a file with `>`, and
  `[IO.File]::WriteAllText`, `WriteAllLines`, `AppendAllText` and `AppendAllLines` with literal content.

## What it lets through

- A heredoc fed to a command that writes no project file: `git commit -F - <<EOF`, `gh pr create --body-file -`,
  `cat <<EOF | some-tool`.
- Output sent to `/dev/null`, `$null` or `NUL`, and `2>&1`.
- A command's own output sent to a file: `git diff > x.patch`, `ls > out.txt`, `Get-Content a | Set-Content b`.
- An inline program that only reads, and running a script file (`python tools/x.py`).
- An empty string (`echo -n > f`, `'' | Out-File f`): there is no text to change.

## What it cannot see

It stops the habit, not a determined agent; it is not a security boundary. Each of these passes:

- in-place edits: `sed -i`, `perl -i`, PowerShell `(Get-Content f) -replace ... | Set-Content f`;
- a group's output: `{ echo a; } > f`, `( echo a ) > f`;
- typed text through a filter: `sort <<EOF > f`, `python -c "print('x')" > f`;
- text from a variable it did not see assigned (`echo $X > f`), or built at run time;
- a program that writes on its own: `os.system`, `subprocess`, `to_csv`, `savetxt`, a `[IO.StreamWriter]`, an open
  mode chosen by an expression;
- `cmd /c`, `powershell -EncodedCommand`, and anything inside a script file;
- **past 8 levels of nesting** it stops looking.

## Where it runs

Claude Code only. Since 0.269.0 the guards share one `hooks.PreToolUse` entry in `.claude/settings.json`, which starts
`.claude/scripts/guard_dispatch.ps1`, which runs each guard installed beside it (`GUARD-DISPATCH.md`): this one after
the full-suite guard and before the git guard. It has no entry and no GitHub Copilot CLI hook file of its own. Beside
another guard it adds no process start; where it is the only guard, the shared entry's one PowerShell start is its cost. **Copilot CLI is not covered:** the shared
entry does nothing there. Windows only, like the other guards. If the guard itself fails on a command that could
write a file, it asks rather than passing it silently.

## Tests

`powershell -NoProfile -ExecutionPolicy RemoteSigned -File .claude/scripts/tests/test_shell_write_guard.ps1` prints
`N/N passed`. An exact `permissions.allow` rule lets an agent run it without a prompt, in auto mode too.

## To turn it off

Delete `.claude/scripts/shell_write_guard.ps1` (the dispatcher skips a guard whose script is gone; delete the shared
entry only if no other guard is left, see `GUARD-DISPATCH.md`), the `Edit(/.claude/scripts/shell_write_guard.*)` ask
rule, the two allow rules that name `test_shell_write_guard.ps1`, and the `Edit(/.claude/scripts/tests/**)` ask rule
too if no other guard's test is left, from `.claude/settings.json`, and answer no to the shell-write guard question on
the next re-delivery.
