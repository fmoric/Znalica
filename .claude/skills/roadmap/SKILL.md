---
name: roadmap
description: Use when the roadmap is missing or stale, or after planning changes — builds Markdown, JSON and an HTML page from the tracker, specs and notes; never invents a date or state.
---

# Roadmap

A roadmap answers two questions for someone who was not in the room: **where is this going, and where does
each piece stand?** It is only worth having if every line can be checked, so **every item links the source
that says so**, and anything no source says is asked, not written.

**A script writes the three files; you never write or edit them by hand** (0.290.0). You keep the notes file beside them.

## 1 — Find what already exists

1. **The project's own generator**: a script `AGENTS.md` names, or one that writes the roadmap from notes beside it. Run its
   staleness check if it has one, regenerate, report, stop. It stays; do not replace it with this skill's script, and edit its
   notes, never its output.
2. **`docs/roadmap-notes.toml`** → the script is in use here: §2.
3. **Neither** → first use: §3. An earlier roadmap (`docs/**/roadmap*`, or the path `AGENTS.md` names) is its starting point.

**The script needs Python 3.11 or later** and nothing else. Find one: `python --version`, then `python3 --version`, then `py -3
--version` on Windows, and use that name in every command below. None → the roadmap was **not run**: say *"not run: no Python
3.11 or later"*, leave the files as they are, and do not write them by hand instead.

## 2 — Update it

```
python .claude/scripts/docgen/generate_docs.py roadmap
python .claude/scripts/docgen/generate_docs.py roadmap --check
```

The first writes the Markdown, the JSON and the page together, or says *already current* and writes nothing. The second writes
nothing: exit 0 is current, **1 is stale**, and **2 means it could not judge** (a source it could not read, wrong notes),
which is never reported as current. Both print the warnings, so exit 0 can still come with a part of the tracker left out. The project is the one the script was delivered into; `--root <folder>` names another.

0. **No check at each commit here, and no line in `AGENTS.md` that says the user does not want one** → offer it once (§8, 0.337.0).
1. **Bring the notes up to date first** with what this session decided or learned (§4), each with its source. **Compare their `tracker` list with the
   trackers `AGENTS.md` names** (0.318.0), and add one that is missing: the script reads only the files in that list, and calls the roadmap current without the others.
2. Run it, and **read every warning it prints**. One is work for you: a notes entry that matches no tracker item, an item whose
   state is `unknown`, a line that looks like a checkbox and could not be read, two items with one title, an id that is no longer used
   because the tracker changed the item's title. **It refuses to write**, and says what to do, when an id it gave
   would move to another item, when it cannot find the ids it gave, or when a file it did not write is where
   the roadmap goes.
3. A state that is wrong is corrected in the tracker or the notes, then the script is run again.

**The tracker is only read.** Ticking or rewording an item there is a tracker change, with that file's own rules.

**A merge conflict in a generated file** is resolved by taking either side whole and running the script (0.261.0). The JSON holds
the ids already given, so take a whole side of it, never a mix. **Two branches may have given one id to two items, and git can merge that without a conflict**; the
script then refuses and names both:

1. Take one side of the JSON whole (`git checkout <branch> -- docs/roadmap.json`).
2. The items only the other side had (`git show <other branch>:docs/roadmap.json`) get new ids. Take every `match`, `parent` and
   `requires` that names one of their old ids out of the notes, and note what it said.
3. Run the script, read the new ids, put those references back with them, and run it again.

**Where to commit it:** with the work, where `AGENTS.md` says to rebuild it with each change or the check of §8 is on, or with the other lists on one branch at the session's end, never in a pull request for the roadmap
alone while other work goes on (`pr-merge-approval`, *List changes ride with the work*).

## 3 — First use in a project

1. **Resolve the tracker** exactly as the `initialize` skill's Step 0 (its `references/steps.md`) does (the ones `AGENTS.md` names, all of them; else the same candidates:
   exactly one that exists is the tracker, two or more → ask which is authoritative, or whether all are). **Several trackers** → name each to the script in step 2, `--tracker` once per file, then their archive: by itself it takes one. The script reads checkbox items (`- [ ]`, `- [x]`); a box
   under another box is a step of that item. An item's own id is read at its start with a full stop or colon (`AB-12. Title`, `**AB-12.** Title`), or first in
   its bracket (`*(AB-12. New …)*`). A tracker in another form gives no items: say so, and keep them in the notes.
2. **Write the first notes file**, naming what the defaults would not find:
   `python .claude/scripts/docgen/generate_docs.py roadmap --start`. `--tracker <file>` (repeatable: each tracker, then the
   archive; `--tracker none` for none) and `--output docs/reference/roadmap` (the path without its ending) are its options. It
   carries over an earlier `roadmap.json`: ids, titles, states with their sources, dates, themes and decisions, and names the fields it
   has no place for. An earlier roadmap that is Markdown only is not carried over, apart from its *Decided* section: move its items into the
   notes yourself, ids included, then delete that file; the script does not replace a file it did not write, except the roadmap `--start` carried over (`carried_over` in the notes).
3. **Read the notes file once, whole**, with what the command said: items that may now be listed twice, items the tracker ticks but
   the old roadmap did not call done, and text that was not carried over.
4. Run the script, and **compare with the earlier roadmap** (`git diff`): no id lost, and every changed state explained by a source.
5. **Offer the check at each commit** (§8).
6. **Add one line to `AGENTS.md`** (with the change, in the same review), so `/shutdown` and `/housekeeping` run it too:

   > After editing `docs/TODO.md` (each tracker, where there are several) or `docs/roadmap-notes.toml`, run `python .claude/scripts/docgen/generate_docs.py roadmap` and
   > commit `docs/roadmap.md`, `docs/roadmap.json` and `docs/roadmap.html` with it. The ids it gives are the roadmap's; it writes none into the tracker.

   Use the real paths. Where the project has a test suite in CI, offer (do not add unasked) a test that runs `--check`.

The default paths are `docs/roadmap.md`, `.json` and `.html`. **Not `ROADMAP.md` at the repository root**: the `initialize` and
`housekeeping` skills probe that name for the project's tracker, and a roadmap there would be read as the backlog.

## 4 — The notes file, `docs/roadmap-notes.toml`

It holds what no other file says. A misspelt field is an error, not ignored. Every value is text in quotes, dates too, or a list of such texts.

| Field | Holds |
|---|---|
| `project`, `tracker`, `output`, `specs` | the name; the tracker files (`[]` when there is none); the three files' path without its ending; the specs folder (`docs/specs`) |
| `id_prefix`, `open_state` | the letters of new ids (`R` → `R-01`); the state of an open tracker item (`planned`) |
| `carried_over` | written by `--start`: the earlier roadmap that the first run may replace |
| `intro`, `remark` | text under the title; a list of extra lines for *Warnings* |
| `[states]` | a state of this project's own = what it means |
| `[sections]` | a tracker heading = the id of the theme its items belong to |
| `[[theme]]` | `id`, `title`, and optionally `text`, `parent` (a theme inside a theme), `source`, `requires`, `target` with `target_source`. Their order is the roadmap's order |
| `[[item]]` | **about a tracker item:** `match` (its title, its id in the tracker, or the id the last roadmap shows). **An item of its own:** `id` and `title`. Both, optionally: `state` with `source`, `spec`, `parent`, `requires`, `note`, `started`, `finished`, `target` with `target_source`; with `match` also `id` and a shorter `title`; without it `was` |
| `[[decided]]` | `decision`, `when`, `source` |

- **An id is given once.** The tracker's own id is kept, whatever its title becomes; any other item keeps the one the last `roadmap.json` gave it, found by its
  title. When the tracker rewords a title, add an `[[item]]` with the new title as `match` and the old `id`. An item moved from the
  tracker to the notes keeps its `id`; when its title changes there, add `was` = the title before.
- **Importance, due date and what waits for an item come from the tracker** (0.337.0), never from the notes: the line `importance: high · due: 2027-01-18 · blocks: <what waits>`
  under an open item, or a heading such as `## High Priority`. `/housekeeping triage` writes them. The roadmap shows them and orders a theme's open items by them: high,
  medium, no mark, low, then the earlier due date. A mark that cannot be read is a warning.
- **`due` and `target` are two things:** `due`, in the tracker, is when it must be done; `target`, in the notes, is when it is planned. Both are shown, and a plain date in `target`
  after `due` is a warning: ask the user which one moves.
- **Changing `output`** → move the three files there in the same change; the JSON holds the ids.
- **Code** → themes are what the work is for, with phases or milestones as themes inside them.
- **Specs and processes** (a consultant-style repository) → a theme for each business process and an item for each spec, its `spec`
  field naming the file. Add the pipeline's own states (*draft, handed to the developer, built*) under `[states]`. A grade is often
  given in conversation and recorded nowhere, and *built* usually happens in another repository: take either from a source that says
  so (the spec's status line, the user's answer with its date), and otherwise **ask**. A spec with no recorded grade is *draft* only
  if the user confirms it.

## 5 — States

| State | Means |
|---|---|
| `exploring` | the problem is real; the shape is not known |
| `planned` | agreed; not started |
| `designed` | its spec is graded A or B; nothing built yet |
| `in progress` | someone is working on it — named |
| `blocked` | waiting on something — named |
| `done` | landed |
| `deferred` | not now; may return |
| `rejected` | decided against — linked to the decision |
| `superseded` | replaced — by what, linked |
| `unknown` | **no rule could classify it** — listed, never guessed |

`deferred` and `rejected` matter most: without them a dropped item is deleted, and the next person proposes it again.

**How the script decides a state**, first match wins: a ticked tracker item is `done`; the notes' `state`, which needs a `source`; a
spec whose `**Status:**` line records grade A or B (*graded B*) is `designed`; an open tracker item has `open_state`; anything else is
`unknown`. The last grade on the line that is stated counts: *graded B*, or *grade B* as a statement of its
own. One that may not stand (*not yet graded B*, *target grade A*, *grade B required*, *previous version graded B*) does not; when the line has
no other, a warning names the spec, and you give the item a `state` with its `source`. **A theme's state comes from its
items**: `in progress` when one is, or when some have landed and others are still to do; `blocked` or `deferred` when that is all that is
left; `done` when all have ended and one landed. A theme is not counted in any total.

## 6 — Never invent

- **No date** that no source gives. "Planned" is a state; a quarter is a claim. A date you estimated is not a source.
- **No state** that no source gives. An item the tracker marks open is not "in progress" because a branch exists: say both facts
  instead, in its `note`.
- **No decision.** A direction nobody wrote down is a question for the user: ask it, and write the answer
  with its date and who gave it.

## 7 — `roadmap.json`, for another tool or project to read

**This core is fixed by the template**, so any two delivered projects can read each other; the script writes it, and a project's
own generator may add fields, never change the meaning of these:

- top level: `schema` (integer; this is `1`), `project`, `commit`, `generated` (date), `states` (the list in
  use), `items`;
- each item: `id`, `title`, `state` (one of `states`), `source` (link or path); optionally `parent` (an
  `id`), `container` (true for an item that only groups others), `requires` (a list of `id`s).

A change to the core bumps `schema`; tell anyone known to read the file before it lands.

**A roadmap over several projects** is not something this script makes. A generator of the project's own may include another
project's `roadmap.json`, read from a pinned commit it names. **That project's states are its own: show them, never re-derive
them**, and refer to its items as `<project>:<id>`.

**What a project's own generator must hold to** (the same in the `system-map` skill): a `--check` that writes nothing, names each
stale file, uses a different exit code for a source it could not read, and judges every output the same way, the built-at stamp
included; a test in the project's suite that runs it; a self-test on small invented inputs against a known-good output; and a line in
`AGENTS.md` naming the command and the kind of change that requires it. **A `--check` result is about the tree it ran on**: after the
last commit or amend, run it again before you report it passed.

## 8 — A check at each commit (0.337.0)

`roadmap_commit_check.sh`, beside the generator, stops a commit that changes a tracker, the notes, a spec an item names or the roadmap, and leaves the roadmap stale or a part of this out. It says which command puts it
right, and writes nothing itself. It is inert until a git hook calls it. **Only for a roadmap this script writes, and only on the user's yes**, asked with the question tool. The cost to name: a commit that touches the to-do
list has to hold the rebuilt roadmap, also when it only ticks one item, and every commit takes 1 to 1.5 seconds longer. **Not checked:** a rebase, and a merge without conflicts, here, by a pull or on the git host.

**A no, or a case below where nothing may be changed** → one line in `AGENTS.md`, *"No roadmap check at each commit: <the reason>"*, and it is not offered again. **A check the project already has** (a hook or a CI step that
runs `--check`) stays, and nothing is offered.

**A yes:**

1. **Find where git looks for hooks:** `git config --show-origin core.hooksPath` and `git rev-parse --git-path hooks`; and a hook manager: `.husky/`, `lefthook.yml`, `.pre-commit-config.yaml`.
2. **These are the lines.** The path is from the repository's root, where git starts a hook; for a project in a subfolder put that folder before both paths (`app/.claude/…`):

   ```sh
   # The roadmap fits the to-do list, or the commit is stopped.
   if [ -f .claude/scripts/docgen/roadmap_commit_check.sh ]; then
     sh .claude/scripts/docgen/roadmap_commit_check.sh || exit 1
   fi
   ```

3. **Where they go**, the first that fits:
   - **A hook manager** → into its pre-commit step, in its own form; its setting of `core.hooksPath` stays.
   - **`core.hooksPath` names a folder outside the project** → that hook serves other projects too: change nothing, say so.
   - **`core.hooksPath` names a folder of the project** → into its `pre-commit`, or a new one there. The setting stays.
   - **Not set, and `.git/hooks` holds a hook without the ending `.sample`** → it is this clone's only, and setting `core.hooksPath` would switch it off. Name each one and ask: move them into `.githooks/` with
     the lines (then the next point), or add the lines to `.git/hooks/pre-commit`, for this clone only.
   - **Nothing** → a new `.githooks/pre-commit` in the repository's root, also for a project in a subfolder: `#!/bin/sh`, then the lines. `git config core.hooksPath .githooks` works for this clone and its worktrees. In `AGENTS.md`: *"After cloning, once: `git config core.hooksPath
     .githooks` (the roadmap check at each commit)."*

   In a hook that exists, put them before anything that ends it (`exit`, `exec`).
4. **Make a new hook file executable, on disk and in git:** `chmod +x <the hook>`, then `git add --chmod=+x <the hook>`. On Mac and Linux git skips one that is not.
5. **Line ends:** a hook with Windows line ends fails in some shells. Add to `.gitattributes`, where they are missing: `*.sh text eol=lf`, and for a new hook `.githooks/* text eol=lf`.
6. **`AGENTS.md` has the line that says to rebuild the roadmap with each change** (§3, step 6)? Add it if not: without it `/shutdown` and `/housekeeping` commit the list alone, and the check stops them.
7. **Try the hook, not the script,** once the roadmap is current and committed, with nothing else staged. Add an open item to the tracker, `git add` it, and run `git hook run pre-commit` (git 2.36 or later): it has to **fail** and name
   the stale files. Then take exactly that item out again and `git add` the tracker. It passed → the hook is not in use: look at steps 3 and 4. *NOT RUN* → this PC has no Python 3.11, and every commit here
   passes unchecked: tell the user.

**The roadmap cannot be rebuilt now and the commit must land** (a session record) → `ROADMAP_CHECK=off git commit …` in Git Bash or another POSIX shell (PowerShell: `$env:ROADMAP_CHECK='off'; git commit …; Remove-Item Env:ROADMAP_CHECK`) skips this check for that one commit, and no other hook; never `--no-verify`. Say in the report that the roadmap is stale.

## Report

Say where the roadmap was written, or that it was already current or **not run** and why; the sources read with their counts and the
items per state (the command prints the states, the Markdown's *Sources read* the counts); each warning and what you did about it;
and every question you had to leave open instead of answering.
