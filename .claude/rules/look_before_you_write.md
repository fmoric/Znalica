---
paths:
  - "**"
---

# Look Before You Write

## Rule

Before you write a **literal** or a **block of code**, find what already reads or does it, and use that. With nothing
to reuse, write **one** copy.

## Test 1 — is this literal a constant, config, or per-install?

Ask of every literal: **if two installs existed on one machine, or this value changed, what breaks?**

- **Correctly a constant** — two installs want the same value forever: write the literal.
- **Should read config** — it varies by environment, but installs do not fight over it: **call the reader that
  already reads it, never re-derive it**; if none does, create the one read here, not the literal.
- **Must be per-install** — a key in a namespace outside this process (an OS service registry, a shared config
  file's top-level key, a path a second install would claim), so two installs **collide**: derive it per install.
  That is a design change — **stop and discuss** first (`discussion_first`).

For config, "nothing reads it yet" is no reason to hardcode: that is when the reader gets created. **A path is a literal too**,
a folder name in an up-and-back-down path included; prefer the path relative to the file's own location.

## Test 2 — does this code already exist?

Before writing a function, helper, or block, **search the codebase for it.** It exists → call it; half exists → extend
it; write a new one only when you looked and it is absent. **A document for the user counts too:** find the project's document template,
converter or header convention and write through it. **A new tracker item too:** search the tracker first.

**Search your own change too:** the likeliest near-copy is your own, so re-read what this change already added.

**Before you propose building a tool, a component or a test double, search for a ready-made one** as
`answer_before_you_ask` says, and say where.
*"Nothing in `src/`"* is not *"nothing exists"*: build only what that leaves absent.

## Test 3 — nothing to reuse, so write the ONE copy

Count the callers. **One**: write it plainly where it is used, with no abstraction; a predicted second caller is not a
caller. **Two or more** (a second call site, *or a second copy inside your own change*): extract it to one place that
all of them call.
