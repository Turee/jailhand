#!/usr/bin/env bash
# Run a command in the current directory under the same sandbox as a subagent.
#
#   check.sh COMMAND [ARG...]        e.g. check.sh python3 -m pytest -q tests/test_x.py
#
# Use it to try a check command before you put it in a brief (it then runs with what the
# subagent has: no network, writes only here and in /tmp), and to run code a subagent
# wrote without giving it your machine. Exit: the command's exit code; 2 not set up.
set -u
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
[ $# -ge 1 ] || fail "usage: check.sh COMMAND [ARG...]"
need_setup
scrub_env
mkdir -p /tmp/claude 2>/dev/null   # srt points TMPDIR here
unset JAILHAND_API_KEY
cmd=$(printf '%q ' "$@")
exec srt -s "$conf/srt.json" -c "$cmd"
