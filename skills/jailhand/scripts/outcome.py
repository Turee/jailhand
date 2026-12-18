#!/usr/bin/env python3
"""Print the outcome of a jailhand run from the harness's event stream.

    outcome.py [NAME]           reads .jailhand/NAME/out.jsonl; NAME defaults to "task"
    outcome.py DIR/out.jsonl    reads that file (any argument with a slash is a path)

Prints the status, the usage and the subagent's summary. .jailhand/NAME/harness names
the harness that wrote the stream (freehand when the file is absent); each harness has a
reader below that turns its events into {status, summary, usage}. The status comes from
the events, never from the harness's exit code: Freehand also exits 0 when it stops on a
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

def read_freehand(lines):
    """Freehand ends a run with one `result` event that holds status, summary and usage."""
    result = None
    for line in lines:
        if '"result"' not in line:
            continue
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if event.get("type") == "result":
            result = event
    return result


def read_pi(lines):
    """pi has no result event: the run is over at `agent_settled`, the answer is the last
    assistant message, and the usage is the sum over the assistant messages."""
    settled = None
    last = None
    usage = dict(model_calls=0, tool_calls=0, input_tokens=0, cached_tokens=0, output_tokens=0)
    for line in lines:
        if line.startswith('{"type":"message_update"'):
            continue
        try:
            event = json.loads(line)
        except ValueError:
            continue
        kind = event.get("type")
        if kind == "agent_settled":
            settled = event
        elif kind == "tool_execution_end":
            usage["tool_calls"] += 1
        elif kind == "message_end" and (event.get("message") or {}).get("role") == "assistant":
            last = event["message"]
            u = last.get("usage") or {}
            usage["model_calls"] += 1
            usage["input_tokens"] += (u.get("input") or 0) + (u.get("cacheRead") or 0)
            usage["cached_tokens"] += u.get("cacheRead") or 0
            usage["output_tokens"] += u.get("output") or 0
    if settled is None or last is None:
        return None
    content = last.get("content")
    if isinstance(content, str):
        text = content
    else:
        text = "\n".join(c.get("text", "") for c in content or [] if c.get("type") == "text")
    stop = last.get("stopReason")
    if settled.get("aborted") or stop == "aborted":
        status = "aborted"
    elif stop == "stop":
        status = "done"
    elif stop == "length":
        status = "incomplete (the model's output limit was reached)"
    else:
        status = "error" if stop == "error" else f"incomplete ({stop})"
        text = (text + "\n" + (last.get("errorMessage") or "")).strip()
    return {"status": status, "summary": text, "usage": usage}


READERS = {"freehand": read_freehand, "pi": read_pi}
try:
    harness = open(os.path.join(run_dir, "harness")).read().strip()
except OSError:
    harness = "freehand"
with open(path, errors="replace") as f:
    result = READERS.get(harness, read_freehand)(f)

if result is None:
    if exit_code() == "124":
        print("status: timeout (the time limit was reached; files may have been changed)")
    else:
        print("status: no_result (the run ended before the harness reported its end; files may have been changed)")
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
