# Evals

The question: does the jailhand skill lower the frontier model's token cost per task
without lowering its pass rate?

- **Arm 1 (baseline)**: Claude Code with Opus alone.
- **Arm 2 (jailhand)**: the same, with the skill installed and a small local model behind
  Freehand to delegate to.

Benchmark: [DeepSWE](https://github.com/datacurve-ai/deep-swe) (113 long-horizon tasks with
held-out tests), run with [Pier](https://github.com/datacurve-ai/pier). We start with 10 tasks.

## Setup

```bash
uv tool install datacurve-pier          # 0.3.1 was used
git clone https://github.com/datacurve-ai/deep-swe
```

Docker must work for your user. Every trial builds two images of 4 to 8 GB together;
`run-arm2.sh` removes them when the trial has finished (`clean-images.sh`) and prunes the
unused build cache at the end. Run `clean-images.sh JOBS_DIR` yourself after a run made
with `pier run` directly. Credentials come from the environment and are never
written to the repository:

- `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`) or `ANTHROPIC_API_KEY`.
- Arm 2: `JAILHAND_API_BASE`, `JAILHAND_MODEL`, `JAILHAND_API_KEY` for the small model
  (an OpenAI-compatible endpoint).

## The 10 tasks

Pier's `--n-tasks 10 --sample-seed 0` depends on the directory order of the clone, so the
subset is named explicitly:

```bash
T="-i testem-bail-on-test-failure -i kcp-go-multiplexed-kcp-streams -i kea-atomic-signal-selectors \
-i cliffy-config-file-parsing -i vulture-persistent-analysis-cache -i dateutil-rfc5545-timezone-interop \
-i onedump-dump-encryption-pipeline -i skrub-duration-encoding -i valibot-recursive-schema-composition \
-i opa-rego-rule-profiling"
```

## Arm 1

```bash
export PYTHONPATH=<this repo>/evals/pier
pier run -p deep-swe/tasks $T --agent-import-path jailhand_pier.agent:ClaudeCodeBaseline \
  -m anthropic/claude-opus-5-5 --ak reasoning_effort=medium \
  --ae 'CLAUDE_CODE_OAUTH_TOKEN=${CLAUDE_CODE_OAUTH_TOKEN}' -e docker -n 2 -o jobs-arm1 -y
```

`ClaudeCodeBaseline` is Pier's `claude-code` agent plus a git identity. The first baseline
(`results/2026-12-12-arm1-opus-medium.md`) was run with the stock `-a claude-code`, before
that class existed.

## Arm 2

```bash
export PYTHONPATH=<this repo>/evals/pier
pier run -p deep-swe/tasks $T --agent-import-path jailhand_pier.agent:ClaudeCodeJailhand \
  --environment-import-path jailhand_pier.env:JailhandDockerEnvironment \
  -m anthropic/claude-opus-5-5 --ak reasoning_effort=medium \
  --ae 'CLAUDE_CODE_OAUTH_TOKEN=${CLAUDE_CODE_OAUTH_TOKEN}' \
  --ae 'JAILHAND_API_BASE=${JAILHAND_API_BASE}' --ae 'JAILHAND_MODEL=${JAILHAND_MODEL}' \
  --ae 'JAILHAND_API_KEY=${JAILHAND_API_KEY}' -e docker -n 2 -o jobs-arm2 -y
```

What the two classes add:

- `ClaudeCodeJailhand` installs bubblewrap, socat, `srt` and Freehand in the agent image,
  unpacks `skills/jailhand` into `~/.claude/skills`, and puts the host of
  `JAILHAND_API_BASE` on the agent's network allowlist.
- `JailhandDockerEnvironment` runs the task container with `seccomp=unconfined`. Docker's
  default seccomp profile stops bubblewrap from creating namespaces. This weakens the
  container boundary for arm 2; it is an eval setting, not a recommendation.

`evals/run-arm2.sh JOBS_DIR TASK...` wraps this command, and `evals/analyze.py JOBS_DIR...`
prints one line per trial with the grade, tokens, cost and the number of jailhand runs.

## Reading results

Per trial, under `<jobs dir>/<time>/<task>__<id>/`:

- `verifier/reward.json`: pass or fail and test counts.
- `agent/claude-code.txt`: Claude Code's event stream. The `result` event has
  `total_cost_usd`, `usage` (output, cache-write, cache-read and uncached input tokens) and
  `num_turns`.
- Arm 2: Freehand's own tokens are in `.jailhand/NAME/out.jsonl` inside the container, not in
  Claude's numbers. Report them separately.

## Skill variants

`skills/jailhand/SKILL.md` is the short skill: what the small model can and cannot do, and
the commands. `evals/variants/jailhand-long/SKILL.md` is the earlier, prescriptive version
(brief templates, when-to-delegate lists, a verify checklist). It uses the same scripts.
To compare them, run arm 2 once per variant with `JAILHAND_SKILL_DIR` pointing at a
directory that holds the variant's `SKILL.md` and a copy of `skills/jailhand/scripts`.
