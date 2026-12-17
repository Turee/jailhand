#!/usr/bin/env python3
"""Print the outcome of a jailhand run from Freehand's event stream.

    outcome.py [NAME]           reads .jailhand/NAME/out.jsonl; NAME defaults to "task"
    outcome.py DIR/out.jsonl    reads that file (any argument with a slash is a path)

Prints the status, the usage and the subagent's summary. The status comes from the last
`result` event, never from Freehand's exit code: Freehand also exits 0 when it stops on a
turn limit, a cost limit or a refusal.

A run that ended `done` with a summary that starts with QUESTION: has status `question`:
the subagent asks its supervisor and waits for `run.sh --continue NAME`.

Exit: 0 status done; 1 any other status, or no result event (the run was cut off);
4 status question.
"""
import json
import os
import re
import sys

arg = sys.argv[1] if len(sys.argv) > 1 else "task"
if "/" in arg:
    path = arg
else:
    top = os.popen("git rev-parse --show-toplevel 2>/dev/null").read().strip() or "."
    path = os.path.join(top, ".jailhand", arg, "out.jsonl")
run_dir = os.path.dirname(path) or "."
err = os.path.join(run_dir, "err.txt")


def exit_code():
    try:
        return open(os.path.join(run_dir, "exit")).read().strip()
    except OSError:
        return ""


if not os.path.exists(path):
    print(f"status: no_run ({path} does not exist)")
    sys.exit(1)

result = None
with open(path, errors="replace") as f:
    for line in f:
        if '"result"' not in line:
            continue
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if event.get("type") == "result":
            result = event

if result is None:
    if exit_code() == "124":
        print("status: timeout (the time limit was reached; files may have been changed)")
    else:
        print("status: no_result (the run ended without a result event; files may have been changed)")
    if os.path.exists(err):
        tail = open(err, errors="replace").read().strip().splitlines()[-15:]
        if tail:
            print("last lines of " + err + ":")
            print("\n".join("  " + line for line in tail))
    sys.exit(1)

status = result.get("status", "unknown")
summary = (result.get("summary") or "(none)").strip()
# A continued session ends with "replied" where a first run ends with "done".
if status == "replied":
    status = "done"
question = status == "done" and bool(re.match(r"^[*#\s]*QUESTION[*#\s]*:", summary, re.IGNORECASE))
if question:
    status = "question"
usage = result.get("usage") or {}
print(f"status: {status}")
print(
    "usage: {model_calls} model calls, {tool_calls} tool calls, "
    "{input_tokens} input tokens ({cached_tokens} cached), {output_tokens} output tokens".format(
        **{k: usage.get(k, "?") for k in ("model_calls", "tool_calls", "input_tokens", "cached_tokens", "output_tokens")}
    )
)
print("summary:")
print(summary)
if question:
    name = os.path.basename(os.path.abspath(run_dir))
    print(f"\nThe subagent asks you and has stopped. Write the answer to .jailhand/{name}/next.md "
          f"and run: run.sh --continue {name}")
    sys.exit(4)
if status != "done":
    print("\nThe subagent did not finish. Files may still have been changed.")
sys.exit(0 if status == "done" else 1)
