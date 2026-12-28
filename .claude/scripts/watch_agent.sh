#!/usr/bin/env bash
# Watches a background agent that writes on a branch, and exits when the main session should look (Claude Code).
# Started by the main session in the background, so that its exit wakes the session. It changes nothing.
#
#   bash .claude/scripts/watch_agent.sh <worktree> <branch> [budget minutes, 60] [run log folder, ""] [t0, ""] [folder ...]
#
# <run log folder> is relative to the worktree. <t0> is the number after ARMED from this task's first watcher. Each <folder> is
# one more place the agent writes in (a scratch or notes folder), relative to the worktree or absolute (0.302.0).
# It prints ARMED <t0>, then one wake word with the task's minutes, then what to do about it. The instructions are
# printed here, not kept in CLAUDE.md, so that they arrive when they are needed. Reasons: AGENT-WATCHER.md beside it.
# WATCH_TICK (seconds between looks, 30) and WATCH_STALL (quiet looks before STALLED, 20) are for the tests.

d=$1; b=$2; m=${3:-60}; l=$4; t0=$5; tick=${WATCH_TICK:-30}; stall=${WATCH_STALL:-20}
[ $# -gt 5 ] && { shift 5; more=("$@"); } || more=()

case "$m" in ""|0*|*[!0-9]*|??????*) echo "NOBUDGET $m: give the budget in whole minutes, above 0, at most 5 digits."; exit 1;; esac
# A skipped or wrong t0 would start the task's budget again without a word, so it stops here instead.
case "$t0" in *[!0-9]*) echo "BADT0 $t0: give the number after ARMED. For a new task leave it out, or pass \"\" when folders follow."; exit 1;; esac
if [ -z "$t0" ]; then
  case "$l" in *[!0-9]*) ;; ?????????*)
    echo "BADT0: the run log folder is \"$l\", which looks like t0. With no log folder, pass \"\" before t0; a folder of that name is written ./$l."; exit 1;; esac
  t0=$(date +%s)
fi
[ -n "$d" ] && git -C "$d" rev-parse --git-dir >/dev/null 2>&1 || { echo "NOREPO $d: not a git worktree."; exit 1; }
t1=$(date +%s)   # a commit made from now on is new
h=$(git -C "$d" rev-parse -q --verify "$b") || { echo "NOBRANCH $b: arm it once the branch exists."; exit 1; }
w0=$(git -C "$d" rev-parse -q --verify HEAD); gd=$(git -C "$d" rev-parse --absolute-git-dir)
d=$(CDPATH= cd -- "$d" && pwd)   # one spelling of the path: its folder name is matched in the run register
[ -z "$l" ] || [ -e "$d/$l" ] || echo "NOTE no $l in $d yet: until it exists, a long test run reads as STALLED."
# Each extra folder is read whole at every look, so one that holds a drive or the home folder is refused.
home=$(cd ~ 2>/dev/null && pwd -P)
for i in "${!more[@]}"; do
  x=${more[$i]}; [ -n "$x" ] || { unset "more[$i]"; continue; }
  case "$x" in *[!0-9]*) ;; ?????????*) echo "BADT0: the folder \"$x\" looks like t0, which goes before the folders. A folder of that name is written ./$x."; exit 1;; esac
  case "$x" in [A-Za-z]:) x=$x/;; esac
  case "$x" in /*) ;; [A-Za-z]:*|\\\\*) x=$(cygpath -u "$x" 2>/dev/null || printf '%s' "$x");; *) x=$d/$x;; esac
  if [ -d "$x" ]; then
    x=$(CDPATH= cd -- "$x" 2>/dev/null && pwd -P) || { echo "BADFOLDER ${more[$i]}: it cannot be opened."; exit 1; }
    wide=; case "$x" in /|/[A-Za-z]|/mnt/[A-Za-z]|/cygdrive/[A-Za-z]) wide=1;; //*/*/*) ;; //*) wide=1;; esac
    p=$home; while [ -n "$p" ]; do [ "$x" -ef "$p" ] && wide=1; p=${p%/*}; done   # the same folder in any spelling
    [ -z "$wide" ] || { echo "BADFOLDER ${more[$i]}: too wide to read every $tick seconds. Name the folder the agent writes in."; exit 1; }
  else echo "NOTE no folder ${more[$i]} yet: until it exists, work there is not seen."; fi
  more[$i]=$x
done
find . -maxdepth 0 -printf '' 2>/dev/null && list=(-printf '%p %s %T@\n') || list=(-exec ls -ld {} +)
files() { find "$1" \( -name .git -o -name node_modules \) -prune -o -type f "${list[@]}"; }
for x in "${more[@]}"; do
  k=$(files "$x" 2>/dev/null | head -n 5001 | wc -l)
  [ "$k" -le 5000 ] || echo "NOTE $x holds over 5000 files, read at every look: name a narrower folder if you can."
done
reg=${RUN_REGISTER_DIR:-$TEMP/agent_runs}; reg=$(cygpath -u "$reg" 2>/dev/null || printf '%s' "$reg")

# Everything the agent can change without a commit: the tree, new files' content, the run log's size, the extra folders' files.
sig() {
  { git -C "$d" --no-optional-locks status --porcelain -uall; git -C "$d" --no-optional-locks diff HEAD
    git -C "$d" ls-files -oz --exclude-standard | (cd "$d" && xargs -0r git hash-object --)
    [ -z "$l" ] || ls -l "$d/$l"
    for x in "${more[@]}"; do files "$x"; done; } 2>/dev/null | git hash-object --stdin
}
# A run of this folder's name waiting its turn in the run register (an entry of the last 61 minutes) is progress.
queued() {
  find "$reg" -maxdepth 1 -name "*.json" -mmin -61 -exec cat {} + 2>/dev/null |
    grep -iF "\"project\":\"${d##*/}\"," | grep -qF '"state":"waiting"'
}
wake() {
  echo "$1 at $(( ($(date +%s) - t0) / 60 )) of $m min"
  on=; [ "${1%% *}" = GONE ] || on=$(git -C "$d" symbolic-ref -q --short HEAD 2>/dev/null)
  [ -z "$on" ] || [ "$on" = "$b" ] || [ "$b" = HEAD ] || echo "The worktree is on branch $on, not $b. If the agent moved its work there, read $on where <branch> is meant and re-arm with it."
  [ -z "$also" ] || echo "$also"
  echo "Agent already reported? Then this wake is stale: say so in one line and do not re-arm."
  cat
  [ "${1%% *}" = GONE ] || cat <<'EOT'
IS IT DONE? The task's final commit is there, rebased (`git fetch`, then `git merge-base --is-ancestor origin/<default
branch> <branch>` succeeds), and the developer reported its pre-check on it passed or not run (hand-off-a-change, step 2):
hand it to its reviewer and re-arm, so an overrunning suite run still wakes you. Pre-check still running: re-arm. Take a
run over only as AGENTS.md, Delegating to an agent, says.
EOT
  echo "If you re-arm: the same command with t0 $t0. Tell the user in one line when the budget grows or a follow-up brief starts: minutes so far, first budget, new limit."
  exit 0
}

# The agent may switch the worktree to a branch of its own, so its HEAD is followed beside the named branch. A commit there is
# the agent's when it is dated after the start, no rebase is under way, and no other branch holds it (one cut from a newer main).
mine() {
  [ -d "$gd/rebase-merge" ] || [ -d "$gd/rebase-apply" ] && return 1
  [ "$(git -C "$d" log -1 --format=%ct "$1" 2>/dev/null || echo 0)" -ge "$t1" ] || return 1
  o=$(git -C "$d" symbolic-ref -q --short HEAD 2>/dev/null)
  while read -r r; do
    case "$r" in ""|"refs/heads/$o"|refs/remotes/*/"$o"|refs/remotes/*/HEAD) ;; *) return 1;; esac
  done <<<"$(git -C "$d" for-each-ref --contains "$1" --format='%(refname)' refs/heads refs/remotes 2>/dev/null)"
}
# Is there a new commit now? On the named branch any move counts but one back to an older commit of its own.
landed() {
  [ "$b" != HEAD ] && [ "$c" != "$h" ] && ! git -C "$d" merge-base --is-ancestor "$c" "$h" 2>/dev/null && return 0
  [ -n "$own" ] || return 1
  r=$(git -C "$d" for-each-ref --contains "$own" --format='%(refname:short)' refs/heads 2>/dev/null | head -n 3 | tr '\n' ' ')
  [ -n "$r" ] || [ "$own" = "$w" ] || return 1   # reset away
  also="The new commit ${own:0:9} is on: ${r:-no branch, a detached HEAD}"
}
s=$(sig); w=$w0; c=$h; n=0; g=0; own=; also=
echo "ARMED $t0"
while :; do
  sleep "$tick"; t=$(sig)
  [ $(($(date +%s) - t0)) -ge $((m * 60)) ] && wake TIMELIMIT <<'EOT'
The task's budget is used up; commits may still be landing. Follow AGENTS.md, Delegating to an agent: read the run's
log, ask the agent what blocks it, and tell the user in one line before anything runs again. A re-arm needs a budget above the minutes so far, or it fires again at once.
EOT
  # A removed worktree inside another repository still answers, with that repository's folder.
  [ "$(git -C "$d" rev-parse --absolute-git-dir 2>/dev/null)" = "$gd" ] || {
    g=$((g+1)); [ "$g" -ge 2 ] && wake "GONE $b" <<'EOT'
The worktree could not be read twice running. Look at `git worktree list`, tell the user, and re-arm only if it is there.
EOT
    continue; }
  g=0
  if [ "$t" != "$s" ]; then s=$t; n=0; elif queued; then n=0; else n=$((n+1)); fi
  k=$(git -C "$d" rev-parse -q --verify HEAD 2>/dev/null) || k=$w   # a new orphan branch has no commit yet
  if [ "$k" != "$w" ]; then w=$k; n=0; fi
  [ "$w" = "$w0" ] || [ "$w" = "$own" ] || { mine "$w" && own=$w; }
  k=$(git -C "$d" rev-parse -q --verify "$b" 2>/dev/null) || k=$c   # the start branch was deleted or renamed: HEAD is enough
  if [ "$k" != "$c" ]; then c=$k; n=0; fi
  [ "$n" -ge 4 ] && landed && wake COMMIT <<'EOT'
New commits landed and nothing has changed for 2 minutes. More commits to come: re-arm.
EOT
  [ "$n" -ge "$stall" ] && wake STALLED <<'EOT'
No commit, file or run-log change for 10 minutes. Check the branch first (IS IT DONE, below). Not done, and the agent writes in
a folder this watcher was not given: re-arm with that folder after t0. Otherwise:
1. First STALLED: send the agent a one-line status ask (SendMessage), tell the user what the branch shows, re-arm. An
   agent that is reading changes no files, but answers at its next tool call: tell the user it is reading, not stalled.
2. STALLED again with no answer: look for a live process of the agent's, from PowerShell (Git Bash's ps misses them):
   Get-CimInstance Win32_Process -Filter "Name='python.exe' OR Name='uv.exe' OR Name='dotnet.exe' OR Name='pwsh.exe'" |
     Select-Object ProcessId,Name,CreationDate,CommandLine
   Add the run's own tool names; leave out node (Claude Code) and the watchers' bash and git. Any that started after the
   agent counts as possibly its run.
   - None at all: the tool call hung. Stop the agent (TaskStop) and resume it with a SendMessage yourself; it goes on
     from its transcript, uncommitted edits included. Re-arm, and tell the user in one line what you did and why.
   - Its run is alive: a slow run, not a hang. Tell the user and re-arm; stopping it is the user's word.
   - Some you cannot tie to the agent or rule out: tell the user and re-arm.
EOT
done
