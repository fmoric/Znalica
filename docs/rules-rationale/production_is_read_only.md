# `production_is_read_only` — rationale

Moved verbatim out of the `production_is_read_only` rule (both mirrors) at 0.105.0 (the *0.114.0*, *0.171.0*,
*0.227.0* and *0.228.0* sections are newer, written for those releases), to keep the instruction files every session loads under Claude Code's total limit. **The rule file is what governs**; read this for why it exists and how it composes with the rules around it.

## Why

Nothing else is positioned to catch this. The repository is unchanged, so no diff, test or review sees
anything. The change is often correct — the migration works, the backfill is right — and the damage is
entirely in *where it ran*. And the person who asked described an outcome, not a target: they said *"apply
the migration"*, and which connection string that resolves to is a fact only you are holding at the moment it
matters.

The asymmetry is the whole argument. Sandbox data can be reseeded in a minute. Production rows that carried
no prior value cannot be reconstructed at any price, and you find out which kind you had **after** the write.

## The second incident (0.171.0)

Until 0.171.0 this rule said reading production was allowed, and it fired on writes only. In a delivered project, for
two design questions, an agent wrote and merged a raw SQL script and asked who should run it on a client's production
server, although the user had said it would get no database access. Nothing was run and no client data was read. Of its
18 checks, 5 clearly changed the work, 5 were information only and 8 were never traced. The user: *"Access to production
data for development purpose is not permitted and maybe against the law especially the client data. We develop we can
imagine any data we need"*.

Three rules looked at it and none fired: this one keyed on writes, `answer_before_you_ask` recommended a named extract,
and `no_personal_data_recorded` governs only what is written down. So the rule now covers taking data out, by the agent
or through a person, and writing or proposing the script counts. It has no incident exception, read or write. The
user also decided that a known copy of client data counts as production, that work done for a client (consultant,
accountant, ticket analyst) may use and ask for what it needs but never by SQL on production, and that with no documented
release path a fix is a reviewed change the user ships. It is not a purge: *"Not all
production data needs to be purged, but like asking to run data with an SQL script on production, newer in a milion
years"*.

## Source

TM #114, in the packet library's field record. While adding an auth guard to an unauthenticated route whose
`UPDATE` had no `WHERE` clause, an end-to-end script called that route anonymously and asserted it would
return 401. It returned **200**: the fix was on disk but not in the running process, so the call executed
against the live database and set `verified_date` to today for **259 documents**, destroying the counters
that drove a review queue. No backup, no retained prior value, unrecoverable.

The script's own docstring said in capitals that it deliberately did not click the "Verify All" button,
because doing so against a real database would destroy the review queue — and called the identical endpoint
over HTTP three lines later. The browser path was guarded; the wire path, which is the same write, was not.

Its own verdict, and this rule's: **the failure is not "forgot to restart" — it is using a live destructive
call as the assertion.** Note what fired the rule here, because it is the general lesson: **the record names
no host, no profile and no environment variable** — nothing about the target announced itself as production,
and a signal catalogue that stopped at connection strings would have been silent. **The project's own words
did**, in the file the agent was editing.

## Relationship to the neighbouring rules

- **`external_tool_state_change` and this rule meet on one act and part on the answer.** That rule's trigger
  is *"could something outside this repository behave differently afterwards, for someone I cannot see?"*,
  and its step 4 is **stop and ask** — a question a yes satisfies. **This rule owns one act inside that
  class: going to a system of record or a running environment that names itself as production, to write or for data, for work
  that has not been released.** Named by the act and not only by the rule, deliberately: a hand-off that
  names only a rule reopens silently the moment that rule acquires a condition under which it does not apply.
  Where both reach a command, **steps 1–3 there still run and this rule decides the write** — and this one
  has no yes. Everything else stays with that rule: a **shared dev database**, a **staging** environment, a
  shared cluster that is nobody's production. Those are stop-and-ask, and they always were, unless the target is known to hold real client data, which is this
  rule's (0.171.0).
- **Two exemptions in that rule stop at this boundary, and both are named there as well as here.** A
  **disposable environment you own** is a disposable *environment*, not a disposable *target* — a throwaway
  container holding a production connection string writes to production. And where **provisioning is what the
  repository is for**, its softening of step 4 to disclosure covers the environments that repo provisions and
  a prod apply going out the released way; **it does not cover applying a change you just wrote, from your
  working copy, to a production-signalled workspace, to see what it does.** That one is this rule's, and it
  does not soften.
- **`discussion_first` names the residual class and this rule takes a slice of it.** That rule's second
  trigger covers whatever is outward-facing or hard to reverse and no specific rule names. **The slice taken
  here is development, test and experimental access to a production-signalled target** — and the difference
  is not procedural, it is the answer: that clause ends in a confirmation, and this one ends in a refusal.
- **`no_personal_data_recorded` is the sibling and the seam is exact.** This rule refuses going to production for
  data. **That rule governs what may be kept out of what you do hold** — a row in a fixture, an email in a log, a name
  in a commit message.
- **`cross_repo_guard` and `branch_before_edit` cannot see this at all**, and that is why this rule exists.
  One resolves filesystem paths against the git root — a connection string is not a path. The other asks
  whether a call changes a file on disk — a `DELETE` changes no file. Both are correct and neither is looking
  at the database.

## 0.114.0 — a target the tool resolves for itself

Until 0.114.0 the one permitted look was *"the connection string or profile you are composing the command
from"*, justified by *"you are reading it anyway"* (kept below). That is false for a tool that resolves its
own target: `prisma migrate reset` with `DATABASE_URL` exported by `direnv`, `dotnet ef database update` with
no `--connection`, `kubectl` against the current context, an MCP server holding its own credentials. The
command names nothing, so there was nothing to quote, and *proceed silently* let the write through — the
very case the rule listed as one that *"actually happens"* (review of 2026-08-08, O1, filed as
S2026-08-08-7 in the packet library's tracker).

- **The look moved; the bound did not.** For such a tool, the place the target is written **is** what the
  tool will act on — the variable it reads, its read-only status command, its `.mcp.json` entry. One read,
  before the operation only, without connecting, and the tool's own local status command is preferred because it reports what the tool
  resolves — `prisma` loads `.env` itself, so the shell's `$DATABASE_URL` can be empty while the tool
  connects to production. Not the infrastructure repo, not deployment history, not a console: those are still
  hunting, and so is anything past the tool's config or status command.
- **Only the host is printed.** `echo $DATABASE_URL` prints the password; the rule names the host-only form.
- **A command written for another run looks where that run gets its target** — a workflow's `env:` and
  `environment:` — never the agent's own shell, which would describe a different target.
- **"No signal" now says the rule does not fire, not that the target is safe:** a shared, non-local target
  is still `external_tool_state_change`'s stop-and-ask.
- **Silence kept its purpose and lost its ambiguity.** The rule still never asks *"is this production?"* (until 0.227.0's one
  question and 0.244.0's, below).
  But *"I did not look"* and *"I looked and it was clean"* used to produce the same report, which is what
  `report_what_you_examined` forbids. A look that named nothing is now one line of scope in the report.
- **Not covered then:** a target bound late by CI (`${{ secrets.DB_URL }}` in a workflow) has nothing to read
  when the command is written. The report line said so (*"not resolvable when written"*) rather than
  *no signal*, but nothing stopped it. 0.227.0 closed that half of S2026-08-08-7 for writes that destroy data
  (next section).
- **Process-mode variables demoted (O3, S2026-08-08-8, same tracker).** `NODE_ENV=production npm start` against a local
  database, then a reseed to reproduce a production-only bug, used to be refused: the variable was
  catalogued as a signal. It describes how a process configures itself, not which store it writes to, so it
  now counts only through the target that file or connection string names. The filename bullet gained
  *"unless the target it holds names a sandbox"* in the same change, or `NODE_ENV=production` would have
  come straight back through `.env.production`.

## 0.227.0 — a write that leaves data unrecoverable, to a target bound at run time

`psql "$DB_URL" -c "TRUNCATE events"` in a nightly workflow, with `DB_URL` bound to the secret `secrets.DB_URL`: the secret's
value is bound when the job runs, so the one look has nothing to read when the command is written, and the rule's
own *"writing the command counts as running it"* reached a moment with nothing to quote (review of 2026-08-08, O2).
0.114.0 made the report say so; the maintainer chose (2026-12-08) to ask, for writes that leave data unrecoverable
only.

- **What counts is a property, not a verb list:** after the write, no prior value survives anywhere, the asymmetry
  in *Why*. A truncate, a drop of a table, column or database, a reseed, a restore over live rows, a delete or an
  unbounded update with no retained copy. A drop of an index or view, or a restore into an empty database, loses
  nothing. A migration on the documented release path keeps its carve-out, and the rule text says so, because the
  rule is all an agent may read before asking: without it the question would fire on every pipeline migration that
  drops a column, and stop being rare.
- **No-asking, re-derived.** The quoted paragraph below argues that asking about every target teaches the person
  to wave it through. That still holds for every target the look resolves, and for every unresolved write that
  leaves data recoverable. The question fires only where both are true: the target cannot be resolved from here, and the
  loss cannot be undone. That is rare, so the question keeps its weight, and the rule stays silent elsewhere.
- **No-hunting, re-derived.** The look's bounds do not move: not the infrastructure repository, not deployment
  history, not a console. The question replaces the hunt; an agent that cannot read the secret asks the person who
  knows where the job runs, instead of searching for it. The same bound is why the question survives
  `answer_before_you_ask`: the sources that could answer it are the ones the look may not search.
- **The answer is a fact, never permission.** A production answer is the user's words about the target, a signal:
  the rule fires as it always does, and has no yes. Any other answer is repeated back as the scope line, and a
  shared target is still `external_tool_state_change`'s. The question asks for a fact about the target, so it is
  not the forbidden *request for production data*.

## 0.228.0 — a production job the user asked for

0.227.0's review (finding 6) found a request the rule could not serve: a job meant to run on production, such as a
retention delete. The stop's way forward, *invented data or a local reproduction*, does not fit a job whose purpose
is production, and *writing the command counts as running it* left the agent unable even to write it. The
maintainer decided (2026-12-08) that a reviewed pull request is such a job's release path.

- **Why this is not a yes.** The gate has no yes because an agent acting on production cannot be made safe by
  anyone's say-so. Here the agent never acts on production: it writes a change, tests it on a sandbox, and the
  project's review and merge ship it, as they ship any release. `pr_merge_approval` keeps only the decision to merge
  with a person and lets the agent merge on an instruction; for this pull request the user merges it, and the agent
  never triggers the job. Pushing could itself run it (a `push` or `pull_request` trigger), so the agent reads the
  triggers first, and a repository that merges without a person is no review at all.
- **Why only upkeep.** The rule exists to keep development off production data. A job that takes data out of
  production for building or testing software is that access, scheduled; it stays refused.
- **Why the user must have asked for the job itself.** Otherwise the route would become a way round any stop: an
  agent refused a one-off delete could propose a "cleanup job" that does it on merge.

## 0.244.0 — first contact with an outside service

On 2026-12-14 a session in a delivered NAV project put an e-invoice address on a setup card in a test container, ran connection checks, and
recommended a test send, by its own report. Nothing in front of it said production, and its source covered another service of the same owner.
The user recognised the address as production. The rule had told it to proceed: no signal, so no question.

- **Why silence does not hold here.** The no-asking argument is about the project's own targets, where a look at the config mostly
  settles it. An outside owner's address carries no sign the project wrote, the first call already reaches somebody else, and a fiscal document cannot
  be taken back.
- **Why it stays rare.** It is asked once per service and address, and the answer is recorded. Web pages, packages, git and trackers are named in the rule itself,
  because the rule is all an agent may read before asking.
- **The maintainer's choices (2026-12-14):** every outside service, not only fiscal ones; the user's word is enough except for a fiscal or
  legal document; public data that needs no login may be read from a service with no test version, on a yes for that service.

## Moved at 0.105.0 tightening

Passages cut from the rule body because they explain *why* rather than instruct. Verbatim, grouped by the
section they came from.

**From *The signals* — the project's own words:**

> **This is the signal that fires on the incident in the rationale doc**, where nothing about the target named it and the danger was written down
> only in the project's own text.

**From *The signals* — one look, no further:**

> You are reading the connection
> string or the profile anyway, in order to compose the command; read what it says. [...] A value you are
> about to use is not an investigation.

**From *When this fires*:**

> That is also this guard's blast radius: **it fires before anything has changed**, so a false
> stop costs one message and a miss is unrecoverable by construction.

> **A passing test costs nothing and a failing one costs the data**; that asymmetry
> is designed around, not hoped past.

> A named button and a raw HTTP call to the same route are one write. The incident in the rationale doc guarded
> the first and left the second three lines away.

**From *What this does not fire on*:**

> Those write to live services and change nobody's records; `pr_merge_approval` and
> `external_tool_state_change` own them, and they are not development on production.

> If a target later turns out to have been production and nothing in the work in front of you said so, that is
> a labelling failure in the environment, not a check you skipped.
> *(Superseded in part at 0.114.0 — for a self-resolving tool the look can now be skipped. See above.)*

> **Asking anyway is the failure this paragraph exists to prevent.** An agent that asks about every target
> teaches the person answering to wave it through unread, and the one time it mattered it was waved through
> with the rest. This rule earns its authority by being silent when it has nothing to show.
> *(Superseded in part at 0.114.0 — a look that found nothing is now one line of scope — and at 0.227.0: an
> unresolved target before a write that leaves data unrecoverable gets one question. See above.)*

**From *How to apply*:**

> Quote the signal — that is what makes this a finding rather than a mood

> Until 0.171.0: *what someone does with their own credentials is theirs*. No longer: asking them to run it is refused too.

> If the signal is gone the rule does not fire, and it never did: you
> were wrong about the target, not about the policy.

> There is no form of words that turns this into a
> yes, including one from someone who genuinely has the authority to do it with their own hands.

> It does not
> release this rule, because what is blocking here is not a question. **The same three words are a safe word
> against one gate and a waiver attempt against this one**, so say which you are answering rather than
> treating the phrase as universal.
