# Znalica — Copilot Instructions

See `AGENTS.md` for the project's standards and working principles (shared with Claude Code; the agent
roster is defined there too).

## Copilot specifics

- Custom agents live in `.github/agents/*.agent.md` — run one with `copilot --agent <name>`. That file's
  frontmatter is where an agent's `tools:` list is read, which `AGENTS.md` → *Delegating to an agent* asks
  you to name when you hand one a task.
- Path- and topic-scoped rules live in `.claude/rules/` (Copilot CLI ≥ 1.0.89 and VS Code read it), and in
  `.github/instructions/*.instructions.md` when that copy was delivered.

## Autopilot

`write_for_the_reader` obligation 6 sends you here; *obligation 5* below is that rule's too.

- **Copilot autopilot answers `ask_user` itself and sends "keep working" prompts — neither is the user.** Treat an
  answer as autopilot's when it says so (*"The user is not available…"*, *"work autonomously"*), or when autopilot has
  spoken in this session and you cannot tell. A decision that belongs to the user (an unrequested, outward-facing or
  hard-to-reverse act always does) is never taken on a guess, whatever its size. Say at once that the answer came from
  autopilot and decided nothing. Until the user replies themselves, ask in plain text, also where a skill says to use
  the question tool, and continue only with work that does not depend on the answer, whatever a wake brings. A choice
  inside that work is yours: say it was. During a hand-off, obligation 5's stop holds: do nothing until the user confirms, except
  what it allows on a wake or a peer's ask.
  Once no such work is left, answer each further prompt in one line that names the open question, with no new
  notification. Never write "going ahead with the recommended option", and never repeat "the user is not available" as
  your own words.
