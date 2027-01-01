# Housekeeping — Steps 5 and 6: triage and archive

Part of the `housekeeping` skill, read only in a triage or archive run, or for what the user picked in 4e, after Step 4 of `steps-check.md` in this folder. The limits in
`SKILL.md` hold for every step. **Before the first edit here, be on a branch that is not the protected one** (its *Branch first*). Then
go back to `steps-check.md` for Steps 7 and 8.

## Step 5 — Triage the lists

**Conditional: full run only when the invocation, or the user's pick in 4e, asked for it (see Modes). Otherwise report the candidate
counts from Step 4 and move on — the remaining steps still run.**

Triage is *re-adjudication*: for each item, decide whether it still is what it says it is. It runs before
archiving because archiving moves what triage closed.

### 5a. Six verdicts

| verdict | what it needs before you may assign it |
|---|---|
| **done — closeable** | **a citation, verified now**: a commit SHA, a file path that exists, a shipped version, a released artifact |
| **stale external-state claim** | re-verification, or a hedge written into the item — anything asserting what a remote carries, what is installed, what is newest |
| **superseded** | the later item that covers it, named |
| **duplicate** | the surviving item, named |
| **unactionable** | say why — a narrative sentence with no concrete artifact behind it is not a task |
| **still open** | nothing; this is the default |

### 5b. Closing is the only destructive direction

**Evidence to close; none needed to keep.** A wrongly-kept item costs a line in a list. A wrongly-closed
item leaves the backlog permanently and silently — nobody re-reads the archive looking for live work, and
the file it lands in usually opens with *"nothing here is actionable"*.

So: **no citation, no close.** *"This looks finished"* is not a citation. If the item's own wording is too
vague to verify — a frequent and legitimate outcome — the verdict is **unactionable**, which asks the user
to rewrite it, not **done**.

### 5c. The stale-external-state row is the one that gets skipped

Items that assert external state — *"the plugin is installed at 0.62.0"*, *"`origin` carries the fix"*,
*"the dependency is on 3.x"* — read as settled fact and rot without any edit to the file. They are **the
most common defect a triage finds**, and one has been observed going stale **13 minutes** after the commit
that wrote it. Either re-verify it now and update the number, or write the hedge into the item
(*"as of <date>"*). Do not leave it bare.

### 5d. Never edit alone

Present the triage as a table — item, verdict, evidence — **and get confirmation before writing anything.**
Then apply only what was confirmed. A verdict the user rejects is dropped, not softened and applied anyway.

Two conventions that survive the confirmation:

- **Search in the existing item's vocabulary before calling something a duplicate.** A near-duplicate
  written in different words is the one this step mis-files.
- **Do not delete superseded reasoning.** Most trackers keep it struck through, because the post-mortem in
  an item is often worth more than the item. Follow the file's existing convention rather than importing
  one.
- **If the tracker publishes counts of its own** — an index table with an open-item column, a summary line,
  a badge — **update them in the same edit**, for both this step and Step 6. `/initialize` Step 3 diffs
  those figures against a live count and reports any gap as staleness: leave them and the next session
  investigates drift **this skill created minutes earlier**. `/shutdown` Step 4b carries the same obligation
  for appends; closing and moving items changes the same numbers in the other direction.

### 5e. Pending notes use the same table

`docs/notes/PENDING_NOTES.md` entries carry a label from the `note` skill's vocabulary — `discuss` ·
`research` · `idea` · `bug` · `reminder` · `pending` — and a date. One note is one `### ` heading with what stands under it. Triage them exactly as above: an entry
whose work has landed is **done — closeable** *with a citation*, and gets removed. **Held notes are listed and
triaged in the report but never edited here**: `/shutdown` moves them into the committed file, and only then can
they be closed.

**Age is a flag, never a verdict.** An entry older than **30 days** is counted in Step 8's `Lists` row —
**not** in the `Triage` row, whose "stale" means the external-state verdict of 5c and nothing else — and is
still triaged on evidence like everything else. Nothing is deleted for being old.

### 5f. The instruction files use the same table — but the destructive direction is reversed

Adjudicate what 4d counted. One row per rule that is loaded unconditionally.

**Confirm each narrowing individually — this step does NOT take 5d's single table, single yes.** That
convention is right for closing tracker items, where the table's rows are independent and a mistake costs a
line. Here every row edits a file that shapes future sessions, and the damage is silent (see below), so a
blanket yes over a dozen rules is exactly the shape that should not be available. Present the table for
discussion, then **take the scopes one at a time.** Everything else in 5d still applies: apply only what was
confirmed, and a verdict the user rejects is dropped, never softened and applied anyway.

| verdict | what it needs before you may assign it |
|---|---|
| **always-loaded, justified** | the rule genuinely governs every file — a conduct rule like `no_fabrication` or `report_what_you_examined` has no narrower scope. Keep `**` |
| **narrowable** | **the file-set it governs, named as concrete globs.** A rule about test conventions is `tests/**`; a rule about migrations is the migrations path |
| **belongs in a skill** | it is a multi-step *procedure*, not a standing constraint — it should load on demand, not every session |
| **keep** | nothing; this is the default |

**Read 5b backwards here, and note that deliberately.** Everywhere else in this skill, *closing* is the
destructive direction. Here it is **narrowing**: a rule wrongly left at `**` costs context and nothing else,
while a rule wrongly narrowed **stops loading in the sessions that needed it and fails silently** — no error,
no missing file, just an agent that no longer knows the rule exists. So: **evidence to narrow, none to
keep.** *"This looks specific"* is not evidence.

> ⚠️ **The mirror pair moves together, and NOTHING WILL TELL YOU IF IT DOES NOT.** Where the project has
> mirrors (delivered only with `copilot_rule_mirrors` on — check `.github/instructions/`), every
> `.claude/rules/<name>.md` (`paths:`) has a twin `.github/instructions/<name>.instructions.md`
> (`applyTo:`) holding the same body. **Narrowing one without the other desynchronises the two tools** —
> the rule keeps firing on Copilot and stops on Claude, or the reverse — and **no check in your project
> catches it.** Do not wait for one: the library's own parity gate (`health_check.py` Check 1) is a
> **maintainer tool that is never delivered**, and it reads the library's `packets/**` sources, not your
> `.claude/rules/`. **So the verification is manual and it is yours:** after editing, re-read the two files
> and confirm the scopes match, then say in the report that you did — naming both paths.

**Never let this step touch `CLAUDE.md`'s `@import` lines.** Removing an import is not a size fix — it
silently unloads whatever it pointed at, which on the delivered shape is the whole of `AGENTS.md`.

### 5g. Importance, and the order of the list (0.336.0)

**Only in a triage run** (`/housekeeping triage`, or asked for in words): an archive run, or *Archive* picked in 4e, leaves it out. After the verdicts of 5d are applied, for each tracker. It gives every open item an importance the user confirmed and puts the most important first.

**The mark is one line of its own, the item's first sub-point.** It never stands in the item's own text, where the roadmap reads titles and IDs:

```markdown
- [ ] **Decide the numbering per premise.** *(T-12. New 2026-12-20.)* ...
  - importance: high · due: 2027-01-18 · blocks: the first customer's installation
```

`due:` (a day, `YYYY-MM-DD`) and `blocks:` (what waits for it, always last) only where they are true and the item or the user says so. An item without a mark takes the
importance that a heading above it names (`## High Priority`), so a list with such headings needs marks only for a date, a blocked piece of work, or an exception.

| importance | when |
|---|---|
| **high** | a date within 30 days · a customer or a legal duty · data or money at risk · other work waits for it |
| **low** | nobody is worse off if it is not done in the next three months |
| **medium** | everything else |

1. **List what needs one,** from the project root. The script needs Python 3.11 or later (the `roadmap` skill says how to find one) and writes nothing without `--write`:

   ```bash
   python .claude/scripts/docgen/generate_docs.py order --tracker <tracker>
   ```

   It names, each with its line: the open items without an importance, the high ones, those whose due date has passed or comes within 30 days, and those said to block other work. From the last
   three, collect the marks that no longer fit: a passed date needs a new one or none, a near date may make the item high, and a mark whose blocked work is done loses `blocks:`.
2. **Read those items,** in parts when there are many, and say how many you read. Do not judge an item by its headline.
3. **Propose, then ask.** Show *high* item by item with the reason in a few words, then *medium* and *low* as groups with every ID and headline. Ask one question per group: take it, or name the
   items to change. Marks to be **changed** are a group of their own, each with the old and the new one. Say in the first question that the list is reordered afterwards. **Nothing is marked or changed without the user's yes to its group;** an answer autopilot gave is none.
4. **Before writing, look for other branches that change this list:** `git for-each-ref --format='%(refname:short)' --no-merged HEAD refs/heads refs/remotes`, then for each
   `git diff --name-only HEAD...<branch> -- "<tracker>"`. Reordering gives such a branch a merge conflict. There are some → name them and ask: go on, or mark only and order later (write the marks by hand).
5. **Write the marks into a file outside the project** (the scratch folder) with the edit or write tool, and run it. First without `--write`, to read what it would do; then with it:

   ```json
   [{"line": 19, "has": "T-12", "importance": "high", "due": "2027-01-18", "blocks": "the first customer's installation"}]
   ```

   ```bash
   python .claude/scripts/docgen/generate_docs.py order --tracker <tracker> --marks <file> --write
   ```

   `line` is the number the script gave and `has` some text of that line, such as its ID. A mark replaces the item's old one whole, so give `due` and `blocks` again where they still hold.
   The order inside each list: high, medium, no mark, low; then the earlier due date; then items that block others; then as before. **No item moves to another section.** Finished items keep their place, a numbered list keeps its order, and so does an item with
   unindented text right after it, or an anchor or comment right above it: the script names it, since that text may belong to it.
6. **It refused** → it changed nothing and says why. Settle that; never move the items by hand instead. **No Python 3.11** → write the marks by hand, leave the order as it is, and say so.

Moving an item to another heading (from `## Low Priority` to `## High Priority`) is an edit of yours, on the user's yes to that item: the whole block, byte for byte.
Then rebuild the pages made from the tracker (`steps-check.md`, Step 7), as after any other edit here.

## Step 6 — Archive what triage closed

**Conditional: full run only when the invocation, or the user's pick in 4e, asked for it (see Modes). Otherwise report the
done-but-unarchived count from Step 4 and move on — Steps 7 and 8 still run.**

### 6a. Destination

**The archive `AGENTS.md` names**, where it names one: several trackers can share it (0.318.0). Several trackers and no archive named, but one that
exists beside them → use that one, and say so. Otherwise
`<TRACKER-STEM>_ARCHIVE.md`, beside the tracker — `TODO.md` → `TODO_ARCHIVE.md`. If it does not exist,
**propose creating it** with a header that states where the items came from, that **nothing in it is
actionable**, and a link back to the tracker. Do not create it silently.

### 6b. Move verbatim. Never summarise, never delete

Completed items are moved **byte-for-byte**, grouped under their original section. The reasoning attached
to a finished item — why it was wrong twice, what the fix cost — is the reason to keep the file rather than
delete the entries, and a summary destroys exactly that.

### 6c. Count both sides, before and after

```
open_before  ==  open_after_in_tracker  +  open_items_moved
```

Both numbers get reported, **for each tracker on its own**: a sum can hide one file's error behind another's. **The failure this catches is a live `- [ ]` nested under a completed parent**,
which rides along invisibly in a block move and lands in a file whose first line says nothing there is
actionable. It has happened; it was caught by the counts disagreeing by one, not by reading.

**Never move a block without counting its open children first.**

### 6d. Repoint the anchors the move breaks

A link to a **file** survives a move. A link to a **`#heading`** does not, and it breaks **silently** —
nothing renders an error. After moving, grep both files (and any doc that links into the tracker) for
anchors pointing at the headings you moved, repoint them, and **report how many you fixed**.

Expect to find some that were **already** stale from an earlier rewording. Fix those in the same pass and
say so — they are evidence that nothing in the project is watching this.

### 6e. "Nothing to archive" is not "the list is healthy"

If few items are complete but Step 4c flagged the size, **say both**. A tracker can grow past the ceiling
purely through prose accreting onto *live* items, in which case an archive sweep is the wrong tool and
would report a clean pass on the file most in trouble. What to do then is the user's decision, and 4e in `steps-check.md`
asks for it: go back there after this step. Do none of 6f unasked.

### 6f. What 4e's question picked (0.318.0)

Only what the user picked there. Each one moves whole blocks, so 6b (byte for byte), 6c (count both sides, per file) and 6d (anchors) hold here too.

**Value review.**
1. Read every open item, in parts when the file is too large for one read, and say how many you read. Do not judge an item by its headline.
2. Sort them into groups that can be decided together, each with its reason: *keep*, *merge into <ID>*, *drop* (nobody asked for it since, no sighting, its cause is
   gone). An item with a date, a customer or a legal duty behind it is never in a *drop* group without that fact in the question.
3. Show the groups with every item's ID and headline, and ask one question per *merge* or *drop* group. A group with no yes stays.
4. A merged item's text goes under the item that stays. A dropped one is ticked with *(dropped <date>, the user's decision: <reason>)* and moved to the archive.
   A merged item keeps its ID in that text and loses its checkbox.
   **Open before = open after + merged + dropped**, nested open boxes counted in each: report all four.

**Split by kind.**
1. Ask for the new file's name and which kind goes there, with your proposal: beside the tracker, such as `docs/TODO_PROCESS.md`.
2. Show the list of items that would move, and get a yes to it. Move them, IDs unchanged. The new file gets a header: what it holds, what the other file holds, that both share
   one ID series, and the archive for both. The first tracker's header gets the same.
3. **Add the line to `AGENTS.md` in the same commit**, or no other skill finds the second file: *"**Trackers, one ID series:** `docs/TODO.md` (product), `docs/TODO_PROCESS.md`
   (how we work); archive `docs/TODO_ARCHIVE.md`. The next ID is one above the highest in all three."*
4. **Find what reads the first tracker by name:** `git grep -n "<its file name>"`. A roadmap's notes (`tracker = [...]` in `docs/roadmap-notes.toml`), a script, a test or a CI file that reads
   only the first now misses the moved items. Update the roadmap's notes and any command in `AGENTS.md`; name each script, test or CI file to the user and change it only on a yes.

**Move history out.**
1. Move what tells the past of an open item (dated progress notes, closed sub-items, struck-out reasoning) to `<TRACKER-STEM>_HISTORY_<date>.md`, beside the tracker, each under its item's ID and headline. The file exists already → append, never overwrite.
   What is left to do, what was decided and still holds, and an open sub-item stay. In doubt, it stays.
2. **One line in the tracker's header, never one per item:** *"**An item's older history:** search the `TODO_HISTORY_*.md` files for its ID, or its headline when it has none"*, with the
   tracker's own stem (`TODO_PROCESS_HISTORY_*.md` for `TODO_PROCESS.md`). Pointers per item cost one
   project 18,549 bytes. Remove the ones an earlier move left, once the text each points to is confirmed to be in a history file under that ID; one that is not stays, and you name it.

Afterwards measure again as 4e does, and report the size before and after. **Still over** → say so with the figure, and ask 4e's question again without the option just done. An older `**Tracker size:**` line goes once
the file is under the ceiling.
