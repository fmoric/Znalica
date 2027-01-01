# Housekeeping — Steps 1 to 4, 7 and 8: check, commit, report

Part of the `housekeeping` skill: its `SKILL.md` sends you here, and its limits hold for every step (the modes, the branch before the
first edit, Git Bash, literal values in each command block). Steps 5 and 6 are in `steps-triage.md`, in this folder.

## Step 1 — Git state (local + remote)

```bash
GIT_TERMINAL_PROMPT=0 git fetch origin   # confirm this SUCCEEDED before trusting anything below; the variable makes
                                         # a missing credential fail instead of waiting at a prompt nobody sees
git status
git log --oneline -5
```

Report:
- Current branch
- Any uncommitted changes (modified, deleted, untracked)
- **Sync state vs. remote (ahead/behind) — or `unknown (fetch failed: <reason>)`.**

**Confirm the fetch succeeded before reporting any sync number.** A failed `git fetch` — offline, expired
auth, no remote — leaves the local refs stale, and `git status` then reports "up to date with origin/main"
off refs nobody refreshed. "In sync" would mean either *genuinely current* or *never checked*, and the two
print the same sentence. If the repo has no remote at all, say "no remote configured", not "in sync".

## Step 2 — Classify uncommitted changes

For each file in `git status`:

| Change type | Action |
|-------------|--------|
| Source/content file — cosmetic/formatting only | Report it; **on the runner's yes**, stage and commit on a `housekeeping-*` branch |
| Source/content file — substantive change | Investigate: accidental edit or intended revision? Ask if unclear. |
| Config or instruction/rule file (agent rules, skills, CI) | Do NOT commit without understanding why it changed |
| Persisted memory / knowledge file | Verify the fact is still correct before committing |
| Deleted file superseded/renamed in a prior commit | Report it; **on the runner's yes**, stage the deletion and commit — the prior commit missed it |
| Untracked file under an agent-worktree directory | Orphaned worktree — see Step 3 |

Never use `git add -A` or `git add .` — add files explicitly. **Nothing in this table commits on a bare run
without that yes:** uncommitted files are usually someone's work in progress, and this skill reports unless asked to
act. Where the git guard is on, a `housekeeping-*` branch is not one of the project's branch types and the guard
asks the user to approve the name; say so before creating it.

## Step 3 — Orphaned agent-worktree cleanup

Agent-isolation runs can leave a dead linked-worktree folder whose `.git` gitfile points at a
deleted admin dir. If such a folder is tracked, it can break `git status` entirely (a gitlink to a
nonexistent gitdir).

```bash
git worktree list
git worktree prune
```

- **Report how many trees `git worktree list` named** — Step 8's `Worktrees` row asks for that count, and
  `clean, 1 listed` is a different claim from `clean`.
- An agent-worktree directory should be git-ignored; any leftover folder there is safe to delete
  after confirming `git worktree list` shows only the main tree.
- If a dead gitlink is already staged/tracked, unstage and remove it, then confirm `git status`
  runs cleanly.

## Step 4 — Resolve the project's to-do lists, then take a census

**Always runs. Read-only, up to the user's answer in 4e.** It produces the numbers Steps 5 and 6 work from, and on a bare run it is the
whole of the list handling.

### 4a. Resolve the lists FROM THE PROJECT

**The same resolution as `/initialize` Step 0, stated here in full: that file need not be opened for it**
(0.190.12; this is the part needed). Anchor to the project root with `git rev-parse --show-toplevel`.

**First: does `AGENTS.md` name the trackers** (`CLAUDE.md` where there is no `AGENTS.md`)? A project may keep several with one ID
series (0.318.0). Any wording that says which files hold its open items counts, such as *"Trackers, one ID series: `docs/TODO.md`
(product), `docs/TODO_PROCESS.md` (how we work); archive `docs/TODO_ARCHIVE.md`"*; a line that only mentions a tracker, such as a
command to run after editing it, does not (`grep -niE 'tracker|backlog|todo|open items' <that file>`). Those are the trackers, **all of them, and
nothing is asked**; one that is not on disk is reported by its path. **Every step below is done for each tracker.**

**Not named, or none of the named ones exists** → probe the ordered candidate list (`TODO.md`, `docs/TODO.md`,
`BACKLOG.md`, `docs/BACKLOG.md`, `ROADMAP.md`): exactly one that exists is the tracker, **two or more → name them
and ask which is authoritative, or whether all of them are, rather than picking** (*all* → propose the `AGENTS.md` line above, so that
no later run asks), **none → say which candidates you probed and that none resolved** (never "nothing
pending").

Either way **refuse any path containing a `plugins/cache` segment**, and never resolve a path against this skill
file's own folder.

**That last backstop matters more here than it does there, because this skill writes.** A tracker resolved
against an installed plugin's snapshot instead of against this project is somebody else's backlog — and
Step 5 would then propose closing their items and Step 6 would move them.

Four kinds of list, all resolved the same way:

| list | path | what it is |
|---|---|---|
| **tracker** | resolved above | the backlog |
| **pending notes** | `docs/notes/PENDING_NOTES.md` | what the `note` skill appends to |
| **held notes** | `<git dir>/pending-notes.md` (`git rev-parse --git-common-dir`) | notes `/note` took on a protected branch, until `/shutdown` commits them (0.190.23) |
| **resume pointer** | `docs/sessions/RESUME.md` | what `/shutdown` leaves for the next session |

**Each absent file is reported by path** — *"no pending-notes file at `docs/notes/PENDING_NOTES.md`"*, not
"no pending notes". The first states what you checked; the second claims an audit you never ran, and is
exactly what gets read past when a project keeps its notes somewhere else.

**No tracker resolved → degrade, do not refuse** (`/initialize`'s branch, and for the same reason). Steps 5
and 6 then have no tracker to work on and say so **naming the candidates probed**; the notes file and the
resume pointer are still censused and still triaged. *"No tracker found among `<candidates>`"* is a
different sentence from *"nothing pending"*, and only the first one is true.

### 4b. Count — do not estimate

**Self-test the pattern before you trust a zero.** One command, and it is the difference between "no open
items" and "my counter is broken":

```bash
printf '  - [ ] x\n' | grep -cE "^[[:space:]]*- \[ \]"    # MUST print 1
```

If that prints `0`, **say the counter is broken instead of reporting a count.** The fixture is indented on
purpose: the common regression is `^- \[ \]`, which silently drops every item nested one level.

```bash
grep -cE "^[[:space:]]*- \[ \]" <tracker>     # open
grep -cE "^[[:space:]]*- \[x\]" <tracker>     # done
wc -c < <tracker>                              # size, in bytes
```

If there are several trackers, or the project keeps a **second tree** of items (per-area or per-theme files beside the tracker), count
those too, give each file's numbers, and **sum the counts**, never the sizes: the ceiling below is per file — `grep -c` over several files prints one `path:count` line each and never a
total.

**Notes are counted by their headings** (0.348.0), one `### ` line each, never by bullets: `grep -c '^### ' docs/notes/PENDING_NOTES.md`, and the same on the held notes.

**How many open items have no importance** (0.336.0): the first line of `python .claude/scripts/docgen/generate_docs.py order --tracker <tracker>`, which writes nothing.
No Python 3.11, or it refuses the list → *not counted*, with the reason. A count here, never a finding by itself: `/housekeeping triage` gives them one (5g).

### 4c. Signals worth reporting even when no sweep was asked for

1. **Done-but-unarchived** — the `- [x]` count. This is the archive candidate count, not a verdict.
2. **Size against the read-in-one-pass ceiling.** Past roughly **256 KB** (262,144 bytes) in one file a session cannot read the tracker
   in one pass, so every future reader works from slices. **Report the number every run, for each tracker, and flag it
   explicitly when it is over** — this failure has no symptom until someone plans against a slice they
   mistook for the whole. **Its state** (0.318.0): *over*, and then 4e asks the user what to do; or *over, decided <date>*, when the
   file's header has a `**Tracker size:**` line and the size is not above the number after *ask again over*: report it, ask nothing. *(This threshold is the authority for the same report in `/shutdown` Step 5, which
   states it at write time on the file it just grew. **Step 5 carries a second copy of the number and its
   consequence on purpose** — a flag without its consequence is unactionable there — so changing the ceiling
   here means changing it there in the same edit. The other copy is in the `shutdown` skill's `references/steps-write.md`, in the folder
   beside this skill's. A project set up for both tools holds each skill twice, under `.claude/skills/` and
   `.github/skills/`, so that is up to four places.)*
3. **A stale resume pointer.** If the newest file in `docs/sessions/` is older than the newest commit, the
   pointer describes a session that is no longer the last one, and `/initialize` will present it as the
   hand-off. Compare two commit times: `git log -1 --format=%ci -- docs/sessions/` (the newest commit that touched a
   session file) against `git log -1 --format=%ci` (the newest commit). A session file that was never committed
   has no time to compare: say so.
4. **A stale system map.** If the project has one (`docs/system-map.md`, or the map `AGENTS.md` names), read
   its built-at commit and count the commits since that touch the sources it maps:
   `git log --oneline <built-at>..HEAD -- <mapped roots> | wc -l` (the roots its header lists; a map that
   lists none is measured against the whole tree, and say so). Non-zero is stale — the map describes
   structure that may have moved. A map with a generator (the project's own first; only without one, `docs/system-map-notes.toml` beside
   `.claude/scripts/docgen/`): run its `--check` instead. Exit 0 with components *changed since their links were read* is reported
   with their number: those links are kept by hand, and nobody has looked at them since. No Python for it, or exit 2, is *not judged*.
   **No `system-map.json` beside the map is stale too**, whatever the count or `--check` says: a generator
   older than the JSON passes its own check without writing one. No map → signal 8. Refresh with `/system-map`.
5. **A changelog behind.** If the project keeps one (`CHANGELOG.md`, or the file `AGENTS.md` names), take its
   `<!-- changelog: through <sha> -->` marker, else the latest version tag, and report **two** counts since
   it: every commit (`git log --no-merges --oneline <start>..HEAD | wc -l`), and those the `/changelog`
   skill would list:
   `git log --no-merges --format=%s <start>..HEAD | grep -cE '^(feat|fix|perf)(\(.*\))?!?:|^[a-z]+(\(.*\))?!:'`.
   **Self-test it first:** the same `grep -cE` on the line `feat: x` must print `1`. Either count non-zero
   is behind. **On a work branch, count to where it left the default branch** (`git merge-base HEAD <remote>/<default>` in place of `HEAD`), as `/changelog` does. **Check
   the marker first:** `git cat-file -e <sha>^{commit}` fails → *not judged: the marker's commit is gone, `/changelog` finds an older one*; the count would print 0. **Never report "current" from the second count alone**: in a history that does not use
   Conventional Commits it is 0 however far behind the file is.
   Release tooling that writes the changelog (`release-please`, `semantic-release`, `changesets`,
   `git-cliff`) answers this itself — report its preview instead. No changelog → signal 8. Refresh with `/changelog`.
6. **A stale roadmap** (0.205.0). If the project has one (`docs/roadmap.md`, or the file `AGENTS.md` names), read the
   commit its header was built at and the sources it lists, and count the commits since that touch them:
   `git log --oneline <built-at>..HEAD -- <its sources> | wc -l`. Non-zero is stale: an item may have moved state
   since. A header that names no sources is measured against the whole tree, and say so. A roadmap with a generator (the
   project's own, or `docs/roadmap-notes.toml` beside `.claude/scripts/docgen/`): run its `--check` instead, which answers exactly; a
   check that could not read a source, or no Python for it, is *not judged*, never current. Where that script writes the roadmap, no commit hook or CI step checks it, and `AGENTS.md` has no line against one, say so in one line: `/roadmap` offers it (0.337.0). No roadmap → signal 8. Refresh with `/roadmap`.
7. **The facts list** (0.242.0), where `docs/facts/` exists: the characters in `MUST_KNOW.md` against its 3 000, the *current* entries
   whose *checked* date is over 90 days old, and those whose source is a file that is gone. Count and name them; whether
   a fact still holds is for whoever checks it. No `docs/facts/` is a fact to report. Format: the `answer-before-you-ask`
   skill, *The facts list*.
8. **A missing standard document** (0.247.0). Every project with this packet keeps four: a **system map**, a **changelog**, a
   **roadmap** and a **`README.md` in the repository root**. One that is not there is a **finding**, not a neutral fact: *"missing:
   roadmap, README"*. Look where its skill looks before you call it missing: step 1 of `/system-map`, `/changelog` and
   `/roadmap` (the path `AGENTS.md` names, the usual names, a generator), and for the README `git ls-files | grep -iE '^readme(\.[a-z]+)?$'`,
   then the root folder, for one not committed yet. A README that only holds its title, or a platform's template text, counts as missing.
   **Not a finding: a document the team decided against**, where `AGENTS.md` says so in a line such as *"No roadmap here: <why>"*. Report
   it as *not kept, by decision*. A release tool that writes the changelog is one. Create with `/system-map`, `/changelog` or
   `/roadmap`; a README as `/shutdown full` Step 7 item 1 says. Never create one on this run without a yes.
9. **An item that waits for something already done** (0.356.0). An open item may say that it waits for an issue or a pull request, or that one is
   not merged or still open, long after that changed. Find the lines, for each tracker:

   ```bash
   grep -nE '#[0-9]+|![0-9]+|/(issues|pull|pullrequest)/[0-9]+' <tracker> | grep -iE 'wait|block|depend|until|once|unmerged|not (yet )?(merged|closed|released)|still open|draft|(after|when) .*(merge|close|release|land)'
   ```

   Read each hit in its item. Skip one that waits for nothing, one in a ticked item, and a label from a plan (*PR 4*, *PR 16b*): only `#<n>` or a link is a
   number to look up. The others: `gh issue view <n> --json state,stateReason,closedAt,url` answers for a pull request too, with `-R <owner/repo>` where the item means another
   repository. **Done** is `MERGED`, or `CLOSED` with `COMPLETED`. `CLOSED` with `/pull/` in the url was closed without a merge, and `NOT_PLANNED` was not
   done: say that instead. On Azure DevOps a pull request is `!<n>` or a `/pullrequest/` link: the `show`
   command in the `pr-merge-approval` skill's `references/azure-devops.md` gives its status, without a date; there `#<n>` is a work item, *not checked*. **Report each item whose text disagrees**, with its line, the state and the date, and change none
   without a yes: that the number is done does not say the item is, or that nothing else holds it. No tool, not signed in, or
   no such number → *not checked: <why>*, never *still open*. The search reads single lines, so an item in other words is missed: say *"N lines matched"*, never *"nothing waits"*.

**A census is not a sweep, and must not read like one.** *"12 items carry `- [x]`"* is a count;
*"12 items are closeable"* is an adjudication you did not perform. On a bare run, say which one you did:

> *"Census only — no item was adjudicated and nothing was edited. Run `/housekeeping triage` for that."*

### 4d. The instruction files — per-file limit AND always-loaded total

**Always runs. Read-only.** The lists above are what the project *plans* from; these are what every session
in it *starts* with. Different blast radius, not a bigger one — a bad tracker misdirects the work, a bad
instruction set misdirects every session before the work begins. Nothing else in this skill looks at them.

Resolve them from the project exactly as 4a does — anchor with `git rev-parse --show-toplevel`, **report
each absent file by path** (*"no file at `.github/copilot-instructions.md`"*, never "none"), and **refuse any
path containing a `plugins/cache` segment**.

| tool | files — each one is counted separately |
|---|---|
| **Claude** | `CLAUDE.md` · `.claude/CLAUDE.md` · `CLAUDE.local.md` · `.claude/rules/**/*.md` (**recursive**) · every file `@import`ed from those, to a depth of 4 |
| **Copilot** | `AGENTS.md` · `.github/copilot-instructions.md` · `.github/instructions/**/*.instructions.md` · `.claude/rules/**/*.md` (CLI ≥ 1.0.89 — a rule in both folders counts twice) · a root `CLAUDE.md` and every file it `@import`s (CLI ≥ 1.0.66 — an imported `AGENTS.md` counts twice) · `.claude/CLAUDE.md` and its imports **only when `copilot instruction list` shows it** (1.0.99-2 to 1.0.114 did not read it; 1.0.115 does, and its imported `AGENTS.md` counts twice) |

**An `@import` is not a way to hide size, and this is the part that surprises people.** Claude Code loads
each imported file as its **own** memory file under its own name, so a thin `CLAUDE.md` that imports a huge
`AGENTS.md` produces a warning naming **`AGENTS.md`** — the importer looks innocent. Count the files, never
the bundle.

#### Two numbers, because they answer different questions

**1 — Per file, against the platform's limit.** Claude Code warns per memory file:
`<path> is over the <N>-char limit (<M> chars)`.

> **Flag at 40 000 characters.** The limit is **computed per session, not fixed** — roughly 5% of the
> session's context window converted to characters, with a floor of 40 000. A 1M-context session gets about
> **150 000**; an ordinary 200k-context session gets the **40 000 floor**. Flagging at the number you
> personally saw is the trap: **a file that passes on a 1M session warns for everyone else.**

State the formula once in the report, not on every row.

**2 — The always-loaded total, against the platform's TOTAL limit.** Since Claude Code 2.1.281 the platform
warns on this too: `<N> instruction files add up to <X> chars, over the <Y>-char total limit`.

> **Flag at 120 000 characters.** The total limit is `max(120 000, per-file limit)` — **120 000** on a 200k
> session, ~150 000 on a 1M one — so the same floor argument applies. Files already over the per-file limit
> are left out of the platform's sum; report them under number 1 instead of counting them twice.
> **The platform's sum also includes the user's own `~/.claude/CLAUDE.md` and rules**, which this project
> cannot see. Report the project's figure and say that it excludes those.

*For most projects this is the finding.* Per-file limits can all pass while the set costs an enormous share
of every session's context. Three cases, and **the first is the one that gets missed**:

| the rule's frontmatter | when it loads | counts toward the total? |
|---|---|---|
| **no `paths:` key at all** | **unconditionally, at launch** — this is the strictest case | **yes** |
| `paths:` is `**` | whenever a file is read, i.e. in practice always | **yes** |
| `paths:` is a real glob | as soon as the session reads a matching file | **yes, once loaded** — count it, and say how many are scoped |

**A rule with no `paths:` key is the genuinely always-loaded one**, and a criterion written only around `**`
drops it silently — the low-number failure this step is most prone to. Rules delivered by the packet library all
carry `paths:`, but hand-written rules in a project routinely omit the key.

**Copilot has no known limit, which is not the same as no limit.** Report the sizes and say so in those
words — *"no Copilot instruction-file limit is documented, and I have not measured one"*. A sweep of the
Copilot CLI changelog found none; that is absence of evidence, and *"no limit"* would be a claim nobody has
checked.

#### Count CHARACTERS, not bytes — and prove it with a non-ASCII fixture

**The limit is measured in characters; `wc -c` returns bytes, and on prose they are not the same number.**
*(4c's tracker size is deliberately in **bytes** — that ceiling is about how much a session can read in one
pass, not a character limit. The two figures measure different things and should not be made to match.)*
Every non-ASCII character — an em dash, a curly quote, an accent, and every CJK or emoji character — is 2–4
bytes. Byte-counting therefore **over-reports**, and it over-reports worst exactly where the file is most
likely to be near a limit: a CJK-heavy rule set can read **~3× its real character count**, flagging a
39 000-char file as over the 40 000 floor when the platform would never have warned.

**The self-test must contain a non-ASCII character, or it cannot detect the failure it exists for:**

```bash
printf 'a—b' | wc -m        # MUST print 3. If it prints 5, you are counting BYTES
```

**5 is the likely answer, not a hypothetical one** — `wc -m` decodes only under a UTF-8 locale, so with
`LC_ALL` unset it silently counts bytes and the ASCII fixture `printf 'abc' | wc -c` passes either way.
If the fixture prints 5, either set a UTF-8 locale (`LC_ALL=C.UTF-8 wc -m`) or count with something that
decodes — e.g. `python -c "import sys; print(len(open(sys.argv[1],'rb').read().decode('utf-8','replace')))" <file>`
(from bytes: Python's text mode counts each CRLF as one character, and the platform counts two). **If you cannot get a
character-accurate count, report the numbers as bytes and say so in the row** — a byte count labelled
"chars" is a fabrication carrying a number, and an over-report sends someone editing a healthy file.

**The finder is the one a fixture cannot cover, and it is the likelier failure.** A recursive glob that
misses `.claude/rules/` **subdirectories** prints exactly like a project that has no rules. So: **if
`.claude/rules/` exists and your listing returned zero files under it, say the finder is broken rather than
reporting `0`** — and when you do list files, confirm the listing reaches a nested one before trusting a
small total. A low number is this step's failure mode; a high one is self-announcing.

#### Remedies — name them, do not perform them

**For the total, in the order to try:** **move rationale out** — a rule's *Why*, *Source* and
neighbouring-rules sections go to a plain doc nothing auto-loads (`docs/rules-rationale/<rule>.md`, the shape
the packet library's own rules use since 0.105.0), with one line naming that folder in the instruction file every session loads (`AGENTS.md`, or `CLAUDE.md` where
there is none) · **move a multi-step procedure into a
skill**, which loads on demand · **move history out of `CLAUDE.md`** into session records or `docs/` ·
**`/doctor`**, which proposes trims for a checked-in `CLAUDE.md` (Claude Code v2.1.206+).

**Narrowing a rule's `paths:` (Step 5f) is NOT a remedy for the total.** A scoped rule loads the moment the
session reads a matching file and counts from then on, so a rule scoped to source code costs the same in any
session that touches code. 5f is for a rule that genuinely governs only some files — a correctness question,
not a size one — and it helps size only in sessions that never open those files.

### 4e. A tracker that is *over*: measure, then one question (0.318.0)

**Runs in every mode, only for a tracker 4c called *over*.** Nothing to ask otherwise. Reported at every run and never decided is what
happened before: one project's tracker stayed over the ceiling for weeks. **In a triage or archive run do this after Step 6**, on the file as it is then.

**Measure where the bytes are.** This lists every top-level item with its bytes, state and line, and sums them:

```bash
t="<tracker>"; f=$(mktemp); wc -c < "$t"
LC_ALL=C awk -v BINMODE=3 'function out(){ if (n) printf "%d\t%s\t%d\t%s\n", n, k, s, h; n = 0 }
  function to(kind){ out(); k = kind; s = NR; h = substr($0, 1, 110) }
  BEGIN { k = "other"; blank = 1 }
  /^- \[ \]/ { to("open") } /^- \[x\]/ { to("done") }
  /^#/ || (blank && /^[^ \t\r]/ && !/^- \[[ x]\]/) { if (k != "other") to("other") }
  { n += length($0) + 1; blank = /^[ \t\r]*$/ } END { out() }' "$t" > "$f"
awk -F'\t' '{ b[$2] += $1; c[$2]++; all += $1 } END { for (k in b) print k, c[k], b[k]; print "sum", all }' "$f"
grep -E '[Hh]istory.* moved' "$t" | wc -lc     # lines and bytes that look like pointers left by earlier history moves: read a few
echo "list: $f"; awk -F'\t' '$2 == "open"' "$f" | sort -rn | head -15
```

**`sum` must equal the first number** (or be one more, when the file does not end in a newline). It does not → the measurement is wrong: say so and give no figures from it.
**`open` 0 or few, while `other` holds most of the bytes and 4b counted open items** → this tracker keeps its items under plain bullets or in another shape, which the list does not see: say that, and give only the file's size.
Then, from the list: which open items are about **the product** and which about **how the team works** (tests, tools, CI, agent setup),
with the bytes of each; and, in the largest open items, how much is **dated history** rather than what is left to do. Those two are your reading
of the headlines and of the items you opened: **call them estimates, and say how many items you read.**

**Was it answered already on a branch that has not landed?** `git grep -hF '**Tracker size:**' $(git for-each-ref --format='%(refname)' refs/heads refs/remotes) -- "<tracker>" | sort -u`.
A line whose *ask again over* is above the size now → do not ask; name the branch (the same command without `-h`) and say that the answer holds everywhere once it is merged.

**Ask once per tracker, with the question tool.** Say the size, the ceiling and the open count in the question. At most these four, each with the bytes it
frees and its cost. Leave out one that would free nothing:

- **Value review:** you propose *keep*, *merge* or *drop* in groups, and the user decides per group. The only one that takes away items nobody will do; the
  others move bytes. What it frees is not known before it is done: say that. Cost: the user's time for each group.
- **Split by kind:** a second tracker for one kind, one ID series. Frees that kind's bytes here. Nothing is dropped. Left out where `AGENTS.md` names several already.
- **Move history out**, into a dated file beside the tracker. Frees the history and pointer bytes. **When archiving the done items alone would bring
  the file under the ceiling, offer that in its place**: it is `/housekeeping archive`.
- **Not now:** asked again when the file is 10 % larger.

Recommend one that brings the file under the ceiling by your figures; when several do, or none does by itself, the value review, since what was only moved grows back.

**Then do what was picked.** *Value review*, *split* and *history*: branch first (`SKILL.md`), then `steps-triage.md` 6f. *Archive*: that file's Steps 5 and 6, as in an
archive run. *Not now*: branch first, put this line in that tracker's header, in place of an older one, and commit it in Step 7:

> **Tracker size:** 281656 bytes on 2026-12-27, the user: not now; ask again over 309821 bytes.

The last number is the size plus 10 %. Tell the user which branch holds the line: other checkouts see it only once that branch is merged. **No answer from the user** (no question tool and no reply, or an answer autopilot gave) is not *not now*: write nothing, and
say in the report that the question is open.

## Steps 5 and 6 — only in a triage or archive run, or for a pick in 4e

- **Default mode (no mode word, and no such request in plain words):** do not open `steps-triage.md`. Report the candidate counts from Step 4 (for 6, the done-but-unarchived count),
  then go on with Step 7.
- **Triage:** read `steps-triage.md`, in this folder, and do Step 5. For Step 6, report the done-but-unarchived count only. Then 4e, when a tracker is over.
- **Archive:** read the same file and do Steps 5 and 6. Then 4e, when a tracker is still over; one that is now under the ceiling loses an old `**Tracker size:**` line.
- **A pick in 4e:** the part of that file 4e names, in any mode.

## Step 7 — Commit (only if changes were made)

1. Verify the current branch is NOT the protected/primary branch. On a work branch of this session, commit there: a small fix rides with
   the work (0.322.0; `pr-merge-approval`, *List changes ride with the work*). On the protected branch, create
   `housekeeping-YYYY-MM-DD` first (per the `branch_before_edit` rule). **In a triage or archive run, or after a pick in 4e, this
   was already done before the first edit** — re-confirm rather than re-create.
2. **Step 4e, 5 or 6 changed the tracker, and `AGENTS.md` names a command to run after such a change** (a roadmap built from
   `TODO.md`) → run it now, the form that writes, not its `--check`, and stage the files `AGENTS.md` says it writes with the tracker
   (0.288.3). No such command → nothing to do.
   - **Do not run, only report the page as stale:** a command whose files `AGENTS.md` does not name, one that pushes, publishes or
     reaches another system, or one whose files hold uncommitted work this run did not make.
   - **Note `git status --short` before and after:** only what differs is the command's. The tracker itself may change, when the
     command gives items their IDs: read that diff.
   - **It failed, or changed any other file `AGENTS.md` does not name** → commit without the pages (where a roadmap check stops that commit: `ROADMAP_CHECK=off git commit …` in a POSIX shell, 0.337.0; PowerShell: the `roadmap` skill, §8), leave what it wrote as it is,
     and say so in Step 8's `Pages` row, with every file it left modified.
3. Stage only the files identified above (explicitly, never `git add .`).
4. Commit with: `docs: housekeeping — [one-line summary of what was fixed]`
5. **Do not push and do not open a PR unless the user asks** — per `discussion_first`'s outward-facing
   trigger, which covers anything that leaves the machine. *(Not `pr_merge_approval`: that rule gates work
   landing **onto** the protected branch and explicitly declines pushing a feature branch. It hands this
   case to `discussion_first` by name.)* Report the local commit and stop.

## Step 8 — Report

```
## Housekeeping Report

**Mode**        : [census only / triage / archive] — from the user's message: [the words after the skill's name, or none]
**Git state**   : [clean / N files fixed] — branch [name], [ahead/behind origin / sync unknown — fetch failed: reason]
**Uncommitted** : [N files reviewed, all clean / list classified changes + action taken]
**Worktrees**   : [clean, N listed / pruned N / removed orphan folder / worktree check failed]
**Lists**       : tracker [path, how resolved: named in AGENTS.md / probed / none — candidates probed: ...] — [N open, N done, N bytes, under / over / over, decided <date>; the same for each further tracker, then the open and done sums]; notes [N entries, N over 30 days / no file at <path>]; resume pointer [current / stale: last record <date> vs last commit <date> / no file at <path>]; system map [current / stale: built at <commit>, N source commits since / missing / not kept, by decision]; changelog [current / behind: N listable commits since <marker or tag> / owned by <tool> / missing / not kept, by decision]; roadmap [current / stale: N commits since / missing / not kept, by decision]; root README [present / missing / title or template only]; waiting items [N lines matched, N numbers looked up, N out of date: <line, number, state, date> / N not checked: why]
**Memory**      : claude [N files read; always-loaded total N chars vs the 120 000-char total floor (excludes ~/.claude); largest <path> N chars vs the 40 000-char floor / no file at <path>]; copilot [N files, N chars — no limit documented or measured]
**Triage**      : [not run — census only, N closeable candidates / N items adjudicated: N closed, N stale claims, N superseded, N duplicate, N unactionable — each with its evidence]
**Importance**  : [N open items without one / not counted: why / triage: N marked on the user's yes, N changed place / marks written, order left: why]
**Scoping**     : [not run — census only, N rules loaded unconditionally / N adjudicated: N narrowed, N justified, N moved to a skill — mirror twins updated in the same change]
**Archive**     : [not run — N done items unarchived / N items moved to <path>, open count N → N (+N moved = N), N anchors repointed]
**Tracker size**: [no tracker over / decided <date>, asked again over N bytes / asked: <the answer>, N → N bytes, on branch <name>, holds elsewhere once merged / asked, no answer yet] — [open N bytes, done N, other N, sum = file size]
**Pages**       : [none built from the tracker / tracker not changed / rebuilt: <files> / stale: <page>, <command>, <why>; left modified: <files>]
**Review**      : [re-read the finished edits whole — what that pass found, or "no edits made"]
**Committed**   : [nothing / commit SHA + message] (not pushed — awaiting user)
**Next**        : [the next action, recommended, asked with the question tool — or the one command the user runs (`write_for_the_reader` 5)]
```

**Every row states what was examined, not only what was found.** A bare `clean` or `none` reads the same
whether the step ran or not — say `no pending-notes file at <path>` rather than `none`, and `clean, 1 listed`
rather than `clean`. If a step could not run, say so in its row instead of leaving it blank or optimistic.

**The counting rows carry their self-test.** A count reported without the Step 4b fixture having returned
`1` — or, for the `Memory` row, without 4d's — is a number of unknown provenance; say the fixture passed, or
say you are reporting no count. **The `Memory` row's own failure mode is a small number, not a big one:** a
finder that reached no rules and one that found none print the same total.

**The `Review` row is not optional when anything was written.** Steps 4e, 5, 5f and 6 edit the project's memory of
its own work. Re-read the **finished files whole — not the diff** (per the `self_review` rule): a moved
block that now contradicts a paragraph above it is invisible in a diff and obvious in the file, because
what it contradicts did not change.
