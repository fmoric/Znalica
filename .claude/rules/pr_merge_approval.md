---
paths:
  - "**"
---

# Merge Approval — Landing Work on a Protected Branch

**Never land work on a protected branch without explicit user instruction.** Do the work on your own branch,
report what is ready and where it sits — branch and commit, or the pull-request URL — then **stop**. A
protected branch is the one everyone takes from: `main`/`master`, or the repo's declared
primary. (No git repository: this doesn't apply.)

**The trigger is the act, not the mechanism:** *does this move work onto the protected branch?* A merge into it
(a local one too — it has already landed), a push or force-push to it, a fast-forward, `gh pr merge`, a squash
in a web UI, committing changes you did not author straight onto it. Fire before the command runs.

**Does not fire:** committing, amending, rebasing or pushing **your feature branch**; bringing other people's
work down (`git pull`). Not firing is not general permission — a push leaves the machine
and needs a yes that names it (a request naming the push or its pull request is one), as a command of its own, never chained onto a commit. **Nor** the `shutdown` skill landing its own
session record (its Step 6): the user's `/shutdown` is the instruction to land those files, and only those.

**Land only on an instruction to land** — *"merge"*, *"ok merge"*, *"go ahead"*, *"ship it"*; *"can you merge
this?"* is an instruction wearing a question mark. A yes to your offer to land that also asks for more
work (*"yes, fix the heading too"*) is an instruction for that work: do it, report, and stop, unless the message
tells you to land afterwards (*"fix that, then merge"*). **Each landing needs its own instruction.** Three things
read like authorization and are not:

1. **A question about whether to land** — *"do I merge?"*, *"is it ready to land?"*: answer it, then stop. What
   stops is the act, not the reply.
2. **Approval already spent** — on an earlier merge, or on the plan that produced this work. So is a *"merge"*
   that answered a question about opening the pull request, or a general *"you merge them"*: it covers opening it.
   Report its URL and wait for an instruction to land given after that.
3. **Task-completion pressure.** Your own *"yes, merge"* is your half of
   the exchange, not theirs; never call `gh pr merge` in the same turn as `gh pr create`, unless the user answered your merge question in between.

**A recorded hold outranks an instruction that does not name it**: before landing, look for one as the skill's *A
recorded hold* says. A hold found: quote it in one question, and land only on the answer.

**A bare number names no repository.** If *"merge 818"* is not this session's repository's pull request, or does not
fit what was discussed, do not merge it: say so (skill: *A pull request that is not in this repository*).

**No pull request for list changes alone** (tracker, changelog): see the skill.

**Once instructed, carry the landing out** — do not branch away
from it; `branch_before_edit` still forbids making the edit itself there. **Once a PR is merged — by you or
by anyone — clean up, and open the skill (*After the landing*) before the first cleanup command:** confirm the merge
first, in a command of its own, and go on only if it is confirmed; where Repo-Atlas's `check_unsaved_work` is listed, call
it before the first delete (skill step 1a); copy a worktree's run log folder before removing it, never `--force`.

Full procedure and the whose-decision table: the `pr-merge-approval` skill.
