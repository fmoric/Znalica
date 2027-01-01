# Pull requests on Azure DevOps — the `az` form of the skills' `gh` commands

*(Added in 0.311.0.)* The skills name GitHub's `gh`. This file gives the Azure DevOps command for each, and nothing else changes: the
merge gate, the hold and the cleanup stay as `pr-merge-approval` says.

**Tested 2026-12-26 with `az` 2.88.0 and its `azure-devops` extension 1.0.6:** the commands that read, on one live repository. **The
commands that write (create, update, complete) were read from the tool's help and code, never run:** after each one, read the pull
request again and report what it says.

## Does this file apply?

Read the address of the remote the branch is pushed to (`git remote get-url <remote>`). It holds `dev.azure.com` or
`visualstudio.com` → yes. Any other host, or no remote → no: say which it is. An Azure DevOps Server on the company's own machine is
not covered.

**`az` missing, not signed in, or an error → the check did not run.** Never report it as *no pull requests* or *not merged*, and
delete nothing on it. The user installs (`az extension add --name azure-devops`) and signs in (`az login`), not you.

## Read

Run these inside the repository: `az` finds the organisation, project and repository from the remote.

| `gh` in the skills | Azure DevOps |
|---|---|
| `gh pr view <n>` | `az repos pr show --id <n> --query "{project:repository.project.name,repo:repository.name,status:status,draft:isDraft,auto:autoCompleteSetBy.displayName,bypass:completionOptions.bypassPolicy,head:lastMergeSourceCommit.commitId,source:sourceRefName,base:targetRefName,body:description}"` |
| `gh pr list --head <branch> --state all` | `az repos pr list --source-branch <branch> --status all --query "[].{id:pullRequestId,project:repository.project.name,repo:repository.name,status:status,head:lastMergeSourceCommit.commitId}"` |
| `gh pr list --base <branch>` | `az repos pr list --target-branch <branch> --status active`, same `--query` |
| `gh pr list --state open` / `merged` | `--status active` / `completed` |
| `gh pr list --author @me` | `az repos pr list --creator me --status active` |
| `-R <owner/repo>`, another repository | `show`: `--detect false --org https://dev.azure.com/<org>`. `list`: that, and `--project <project> --repository <repository>` |

| Field or state in the skills | Azure DevOps |
|---|---|
| `MERGED` · `OPEN` · `CLOSED` | `completed` · `active` · `abandoned` |
| `headRefOid` | `lastMergeSourceCommit.commitId` |
| `baseRefName` | `targetRefName`, written `refs/heads/<branch>` |
| `isDraft` · `body` | `isDraft` · `description` |

- **Check `project` and `repo` in every answer, before you use it.** A pull request number is unique in the whole organisation, not in the repository, so `show` and
  `update` reach any repository's: *"merge 818"* may name another project's. Not this repository's → stop and ask.
- **`list` can answer for the wrong place.** Where `az` cannot read the repository from the remote it goes on with its configured defaults, if there are any: the answer is
  then an empty list with exit 0, or another project's pull requests. An empty list proves nothing until the same command with
  `--status all` and no branch has shown this repository's pull requests; none there either → say so, and treat it as no answer.
- **`list` without `--status` shows active ones only.**

## Write

Each needs the same word from the user as its `gh` form. **Run `show <n>` first, every time:** `update` checks neither the project nor the repository.
`auto` or `bypass` set → stop and ask before `--draft false` or completing: publishing may let auto-complete land it, and completing sends a stored bypass again.

**Put a description in a file, never on the command line.** Write it with your file tool as UTF-8, outside the repository, and pass `--description "@<whole path>"`, in quotes.
On Windows, PowerShell starts `az` through a `.cmd` file: there a line break inside a value drops every option after it (`--draft true` too), `&` can run the rest as a
command, and `%NAME%` is replaced. Keep `"`, `&`, `%` and line breaks out of `--title` as well.

| `gh` in the skills | Azure DevOps |
|---|---|
| `gh pr create` | `az repos pr create --source-branch <branch> --target-branch <primary> --title "<title>" --description "@<file>"`; `--draft true` for a draft. Without a title or description it takes them from the commit when there is only one |
| `gh pr ready <n>` · `--undo` | `az repos pr update --id <n> --draft false` · `--draft true` |
| `gh pr edit <n> --body-file` | `az repos pr update --id <n> --description "@<file>"`. It replaces the whole text, so the file holds the old one, read with `show`, and the new line. Read it back after |
| `gh pr merge <n> --squash` | `az repos pr update --id <n> --status completed --squash true --delete-source-branch false`: the source branch stays, and the skill's step 5 decides whether it goes |
| retarget a stacked pull request | no option for it in `az repos pr update`: ask the user to change the target in the web page |

- **A landing by another name:** `--auto-complete true` and `--bypass-policy true`, on `create` too. The merge gate covers both, and
  a bypass needs the user's word for the bypass itself.
- **`--status completed` asks for the merge; it does not prove it.** Read `show` again: only `completed` is merged. Still `active` → a
  policy or a conflict may hold it: report it and clean up nothing.
- **Where the git guard is on**, it refuses completing, auto-complete, a bypass and votes, and has its own demands on `create`
  (`.claude/scripts/GIT-GUARD.md`): the landing is the user's, in the web page. It reads the command, not the file: give a work item as `--work-items <id>`, and another
  system's ticket link as a second value after the file (`--description "@<file>" "<link>"`).
