# jailhand

Skills that let a coding agent hand the bulk of its reading and writing to free subagents:
the [Freehand](https://github.com/microsoft/FreeHand) harness on a small local model,
jailed with Anthropic's [sandbox runtime](https://github.com/anthropic-experimental/sandbox-runtime)
(`srt`). A subagent can write only the work tree and `/tmp`, and reach only the model endpoint.

- `skills/jailhand-setup/`: one-time setup per machine. Checks the tools, records the
  model endpoint, writes the sandbox settings and proves the sandbox.
- `skills/jailhand/`: supervisor instructions for delegating and reviewing work, and the
  commands. `scripts/` holds the helpers: `run.sh` (explore runs, read-only and in
  parallel; implement runs in the work tree), `wait.sh`, `outcome.py`, `check.sh`.
- `evals/`: the comparison of Claude alone against Claude with the skill on DeepSWE.

## Requirements

Installed by you, on the machine where the agent runs:

- `freehand` (`pip install freehand-ai`)
- `srt` (`npm install -g @anthropic-ai/sandbox-runtime`, 0.0.83 or newer), with `bwrap`
  (bubblewrap), `socat` and `rg` (ripgrep)
- `git`, `python3`, `timeout` (coreutils; `gtimeout` on macOS), `curl`
- An OpenAI-compatible endpoint for the small model.

## Install

Copy or link `skills/jailhand` and `skills/jailhand-setup` into `~/.claude/skills/` (or a
project's `.claude/skills/`), then ask the agent to run the jailhand setup. The setup offers to
add this line to `CLAUDE.md`; without it the agent rarely loads the skill by itself:

> Free jailhand subagents are available on this machine. Always load the jailhand skill
> before you start a task and follow it: delegate the work to jailhand subagents and
> review what they hand back.

`skills/jailhand/subagent/ROLE.md` is prepended to every subagent's prompt by `run.sh`.
It states the subagent's role and that it can stop with a `QUESTION:` for its supervisor,
who answers with `run.sh --continue NAME` in the same session.
