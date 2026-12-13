#!/usr/bin/env bash
# Run Freehand on a brief inside the srt sandbox. Start it anywhere in the git work tree.
#
#   run.sh NAME                       implement: the subagent may change the work tree.
#                                     Starts the run detached and returns at once;
#                                     collect it with wait.sh NAME.
#   run.sh --explore NAME [NAME...]   explore: read-only questions, all run at the same
#                                     time; returns when all have ended.
#
# Each run has the directory .jailhand/NAME/ with brief.md (you write it), out.jsonl
# (Freehand's events), err.txt and exit (the run's exit code, written at the end).
# An explore run starts in .jailhand/NAME/work/, the only directory it can write besides
# /tmp. One implement run at a time per work tree.
#
# Needs the one-time setup (the jailhand-setup skill). Prints "== NAME" and the outcome.
#
# Exit: implement: 0 started; 2 nothing was run (usage, setup, no brief, already running).
#       explore: 0 every run ended with status done; 1 otherwise; 2 nothing was run.
# Time limit: JAILHAND_TIMEOUT seconds; default 1800 for implement, 480 for explore.
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"

explore=false
case "${1:-}" in
  --explore) explore=true; shift ;;
  -*) fail "unknown option '$1' (usage: run.sh [--explore] NAME)" ;;
esac
[ $# -ge 1 ] || fail "usage: run.sh NAME | run.sh --explore NAME [NAME...]"
for n in "$@"; do
  case "$n" in *[!A-Za-z0-9._-]*|.*|-*|""|*.jsonl) fail "bad run name '$n' (letters, digits, . _ - ; '--explore' goes first)" ;; esac
done
$explore || [ $# -eq 1 ] || fail "an implement run takes one NAME; only --explore takes several"

need_setup freehand
tree=$(git rev-parse --show-toplevel 2>/dev/null) || fail "$PWD is not in a git work tree"
cd "$tree"

# Several explore runs: start each as its own run.sh, wait, print them in order.
if [ $# -gt 1 ]; then
  for n in "$@"; do mkdir -p ".jailhand/$n"; "$0" --explore "$n" > ".jailhand/$n/outcome.txt" 2>&1 & done
  wait
  rc=0
  for n in "$@"; do
    cat ".jailhand/$n/outcome.txt"; echo
    [ "$(cat ".jailhand/$n/exit" 2>/dev/null)" = 0 ] || rc=1
  done
  exit $rc
fi

name=$1
run=$tree/.jailhand/$name
lock=$tree/.jailhand/.lock
live() { [ -s "$1" ] && kill -0 "$(awk '{print $NF}' "$1")" 2>/dev/null; }

[ -s "$run/brief.md" ] || fail "no brief at .jailhand/$name/brief.md"
live "$run/running" && fail "run '$name' is already going"
set -a; . "$conf/env"; set +a
for v in JAILHAND_API_BASE JAILHAND_MODEL JAILHAND_API_KEY; do [ -n "${!v:-}" ] || fail "$v is missing in $conf/env"; done

if ! $explore && [ -z "${JAILHAND_DETACHED:-}" ]; then
  # Start the real run in its own session, so that it outlives the shell or harness that
  # called us (harnesses stop long background commands), and return.
  live "$lock" && fail "another implement run is going in this work tree ($(awk '{print $1}' "$lock" 2>/dev/null))"
  rm -f "$run/exit" "$run/out.jsonl" "$run/err.txt" "$run/running"
  detach=; command -v setsid >/dev/null && detach=setsid
  JAILHAND_DETACHED=1 nohup $detach "$0" "$name" > "$run/run.log" 2>&1 < /dev/null &
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -e "$run/running" ] || [ -e "$run/exit" ] || { sleep 0.5; continue; }
    break
  done
  if [ -e "$run/running" ] || [ "$(cat "$run/exit" 2>/dev/null)" = 0 ]; then
    echo "started $name (implement). Collect it with: $here/wait.sh $name"
    exit 0
  fi
  cat "$run/run.log" >&2
  exit 2
fi

if ! $explore; then
  live "$lock" || rm -f "$lock"                       # a lock whose owner is gone
  ( set -o noclobber; echo "$name $$" > "$lock" ) 2>/dev/null ||
    fail "another implement run is going in this work tree ($(awk '{print $1}' "$lock" 2>/dev/null))"
fi
child=
finish() {
  [ -z "$child" ] || kill -TERM "$child" 2>/dev/null
  [ -z "$child" ] || wait "$child" 2>/dev/null
  rm -f "$run/running"
  $explore || { [ "$(cat "$lock" 2>/dev/null)" = "$name $$" ] && rm -f "$lock"; }
}
trap finish EXIT
trap 'echo 143 > "$run/exit"; exit 143' TERM INT HUP

rm -f "$run/exit" "$run/out.jsonl" "$run/err.txt"
echo $$ > "$run/running"
mkdir -p /tmp/claude 2>/dev/null                      # srt points TMPDIR here

exclude=$(git rev-parse --git-path info/exclude)
mkdir -p "$(dirname "$exclude")"
if ! grep -qxF '.jailhand/' "$exclude" 2>/dev/null; then
  [ ! -s "$exclude" ] || [ -z "$(tail -c1 "$exclude")" ] || echo >> "$exclude"
  echo '.jailhand/' >> "$exclude"
fi

# The sandbox allows writes in the directory srt starts in. Implement starts in the work
# tree; explore starts in its own scratch directory, so the work tree stays read-only.
if $explore; then
  cwd=$run/work; home=$run/work/.home; limit=${JAILHAND_TIMEOUT:-480}
  { printf 'You are answering a question about the code in the directory %s .\nThat directory is read-only: do not try to change, build or install anything there.\nYour current directory is a scratch directory. Your final message is the answer.\n\n' "$tree"
    cat "$run/brief.md"; } > "$run/prompt.md"
else
  cwd=$tree; home=$run/home; limit=${JAILHAND_TIMEOUT:-1800}
  cp "$run/brief.md" "$run/prompt.md"
fi
mkdir -p "$cwd" "$home"
scrub_env
export FREEHAND_HOME="$home" JAILHAND_PROMPT="$run/prompt.md"

( cd "$cwd" && exec timeout -k 10 "$limit" \
  srt -s "$conf/srt.json" -c 'freehand --provider openai-chat --api-base "$JAILHAND_API_BASE" --model "$JAILHAND_MODEL" --api-key-env JAILHAND_API_KEY -p - --json < "$JAILHAND_PROMPT"' \
  > "$run/out.jsonl" 2> "$run/err.txt" ) &
child=$!
wait "$child"; code=$?
child=

[ "$code" -eq 124 ] && echo 124 > "$run/exit"
echo "== $name ($($explore && echo explore || echo implement))"
python3 "$here/outcome.py" "$name"; rc=$?
[ "$code" -eq 124 ] && rc=124
echo "$rc" > "$run/exit"
exit "$rc"
