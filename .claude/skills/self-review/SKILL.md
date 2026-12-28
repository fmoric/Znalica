---
name: self-review
description: Use before reporting as complete any work that wrote or changed a file, and before writing file content through a shell command or script. How to review code, instructions and other files, why re-reading the diff is not a review, how to report what the review covered, and how to track a reviewer's findings to an outcome, and how to check a scripted edit against HEAD.
---

# Review Your Own Work Before You Report It Done

*The always-on `self_review` rule carries the trigger and the decision. This is its full text, moved here verbatim in 0.139.0 so it loads only when needed. "A reviewer's findings" is from 0.213.2.*

## Rule

Before you report a unit of work as complete — **any work that wrote or changed a file** — review it.

**Whether a review is needed is your decision, not the user's.** Do not ask *"Should I review this?"*, *"Want
me to double-check the changes?"* or *"Let me know if you'd like me to verify it."* — like the *"what's
next?"* that `list_pending_work` bans, it hands the user a decision you already have the information to make.

## When this fires

**Trigger: you are about to report a unit of work as complete, and that work wrote or changed a file** — it
turns on *what you produced*, not on its size:

- **Fires** — you wrote or changed a file: code, a rule, a spec, a config, a document, a prompt, an agent
  definition. **A one-line change that changes what the file means fires this**, however short it was.
- **Does not fire** — you produced no file: a factual answer, a summary of what you read, a search result, a
  review you performed for someone else, a recommendation the user has not acted on.
- **Does not fire** — a change with no semantic content: a typo, whitespace, a reflowed paragraph.

**Narrower than `task_assessment`'s carve-out**, which skips *"a single-line change"*: what exempts a change
here is that it carries no meaning — not that it is small.

**Fire it before you report, not after** — once the message is sent, a review produces a correction rather
than a check.

## What "review" means — sized to what you produced

The trigger is broad; **the act scales to the artifact.** Three sizes:

### 1. Code — hand it to the reviewer

If this project has a reviewer agent, delegate to it. If it has a review skill, run that. If it has neither,
apply the dimensions yourself: correctness, security, error handling, tests, and fit with the surrounding
code. **Where your project defines that standard, read it there rather than working from this list.**

**Delegating is not handing over.** A reviewer agent is usually read-only, often with **no shell** — it cannot
fetch the diff, the file list, or the branch. **Give it what it needs in the task itself**, and check its
verdict says what it covered: a report that names no scope cannot be told apart from a review that received
nothing.

**Ready or done needs a run that reaches the changed code after the last change** *(0.256.0)*. A review, tests that
stop short of the changed part, and runs that failed on purpose do not count. Before you call the work ready, done
or ready to send, run it once through the path you changed, end to end, on test, sandbox or demo data (one successful
send to a demo endpoint, one import of test data), and list in the report which scenarios ran after the last change. A
run that leaves this machine needs the user's yes first (`discussion_first`), and a production system stays read-only
(`production_is_read_only`). Where you cannot or may not, say so in the same sentence: *"ready except the send: no successful send ran after F14"*. On 2026-12-15 a session called a handover mail
ready after a change to every integrator call, tested only with failing calls and 130 tests that never reached the
sending component; the user caught it by asking whether everything was tested (TODO_ARCHIVE.md S2026-12-15-4).

**Open the project's own gate rules before the word "ready"** *(0.260.0)*: the rules that say what a pull request, a
release or a hand-over needs (a full suite after the last change to the code, a file hash, an import check). Check each
item they name, or name it as a gap in the same sentence. Later that morning the same project called a hand-over mail ready
after the sends passed, though its project's release rule required a full suite run after the last change to the code;
the last full run predated it (TODO_ARCHIVE.md S2026-12-15-12).

### 2. Text that instructs someone else — re-read the FINISHED ARTIFACT, whole

A rule, a skill step, a spec, an agent definition, a prompt, a README section — any document that tells a
reader what to do. **Open the finished file and read it end to end.** Then use it: take one case it must allow
and one it must forbid, and check that the text *as it now stands* gives the right answer to both. No code
reviewer covers this branch.

### 3. Everything else — re-read the changed file end to end

Config, data, a one-file edit.

## File content written by a shell command *(0.228.2)*

**Write file content with the edit or write tool, never as text typed into a shell command** — a heredoc, `echo`,
`printf`, or an inline script that writes a file (`python - <<'EOF'`, `python -c "…"`). This holds on every platform;
the cause measured here is one example of it. A command's own output sent to a file (a generated file, a log,
`git diff > x.patch`) is not typed text, and an inline script that only reads is not this either.

**This rule wins over the tool's own text** (0.314.0). In auto mode, Claude Code's instructions say that heredocs and short
scripts are fine for small file changes and leave the choice to you. Here that choice is made: the edit or write tool, or
a script file you write with it and then run. On 2026-12-27 one project's shell-write guard refused five such
commands in a single session; each cost a repeated call.

**What was measured** (Windows, Claude Code 2.1.339, Git for Windows): the MSYS runtime behind Git Bash and its tools
(`bash`, `sed`, `grep`, `awk`, `printf`) halves each doubled backslash in a quoted argument of its command line,
whichever shell starts it. The Bash tool passes its whole command that way, so `printf '%s' 'a\\b'` prints `a\b`, a
quoted heredoc included; three backslashes become two, and a single one (`\n`) is kept. The same line in a script
file keeps both, and so do PowerShell itself and native programs (`python`, `git`) called from it. A string literal
then reads the survivor as an escape: an edit script meant to write `\\agent_runs` wrote a bell character into
`CHANGELOG.md`, `\\run_register` wrote a lone carriage return into a guard test, and a forwarded report describes a
`\\n` that became a line break. A plain heredoc of a Windows path or a regex just loses a backslash, with no control
character to show for it. PowerShell has its own version: in a double-quoted string or here-string `` `a `` and
`` `r `` are control characters and `$` expands.

**A longer edit goes in a script file** you write with the write tool and then run (`python <file>`): the shell
passes it only the file's path.

Where the shell-write guard is delivered (`.claude/scripts/SHELL-WRITE-GUARD.md`), Claude Code
refuses such a command before it runs.

**After any scripted edit, whatever its size, compare the changed files with `HEAD`.** Run this from the repository
root (it holds no doubled backslash, so any shell carries it intact; it reads tracked changes and new untracked
files):

```
python -c "
import sys, re, subprocess as s
P = re.compile(rb'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]|\r(?!\n)')
B = bytes([92])
git = lambda *a: s.run(['git', *a], capture_output=True).stdout
names = (git('diff', '--name-only', '--diff-filter=d', 'HEAD') + git('ls-files', '--others', '--exclude-standard')).decode().splitlines()
bad = 0
for f in names:
    new = open(f, 'rb').read()
    if b'\0' in new[:8000]:
        print(f, 'binary or UTF-16, not scanned'); continue
    old = git('show', 'HEAD:' + f)
    a, b = len(P.findall(old)), len(P.findall(new))
    print(f, 'backslashes', old.count(B), '->', new.count(B), '| control', a, '->', b)
    bad |= b > a
sys.exit(bad)
"
```

It prints each file's backslash count and its count of control characters (other than tab, LF and CRLF, with a lone
CR counted), before and after, skips binary and UTF-16 files, and exits 1 when a file gained a control character.
**A gained control character is a defect unless the edit meant to add one; a backslash count that differs from what
the edit meant to write is one too.** A control character the file already had (a form feed, colour codes in a log,
a deliberate lone CR) does not count against you.

## Re-reading the diff is not a review

**The defect is usually in how the change sits against the text around it** — a new paragraph that contradicts
an older one, an added branch that duplicates an existing one, a bolded lead that overrides the operative test
below it. None of that appears in a diff, because the thing it conflicts with did not change.

## What a review brief hands over *(0.261.0)*

A reviewer checks the text against its **primary sources** — the files, the pages, the commands' output — never against
the writer's notes about them: a note that says *"verified"* passes the same check whether it was or not. Hand over the
text and the sources. A claim the reviewer needs (a run passed, a test was proven, a finding was applied) goes over as a
claim with the evidence it rests on (the log's path, the commit), for the reviewer to weigh, never as evidence itself;
the working notes stay out. A *"not checked"* or *"not found"* in the text is a claim the reviewer searches for itself
(S2026-12-09-1).

## Say what the review covered

Report the review in one line, with its scope in the sentence (`report_what_you_examined`):

> *"Re-read the rule end to end, not just the diff: the new lead sentence protected any root file, which
> contradicts the test three sentences below it. Fixed."*

> *"Reviewed — reviewer agent over the 4 changed files; two suggestions (1 applied, 1 declined:
> it needs a decision you made), no correctness findings."*

**"Reviewed, looks good" is not available to you** — it reads identically whether you re-read the file or
skipped it.

**A defect in the work that this review catches is the system working** — fix it and say so. It is not a
`violation_response` trigger unless what you caught is a broken rule.

## A reviewer's findings

**When a reviewer (an agent, a person, another session) returns findings, they are a list before they are edits.** No
verdict, or no scope named, is a review that has not run (`tool_retry`), not zero findings.

1. **Before the first edit, write every finding down**, minor ones included, one row each, one numbering over all
   reviewers: number, from whom, what, outcome *open*. More than about five rows in all → a file in a scratch or
   git-ignored folder, its path named in the conversation, so a compaction cannot lose it; fewer → a numbered list in
   the conversation. `no_personal_data_recorded` applies to it.
2. **Each row ends as one of:**
   - *applied*, with the place;
   - *declined*, with the reason; with none, it is *open*. A finding from the user is declined only by the user;
   - *pre-existing*, when the reviewer marked it so or you checked that it predates the change, named to the user;
   - *open*. A fix that would widen your scope or reverse a decision stays *open* until the user chooses.
3. **A row becomes *applied* one at a time, from the finished text you opened after the edit**, with the line or the
   quoted words: never from memory, never set by a script or a mapping, and never in the same tool call as the edit.
   Where the finding says something does not work, follow the case it names through the new text: the sentence being
   there is not the sentence working. A fix to a brief or a claims file is checked the same way.
4. ***Applied*, *addressed* or *done* is said of findings only with the list's counts, and they add up to the number
   received:** *"14 findings: 13 applied, 1 declined (F3: the user decided otherwise)"*. A count of your own edits or of
   matched replacements is not a count of findings.
5. **An open row is named wherever the work is called finished, or offered for review or sending.** A next reviewer gets
   the list and tests each *applied* row; the others are given so they are not raised as new.
6. **A subagent sent findings keeps the sender's numbers and returns every row it was sent, with the outcome, in its
   report** (no list file of its own). One that received them from a reviewer itself returns the whole list and its
   counts. The sender keeps the full list and sets its rows from that report, checks that the rows sent plus the rows
   kept back equal the number received, and opens the cited place of each *applied* row no second review will test.

## What you may still ask about

Not *whether* to review — that is settled. Ask when the review **finds something whose fix would widen the
scope you were given**: a defect in code you were not asked to touch, or a fix that reverses a decision the
user already made. Name the finding, name what fixing it would cost, and let them choose.

*Rationale and neighbouring rules: `docs/rules-rationale/self_review.md`.*
