# Harness adapters

A harness is the program that runs the small model as a coding agent (Freehand, pi).
`run.sh` does everything that is the same for all of them: the sandbox, the run
directory, the prompt, the time limit, detaching and locks. An adapter holds the rest.
`JAILHAND_HARNESS` in `~/.config/jailhand/env` selects it (default `freehand`); the name
is recorded in `.jailhand/NAME/harness`, and a continued run uses the recorded one.

To add a harness `X`, add two things.

## 1. `X.sh`, sourced by `run.sh` outside the sandbox

| Name | What it is |
|---|---|
| `harness_bin` | The program that must be on `PATH`. |
| `harness_prepare HOME` | Called before every run and continuation. `HOME` is the run's own state directory (writable in the sandbox, kept between continuations). Export the variables that make the harness keep its sessions and settings there, and write any settings file it needs. It must not read the user's own configuration of the harness: that holds logins and is hidden in the sandbox. Do not write the API key to disk. |
| `harness_has_session HOME` | Returns 0 when `HOME` holds a session that can be continued. |
| `harness_cmd` | The command line as one string. `srt` runs it with `sh -c` inside the sandbox, in the work directory. |

`harness_cmd` can use these environment variables:

- `JAILHAND_API_BASE`, `JAILHAND_MODEL`, `JAILHAND_API_KEY`: the OpenAI-compatible
  endpoint of the small model.
- `JAILHAND_PROMPT`: the file that holds the message to send.
- `JAILHAND_CONTINUE`: `1` when the message continues the session in `HOME`, else empty.

The command must run without a terminal and without asking for approval, write its
events to stdout (they become `.jailhand/NAME/out.jsonl`), and exit when the agent has
finished its turn.

## 2. A reader in `outcome.py`

Add a function to `READERS` that takes the lines of `out.jsonl` and returns
`{"status", "summary", "usage"}`, or `None` when the stream shows no finished turn:

- `status`: `done` when the agent ended its turn normally; any other word otherwise.
- `summary`: the agent's final message.
- `usage`: `model_calls`, `tool_calls`, `input_tokens`, `cached_tokens`, `output_tokens`.

Do not derive the status from the exit code. `QUESTION:` handling, timeouts and the exit
codes of `run.sh` and `wait.sh` are the same for every harness and need nothing here.

## Check

Run an explore run, an implement run, a `--continue`, and a run whose brief makes the
subagent answer with `QUESTION:`; then the proof step of the `jailhand-setup` skill.
