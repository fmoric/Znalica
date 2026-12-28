---
paths:
  - "**"
---

# Documentation Standards

## Where docs live

For documentation *you* write; not an audit of what is already on disk. Technical documentation goes in `docs/`, user
manuals in `docs/manuals/`, and nothing **new** in the project root (except `README.md`).

**For a root file, ask what breaks if it moves.** Something does (other instructions or tooling read it from that path)
→ leave it there; updating or regenerating it in place is fine. Nothing does, and you are creating or tidying → it
goes in `docs/`, even if an earlier session put it in the root.

## Keeping docs correct

Update docs, docstrings, comments, type hints and examples in the **same** pass as the change (tests: the testing rule).
