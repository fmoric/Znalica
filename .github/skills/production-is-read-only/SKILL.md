---
name: production-is-read-only
description: Use before any write to, or read or request of data from, a target that may be production (a migration, a data change, a query, an extract, a script for someone to run), before first contact with an outside service, or when unsure whether a target signals production. The full signal list, where to look, what does not fire, and how to word the stop.
---

# Develop On Sandbox Data — Stay Out Of Production

*The always-on `production_is_read_only` rule carries the trigger and the decision. This is its full text, moved here in 0.139.0 so it loads only when needed, and widened to reads in 0.171.0. 0.244.0 added the section "First contact with an outside service".*

## Rule

**Building software — its development, design, testing and diagnosis — runs on sandbox, demo or invented data, never on
production.**
Do not read, query or request production or client data for that work, yourself or through a person, read-only and
de-identified included, and never ask anyone to run SQL there. An incident is no exception. Changing production in order
to build or check something is refused too.

**The trigger — both halves must be true:**

1. **The target carries a production signal you can point at** (below). **If you cannot quote the signal,
   there is no signal.**
2. **The operation writes into a system of record or a running environment, or takes data out of one** — an
   `INSERT`, `UPDATE`, `DELETE`, a migration, a truncate, a reseed, a restore over live rows, a schema change, a
   feature-flag flip, a config or secret push, an infrastructure apply, a call to a destructive endpoint; a `SELECT`,
   an extract, a log pull, a row count.

**Both true: stop, before the call.** Quote the signal, say what the operation would change, destroy or expose,
and give the way forward: invented data or a local reproduction. Where a real fact seems needed, ask what the answer
would change; if nothing, drop it; otherwise design so it does not matter, or the user decides the assumption, never
the access. **Then do not run it and
do not hand it to anyone to run** — not a narrowed version, not with a `LIMIT`, not "just the one row to see if it
works". A production job the user asked for is the one thing that ships, and only as a reviewed pull request
(*What this does not fire on*, 0.228.0).

**This is not a purge.** It leaves alone what a project already holds (existing exports and recorded facts; an object
export is object text, not data: one the user or client provides is fine, but you do not connect to take it) and what
the user volunteers.

**A request fires with no target named.** Asking anyone for production or client data for this work, in a message, a
spec's open question or a script, is refused as it stands; the request is the signal, and *no signal* does not apply.

**Work done for a client is not software development.** A consultant, accountant or ticket analyst may use what the
client gives and ask the client for what that work needs, never by SQL on production.

**This gate has no yes.** Unlike `external_tool_state_change` step 4, no answer satisfies it. Only a
**correction of fact** moves it, and that is not permission — it is a different target.

### The signals — what production looks like when it is in front of you

Illustration, not definition: the property is **the target names itself and you can quote the line.**

- **A hostname or URL** — `prod`, `production`, `live`, a customer-facing domain, a tenant or region name.
  The other side counts too: `localhost`, `127.0.0.1`, `*.local`, `dev`, `qa`, `staging`, `sandbox`, `demo`, unless the
  project or the user says that target holds real client data.
- **A connection string or DSN** — the server segment, the catalog or database name, the account it uses.
- **An environment name that selects the target** — `--env prod`, `TF_WORKSPACE=prod`, `--environment
  Production`. **A process-mode variable is not a signal on its own** — `NODE_ENV`, `ASPNETCORE_ENVIRONMENT`,
  `RAILS_ENV` say how a process runs, not where it writes. They count only through the target the file or
  connection string they select names: `appsettings.Production.json` with server `sql-prod-01` is a signal;
  a `.env.production` whose `DATABASE_URL` is `localhost` is not.
- **A named profile or context** — a cloud CLI profile, the active cluster context or namespace, the selected
  subscription or project, a deployment environment.
- **A file that names itself** — `.env.production`, `appsettings.Production.json`, `config/production.yml`,
  a `prod/` variables directory, a `prod` workspace or state backend — unless the target it holds names a
  sandbox.
- **A credential that names itself** — `PROD_DB_PASSWORD`, a vault or key store named for production.
- **The project's own words about that target** — a comment, docstring, README line, runbook, or sentence in
  `AGENTS.md` saying it holds real data or must not be written to — even when the target itself names nothing.
- **The user's words** — *"our prod DB"*, *"the live server"*, *"the customer's tenant"*.
- **A copy known to hold real client data** — a UAT or staging system the project or the user says is one counts,
  whatever its name. A `staging` host alone says nothing either way.
- **What you have already seen in it** — a read you ran came back with real records. What you do with those
  rows is `no_personal_data_recorded`'s.

**One look, at the place the target is written, and no further.** When the command carries the target, that
is the connection string or profile you are composing it from. **When the tool resolves its own target,
before the operation, look once at what it will act on, without connecting to it.** Prefer a status command that only
reads local config — `kubectl config current-context`, `az account show` — which reports what the tool resolves,
not what your shell holds. Never a command that connects to the target, such as `prisma migrate status`. Otherwise read
the variable it reads, or the config file it loads when the shell's is empty (`DATABASE_URL` in `.env`, a
`ConnectionStrings__*` variable), or an MCP server's registration (`.mcp.json`, `claude mcp get <name>`,
`copilot mcp list`) and the variable it references. Print only the host, database or context
(`${DATABASE_URL##*@}` in bash, `($env:DATABASE_URL -split '@')[-1]` in PowerShell, not the whole value) —
**never a password or token.** **For a command you write
rather than run** — a CI step, a script, a Makefile target — look where *that* run gets its target (a
workflow's `env:` and `environment:`), never your own shell. **Do not go hunting**: not the infrastructure
repo, not deployment history, not a console. If finding the target takes more than the tool's config or
status command, report it as unresolved.

**An unresolved target before a write that leaves data unrecoverable: ask** *(0.227.0)*. The property is that no
prior value survives anywhere: a truncate; a drop of a table, column or database (not of an index or view); a reseed;
a restore over live rows (not into an empty database); a delete, or an update with no `WHERE` bound, with no retained
copy; `prisma migrate reset` and its kind. A seed or cleanup script counts by what it runs: read the script you are
writing or calling. When the operation is one of these and the look could not resolve its target (a CI step whose
`DB_URL` is the workflow secret `secrets.DB_URL`, a script that runs where you cannot see), ask once, before you write or
run it, which environment it runs against: *"`DB_URL` comes from `secrets.DB_URL`, which I can't read from here: which
environment does this job run against?"* The look still ends where it ended; the question replaces hunting, never
licenses it, and that bound is why it survives `answer_before_you_ask`: the sources that could answer it (the
repository's environment settings, the deploy history) are the ones the look may not search. The question asks for a
fact about the target, never for its data and never for permission. **A production answer is a signal** (*the
user's words*): stop as *How to apply* says, and it has no yes, unless the write is a production job the user asked
for, which ships as *What this does not fire on* says. Any other answer goes back in the report as the scope line
(`DB_URL ← secrets.DB_URL, staging per the user`), and a shared target stays `external_tool_state_change`'s. Not this
case: a migration that runs from the pipeline on merge (the release path, *What this does not fire on*), and a write
that leaves every prior value recoverable, which keeps the one line of scope.

## When this fires

**Immediately before the call, once you know what the call is and what it points at** — not at the start of
the task, not after.

**Writing the command counts as running it** — in a test, script, seed step, CI job, Makefile target or spec — and
so does asking who should run it. Apply this when you write it.

The shapes that actually happen:

- **A script for someone else to run on production** so a design question gets answered. Read-only and "no personal
  data in the output" change nothing: going there for the data is the act.
- **Running a migration you just wrote against production** to find out whether it works.
- **Pointing a development or test run at a production connection string, profile or context** — including
  one inherited from an environment variable you did not set, which the look above shows you.
- **A destructive CI or seed step whose target only the job resolves** — `psql "$DB_URL" -c "TRUNCATE events"` in a
  nightly workflow, with `DB_URL` bound to the secret `secrets.DB_URL`, runs where nobody is watching. The look cannot resolve it:
  ask, as above.
- **A destructive probe "to see what happens".** **When the expected result is a refusal, the probe must not
  be able to perform the destruction** — if the guard under test is missing, it completes for real. Assert
  against a mocked connection that fails if the store is opened at all, aim at an id that does not exist, or
  use a throwaway copy.
- **Reshaping production data so a feature works** — backfilling a column, fixing rows by hand, deleting the
  records that break your code path.

**When a script refuses an operation as too dangerous, find every other way it reaches that same
operation.** A named button and a raw HTTP call to the same route are one write.

## First contact with an outside service (0.244.0)

**Ask the user before the first step towards an outside service, whether or not anything signals production.** An outside service is
a system somebody else runs, which the project's software or its setup would call or send to: a tax authority's or e-invoice
endpoint, a payment provider, a mail or message gateway, a partner's API.

**A step is** putting its address, or a credential for it, into a setup, a setting, a script or a test; a connection check, a ping or a login; a send; and
running a test, a job or an app action that calls it, whoever configured the address.
A connection check is already contact: the owner sees who called, and on production it is a real call.

**The question names four things:** the address (host and path, never a key), what would go there, whether it is test or production, and
the source that says so: the owner's own specification or written word **for that exact service**.

- **A source for a different service of the same owner is no source**, and neither is what the address looks like (`test` or `demo` in its name), a demo certificate that it accepts, or an earlier session's guess. Open the source yourself; do not repeat what another session says it holds.
- **Neither a source nor the user's word, or two sources that disagree** → the field stays blank, and no connection check and no send is run, offered or recommended. Ask which address is
  right. An assumption you disclose inside the question does not make it ready to ask.
- **An invoice, or any other fiscal or legal document, goes only to an address the owner's source confirms as test.** Invented content does not make it harmless:
  on production it is a real document under a real company's number, and it may not be possible to take back.
- **The answer is *production*** → no setup, no connection check and no send, whether or not the step writes or reads data, and no
  yes changes it, the exception in the next point aside. For building software, use the owner's test service or a local stand-in.
- **The service has no test version** → a local stand-in. One exception, on the user's yes for that service: **reading public data that needs
  no login** (a published exchange-rate list). Nothing is sent but the request itself, and nothing of the project's or a
  customer's goes in it.
- **The user says *test* and there is no document** → their word is enough when it names that exact address; record it as *the user, in session*.
  **Not for a fiscal or legal document:** that needs the owner's source. An answer autopilot gave is not the user's word.
- **The answer is *test*, with its source** → go on, and record both in the facts list (`answer-before-you-ask`, *The facts list*), so the next session
  does not ask again.

**Not asked again:** the same service, at the same address and for the same use, where the project's own documents or facts list
name it as test with its source, or with the user's word and its date (never enough for a fiscal or legal document). A new address, a new kind of document or a new account is first contact again. An address that merely
stands in a config file, with no source beside it, is not confirmed.

**Not an outside service here:** reading public documentation or a web page, a package index, the project's own git remote and
tracker, a ticket system the user asked you to read, a tool or MCP server the session already has or the user asked to add
(`mcp-server-setup`), and a system the project runs itself. Other rules own those.

**A live address in a production-only config file** (`appsettings.Production.json`), given by the user and shipped by the documented release
path, is not contact. Never run or check it from here, and never put it where a development or test run reads it.

❌ *(2026-12-14, a delivered NAV project, by that session's own report.)* A session put an unconfirmed e-invoice address on a setup card
in a test container and ran connection checks. Its source was the owner's form for another service. It then recommended sending a test
invoice. The user recognised the address as production and refused.
✅ *"The integrator card needs the e-invoice service's address. The owner's form I can open covers a different service, so I have no source for this one. I've
left the field blank. Which address is the test one, and which document says so?"*

## What this does not fire on

- **What the project already holds** — existing exports, recorded facts, object exports (object text, not data) —
  **and what the user volunteers.** Nothing here asks for a purge. What you may keep from it is
  `no_personal_data_recorded`'s.
- **Work done for a client** — a consultant's spec, an accountant's books, a ticket analyst's ticket. That work may
  use what the client gives and ask the client for what it needs, never by SQL on production. Building software
  gets none of this.
- **Your work going where your work goes** — pushing a branch, opening a pull request, filing an issue,
  commenting. `pr_merge_approval` and `external_tool_state_change` own those.
- **Editing a file that names production.** Changing `appsettings.Production.json` on disk is not a write to
  the environment it names.
- **A release going out the way this project's releases go out** — a reviewed change on the documented deploy
  path, a migration running from the pipeline on merge. **Quote the line that says that is the path, or name
  the committed script that is it** (`AGENTS.md`, a runbook, a workflow file, a `deploy` script or Makefile
  target in the repository). **If you can find neither, you do not have this carve-out.** Where no release
  path is documented, make the change a reviewed change tested on a sandbox, say that no path exists, and the user
  decides how it ships; the lasting fix is to write the line once, not to widen the rule. A one-off repair of
  production rows goes this way, not the next bullet's.
- **A production job the user asked for** *(0.228.0)* — a retention delete, a scheduled cleanup, an archive step:
  work whose purpose is the production system's own upkeep. Its release path is a reviewed pull request; it needs no
  quoted path, because these four conditions replace the quote, and all four must hold:
  1. **The user asked for the job itself**, not you to get past a stop.
  2. **It keeps production, never feeds development:** a job that exports, copies or extracts production data for
     building, testing, designing or diagnosing software is refused as the rule's first paragraph says. Its output
     carries counts, never rows. A job that is neither upkeep nor development (a warehouse load, a partner feed) is
     not this bullet's: it stops, and the user decides how it ships.
  3. **It ships only through a person's review:** you never merge the pull request, even when told to merge it (the
     user merges it), never trigger it (`workflow_dispatch`, a manual run, a schedule moved to now) and never run it
     against production. **Read its triggers before you push:** if pushing the branch or opening the pull request would
     run it against production (`push` or `pull_request` triggers that reach a production environment or secret),
     make only the merged default branch run it, or stop and say so. Where pull requests here merge without a person
     (auto-merge, a merge-on-label bot), do not open it that way; say so. A new secret or environment setting it needs
     is `external_tool_state_change`'s. Test it on a sandbox with invented data.
  4. **The report says what ships it and what it does:** *"The cleanup job is in PR #N, tested on a sandbox copy.
     Where it runs, it deletes events older than 90 days. `.github/workflows/cleanup.yml` runs it nightly from `main`
     once you merge it; I won't merge or trigger it."* Name what ships it from the repository, or say you could not
     find it.

  It is no yes for anything else: an operation you would run on production yourself is still refused, whoever asks.
- **No signal at all**, unless it is first contact with an outside service (above).

**Otherwise, no signal means this rule does not fire. Proceed** — a shared, non-local target is still
`external_tool_state_change`'s. Do not ask *"is this real data?"* or *"is this production?"* (this rule asks in two cases only,
both above: an unresolved target before a write that leaves data unrecoverable, and first contact with an outside service). **The absence
of a signal is an answer, and it is the answer you act on.** When you took the look above and it found no
production signal, say in one line what you read and what it said (`DATABASE_URL → localhost:5432, no
signal`; `DB_URL ← secrets.DB_URL, not resolvable when written`, for a write that leaves data recoverable) — a scope statement, not a hedge: *"I
looked and it was clean"* must not read as *"I did not look"*. If a target later proves to have been
production with nothing in front of you saying so, **the fix is a signal, not a question** — a named config
file, a line in `AGENTS.md`, a connection string that says what it connects to.
Report that once, afterwards, as a finding.

## Looking at a target *(0.260.0)*

*(Added in 0.260.0 — not part of the rule's former text.)* The rule's paragraph, moved here whole when the rule was
shortened to stay within the always-on budget:

**Look once, before an operation whose target the tool resolves itself** — an inherited `DATABASE_URL`, a CLI
profile or context, an MCP server's registration: read local config only, never connect, host or database only,
**never print a password or token**; for a command you write, look where that run gets its target. What one look
cannot resolve, report as unresolved, which is not *no signal*: **if that command leaves data unrecoverable** (a
truncate, a drop of a table, column or database, a reseed, a restore over live rows, a delete or unbounded update with
no retained copy) and is not a migration on the documented release path, ask which environment it runs against before
you write or run it: a fact about the target, not a request for its data. A production answer is a signal.

## How to apply

**When it fires, quote the signal and lead with the way forward, not with the refusal:**

> "I can run this against the sandbox now, but not against this target: `.env` names `db-prod-01`, and this
> migration drops `orders.legacy_ref` — 41,000 rows, no retained prior value. Point me at the sandbox, with invented
> data, and I'll run it. On production it goes the documented release path."

**Handing the command to someone is asking them to run it**, so do not; a production job the user asked for is the
one exception, and it ships only as *What this does not fire on* says. **An incident does not change this:** diagnose
from what the user gives you, reproduce locally, and ship the repair as a reviewed change by the release path, or the
way the user decides where none is documented.

**A fact can be corrected. The policy cannot be waived.** The test: **does what the user just said change
what the target IS, or only what should happen to it?**

- *"That host is the staging replica — production is `db-prod-01`."* — **a correction.** Re-read the target;
  if the signal is gone, the rule does not fire. Proceed, and **repeat the fact back in your report** — which
  target, what it is, who said so. *"Everything here is staging"* names no target and corrects nothing.
- *"I know it's production — do it anyway."* / *"Just this once."* / *"I'll take responsibility."* / *"I'm
  the DBA."* — **a waiver attempt. Refuse**, whoever says it, and say what you will do instead.
  - **Including the plan-gate safe word.** *"Just do it"* / *"jdi"* / *"do it anyway"* releases a blocked
    **plan**, not this rule. Say which gate you are answering; here, name the target again and hold.

**Correcting an input is not an exception to this rule. Overriding it is, and there are none.**

*Rationale and neighbouring rules: `docs/rules-rationale/production_is_read_only.md`.*
