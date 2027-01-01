# Shutdown — Steps 0 to 3b: gather, discuss, ask to push

Part of the `shutdown` skill: its `SKILL.md` sends you here, and its limits hold for every step (which files it commits, what it
never does, light and full, literal values in each command block). Steps 4 to 7 are in `steps-write.md`, in this folder.

## Step 0 — Resolve the tracker FROM THE PROJECT

**The same resolution as `/initialize` Step 0, stated here in full: that file need not be opened for it**
(0.190.12). Anchor to the project root (`git rev-parse --show-toplevel`; never this skill file's own folder).

**First: does `AGENTS.md` name the trackers** (`CLAUDE.md` where there is no `AGENTS.md`)? A project may keep several with one ID
series (0.318.0). Any wording that says which files hold its open items counts, such as *"Trackers, one ID series: `docs/TODO.md`
(product), `docs/TODO_PROCESS.md` (how we work); archive `docs/TODO_ARCHIVE.md`"*; a line that only mentions a tracker, such as a
command to run after editing it, does not (`grep -niE 'tracker|backlog|todo|open items' <that file>`). Those are the trackers, **all of them, and
nothing is asked**. One that is not on disk is reported by its path.

**Step 4 writes on the default branch, so that branch's copy decides, not the checkout's.** Ask nothing in this step until Step 1 has
found `<default>`; then read `git show <remote>/<default>:AGENTS.md` (or its `CLAUDE.md`). It names trackers → those. It has no such line → probe that
branch's files: `git ls-tree --name-only <remote>/<default> -- TODO.md docs/TODO.md BACKLOG.md docs/BACKLOG.md ROADMAP.md`. With no
`<default>`, do the same on the branch Step 4 starts from: the local `main` or `master`, else `HEAD`; without git, the files on disk. A tracker that is only on
the session's own branch is not used: say *"`<path>` exists only on `<branch>`"*, and where nothing else resolves, its findings are unfiled.

**Not named, or none of the named ones exists** → probe `TODO.md`, `docs/TODO.md`, `BACKLOG.md`, `docs/BACKLOG.md`, `ROADMAP.md`
at the root:

- **exactly one exists** → that is the tracker; name it;
- **two or more** → name them all and ask which is authoritative, or whether all of them are; never pick. Show the `AGENTS.md` line
  that would settle it for every later run, in the form above; this skill does not write it;
- **none** → the branch below;
- **a resolved path containing a `plugins/cache` segment** → stop and say so: that is an installed template's
  snapshot, not this project.

It matters more here, because **this skill writes**: a tracker resolved from an installed plugin's snapshot
instead of from this project would append your findings into somebody else's backlog.

One branch differs, because writing is not reading:

- **No tracker resolved → do not invent one.** You may still write the session record (Step 4a) and the
  resume pointer (Step 4c) if a sessions directory exists or the runner approves creating one. **Propose
  where a tracker should live; never create one silently.** Findings with nowhere to go are reported in
  Step 6 as unfiled, which is honest and keeps them visible.

## Step 1 — Reconstruct the session, against git rather than memory

What you remember of the session is **low-trust** — a summary reads as authoritative while being partial.
Cross-check before writing anything down.

**First find the remote, once, and note its name.** Every later step uses it as the literal `<remote>`:

```bash
git remote
```

`origin` if it is printed; otherwise the only name printed. Several names and none is `origin` → ask the user
which; do not guess. **Nothing printed** → there is no remote, so no `<default>` either: say so, skip every
command that takes them, and Step 4 takes its no-remote case. A project's remote need not be called `origin`.

**Then find the default branch, once, and note its name.** Every later step uses it as the literal `<default>`:

```bash
GIT_TERMINAL_PROMPT=0 git fetch --all --prune || echo "FETCH FAILED"    # unpruned, a branch deleted there still looks pushed
h=refs/remotes/<remote>/HEAD    # the default branch may have been renamed: then this points at a branch that is gone
git rev-parse -q --verify $h >/dev/null || GIT_TERMINAL_PROMPT=0 git remote set-head <remote> -a >/dev/null
git rev-parse -q --verify $h >/dev/null && git symbolic-ref -q --short $h || git branch -r --list <remote>/main <remote>/master
```

Take the first name printed, without `<remote>/`. **Nothing printed** (the remote has neither branch) →
there is no `<default>`: say so, skip every command that takes it, and Step 4 takes its no-remote case. **The fetch
failed** (offline, credentials) → say so, with the remote git names; its branches are then as old as the last fetch. Was
it `<remote>`, Step 6 will not be able to push either.

**An integration branch takes its place** (0.206.3), whatever the command above printed. Read its name from
`docs/process/INTEGRATION_BRANCH_GATES.md` where that file exists: its *"Pull requests target `<name>`"* line.
Without that file, from `AGENTS.md` only where it calls a branch the integration branch or says pull requests
target it; a branch named in passing, or in a list of protected branches, does not count. Two different names →
ask the user which. Where `git branch -r --list <remote>/<name>` prints it, use **that** name as `<default>` in every
later step: the base, the tracker search, the worktree's start point and the push. Say both in one line, such as
*"records land on `develop`, the integration branch; `<remote>/HEAD` is `master`"*. The remote does not have it →
keep what the command above printed, and say the named branch was not found.

```bash
git status -sb                  # uncommitted work AND ahead/behind in one line
git rev-parse --abbrev-ref HEAD # branch
git log --oneline @{u}..HEAD    # commits that exist ONLY here (errors if no upstream)
git merge-base HEAD <remote>/<default>   # <base>, on a feature branch
```

`<base>` is where this session's work started. On a feature branch it is the last line's output. On `<default>`
itself (Step 1's, the integration branch where there is one), or with no `<default>`, it is the commit the session started at: the `Written at:` sha in
`docs/sessions/RESUME.md` if it is an ancestor of `HEAD`, else ask. Then, with the sha typed in:

```bash
git log --oneline <base>..HEAD  # what actually landed
git diff --stat <base>..HEAD    # what actually changed, and how much
```

**No `<base>` you can name → say so, and show `git log --oneline -20` instead.** Never report an empty range as
"nothing landed".

Where the conversation and git disagree, **git wins, and the disagreement is worth a line in the record.**

### Flag unpushed work explicitly — this is the point of running at session close

**A branch with no upstream is the dangerous case, not an edge case.** `git log @{u}..HEAD` **fails** with
*"no upstream configured"* rather than printing anything, so a reader skimming for output sees nothing and
concludes nothing is outstanding. Say which of the three states you are in:

- **no upstream** — *"`<branch>` has no upstream; `<n>` commits exist only in the checkout that ran this
  shutdown."* Not *"this working copy"*: the line is copied into `RESUME.md`, and the next reader may be on
  another machine, where "this" is theirs.
- **ahead** — *"`<n>` commits unpushed."*
- **in sync** — *"pushed through `<sha>` “<subject>”."*

Those three states are the session's own branch. **Then look at everything else in this clone** (0.241.0): work on a
branch that is not checked out is lost just as easily. `<remote>/<default>` is typed in; with no `<default>`, or no
remote, type `HEAD` for it and ignore the *adds nothing* label:

```bash
only=$(git rev-list --branches --not --remotes) || echo "SURVEY FAILED: the branch list below is not complete"
git for-each-ref --format='%(objectname) %(committerdate:short) %(refname:lstrip=2)' refs/heads | while read -r o d b; do
  case "$only" in *"$o"*) ;; *) continue ;; esac      # its tip is on a remote
  n=$(git rev-list --count "refs/heads/$b" --not --remotes)
  r=$(git config "branch.$b.remote"); u=$(git config "branch.$b.merge"); s="no upstream of its own"
  if [ "$u" = "refs/heads/$b" ]; then s="own branch on $r $(git for-each-ref --format='%(upstream:track)' "refs/heads/$b")"
  elif [ -n "$u" ]; then s="no upstream of its own, cut from $r ${u#refs/heads/}"; fi
  t=$(git merge-tree --write-tree "<remote>/<default>" "refs/heads/$b" 2>/dev/null) || t=      # a conflict is not "nothing"
  [ -n "$t" ] && [ "$t" = "$(git rev-parse "<remote>/<default>^{tree}")" ] && s="$s; adds nothing to <default>"
  printf 'ONLY HERE: %s, %s commits, last %s, %s\n' "$b" "$n" "$d" "$s"
done
git worktree list --porcelain | sed -n '/^worktree /{s///;h;}; /^HEAD /{g;p;}' | while IFS= read -r w; do
  s=$(git -C "$w" status --porcelain 2>/dev/null) || { echo "NOT READ: $w"; continue; }
  [ -n "$s" ] && echo "UNCOMMITTED: $(echo "$s" | wc -l) paths in $w"
  git -C "$w" symbolic-ref -q HEAD >/dev/null && continue
  n=$(git -C "$w" rev-list --count HEAD --not --remotes --branches); [ "$n" = 0 ] || echo "DETACHED: $w, $n commits on no branch"
done
git stash list | sed 's/^/STASH: /'
echo "SURVEY END: $(git for-each-ref refs/heads | wc -l) local branches checked"
```

**No `SURVEY END` line → the survey did not run; say that, never that nothing was found.** The same goes for
`SURVEY FAILED`, `NOT READ` (a worktree whose folder is gone or unreadable) and a failed fetch, which leaves the list as
old as the last one: name it beside whatever the list does show.

Sort every `ONLY HERE` branch into one of these, the first that fits:

- **paused**: `compaction_stop`'s ancestor test says it carries the commits of a branch that is PAUSED. Look for `PAUSED:`
  everywhere that rule writes it: this session, the tracker, the memory index, a plan or spec in use, and `docs/sessions/RESUME.md`
  in **both** copies (`git show <remote>/<default>:docs/sessions/RESUME.md`: a feature branch holds an old one);
- **protected**: `<default>`, `main`, `master`, or any branch the project protects. With no `<default>`, ask the user
  which branch is protected before offering any;
- **already landed**: *adds nothing to `<default>`*, or the pull request check below says so. Pushing it would bring a
  merged branch back;
- **landed, with new work since**: the check says so. The new commits are *to push*, on a new branch (Step 3b);
- **probably landed**: *own branch … [gone]*, and the check could not run or found no pull request. Its remote branch was
  deleted, most often after a squash merge, but its commits are on no remote, so it is named as a guess, with its commit count;
- **another remote's**: *own branch on* a remote other than `<remote>` (somebody's fork, perhaps). *Cut from* another
  remote does not count: in a fork every branch starts from `upstream`;
- **to push**: everything else. *No upstream of its own* does not prove it was never pushed, only that git was not told.

**The pull request check**, for every branch that is *[gone]* or would be *to push*, where `gh` (or the project's own forge tool)
answers: `gh pr list --head <branch> --state merged --json number,headRefOid`. A `headRefOid` equal to the branch's tip →
already landed. One that is an ancestor of the tip (`git merge-base --is-ancestor <headRefOid> <branch>`) → landed, with new work
since: `git rev-list --count <headRefOid>..<branch>` commits. On Azure DevOps, the `az` form is in
`.claude/skills/pr-merge-approval/references/azure-devops.md` (Copilot: `.github/skills/…`). Neither, or an empty list → no answer. `gh` missing or failing →
say the check did not run.

Session close is the only place this prevents loss.

**Agreements already saved** (0.294.0). Read the *Agreements* in the **newest** `docs/sessions/RESUME.md`, by `/initialize` Step 1 (b)'s (the `initialize` skill's `references/steps.md`)
command over all refs, or in the working tree's copy where it is modified. The default branch's copy can be older: an earlier
record may still wait on a `docs/session-…` branch. Name the copy you read. Steps 3 and 4 (c) use that list.

**Held notes.** Run `git rev-parse --git-common-dir` from the project root and note the path; if `<git dir>/pending-notes.md` holds any
`### ` entry, it was written on a protected branch (0.190.23) or is a held list change (0.322.0). Report *"<n> held notes: Step 4 (d) carries them"*.

## Step 1b — Offer a look back: `work-monitor`, then `retro`

**Only where both skills are delivered** (0.201.0): `work-monitor` and `retro` each have a `SKILL.md` under
`.claude/skills/<name>/` or `.github/skills/<name>/` at the project root. Either one missing → skip this step without
a word; Step 4a's record says *"look back: not delivered"*.

**Offer it once, as a question, before anything else is harvested:** *"Before I write the record: run `work-monitor`
on this session, then `retro`? Both, retro only, or skip."* Skip is a whole answer: ask nothing more about it. This
is an offer inside a `/shutdown` the user already started, not `/shutdown` offering itself.

**On *both*, run them in that order, each by its own steps except where this list says otherwise.** On *retro only*,
skip the first bullet: `retro` reads the session alone.

- **`work-monitor`**, with the window *this session*: since the commit it started at where Step 1 named one on the
  default branch, else *today*. Not a feature branch's merge-base, which can span earlier sessions whose rework is
  not this one's to file. Its report is the evidence: runs over budget, stalls, spend and rework. **Give its report
  without its step 3 item 3, the next steps.** `retro` runs next anyway, and stopping a process is not part of `/shutdown`.
- **`retro`** on this session, with that report beside the session as evidence for its step 1.
- Neither writes anything, and neither changes how this skill ends. When `retro` asks which candidates to act on,
  the question here is **which to file**, with no *none* among several answers (`write_for_the_reader` obligation 6). **Apply none during `/shutdown`**: a fix the user asks for is new work,
  started after this skill ends, and this skill commits only the files it writes.
- **An answer the tool chose** (Copilot autopilot answering the offer or the pick) is no choice: take it as *skip*,
  file nothing from `retro`, and say so (`write_for_the_reader` obligation 6).

**What the picks become.** Each `retro` candidate the user picks is a Step 2 candidate: it gets the duplicate search,
Step 3's confirmation and Step 4 (b)'s append like any other finding. A candidate `retro` marked **packet-owned** is
filed with the word `packet-owned` in its body. The next `/assess-delivery` lists every open item that says so in
its *For the library* section, which is how it reaches the packet's maintainers. A
candidate not picked is dropped, as a finding refused in Step 3 is.

## Step 1c — The tidy-up check (both modes, read-only)

Run `housekeeping` Step 4c's signals **1** (done but not archived), **2** (the tracker's size), **4** (a stale system
map), **5** (a changelog behind), **6** (a stale roadmap) and **8** (a missing standard document: map, changelog, roadmap or root README), by that skill's own commands, in its `references/steps-check.md` (before 0.306.0: its `SKILL.md`), in
the folder beside the `shutdown` skill's. This step does not restate them. `housekeeping` not delivered → *"tidy-up check: not run, housekeeping not
delivered"*. Each signal gets one state: *stale* or *over*, with its count; *over, decided <date>* (signal 2, for each tracker); *missing*; *current*; *not kept, by decision*; or
*not run*, with why. **A held tracker change** (an entry *"list change: …"* in `<git dir>/pending-notes.md` or in the default branch's `docs/notes/PENDING_NOTES.md`) is listed with them. **Nothing is refreshed or edited here.** The result goes in the record (Step 4 (a), *Not done /
left open*) and in Step 6's report, and in a full run it is what Step 7 offers.

## Step 2 — Harvest findings

Go through the session for anything worth keeping that is **not already filed**: a defect found, a claim
falsified, a document that went stale, a check that missed something, a decision that needs recording.

For each candidate, **search every tracker Step 0 found before proposing it**:

```bash
grep -rn "<distinctive phrase>" <each tracker> <any second tree>
```

**Search the default branch's copy too** (`git show <remote>/<default>:<tracker> | grep -n "<phrase>"`, with Step 1's
`<default>`): Step 4 appends there, and a session on a feature branch may hold an older or newer copy than the one
the append lands in.

**Search in the existing item's vocabulary, not only your own.** A near-duplicate written in different words
is the one this step misses, and appending a second copy of an existing item is the main way this skill does
damage. A near-duplicate belongs as a sub-bullet on the existing item — which is an **edit**, so it goes to
Step 3 for confirmation like everything else.

**Where `mcp__plugin_recallwright_recallwright__check_todo` is listed** (through tool search too; 0.340.0), call it once per candidate that the searches above did
not find, with the candidate's title and first sentence as `text`, in the project's own terms (the names of the script, page or step it is about). It only reads, and
names the open items that read alike.
- **Read each one named, in the default branch's copy** (`git show`, as above): the tool reads the list in the project folder, and an item may be closed there by now.
  No `<default>` → in the copy Step 4 starts from; no git → the file on disk. Open there, in a tracker Step 0 found, and the same request → a near-duplicate, as above.
  Not there yet, but added on this session's own branch → already filed: do not propose it again. Otherwise the candidate stands.
- **It compares words, so no item named proves nothing:** it missed two of seven reworded requests on 2026-12-29.
- **`lists` empty, a tracker missing from it, the tool not listed, or a failed call** → the searches above are the check for that tracker. Note it for Step 6's report.

**Facts about the project are harvested too** (0.242.0): access, a certificate, a licence, a tool, a decision or a lesson the
session learned or the user corrected, and `docs/facts/` does not hold yet. Compare with `<remote>/<default>`'s copy too (`git show
<remote>/<default>:docs/facts/MUST_KNOW.md`, and `MORE.md`): that is the one Step 4 changes. A correction held as a note
(Step 1's held notes) is one of these. Propose each as an entry in the form the
`answer-before-you-ask` skill gives (*The facts list*), beside the findings in Step 3. One the session already recorded
on its own branch is not proposed again.

**Not every observation is a finding.** Something already fixed this session is history for the session
record, not a new open item.

**Step 1b's picks are candidates here too**, searched the same way.

**Is a page built from the tracker?** (0.288.2) Only when something is to go into the tracker: read `AGENTS.md` as the default
branch has it (`git show <remote>/<default>:AGENTS.md`; with no `<default>`, the project's own copy) for a command it says to
run after a change to **a tracker Step 0 found**, such as *"after editing `docs/TODO.md`, run … and commit the result"*. Note:

- **the command**, in its narrowest form that covers the tracker (*`roadmap`*, not *`all`*), and the one that writes, not its
  `--check`;
- **the files it writes**, as `AGENTS.md` names them: paths, or a pattern such as `docs/roadmap.*`. A bare name after a path is in
  that path's folder: `docs/reference/ROADMAP.md`, `roadmap.html` means `docs/reference/roadmap.html`;
- **whether it gives items their IDs** (Step 4 (b)).

Nothing there → go on; do not look for a generator elsewhere. **Do not run, only report** (Step 4 (f)'s failure case) a command
whose files `AGENTS.md` does not name, one that pushes, publishes or reaches another system, or one with an absolute path
into a checkout.

## Step 3 — Discuss before writing

Present, in plain conversation:

- the proposed session record, in outline; in full, each security finding Step 4 (a) would copy into it;
- **each proposed tracker append, in full**, with the section it would land in, its importance where that tracker uses marks (Step 4 (b)), and *from `retro`* on each that came
  from Step 1b. With several trackers, also which file: the one whose kind of item it is, as `AGENTS.md` or the files' own headers
  say;
- **each proposed fact, in full**, which of the two files it goes into, and the entry it replaces, if any;
- anything you judged a duplicate and dropped, with the item it duplicates;
- **standing agreements** (Step 4 (c)), when there are any: each in full, new or carried over, so the user can end one. For *"start
  ready work without asking"*, offer here to save it to memory instead (Step 4 (c) says why);
- **held notes** (Step 1), when there are any: they go into `docs/notes/PENDING_NOTES.md`, which Step 6 then
  commits with the record;
- **the command that rebuilds pages from the tracker** (Step 2), when there is one: the command, the files it writes, and that
  it needs a full checkout and gets at most 5 minutes. A no to it is Step 4 (f)'s failure case, with that as the reason;
- **where it lands**, in one line: *"Step 6 commits these files, and only these, and pushes them to `<default>`"* —
  or to a `docs/session-<date>-<slug>` branch where Step 6 says so, pushed nowhere where there is no remote.

Get confirmation. **What you ask about stands in the same reply, before the question** (0.348.0): never *as shown above* for a text that was not shown. Check that it
is there, and name each item in the question itself. Where the runner picks among findings, the question has no *none* among several answers
(`write_for_the_reader` obligation 6). The tracker is usually the highest-blast-radius file in the project. **A finding the runner
rejects is dropped — not softened and filed anyway.**

## Step 3b — Ask to push what exists only here (0.241.0)

**Before Step 4, so the record and the resume pointer state what is true afterwards.** The user's `/shutdown` is not the
yes: a push leaves the machine. Each question goes through the question tool (`write_for_the_reader` obligation 6).

- **No remote** → nothing can be pushed. Ask only part 1, and say that everything is only on this PC.
- **The survey ended, nothing failed in it, and it listed nothing** → say *"nothing exists only here: <n> local
  branches checked, no uncommitted files, no stashes"* and go on to Step 4.
- **Nothing to commit and nothing to push** (only stashes, or branches that are paused, landed or another remote's) →
  ask nothing, name them, and go on.

**1. Uncommitted files in the session's checkout, first.** Name the paths (over ten: the count and the folders) and ask:
*commit them* (recommended when they are this session's work; part 2 asks about the push), or *leave them*. On a yes, commit exactly those
paths, by path and never `git add -A`, by the project's own commit rules. A file that looks like a secret or a leftover
is named and left out. On a protected, landed or probably landed branch, create a feature branch first (`branch_before_edit`); on a
**paused** one do not offer the commit, only name the files. **Uncommitted files in another worktree are reported, never committed**: another
session may be working there. **Agent memory** (`.claude/agent-memory/`, 0.301.0): files that this session's agents wrote are this
session's work, so recommend committing them, in a commit of their own; one you cannot place is named, not offered.
**After a commit, run Step 1's survey again and sort it again**: the new commit is on no
remote yet.

**2. The branches *to push*.** Name each with its commit count and last date, mark the session's own, and say that a push
starts the remote's checks where the project has them. Options: *push all <n>* (recommended), *only this session's
branch* (where there are others), *push none* (cost: they stay on this PC only). A branch the user told you to keep
local is named, not offered.
- **Commits on a protected branch** are never pushed there. Offer a feature branch at the same commit instead:
  `git branch <new branch> <protected branch>`, then push that one. The same for a `DETACHED` worktree's commits, with
  its sha (`git -C "<that worktree>" rev-parse HEAD`), and for *landed, with new work since*, named by its new commits. Skip the offer where a branch *to
  push* already contains those commits, as after part 1 moved them.
- **Paused, landed, probably landed and another remote's branches are named in the question's text, not among its
  options.** Push one only when the user names it themselves.

**3. Push each branch in the answer**, one command per branch, the name typed on both sides inside the quotes:

```bash
GIT_TERMINAL_PROMPT=0 git push --no-follow-tags <remote> 'refs/heads/<branch>:refs/heads/<branch>'
git ls-remote --heads <remote> 'refs/heads/<branch>'; git rev-parse 'refs/heads/<branch>'    # the same sha twice
```

**Never a bare `git push`, and never the upstream's name:** a branch cut from `<remote>/<default>` can have that as its
upstream, and the push would go to the protected branch. *No upstream of its own* → add `-u`. **Never `--force`, never
`--no-verify`, no tags, no rebase, no retry.** A push that fails (rejected, offline, credentials, a hook) leaves the
branch as it was: keep git's message for Step 6 and go on to the next one. A branch whose name holds a `'` → leave it
to the user.

**A declined or dismissed question, and an answer the tool chose** (Copilot autopilot), commit and push nothing. The
shutdown goes on either way; the work that stays only here goes first in Step 6's report.

## Next

**Read `steps-write.md`, in this folder, to its end now, and go on with Step 4.** The record is not written yet.
