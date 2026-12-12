# Baseline (arm 1): Claude Code with Opus alone, 2026-12-12

- Benchmark: DeepSWE v1.1, 10 tasks (see `../README.md` for the list), one attempt per task.
- Agent: Pier 0.3.1 stock `claude-code` agent, Claude Code 2.1.346, model `claude-opus-5-5`,
  `reasoning_effort=medium`, local Docker environment, two tasks at a time.
- Login: a Claude subscription token, so "list cost" is what the tokens cost at API list
  prices as Claude Code reports it, not money spent.
- Numbers come from the `result` event of each run's `agent/claude-code.txt` and from
  `verifier/reward.json`.

| task | pass | target tests | regression tests | turns | agent min | output tok | cache-write tok | cache-read tok | uncached input tok | list cost USD |
|---|---|---|---|---|---|---|---|---|---|---|
| cliffy-config-file-parsing | 1 | 37/37 | 451/451 | 29 | 4.7 | 32364 | 69302 | 1524411 | 56 | 1.51 |
| dateutil-rfc5545-timezone-interop | 0 | 66/67 | 2035/2035 | 28 | 6.2 | 44273 | 78858 | 1567717 | 54 | 1.83 |
| kcp-go-multiplexed-kcp-streams | 1 | 30/30 | 12/12 | 14 | 8.8 | 41222 | 55565 | 650972 | 28 | 1.4 |
| kea-atomic-signal-selectors | 0 | 0/12 | 139/139 | 24 | 14.3 | 55667 | 88454 | 1535830 | 46 | 2.13 |
| onedump-dump-encryption-pipeline | 1 | 82/82 | 6/6 | 18 | 4.0 | 21309 | 44266 | 752295 | 36 | 0.93 |
| opa-rego-rule-profiling | 1 | 25/25 | 6/6 | 29 | 20.4 | 25663 | 54136 | 1327510 | 56 | 1.21 |
| skrub-duration-encoding | 1 | 130/130 | 2784/2784 | 34 | 10.6 | 27383 | 72819 | 2003802 | 66 | 1.53 |
| testem-bail-on-test-failure | 0 | 88/90 | 489/489 | 33 | 8.2 | 36705 | 80593 | 2001339 | 62 | 1.78 |
| valibot-recursive-schema-composition | 1 | 10/10 | 209/209 | 76 | 16.1 | 80738 | 137930 | 6661942 | 146 | 4.05 |
| vulture-persistent-analysis-cache | 1 | 24/24 | 295/295 | 17 | 4.1 | 27041 | 49138 | 756429 | 32 | 1.09 |
| **total** | 7/10 | | | 302 | 97.4 | 392365 | 731061 | 18782247 | 582 | 17.46 |
| **mean per task** | | | | 30.2 | 9.7 | 39236 | 73106 | 1878224 | 58 | 1.75 |

## Notes

- **kea-atomic-signal-selectors was not graded on its work.** The container had no git
  identity, the agent's commit failed, and it ended its turn asking for one. DeepSWE grades
  the commits, so the collected patch was empty (0 of 12 target tests). The row shows the
  main run; a second, 2-turn continuation added 1,495 output tokens and brought the run to
  2.21 USD. `ClaudeCodeBaseline` in `../pier/jailhand_pier/agent.py` now sets an identity.
  This run was made without it.
- **Two real failures were near misses**: dateutil 66 of 67 target tests, testem 88 of 90.
- An Epoch AI review flags grading defects in 5 of these 10 tasks (testem, kcp-go, vulture,
  onedump, skrub). Of those, only testem failed here.
- One attempt per task: pass rate on 10 tasks is noisy. Token cost per task is the measure
  this baseline is for.
- Where the cost is: output tokens are about 39k per task. Cache reads (1.9M per task) and
  cache writes (73k per task) are the context Claude re-reads on each of its 30 turns.
  Delegation can remove output tokens and some turns; it adds the brief and the review.
- For reference, the DeepSWE leaderboard (mini-swe-agent on Modal, 4 attempts per task,
  all 113 tasks) lists `claude-opus-5` at max effort with 74% and 11.84 USD per task. That
  is another harness, effort and model version, so it is not comparable with this table.
