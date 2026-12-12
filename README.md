# jailhand

Skills that let a coding agent hand the bulk of its reading and writing to free subagents:
the [Freehand](https://github.com/microsoft/FreeHand) harness on a small local model,
jailed with Anthropic's [sandbox runtime](https://github.com/anthropic-experimental/sandbox-runtime)
(`srt`). A subagent can write only the work tree and reach only the model endpoint.

- `skills/jailhand-setup/`: one-time setup per machine. Checks the tools, records the
  model endpoint, writes the sandbox settings and proves the sandbox.
- `skills/jailhand/`: what the small model can and cannot do, what the agent's own work
  costs, and the commands. `scripts/` holds the helpers: `run.sh` (explore runs, read-only
  and in parallel; implement runs in the work tree), `wait.sh`, `outcome.py`, `check.sh`.
- `evals/`: the comparison of Claude alone against Claude with the skill on DeepSWE.

## Requirements

Installed by you, on the machine where the agent runs:

- `freehand` (`pip install freehand-ai`)
- `srt` (`npm install -g @anthropic-ai/sandbox-runtime`, 0.0.83 or newer), with `bwrap`
  (bubblewrap), `socat` and `rg` (ripgrep)
- `git`, `python3`, `timeout` (coreutils)
- An OpenAI-compatible endpoint for the small model.

## Install

Copy or link `skills/jailhand` and `skills/jailhand-setup` into `~/.claude/skills/` (or a
project's `.claude/skills/`), then ask the agent to run the jailhand setup. Tell the agent
in `CLAUDE.md` that the subagents exist, for example: "Free jailhand subagents are
available on this machine. Load the jailhand skill before you start a coding task."
Without such a line the agent rarely loads the skill by itself.
