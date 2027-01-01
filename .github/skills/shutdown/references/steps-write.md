# Shutdown — Steps 4 to 7: write, verify, land, tidy up

Part of the `shutdown` skill: its `SKILL.md` sends you here, and its limits hold for every step (which files it commits, what it
never does, light and full, literal values in each command block). Steps 0 to 3b are in `steps-gather.md`, in this folder,
and come first.

## Step 4 — Write the artifacts

### Where to write — decide first, then create a temporary worktree

**Do not write in the session's checkout.** Pick the case before running anything:

- **Not a git repository** → write in the project folder. Nothing is committed, and Step 6's landing is skipped.
- **A git repository** → the files go into a temporary worktree on a new branch, `docs/session-<date>-<slug>`.
  It starts from `<remote>/<default>`; **with no `<default>`** (Step 1: no remote) it starts from the local `main` or
  `master`, or from `HEAD` if the repository has neither.

**Pick the slug first, and check it is free — writing overwrites, and these records are history.** Two sessions in
one day is normal, and a related slug collides easily. Look in both copies, with the start point typed in:

```bash
ls docs/sessions/$(date +%Y-%m-%d)-* 2>/dev/null
git ls-tree -r --name-only <start point> -- docs/sessions/ | grep "$(date +%Y-%m-%d)-"
git branch -a --list "*docs/session-$(date +%Y-%m-%d)-*"
```

If the path or the branch exists, **pick a distinct slug** (or suffix `-2`). Never overwrite a session record: it is
the only copy of that session's narrative and its PAUSED block, and the resume pointer is overwritten too.

Then create the worktree, in **one** block, and note what it prints. The path is `<worktree>` from here on:

```bash
t=$(mktemp -d)/session; t=$(cygpath -m "$t" 2>/dev/null || echo "$t")     # outside the project; C:/… on Windows
[ "$(git config --bool --get extensions.worktreeConfig)" = true ] || echo "worktreeConfig: was unset"
git worktree add --no-checkout -b docs/session-<date>-<slug> "$t" <start point> && echo "worktree: $t" \
  && git -C "$t" sparse-checkout init --cone && git -C "$t" sparse-checkout set docs/sessions docs/notes \
  && git -C "$t" read-tree -mu HEAD && [ "$(git -C "$t" config --bool core.sparseCheckoutCone)" = true ] && echo "sparse: ok"
```

**The worktree is sparse** (0.190.27): only the root's files, `docs/`'s own files, `docs/sessions/` and `docs/notes/`
are on disk: the session record, the resume pointer, the held notes and all five names Step 0 probes. A full
checkout of a repository with thousands of files costs minutes: in a 20 000-file test repository the full one took
46 s and the sparse one under 2 s. `read-tree` is not optional: `--no-checkout` leaves the index empty, and without
it every file reads as deleted. **`init --cone` and the last check are not optional either** (0.251.1): git 2.30.0 took
`set --cone` without an error, stored the flag as a file pattern, and left `TODO.md` out of the worktree, where an append
would have replaced the whole file.

- **Before reading or writing any other path in `<worktree>`** (a second tree Step 2 searched, a tracker `AGENTS.md` names in
  another folder, a tracker location the runner approved under Step 0) → `git -C "<worktree>" sparse-checkout add <its folder>` **first**. A tracked
  file outside the sparse checkout is **absent, not empty**: an append to it creates a file holding only the new
  lines, and committing that replaces the whole file. `git -C "<worktree>" ls-files -t -- <path>` printing `S`
  means it is outside. If you already wrote such a file, delete it, add the folder, and write again.
- **It printed `worktree:` but not `sparse: ok`** (most often a Git too old for `sparse-checkout`; give
  git's own message, if any) →
  `git worktree remove --force "<worktree>"` and `git branch -D docs/session-<date>-<slug>`, then the full checkout
  once, which takes the new `<worktree>`. Say that it was a full checkout, and why:

  ```bash
  t=$(mktemp -d)/session; t=$(cygpath -m "$t" 2>/dev/null || echo "$t")
  git worktree add -b docs/session-<date>-<slug> "$t" <start point> && echo "worktree: $t"
  ```
- **It printed `worktreeConfig: was unset`** → remember that for Step 6: the sparse settings switch that
  repository-wide setting on, and Step 6 switches it back off.
- **The git guard is on** → it asks the user to approve the branch name, because `docs/session-…` is not one of the
  project's branch types. That prompt is expected; say so beforehand.
- **`git worktree add` fails** → do not retry another way. On a branch that is not protected, write in the session's
  checkout and commit nothing. **On a protected branch, write the files into a new folder outside the repository**
  (`mktemp -d`) and give its path in Step 6: `branch_before_edit` holds there. Say why in Step 6 either way.

Every write in (a) to (f) goes into `<worktree>`, at the same paths relative to the project root, so the tracker
append lands in the default branch's copy. `Written at:` in (c) still names the **session's** checkout and sha.

**A commit that is not on `<default>` is never named by its id alone** (0.307.2). A rebase or a squash merge gives the work another
id, and the old one then leads nowhere. In the record, a tracker item, a fact or the pointer, write the id, its subject, its branch and
what it does: *`1a2b3c4` "fix: round the VAT per line" on `fix/vat-rounding`: rounds each line before the sum*. Check each id you write:
`git merge-base --is-ancestor <sha> <remote>/<default>` succeeds → it is on `<default>` and the id is enough. It fails, or there is no
`<default>` → write all four. The pointer's `Written at:` line needs no purpose.

### (a) `docs/sessions/YYYY-MM-DD-<slug>.md`

**If `docs/sessions/` does not exist, propose creating it** — say what it is for and let the runner decide.
Do not create it silently, and do not skip the record without saying so.

Sections:

```markdown
# Session: <what it was about>

**Date**: YYYY-MM-DD · **Branch**: <branch> · **Version**: <if the project has one>

## What was done
## PAUSED
## Findings filed
## Not done / left open
## Scope caveat
```

- **PAUSED** uses this literal form, verbatim, because `/initialize` and future readers match on it:

  ```
  PAUSED: <task> — subject: <record key> — <why it is stopped; what would unblock it>.
  Do NOT resume without explicit user instruction.
  ```

  `subject` follows `compaction_stop`: the record's key, never a person's name or email, nor a key this
  workspace maps to them; drop it when there is no record. A person with no usable key gets where to find
  them: `subject: (the customer the user pasted; ask again)`.

  **A paused or unfinished task with a review still open** (a finding with no outcome, or fixes not yet reviewed)
  gets that review's findings, after *Do NOT resume* or, for a task not paused, under *Not done / left open*. Each is
  **word for word**, with its label and its outcome: applied (commit, file:line), declined (why), pre-existing or open.
  Copy them from the file the review was saved in, from this session, or from the earlier session record that holds
  them. Labels alone (*"W1 to W3"*) leave the next session guessing, and a path into a folder git ignores does not
  reach another PC. *"Text lost"* is written only after all three were looked in, and the text is never rebuilt from
  the fix. **This record is pushed:** replace a personal value (`no_personal_data_recorded`) or a secret and say so,
  and show the user in Step 3, in full, any finding that describes a security weakness not yet fixed on the default branch; without
  their yes, write only its label and where the text is kept. *(0.288.1.)*

- **Findings filed** links each item to the section it landed in. If nothing was filed, say *"none — no
  finding worth keeping this session"*, which is a claim rather than a blank. Its last line is Step 1b's state:
  *"look back: work-monitor + retro, <n> candidates, <m> filed"* (or *retro only*), *"look back: skipped"*, or
  *"look back: not delivered"*.
- **Scope caveat** states what this record does **not** cover. A record written from a compacted context
  should say so.

### (b) Append findings to the tracker

**With several trackers, each item goes into the file Step 3 showed for it.** `<tracker>` below is that file.

Match the tracker's **existing** item shape — read a nearby item and follow it rather than importing a
format. A common one:

```markdown
- [ ] **<headline that is an action or a claim>.** *(<ID>. New <YYYY-MM-DD>.)* <body>
  - **<Bold lede.>** the evidence, measured
  - **Fix direction:** <what would close it>
```

**If the tracker uses IDs, never guess the next number — look it up**, in **every tracker and every archive and history file beside
them** (0.318.0). A closed item may have moved to the archive, with the highest ID of all, and several trackers can share one series.
Reusing an ID makes every existing reference to it ambiguous, and Step 2's search will not catch the collision because it is in the
ID rather than the wording. For IDs such as `T-145`, from the project root, on the copy the append lands on and on the session branches
that have not landed yet:

```bash
s=$(git for-each-ref --format='%(refname)' 'refs/heads/docs/session-*' 'refs/remotes/<remote>/docs/session-*')
git grep -howE 'T-[0-9]+' <start point> $s -- 'docs/TODO*.md' | sort -V | tail -1     # the highest; the next one is one above
```

**The append goes into the session's checkout, or there is no git** → search the files themselves: `grep -ohwE 'T-[0-9]+' <each file> | sort -V | tail -1`.

Put in the project's own ID form, and a quoted pattern or path for each tracker and for the archive `AGENTS.md` names. Where the
date is part of the ID (`S2026-12-27-5`), look for today's (`'S2026-12-27-[0-9]+'`). **Nothing printed is not *no IDs yet*:** run it once
with an ID you can see in the file. The items you add in this run count too. **Where `AGENTS.md` says a command gives the IDs, add
the item without one:** (f)'s run gives it.

**The tracker uses importance marks** (`grep -ciE "^[[:space:]]+[-*+] importance:" <tracker>` prints more than 0) → each item you add gets one, as its first sub-point:
`- importance: high · due: 2027-01-18 · blocks: <what waits for it>`, the last two only where true. *High*: a date within 30 days, a customer or legal duty, data or money at
risk, or other work waits; *low*: nobody is worse off without it for three months; else *medium*. The user confirmed it in Step 3. The order is `/housekeeping triage`'s.

Rules — each is a tracker convention, not a preference:

- **Append only.** Do not edit or delete existing items; superseded reasoning is struck through and kept, so
  items only grow. The one exception is the near-duplicate sub-bullet confirmed in Step 3.
- **Land it in an existing section.** If none fits, **propose** a new one — never invent one silently.
- **If the tracker publishes counts** (an index table with an open-item column), and your append changes one,
  **update it in the same edit.** `/initialize` Step 3 diffs that column against live counts and reports
  mismatches as staleness — leave it stale and the next session investigates drift this skill created minutes
  earlier. The two skills form a loop where one manufactures the signal the other reports.

### (c) Overwrite `docs/sessions/RESUME.md`

Keep it **small** — `/initialize` reads it first and its cheapness is the point. Last session date and a link
to its record · a **`Written at:`** line · **Agreements** still in force · the push state of the session's work, and each branch that is still only on this PC · **PAUSED** items · the 1–3
things the next session might pick up, explicitly marked **unconfirmed** · each held list change that is still open, in a line of its own. Overwrite; the dated records are the
history.

```markdown
**Written at:** `<branch>` @ `<sha>` "<subject>" (`git log -1 --format='%h %s'` when this file was written)
```

**Agreements** (0.294.0): what the user and a session settled in conversation about how the work goes from now on, such as *"the
full test run is at the end of the day"*, which no rule or file holds. One line each: the user's words, the date, and when it
ends if they said so. **Carry over every agreement from Step 1 that is still in force**: only the user's word or its own end
date ends one. In a long or compacted session, say that earlier ones may be missing. The file is shared, so no person's name goes in.
**Two kinds are not written here:** permission for an act that leaves the machine or is hard to undo (`discussion_first`; a push, a merge, a
message, a deletion), or for a full test run, which is asked each time; and *"start ready work without asking"*, which counts only from memory or `AGENTS.md`
(`work_while_waiting`): on a yes in Step 3, save it to memory. If the user wants it in `AGENTS.md`, do not edit that file during `/shutdown`: list it under
*Not done / left open*, for a branch of its own. None left → leave the heading out.

`/initialize` Step 1 checks that sha against the checkout it runs in, which is how a reader on another
machine, or on a checkout that is behind, learns that this pointer describes work it cannot see.

**Never write the commit or push state of this shutdown's own files** — the session record, the tracker
appends, this pointer. Step 6 commits them right after, and the sentence is false the moment it does: *"these files are uncommitted"* gets committed and pushed unchanged, and the pointer then misstates
its own state to every later reader. Those files are listed in the Step 6 hand-off, not here. Push state
means the **session's work**, as it is after Step 3b, stated against the `Written at:` sha. Uncommitted work that is
**not** this shutdown's output is listed by path, as existing only in the checkout that wrote the pointer.

### (d) Held notes into `docs/notes/PENDING_NOTES.md` (0.190.23)

Only when Step 1 found held notes. Append each `### ` entry of `<git dir>/pending-notes.md`, in order, to
`docs/notes/PENDING_NOTES.md` in `<worktree>` (or in the folder Step 4 wrote to instead), skipping an entry already
there word for word. With no copy there, create it with `/note`'s header first. It is now a file Step 4 wrote.
Note which entries you carried and which you skipped as already there. Leave `<git dir>/pending-notes.md` as it is:
Step 6 removes entries from it only once they are on `<default>`.

### (e) Confirmed facts into `docs/facts/` (0.242.0)

Only when Step 3 confirmed any. **First, in a sparse worktree,** `git -C "<worktree>" sparse-checkout add docs/facts`, as the rule on
paths outside the sparse checkout says: the files may exist on `<default>` and be absent here. A full checkout has them already.
**In a new folder outside the repository, copy the project's two files in first**, or the new file would hold only the new entry and replace the
list. Then add each entry to `MUST_KNOW.md` or `MORE.md`, creating the file if the project has none.
- **An entry that corrects an older one replaces it**: the old one moves to `MORE.md` as *replaced*, as Step 3 showed it. Two *current*
  entries that disagree would both load in every session. An entry checked again gets its new date.
- **The other documents a correction makes wrong are not fixed here**, since this skill commits only its own files: list them in the
  session record's *Not done / left open*, and in Step 6's report.

These are files Step 4 wrote, so Step 6 lands them. A feature branch that created the same file meets a conflict at its merge: keep both
sides' entries.

### (f) Pages built from the tracker (0.288.2)

Only when Step 2 found a command **and (b) changed the tracker**. It comes after every other write.
**Refused in Step 3, marked *only report* in Step 2, or no `<worktree>`** (not a git repository, or `git worktree add` failed) → do
not run it: the failure case below.

**1. Make the worktree full and stage what Step 4 wrote**, so that whatever differs from the index afterwards is the command's.
A generator reads sources from anywhere, and a sparse checkout makes them look missing. Give the shell call up to 10 minutes:

```bash
w="<worktree>"; [ "$(git -C "$w" rev-parse --abbrev-ref HEAD)" = docs/session-<date>-<slug> ] \
  && { [ "$(git -C "$w" config --bool core.sparseCheckout)" != true ] || git -C "$w" sparse-checkout disable; } \
  && git -C "$w" add -- <each file Step 4 wrote, by path> && echo "ready: full checkout"
```

**2. Run it in the worktree**, never in the session's checkout. No `ready` line above → do not. Give the call over 5 minutes. A
command that starts with `cd` or a variable, or joins several, goes in as `bash -c '<command>'`:

```bash
w="<worktree>"; t=$(command -v timeout)
[ "$(git -C "$w" rev-parse --abbrev-ref HEAD)" = docs/session-<date>-<slug> ] \
  && { (cd "$w" && ${t:+"$t" 300} <command>); echo "exit: $?"; }
echo "CHANGED:"; git -C "$w" diff --name-only; git -C "$w" ls-files --others --exclude-standard
```

- **`exit: 0`, and every path under `CHANGED:` is one `AGENTS.md` names, or the tracker** → they count as files Step 4 wrote:
  Step 6 lands them in the same commit. Nothing under it → the pages were current already; say so. Either way run
  `git -C "<worktree>" add -u`: a file rewritten with only other line endings is not listed, but would make Step 6's
  `git worktree remove` refuse.
- **The tracker is in the list** → read its diff. The command may give new items their IDs: put those IDs in the session record and
  in `RESUME.md` where they name the items. Anything else it changed there → the failure case.
- **Any other path** → Step 6 does not commit: its *Any other path in the list* case. Name the paths and the command.
- **The failure case: another exit code** (`124` is the 5 minutes running out), **no `exit:` line** (the call was cut off, as it can
  be where the shell has no `timeout`: check first that the command has stopped), **no `ready` line, a refusal, or a command
  not run.** The record lands without the pages; where a roadmap check stops Step 6's commit for that, commit once more with `ROADMAP_CHECK=off` before `git` (0.337.0; that check only, never `--no-verify`). If the command ran, undo what it wrote; this puts back the staged files and removes
  the rest, in the temporary worktree only, which the branch check guards:

  ```bash
  w="<worktree>"; [ "$(git -C "$w" rev-parse --abbrev-ref HEAD)" = docs/session-<date>-<slug> ] \
    && git -C "$w" checkout -q -- . && git -C "$w" clean -fdq && git -C "$w" status --short
  ```

  Then add one line to `RESUME.md` and to the record's *Not done / left open*: *"`<page>` is stale: `<command>` was not run"*, or
  *"failed: <the last line it printed>"*. Do not repair the generator or run it a second time here.

**Then correct the record's tidy-up line** (Step 1c, written in (a) before this ran) for each of these pages: *rebuilt* or *stale*.
Step 6's report and Step 7 use the corrected state.

## Step 5 — Verify, both sides

The open-item counts, the file sizes and the re-read are of the files as written: in `<worktree>` when Step 4 used
one. The instruction-file measurement is of the session's checkout, which is what its sessions load.

- **Count open items before and after the append, and report both numbers.** The delta must equal the number
  of items you added. Use `/initialize` Step 2's pattern (the `initialize` skill's `references/steps.md`) **including its self-test** — a miscount here is
  written to disk rather than merely reported. Both are here, so that file need not be opened: the count is
  `grep -cE "^[[:space:]]*- \[ \]" <file>`, and first `printf '  - [ ] x\n' | grep -cE "^[[:space:]]*- \[ \]"`
  **must print 1**; if it prints 0 the pattern is broken, and you say that instead of reporting a count.

  **Held notes are not `- [ ]` items:** for `docs/notes/PENDING_NOTES.md`, count `### ` lines before and after
  (`grep -c "^### " <file>`), and the delta must equal the entries carried, less any skipped as already there.

  **Count every file you wrote to.** An append routed into a second tree or a second tracker does not move the main tracker's
  count at all, so checking only the main file returns a delta of 0 and reads as *"the append failed."*

  **Use `-E` and escape the brackets.** `grep -c "^- [ ]" <tracker>` is a different command: `[ ]` is a
  character class matching one space, so it matches **nothing** and returns a silent `0` — the dead-check
  shape this pair exists to prevent, sitting inside the check itself.
- **Report the size of every file you appended to — every run, not only when it is over** (`wc -c <file>`).
  A run that prints no size reads exactly like a run where nothing was measured.

  **Flag it explicitly past the ceiling `/housekeeping` §4c sets** — ~256 KB today — and name the
  consequence, not the number alone: beyond it a session cannot read the tracker in one pass, so every later
  reader works from a slice it may mistake for the whole.

  **§4c owns that threshold and this is a second copy of it, deliberately** — a flag without its consequence
  is unactionable at the point of use. The cost of the copy is that the two must move together: change the
  ceiling here and change it in `/housekeeping` §4c in the same edit. A project set up for both tools holds
  each skill twice, under `.claude/skills/` and `.github/skills/`, so that is up to four places.

  **This reports; it never blocks.** Append anyway. This skill exists because findings evaporate, and
  refusing to write over a size threshold loses the very finding it was built to keep. What to do about the size is the
  user's decision, and `/housekeeping` §4e asks for it; a full run offers that in Step 7. **A tracker with a `**Tracker size:**` line
  in its header was decided:** give the size and that line's date, and flag it only over the number the line names.

  **There are three states here and only one of them is silent by accident — so name all three**, for each tracker. Silence is
  indistinguishable from having measured a small file, and two of these look like nothing happened:

  | state | what to print |
  |---|---|
  | appended to a tracker | `<path>, <n> bytes` + the flag if it fired |
  | **tracker resolved, nothing appended** — Step 3's rejections, or no finding worth keeping | `<path>, <n> bytes, nothing appended this run` |
  | no tracker resolved (Step 0's branch) | `no tracker resolved — no size to report` |

  **The middle row is the one a size-report bullet forgets**, because "report the size of what you appended
  to" is vacuously satisfied by an empty set.

  **Bytes, deliberately.** This ceiling is about how much a session can read in one pass, so `wc -c` is the
  right tool and there is no locale trap here. Do not try to reconcile it with `/housekeeping` §4d's
  instruction-file figures — those are **characters**, against a different limit.
- **Measure the instruction files every session loads — in characters, every run.** The tracker figure
  above is about reading; this one is about what the platform loads into **every** session. Claude Code
  warns past **40 000 chars per file** and past a **120 000-char total** (the floors — both limits scale up
  on a 1M-context session, so flag at the floor, never at the figure you happened to see). The total is how
  a project's `CLAUDE.md` grows past the limit **one session at a time**, with every single write looking
  small. Report three things:

  1. **The instruction total** and the three largest files. The set is `CLAUDE.md`, `.claude/CLAUDE.md`,
     `CLAUDE.local.md`, `AGENTS.md` and `docs/facts/MUST_KNOW.md` **when either `CLAUDE.md` imports it**, and **every** `.claude/rules/**/*.md`.
     A rule with no `paths:` loads at launch; a rule **with** `paths:` loads as soon as the session reads a
     matching file and counts from then on — so a rule scoped to source code counts in almost every
     working session. Narrowing `paths:` is not a way to get under the limit.
  2. **Every one of those files this session grew**, with the growth in characters — compare against the
     session's base from Step 1 (`git show <base>:<file>`), not against memory.
  3. **Whether this run itself wrote to one of them.** Only (e)'s `MUST_KNOW.md` is expected: give its characters against its
     own limit of 3 000. The rest of what Step 4 writes is not loaded every session. If a write landed in an instruction
     file anyway, name it — that is how a session log turns into a per-session cost.

  ```bash
  python - <<'EOF'
  import glob, os
  text = lambda f: open(f, 'rb').read().decode('utf-8', 'replace')    # bytes -> chars, CRLF kept
  fs = [f for f in ('CLAUDE.md', '.claude/CLAUDE.md', 'CLAUDE.local.md', 'AGENTS.md', 'docs/facts/MUST_KNOW.md') if os.path.exists(f)]
  fs += glob.glob('.claude/rules/**/*.md', recursive=True)   # every rule: a scoped one counts once loaded
  n = {f: len(text(f)) for f in fs}
  print(len(n), 'files,', sum(n.values()), 'chars')
  for f, c in sorted(n.items(), key=lambda x: -x[1])[:3]:
      print(c, f)
  EOF
  ```

  **Decode from bytes, as above — never `open(f).read()`.** Python's default text mode turns every CRLF into
  one character, and the platform counts both: a delivered `CLAUDE.md` it reported at *112.4k* reads 111.2k
  that way. Drop `AGENTS.md` from the set if neither `CLAUDE.md` nor `.claude/CLAUDE.md` `@import`s it. **The platform's total also
  includes the user's own `~/.claude/CLAUDE.md`**, which this figure does not — say so beside the number.

  **Flag, never block — the same as the tracker bullet above.** Past either floor, name the file, the figure
  and the remedy: **`/housekeeping`** §4d measures and names the remedies — rationale out of a rule, a
  procedure into a skill, history out of `CLAUDE.md` into a session record or `docs/`. Narrowing a rule's
  `paths:` does not reduce the total. Silence here reads exactly like a small file, so print the line
  even when everything is under.
- **The counts and sizes are taken after (f)**, which may write to the tracker; the delta stays the number of items you added.
- **Re-read the finished session record WHOLE — not the diff.** Contradictions between a new paragraph and an
  older one are invisible in a diff and obvious in the finished file, because what they contradict has not
  changed.
- If the project has a health check or gate and this session touched anything it covers, run it **in the
  session's checkout** and report the result. The sparse `<worktree>` is missing most of the repository, so a
  check run there reports failures that are not real. (f)'s command is the one exception, in the worktree it made full.

## Step 6 — Land the record, then hand off

**Land only the files Step 4 wrote, from `<worktree>`.** Skip this part where Step 4 wrote no worktree (not a git
repository, or `git worktree add` failed): nothing is committed there. **Type the worktree path into every command;
an empty path makes git act on the session's checkout.**

**1. Stage and check.**

```bash
git -C "<worktree>" add -- <each file Step 4 wrote, by path>
git -C "<worktree>" diff --cached --name-only    # exactly that list (a file that came out unchanged is absent)
```

- **(f)'s pages** are in the list only when its command succeeded, each one a file `AGENTS.md` names.
- **Any other path in the list** (or, where (f)'s command ran, under its `CHANGED:`) → do not commit. Leave the worktree as it is, and report its path and the paths.
- **The list is empty** (every file came out identical to the start point's copy) → nothing to land; say so, then
  part 4's `check_unsaved_work` call (only its `folders` answer counts here: the branch has no
  commit of its own, so it goes either way), part 4's `git status` check, `git worktree remove "<worktree>"` and `git branch -D docs/session-<date>-<slug>`, then part 4's
  `worktreeConfig` step.

**2. Commit, on the session branch.**

```bash
git -C "<worktree>" commit -m "docs(sessions): <date> <slug>"
```

Use the project's own commit format where `AGENTS.md` or `CONTRIBUTING.md` names one (`commit_conventions`).
**The commit fails** (a hook, but not the roadmap check in (f)'s failure case or in the two commits after a rebase below, which are made with `ROADMAP_CHECK=off` before `git` where that check stops them; no `user.name`, signing) → stop: leave the worktree, report its path and git's message.
From here on the record is safe whatever the push does: the commit is on a branch.

**3. Push.** One of three, decided before pushing:

- **No remote** → push nothing. The record is on the local branch `docs/session-<date>-<slug>`; say so.
- **The git guard is on** (`.claude/scripts/git_scope_guard.config.json` exists, or Step 4's branch name drew its
  prompt) → it denies a push to a protected branch by design, so do not try one:
  `git -C "<worktree>" push -u <remote> docs/session-<date>-<slug>`, and report that branch for the user to land.
- **Otherwise** → `git -C "<worktree>" push <remote> HEAD:<default>`.
  - **Rejected as non-fast-forward** (the default branch moved since the fetch) →
    `git -C "<worktree>" fetch <remote> && git -C "<worktree>" rebase <remote>/<default>`, then *IDs after a rebase* below, then push **once** more. A
    rebase that stops on a conflict → `git -C "<worktree>" rebase --abort`. A conflict or a second rejection → the
    session-branch push below. **Where (f)'s pages are in the commit, *Pages after a rebase* below comes before that second push.**
  - **Refused for another reason** (branch protection on the remote, a server hook, a guard this skill did not
    detect) → `git -C "<worktree>" push -u <remote> docs/session-<date>-<slug>`, and report that branch for the user
    to land. Open no pull request.
- **A session-branch push fails too** (offline, credentials, the name already taken on the remote) → nothing left
  the machine. Do not retry. Report that the record is committed on the **local** branch
  `docs/session-<date>-<slug>`, with the sha and git's message, for the user to push.
- **IDs after a rebase** (0.318.0), whenever (b) added an item with an ID, pages or not. Another session may have landed the same ID
  meanwhile, in another tracker, and git merges that without a conflict. For each ID (b) looked up, with (b)'s patterns:
  `git grep -nwF '<ID>' <remote>/<default> -- 'docs/TODO*.md'`. Nothing printed → it is still ours. Printed → it belongs to another
  item: take the next free one by (b)'s whole command on `<remote>/<default>`, session branches included, since this run's own holds our
  other new items; count each ID given here too. Change it in **our** item, the record and `RESUME.md`, and
  commit that as a second commit, never an amend, before the push.
- **Pages after a rebase** (0.288.2). The pages were built from the tracker as it was before the rebase, so build them again:
  - **The rebase stopped, and `git -C "<worktree>" diff --name-only --diff-filter=U` lists only (f)'s pages** → do not abort. Take the
    default branch's copy, which a rebase calls *ours*, and go on: `git -C "<worktree>" checkout --ours -- <those pages>`,
    `git -C "<worktree>" add -- <those pages>`, `GIT_EDITOR=true git -C "<worktree>" rebase --continue`. Any other file listed, or
    one of these commands fails → abort, as above.
  - **The command gave our items their IDs** → look each ID up on the default branch, by *IDs after a rebase*'s command.
    One that is there now belongs to another item: take it off **our** item in `<worktree>` and stage the tracker, before the
    command runs again. Put the new ID in the record and `RESUME.md`.
  - **Then run (f)'s second block again.** The same outcomes, with one difference: **a second commit, never an amend**, because a
    page can name the commit it was built from.
    - **Good** → `git -C "<worktree>" add -- <the changed paths>`, `git -C "<worktree>" add -u`,
      `git -C "<worktree>" commit -m "docs: rebuild <pages>"` (nothing staged → no commit), and the one push that is left.
    - **An unexpected path** → do not push; leave the worktree and report it.
    - **Failed** → (f)'s undo block, `git -C "<worktree>" checkout <remote>/<default> -- <each page>` (`git rm` for a page not
      there), and the *stale* line in `RESUME.md` and the record: where they said *rebuilt*, change it to *stale*, and where they
      named an ID you took off, name the item by its headline. Then add, a second commit, and push.
  - **Before that push, any ID our items carry is also on another item** → do not push to `<default>`: the session-branch push above,
    and the report names the ID.
- **The record went to a session branch with an item that has an ID** → another session can take that ID before the branch lands: say in the
  report which IDs to look up again then.
- **The record went to a session branch** → its pages go stale if `<default>` moves before that branch lands: say in the report to
  run `<command>` again then.
- **Never** retry with `--force`, push another branch here (Step 3b did that), or merge. **Name a remote branch as the record's home only
  after the push to it succeeded.**

**4. Clean up.** **Held notes (Step 4 (d))** → remove from `<git dir>/pending-notes.md` exactly the entries that
are now on `<default>`, and no other line: those skipped as already there (they were in the start point's copy), and
those carried, **only when the record landed on `<default>`**. Another session may have added an entry since Step 4,
so never rewrite the whole file. A record left on a session branch, local or remote, or not committed → keep the
carried entries; the next `/shutdown` skips them once that branch is merged and removes them then. This applies also
when the staged list came out empty. The file is outside the working tree, so no branch rule applies.

**First call Repo-Atlas's `check_unsaved_work`** (0.287.4; `tool_moments`), where it is listed, through tool search
too: `repository` = `<worktree>`, `branch` = `docs/session-<date>-<slug>`, `repository_summary` = `true` (0.316.0: without
it, Repo-Atlas from 0.1.12 on leaves `folders` out). Read two things from the answer:

- **the `folders` row for `<worktree>`:** `changed`, `untracked` and `conflicted` all 0 → the worktree can go. Anything
  else, `null` included → leave the worktree, and report its path and the counts. Other folders listed
  but not this one → leave it too.
- **`content_on_default_branch`** in the branch's entry under `branches` (before 0.1.12: under `branch`): `true` → the branch may
  be deleted below. `null` (not known, for example no default branch recorded for the remote) → it says nothing: where the record
  landed decides, in the last point below. Anything else → keep it. The `verdict` itself reads `safe_once_not_checked_out` or
  `not_safe` here because the worktree still has the branch checked out, so do not stop and ask on it or on `outcome`: these two fields decide. The field judges the
  remote's own default branch: where `<default>` is an integration branch the project names, the branch may go when
  `git merge-base --is-ancestor docs/session-<date>-<slug> <remote>/<default>` succeeds instead.

**No answer to use** (not listed, the call fails, `outcome` is `not_checked`, or `folders` is missing or empty) → say so in the report in
one line, and go on by the git rules below; where the record landed then decides about the branch, in the last point.

**Then ask git itself, whatever the answer was** (0.316.0). `git worktree remove` does not refuse untracked files where
`status.showUntrackedFiles` is `no`: tried on git 2.56.1, the file was gone.

```bash
git -C "<worktree>" status --porcelain --untracked-files=all    # MUST print nothing
```

Any line, or an error → leave the worktree, and report its path and the lines. Nothing printed → the commit is on a branch, so the worktree can go:

```bash
git worktree remove "<worktree>"
```

- **It refuses** (files in it that were never committed) → leave it, and report its path. Never add `--force`.
- **It went, and Step 4 printed `worktreeConfig: was unset`** → switch the setting back off, unless a
  `config.worktree` file still needs it: another worktree's sparse settings, or, in a bare repository with
  worktrees, the `core.bare` setting git moved into the shared one. "In use, kept" is then correct, not a failure:

  ```bash
  c=$(git rev-parse --git-common-dir); ls "$c"/config.worktree "$c"/worktrees/*/config.worktree 2>/dev/null | grep -q . && echo "worktreeConfig: in use, kept" || { git config --unset extensions.worktreeConfig && echo "worktreeConfig: unset again"; }
  ```
- **The record landed on `<default>`, and the check above did not say keep** → the session branch has served: `git branch -D docs/session-<date>-<slug>`.
  **Landed anywhere else, or nowhere → keep the branch.** It is the only ref holding the record.

If the session's checkout is on `<default>` with a clean tree, `git pull --ff-only` brings the record in. Otherwise
say that the checkout gets it on its next pull from `<default>`. Do not switch the session's branch.

Report. **It opens with whatever still exists only on this PC, when anything does** (Step 3b): each branch with its commit
count and why it stayed (declined, the push failed and git's message, paused, protected, another remote's, *probably landed, a
guess*, no remote), then uncommitted files by worktree, detached commits, and stashes; and, when the survey failed or was not complete, that
first of all. For each declined or failed branch give the exact command,
`git push -u --no-follow-tags <remote> 'refs/heads/<branch>:refs/heads/<branch>'`. A paused branch gets no command. Then:

- the files written, by path;
- the before/after open-item counts from Step 5;
- **the look-back's state** (Step 1b), as the record's *Findings filed* gives it;
- **the size of each file appended to**, with the over-ceiling flag if it fired (Step 5) — or the
  `no tracker resolved` line, so the reader can tell a small tracker from an unmeasured one;
- **the always-loaded instruction total** (Step 5), in characters against the 120 000 floor, the files this
  session grew and by how much, and any file over 40 000 — flagged, with `/housekeeping` named as the remedy;
- **what Step 3b pushed**: each branch with its sha on the remote; or *"nothing existed only here"*, with the number of
  branches checked; and any branch taken as already landed;
- **any finding that had nowhere to go** (Step 0's no-tracker branch), so it is not silently lost;
- **the to-do check** (Step 2; 0.340.0), one line: findings compared, near-duplicates found, trackers it did not read; or *not run*, with why;
- **held notes** (Step 4 (d)): how many were carried, skipped and removed from the held file, and how many are
  still held, and why;
- **the pages built from the tracker** (Step 4 (f)), when Step 2 found a command and the tracker changed: *rebuilt and landed*,
  with the files; *already current*; or **stale**, with the page, the command to run and why it did not;
- **where the record landed:** the commit and the branch it is on (`<sha>` on `<default>`; or on
  `docs/session-<date>-<slug>`, saying whether that branch is on the remote or only local, and why), or
  **explicitly, that nothing was committed**, with why and where the files are (a worktree or folder left in place
  is named by its full path) for the runner to commit;
- **a worktree left in place after Step 4 printed `worktreeConfig: was unset`:** that `extensions.worktreeConfig` is
  still on, and that once the worktree is removed, `git config --unset extensions.worktreeConfig` switches it off;
- **the tidy-up check** (Step 1c), one line per signal. **In a light run with anything stale or missing, done items to
  archive, or a tracker *over*, end the report with it:** *"`/shutdown full` would refresh the changelog and the system map, offer to create the
  missing roadmap, offer triage of 12 done items, and offer to decide what to do about `docs/TODO.md`, 281,656 bytes."* That names what a full run does; it is not an offer to run it now.

Then **stop**, or in a full run go on to Step 7. Do not commit or push anything else, do not open a pull request, do
not offer to: Step 3b was the place to ask.

---

## Step 7 — Full run only: the tidy-up, after the record has landed

**Only in a full run, and only after Step 6.** Typing `full` asked for this work, so it is not this skill's
*its own files only* limit: **each tool runs by its own steps**, never a merge, never a pull request opened. **All documents of item 1 go on one branch** (0.322.0),
for one pull request; item 2's `/housekeeping` keeps its own.

1. **The documents, in one question.** List each document Step 1c found stale or missing, and each held tracker change Step 1c listed, with no *none* among several answers
   (`write_for_the_reader` obligation 6 gives the shape for two and for more; one document → *yes* or *not now*): *"Refresh or create
   which? changelog (14 commits behind), system map (3 commits under its roots), roadmap (missing), README (missing), tracker (T-12 done by #45). They go on one branch, `docs/lists-<date>`,
   which I then push"* (no remote: leave the push out). A pick is the yes to that push, whatever it ends up holding, and to nothing else. **The tracker changes first**: the change, its
   entry taken out of `docs/notes/PENDING_NOTES.md` and its line out of `RESUME.md`, and, where `AGENTS.md` names a command to run after a tracker change, that command's pages (as in Step 4 (f), in this worktree), in one
   commit `docs(tracker): …`. After that commit take exactly that entry out of `<git dir>/pending-notes.md` too, or the next `/shutdown` carries it again. Then run
   `/changelog`, `/system-map` or `/roadmap` for each one picked, in that order, each by its own `SKILL.md`. Use
   the state Step 4 (f) corrected. Nothing
   stale, missing or held → say so in one line and skip to item 2.
   **A README has no skill of its own:** write it last, on the same branch. Short: what the project is, how to
   build, test and run it, and links to the map, the changelog, the roadmap and `AGENTS.md`. Each statement comes from a file you
   read; what no file says is left out or asked. One that holds only a title or template text is replaced, and you say what it held.
   **A missing one the user says they do not want** gets one line in `AGENTS.md`, *"No roadmap here: <their reason>"*, on that same branch,
   so the next run reports it as decided. Not picked is not a no: it is reported again next time.
   **A refresh needs the whole repository.** A generator reads sources from anywhere: its notes, and the files its
   entries link to. Run it in a **full** worktree, never a sparse one like Step 4's. A
   sparse checkout makes a missing source look like a broken link: a roadmap refresh run with only `scripts/` and
   its output folder gave 15 false warnings (BE-terna-Retail, 2026-11-20).

   **One worktree for all of them,** outside the project. `<base>` is where Step 6 left the record: `<remote>/<default>` (also when the record was not committed at all); or, when it went to a session branch,
   **that branch**, so the tracker holds this session's findings and the user has one branch to land, not two; with no remote, the local `docs/session-…` branch Step 6 names.

   ```bash
   t=$(mktemp -d)/lists; t=$(cygpath -m "$t" 2>/dev/null || echo "$t")
   git branch -a --list '*docs/lists-<date>*'      # taken here or on the remote → another suffix
   git worktree add --no-track -b <lists branch> "$t" <base> && echo "worktree: $t"
   ```

   `<lists branch>` is `docs/lists-<date>`, or with `-2` where that is taken; type the same name in every command. The git guard asks the user about it, as for `docs/session-…`: say so
   beforehand. **No `worktree:` line, or not a git repository** → write nothing, and report the documents as still stale. Tell each tool which `<default>` Step 1 found. Run each tool there and commit after each, only the files it wrote: `docs(changelog): …`, `docs(system-map): …`, `docs(roadmap): …`, in the
   project's own form. One that fails → put back what it left, in this worktree only: `git -C "<worktree>" reset -q --hard` and `git -C "<worktree>" clean -fdq`; say so, and go on with the next.
   **Then, by `git -C "<worktree>" log --oneline <base>..HEAD`:** nothing → no push; remove the worktree, then `git branch -D <lists branch>`. Commits →
   `git -C "<worktree>" push -u <remote> <lists branch>`; a push that fails leaves the branch here: say so, no retry. Remove the worktree as Step 6 removes its own, never with
   `--force`.
2. **The tracker, as an offer**, one question. Step 1c found done items → *"Run `/housekeeping archive` now? It triages with your
   yes on each verdict, then archives what that closed"*, and, when a tracker is *over*, *"then asks what to do about its size, if it is still
   over"*. No done items, but a tracker *over* → *"Run `/housekeeping` now? `docs/TODO.md` is 281,656 bytes, over what a session reads
   in one pass; it measures where they are and asks you once what to do."* Neither → no offer. Offer it only
   when Step 6 landed the record on `<default>` **and** the session's checkout is on `<default>` with a clean tree,
   so Step 6's `git pull --ff-only` brought the record in and the tracker triage reads holds this session's findings.
   Otherwise do not offer it, and say why. A record on another branch, or not committed, would mean triage editing
   the tracker that record also edits, and this skill never switches the session's branch to get there.
3. **Report:** for each tool, what it wrote and its commit, or *not committed* with why; and the one branch, pushed or only on this PC, with *open one pull request for it*; cut from a session branch, *it holds the session record too, so land this one only*. Then stop.

An answer the tool chose (Copilot autopilot) is no choice: take it as *skip*, for both items.

## Non-goals

- **Firing at the end of a task** — see *When this runs*. One run per session, on the user's word; a merged
  PR or a finished task is `list_pending_work`'s trigger, not this skill's.
- **Merging the session's work, or opening its pull request.** Step 3b commits and pushes it on the user's yes, to its
  own branches; Step 6 lands the record and nothing else.
- **Deciding alone what is worth filing** — Step 3 confirms first.
- **Rewriting tracker history** — append only.
- **Archive sweeps and triage in Steps 0–6** — re-adjudicating items and moving completed ones out is a separate,
  deliberate operation, and it has a home: `/housekeeping triage` and `/housekeeping archive`, which a full run's
  Step 7 offers after the record has landed. This skill
  appends — plus the one confirmed near-duplicate sub-bullet Step 4b allows, and the replaced fact Step 4 (e) moves — and **removes nothing, ever** (taking landed entries out of the held-notes file outside the working tree is not a
  removal: Step 6; nor is taking out the entry of a held list change once it is made: Step 7).
