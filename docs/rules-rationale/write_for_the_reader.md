# `write_for_the_reader` — rationale

Moved verbatim out of the `write_for_the_reader` rule (both mirrors) at 0.105.0, to keep the instruction files every session loads under Claude Code's total limit. **The rule file is what governs**; read this for why it exists and how it composes with the rules around it.

## Relationship to the neighbouring rules

These fire on the same message and are easily read as competing for the same position. They are not:

- **`no_apology` sets the opening when something failed** (folded into obligation 1 at 0.217.0) — its first sentence states what failed and why.
  That *is* the lead in a failure report; obligation 1 governs what follows, and *"what's next"* is still the
  part the reader acts on.
- **`agent_handoff` owns the last sentence** (folded into obligation 5 at 0.217.0) when the user has to run something. The recommendation leads,
  the hand-off closes; one message holds both. **Where the hand-off *is* the next step, it is said once, in
  the place that rule sets** — obligation 5 asks that the next action exists and is findable, never that it
  appears twice.
- **`list_pending_work` owns the pending list.** Recommendation first, pending list beneath it. Where the two
  overlap, it is the more specific rule and it wins: it owns **what goes in the list and where each item was
  sourced**, and obligation 5 asks only that the next step is present and rendered as points once there is
  more than one. **When you ask the reader to pick from that list, obligation 6 sets how.**
- **`discussion_first` owns when to ask** — the problem before the plan, and whether a message is a question
  or a work order. Obligation 6 sets only how a decision is put, and it applies inside a discussion too.
- **`report_what_you_examined` sets what a claim must carry.** Trimming for obligation 3 never removes a
  scope clause — that clause is what makes the claim actionable, so it is not detail. **It is one instance of
  obligation 3's wider carve-out**, not the whole of it: any qualifier that changes what the reader should
  *do* survives the trim, whether or not it is about scope.

## Why

The user directs the work from this message, and has none of the context you built while doing it. A reply
written from inside that context is not shorter for them — it is longer, because they have to reconstruct
what you already knew before they can act on any of it.

## Moved at 0.105.0 tightening

Passages cut from the rule body when it was tightened; verbatim from the pre-tightening text.

**From obligation 1:** The inversion is the common failure: the evidence is the fattest part of the message and the recommendation
is the thinnest, which is exactly backwards from the order it will be read in.

**From obligation 2:** **The defect here is not length, it is assumed context** — which is why it survives every attempt to fix it
by cutting words.

**From obligation 3:** Not *"be concise"* — a rule you cannot check is a rule that does not fire.

**From obligation 3:** **Nothing downstream can recover it** — every later
restatement is built from your paraphrase, not from the note, so the loss is silent and permanent.

**From obligation 6:** **An unranked menu is the same defect in another shape**: the reader still has to do the weighing you
already did.

**From obligation 6:** **putting it in a
question makes it look live**, because a question asserts that its options are open. The reader then spends
a decision on something that was settled before they were asked.

**From *This scales down to nothing*:** A short answer padded into a structured one is worse than the short answer was, and it is
what a mandated template produces.

## Adopted from a delivered project (0.178.4)

The passage *Every option is checked before it is offered* was written by a delivered project for its own copy of this rule (BE-HUB-System, 2026-11-03), and its user asked the library to take it. It was never in the packet before. Field evidence from the same session: the agent offered an option ("gate only via the tool, which sets the timeout and the per-test log itself") whose claim it had not checked, and the user caught it.

## Adopted from a field handoff (0.180.3)

`docs/assessments/handoff-rule-violation-unasked-publish.md` (ADL.BC.DEV, 2026-10-15; S2026-10-18-2). Copilot
autopilot answered `ask_user` itself (*"The user is not available … Work autonomously"*), and the agent followed the
old autopilot bullet literally: *"Autopilot is on, so I'm going ahead with the recommended option 1. That choice is my
guess, not your answer."*, then *"Since you're not available, I'm going ahead …"*. The old bullet forbade a guess only
for unrequested, outward-facing or hard-to-reverse work, so an in-scope choice read as leave to guess. The bullet now
says neither an auto-answer nor a "keep working" prompt is the user, and a user's decision is never taken on a guess.

The note also proposed *end the turn*. The maintainer left that out: ending the turn is what drew autopilot's
continuation prompt in the same session, so the bullet says to continue only with work that does not depend on the
decision instead. The note's *ask in plain text* is kept, from the first auto-answer on, so the user sees a question
they can answer. The old bullet's guard survives in a parenthesis: an unrequested, outward-facing or
hard-to-reverse act always belongs to the user. Once no independent work is left, each further prompt gets one line
naming the open question, so the loop autopilot drives stays short and the question stays visible.

**This bullet is the only place the autopilot procedure is written** (until 0.244.1; now the *Autopilot* section, last
section below)**.** Review rounds on PR #292 kept finding the same
behaviour restated in six files drifting apart, so `discussion_first`, `work_while_waiting`, `retro` and
`split-ticket` now point here, and the bullet itself defers to `agent_handoff` during a hand-off and covers skills
that ask through the question tool.

## The watcher exception to obligation 6 (0.214.0, removed in 0.240.0)

Obligation 6 sends a decision to the question tool. That tool holds the turn until the user answers, so a wake from a
watcher the session armed waits behind it unseen. On 2026-12-02 a BE-terna Retail session asked at 10:25 whether to
stop a stalled agent, the user answered at 11:26, and the watcher's `STALLED` and its 11:10 time limit both passed
unread in between. The user chose that, while a job or watcher of the session's can wake it, the question is asked in the numbered prose form the
no-tool case already uses. The cost is a question that is easier to miss; the gain is that the session still acts on
the wakes it armed for. Whether Copilot CLI's `ask_user` holds a turn the same way is unverified.

## Moved out of the rule in 0.215.1

These sentences were in the always-loaded rule until 0.215.1. They moved here verbatim to keep the delivered instructions under the 100,000-character budget (`TODO.md` S2026-11-20-7); the rule keeps the trigger and the decision.

"Not confirmed, and not about this code"
reduced to "not confirmed" falsely reopens an out-of-scope item.

the question tool holds the turn until answered, and the wake waits behind it unseen

0.233.0 (S2026-12-10-5) narrowed that exception, on the user's choice: prose only while a wake only the session can
act on can come (a watcher on a job outside the run register, or a deadline). A register run with a budget, watcher included, stops
itself, and the user had asked twice for questions in the tool's form while sessions answered in prose lists.

0.240.0 (S2026-12-14-23) removed the exception, on the user's choice. A BE-terna Retail session on 0.238.0 had asked three
questions in prose and named this exception as the reason: background agents were running. The user took the cost back
knowingly: a stalled agent's alert can wait unread until the question is answered. So the question says what is running.

## Folded in at 0.217.0: `no_apology` and `agent_handoff`

The two rules this file's first section ranks against became part of this rule at 0.217.0: `no_apology` is the
*When something failed* text in obligation 1, and `agent_handoff` is the *Hand-off: stop and wait* paragraph in
obligation 5. A 2026-12-03 audit of the always-loaded rules found no change to `no_apology` was needed after a
field report since 2026-09-14 (the 2026-11-12 BE-HUB *"that was my mistake"* was a compliance miss, not a gap; see
`work_while_waiting`'s rationale), and both rules were already named inside this one, so folding them saved two
rule files' overhead in every packet. The fold kept the obligations and trimmed the examples: the dropped banned
phrases ("I'm afraid that…", "My fault", "I'll do better" and others) are still regret, and "don't claim what a
tool call cannot back" is `no_fabrication`'s. Their rationale files follow verbatim, their headings nested under this section.

### From `no_apology`'s rationale

#### Why

The user cannot fix the system based on regret. Root cause + fix is the only useful response to a failure.

#### Moved at 0.105.0 tightening

(A positive constraint is more enforceable than a prohibition — produce the root cause, don't just suppress the apology.)

### From `agent_handoff`'s rationale

#### The buried hand-off (moved from the rule, 0.178.1)

**Bad (buried — autopilot continues):**
> ...and the next step is updating the config. Run the migration when ready, then we'll start fresh.

The agent keeps going because the instruction was not a hard stop: under an autopilot or a skim-reading user, a
hand-off in the middle of a reply reads as narration, and the next sentence is taken as the plan.

#### A reply to a hand-off confirms that step only (0.351.0)

A user had chosen to run a piece of work in a new session. The session then asked them to reload the plugins; they answered
*"Reloaded"*, and it started that work in the old session. The user had to stop it (Knowledge-Documentation, 2026-12-29). The reply said
that the step was done. It did not take back the earlier choice, and it asked for nothing else.

#### Moved out of the rule in 0.215.1

These sentences were in the always-loaded rule until 0.215.1. They moved here verbatim to keep the delivered instructions under the 100,000-character budget (`TODO.md` S2026-11-20-7); the rule keeps the trigger and the decision.

**Good:**
> Run the migration and paste the output — I'll stop here and wait before continuing.

## Short status updates, and relayed choices (0.301.0)

- **Three lines in the middle of a task** (obligation 3): the length of long work gathers in its running updates, which the rule did not bound. Not *"be extremely
  concise and sacrifice grammar"*: that breaks obligation 2 and strips the scope that `report_what_you_examined` asks for. The library's maintainer had used the
  three-line limit in their own instructions since 2026-09-15. It binds updates sent unasked: a coordinator's round asks a session for all its open items, and three lines cannot hold them.
- **A relayed choice** (obligation 6): in one session on 2026-12-18 choices that came in through a coordinator session were put to the user as prose, and the user
  had to ask for the question tool twice. The obligation covered them already, but did not say so.

## No "none" among several answers (0.307.2, issue #729)

The user reported it on 2026-12-23 and again on 2026-12-25 (*"Why are still multiple questions like 1,2, none?"*): six questions in four projects let several
answers be ticked and offered *None of these*, *Neither* or *File neither* as one of them. It contradicts the others when ticked with them, and takes one of the few places. No
rule asked for it; the obligation only said nothing. **Not tested:** whether either question tool accepts an answer with nothing ticked, so the rule does not rely on it:
declining goes through the tool's own free answer.

## The autopilot procedure moved out (0.244.1)

The procedure is now the section *Autopilot* in `.github/copilot-instructions.md`, word for word. Claude Code has no autopilot, and the rule
loads there in every session. The rule keeps what must hold even where that file was not read: an autopilot answer is not the
user's, nothing of the user's is decided on a guess, the question is asked again in plain text, and only work that does not depend on it continues. "The autopilot bullet" in older text means both.

## Moved out of the rule in 0.323.0

The ninth trim of the always-loaded text (`TODO.md` M4, the user's choice of 2026-12-27). Each section closed with a test that asked its own rule as a question; whether those lines
changed what an agent does was never measured. Word for word, by section:

1. **Test: could the reader stop after the first three lines and still know what to do?** (The rule keeps this one as a clause.)
2. **Test: would this sentence make sense to someone who missed your previous message?**
3. **Test: name the decision this message is asking for, then point at the paragraph that changes it.**
4. **Test: does the message name an action and say what you need from the reader?**
5. **Test: can the reader find the next action without reading the evidence?**
6. **Test: can the reader answer each decision with one pick — and is one option marked recommended, or does the question name what the choice turns on?**

From the autopilot bullet, *"Say the answer decided nothing"*, which *Autopilot* in `.github/copilot-instructions.md` holds. The rest of the bullet stays: it came from a field incident (0.180.3).
