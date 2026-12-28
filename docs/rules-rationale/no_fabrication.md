# `no_fabrication` — rationale

Moved verbatim out of the `no_fabrication` rule (both mirrors) at 0.105.0, to keep the instruction files every session loads under Claude Code's total limit. **The rule file is what governs**; read this for why it exists and how it composes with the rules around it.

## Why this is cardinal

The rule costs nothing when you are working correctly, and prevents a class of error that stays invisible
until someone implements against the fabricated reference. Verifying is always cheaper than the debugging a
wrong reference causes.

## Field notes moved from the rule body

> Field instance, 2026-08-31: *"no known credential ever exists in this database"* — asserted without
> querying it. The database held an account with full admin capability. Three of the next four statements
> were wrong by inheritance, including a recommended command that would have **errored on that machine
> precisely because the account existed**.

> Field instance, 2026-10-21 (0.155.0): a user said four times that a document type is held in a different
> table from the one the agent's trace pointed at. Each time the agent answered with a trace of **one
> procedure**, called what it found *"the only unposted assignment"*, and did not search where the user
> pointed. It then briefed an architect and a design-reviewer with the same premise; both confirmed it, and
> the user was told the fix works. A text search over one field was presented as the whole system, and two
> confirmations of a premise the agent supplied were treated as two checks of it.

 The
    library this rule ships from did precisely that — a documented bump procedure naming **three** paths, run
    against a **four**-manifest gate for **seven consecutive releases**, every one of which passed while the
    fourth manifest sat stale. The rationale was still true; the practice had moved.

**2026-10-27 — a failed lookup read as an unknown fact (0.166.0).** In a delivered project an agent asked for the
database superuser's name ran one command, which exited 11, and led with *"the tool can't look up the name"*.
Fifteen earlier session records used `postgres` — but on the agent's own test servers; the app's server turned
out to use the same name, confirmed only by signing in (corrected 0.168.0). The agent had scoped its claim to the command, so it felt careful; the
headline still told the reader the fact was unavailable — the stop-looking cost of an absence claim, paid by the
user. The rule's example says only what the records showed and that the server was not checked, because an
account is live state (the carve-out below).

**2026-11-22 — an ID marked unverified, then acted on (0.206.7).** In a Business Central project an agent doing a
hand check put `&page=90000` into a URL because the register *table* is 90000; the register list *page* is 90001,
so the URL opened a different page (nothing was changed). The object's source header was one command away, and
the agent had written "unverified" next to the ID before using it. The rule spoke only of claims, and its
carve-out for statements marked as unverified inference read as permission: a label that rightly hedges a sentence
was taken to cover an act. Reported by that project's session; not checked in that repository here.

## Moved at 0.105.0 tightening

Passages cut from the rule body, verbatim:

> Getting a VAT rate wrong costs more than getting a file path wrong.

> A hallucinated reference is harder to debug than admitting uncertainty.

> **Not one of the examples above is an absence claim**, and that is a defect of the examples: **nothing is
> invented in an absence claim, so it does not feel like fabrication.** It is.

> **It is also the direction that costs more.** A false presence claim fails loudly the first time someone uses
> it — the path 404s, the import breaks. A false absence claim tells the reader to **stop looking**, and every
> recommendation built on top of it inherits the error with nothing to trip over.

> **Say what you examined, and the substitution shows itself.** `report_what_you_examined` wants the scope in
> the sentence, and here it does double duty — writing the scope is what exposes an **adjacent** check standing
> in for the real one.

> **Still a false absence claim**, and its own scope clause is what proves it: the scope is a **seeder**, the
> claim is about a **database**. A seeder that writes no credential is entirely compatible with a database
> full of them.

> The substitution survives in your head and dies on the page. Write the scope and you catch it yourself.

> *"we do it this way"* is a claim about the code, and it rots exactly like a row does.

> **This carve-out self-satisfies for anything permanently in context.** `CLAUDE.md`, `AGENTS.md` and every
> always-loaded instruction file are "already read this session" in **every** session, by construction — so
> the documents most likely to carry a stale claim about state are the ones this exemption swallows first.
> Being in context is not evidence, and the date it was written is not today.

## Moved from the rule (0.178.1)

The worked example for *write the scope in the sentence*, cut from the always-on rule to save budget:

- ❌ *"No credential — grepped the seeder in `demo.py`."* The scope is a **seeder**; the claim is about a
  **database**.
- ✅ *"The seeder in `demo.py` writes no credential. I have not queried the database."*

Also cut: the generic how-to bullets (confirm a file path by a file search, a symbol by a code search, an endpoint by
reading its source; "say I haven't verified X"). The rule's first paragraph already requires verifying or marking any
concrete claim.

## Three shapes that do not feel like guessing (0.210.0)

On 2026-11-24 the maintainer reported that analysis in most delivered projects guessed. Six project sessions sent
16 cases from that day (packet 0.207.1, every main session on `claude-opus-5-5`), and each was confirmed in its
session transcript. Compaction created none of them, and the claims from memory were hedged as the rule asks. The
misses were shapes the rule did not name:

- **A partial read, the gap filled.** A ticket's last five history entries printed, then its whole history told;
  a subagent reading the lines beside the one its test asserted on; one tool's limit told as *"I can't"*, with a
  browser tool listed. Six cases.
- **Our own written text taken as today's fact.** A `TODO.md` line kept a decided question *"open for the user"*;
  yesterday's build-script note became *"the client rejected the 72 h"*. Five cases.
- **A claim repeated after a tool result contradicted it.** *"All three checks"* written five seconds after the
  subagent's report named two; *"the same files"* repeated six times after the other pull request's file list.
  Three cases.

A caveat dropped when the text was rewritten (four cases) became what was then the third bullet (*A restatement keeps the source's limits*): it sat first in
`trace-before-you-claim`, whose scope excludes briefs and PR bodies, where most of the cases were. Our own written
text joined the carve-out, beside *"`CLAUDE.md` says…"*. Subagent rows committed unread went to developer
`AGENTS.md`. The sessions' own accounts of their cases were
wrong in 7 of 16, mostly blaming compaction or the subagent. That is why the evidence came from the transcripts.

## A match is a candidate (0.213.3)

A session sorted NAV objects with a pattern and reported 379 personal ID numbers. Its user found the rows wrong; after
the lines were read, 14 remained, and a report's ID point and totals had been wrong from it (the session's own
report, forwarded by another session and not checked here, 2026-12-01). The carve-out *"A search you ran verifies its own result"* stands: a search verifies that the text matched,
not what the text is.

- **The rule's exception, where the match is the claim:** *"`foo` occurs 12 times in `src/`"*, a removed name that
  still occurs, a placeholder left in a file.
- **A tool that decides the property reads the thing itself** (a parser, a compiler, a type checker), so its result is a
  result. A linter's diagnostic is a result about its rule, not yet a defect; a text search's or a secret scanner's hit is
  a match. A checksum over a number only narrows the hits.
- **The line that decides is often another line.** A row that shows eleven digits does not say whether they are a
  personal number or an invoice's.
- **It never asks for a value to be printed.** Where a rule bans that (`security`, *Local conversions*), read the
  surrounding text with the value masked, or report the hits as unread.
- **Reporting hits as hits, at once, is always allowed;** a suspected secret still blocks the commit while unread.
- **Its neighbours:** `report_what_you_examined` asks about a result that looks clean, the other direction;
  the `self-review` skill (*A reviewer's findings*) is about findings someone else returned, and bans the same shortcut there, a
  row set by a script.

## A summary of someone's question (0.229.1)

A Ticket-Analysis session put a support lead's ticket comment to the user for a decision (`TODO_ARCHIVE.md` S2026-12-04-12,
forwarded by the coordinator; the session's own account). Her comment argued that a standard printouts app drops a
standard field, so the client needed a custom workaround that now breaks on upgrade, and asked whether to fix that in
the project's base app. The session reported it as a different question, *should these fields go into our standard
extension so the workaround can go away?*, quoted only her last clause, which made the paraphrase look sourced, and
used the same wording in a question-tool option. The user decided on that version, not hers. Its own account of why:
it read her comment through the frame it had built from the ticket's history, and compressed it to fit a short report.

The restatement bullet already named a brief, a translation, a PR body and a ticket note, not a summary to the user,
so nothing fired. It is this rule's, not `write_for_the_reader` obligation 3's: that obligation decides how much
detail a reply carries; this one decides whether a restatement still says what its source said. The comment or
passage that makes the question is quoted whole even when the report grows, because the user decides on its words;
the thread around it is not, and the paraphrase that helps them read it goes after it. The quote sits above the
question, not in each option: an option is an answer with its cost in one line (`write_for_the_reader` obligation 6),
and the incident's fault was an option worded from the paraphrase. In a file that persists, the author is a role
where `no_personal_data_recorded` substitutes one.

## Moved out of the rule in 0.215.1

These sentences were in the always-loaded rule until 0.215.1. They moved here verbatim to keep the delivered instructions under the 100,000-character budget (`TODO.md` S2026-11-20-7); the rule keeps the trigger and the decision.

Nothing is invented, so it does not feel like fabrication — it is. And it
costs more: a false presence claim fails loudly; a false absence claim tells the reader to **stop looking**.

**Write the scope in the sentence** (`report_what_you_examined`) — it exposes an **adjacent** check standing
in for the real one.

- ❌ *"The tool can't look up the superuser name."*
- ✅ *"This project's earlier session records use `postgres`, but on test servers, not the app's server — so
  they don't settle it; signing in there would. The lookup command failed (exit 11), which is a separate problem."*

## Shortened in 0.323.0

*A failed lookup is not an unknown fact* keeps its first sentence and the pointer; `answer_before_you_ask`, its third trigger, says the rest. The former text: *"A command that errored, a query that returned nothing, a search with
no hits — each is a claim about that tool, not an answer to *"what is X?"*. Never lead with *"it can't be looked up"*: look where else the fact is recorded (`answer_before_you_ask`, its third trigger), and say what you found
and how current it is — or, if nothing held it, what you searched."*
