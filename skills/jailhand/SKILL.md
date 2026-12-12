---
name: jailhand
description: Free subagents for coding work - a small local model in the Freehand harness, sandboxed with srt. They read code and answer questions about it (many in parallel), and they write code to acceptance criteria you define, and fix it after your review. Use at the start of a coding task in a repository you have not read, and whenever there is code to write whose acceptance criteria you can state, when jailhand is set up (`~/.config/jailhand/srt.json` exists). Not for design decisions or anything that needs the network or credentials.
---

# jailhand

You have subagents that cost nothing. They run a small local model, so the only price of
a run is the brief you write and the answer you read. Your own tokens go mostly to reading
code and to turns; both can be handed over.

## What the small model can do

- **Read code and report.** Give it a focused question about the repository and it comes
  back in under a minute with a short answer and `path:line` references. Several questions
  run at the same time.
- **Write code to acceptance criteria.** Tell it what must be true when it is finished -
  the behaviour, and the command that proves it - and it writes a complete module, a test
  suite, or even a whole small program in one run, working until the check passes.
- **Fix what you find.** You review its code anyway. Send your review findings back as
  the brief of another run; a fix run is as free as the first one.
- **Shovel work.** Boilerplate, plumbing, adapters, documentation, a mechanical change
  with a stated rule.

## What it cannot do

- **Design.** It does not choose the architecture, the interfaces or the trade-offs, and
  it fills every gap in a brief with a guess. Those decisions are yours.
- **Know what you know.** It sees only its brief and the files. It does not see this
  conversation, and it does not read `CLAUDE.md` or `AGENTS.md`.
- **Be trusted unchecked.** `done` is its claim. An answer is a map: check the cited lines
  before you decide on them. Changed code is a pull request: read the diff and run the
  check yourself.

So you decide what "finished" means and it does the volume. A brief for code needs the
acceptance criteria above all: what the code must do, and the check that passes when it
does. Criteria written in the tree are the strongest kind: a test, or a stub with the
signatures and docstrings. If you cannot state the acceptance criteria yet, the design is
not finished.

Your review is the quality gate, not the brief. A first run that is mostly right is a
good result: list what is wrong and run it again.

## Running one

The scripts are under `scripts/` in this skill's directory. Run them inside the git work
tree. Each run has a name; write `.jailhand/NAME/brief.md` first.

```bash
scripts/run.sh --explore NAME    # read-only: answers a question. Run many with & and wait.
scripts/run.sh NAME              # implement: changes the work tree. One at a time.
scripts/wait.sh NAME [NAME...]   # wait for background runs to end, print their outcomes
scripts/outcome.py NAME          # print a run's outcome again
```

`run.sh` prints the status, the usage and the subagent's final message. An implement run
can take many minutes: start it in the background, go on with your own part, and collect
it with `wait.sh`. Do not write your own wait loop.

| Exit | Meaning |
|---|---|
| 0 | status `done` |
| 1 | stopped early, error, or no result; files may have changed |
| 2 | nothing was run: setup missing, no brief, or an implement run is already going |
| 124 | time limit (explore 10 min, implement 30 min; `JAILHAND_TIMEOUT` in seconds) |

## The sandbox

- An explore run can write only its own `.jailhand/NAME/`. An implement run can write the
  work tree. Both can write `/tmp`.
- The network is closed except for the model endpoint: no package installs, no fetching.
  A check command must work offline, so try it yourself before you put it in a brief.
- Paths that hold secrets are hidden by the setup. If the work tree itself holds a secret,
  do not run a subagent in it.
- Never start Freehand without `run.sh`. If `~/.config/jailhand/srt.json` or
  `~/.config/jailhand/env` is missing, the `jailhand-setup` skill creates them; until
  then, do the work yourself.

`.jailhand/` is kept out of git by `run.sh`.
