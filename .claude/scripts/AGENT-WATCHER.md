# The agent watcher (`watch_agent.sh`)

*Since 0.295.0. Claude Code only.* The main session starts it beside a background agent that writes on a branch; it exits when the
session should look, and prints a wake word and what to do. `.claude/CLAUDE.md` says how to start it. Until 0.294.0 the script and
all its instructions stood in `CLAUDE.md`, loaded in every session and typed out again for every watcher.

| Prints | When |
|---|---|
| `ARMED <t0> (task started 17:09, now 17:31)` | At the start. Keep the number for every re-arm of this task; take the task's start from here (0.349.0), and every other time from a clock command, never from memory |
| `COMMIT` | A new commit has landed, on the named branch or on the one the worktree is on, then 2 minutes with no further commit, no file or run-log change and no register wait |
| `STALLED` | 10 minutes with none of those changes |
| `UNCOMMITTED` | Changed files, no commit for 30 minutes, no register wait, and the agent still working (0.349.0). A leftover file counts too. A re-arm counts from its own start |
| `TIMELIMIT` | The budget has passed since `t0`, even while commits land |
| `NOTE …` | The run log folder, or an extra folder, does not exist yet, or an extra folder holds over 5,000 files; the watch goes on |
| `GONE <branch>` | The worktree could not be read on two looks running |
| `NOBUDGET`, `NOREPO`, `NOBRANCH`, `BADT0`, `BADFOLDER` | A wrong argument; nothing is watched |

**It changes nothing**: it reads git, the run log folder, the extra folders and the run register. It needs Git Bash on Windows, or any Bash.

**A number of commits** (0.351.0) goes behind the budget: `60:4` is 60 minutes and four commits still to come. `COMMIT` then comes only when four new ones are there, so a plan of
several commits does not wake the session after each. Fewer than that shows at `STALLED`, or when the agent reports. A re-arm counts from its own start, so give it what is still to come. A rebase onto a
newer default branch counts that branch's commits too, and wakes early.

**Extra folders** (0.302.0) go after `t0`, each quoted: every other place the agent writes in, such as a scratch or notes folder. A change to a file's size or
time there counts as work. `.git` and `node_modules` inside them are skipped, and a folder that holds a whole drive or your home folder is refused, because each is read
whole every 30 seconds; one with over 5,000 files gets a `NOTE` (6,000 files took 4.8 s on a busy Windows PC).

**What a look costs** (0.331.0): two programs where nothing is changed, five beside uncommitted files, one more each for a run log folder, the
extra folders, a changed submodule and a named branch that is not checked out; it was fourteen. On 2026-12-28 four watchers started 137 of the 357 programs counted on
one PC in 25 seconds. A further edit of a file that is already changed shows by its size and time, not by its content, so a file written again
with the same text counts as work.

**Known limit:** a branch the agent visits for less than one look (30 seconds) is not seen. On a branch it switched to, a commit that
gets a second branch or a push under another name within one look shows only at `STALLED`. A run waiting its turn in the run register counts as progress only when the entry is under 61 minutes old and its project is
the worktree's folder name, which it is only when the run was started from there (`cd` first, as the developer's brief says, 0.349.0). A run started from a subfolder, or a hang while another run of that folder name waits, still shows
only at `STALLED` or `TIMELIMIT`.

**Test it:** `bash .claude/scripts/tests/test_watch_agent.sh`, three to five minutes on an idle Windows PC, over ten on a loaded one; it uses scratch repositories only.
**Where the project has the run register (`.claude/scripts/run_register.ps1`), run the whole suite through it, as a heavy run** (0.358.0), in the background:

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File .claude/scripts/run_register.ps1 -Job "agent watcher tests" -Heavy -BudgetMinutes 15 -ExpectMinutes 5 -Run "bash .claude/scripts/tests/test_watch_agent.sh"
```

- **Start it from Git Bash.** From PowerShell, `bash` can be the one that Windows itself brings (WSL): the suite then fails, or runs in another Linux, where neither the low priority nor the budget stop reaches it. From PowerShell, name Git Bash in full in a `.cmd` file and run that with `-RunFile` (`work-while-waiting` skill).
- It is heavy because it starts very many short programs, four cases at a time: measured on 2026-12-30, about 9 to 12 of a PC's 20 cores for almost four minutes, while the register showed one light run.
- A `GAVE UP` or a `BUDGET STOP` line is not a pass (`RUN-REGISTER.md`). One or two cases by name (`bash … test_watch_agent.sh <case>`) run directly.
- A case that fails in the heavy run: run it again by name before you call it a defect. The cases depend on time, and a heavy run has low priority.

## Why it works this way

- **A `t0` that is skipped or not a number stops the script**: read as something else, it would start the budget again.
- **The budget is the task's, not each brief's** (BE-HUB-System, 2026-12-14): a 180-minute task, then follow-ups of 100 and 130 minutes,
  and no limit rang.
- **Commits less than 2 minutes apart are one wake**, and an agent still changing files, growing its log or waiting in the register does not
  wake you (Repo-Atlas: six such wakes in one session, 2026-12-14).
- **It follows more than one folder, and the worktree's own branch** (Knowledge-Documentation, 2026-10-22 and 2026-12-25): a writer that saved sources in one folder and
  ran tests in another read as `STALLED`, and an agent that had switched to a branch of its own never showed a commit. A commit on the worktree's
  own branch counts when it is dated after the start, no rebase is under way and no other branch holds it: a branch cut from a newer `main` is not the agent's commit.
- **Commit nothing yourself on a watched branch or in a watched worktree** (Fortuna NAV, 2026-12-02): every wake of a shared watcher was the session's own commit.
- **A wake after the agent's report is stale** (BE-terna Retail, 2026-11-23): a session took a `STALLED` 10 minutes after the report.
- **On `STALLED`, ask the agent first**: two architects on 2026-11-21 and -22 each raised false `STALLED` wakes while reading. An
  agent answers at its next tool call, usually within a minute.
- **A second `STALLED` with no live process and no answer: stop and resume the agent without asking the user** (0.206.5; three times on 2026-12-02).
  Asking first cost 17 to 75 minutes each time while the user was away (the user's choice that day, 0.214.0). A run that is still
  alive is a slow run, and stopping it stays the user's word.
- **Work that is never committed wakes the session** (0.349.0; Reasonwright, 2026-12-27): a developer told to commit as soon as a part works had worked 69 minutes before anyone
  saw that nothing was committed.
- **A larger budget is told to the user in one line**, for example *"till installer: 184 min so far against 180 planned; new limit 280"*.
