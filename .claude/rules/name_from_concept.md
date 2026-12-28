---
paths:
  - "**"
---

# Name a New Artifact From the Concept, Not the Identifier That Spawned It

## Rule

When you create a **new named artifact that outlives the code around it** — a database field or column, an
enum value, a config key, a class/interface/type, a UI label, a permission set — **derive its name from what
it represents in the domain**, not from the procedure, variable, or call site that happens to spawn it.

**Trigger:** the name carries a word from the identifier you were just editing. **Stop and check**; it is not a verdict
(`Customer Email` from `customerEmail` is fine): say in one sentence what the thing **is** to someone who never sees
the code, and name it from that. A carried word is an accident when it describes a **neighbouring action**, not the
thing itself.

## When this fires

When you **improvise a name during implementation**. When a spec names the thing, use that name. A new domain artifact
with no design decision behind it signals skipped design: where the packet has a design step (an architect or technical
spec), prefer routing it back there.
