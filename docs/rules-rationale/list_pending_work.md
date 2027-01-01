# `list_pending_work` — rationale

Moved verbatim out of the `list_pending_work` rule (both mirrors) at 0.105.0, to keep the instruction files every session loads under Claude Code's total limit. **The rule file and its skill `.claude/skills/list-pending-work/SKILL.md` (full text since 0.196.0) are what govern**; read this for why it exists and how it composes with the rules around it.

## Field notes moved from the rule body

Observed failure this exists to prevent — a report after a merge:

> **Pending:**
> 1. Nothing uncommitted or unpushed — tree clean, `main` in sync with `origin/main`
> 2. No failing tests reported this session
> 3. `docs/TODO.md` §0 — gates 2 and 3, the installer, the deferred connectors

Only 3 was pending. Items 1 and 2 were checks that came back **empty** — the opposite of pending — presented
as numbered entries under the heading **Pending**. Correct form:

## Moved at 0.105.0 tightening

Passages cut from the rule body when it was tightened; verbatim from the pre-tightening text.

**From *An item the source marks as someone else's*:** **The cross-check above does not catch this, which is the whole reason this section exists.** It asks whether
the item is still in the file — and it is. The note is right there, saying exactly what it always said.
**What changed is your paraphrase of it**, and nothing in the file will ever contradict you.

**Same section:** This is the mechanism,
and it is the half worth fixing: a qualifier lost in the **first** paraphrase is inherited by every
restatement after it, and no later step re-reads the note. Each list is generated from the last message
rather than from the tracker, so the loss compounds while every individual step looks careful.

**Same section:** putting it there makes it look like
something still awaiting a decision, when the decision was already made and recorded.

**Same section:** A list of kinds is correct
only until the next kind appears, and it fails silently.

**Same section:** *"Nothing pending"* on its own reads identically whether
you excluded three items on the evidence or never looked.

**From *The usual case*:** **Why this matters more than formatting.** The user directs from this list. A list they must first filter
fakes out of is worse than a shorter true one, and a visible self-contradiction — "pending: nothing" — costs
the credibility of everything else in the message.

**From *The other middle*:** **The ranking is not the problem; the missing denominator is.** Three items chosen out of a hundred is more
useful than a hundred dumped unranked. But three presented without the hundred reads as *"this is what is
left"*, and the reader plans against a backlog that does not exist.

**Same section:** **A denominator you
recalled is worse than none** — it is a fabrication carrying a number, and a number convinces better than
the vague version, which makes it worse.

**From *Exception*:** Here the check ran and every source was genuinely
empty, so there is nothing to direct from and the question is the honest ending.

**Same section:** This is the most dangerous place for a partial look, because
here the missing coverage produces an *all-clear* rather than a short list.

## Added at 0.141.0 — *A quick question is not a full report*

Field report: `docs/assessments/HANDOFF_2026-10-19_templates-quick-question-overread.md` (knowledge-mcp-server,
`developer` 0.135.0). Mid-session the user asked *"anything else for this pc to fix?"*. The agent had already read
the resume pointer and the last session record, which held the complete answer. It went on to read a 1,745-line
tracker section by section, and the user stopped it. The answer it then gave from what it already held was the
same answer. Nothing in the rule limited *every source to its end* or the denominator count to full reports, so
the agent applied them to a status question.

The section must decide two cases:
- **Allow:** a mid-session "anything else to fix?" answered from the resume pointer, which names it as the
  source and offers to scan the tracker.
- **Still forbid:** an end-of-work "nothing pending" after half the tracker was read without saying so. That is a
  full report, so the section does not reach it.

`report_what_you_examined` and `no_fabrication` are unchanged. They require the scope to be **named**, not
exhausted, and a quick answer that names its sources meets both.

## Added at 0.218.0 — a blocked item, and ending the session

Field report: the Knowledge-Documentation project (`librarian` 0.213.4), 2026-12-03, relayed by the coordinator
session. After closing three research requests, the end-of-work report listed the 8 open ones as "not answerable
from here", with labels carried from an earlier list in the same session, and offered *"`/shutdown` if you're done
for the day"*. The user objected. Two minutes of read-only checks then found the AL compiler, docker with
BcContainerHelper, and a sibling repository that may hold the missing source, so both the labels and the offer
were wrong.

`shutdown`'s description already said "never offered unprompted", but an agent reads a skill description when it
chooses a skill, not when it writes a report's next steps. This rule owns the report's contents, so the trigger
sits here, with the procedure in the skill's section *A blocked item, and ending the session*. The section must
decide:
- **Forbid:** open items listed as blocked from an earlier list, plus a `/shutdown` offer.
- **Allow:** one item listed as blocked with its check named, the blocker being what the check showed (*"`docker
  ps` is refused here, checked just now"*), not a cause it did not show (*"needs elevation"*: the
  `answer-before-you-ask` skill's ❌ in *A fix you hand the user*); and `/shutdown` run after the user says
  *"that's it for today"*.
- **Also allow:** a quick status answer listing an item as pending with its blocker marked unverified, which
  keeps that answer's one-lookup limit. Since 0.353.0 it is written as *waits on X, not checked*: the rule had not said that the
  answer must show it (issue #820: two sessions on 2026-12-30 called work waiting without looking).

**Extended at 0.220.0: a blocker handed to the user is re-checked when the session changes.** BE-terna Retail
(`developer/al-bc`, delivered 0.213.4), 2026-12-03, relayed by the coordinator session: the user had asked for a
plugin update at the next pause; the agent read `/check-updates`' "apply in a new session" as the user's step, and
after the user ran `/reload-plugins` every status line for 34 minutes still said the re-delivery waited on a new
session. Nothing was re-checked, and `/deliver-packet`'s own version guard would have said whether this session
could run it. The rule's check now runs since whichever came later, the user's last message or the session's
last change; the skill says to re-check a blocker handed to the user, and `/check-updates` Step 5 says who starts
the re-delivery. The section must decide:
- **Forbid:** the same "waits on your new session" repeated after a reload with no check.
- **Allow:** a check after the reload whose guard stops as stale, with the new session named as the user's step.
- **Still forbid:** starting a re-delivery the user did not ask for (an update alone is not a request), or starting
  one while `/check-updates`' tool block still holds.

**Extended at 0.354.0: with a standing word, the next action is started, not asked.** BE-terna Retail, 2026-12-30: its `AGENTS.md` says that ready work starts
without asking, which `work_while_waiting` allows, while this rule said to recommend the next action as a question. The user decided there that the standing word
wins, and wrote it into that project's file. The rule now says it for every project. The section must decide:
- **Require:** with a standing word, the next ready item that needs no decision is started and the instruction named.
- **Require:** without one, the next action is asked with the question tool.
- **Forbid:** a merge or a push started on the standing word alone, or a tracker listing read as one.

**Extended at 0.356.0: what a waiting item waits for is looked up** (issue #820). The issue asked for a script. Counted on 2026-12-30 in ten to-do lists with 483 open items: two
waited for a pull request by its number, and both had been merged for more than a month. So few cases do not carry a script; one `gh` command does, in
`/housekeeping` (the whole list), `/initialize` (the items it lists) and the skill. Znalica had reported the same fault: a pull request called not merged for over a month after its merge.
The issue also reported a project summed up as *mostly waiting for dates*, where the dates were measurements and its owner had decided that measurements hold back no work. The section must decide:
- **Forbid:** an item listed as waiting for a pull request that the forge shows as merged.
- **Forbid:** a project called waiting because its measurements have dates, while something can be built.
- **Allow:** a measurement listed with its date, below the work that is ready.
