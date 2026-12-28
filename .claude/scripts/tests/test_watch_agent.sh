#!/usr/bin/env bash
# Tests for watch_agent.sh: scratch repositories, a short tick and stall limit, four cases at a time. Run from anywhere:
#   bash .claude/scripts/tests/test_watch_agent.sh [case ...]
# Prints one line per case and an `N/N passed` total; exits 1 on any failure. Three to five minutes on an idle Windows PC, over ten on a loaded one.
here=$(cd "$(dirname "$0")" && pwd)
script=$here/../watch_agent.sh
[ -f "$script" ] || { echo "FAIL [setup] not found: $script"; exit 1; }
root=$(mktemp -d) || exit 1
trap 'cd /; rm -rf "$root"' EXIT
export WATCH_TICK=0.2 WATCH_STALL=5 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

repo() { mkdir -p "$root/$1/reg" && git init -q "$root/$1/w" && cd "$root/$1/w" && git checkout -q -b work &&
  echo a > a.txt && git add a.txt && git commit -qm one; }
# case name, text the output must hold, text it must not hold
expect() { if grep -qE -- "$2" "$root/$1/out" && ! { [ -n "$3" ] && grep -qE -- "$3" "$root/$1/out"; }; then echo "PASS $1"
  else echo "FAIL $1 :: $(head -c 300 "$root/$1/out" | tr '\n' '|')"; fi > "$root/$1/result"; }
# 300 s, not 120 (0.307.1): on a loaded PC three cases that pass alone ran into 120 s (2026-12-25).
run() { n=$1; shift; RUN_REGISTER_DIR="$root/$n/reg" timeout 300 bash "$script" "$@" > "$root/$n/out" 2>&1; }
# The change a case makes comes after the watcher has armed, however slow the PC is.
# By the clock (0.307.1), and shorter than run's limit: turns take far longer than their sleep on a loaded PC.
armed() { local end=$((SECONDS + 240)); while [ "$SECONDS" -lt "$end" ]; do grep -q "^ARMED" "$root/$1/out" 2>/dev/null && return; sleep 0.1; done; }
now=$(date +%s)

c_bad_budget() { repo bad_budget; run bad_budget "$PWD" work 0; expect bad_budget '^NOBUDGET' ARMED; }
c_t0_as_budget() { repo t0_as_budget; run t0_as_budget "$PWD" work $((now - 600)); expect t0_as_budget '^NOBUDGET' '^ARMED'; }
c_bad_repo() { mkdir -p "$root/bad_repo/reg"; run bad_repo "$root/none" work 5; expect bad_repo '^NOREPO' ARMED; }
c_bad_branch() { repo bad_branch; run bad_branch "$PWD" nosuch 5; expect bad_branch '^NOBRANCH nosuch' ARMED; }
# Its own clock (0.307.1): counted from the suite's start, it failed whenever the suite ran past 10 minutes.
c_timelimit() { repo timelimit; now=$(date +%s); run timelimit "$PWD" work 5 "" $((now - 600)); expect timelimit "^TIMELIMIT at 1[0-9] of 5 min" 'STALLED at'
  grep -q "^ARMED $((now - 600))$" "$root/timelimit/out" || echo "FAIL timelimit :: t0 not kept" > "$root/timelimit/result"; }
c_stalled() { repo stalled; run stalled "$PWD" work 60; expect stalled '^STALLED at [0-9]+ of 60 min' '^COMMIT'; }
c_commit() { repo commit; (armed commit; echo b > b.txt; git add b.txt; git commit -qm two) & run commit "$PWD" work 60
  expect commit '^COMMIT at [0-9]+ of 60 min' '^STALLED'; }
c_gone() { repo gone; p=$PWD; cd "$root"; (armed gone; mv "$p/.git" "$p/git-away") & run gone "$p" work 60
  expect gone '^GONE work at' '^STALLED'; }
c_switched_commit() { repo switched_commit; (armed switched_commit; git checkout -q -b other; git commit -q --allow-empty -m two) & run switched_commit "$PWD" work 60
  expect switched_commit '^COMMIT at [0-9]+ of 60 min' '^STALLED'
  grep -q '^The worktree is on branch other, not work' "$root/switched_commit/out" || echo "FAIL switched_commit :: branch not named" > "$root/switched_commit/result"; }
# A commit dated before the watcher started: a switch to it is not a new commit.
c_switch_to_old() { repo switch_to_old; git checkout -q -b old; GIT_COMMITTER_DATE="2020-01-01T00:00:00Z" git commit -q --allow-empty -m old; git checkout -q work
  (armed switch_to_old; git checkout -q old) & run switch_to_old "$PWD" work 60; expect switch_to_old '^STALLED at [0-9]+ of 60 min' '^COMMIT'; }
c_branch_deleted() { repo branch_deleted; (armed branch_deleted; git checkout -q -b other; git branch -q -D work) & run branch_deleted "$PWD" work 60
  expect branch_deleted '^STALLED at [0-9]+ of 60 min' '^GONE'; }
c_branch_elsewhere() { repo branch_elsewhere; git worktree add -q "$root/branch_elsewhere/x" -b task; (armed branch_elsewhere; git -C "$root/branch_elsewhere/x" commit -q --allow-empty -m two) &
  run branch_elsewhere "$PWD" task 60; expect branch_elsewhere '^COMMIT at [0-9]+ of 60 min' '^STALLED'; }
quiet() { GIT_COMMITTER_DATE="2020-01-01T00:00:00Z" git "$@"; }   # a commit from before the watcher started
c_named_ff() { repo named_ff; git checkout -q -b side; quiet commit -q --allow-empty -m old; git checkout -q work
  (armed named_ff; git merge -q --ff-only side) & run named_ff "$PWD" work 60; expect named_ff '^COMMIT at [0-9]+ of 60 min' '^STALLED'; }
c_newer_main() { repo newer_main; git branch main; git worktree add -q ../m main
  (armed newer_main; git -C ../m commit -q --allow-empty -m theirs; git checkout -q -b task main) & run newer_main "$PWD" work 60
  expect newer_main '^STALLED at [0-9]+ of 60 min' '^COMMIT'; }
c_rebase_stopped() { repo rebase_stopped; git checkout -q -b task; echo t > a.txt; git commit -qam t; git worktree add -q ../m work
  (armed rebase_stopped; cd ../m; echo m > a.txt; git commit -qam m; git checkout -q --detach; git branch -q -D work; cd ../w; git rebase "$(git -C ../m rev-parse HEAD)") &
  run rebase_stopped "$PWD" task 60; expect rebase_stopped '^STALLED at [0-9]+ of 60 min' '^COMMIT'
  [ -d .git/rebase-merge ] || echo "FAIL rebase_stopped :: no stopped rebase" > "$root/rebase_stopped/result"; }
c_pushed_commit() { repo pushed_commit; git init -q --bare ../o; git remote add origin ../o
  (armed pushed_commit; git checkout -q -b other; git commit -q --allow-empty -m two; git push -q origin other) & run pushed_commit "$PWD" work 60
  expect pushed_commit '^COMMIT at [0-9]+ of 60 min' '^STALLED'; }
# Armed on main, and someone else's push reaches main: a branch cut from it holds no commit of the agent's.
c_main_armed() { repo main_armed; git checkout -q -b main; git init -q --bare ../o; git remote add origin ../o; git push -q origin main; git clone -q -b main ../o ../m
  (armed main_armed; git -C ../m commit -q --allow-empty -m theirs; git -C ../m push -q origin main; git fetch -q; git checkout -q --no-track -b task origin/main) &
  run main_armed "$PWD" main 60; expect main_armed '^STALLED at [0-9]+ of 60 min' '^COMMIT'
  [ "$(git log -1 --format=%s)" = theirs ] || echo "FAIL main_armed :: setup" > "$root/main_armed/result"; }
c_side_and_back() { repo side_and_back; (armed side_and_back; git checkout -q -b other; git commit -q --allow-empty -m two
  for i in $(seq 12); do echo $i > n.txt; sleep 0.5; done; git checkout -q work) &   # stays long enough to be seen, and busy
  run side_and_back "$PWD" work 60; expect side_and_back '^The new commit [0-9a-f]+ is on: other' '^STALLED|^The worktree is on'; }
c_reset_back() { repo reset_back; (armed reset_back; git commit -q --allow-empty -m two; sleep 0.5; git reset -q --hard HEAD~1) & run reset_back "$PWD" work 60
  expect reset_back '^STALLED at [0-9]+ of 60 min' '^COMMIT'; }
# The commit comes while the watcher is still reading the folders, before ARMED.
c_early_commit() { repo early_commit; git checkout -q -b other; mkdir ../n "$root/early_commit/bin"; real=$(command -v find)
  printf '#!/usr/bin/env bash\n[ -e "%s" ] || { : > "%s"; sleep 3; }\nexec "%s" "$@"\n' "$root/early_commit/f" "$root/early_commit/f" "$real" > ../bin/find; chmod +x ../bin/find
  (for i in $(seq 200); do [ -e ../f ] && break; sleep 0.1; done; git commit -q --allow-empty -m two) & PATH="$root/early_commit/bin:$PATH" run early_commit "$PWD" work 60 "" "" ../n
  expect early_commit '^COMMIT at [0-9]+ of 60 min' '^STALLED'; }
c_nested_removed() { repo nested_removed; git worktree add -q wt -b task; (armed nested_removed; rm -f wt/.git wt/a.txt) & run nested_removed "$PWD/wt" task 60
  expect nested_removed '^GONE task at' '^STALLED|on branch work'; }
c_orphan() { repo orphan; (armed orphan; git checkout -q --orphan fresh) & run orphan "$PWD" work 60; expect orphan '^STALLED at [0-9]+ of 60 min' '^GONE'; }
c_folder_for_t0() { repo folder_for_t0; run folder_for_t0 "$PWD" work 60 "" "$root"; expect folder_for_t0 '^BADT0 .*pass "" when folders follow' '^ARMED'; }
c_t0_for_folder() { repo t0_for_folder; run t0_for_folder "$PWD" work 60 "" "" $((now - 600)); expect t0_for_folder '^BADT0' '^ARMED'; }
c_folder_home_case() { repo folder_home_case; x=$(cd ~ && pwd -P | tr a-z A-Z); [ "$x" -ef ~ ] || x=~   # another spelling, where the disk takes it
  run folder_home_case "$PWD" work 60 "" "" "$x"; expect folder_home_case '^BADFOLDER' '^ARMED'; }
c_folder_missing() { repo folder_missing; run folder_missing "$PWD" work 60 "" "" ../notes; expect folder_missing '^NOTE no folder ../notes' '^BADFOLDER'
  grep -q '^STALLED' "$root/folder_missing/out" || echo "FAIL folder_missing :: no STALLED" > "$root/folder_missing/result"; }
c_folder_root() { repo folder_root; run folder_root "$PWD" work 60 "" "" /; expect folder_root '^BADFOLDER /' '^ARMED'; }
c_folder_home() { repo folder_home; run folder_home "$PWD" work 60 "" "" ~; expect folder_home '^BADFOLDER' '^ARMED'; }
c_folder_above_home() { repo folder_above_home; run folder_above_home "$PWD" work 60 "" "" ~/..; expect folder_above_home '^BADFOLDER' '^ARMED'; }
c_folder_quiet() { repo folder_quiet; mkdir -p "../a b/.git" "../a b/node_modules"; echo x > "../a b/f"
  (sleep 1; for i in $(seq 40); do echo x >> "../a b/.git/f"; echo x >> "../a b/node_modules/f"; sleep 0.3; done) & run folder_quiet "$PWD" work 60 "" "" "../a b"
  expect folder_quiet '^STALLED at [0-9]+ of 60 min'; }
# These three change something for longer than a stall takes: the watcher must still be running at the end.
alive() { n=$1; shift; ( RUN_REGISTER_DIR="$root/$n/reg" exec bash "$script" "$@" ) > "$root/$n/out" 2>&1 & p=$!
  for i in $(seq 28); do eval "$change"; sleep 0.5; done
  kill $p 2>/dev/null && echo waited >> "$root/$n/out"; expect "$n" '^waited' ' at [0-9]+ of'; }
c_log_grows() { repo log_grows; echo logs/ > .gitignore; mkdir logs; git add .gitignore; git commit -qm ignore
  change='echo x >> logs/run.log'; alive log_grows "$PWD" work 60 logs; }
c_untracked_edit() { repo untracked_edit; change='echo $((i % 10)) > new.txt'; alive untracked_edit "$PWD" work 60; }
c_folder_grows() { repo folder_grows; mkdir "../my notes"; change='echo x >> "../my notes/n.md"'; alive folder_grows "$PWD" work 60 "" "" "../my notes"; }
c_second_folder() { repo second_folder; mkdir ../a; change='mkdir -p ../b/deep; echo x >> ../b/deep/n.md'; alive second_folder "$PWD" work 60 "" "" ../a "$root/second_folder/b"; }
c_queued() { repo queued; echo '{"project":"W","state":"waiting"}' > "$root/queued/reg/1.json"; change=:; alive queued "$PWD" work 60; }
c_queued_other() { repo queued_other; echo '{"project":"other","state":"waiting"}' > "$root/queued_other/reg/1.json"
  run queued_other "$PWD" work; expect queued_other '^STALLED at [0-9]+ of 60 min'; }
c_windows_path() { repo windows_path; w=$(cygpath -w "$PWD" 2>/dev/null || echo "$PWD")
  echo '{"project":"w","state":"waiting"}' > "$root/windows_path/reg/1.json"; change=:; alive windows_path "$w" work 60; }
c_commit_then_works() { repo commit_then_works; echo logs/ > .gitignore; mkdir logs; git add .gitignore; git commit -qm ignore
  change='echo x >> logs/run.log; [ $i -eq 4 ] && git commit -q --allow-empty -m two'
  alive commit_then_works "$PWD" work 60 logs; }
# A git that cannot read the branch once, on the watcher's third look: one miss is not GONE.
c_one_miss() { repo one_miss; mkdir "$root/one_miss/bin"; real=$(command -v git)
  printf '#!/usr/bin/env bash\ncase "$*" in *"--absolute-git-dir"*) echo x >> "%s"; [ "$(wc -l < "%s")" -eq 3 ] && exit 1;; esac\nexec "%s" "$@"\n' \
    "$root/one_miss/n" "$root/one_miss/n" "$real" > "$root/one_miss/bin/git"; chmod +x "$root/one_miss/bin/git"
  PATH="$root/one_miss/bin:$PATH" run one_miss "$PWD" work 60; [ "$(wc -l < "$root/one_miss/n")" -ge 4 ] || echo GONE never missed > "$root/one_miss/out"
  expect one_miss '^STALLED' '^GONE'; }
c_missing_log_arg() { repo missing_log_arg; run missing_log_arg "$PWD" work 60 $((now - 600)); expect missing_log_arg '^BADT0' '^ARMED'; }
c_bad_t0() { repo bad_t0; run bad_t0 "$PWD" work 60 "" "<t0>"; expect bad_t0 '^BADT0' '^ARMED'; }
c_stalled_says_done() { repo stalled_says_done; run stalled_says_done "$PWD" work 60; expect stalled_says_done 'merge-base --is-ancestor'; }

cases=$(declare -F | awk '{print $3}' | grep '^c_'); [ $# -gt 0 ] && cases=$(printf 'c_%s\n' "$@")
for c in $cases; do
  while [ "$(jobs -rp | wc -l)" -ge 4 ]; do sleep 0.2; done
  ( $c ) > /dev/null 2>&1 &
done
wait
total=0; pass=0
for c in $cases; do total=$((total+1)); r=$(cat "$root/${c#c_}/result" 2>/dev/null || echo "FAIL ${c#c_} :: no result"); echo "$r"
  case "$r" in PASS*) pass=$((pass+1));; esac; done
echo "$pass/$total passed"
[ "$pass" -eq "$total" ]
