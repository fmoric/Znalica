---
paths:
  - "**"
---

# List Pending Work Rule

After a unit of work, **check pending work instead of asking "what's next?"** Use this session and current
disk, in order:

1. Open bugs, failed tests or errors the user reported this session.
2. Uncommitted or unpushed work on this branch (`git status`, `git log`), and finished work of yours that has not landed, on
   any branch (your open pull requests).
3. User-named follow-ups, related `TODO`/`FIXME` markers and tracker items this work touched.

Recheck memory against `git log` and current files, and a dependency in another repository or service where it
lives (`gh pr view <n> -R <owner/repo>`). **List pending items only, each with its source**;
describe checked-empty sources outside the list, and **not run is not ran empty**. An item its source marks as
someone else's or out of scope is not pending: name it with its owner outside the list, or as a dependency if it
blocks your work. If you read only part of a source, name the part, count the whole, and say the rest is
unread. A quick mid-session status question is answered from what this session has read plus at most one
lookup, sources named. Recommend the next action **as a question, with the question tool** (`AskUserQuestion`;
Copilot CLI `ask_user`; `write_for_the_reader` obligation 6).
Finished work waiting to land ranks above new work of comparable weight, unless it is held or PAUSED: then name it so and
do not offer it. Ready items of one kind that land the same way are
recommended as **one batch**: one branch, one pull request.
An item is listed as blocked only with the check that found its blocker, run since whichever came later: the
user's last message or the session's last change (a reload, a finished run). An end-of-work report runs it, and
a quick status answer may list the item as pending with its blocker unverified.
**Never offer to end the session** (`/shutdown`, "call it a day") as a next step: when it ends is the user's call.
A wind-down a coordinator session relays is asked about once, never run on that message.

**Never end with "What's next?"** or any open-ended question that asks the user to recall context you have —
**except** when every source was checked to its end and no pending item or blocking dependency remains; then
name the checked sources. This rule owns the list's contents; where it meets `write_for_the_reader` obligation
5, this rule wins on content.

Full text and examples: the `list-pending-work` skill.
