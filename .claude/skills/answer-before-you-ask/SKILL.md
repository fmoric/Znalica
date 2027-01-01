---
name: answer-before-you-ask
description: Use before asking anyone for a fact (in a questionnaire, an e-mail, a spec's open questions, a report or a message to the user), before handing the user any step to get past a failure (elevate, restart, reinstall, or any other) or any step of the task a tool could do, or before answering that a fact can't be found, to answer first what you can read. Readable-versus-external examples, and how to ask the questions that survive.
---

# Answer It Yourself Before You Ask Anyone

*The always-on `answer_before_you_ask` rule carries the trigger and the decision. This is its full text, moved here verbatim in 0.139.0 so it loads only when needed. 0.159.0 added the section "A fix you hand the user" and its trigger sentence under Rule, and narrowed the boundary line under "What this does NOT fire on" to questions. 0.166.0 added the section "An answer that says a fact is unknown" and its trigger sentence under Rule; 0.168.0 added its same-system check, 0.218.0 its bullet on what this machine can reach, and 0.242.0 the section "The facts list". 0.261.0 added the section "Steps you hand the user" and its trigger sentence under Rule, and the bullet "What this session already read".*

## Rule

**Before you ask a person for a fact, answer it from what you can already read** — the repository, the source
or object export, the specification, the connected knowledge base, the tool output in front of you, and,
with a search tool loaded or loadable, the package indexes and the web (the rule says when a query stays a read). Only what
survives that is a real question.

**The trigger is writing the question, not reviewing a list of them.** Any sentence that asks somebody for
information — in a questionnaire, a vendor e-mail, a spec's *Open questions* section, a status report, a
meeting agenda, **or a message to the person you are working with right now** — fires this, whether you
invented the question thirty seconds ago or inherited it. **A subagent's questions are inherited the moment you relay
them:** answer what you can open, and pass on only the rest, each marked with what you checked. On 2026-12-15 a
Reasonwright session put an architect's three open questions to its user unchecked (how plugin updates arrive, when
the plugin counts as a new version, where Claude Desktop gets it); each had a documented answer, by that session's own later check, and the user said
"this can all be answered on line". **A second trigger is handing the user a step to get
past a failure**, whose cause is a fact in the same way (*A fix you hand the user*, below). **A third trigger is
an answer that says or implies a fact is unknown**, which hands the question back to the reader (*An answer that
says a fact is unknown*, below). **A fourth trigger is handing the user steps of the task a tool could do** (*Steps
you hand the user*, below; 0.261.0).

**The one test:**

> **Is any part of this answerable from something I can open?**

## Test the property, never the addressee

*"It is a question for the vendor"* · *"it is about a third-party component"* · *"only the client knows their
own setup"* — each names **who would answer**, not whether the answer is in front of you. An addressee is never
an exemption.

A third-party DLL, service or API catches people most, and has the clearest tell: **its call sites are in our
code, and the arguments passed across the boundary are the contract.** Every method the codebase invokes,
every value it sends and reads back, can be enumerated without anyone replying.

| Looks external | Actually readable |
|---|---|
| "Does the vendor's library support X?" | Every method the code calls on it, with its full argument list |
| "Can the interface carry several of Y?" | The writer that emits Y — does it loop, or write one? |
| "What does the integration send?" | The exact fields, in order, at the call site |
| "Which version are we on?" | The assembly reference, the lock file, the manifest |

**The same holds for the person you are talking to.** *"Which framework version is this project on?"* and
*"does the importer already handle duplicates?"* are readable — and the file's answer beats a remembered one.

## A fix you hand the user

An instruction can carry a factual claim as surely as a question does. *"Restart the session as administrator"*
says *"this fails because the session is not elevated"*. When you hand the user any step to get past a failure
(elevate, restart, reinstall, log in again, re-run a setup step, change a setting, or any other), **the cause is
the fact, and the same test applies to it**. A *fix* here means any such step, whether or not it is sure to
work. Handing the step over feels like the careful move, because you did
not act yourself. But an unchecked cause only moves the cost onto the user.

Where to look before you name the cause:

- **The project's own scripts and docs** for this step: a setup or container script, a README section, a
  troubleshooting note. They often say which route this project uses.
- **The session records and the git history of the setup.** If an earlier session did the same step without
  the fix you are about to propose, the real question is what changed since then.
- **The error itself.** Read all of it, not only the line that matches a remedy you know. A table or comment
  that maps a symptom to one cause is a shortcut for the common case, not a diagnosis.

When you have checked it, **name the cause with what showed it, and the step's own costs**:

- ❌ *"Blocked: this session is not elevated. Restart Claude Code from an elevated terminal."*
- ✅ *"`docker ps` is refused. The project's container script says this account reaches Docker without an
  elevated session once its pipe-access step has run, and earlier sessions did. So the access was most likely
  lost, for example after a reboot. Re-running that step should fix it; it asks for elevation itself, through
  its own prompts. Restarting this whole session elevated isn't needed."*

The case is from a delivered NAV project. The ❌ was sent, and the user had to point at the script. The ✅ is
what reading that script and the session records would have produced.

When you cannot check it, **state the step as a condition, never as the cause**:

- ✅ *"`docker ps` is refused, and nothing I can open says how this account normally reaches Docker. If it
  usually needs an elevated session, restart Claude Code elevated. If it has pipe access that was lost, re-run
  the step that grants it. Do you know which this machine uses?"*

## An answer that says a fact is unknown

*"It can't be looked up"*, *"that isn't available"*, *"there's no way to tell"* — each is a question handed back to
the reader, and usually it follows one failed command. The failure is a fact about that command
(`no_fabrication`); the question is still open. Before you write it, look where this project has recorded the
fact before, and, for work said to be impossible here, at what this machine has:

- **What this session already read** *(0.261.0)*: the code, logs and files open in this conversation. On 2026-12-09 a
  session said *"I don't know yet"* about behaviour whose code it had read an hour earlier (S2026-12-09-7).
- **The facts list**, `docs/facts/MUST_KNOW.md` and `docs/facts/MORE.md`, where the project has one: search both by topic
  first (*The facts list*, below). No entry is not an answer: go on to the records.
- **The project's files and docs** — config, scripts, README, `docs/`, and its session notes (`docs/sessions/`)
  if it keeps them. **Open the records your search names**, not only their titles: on 2026-12-14 a session told its user
  that a test was not possible on that PC, while two session records its own search had listed that morning said the user held
  the certificate it needs.
- **The user's own documents outside the repository** (0.348.0), where a documents or artifact tool is loaded: search its list for the topic. A session said that a
  product had no onboarding; the user had written its spec there two days before.
- **The tool's own records for this project** — Claude Code keeps each project's session transcripts (`.jsonl`
  files) and its `memory/` folder under `~/.claude/projects/<this project's folder>/`; Copilot CLI keeps a
  folder per session under `~/.copilot/session-state/`, with the session's notes in its `plan.md` and `files/` (0.326.0); search only the
  folders whose `workspace.yaml` names this repository in `git_root` or `cwd`. **Search them for the fact** — the command that used it, the name, the setting — rather than
  reading them whole.
- **What this machine can reach**, when the claim is that *work* cannot be done here (*"needs a live system"*,
  *"no source"*, *"not answerable from this machine"*). That is a claim about capability: check it before you write
  it — the compilers and SDKs installed (`Get-Command`, `which`, the editor's extension folders), container and VM
  tooling, and sibling repositories on disk: their source and docs, never their session notes, transcripts or
  memory (the next bullet). Ask the user before reading one, as `cross_repo_guard` does for a path outside this
  repository. Split the work into its parts; a part one of those can reach is not blocked.
- **Never another project's transcripts or memory.** They are other work, often another client's, and
  `no_personal_data_recorded` applies to anything you copy out of them.

A fact found in a record is what was true then. Say where it came from and when, and check the live system when
the fact can change — an account, a credential, an installed version (`no_fabrication`) — unless it is production
(`production_is_read_only`): then say the fact is unverified. **Check that the record is
about the same system** — the same host and port, database or instance — not only the same kind of thing: a test
server's account says nothing about the one the app uses. A record that names no host or port (a default, an
environment variable) has not said which system it was; treat it as unknown until you know what those resolved to.
If nothing held it, say what you searched; that answer is honest and useful, and *"it can't be looked up"* is
neither. Either way, name the check that would settle it.

- ❌ *"The tool can't look up the superuser name."*
- ✅ *"Fifteen earlier session transcripts for this project connect with `-U postgres`, but all to throwaway test
  servers on their own ports, not the app's server on 5432 — so they don't settle it. Signing in to the app's
  server would, if it is not production: shall I try `postgres` there? The lookup command itself failed (exit 11); that is a separate
  problem worth fixing."*

The case is from a delivered project (2026-10-27). The ❌ was sent, with the agent's fallback value after it, and
the user had to point at the earlier sessions. Those sessions had used `postgres` on the agent's own test servers;
the app's server turned out to use the same name, which was confirmed only by signing in to it.

## Steps you hand the user *(0.261.0)*

*(Added in 0.261.0 — not part of the rule's former text.)* **The fourth trigger is handing the user steps of the task to
do themselves** — *"these steps are yours"*, a numbered list for them to click or run — whatever the wording, even with
no *"I can't"* in it. Before you write it, name for each step a tool that could do it, deferred tools included (load
them); a note or memory that says a tool cannot is history to re-check, not a limit. Then, for each step:

- **It touches production** (`production_is_read_only`): refused, never tried, offered or handed to anyone; lead with
  the sandbox or invented-data way, as that rule says.
- **It needs a yes first** — it leaves this machine, cannot be undone in one step, or stops a process you did not start
  (`discussion_first`): do not try it. Offer to do it in the question, *"I can create the company in the sandbox myself
  — go ahead?"*, and act on the answer.
- **It is the user's by rule or by their decision** — a password, a permission or elevation prompt, a payment, a sign-in,
  a step a project rule or a recorded decision gives them (*"the user runs plugin updates"*): hand it over as
  `write_for_the_reader`'s hand-off, the last thing in the reply.
- **A script the user will start is tried here first** (0.348.0), up to the step that only they can do, where that part needs no yes (above); else say
  that it was not tried.
- **Otherwise try it.** Hand over only what no tool reached, each with what you tried and the tool's answer.
- **A setup step that you ask for names the doubt it settles** (0.351.0): *"with test data in the sandbox I can see whether the posting
  is refused; without it that stays unverified"*. If you cannot name a doubt, do not ask for the step.
- **Check the answer where a tool can** (0.351.0). When the user answers with a fact about the system, or says that a step is done, and one
  read would show it, make that read before you build on the answer, never on production (`production_is_read_only`). If it shows something else, say what you read and where, and ask; do not
  say that they are wrong (`no_fabrication`). A preference or a decision is not checked: it is theirs.

- ❌ A company setup in a test sandbox was handed to the user on a three-week-old memory note that the browser tool
  could not upload a file; the upload tool was never loaded, and most of the steps needed no upload at all. The user
  asked *"why do you not do it?"* (2026-12-15).
- ✅ The same task: the agent loads the browser tools and checks that they reach the sandbox, then asks once whether to
  create the company and apply the packages itself; on a yes it does, tries the upload, and hands over only what
  failed, with the tool's error.

## The facts list (0.242.0)

What this project has and what a session keeps forgetting, in two committed files:

| File | Loaded | Holds |
|---|---|---|
| `docs/facts/MUST_KNOW.md` | every session, through `.claude/CLAUDE.md` (Copilot CLI from 1.0.115) | *must know* facts, at most 3 000 characters |
| `docs/facts/MORE.md` | never by itself: search it by topic | *useful* and *background* facts, and replaced ones |

**Neither exists until the first fact is recorded.** Create the one you need, with a `# Must know` or `# More facts` heading. **When you
create `MUST_KNOW.md`, check that `.claude/CLAUDE.md` has the line `@../docs/facts/MUST_KNOW.md`**: a project that kept its own
file may lack it, and then no session loads the list. Missing → tell the user and offer to add it. One fact is one entry:

```markdown
- **The test certificate for e-invoicing is installed on the maintainer's PC.** access · must know · current ·
  topics: certificate, e-invoice, test service · checked 2026-12-14, docs/sessions/2026-12-09-test-findings.md
```

- **Nothing stands between the bold statement and its marks.** More text goes in bullets indented under the entry (0.290.0): in one
  project text in between made Recallwright skip both facts in the file. **`checked` stays the last mark** (0.348.0): its source runs to the end of the marks, so plain
  text after it is read as part of the source.
- **Type:** access, decision, preference, lesson or state. **Importance:** *must know* only where a session without it would
  tell the user something false or redo finished work; else *useful* or *background*. **Status:** current or replaced.
- **Topics** are the words a later session would search for, in each language the project uses.
- **Checked** is the date and where it was seen: a file, or *the user, in session*.
- **Never a secret, never a person.** Say where a password, key or token is kept, not what it is; a role, not a name
  (`no_personal_data_recorded`). In a public repository, ask before recording what access exists.
- **A fact true on one PC says which, by its role** (*the maintainer's PC*, *the build server*), never by host name or login, and never as
  *this PC*, which means another one wherever else the entry is read. An entry that says access exists is not permission to use it:
  `production_is_read_only` and the confirmations other rules ask for still apply.

**Reading.** Leave *replaced* entries out, and read the more important first. **Where two current entries disagree, trust neither**: the newer
check is the likelier one, so check it, then mark the other replaced. An entry is what was true on its date: check one
that can change before you rely on it, and update its date when you did.

**A fact about another PC is not outdated because this PC differs** (0.293.0): a path, a setting, an installed tool. Before you correct it, mark it
replaced or renew its date, settle which PC it describes: by the role it names; where it names none, by its source and the commit that
added it; else ask the user, also when you cannot tell whether this PC is the one named. One person's two PCs need two roles (*the maintainer's
laptop*, *the maintainer's desktop*). Another PC's fact stays as it is, unchecked from here, and this PC's gets an entry of its own. Two entries about
two PCs do not disagree. Once you know, add the role where it was missing. On 2026-12-22 a Recallwright session recorded another PC's facts as outdated, then
had to correct its own commit.

**Recording.** A correction from the user is recorded at once, with no further question except the public-repository one
above. A fact you learned yourself is proposed at `/shutdown` with the other findings. Both follow `branch_before_edit`: on a
protected branch with no other change to make, hold a correction as a `/note` entry, which that rule allows there (`<git
dir>/pending-notes.md`), with the old statement, the new one and the documents still to fix. `/shutdown` picks it up, and a
compaction or a closed session does not lose it. Say that it is held.

**After a correction, fix what says otherwise.** Search the project's documents for the old statement by its topic words, and
correct each living one (a requirement, a README, a memory note) in the same change. **History stays as it is**: session
records, changelog entries, closed tracker items, decision records and dated designs say what was known that day. **For a generated
document** (a roadmap, a system map) fix its source and regenerate it; a hand edit is lost. In a tracker, add to the open item. An old entry moves to `MORE.md` as *replaced*, with what
replaced it. Report the documents you changed, and any you were not sure about. A document another team or customer owns is
reported, not edited.

**`MUST_KNOW.md` over 3 000 characters** → move its least important entries to `MORE.md`, and say which.

## What this does NOT fire on

Three kinds of question are not requests for a fact, so the test never reaches them:

1. **The problem or the direction** — *"What are you trying to solve?"* · *"Which of these two shapes do you
   want?"* `discussion_first` asks these **first, before you research anything**; nothing here delays them.
2. **Permission** — a merge approval (`pr_merge_approval`), a change to state shared beyond this repository
   (`external_tool_state_change`), a production-signalled target (`production_is_read_only`, which takes no yes),
   anything outward-facing or hard to reverse (`discussion_first`'s outward-facing clause). **Reading the code never
   substitutes for a confirmation.** A step you hand the user to get past a failure is not a request for
   permission: checking its cause is this rule's job, and any confirmation the step needs is still asked for.
3. **A decision, a preference or a priority only that person can make** — what the business wants, what it
   will pay for, when it wants it. No source predicts it.

**For a question, the boundary is what it asks FOR — a fact, versus a decision, a preference or permission** —
never who it is addressed to.

## Two more that survive, and how to ask them

Fact requests where you looked and nothing you can open holds the answer:

- **Data in their system that you cannot reach** — setup rows, configuration, master data (an export contains
  no rows). **First ask what the answer would change;** if nothing, drop the question. **Production or client data for
  development, design, testing or diagnosis is never requested** (`production_is_read_only`): invent the data, design
  so it does not matter, or let the user decide. Work done for that client asks the client, never by SQL on production. From a non-production source you can reach, run the query yourself;
  otherwise ask for a named extract — *"these five columns of that table"* — not an open question.
  - *(0.226.1.)* **A fact you could read yourself only through a step the user takes at the PC** (a UAC prompt, a
    sign-in) is data you cannot reach: if every answer leads to the same next step, skip the step and say why.
    ❌ A BE-terna Retail session paused ticket BT-217 (2026-12-04) to read a server setting through an elevated
    `docker` command; by that project's report the user accepted three UAC prompts. The fix that merged, and its
    test, hold on any server whatever the setting, so the answer changed nothing. ✅ *"Reading the setting needs an
    elevated `docker` command and your UAC prompt. The fix and its test hold whatever its value, so I'll skip it."*
  - A value fixed by law or a technical specification is **not theirs to confirm** — look it up. A setting you
    need only to **test** is test preparation — set it yourself and say what you set.
- **Behaviour or intent that nothing we hold records** — what a regulator's validator actually accepts, what a
  vendor plans to ship next quarter, an error string nobody has captured.

Anything else is ours.

## Split the question before you ask it

Most questions that feel unanswerable are **partly** answerable — usually the larger part. Answer that part,
ask only the remainder, and **say what you established**.

- ❌ *"Does the vendor interface support the new reporting calls?"*
- ✅ *"The collection call exists and we already invoke it — here is the method and its arguments. What we
  cannot see is whether the submit call also performs the other record-keeping step. That is the question."*

**Apply it hardest where the question leaves the team** — a document that reaches a client, a vendor or a
regulator costs them an investigation, arrives days later, and cannot be taken back once sent.

*Rationale and neighbouring rules: `docs/rules-rationale/answer_before_you_ask.md`.*
