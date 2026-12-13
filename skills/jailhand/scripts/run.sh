#!/usr/bin/env bash
# Run Freehand on a brief inside the srt sandbox. Start it anywhere in the git work tree.
#
#   run.sh NAME                       implement: the subagent may change the work tree.
#                                     Starts the run detached and returns at once;
#                                     collect it with wait.sh NAME.
#   run.sh --explore NAME [NAME...]   explore: read-only questions, all run at the same
#                                     time; returns when all have ended.
#   run.sh --continue NAME            send .jailhand/NAME/next.md to the subagent of run
#                                     NAME as its next message: it keeps what it read and
#                                     wrote. Use it for an answer to its question or for
#                                     review findings. Behaves like the first run did
#                                     (implement: detached; explore: waits).
#
# Each run has the directory .jailhand/NAME/ with brief.md (you write it), out.jsonl
# (Freehand's events of the last run or continuation), err.txt and exit (the exit code,
# written at the end). Every subagent gets the skill in ../subagent/ that states its role.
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

explore=false; cont=
case "${1:-}" in
  --explore) explore=true; shift ;;
  --continue) cont=--continue; shift ;;
  -*) fail "unknown option '$1' (usage: run.sh [--explore | --continue] NAME)" ;;
esac
[ $# -ge 1 ] || fail "usage: run.sh NAME | run.sh --explore NAME [NAME...] | run.sh --continue NAME"
for n in "$@"; do
  case "$n" in *[!A-Za-z0-9._-]*|.*|-*|""|*.jsonl) fail "bad run name '$n' (letters, digits, . _ - ; an option goes first)" ;; esac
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
if [ -n "$cont" ]; then
  [ "$(cat "$run/kind" 2>/dev/null)" = explore ] && explore=true
  if $explore; then sessions=$run/work/.home/sessions; else sessions=$run/home/sessions; fi
  [ -n "$(ls -A "$sessions" 2>/dev/null)" ] || fail "run '$name' has no session to continue; start it with run.sh first"
  [ -s "$run/next.md" ] || fail "no message at .jailhand/$name/next.md"
fi
live "$run/running" && fail "run '$name' is already going"
set -a; . "$conf/env"; set +a
for v in JAILHAND_API_BASE JAILHAND_MODEL JAILHAND_API_KEY; do [ -n "${!v:-}" ] || fail "$v is missing in $conf/env"; done

if ! $explore && [ -z "${JAILHAND_DETACHED:-}" ]; then
  # Start the real run in its own session, so that it outlives the shell or harness that
  # called us (harnesses stop long background commands), and return.
  live "$lock" && fail "another implement run is going in this work tree ($(awk '{print $1}' "$lock" 2>/dev/null))"
  rm -f "$run/exit" "$run/out.jsonl" "$run/err.txt" "$run/running"
  detach=; command -v setsid >/dev/null && detach=setsid
  JAILHAND_DETACHED=1 nohup $detach "$0" $cont "$name" > "$run/run.log" 2>&1 < /dev/null &
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -e "$run/running" ] || [ -e "$run/exit" ] || { sleep 0.5; continue; }
    break
  done
  if [ -e "$run/running" ] || [ "$(cat "$run/exit" 2>/dev/null)" = 0 ] || [ "$(cat "$run/exit" 2>/dev/null)" = 4 ]; then
    echo "started $name (implement${cont:+, continued}). Collect it with: $here/wait.sh $name"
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
child=; cwd=
finish() {
  [ -z "$child" ] || kill -TERM "$child" 2>/dev/null
  [ -z "$child" ] || wait "$child" 2>/dev/null
  [ -z "$cwd" ] || dot_clean "$cwd"
  rm -f "$run/running"
  $explore || { [ "$(cat "$lock" 2>/dev/null)" = "$name $$" ] && rm -f "$lock"; }
}
trap finish EXIT
trap 'echo 143 > "$run/exit"; exit 143' TERM INT HUP

rm -f "$run/exit" "$run/out.jsonl" "$run/err.txt"
echo $$ > "$run/running"
$explore && echo explore > "$run/kind" || echo implement > "$run/kind"
sandbox_caches

exclude=$(git rev-parse --git-path info/exclude)
mkdir -p "$(dirname "$exclude")"
if ! grep -qxF '.jailhand/' "$exclude" 2>/dev/null; then
  [ ! -s "$exclude" ] || [ -z "$(tail -c1 "$exclude")" ] || echo >> "$exclude"
  echo '.jailhand/' >> "$exclude"
fi

# The sandbox allows writes in the directory srt starts in. Implement starts in the work
# tree; explore starts in its own scratch directory, so the work tree stays read-only.
role='Read the skill jailhand-subagent before you start: it states your role.'
if $explore; then
  cwd=$run/work; home=$run/work/.home; limit=${JAILHAND_TIMEOUT:-480}
  { printf '%s\n\n' "$role"
    printf 'You are answering a question about the code in the directory %s .\nThat directory is read-only: do not try to change, build or install anything there.\nYour current directory is a scratch directory. Your final message is the answer.\n\n' "$tree"
    cat "$run/brief.md"; } > "$run/prompt.md"
else
  cwd=$tree; home=$run/home; limit=${JAILHAND_TIMEOUT:-1800}
  { printf '%s\n\n' "$role"; cat "$run/brief.md"; } > "$run/prompt.md"
fi
[ -z "$cont" ] || cp "$run/next.md" "$run/prompt.md"
mkdir -p "$cwd" "$home/skills"
rm -rf "$home/skills/jailhand-subagent"
cp -r "$here/../subagent" "$home/skills/jailhand-subagent"
dot_before "$cwd"
scrub_env
export FREEHAND_HOME="$home" JAILHAND_PROMPT="$run/prompt.md" JAILHAND_CONTINUE="${cont:+-c}"

( cd "$cwd" && exec timeout -k 10 "$limit" \
  srt -s "$conf/srt.json" -c 'freehand --provider openai-chat --api-base "$JAILHAND_API_BASE" --model "$JAILHAND_MODEL" --api-key-env JAILHAND_API_KEY $JAILHAND_CONTINUE -p - --json < "$JAILHAND_PROMPT"' \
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
