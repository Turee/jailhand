#!/usr/bin/env bash
# Run the jailhand arm on the given DeepSWE tasks.
#
#   run-arm2.sh JOBS_DIR TASK [TASK...]
#
# Environment: CLAUDE_CODE_OAUTH_TOKEN or ANTHROPIC_API_KEY, JAILHAND_API_BASE,
# JAILHAND_MODEL, JAILHAND_API_KEY, and DEEPSWE (path of the deep-swe clone).
# The agent time limit is cut to JAILHAND_EVAL_TIMEOUT_MULT (default 0.3) of the task's
# 3 hours, so a stuck trial ends.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
jobs=$1; shift
include=()
for t in "$@"; do include+=(-i "$t"); done
# Remove each trial's images when it has finished, and the build cache at the end.
"$repo/evals/clean-images.sh" --watch "$jobs" &
cleaner=$!
trap 'kill "$cleaner" 2>/dev/null; "$repo/evals/clean-images.sh" "$jobs"; docker builder prune -f >/dev/null 2>&1' EXIT
PYTHONPATH="$repo/evals/pier" pier run -p "${DEEPSWE:?}/tasks" "${include[@]}" \
  --agent-import-path jailhand_pier.agent:ClaudeCodeJailhand \
  --environment-import-path jailhand_pier.env:JailhandDockerEnvironment \
  -m "anthropic/${JAILHAND_EVAL_MODEL:-claude-opus-5-5}" --ak "reasoning_effort=${JAILHAND_EVAL_EFFORT:-medium}" \
  --ak "append_system_prompt='Free jailhand subagents are available on this machine. Always load the jailhand skill before you start a task and follow it: delegate the work to jailhand subagents and review what they hand back.'" \
  --ae 'CLAUDE_CODE_OAUTH_TOKEN=${CLAUDE_CODE_OAUTH_TOKEN}' \
  --ae 'JAILHAND_API_BASE=${JAILHAND_API_BASE}' --ae 'JAILHAND_MODEL=${JAILHAND_MODEL}' \
  --ae 'JAILHAND_API_KEY=${JAILHAND_API_KEY}' \
  --agent-timeout-multiplier "${JAILHAND_EVAL_TIMEOUT_MULT:-0.3}" -e docker -n "${JAILHAND_EVAL_PARALLEL:-3}" -o "$jobs" -y
