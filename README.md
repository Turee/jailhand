# jailhand

A skill that lets a coding agent hand a well-specified, module-level task to a cheap
subagent: the [Freehand](https://github.com/microsoft/FreeHand) harness on a small model,
jailed with Anthropic's [sandbox runtime](https://github.com/anthropic-experimental/sandbox-runtime)
(`srt`). The subagent can write only the work directory and reach only the model endpoint.

There is no wrapper program. The skill carries the commands.

- `skills/jailhand/SKILL.md`: when to delegate, how to write the brief, how to run the
  subagent in the sandbox, how to read and verify the result.
- `evals/`: the comparison of Claude alone against Claude with the skill on DeepSWE.

## Requirements

Installed by you, on the machine where the agent runs:

- `freehand` (`pip install freehand-ai`)
- `srt` (`npm install -g @anthropic-ai/sandbox-runtime`), with `bwrap` (bubblewrap) and `socat`
- `python3`
- An OpenAI-compatible endpoint for the small model, given as `JAILHAND_API_BASE`,
  `JAILHAND_MODEL` and `JAILHAND_API_KEY`.

## Install the skill

Copy or link `skills/jailhand` into `~/.claude/skills/` (or a project's `.claude/skills/`).
