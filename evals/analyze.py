#!/usr/bin/env python3
"""Summarise Pier trials of the claude-code agent: grade, tokens, cost and jailhand use.

    analyze.py JOBS_DIR [JOBS_DIR...]

One line per trial. Cost and tokens are cumulative over the run (the last `result` event's
cost; token counts summed over all `result` events).
"""
import glob
import json
import os
import sys


def trial(d):
    name = os.path.basename(d).split("__")[0]
    reward = None
    try:
        reward = json.load(open(d + "/verifier/reward.json"))
    except (OSError, ValueError):
        pass
    results, skill, explore, implement, waits, briefs = [], 0, 0, 0, 0, 0
    try:
        for line in open(d + "/agent/claude-code.txt", errors="replace"):
            try:
                e = json.loads(line)
            except ValueError:
                continue
            if e.get("type") == "result":
                results.append(e)
            if e.get("type") == "assistant":
                for c in e["message"].get("content", []):
                    if c.get("type") != "tool_use":
                        continue
                    text = json.dumps(c["input"])
                    if c["name"] == "Skill" and "jailhand" in text:
                        skill += 1
                    explore += text.count("run.sh --explore")
                    implement += text.count("run.sh ") - text.count("run.sh --explore")
                    waits += text.count("wait.sh")
                    briefs += text.count("brief.md") > 0 and c["name"] in ("Write", "Bash")
    except OSError:
        pass
    usage = {k: sum(r["usage"].get(k, 0) for r in results) for k in
             ("output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "input_tokens")}
    return {
        "task": name[:28],
        "pass": None if reward is None else reward.get("reward"),
        "f2p": None if reward is None else f"{reward.get('f2p_passed')}/{reward.get('f2p_total')}",
        "p2p": None if reward is None else f"{reward.get('p2p_passed')}/{reward.get('p2p_total')}",
        "turns": sum(r.get("num_turns", 0) for r in results),
        "min": round(sum(r.get("duration_ms", 0) for r in results) / 60000, 1),
        "out": usage["output_tokens"],
        "cache_w": usage["cache_creation_input_tokens"],
        "cache_r": usage["cache_read_input_tokens"],
        "usd": round(results[-1].get("total_cost_usd", 0), 2) if results else None,
        "skill": skill, "explore": explore, "implement": implement, "wait": waits,
    }


rows = []
for jobs in sys.argv[1:]:
    for d in sorted(glob.glob(jobs + "/*/*__*")):
        rows.append(trial(d))
if rows:
    keys = list(rows[0])
    print(" | ".join(keys))
    for r in rows:
        print(" | ".join(str(r[k]) for k in keys))
    done = [r for r in rows if r["usd"] is not None]
    print(f"total usd {sum(r['usd'] for r in done):.2f}, passed {sum(1 for r in rows if r['pass'] == 1)}/{len(rows)}")
