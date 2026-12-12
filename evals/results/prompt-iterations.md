# Prompt iterations, 2026-12-13

Goal: lower the frontier model's cost per task with the jailhand skill while keeping the
pass rate. Each iteration changes `skills/jailhand/SKILL.md` and runs the jailhand arm
(`evals/run-arm2.sh`: Claude Code 2.1.346, `claude-opus-5-5`, medium effort, one system
prompt line that says to load the skill) on three tasks, one attempt each. Cost is the list
price Claude Code reports. One attempt per task is noisy: the same setup on one task has
differed by 20% between runs, so only large and consistent changes mean something.

Prices derived from the runs: output 20 USD per million tokens, cache write (new context)
8, cache read 0.20. In the baseline, output is 45% of the cost, cache writes 34%, cache
reads 21%.

| Iteration | Skill commit | valibot | opa | cliffy | Total | Passed | Subagent runs (explore / implement) |
|---|---|---|---|---|---|---|---|
| baseline (no skill) | - | 4.05 | 1.21 | 1.51 | 6.77 | 3/3 | - |
| 1 | 7239951 | 3.70 | 0.87 | 1.52 | 6.09 | 3/3 | 0 / 1 |

## Iteration 1: the short skill

What the small model can and cannot do, the commands, the sandbox. Result: Claude loaded
the skill in every run and then wrote the feature itself. The only delegation was one
implement run for website documentation pages in valibot. No explore runs. The lower total
is within noise: opa did not delegate at all and still came out 28% cheaper than its
baseline run.
