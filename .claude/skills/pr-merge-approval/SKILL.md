---
name: pr-merge-approval
description: Use before merging into, pushing to or committing onto main or another protected branch, when planning branches for a request with several pieces, or when deciding whether a message authorizes a landing, and after a pull request is merged. The full merge-approval procedure, what is, and is not, an instruction to land, and how to group related work into one pull request.
---

# Merge Approval — Landing Work on a Protected Branch

*The always-on `pr_merge_approval` rule carries the trigger and the decision. This is its full text, moved here verbatim in 0.139.0 so it loads only when needed; later changes are marked with their version.*

## Rule

**Never land work on a protected branch without explicit user instruction.** Do the work on your own branch,
report what is ready and where it sits, then **stop** and let the user decide when it lands.

A protected branch is the one everyone else takes from — typically `main`/`master`, or the repo's declared
primary. (If the project isn't a git repository, this doesn't apply.)

**The trigger is the act, not the mechanism:** *"does this move work onto the protected branch?"* If yes, the
gate fires. Never check the operation against a list of command names. Merging your branch into it, pushing or
force-pushing to it, fast-forwarding it to your branch, `gh pr merge`, `git push origin HEAD:main`, a squash
button in a web UI — one act, many spellings, all gated.

**Remote on Azure DevOps** (`dev.azure.com`, `visualstudio.com`)? Read `references/azure-devops.md` beside this file before the first pull
request command (0.311.0): it has the `az` form of the `gh` commands, fields and states below, or says there is none. Completing a pull request there is a landing.

**Committing straight onto it counts** — in practice, committing changes you did not author that are already
in the working tree. That is still work landing on the shared branch, and it must have been asked for.

**It fires before the command runs, including a purely local one.** A `git merge` into `main` on your own
machine has already landed the work.

## What does NOT fire it

Work confined to your own branch — committing, amending, rebasing it, or pushing **your feature branch** so
someone can look at it. Nor bringing *other* people's work down (`git pull`, updating your branch from
upstream): the gate is about work moving **onto** the shared branch, not off it.

**Not firing this gate is not "go ahead" in general.** A push still leaves the machine, and
`discussion_first`'s outward-facing trigger covers whatever no narrower rule names. **So a push is a command of its own,
never chained onto a commit** (0.294.0): with the two in one call, the moment to ask is gone. *"Do it"* for a task covers the
local work and its commits; the push needs a yes that names it. **A request that names the push or the pull request is that yes** (0.320.0): after
*"fix this and open a pull request"*, push the finished branch and open it without asking again. It covers that push and that
pull request, never a later push or a force push. *(2026-11-20: a "do it" for a formatting pass ended in one
call that committed and pushed, in auto mode, so no prompt appeared either.)*

## What to do instead

1. Do the work on a feature branch and commit it there.
2. Report what is ready, **where it sits** (branch and commit), and what landing it would do. For a request in
   several pieces, that is the whole bundle, not each piece (*One request, one pull request* below).
3. **Stop.** The session is complete at this point.
4. Land it only on an **instruction** to land it — "merge", "ok merge", "go ahead", "ship it", or equivalent.
   **Each landing needs its own instruction.** See *What does NOT authorize a landing* below. **A stacked PR
   based on this branch:** retarget it to `<primary>` *before* landing — deleting its base closes it. Retargeting
   changes the forge, so the instruction to land must cover it, or you ask. *(0.150.0)* **Before landing on it, look
   for a recorded hold:** *A recorded hold* below. *(0.283.0)* **A merge pinned to a commit takes the full sha** (0.348.0): `gh pr merge <n>
   --match-head-commit <sha>` refuses a short one (`git rev-parse <branch>` prints it).
5. **Once it has landed — by you or by anyone — clean up:** *After the landing* below. *(0.150.0)*

**With pull requests it is the same steps with a URL:** open the PR, report the URL, stop, merge only
when told, then clean up. Do not call `gh pr merge` in the same turn as `gh pr create`, unless the user (never autopilot) answered your merge question, asked after the pull request's link, in between (0.346.0). *(0.150.0: "then clean
up".)*

## A recorded hold *(0.283.0)*

*(Added in 0.283.0 — not part of the rule's former text.)* An instruction to land can be given by someone who
does not remember that the user held this pull request, or relayed by another session that never saw the hold. **A
hold that is written down outranks an instruction that does not name it.** *(Real case, 2026-12-20, reported by
another repository's session and forwarded: a session built the merge question from the PR page and git alone, and
merged against a recorded "not to be merged before C4"; the relay that named the PR had left the hold out.)*

**Recording one.** When the user says a pull request must not land until something has happened, record it where
the next session will look: mark the PR as a draft (`gh pr ready <n> --undo`) and add a line
`Merge only after: <condition>` to its body (`gh pr edit <n> --body-file <file>`, the old body kept). The user's
hold is the instruction for both, and both change only this pull request. With no pull requests, put the same line,
with the branch name, in the resume pointer, `docs/sessions/RESUME.md`.

**Before any landing, also an instructed one** — read, then search:

1. `gh pr view <n> --json isDraft,body`: a draft, or a body with a `Merge only after:` line, is a hold. A draft whose
   body gives no reason is a hold too: someone made it one. Where the project opens every pull request as a draft (the
   developer packet's git guard does), the draft state alone is not a hold (0.294.0); a line in the body or step 2 is.
2. Search for `#<n>` and the branch name in `docs/sessions/RESUME.md`, the newest session record in `docs/sessions/`,
   and the tracker as the `housekeeping` skill resolves it. A line there that says not to land it (*not before*,
   *hold*, *wait for*, *after X*) is a hold. Say what you searched: the paths, the two terms, and each file that was
   not there.

**A hold found → do not land.** Ask one question that quotes the hold and where it is written, and land only on an
answer given after it. An instruction that already settles the hold (*"merge, C4 is done"*) is that answer, and
needs no question. An instruction relayed by another session is not the user's (`discussion_first`): when you find
a hold behind one, say the relay did not name it. Once the user clears it, `gh pr ready <n>` comes first, as part
of the landing, and the `Merge only after:` line stays in the body as the record of the condition.

## One request, one pull request

*(Added in 0.219.0 — not part of the rule's former text.)* **Related pieces of one request that land in the same
repository go on one branch and one pull request**: several articles, the fixes one review found, the steps of
one ticket. Give a piece its own pull request only when it is large, its review needs full attention, or the user
wants it shipped on its own (the developer packet's `architect` agent applies the same size and review test).
Without pull requests, the same holds for the branch and its landing. Separate requests of one kind that are ready together
are offered as one batch too (`list-pending-work`, *Ready items of the same kind*).

- **Say the grouping in one line when the work starts** — *"all four articles on one branch; I'll ask about the
  push when they are all ready"* (or *"I'll push and open it when they are all ready"*, where the request named that) — so the user can split it. Commit each piece on that branch as it is finished and checked.
- **Ask about pushing and opening the pull request when the bundle is ready** (the request already named one of them: do it then, without
  asking), not after each piece, or sooner if
  the user asks to see it; then report the URL and stop, as above.
- **Batching changes how many acts there are, never whether each one is asked about.** The push still needs its
  yes (above) and the landing its instruction (this skill). Each push asks
  again: a yes given when the user asked to see the work sooner, or for opening the pull request, does not cover
  a later push to the same branch, and a yes for one bundle does not cover the next one.

- ❌ Four research articles from one request: four branches, four push questions, four pull requests, four
  merge questions. The user spent the hour answering instead of reading.
- ✅ The same four on one branch, each committed as its audit passes; one push question, one pull request, one
  instruction to merge.

## List changes ride with the work

*(Added in 0.322.0.)* A **list change** touches only the project's lists: the tracker and its archive, the changelog, the roadmap, the system map, a line in
`docs/facts/`. **It gets no branch and no pull request of its own while the session goes on:**

- **It belongs to a piece of work** (its tracker item is done, a changelog entry the project writes by hand) → commit it on that work's branch, before its pull request is
  opened. Already merged, or no work of its own → it goes on the session's next work branch, in a commit of its own.
- **Until then, hold a tracker change as an entry in `<git dir>/pending-notes.md`**, on any branch, in the `note` skill's form: *"### 2026-12-27 [pending]: list change: T-12 done by #45"*. Name it among the
  pending items (`list_pending_work`). `/shutdown` carries that entry, so a closed session does not lose it. Once the change is committed, take exactly that entry out of the file; where a `/shutdown` already
  carried it into `docs/notes/PENDING_NOTES.md`, out of that too, in the same commit as the change. The changelog that `/changelog` writes, the roadmap and the map need no holding: they
  are built from what is there, so build them **once**, with the rest at the end or when the user asks, not in every pull request. Where `AGENTS.md` says to rebuild one with each
  change (a roadmap after a tracker edit), do that, on the same branch.
- **What is left when the user ends the session**, or asks for it, goes on **one** branch, one commit for each list, for one pull request. `/shutdown full` does that, held
  tracker changes included; a normal `/shutdown` keeps the entries and names them in `RESUME.md` for the next session.

**One of its own all the same:** the user asks for it; it is a triage or archive run of `housekeeping` started on the default branch; another session or project waits for it; or the
work it would ride with is on hold (*A recorded hold*). The project's own `AGENTS.md` wins over all of this. The push and the landing are asked about as for any branch.

- ❌ A release merged, then four pull requests: the changelog through it, the item marked done, the roadmap, the installed version as a fact.
- ✅ The item is marked done on the release's own branch. The version goes with the next piece of work. The changelog and the roadmap come at the end, on one branch.

*(21 to 27 December 2026, six projects: 46 of 363 merged pull requests changed only lists.)*

## After the landing — clean up *(0.150.0)*

**It starts when the pull request is merged, whoever merged it** — you on an instruction, the user in the web UI
(*"merged"*), or a forge auto-merge. A project with the git guard denies `gh pr merge` to agents, so there the
user's merge is the only route. Without this step the session stays on a branch that no longer exists upstream,
merged branches pile up, and the next task starts from the wrong branch.

1. **Confirm it landed from the forge**, and say so: `gh pr view <n> --json state,headRefOid,baseRefName` reads
   `MERGED`. Do not use `git branch --merged` for a forge merge — a squash or rebase merge never lists there.
   **No forge** (a local `git merge`): `git merge-base --is-ancestor <branch> <primary>` after the merge.
   `<primary>` is the PR's `baseRefName`, or the repository's declared primary — not `origin/HEAD`, which can
   dangle.
   **Run that check alone, and read its answer before anything else runs.** Never put it in one command with a
   switch or a delete: a shell runs the next command whatever the check printed. **Anything but a confirmed
   merge → stop** (`gh`: any state but `MERGED`, an error, or no answer; another forge: anything but its own
   word for a completed merge; no forge: a non-zero exit). Whoever said it was merged, report what the check
   returned and clean up nothing: a check that could not run is not a merge, and neither is the user's word.
   **Several pull requests → one answer each**, and steps 2–5 only for those confirmed. No pull request number
   → ask for it, or find it from the branch (`gh pr list --head <branch> --state all`) and say which you took.
   *(Real case, 2026-11-14: told "merged all three", a session ran the query and the deletes in one command;
   all three read `OPEN`, and the deletes closed them.)* *(0.194.3)*
1a. **Before any delete in steps 3b to 5, where Repo-Atlas is installed (its `check_unsaved_work` tool is listed):**
   call `check_unsaved_work` on this repository, once (0.270.0). It counts the whole repository, so only what belongs
   to what you delete stops it: uncommitted or untracked files in the worktree step 3b would remove. Commits on the
   merged branch are step 4's to judge (`headRefOid`), and anything else it names (a stash, another branch's unpushed
   commits, the main checkout's own edits) goes in the report and stops nothing. Not installed: say so in one line.
   On 2026-12-16 no session called it until the user named this moment, and one deleted a merged remote branch
   without it.
2. **Only if the session is on the merged branch** (`git branch --show-current`) — otherwise leave the current
   branch alone and go to step 4; a branch that is not checked out can be deleted from anywhere. **Check the
   working tree first:** `git status --porcelain` must be empty. Uncommitted changes would move onto
   `<primary>` with the switch — stop and report them.
3. **Still only on the merged branch — get onto `<primary>` and update it:** `git switch <primary>`, then
   **`git pull --ff-only`**. A plain pull can create a merge commit on the protected branch; if `--ff-only` fails,
   stop and report. In a linked worktree
   where `<primary>` is checked out elsewhere, `git switch` refuses: report it and stop there. Updating a branch
   from upstream authors nothing, so `branch_before_edit` does not fire on it.
3b. **A linked worktree on the merged branch — keep its run logs, then remove it** (0.205.1). Find it:
   `git worktree list --porcelain` lists `branch refs/heads/<branch>` under its `worktree <path>` line. None → go to
   step 4. Run this step from the main checkout; if this session is working inside that worktree, report it and
   stop here. Git deletes a worktree's ignored files with it, so a run log written there is lost unless it is copied
   out first. *(BE-HUB-System, 2026-11-19 and 2026-11-20: a pre-check's and a full run's per-test logs in
   `<worktree>/.test-runs/` went with the worktree.)* *(0.206.21: BE-HUB-System and BE-terna Retail, 2026-11-23:
   both cleaned up from memory without this skill, one with `--force`, and lost the run logs those worktrees held.)* A
   "Permission denied" on the folder comes **after** git has deleted its contents — a process still holds the
   folder, such as a finished subagent's shell — so the copy is what keeps the logs, never the refusal.
   - **Check it first:** `git -C "<worktree>" status --porcelain -unormal` must be empty (`-unormal`: a git setting can hide untracked files). Changes there → stop and report
     them, as step 2 does.
   - **Copy the run log folder out.** It is the folder the project names for run logs: its gate rule, `AGENTS.md`
     or the brief that started the run (for example `.test-runs/`). Where it exists in the worktree, copy its
     files into a subfolder of that folder in the main checkout, named after the worktree's folder, never over a file
     of the same name:

     ```bash
     mkdir -p "<main checkout>/<run log folder>/<worktree name>" && cp -rnp "<worktree>/<run log folder>/." "<main checkout>/<run log folder>/<worktree name>/"; (cd "<worktree>" && LC_ALL=C diff -rq "./<run log folder>" "<main checkout>/<run log folder>/<worktree name>") | grep -vE "^Only in ['\"]?(/|[A-Za-z]:)"
     ```

     `-p` keeps each log's modification time, which a tool that times runs from the logs reads: without it every
     copy carries the time of the copy *(BE-terna Retail, 2026-12-04: work-monitor measured 0 s for each of 48 runs)*.
     `cp -n` can exit non-zero just because it skipped a file of the same name. **The `diff` must print nothing.** Give both
     paths whole, from the drive or `/`. *(Until 0.310.1 the filter hid every missing log when the worktree lay inside the main checkout, as `.claude/worktrees/` does.)*
     *Only in `./…`* means a file did not arrive: stop and report. *Files … differ* means a different file
     already held that name (a worktree name used again) and `cp -n` kept it: copy the worktree's file beside it
     under a name not yet taken, such as `-2` before the extension, never over it (`cp -np`, which keeps its time). Run the `diff` again; its *differ*
     line for that name stays, and is expected — name both files in your report. *(Until 0.217.3 the copy went into the main checkout's folder itself, and a count of files checked it:
     an older `fix-a.xml` there made `cp -n` skip the worktree's, and the count could not show it. BE-HUB-System,
     2026-12-03.)* Report how many files the worktree's folder held, and from where. **No run log folder named** → do not guess one: the
     next check shows it with the rest.
   - **List the other ignored files, every time** (0.310.1): a `.env`, a local settings file or an export goes with the
     worktree too, and git says nothing. The list leaves out what the main checkout already holds:

     ```bash
     W="<worktree>"; M="<main checkout>"; L="<run log folder, or nothing>"; L="${L:-/none/}"; n=0
     for p in "$W" "$M"; do case "$p" in /*|[A-Za-z]:*) ;; *) echo "STOP: not a whole path: $p"; exit 1;; esac; done
     [ "$W" -ef "$M" ] && { echo "STOP: both paths name one folder"; exit 1; }
     while IFS= read -r -d '' e; do
       case "$e" in '!! '*) f="${e#???}";; *) continue;; esac; n=$((n+1))
       case "/${f%/}" in
         "/${L%/}"|"/${L%/}"/*) echo "run log, see the copy check: $f"; continue;;
       esac
       [ -d "$W/$f" ] && case "/${f%/}" in
         */node_modules|*/.venv|*/venv|*/__pycache__|*/.pytest_cache|*/.mypy_cache|*/.ruff_cache|*/.tox|*/.next|*/.vs) echo "can be rebuilt: $f"; continue;;
         */bin|*/obj|*/dist|*/build|*/target) echo "LOOK INSIDE: $f"; continue;;
       esac
       [ -n "$( (cd "$W" && LC_ALL=C diff -rq "./$f" "$M/$f" 2>&1) | grep -vE "^Only in ['\"]?(/|[A-Za-z]:)")" ] && echo "ONLY HERE: $f"
     done < <(git -C "$W" status --porcelain -unormal --ignored -z); echo "$n ignored entries checked"
     ```

     **Any `ONLY HERE` line (not in the main checkout, or different there) → show those to the user** and remove the worktree only on their yes, or once they are copied
     where the user says. A folder that holds nothing but the run logs copied above needs no question. **`LOOK INSIDE`** is build output by its
     name only: list the file names, and show the user any that a build does not make (a `.env`, a script). Copy never over the main checkout's file, which may differ on purpose. Names only: do not open or
     print a `.env`. A `STOP`, an error, or a count of 0 where you know ignored files exist, is a check that did not run. None → go on,
     and name in the report what was left out as rebuildable.
   - **Remove it:** `git worktree remove "<worktree>"`, **never `--force`**. A refusal is reported, not worked
     around.
   - **"Filename too long" (Windows) can leave the folder behind.** Check `git worktree list`: when it no longer
     shows the worktree, git has unregistered it, and the delete stopped on a long path (most likely one past 260
     characters, for example under a `.venv` or `node_modules`). That is not a refusal to work around: the run logs
     were copied above, the other ignored files were listed, and the status was empty. Still listed → report it as a refusal. Report the folder, and on the user's yes delete it through the long-path prefix, then
     check that it is gone. *(BE-HUB-System, 2026-11-25: a worktree holding a uv `.venv`.)*

     ```powershell
     $p = '\\?\<absolute worktree path, backslashes>'; Remove-Item -LiteralPath $p -Recurse -Force -Confirm:$false; Test-Path -LiteralPath $p
     ```

     `False` means gone. Then continue at step 4.
4. **Delete the local branch — no separate approval:**
   - **Already gone** (`git branch --list <branch>` is empty) → report it as already deleted.
   - **Decide by the commits, before any delete — not by `git branch -d`.** `-d` checks only that the tip is
     reachable from the branch's upstream if it has one, otherwise from HEAD: it deletes a squash-merged branch
     while a stale `origin/<branch>` is still there (a plain pull leaves it), commits pushed after the merge
     included, and refuses one whose upstream was pruned. So:
     - **Forge merge:** take `git rev-parse <branch>`. It equals the PR's `headRefOid`, or `git merge-base
       --is-ancestor <branch> <headRefOid>` holds → every commit on it is in what the forge merged: `git branch
       -D <branch>`. **Otherwise** → commits that never landed: leave it, and report it as pending with both shas.
     - **No forge:** step 1's `merge-base --is-ancestor` held → `git branch -D <branch>` (`-d` can refuse even
       then, when the branch is ahead of its upstream).
   - **Refused because a worktree uses it** → step 3b has not removed it: go back to step 3b, or report why it
     could not.
   - **Report git's `(was <sha>)`**, so the delete is undone in one step: `git branch <branch> <sha>`.
   - Only the branch that just landed is in scope; a branch someone keeps on purpose is never touched.
5. **The remote branch** *(0.342.1)*. It goes when the forge deletes merged branches by its own setting, or when the
   instruction to land covered it. Otherwise **list it as pending**: deleting it leaves the machine
   (`discussion_first`). **Before it goes, or is offered, in this order:**
   - **Read it:** `git ls-remote --heads <remote> refs/heads/<branch>`. No line and exit code 0 → already gone, report
     it. An error → the check did not run: delete nothing.
   - **Compare its sha** with `headRefOid`: the same, or an ancestor of it as in step 4 (no forge: an ancestor of
     `<remote>/<primary>` after a `git fetch <remote>`, since a local merge may not be pushed yet). Anything else → it holds
     commits that never landed; cannot tell → say so. Either way keep it, and report both shas.
   - **Its open pull requests:** `gh pr list --base <branch>` — an open PR based on it is closed when it goes, so name
     it and retarget it first (the instruction must cover that too). **Deleting it also closes any pull request opened
     from this branch that is still open:** `gh pr list --head <branch> --state open` must be empty too, since step 1
     confirmed one pull request and a branch can carry a later one. *(0.194.3)*
   - **Only then, and only if the instruction to land covered it:** `git push <remote> --delete <branch>`.

   **Merge without `--delete-branch` (`-d`):** it deletes both branches before any of these checks, and where
   Repo-Atlas's Claude Code hook runs, the hook stops the whole command, so nothing is merged.
6. **Report the new state in the same message**, with step 1a's call and its outcome — *"the working copy is now on `<primary>` at `<sha>`;
   `<branch>` deleted locally (was `<sha>`)"*, the worktree removed with its run logs copied (*"3 files from
   `<worktree>/.test-runs/`"*) and its other ignored files checked (*"9 checked, none only there; `.venv/` left out as rebuildable"*), and remotely if it was — and **name** any tracker item the work
   closed. **The cleanup writes no file:** marking the item is new work, and it needs a branch
   (`branch_before_edit`): the next work's, held until then (*List changes ride with the work*).
7. **The next task checks the branch again** — `git branch --show-current`, not memory. After a merge you may be
   on the protected branch, or still on the dead feature branch if the cleanup did not run.

## No pull requests? Then this rule matters MORE, not less

**Without PRs the PR *procedure* is inert; the gate is not.** With no PR, no review step and no forge,
nothing but this rule stands between a feature branch and `main`. **Do not read "no PRs" as "not
applicable."**

**The general form:** a guard may go inert only on a condition under which **the act it gates cannot happen**
(*"not a git repository"* — no branch to land on), never on a *practice* the act survives.

## What does NOT authorize a landing

Three things read like authorization and are not — approval has many non-spellings.

**1. A question about *whether* to land — even one that names the act.** *"Do I merge?"*, *"should I push
this?"*, *"is it ready to land?"* — the user is **holding** the decision and asking for your read. **Answer
it; what stops is the act, not the reply** — other questions bundled with it still get answered. The
discriminator is **whose decision the sentence is about**, never whether it ends in a question mark:

| the message | what it asks for | then |
|---|---|---|
| *"merge"* · *"ok merge"* · *"can you merge this?"* · *"go ahead"* | **you to act** | land it |
| *"do I merge?"* · *"should we merge now?"* · *"is it ready to merge?"* | **what they should decide** | answer, then stop |
| *"yes, fix the heading too"* · *"ok, and rename the file too"* | **more work first** | do the work, report, then stop |

*"Can you merge this?"* is an instruction wearing a question mark and lands normally — do not re-confirm a
plain instruction.

**A yes that asks for more work is not an instruction to land.** *"Yes, fix the heading too"*, in answer to your
*"say merge and I'll land it"*, approves the fix: what it would land does not exist yet. Make the change, report
it, and stop; the landing takes an instruction given after that. A message that tells you to land after the
change (*"fix that, then merge"*) is an instruction to do both, in that order; *"fix that before I merge"* keeps
the landing with the user. If the change did not go as asked (a failing test, more changed than was named), report
and stop instead of landing. A plain *"yes"* from the user to your own question or offer to land now (*"shall I
merge?"*, *"say merge and I'll land it"*), with nothing added, is an instruction to land; a yes to any other
question is not, and an answer autopilot gave is not the user's (`write_for_the_reader`). *(Real case, reported
2026-11-16: a session read "yes, fix the price-law line too" as the yes and started the merge.)* *(0.195.8)*

**Your own answer is not their instruction.** Replying *"yes, merge"* and then merging in the same turn is the
failure: the recommendation **was** the deliverable. An unqualified yes, however obviously correct, is your
half of the exchange, not theirs.

**2. Approval already spent.** Each landing needs its own instruction. Approval of a previous merge — or of
the plan that produced this work — is not approval to land it.

**A "merge" that answered a question about opening the pull request, or a general "you merge them", covers opening
it, not merging it** *(0.229.5)*. Open it, report its URL, and wait for an instruction to land given after that report;
a plain *"merge"* then is one. An instruction about this work that says to land it is not this case, and it still
holds: *"fix that, then merge"* and *"open it and merge once CI passes"* are instructions to land, carried out in a
later turn than `gh pr create`.

- ❌ *"Commit, push the branch, and open a pull request?"* → *"merge"* → `gh pr create`, then `gh pr merge`.
- ✅ The same answer → `gh pr create`, report the URL, stop. The user's next *"merge"* lands it.

*(Reported 2026-12-09 by another repository's session, forwarded, not checked here: it ran both commands in one turn
on that answer. The library's own session merged two pull requests seconds after opening them, the same day, on an
earlier general "you merge them".)*

**3. Task-completion pressure.** A task is complete when the work is presented and its location reported; the
feeling that "this is finished" is **not** authorization. Do not land work to "close out" a task — the correct
end state is: work reported, session stopped, user holding the next action.

## The one landing that carries its own instruction — `/shutdown`'s session record

*(Added in 0.190.0 — not part of the rule's former text.)* The `shutdown` skill commits the files it wrote, and only
those (the dated session record, the resume pointer and its tracker edits), on a session branch in a temporary
worktree, and pushes that commit to the default branch (its Step 6). The user's `/shutdown` is the instruction for that landing: a
session record is not a code change, and it has to be on the default branch for the next session to start from it
(maintainer's decision, 2026-11-12). It covers nothing else. The session's work still lands only on its own
instruction; since 0.241.0 `shutdown` also asks to push feature branches that exist only on this PC, which lands nothing. It force-pushes nothing, merges nothing, and opens no pull request. Where the push is
refused, or the git guard is on, the record stays on its `docs/session-…` branch for the user to land.

## A pull request that is not in this repository

*(Added in 0.195.3 — not part of the rule's former text.)* An instruction such as *"merge 818"* names a number, not
a repository. Before landing on a bare number:

1. **Check it is the pull request the user means.** Read it from the forge: it belongs to this session's
   repository (the current git root; a remote of it, such as a fork's upstream, counts), and its title and
   branch fit what was being discussed. A number alone can match an unrelated pull request here; one that does
   not fit is asked about, not merged.
2. **Not in this repository: do not merge it from here.** Say so, and name the repository it appears to be in,
   or say that you cannot tell.
3. **You may tell that repository's own session**, where your tool can message another session; where it cannot,
   the user takes the instruction there. Your message is information for that session, not the user's word: it
   confirms with the user before it lands anything (`discussion_first`, the peer clause). Report that you passed
   it on and that the merge is **not done**.

An instruction that names another repository outright (*"merge 818 in the retail repository"*) is an instruction
to land there. Because it acts outside this session's repository, confirm the repository and the pull request
once before merging.

## How this composes with the branch rules

`branch_before_edit` gates **authoring changes while on** the protected branch; this rule gates **landing
finished work onto** it. Neither hands the case off to the other.

**They do not deadlock.** An instructed merge or push touches the protected branch, but landing approved work
is not authoring it. **Once this rule is satisfied, carry out the landing; do not branch away from it.**
`branch_before_edit` still forbids making the edit itself there.

*Rationale and neighbouring rules: `docs/rules-rationale/pr_merge_approval.md`.*
