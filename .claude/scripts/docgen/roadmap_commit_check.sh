#!/bin/sh
# Called by a git pre-commit hook, from any folder: stops a commit that changes the tracker, the roadmap's notes, a spec they name or
# the roadmap and leaves the roadmap stale. Without Python 3.11 it says so and lets the commit pass. It writes nothing.
# ROADMAP_CHECK=off before one `git commit` skips it, for a roadmap that cannot be rebuilt now; say so when you do that.
# Put in place by the `roadmap` skill, on the user's yes. Delivered by the agent packet and kept as shipped (0.337.0).
if [ "${ROADMAP_CHECK:-}" = off ]; then
  echo "pre-commit: NOT RUN: the roadmap check, switched off for this commit (ROADMAP_CHECK=off)." >&2
  exit 0
fi
here=${0%/*}
[ "$here" = "$0" ] && here=.
for python in python python3 "py -3"; do
  # shellcheck disable=SC2086 # `py -3` is a command and its argument
  if said=$($python "$here/generate_docs.py" roadmap --commit 2>&1); then
    [ -z "$said" ] || printf '%s\n' "$said" >&2
    exit 0
  fi
  # It failed: did the check say no, or is this no Python that can run it? Asked only now, so a commit that passes starts Python once.
  # shellcheck disable=SC2086
  if $python -c 'import sys; sys.exit(sys.version_info < (3, 11))' >/dev/null 2>&1; then
    printf '%s\n' "$said" "pre-commit: the roadmap check stopped this commit (above)." >&2
    exit 1
  fi
done
echo "pre-commit: NOT RUN: the roadmap check, no working Python 3.11 or later." >&2
exit 0
