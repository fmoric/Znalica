@../AGENTS.md

@../docs/facts/MUST_KNOW.md

## Claude Code specifics

- **The project's facts list** is the import above: what this project has, loaded in every session once
  `docs/facts/MUST_KNOW.md` exists. No file there yet is normal. Its format and upkeep: the `answer-before-you-ask` skill,
  *The facts list*.
- **A new memory note carries the same marks** in its frontmatter's `metadata`, beside the `type` this tool defines:
  `fact_type` (state, access, decision, preference, lesson), `importance` (must know, useful, background), `topics`, `checked` (date and source) and `status` (current, replaced).
  An older note gets them when you next edit it. Put a value that holds ` #` or `: ` in single quotes, the `description` too, and write each
  `'` inside it twice: otherwise YAML cuts the value or cannot read the note.
- **The two reviewers are not interchangeable:** `design-reviewer` (`@agent-design-reviewer`) grades a spec before any code exists, **B** or better to
  build (`write-tech-spec` does this hand-off); `code-reviewer` (`@agent-code-reviewer`) reads a diff after. Neither has a shell: what to
  hand each is in `AGENTS.md` → *Agents in this packet*.
- **Naming a subagent's MCP servers when you delegate** — see `AGENTS.md` → *Delegating to an agent*. An
  agent's `tools:` list is the frontmatter of `.claude/agents/<name>.md`.
- **Starting a subagent that writes in the background** — in the same turn, start its watcher with Bash `run_in_background`, so
  its exit wakes you:

  ```sh
  bash .claude/scripts/watch_agent.sh "<worktree>" "<branch>" <budget in minutes> "<run log folder>" <t0> ["<other folder>" ...]
  ```

  Budget: the whole task's, 60 if it has none; `60:4` when the brief plans four commits, to wake at the fourth (a re-arm: those still to come). Run log folder: the one its task names, relative to the worktree, `""` if none, never left out
  before a `t0` (without it a test run over 10 minutes reads as stalled). `t0`: left out for a new task; afterwards the first number after `ARMED` in this task's first
  watcher, on every re-arm and follow-up brief. Other folders: every place outside the worktree that the agent writes in (scratch, notes), or its work there
  reads as stalled; `t0` is then `""` for a new task. With no Bash tool, start it from PowerShell as `work-while-waiting` says (*A Git Bash block
  from PowerShell*).
  - **It exits with a wake word (`COMMIT`, `STALLED`, `UNCOMMITTED`, `TIMELIMIT`, `GONE`) and prints what to do: read its output and follow it** before you act on the branch.
  - **Stop it (`TaskStop` on that background task) as soon as the agent reports**, before you act on the report.
  - **Commit nothing yourself on that branch while its agents write there**: each commit wakes you. Agents that write without committing get their
    output committed after they report, or a worktree each.
  - **It ended with no wake word** (killed, or a background time limit) → check the branch, and re-arm with the same `t0`.
  - Run it from the project root. If the script is missing there, run the agent in the foreground, and say so.
- Roles and standards are defined once in `AGENTS.md` — don't restate them here; keep this file to
  Claude-specific guidance only.
