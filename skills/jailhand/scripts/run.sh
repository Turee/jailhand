#!/usr/bin/env bash
# Run Freehand on a brief inside the srt sandbox, in the current directory.
#
#   run.sh [BRIEF]        BRIEF defaults to .jailhand/brief.md
#
# Needs the one-time setup (the jailhand-setup skill): ~/.config/jailhand/env and
# ~/.config/jailhand/srt.json. Writes .jailhand/out.jsonl (Freehand's events) and
# .jailhand/err.txt, then prints the outcome with outcome.py.
#
# Exit: 0 status done; 1 any other status or no result; 2 setup or usage problem;
#       124 time limit reached (JAILHAND_TIMEOUT seconds, default 1800).
set -u
here=$(cd "$(dirname "$0")" && pwd)
conf=${JAILHAND_CONFIG_DIR:-$HOME/.config/jailhand}
brief=${1:-.jailhand/brief.md}

fail() { echo "jailhand: $*" >&2; exit 2; }
[ -f "$conf/env" ] && [ -f "$conf/srt.json" ] || fail "not set up: $conf/env or $conf/srt.json is missing (run the jailhand-setup skill)"
[ -s "$brief" ] || fail "no brief at $brief"
for t in srt freehand python3; do command -v "$t" >/dev/null || fail "$t is not on PATH"; done
git rev-parse --show-toplevel >/dev/null 2>&1 || fail "$PWD is not in a git work tree"
[ ! -e .jailhand/running ] || fail "a run is already going in $PWD (.jailhand/running exists)"

mkdir -p .jailhand/home
exclude=$(git rev-parse --git-path info/exclude)
mkdir -p "$(dirname "$exclude")"
grep -qxF '.jailhand/' "$exclude" 2>/dev/null || echo '.jailhand/' >> "$exclude"

set -a; . "$conf/env"; set +a
: "${JAILHAND_API_BASE:?missing in $conf/env}" "${JAILHAND_MODEL:?missing in $conf/env}" "${JAILHAND_API_KEY:?missing in $conf/env}"

: > .jailhand/running
trap 'rm -f .jailhand/running' EXIT
FREEHAND_HOME="$PWD/.jailhand/home" JAILHAND_BRIEF="$brief" \
  timeout -k 10 "${JAILHAND_TIMEOUT:-1800}" \
  srt -s "$conf/srt.json" -c 'freehand --provider openai-chat --api-base "$JAILHAND_API_BASE" --model "$JAILHAND_MODEL" --api-key-env JAILHAND_API_KEY -p - --json < "$JAILHAND_BRIEF"' \
  > .jailhand/out.jsonl 2> .jailhand/err.txt
code=$?
rm -f .jailhand/running

if [ "$code" -eq 124 ] || [ "$code" -eq 137 ]; then
  echo "status: timeout (limit ${JAILHAND_TIMEOUT:-1800}s reached; files may have been changed)"
  exit 124
fi
python3 "$here/outcome.py"
