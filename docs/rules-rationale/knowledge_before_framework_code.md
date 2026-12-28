# `knowledge_before_framework_code` — rationale

Moved verbatim out of the `knowledge_before_framework_code` rule (both mirrors) at 0.105.0, to keep the instruction files every session loads under Claude Code's total limit. **The rule file is what governs**; read this for why it exists and how it composes with the rules around it.

## Why this is a discipline, not a gate

No hook or build can enforce it — the wrong path compiles and reads as diligent. The only lever is
making the **first move** on any unfamiliar-framework question a read of the curated source, not a
`Read`/`Grep` of the implementation. Keeping the knowledge tool **one call away** — rather than behind
a search step — is the structural complement, not a replacement.

## Field notes moved from the rule body

The trap is that a fluent but partial or wrong derivation is indistinguishable, as you write it, from
a correct one, and nothing downstream catches it: it compiles and passes review — or, in a non-code
deliverable, it reads as a diligent spec or legal derivation that no reviewer flags — because no
build, analyzer, or reviewer checks whether you read the source of truth.

## Moved at 0.105.0 tightening

> Reverse-engineering behaviour
> from source *feels* like competence and *looks* more diligent than "I looked it up", so you will not
> feel the moment as a gap. The tell is observable instead

> Installing, configuring or
> registering a library, server or CLI you have not used is a how-does-X-work question that never opens
> a file, so nothing above would fire on it — and it is the moment the curated source matters most,
> because a wrong command there changes state instead of producing a wrong sentence.

> **An unfamiliar failure or error is one of these moments — and it usually begins as debugging.** [...]
> you often open the file to discover what the framework even *is*.

> Companion to `task_assessment`: its Trigger 2 re-fires mid-task on **scope/complexity** and re-picks
> the *tool*; it does not require consulting the source of truth for each new "how does X work"
> sub-question. This rule covers that gap.

> This
> is the actual move; the citation below only records that it happened.

> **not only `Edit`/`Write`** — the documented failure was an assertion with no edit at all.

> **The claim is the backstop — a property you can inspect.** [...] This also catches asserting straight from memory
> with **no source read at all** — the one variant nothing above fires on, because there is no `Read`
> to trigger the consult-first move.

> A **search run at edit-time to ratify a fix you already derived** is not consultation — that is the
> reflex this exists to stop.

> A behaviour
> you **reverse-engineered from source** earlier does **not** satisfy it — otherwise one wrong early
> derivation immunizes the rest of the session and propagates unchecked.

> The documented failure was exactly this shape: an MCP down, read as "nothing there",
> and a wrong derivation asserted as fact.

## 2026-10-21 — the mixed answer (0.154.0)

A delivered AL/Business Central project reported the gap. Asked whether a posting routine commits, the agent cited
its own extension code by `file:line`. In the same reply it then stated the platform's rollback and background-session
behaviour, with no source read and no tag. It also passed on a subagent's "article cited" without opening the
article. The backstop above covered the case on paper, but it sat under a trigger that waits for a read, and no read
happened: the agent reasoned past the edge of the code it had read. The answer looked verified because its first half
was. So 0.154.0 makes the reply a trigger of its own. Each sentence about how something external behaves is checked
before sending, a mixed answer marks where the verified code ends, and a relayed citation is opened before it is
passed on. `trace_before_you_claim` already had a trigger based on the kind of sentence, but it then excluded replies
to the user, so it did not fire here. Since 0.175.0 it covers a root cause, design or option set the user is asked to
act on.

## 2026-11-25 — a brainstorm written into a file for outsiders (0.210.3)

A consultant/accountant project was asked to brainstorm thesis topics for a university. It wrote seven topics into a
spreadsheet for that university, each resting on an unchecked *"standard Business Central does not do X"*. It
consulted neither the knowledge server nor the vendor's docs. Its own account: it treated the work as brainstorming,
not as text leaving the team, and the second trigger named only *the reply*. Nothing had been sent when it noticed.
0.210.3 names a file written for a reader outside the team beside the reply, says that an idea list counts once it is
in that file, and says that an absence claim (*"the platform lacks X"*) is a behaviour claim.

## 2026-11-30 — a store miss taken as silence (0.211.3)

A delivered AL/Business Central project, asked whether it had researched a fix, ran one knowledge search on an XML
standard's sign rules, reported "not answered" and went on. It believed the rules required the authoritative docs
next; they asked for them only when the store was absent or unreachable. By its account,
the later lookup (by a subagent, in part) found that the public standard describes the case and has an official
example. Not reproduced in the library.

## Moved out of the rule in 0.215.1

These sentences were in the always-loaded rule until 0.215.1. They moved here verbatim to keep the delivered instructions under the 100,000-character budget (`TODO.md` S2026-11-20-7); the rule keeps the trigger and the decision.

**The usual
failure is a mixed answer:**
