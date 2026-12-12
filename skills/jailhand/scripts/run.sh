#!/usr/bin/env bash
# Run Freehand on a brief inside the srt sandbox. Start it in the git work tree.
#
#   run.sh [--explore] [NAME]      NAME defaults to "task"
#
# The run's files are in .jailhand/NAME/: brief.md (you write it), out.jsonl (Freehand's
# events), err.txt, home/ (Freehand's own state).
#
# Default (implement): the subagent works in the work tree and may change it. One at a time.
# --explore: the subagent starts in .jailhand/NAME/ and that is the only directory it can
#   write; the work tree is read-only to it. Any number may run at the same time.
#
# Needs the one-time setup (the jailhand-setup skill): ~/.config/jailhand/env and
# ~/.config/jailhand/srt.json. Ends by printing the outcome with outcome.py.
#
# Exit: 0 status done; 1 any other status or no result; 2 setup or usage problem;
#       124 time limit reached (JAILHAND_TIMEOUT seconds; default 1800, explore 600).
set -u
here=$(cd "$(dirname "$0")" && pwd)
conf=${JAILHAND_CONFIG_DIR:-$HOME/.config/jailhand}
fail() { echo "jailhand: $*" >&2; exit 2; }

explore=false
[ "${1:-}" = "--explore" ] && { explore=true; shift; }
name=${1:-task}
case "$name" in *[!A-Za-z0-9._-]*|.*|"") fail "bad run name '$name' (use letters, digits, . _ -)";; esac

[ -f "$conf/env" ] && [ -f "$conf/srt.json" ] || fail "not set up: $conf/env or $conf/srt.json is missing (run the jailhand-setup skill)"
for t in srt freehand python3 git; do command -v "$t" >/dev/null || fail "$t is not on PATH"; done
tree=$(git rev-parse --show-toplevel 2>/dev/null) || fail "$PWD is not in a git work tree"
cd "$tree"
run=$tree/.jailhand/$name
[ -s "$run/brief.md" ] || fail "no brief at .jailhand/$name/brief.md"
[ ! -e "$run/running" ] || fail "run '$name' is already going (.jailhand/$name/running exists)"
lock=$tree/.jailhand/implementing
if ! $explore; then
  [ ! -e "$lock" ] || fail "another implement run is going in this work tree ($(cat "$lock"))"
fi

exclude=$(git rev-parse --git-path info/exclude)
mkdir -p "$(dirname "$exclude")" "$run/home"
grep -qxF '.jailhand/' "$exclude" 2>/dev/null || echo '.jailhand/' >> "$exclude"

set -a; . "$conf/env"; set +a
: "${JAILHAND_API_BASE:?missing in $conf/env}" "${JAILHAND_MODEL:?missing in $conf/env}" "${JAILHAND_API_KEY:?missing in $conf/env}"

# The sandbox allows writes in the directory srt starts in. Implement starts in the work
# tree; explore starts in its own run directory, so the work tree stays read-only.
if $explore; then
  cwd=$run; limit=${JAILHAND_TIMEOUT:-600}
  { printf 'You are answering a question about the code in the directory %s .\nThat directory is read-only: do not try to change, build or install anything there.\nYour current directory is a scratch directory. Your final message is the answer.\n\n' "$tree"
    cat "$run/brief.md"; } > "$run/prompt.md"
else
  cwd=$tree; limit=${JAILHAND_TIMEOUT:-1800}
  cp "$run/brief.md" "$run/prompt.md"
  echo "$name" > "$lock"
fi
: > "$run/running"
trap 'rm -f "$run/running"; $explore || rm -f "$lock"' EXIT

# The subagent inherits this environment. Drop everything that looks like a credential,
# except the small model's own key.
for v in $(env | sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' | grep -iE 'token|api_?key|secret|passw|credential' | grep -vx JAILHAND_API_KEY); do
  unset "$v"
done

( cd "$cwd" && FREEHAND_HOME="$run/home" JAILHAND_PROMPT="$run/prompt.md" \
  timeout -k 10 "$limit" \
  srt -s "$conf/srt.json" -c 'freehand --provider openai-chat --api-base "$JAILHAND_API_BASE" --model "$JAILHAND_MODEL" --api-key-env JAILHAND_API_KEY -p - --json < "$JAILHAND_PROMPT"' \
  > "$run/out.jsonl" 2> "$run/err.txt" )
code=$?

if [ "$code" -eq 124 ] || [ "$code" -eq 137 ]; then
  echo "status: timeout (limit ${limit}s reached; files may have been changed)"
  exit 124
fi
python3 "$here/outcome.py" "$name"
