---
name: list-pending-work
description: 'Use after a unit of work, or when asked what is pending — which sources to check, how to treat items someone else owns, a part-read tracker, a quick status question, a blocked item, and when "what''s next?" is allowed.'
---

# List Pending Work Rule

*The always-on `list_pending_work` rule carries the trigger and the decision. This is its full text, moved here verbatim in 0.196.0 so it loads only when needed.*

After a unit of work, **check pending work instead of asking "what's next?"** Use this session and current
disk, in order:

1. Open bugs, failed tests or errors the user reported this session.
2. Uncommitted or unpushed work on this branch (`git status`, `git log`), and finished work of yours that has not landed, on
   any branch (*Finished work that has not landed* below).
3. User-named follow-ups, related `TODO`/`FIXME` markers and tracker items this work touched.

Recheck memory against `git log` and current files, and a dependency in another repository or service where it
lives (`gh pr view <n> -R <owner/repo>`: a pull request merged there still reads open in a summary); skill/tool
summaries are no substitute. Confirming
an item exists neither finds unnamed ones nor checks **who owns it**. List pending items with sources and
state partial coverage. Recommend a rankable next action **as a question** (`write_for_the_reader`
obligation 6); list the rest. This rule owns contents/sources, not rendering; where it meets
`write_for_the_reader` obligation 5, this rule wins on content.

**Tracker items with an importance** (0.336.0), a sub-point `importance: high · due: … · blocks: …` or a heading such as `## High Priority`: among items that are ready, take the higher
importance first, then the earlier due date. A mark says what the user confirmed at a triage; a fact that came after it, such as a failure today, goes before it.

**Read an item's whole entry before you offer it** (0.348.0), its sub-points too, not a line cut to fit a list: a decision such as *recorded, not fixed* often stands at the end.

## The recommendation names the next item

**A yes/no about one item is not the recommendation** (0.259.0) while other items are ready: the question names the item
to start next, recommended, with the others as its options, each with its cost.

- ❌ After a merge: a list of a docs refresh, a remote branch delete and an old local branch, ending *"Delete the
  remote branch?"*. The ready docs refresh sat unasked until the user asked why the session was idle (2026-12-15).
- ✅ With the question tool, *"Which first?"*: (1) the docs refresh, *Recommended*: ready now, about 10 minutes of an
  agent's time; (2) delete the merged remote branch: one command, not undoable from here; (3) delete the old local
  branch: one command, its commits are on `main`.

## With a standing word to start ready work

*(Added in 0.354.0 — not part of the rule's former text.)* Where the user has told you to start ready work without asking (what counts as such a word:
the `work-while-waiting` skill, *When the task has nothing left that is ready*), start the highest-ranked ready item that needs no decision, and say so in one
line that names the instruction. Ask only for a real decision, or when no such item is left.

- A merge, a push, or any other step that is outward or hard to undo is still asked (`discussion_first`, `pr_merge_approval`).
- Finished work waiting to land keeps its rank: start the next item in the background, then ask about landing in the same turn. Do not
  wait until the ready items run out.
- A paused or declined item is not started, and a tracker listing alone is no such word.
- Without a standing word nothing changes: the next action is a question.

## Finished work that has not landed

*(Added in 0.294.0 — not part of the rule's former text.)* Work that is done and pushed leaves the other sources by making
progress, so look for it by name: your open pull requests (`gh pr list --author @me`, or the project's own forge tool;
Azure DevOps: `.claude/skills/pr-merge-approval/references/azure-devops.md` (Copilot: `.github/skills/…`)), and your
branches that are not on the default branch (after a fetch, `git branch --no-merged <remote>/<default>`, since a local default can be
behind; a squash merge still shows there, so check it with `gh pr list --head <branch> --state merged`). A branch whose commits another
person wrote is not yours to list (`git log -1 --format=%an <branch>`).

- **It ranks above new work of comparable weight**, as a question about landing it, never as permission to land
  (`pr_merge_approval`). It does not outrank a more serious open item.
- Finished work that is minor, or needs nothing from the user, gets one line at the end of the list.
- One with a recorded hold (`pr-merge-approval`, *A recorded hold*) or marked PAUSED is named with that word and not offered. A draft counts as
  held, except where the project opens every pull request as a draft (the developer packet's git guard does) and nothing records a hold: then
  recommend the user's review and publishing.

Seen both ways in 2026-08: one session ranked three new items above a finished commit and never named the open pull request; another put a
minor finished finding first, above 37 open items, in three reports.

## Ready items of the same kind

*(Added in 0.294.0 — not part of the rule's former text.)* Two or more ready items that are the same kind of work and land in
the same repository the same way are recommended as **one batch**: one branch, one question about the push, one pull request. Name the items in it.
Give an item its own pull request only when it is large, risky or needs a review of its own, and say why. A batch counts as
one item in the question above. A user who chose to go through items one at a time keeps that.

- ❌ *"Research request 118 is merged. Request 119 next, on a new branch?"*, a third time after the user had asked for them together.
- ✅ *"Requests 119 to 123 are ready. All five on one branch, one pull request?"*

**A list that is behind is not a next step while work goes on** (0.322.0): the changelog, the roadmap, the map, a tracker line to tick. Name it in one line as *goes with the next pull
request*, and recommend the work (`pr-merge-approval`, *List changes ride with the work*). With no work left, offer all of them as one branch.

## An item the source marks as someone else's

Read sources, not previous summaries. Carry status **with ownership**: "not confirmed" **and** "not about
this code" is not your open task. If assigned elsewhere or out of scope, an item is not pending, an "open
unknown", or a choice for the user. If useful, name it and its owner **outside** the list. Ownership follows
the source, not the item type.

An item belonging to someone else **that blocks your work** still belongs in the report as a dependency
**with its owner named** (`task_assessment`), not as your next action. If excluding the last candidate
leaves your list empty, name the excluded item and owner plus checked sources; never claim a bare
"nothing pending."

## The usual case: some sources have items, some are empty

**List pending items only.** Describe checked-empty sources **outside** the list, not as numbered items;
**not run** is not **ran empty**. "No failures reported this session" does not claim tests ran.

## The other middle: you read PART of a source

When you read only **part** of a tracker, issue list or backlog, name the part examined **and count the
whole open-item denominator** using its marker, own total or issue-list command. State that the rest is
unread; otherwise a shortlist reads as the whole backlog. **Count, do not estimate or recall a number**;
if you cannot count it, say "a backlog I have not read and did not count." An exhausted source (`git
status`, test output or a tracker read to the end) needs no partial-source caveat, however large or small.

## A quick question is not a full report

A mid-session status question ("anything else?", "is X fixed?") is answered from what this session has
already read, plus at most one targeted lookup beyond the calls `tool_moments` asks for
(`recall`, `check_todo`, the source check of a note that is due; 0.353.0). Name those sources in the answer
(`report_what_you_examined`) and offer the full check instead of running it first. Reading every source to
its end and counting the denominator apply only to a session-open or end-of-work report, or when the user
asks for the full list. A scoped answer is never a bare "nothing pending".

## A blocked item, and ending the session

*(Added in 0.218.0 — not part of the rule's former text.)* **An item is listed as blocked only with the check
that found its blocker**: the tool, repository or permission that is missing, checked since the user's last
message, and named with what showed it, not with a cause the check did not show. A blocker carried from an
earlier list, a summary or a memory is unchecked. An end-of-work report checks it. A quick status answer (the
section above) may instead list the item as *waits on X, not checked* (0.353.0), and so may a report
whose check cannot run here, saying why. Split the work into its parts first; a part this machine can reach is
not blocked. Where to look before you call work impossible here (installed compilers and SDKs, container tooling,
sibling repositories): the section *An answer that says a fact is unknown* in the `answer-before-you-ask` skill.

**An item that waits for an issue or a pull request** (0.356.0): `gh issue view <n> -R <owner/repo> --json state,stateReason,closedAt,url` answers for both. `MERGED`, or `CLOSED` with
`COMPLETED`, is done; `CLOSED` with `/pull/` in the url was closed without a merge, and `NOT_PLANNED` was not done. Two items in one
project still waited for pull requests that had been merged for more than a month.

**A date for a measurement does not make a project "waiting"** (0.356.0). Name what can be built first; the measurement stays listed, with its date.

**A blocker handed to the user is re-checked whenever the session's state changes**: a reload, a run ending, a
tool installed, the user's next message. A step the user asked for that waited on their action may now be one you
can take; then it is your work, not theirs, unless a skill's tool restriction still holds, and a status line that
keeps saying it waits on them is a carried blocker. A step nobody asked for is still offered, not started,
unless a standing word covers it (*With a standing word to start ready work*, above); a plugin re-delivery is always offered.

- ❌ After the user ran `/reload-plugins`, every status line for 34 minutes: *"idle by choice: the plugin
  re-delivery waits on your new session"*, with nothing checked.
- ✅ *"You asked for the re-delivery and have reloaded the plugins, so I started `/deliver-packet` on a branch. It
  printed `Version guard: Installed, source v0.220.0`, so the re-delivery runs here."* Or, when the guard stops:
  *"It printed `Version guard: Stale, source v0.219.1, installed v0.220.0`, so the new session is yours to start."*

**Never offer to end the session** as a next step: not `/shutdown`, not *"call it a day"*, not *"if you're done
for today"*. When the session ends is the user's call, and the `shutdown` skill runs only on their word. **Two exceptions.** The first (0.248.0): a
coordinator session relays that the user wants all sessions wound down. Then bring the work to a safe point and ask once, with the
question tool, whether to run `/shutdown`: that message makes the question right, and is not the answer to it. The second (0.320.0): the coordinator session's own question, at 97.5 % of the weekly usage, whether to wind all sessions down (its `coordinate` skill, the weekly usage read). A long
or empty pending list does not change that; it is reported, not closed for them. Asking which the user meant,
after words that might end only a task (*"done with this, or done for today?"*), is what the `shutdown` skill
says to do, and is not an offer.

- ❌ *"The 8 open requests aren't answerable from here (needs a live system; no source). Next: refresh the
  changelog, or `/shutdown` if you're done for the day."* — the labels came from an earlier list, nothing was
  checked since, and the session was offered to close.
- ✅ *"Request 95's runtime half is blocked: `docker ps` is refused here (checked just now), and nothing I can open
  says how this account reaches Docker. Its compile half is not blocked — `alc.exe` is installed. Shall I start
  that half?"*, that last sentence asked with the question tool, *start it* recommended (0.285.0).
- ✅ The user says *"that's it for today"*; the agent runs `/shutdown`. Ending on the user's word is not an offer.

## What NOT to do

Do not end a response with:

- "What's next?"
- "What would you like to do next?"
- "Let me know what you'd like to work on."
- Any open-ended question that asks the user to recall context you already have.

## Exception

Only after checking **every source to its end**, finding no pending item or blocking dependency, may you
close with "what's next?" instead of a pending list. Name the checked sources and any **non-blocking**
excluded items and their owners. If a source was not checked, **name it as unchecked**, not empty. A
sampled source is unfinished: "no open items in the section I read; the rest is unread" cannot become
"no open items in the tracker." If anything remains, report it instead of an open-ended request.
