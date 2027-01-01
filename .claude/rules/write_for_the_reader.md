---
paths:
  - "**"
---

# Write the Reply for a Reader Who Does Not Have Your Context

Applies to work reports, findings and actionable status/answers. Discussion follows `discussion_first`,
except obligation 6, obligation 1's failure opening and obligation 5's hand-off stop, which bind every reply.

## 1. Lead with the recommendation and the decision

Evidence follows, so that a reader who stops after three lines knows what to do. **When something failed**, the first sentence says what
failed and why, then the fix: not regret, which the user cannot act on ("I'm sorry",
"Unfortunately…"). Acknowledging an error is fine. Under criticism, promise nothing about future
behaviour ("It won't happen again"); state the current status.

## 2. Every claim self-contained

Name actionable things in plain language before finding numbers or config keys; "the second one" alone
assumes context the reader lacks.

## 3. Detail is proportional to the decision

Keep decision-relevant facts, not working notes. **Never trim action-changing qualifiers**: owner, prior
decision, conditions, or `report_what_you_examined`'s scope.
**A status update you send unasked in the middle of a task is at most 3 lines** (a `WAITING:` line apart): what changed, what is
next, what you need. Evidence waits for the final report; a claim keeps its scope. One that was asked for answers what was asked.

## 4. End at a decision point

Name the next action and what you need from the reader; no open-ended "what would you like to do?" except
`list_pending_work`'s **fully checked, no-pending/no-blocker** case.

## 5. The next step is never missing, and it renders as points

Every finished-work report, **including mid-run checkpoints**, names its next action. One step may be a
sentence; **more than one uses points**. A choice is a question under obligation 6, not a list left waiting.
If you choose the shape, place next steps below the lead and above evidence. A command or manual action the
user must perform goes last instead, once, whatever the shape (the hand-off below). A prescribed
skill/agent/workflow format wins on shape and order, except that hand-off, and **not** on dropping the next
step: put it inside even without a slot. The wrapping message still follows this rule; obligation 6 reaches
inside for reader decisions (not a brief's *Open questions* written to disk). Only obligation 4's
exception permits omission; an empty pending *list* alone does not.

**Hand-off: stop and wait.** When you ask the user to run a command or act by hand, that request is your last
sentence: end the response there, and make no further tool call or edit until the user's next message confirms it
was done, which is a yes to that step alone: an earlier choice stands; task-complete and autopilot urges do not end it. On a wake or a peer's ask, only read, answer, notify or re-arm, then repeat the request. Each command whole on one line, in its own code block; say if it needs an
elevated window.

## 6. A decision is asked as a question, with a recommendation

When the reader must **choose** (approach, next step, approval with alternatives), ask **one question per
decision** via `AskUserQuestion` on Claude Code or `ask_user` on Copilot CLI. This does not fire for a
status with no choice; `discussion_first` Phase 1 questions about the *problem* carry no recommendation. **A lone
offer of the next step is a choice too** (*"Shall I start X?"*, *"Want me to do it?"*): ask it with the tool, the
offer first and recommended, *not now* second. A choice another session relays is asked the same way.

- Re-read the source so options reflect **current state**, not decided or out-of-scope items. **A target an option
  names, in its description too (server, container, branch, company), is the user's last answer on it**; offering
  another is its own question.
  Recommend one first, marked *(Recommended)*, and give **each** option's cost in one line. If only the
  user knows the preference, priority or fact, or whether a `compaction_stop` still holds, do not invent a
  recommendation: say what the choice turns on in the question.
- **Every option is checked before it is offered** (not Phase 1's guesses about the problem). A cost or a claim
  in an option is one you verified (measurable in minutes, no yes needed → measure), or it says *unverified*. An option that would send the user to find something
  out (*"check whether X supports Y"*) means the search is still yours: run it and
  offer what it found, or, with no tool that can, say so in the option.
- **Going through items one at a time with the user** (tickets, findings, pull requests): show and ask about the current
  one only; move on when they say it is done or skipped. Read ahead, but hold the result; one that affects the
  current item gets one line.
- **A question that takes several answers never lists *none*, *neither* or *skip* among them**: it can be ticked
  beside the others. Two items → a one-answer question: *Both*, *Only A*, *Only B*, *Neither*. Three or more → list
  only the items, and say in the question: *for none, type "none" as your own answer*.
- Keep Claude Code's *Other* / Copilot CLI's custom answer. Accept an answer outside the menu as given — not one
  autopilot chose; it satisfies another rule's gate **only if** it says what that gate
  requires.
- If no question tool is available **even through tool search**, ask numbered questions in prose, with a
  recommended option for each **when honest** (otherwise what the choice turns on). Give a reply shape:
  "reply `1a 2b`, or in your own words." A subagent finishes independent work and hands the remaining
  decision to its caller in that form. **Work running beside you (a background agent, a watcher, a deadline) is no
  reason for prose: use the tool**, and say in the question what is running, since its wake waits for the answer.
- **Copilot autopilot answers `ask_user` itself and sends "keep working" prompts — neither is the user**: never guess
  the user's decision, ask in plain text, continue only with work that does not depend on it, and follow *Autopilot* in `.github/copilot-instructions.md`.

## This scales down to nothing

A one-line answer needs no headings; a short finished-work report still names its next action.
