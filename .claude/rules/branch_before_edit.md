---
paths:
  - "**"
---

# Branch Before Edit

## Rule

Before the first file change in any response — **by any means, using any tool** — verify the current branch
is **not** a protected branch (typically `main`/`master`, or the repo's declared primary). If it is, create a
feature branch first — exceptions below — then write. Already on a feature branch → proceed. (Not a git
repository → does not apply.) **Check it every time, never from memory:** after a merge the working copy may be
on the protected branch, or on a feature branch that no longer exists upstream. Switching branches and
fast-forwarding one from upstream (`git switch`, `git pull --ff-only`) author nothing and do not fire it.

**The `shutdown` skill** writes its record files in a temporary worktree on its own feature branch, which meets
this rule; a write in the session's own checkout still needs one.

**The `note` skill's held notes.** On a protected branch it writes to `pending-notes.md` in the git directory
(`git rev-parse --git-common-dir`), never into the working tree. That file is exempt, and so is the data folder below;
any other write still needs a feature branch.

**A packet's data folder.** A write confined to the folder your packet's instructions name as its gitignored data
home (ticket material, client files) needs no branch, because an ordinary commit never includes it. Confirm with
`git check-ignore -q <folder>/<file>` on the file you will write, before the first such write (exit 0: ignored).

**The trigger is the effect, not the tool name:** *"does this call write, create, replace, rename or delete a file on
disk?"* Check before the **first** such call: built-in edit/write tools, shell commands (`mv`, `cp`, `sed -i`, `>`,
`tee`, `touch`), and **an MCP server's write tools**, a code-navigation server's editing tools included (symbol
replace/insert, memory writes); one that writes into another checkout than yours: use Edit/Write.

Read-only calls never trigger it: reads, searches, symbol lookups, `git status`, `--help`. **If you are
unsure whether a tool writes, read its description before calling it, not after.**
