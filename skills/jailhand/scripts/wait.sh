#!/usr/bin/env bash
# Wait for background jailhand runs to end, then print each outcome.
#
#   wait.sh NAME [NAME...]
#
# A run is going while .jailhand/NAME/running exists. Exit: 0 when every run ended with
# status done, 1 otherwise, 2 when a name has no run directory.
set -u
here=$(cd "$(dirname "$0")" && pwd)
tree=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "jailhand: $PWD is not in a git work tree" >&2; exit 2; }
[ $# -gt 0 ] || { echo "usage: wait.sh NAME [NAME...]" >&2; exit 2; }
for n in "$@"; do [ -d "$tree/.jailhand/$n" ] || { echo "jailhand: no run named '$n'" >&2; exit 2; }; done
for n in "$@"; do
  while [ -e "$tree/.jailhand/$n/running" ]; do sleep 2; done
done
rc=0
for n in "$@"; do
  echo "== $n"
  python3 "$here/outcome.py" "$n" || rc=1
done
exit $rc
