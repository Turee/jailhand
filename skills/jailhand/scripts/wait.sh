#!/usr/bin/env bash
# Wait for background jailhand runs to end, then print each outcome.
#
#   wait.sh NAME [NAME...]
#
# A run has ended when .jailhand/NAME/exit exists, or when its run.sh is gone.
# Waits at most JAILHAND_WAIT seconds (default 2400).
# Exit: 0 every run ended with status done; 1 otherwise (also: still running at the limit);
#       2 a name has no run directory.
set -u
here=$(cd "$(dirname "$0")" && pwd)
tree=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "jailhand: $PWD is not in a git work tree" >&2; exit 2; }
[ $# -gt 0 ] || { echo "usage: wait.sh NAME [NAME...]" >&2; exit 2; }
for n in "$@"; do [ -d "$tree/.jailhand/$n" ] || { echo "jailhand: no run named '$n'" >&2; exit 2; }; done

sleep 1   # a run started in the same command line needs a moment to mark itself
deadline=$(( $(date +%s) + ${JAILHAND_WAIT:-2400} ))
rc=0
for n in "$@"; do
  d=$tree/.jailhand/$n
  quiet=0
  while [ ! -e "$d/exit" ]; do
    if [ -s "$d/running" ] && kill -0 "$(cat "$d/running")" 2>/dev/null; then quiet=0; else quiet=$((quiet + 1)); fi
    [ "$quiet" -lt 5 ] || break                       # no live run.sh for 10 seconds
    [ "$(date +%s)" -lt "$deadline" ] || { echo "== $n"; echo "status: still_running (wait.sh gave up after ${JAILHAND_WAIT:-2400}s)"; rc=1; continue 2; }
    sleep 2
  done
  echo "== $n"
  python3 "$here/outcome.py" "$n" || rc=1
done
exit $rc
