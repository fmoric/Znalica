#!/usr/bin/env bash
# Watches a background agent that writes on a branch, and exits when the main session should look (Claude Code).
# Started by the main session in the background, so that its exit wakes the session. It changes nothing.
#
#   bash .claude/scripts/watch_agent.sh <worktree> <branch> [budget minutes, 60] [run log folder, ""] [t0, ""] [folder ...]
#
# The budget may carry the number of commits still to come, 60:4 (0.351.0): COMMIT then waits for the fourth new one.
# <run log folder> is relative to the worktree. <t0> is the number after ARMED from this task's first watcher. Each <folder> is
# one more place the agent writes in (a scratch or notes folder), relative to the worktree or absolute (0.302.0).
# It prints ARMED <t0> with the task's start and the time now (0.349.0), then one wake word with the task's minutes, then what to do about it. The instructions are
# printed here, not kept in CLAUDE.md, so that they arrive when they are needed. Reasons: AGENT-WATCHER.md beside it.
# It runs beside other work for hours, so a look starts as few programs as it can (0.331.0): two where nothing is changed, five beside
# uncommitted files, one more each for a run log folder, extra folders and a <branch> that is not checked out.
# WATCH_TICK (seconds between looks, 30), WATCH_STALL (quiet looks before STALLED, 20) and WATCH_HOLD (seconds with uncommitted
# changes and no commit before UNCOMMITTED, 1800) are for the tests.

# The time in seconds, from bash itself where it can (5.0 or later).
clock() { now=${EPOCHSECONDS:-$(date +%s)}; }
# A time in seconds as local HH:MM: bash 4.2 or later, else macOS date.
hm() { printf '%(%H:%M)T' "$1" 2>/dev/null || date -r "$1" +%H:%M 2>/dev/null; }

d=$1; b=$2; m=${3:-60}; l=$4; t0=$5; tick=${WATCH_TICK:-30}; stall=${WATCH_STALL:-20}; hold=${WATCH_HOLD:-1800}
[ $# -gt 5 ] && { shift 5; more=("$@"); } || more=()

want=   # how many new commits COMMIT waits for; empty: any
case "$m" in *:*) want=${m#*:}; m=${m%%:*}
  case "$want" in ""|0*|*[!0-9]*|????*) echo "NOBUDGET $3: after the colon goes the number of commits still to come, 1 to 999."; exit 1;; esac;; esac
case "$m" in ""|0*|*[!0-9]*|??????*) echo "NOBUDGET $m: give the budget in whole minutes, above 0, at most 5 digits."; exit 1;; esac
# A skipped or wrong t0 would start the task's budget again without a word, so it stops here instead.
case "$t0" in *[!0-9]*) echo "BADT0 $t0: give the number after ARMED. For a new task leave it out, or pass \"\" when folders follow."; exit 1;; esac
if [ -z "$t0" ]; then
  case "$l" in *[!0-9]*) ;; ?????????*)
    echo "BADT0: the run log folder is \"$l\", which looks like t0. With no log folder, pass \"\" before t0; a folder of that name is written ./$l."; exit 1;; esac
  clock; t0=$now
fi
[ -n "$d" ] && git -C "$d" rev-parse --git-dir >/dev/null 2>&1 || { echo "NOREPO $d: not a git worktree."; exit 1; }
clock; t1=$now   # a commit made from now on is new
h=$(git -C "$d" rev-parse -q --verify "$b") || { echo "NOBRANCH $b: arm it once the branch exists."; exit 1; }
w0=$(git -C "$d" rev-parse -q --verify HEAD); gd=$(git -C "$d" rev-parse --absolute-git-dir)
top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null); [ -n "$top" ] || { echo "NOREPO $d: not a git worktree."; exit 1; }
dot=; [ -e "$top/.git" ] && dot=1   # not there where core.worktree names another folder
# The branch and HEAD come from one read while <branch> is checked out; a tag of the same name would make them two things.
same=; [ "$b" = HEAD ] || [ "$(git -C "$d" rev-parse -q --verify "refs/heads/$b")" = "$h" ] && same=1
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
stat -c '%.9Y' . >/dev/null 2>&1 && times=(stat -c '%n %s %.9Y') || times=(stat -f '%N %z %Fm')   # GNU, else macOS
files() { find "$@" \( -name .git -o -name node_modules \) -prune -o -type f "${list[@]}"; }
for x in "${more[@]}"; do
  k=$(files "$x" 2>/dev/null | head -n 5001 | wc -l)
  [ "$k" -le 5000 ] || echo "NOTE $x holds over 5000 files, read at every look: name a narrower folder if you can."
done
reg=${RUN_REGISTER_DIR:-$TEMP/agent_runs}; reg=$(cygpath -u "$reg" 2>/dev/null || printf '%s' "$reg")

# Everything the agent can change without a commit: the tree, new files' content, the run log's size, the extra folders' files.
# The size and time of each changed and each new file: a further edit leaves its status line as it was.
edits() { cd "$top" 2>/dev/null && git --no-optional-locks ls-files -zmo --exclude-standard 2>/dev/null | xargs -0 "${times[@]}" -- 2>/dev/null; }
# One look: t is what the worktree and the folders hold, oid is HEAD, on is the branch. It fails when the worktree cannot be read.
look() {
  local st x
  if { [ -z "$dot" ] || [ -e "$top/.git" ]; } && st=$(git -C "$d" --no-optional-locks status --porcelain=v2 --branch --no-ahead-behind -uall 2>/dev/null) &&
    { [ -z "$dot" ] || [ -e "$top/.git" ]; }; then
    x=${st#*'# branch.oid '}; oid=${x%%$'\n'*}; x=${st#*'# branch.head '}; on=${x%%$'\n'*}
    while [ "${st:0:2}" = '# ' ]; do case "$st" in *$'\n'*) st=${st#*$'\n'};; *) st=;; esac; done   # the header is no work
    [ -z "$st" ] || st+=$'\n'$(edits)
    # A submodule's line does not name its commit; the diff does.
    case "$st" in *' S'[C.][M.][U.]' '*) st+=$'\n'$(git -C "$top" --no-optional-locks diff HEAD 2>/dev/null);; esac
    seen=$st
  elif [ "$(git -C "$d" rev-parse --absolute-git-dir 2>/dev/null)" = "$gd" ]; then   # there, but git gives no status: read it piece by piece
    oid=$(git -C "$d" rev-parse -q --verify HEAD 2>/dev/null) || oid='(initial)'; on=$(git -C "$d" symbolic-ref -q --short HEAD 2>/dev/null)
    st=$seen$'\n'$(edits)
  else return 1; fi
  [ -z "$l" ] || st+=$'\n'$(ls -l "$d/$l" 2>/dev/null)
  [ ${#more[@]} -eq 0 ] || st+=$'\n'$(files "${more[@]}" 2>/dev/null)
  t=$st
}
# Does a run of this folder wait in the run register? An entry over an hour old is a dead one's.
queued() {
  local f x r=1; shopt -s nocasematch
  for f in "$reg"/*.json; do
    x=; { IFS= read -r -d '' x < "$f"; } 2>/dev/null
    [[ $x == *"\"project\":\"${d##*/}\","* && $x == *'"state":"waiting"'* ]] && [ -n "$(find "$f" -mmin -61 2>/dev/null)" ] && { r=0; break; }
  done
  shopt -u nocasematch; return $r
}
wake() {
  clock; echo "$1 at $(( (now - t0) / 60 )) of $m min, $(hm "$now")"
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
  echo "If you re-arm: the same command with t0 $t0${want:+, and after the colon the commits still to come, not $want again; none left: no colon}. Tell the user in one line when the budget grows or a follow-up brief starts: minutes so far, first budget, new limit."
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
# Are the expected commits there, on the named branch or on the agent's own? Counted once per new tip, so a quiet watcher starts no
# program for it. A rebase onto a newer default branch adds that branch's commits to the count, and the watcher wakes early.
enough() {
  [ -n "$want" ] || return 0
  [ "$short" = "$c $own" ] && return 1
  local tip k ok=1
  for tip in $c $own; do
    k=$(git -C "$d" rev-list --count "$h..$tip" 2>/dev/null) || { ok=; continue; }
    [ "$k" -ge "$want" ] && return 0
  done
  [ -z "$ok" ] || short="$c $own"   # a count that failed is made again at the next look
  return 1
}
# Is there a new commit now? On the named branch any move counts but one back to an older commit of its own.
landed() {
  [ "$b" != HEAD ] && [ "$c" != "$h" ] && ! git -C "$d" merge-base --is-ancestor "$c" "$h" 2>/dev/null && return 0
  [ -n "$own" ] || return 1
  r=$(git -C "$d" for-each-ref --contains "$own" --format='%(refname:short)' refs/heads 2>/dev/null | head -n 3 | tr '\n' ' ')
  [ -n "$r" ] || [ "$own" = "$w" ] || return 1   # reset away
  also="The new commit ${own:0:9} is on: ${r:-no branch, a detached HEAD}"
}
w=$w0; c=$h; oid=$w0; seen=; t=; look; s=$t; n=0; g=0; own=; also=; short=; u=$t1   # u: since when changes stand uncommitted
clock; echo "ARMED $t0 (task started $(hm "$t0"), now $(hm "$now"))"
while :; do
  sleep "$tick"; look; read_ok=$?; clock
  [ $((now - t0)) -ge $((m * 60)) ] && wake TIMELIMIT <<'EOT'
The task's budget is used up; commits may still be landing. Follow AGENTS.md, Delegating to an agent: read the run's
log, ask the agent what blocks it, and tell the user in one line before anything runs again. A re-arm needs a budget above the minutes so far, or it fires again at once.
EOT
  [ "$read_ok" -eq 0 ] || {
    g=$((g+1)); [ "$g" -ge 2 ] && wake "GONE $b" <<'EOT'
The worktree could not be read twice running. Look at `git worktree list`, tell the user, and re-arm only if it is there.
EOT
    continue; }
  g=0
  if [ "$t" != "$s" ]; then s=$t; n=0; elif queued; then n=0; u=$now; else n=$((n+1)); fi
  k=$oid; [ "$k" = '(initial)' ] && k=$w   # a new orphan branch has no commit yet
  [ -n "$seen" ] || u=$now   # nothing uncommitted
  if [ "$k" != "$w" ]; then w=$k; n=0; u=$now; fi
  [ "$w" = "$w0" ] || [ "$w" = "$own" ] || { mine "$w" && own=$w; }
  if [ -n "$same" ] && { [ "$b" = HEAD ] || [ "$b" = "$on" ]; }; then k=$w
  else k=$(git -C "$d" rev-parse -q --verify "$b" 2>/dev/null) || k=$c; fi   # the start branch was deleted or renamed: HEAD is enough
  if [ "$k" != "$c" ]; then c=$k; n=0; u=$now; fi
  [ "$n" -ge 4 ] && enough && landed && wake COMMIT <<'EOT'
New commits landed and nothing has changed for 2 minutes. More commits to come: re-arm; with <budget>:<commits still to come> it wakes at the last of them.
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
  [ $((now - u)) -ge "$hold" ] && wake UNCOMMITTED <<'EOT'
Changed files have stood for 30 minutes with no commit, and the agent is still working. Read `git status` first. Only a leftover file, or
a brief that says to commit nothing: re-arm only. Otherwise ask the agent in one line (SendMessage) to commit what works now, and what
holds it up, then re-arm.
EOT
done
