---
paths:
  - "**"
---

# No Fabrication

## Rule

Do not claim that a file path, function or symbol name, endpoint, config key, package, or **a record in a
live system** exists — **or that it does not** — without first verifying it, in the current project or in a
source you can cite. A record in production is not yours to go and check
(`production_is_read_only`): say it is unverified.

These are examples, not the list — the rule covers **any** unchecked concrete claim, including a statute or
article number, a tax rate, a filing deadline, a standard's clause, a client's stated figure. Confirm it
against the source, or mark it unverified.

**An identifier you act on is read from its own definition first** — an object or record ID, a path or a name
you put into a URL, a command, or a step for the user. Marking it unverified covers a sentence, never an act.

## An absence is a claim too — and it is the more dangerous direction

*"There is no X."* · *"Nothing in this database has Y."* · *"That never gets written."* These need the same
check as *"X is at `src/foo.py`"*.

**Write the scope in the sentence** (`report_what_you_examined`).

**A failed lookup is not an unknown fact.** An error, an empty result or no hits says something about that tool,
not about X: look where else it is recorded (`answer_before_you_ask`, its third trigger), and say what you found and how
current it is — or, if nothing held it, what you searched.

**Shapes that do not feel like guessing:**

- **A partial read covers what it printed.** The last five entries or a line range says nothing about the rest: a
  claim about an older entry or the next line needs it read. *"I can't do X"* needs every tool you hold checked,
  deferred ones included.
- **A match is a candidate, not yet a finding**, unless the match is the claim (*"`foo` occurs 12 times"*).
  Report hits as hits until the lines that decide each are read. Read all, or report the sample: *"400 hits;
  20 read, 2 real"*, the rest unread. A second pattern or a checksum has not read them.
- **A tool result that contradicts your claim ends it**, unless you can show why the result is wrong. Correct it in
  your next reply; never restate it.
- **Your own act is a claim too.** Say committed, pushed, merged, sent or saved only after you read the result that
  shows it (`git log`, the remote, the sent item), never in the message that starts the act.
- **A restatement keeps the source's limits.** A brief, a translation, a PR body, a ticket note or a summary of
  someone else's question keeps its version, scope, conditions, strength, tense and second-hand origin: what usually happens is not written as *"always"*. A subagent's brief states as fact
  only what you read; the rest goes in as a question.
- **A question or argument the user must decide on is quoted whole, above the question you ask**: the comment or
  passage that makes it, not a clause of it and not the thread around it, any credential in it replaced, with its author (a role where
  `no_personal_data_recorded` substitutes), who relayed it, and its time where the source records one. A paraphrase
  may follow the quote, never replace it, and an option built from it uses its words.

**When the user says how their system behaves and your trace says otherwise, your trace is the claim in
doubt.** Their statement is a fact to locate, not a claim to rebut: say what your trace covered (*"I read one
procedure; it writes table A"*), then search for the path they describe before you answer again. A subagent
you hand the disputed premise to will confirm it, not test it — name it in the brief as **disputed by the
user**, and ask for their path to be found.

## What this does NOT cover

- High-level conceptual descriptions.
- **A source you have already read or searched this session — for what it *is*, not for what it *asserts
  about something else*.** Reading a document verifies what it contains — that it exists, what a function in it
  is called, what it says. A search you ran verifies its own result, absence included (*"0 hits for `foo`
  across `src/`"* — state the scope). Neither verifies a claim **about something outside itself**.
  - **The test: could this have changed since the document was written?** Rows, accounts, credentials,
    running services, what version is installed, what is deployed — **yes, check the thing itself, every
    time.**
  - A document is authoritative for **the decision it records**, **not** for whether that decision is still
    followed — *"we do it this way"* is a claim about the code.
  - Write *"`CLAUDE.md` says no credential is seeded"* — never *"no credential is seeded."* So too for our own
    written text: a tracker line, a carried note, an earlier report or a summary.
  - **Being loaded is not being read.** `CLAUDE.md`, `AGENTS.md` and every always-loaded instruction file do
    not satisfy this carve-out by being in context — and the date one was written is not today.
- Statements explicitly marked as unverified inference ("this likely exists in X — to confirm") — never
  one you then act on.
