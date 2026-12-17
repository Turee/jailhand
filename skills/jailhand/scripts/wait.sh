#!/usr/bin/env bash
# Wait for background jailhand runs to end, then print each outcome.
#
#   wait.sh NAME [NAME...]
#
# A run has ended when .jailhand/NAME/exit exists, or when its run.sh is gone.
# Waits at most JAILHAND_WAIT seconds (default 480, to stay under a harness's command
# limit). A run that is still going then is reported as "running": call wait.sh again.
# Exit: 0 every run ended with status done; 1 a run ended otherwise; 2 a name has no run
#       directory; 3 a run is still going; 4 a run ended with a question for you.
set -u
here=$(cd "$(dirname "$0")" && pwd)
tree=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "jailhand: $PWD is not in a git work tree" >&2; exit 2; }
[ $# -gt 0 ] || { echo "usage: wait.sh NAME [NAME...]" >&2; exit 2; }
for n in "$@"; do [ -d "$tree/.jailhand/$n" ] || { echo "jailhand: no run named '$n'" >&2; exit 2; }; done

sleep 1   # a run started in the same command line needs a moment to mark itself
start=$(date +%s); deadline=$(( start + ${JAILHAND_WAIT:-480} ))
rc=0
for n in "$@"; do
  d=$tree/.jailhand/$n
  quiet=0
  while [ ! -e "$d/exit" ]; do
    if [ -s "$d/running" ] && kill -0 "$(cat "$d/running")" 2>/dev/null; then quiet=0; else quiet=$((quiet + 1)); fi
    [ "$quiet" -lt 5 ] || break                       # no live run.sh for 10 seconds
    [ "$(date +%s)" -lt "$deadline" ] || { echo "== $n"; echo "status: running (still going; call wait.sh $n again)"; [ "$rc" -eq 0 ] && rc=3; continue 2; }
    sleep 2
  done
  echo "== $n"
  python3 "$here/outcome.py" "$n"; o=$?
  case "$o" in 0) ;; 4) [ "$rc" -eq 1 ] || rc=4 ;; *) rc=1 ;; esac
done
exit $rc
