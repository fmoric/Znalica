---
name: system-map
description: Use when the system map is missing or stale, or after a change that moves structure — maps components or business processes into Markdown, system-map.json and an HTML page.
---

# System Map

A map an agent reads at the start of a session saves it re-learning the system every time; a page a person
can click through shows them the same thing; a JSON copy lets an agent or a tool ask "what depends on X?"
exactly. **A map that is wrong is worse than none**, so it states what it could not see, and it never claims
a link nobody read.

**A script writes the three files; you never write or edit them by hand** (0.291.0). It reads Python imports itself. For any
other language, and for specs and documents, you read the links and keep them in the notes file.

## 1 — Find what already exists

1. **The project's own generator**: a script outside `.claude/scripts/docgen/` that `AGENTS.md` names, or that writes the map from notes beside it. Run its staleness
   check if it has one, regenerate, report, stop. It stays; do not replace it with this skill's script, and edit its notes, never its
   output. If it writes no `system-map.json`, offer to extend it to §6's core, and until then report the JSON as missing.
2. **`docs/system-map-notes.toml`** → the script is in use here: §2.
3. **Neither** → first use: §3. An earlier map (`docs/**/system-map*`, or the path `AGENTS.md` names) is its starting point.

**The script needs Python 3.11 or later** and nothing else, whatever the project is written in. Find one: `python --version`, then
`python3 --version`, then `py -3 --version` on Windows, and use that name in every command below. None → the map was **not run**: say
*"not run: no Python 3.11 or later"*, leave the files as they are, and do not write them by hand instead.

## 2 — Update it

```
python .claude/scripts/docgen/generate_docs.py map
python .claude/scripts/docgen/generate_docs.py map --check
```

The first writes the Markdown, the JSON and the page together, or says *already current* and writes nothing. The second writes
nothing: exit 0 is current, **1 is stale** (it names the stale files, and the components and links that came or went), and **2 means it could not judge**
(source that does not parse, notes that name something that is gone), which is never reported as current. A line or reference count that
moved does not make the map stale; the next run writes it. `--root <folder>` names another project.

1. **Run `--check` and read what it prints.** Exit 0 can still come with work for you:
   - **files changed since their links were read** → the script cannot tell whether a hand-kept link still holds. Read those components
     again (§5) and correct their entries. **`read_at` can only name a commit that already holds what you read**, so in a change
     not committed yet leave it, and report the warning as expected; set it after the merge, to the commit on the main branch. Move the
     one at the top when you have read every component the warning lists; otherwise give each one you read its own `read_at`;
   - **files under `roots` that no component holds** → a new part of the project: add it to a component, or give it one. This is the
     only sign of a new part in a language the script does not read, and it needs `roots` (§4);
   - **imports that look like the project's own and name no module** → a link may be missing: correct `root`, or keep that link by hand;
   - **imports read as a module of the project, which the source does not prove**, or **read as an installed library, though the project
     has a file of that name** → look which it is. A library named in `pyproject.toml` or `requirements*.txt` counts as installed; a link
     the script then misses is kept by hand;
   - **Python files under no `[[python]]`** → their imports are not read: add a root for them, or say why not in `cannot_see`;
   - **no purpose line** → write one, after reading the component;
   - **a path in a section that no file has** → that text is out of date.
2. Correct the notes, run the first command, then `--check` again.
3. **Read the sections you keep by hand** (runtime view, flows, entry points) against the change that brought you here. The script checks
   file paths in them, not whether they are true, and not the names of code.

**A merge conflict in a generated file** is resolved by taking either side and running the script again.

**Where to commit it:** with the work, where `AGENTS.md` says to rebuild it with each change, or with the other lists on one branch at the session's end, never in a pull request for the map
alone while other work goes on (`pr-merge-approval`, *List changes ride with the work*).

## 3 — First use in a project

1. **Write the first notes file**: `python .claude/scripts/docgen/generate_docs.py map --start`. Its options are `--python <folder>`
   (repeatable: a package, or a folder of single modules; `--python none` to keep every link by hand) and
   `--output docs/reference/map` (the path without its ending), **which an earlier map anywhere other than `docs/system-map.*` needs**, or
   it is not found. It carries over an earlier `system-map.json`: ids, purposes, paths, links, tests, specs and interfaces. From the
   Markdown it carries over the sections with no place in the JSON, word for word. **An earlier map with no JSON**: its component
   table is not carried over, so write its components into the notes (§4), then delete the old `.md` and `.html`. The
   script does not replace a file it did not write, except the map `--start` carried over (`carried_over` in the notes).
2. **Read what it says, then the notes file once, whole:**
   - links the earlier map had between Python components and no import shows are now kept by hand: remove each that is wrong, keep one that is real
     (a program started by name, a file both use);
   - what it names as left out or not carried over: put what matters in a section;
   - a section that repeats what the script writes, such as a second table of components: remove it, it would never be updated;
   - old sentences about how the earlier map was made, which are no longer true.
3. **No earlier map** → the notes hold the Python folders it found, or an empty example. Write the components (§4, §5).
4. Run the script, and **compare with the earlier map** (`git diff`): no component lost, and every link that differs explained by the source.
5. **Add one line to `AGENTS.md`** (with the change, in the same review), so every session runs it with the change that needs it.
   `/shutdown` and `/housekeeping` only report a stale map:

   > After a change that moves structure, or to `docs/system-map-notes.toml`, run `python .claude/scripts/docgen/generate_docs.py map`
   > and commit `docs/system-map.md`, `docs/system-map.json` and `docs/system-map.html` with it.

   Use the real paths. Where the project has a test suite in CI, offer (do not add unasked) a test that runs `--check`. In a
   checkout without the full history it still judges the map, but cannot say which hand-kept links are old.

## 4 — The notes file, `docs/system-map-notes.toml`

A misspelt field, a path that is not there and a link to no component are errors, not ignored.

| Field | Holds |
|---|---|
| `project`, `output` | the name; the three files' path without its ending |
| `read_at` | the commit at which the hand-kept links were last read, by its digits, never a branch name. Name one that stays: after a squash merge, the one on the main branch |
| `read_with` | the tools you read those links with. A count from text search alone is a weaker claim, and the reader must be able to tell |
| `roots` | the folders the map covers. **Set it wherever components are kept by hand**: without it, a new file that no component holds is not reported |
| `cannot_see` | what this reading missed: events raised by a platform, calls by name or number, anything outside the repository. Always fill it for a language the script does not read |
| `[[python]]` | `root` (a package, a folder of single modules, or `.` for the project's top) and `tests` (folders). Files named `test_*.py` or `*_test.py` are tests wherever they are. Each module becomes a component by itself, with its import name less the package's own as `id` (`shop.tools.money` → `tools.money`) |
| `[[component]]` | `id` and `purpose` (one line, plain language), and optionally `title`, `kind` (`process` for a business process), `parent`, `tested_by`, `implements`, `spec` (a list of `{ path, status }`), its own `read_at`. **For a Python module** give only what the source does not say. **For anything else** also `paths`: files, folders or patterns such as `articles/*.md`. Python files in `paths` make one component of several modules |
| `[component.depends_on]` | after its component: another component's id = the number of references, or `"not counted"`. An id with a dot goes in quotes. A link the script reads itself is not repeated here |
| `[[interface]]` | `id` and `path`, for a language the script does not read |
| `[[section]]` | `title` and `text` (Markdown), in the order they appear. One with the title of a section the script writes (*What this map cannot see*, *Components*, *Dependency direction*, *Interfaces and their implementers*) adds its text there; *How to use this map* replaces it |

- **An allowed direction** (an import linter, layer rules) goes in a section titled *Dependency direction*, beside the actual one.
- **An interface that nothing implements is a finding.** In Python, a class can satisfy a `Protocol` without naming it, so check first.

## 5 — What you read and write yourself

**Decide what the project maps.** Code → its components, whatever unit it is organised by. Specs and processes with no code → the
business processes, the specs that cover each (`paths`), and the hand-offs between them, where the number is how many specs state it. Both → map
the code, and name each component's specs.

**Read structure first**, with the structural tools this session has before text search: a code-navigation server, a language server, a
call-graph tool, matched by what they do, not by name. Text search finds names, not which object a reference resolves to. A
dependency you could not resolve goes in `cannot_see`, not in a link. For processes, a link is one a spec states, never one inferred.

**Write these sections** as `[[section]]`:

1. **Runtime view: what runs where.** Required when the code runs in more than one process, thread or device; otherwise one line: *single
   process, no runtime view*. A dependency graph shows what imports what; it cannot show that one thread writes the
   database while another talks to an outside service. One table per place (in the program · on the machine · outside it): each part with
   what it does, its code, its **status (built · planned)** and the spec that decides it; then *what talks to what*: from, to, how, status.
   **Check every code name in it against the source.** A planned part is marked planned and is never a component or a dependency.
2. **Main flows** — the few paths that matter most, each step naming a real component and, where it matters, the thread it runs on. Where a spec fixes the order, cite it and say the
   order is binding.
3. **Entry points and integrations** — what calls in from outside, and what this calls out to.

## 6 — `system-map.json`, for another tool or project to read

**This core is fixed by the template**, so any two delivered projects can read each other; the script writes it, and a project's own
generator may add fields, never change the meaning of these:

- top level: `schema` (integer; this is `1`), `project`, `commit`, `generated` (date), `roots`, `read_with`, `cannot_see`, `components`;
  optionally `interfaces`;
- each component (or process): `id`, `title`, `kind` (`component` or `process`), `purpose`, `paths`, `depends_on` (a list of `{id, refs}`:
  `refs` is the reference count, `null` where nobody counted, or for a process the number of specs that state the hand-off); optionally
  `parent` (an `id`), `tested_by` (paths), `specs` (a list of `{path, status}`), `implements` (interface `id`s);
- each interface: `id`, `path`. One that no component `implements` stays listed.

**`used_by` is not stored**: it is `depends_on` read backwards, and a file that holds both can disagree with itself. `commit` is
the last commit that had changed the map's sources when the files were written. With `uncommitted_changes` true, the change itself came
after it, usually in the commit that carries the map; that is expected. Whether the map still fits is what `--check` says. A change to the core bumps `schema`; tell
anyone known to read the file before it lands.

**What a project's own generator must hold to** is at the end of the `roadmap` skill, before its report.

## Report

Say where the map was written, or that it was already current or **not run** and why; the counts the command prints (components, links read
from the source, links kept by hand); what `--check` said last; each warning and what you did about it; which components you read
again and with which tools, since *"0 links unresolved"* from text search alone is not the same claim as from a language server; and
how many code names of the runtime view you checked. If you moved `read_at`, name the components you read for it.
