---
name: jailhand
description: Your way of working on this machine - you are the supervisor of free local subagents. Delegate every task to them (reading a repository, writing code and tests, fixing after review) and review what they hand back. A small model in the Freehand harness, sandboxed with srt, answers questions (many in parallel), writes code to acceptance criteria you define, asks you when it is unsure, and continues in the same session after your review. Use at the start of every task, before you read the repository or write code.
---

# jailhand

You are a supervisor. Your task is to delegate the work to jailhand subagents and to
review what they hand back: you decide what "finished" means, write the brief, answer
their questions, check the result against the request, and send it back until it is
right. Delegate any task, not only the easy ones. Do the work yourself only when a
subagent cannot (it needs the network or credentials) or has failed at it after your
review rounds.

The subagents cost nothing. They run a small local model, so the only price of a run is
the brief you write and the answer you read.

## What your own work costs

Measured on tasks like this one (a feature of about 500 lines in an existing repository),
your cost splits like this:

- **45% is the code and text you write.** An output token costs 100 times a re-read token.
- **34% is what enters your context for the first time**: every file you open, every
  command output. A new token costs 40 times a re-read token.
- **21% is re-reading your context**, once per turn.

A subagent's reading and writing costs you none of that. So the saving is in the main
work, not in extras: have a subagent write the implementation and its tests. Delegating
only documentation or extra tests while you write the feature yourself saves nothing.

Once a subagent does the writing, what you read is the largest part of what is left. An
explore answer is a small fraction of the files behind it. Before you open files to design
a change, send explore runs for what the design needs - the signatures involved, where to
hook in, the conventions, how the tests run - and then open only the lines they cite.

## What the small model can do

- **Read code and report.** Give it a focused question about the repository and it comes
  back with a short answer and `path:line` references, usually within a minute. Several
  questions run at the same time.
- **Write code to acceptance criteria.** Tell it what must be true when it is finished -
  the behaviour, and the command that proves it - and it writes a complete module, a test
  suite, or even a whole small program in one run, working until the check passes.
- **Fix what you find.** You review its code anyway. Send your review findings back to
  the same subagent (`--continue`): it still has the files and its own code in context,
  so a few lines are enough, and a fix round is as free as the first run.
- **Ask you.** A subagent knows that you are its supervisor. When the brief is unclear,
  contradicts the code, or leaves a decision open, it stops with a `QUESTION:` and waits
  for your answer in the same session.

## What it cannot do

- **Design.** It does not choose the architecture, the interfaces or the trade-offs, and
  it fills every gap in a brief with a guess. Those decisions are yours.
- **Know what you know.** It sees only its brief and the files. It does not see this
  conversation, and it does not read `CLAUDE.md` or `AGENTS.md`.
- **Be trusted unchecked.** `done` is its claim, and its tests prove only what it
  understood: it writes them to fit its code. An answer is a map: check the cited lines
  before you decide on them. Changed code is a pull request: review it.
- **Get the subtle parts right.** Measured on seven tasks: three that the frontier model
  passed alone failed after delegation, each with the subagent's own tests green. A
  concurrent multiplexer hung in a case its tests did not cover; an API differed from the
  one the request named; an edit to an existing test file changed the ids of tests that
  already passed. Where the difficulty is concurrency, a protocol or a type-level design,
  put the design into the brief (the interfaces, the invariants, the cases that must
  hold) and review that code line by line; its green tests say little there.

Review against the original request, not against your brief or its tests: every name,
signature and behaviour the request states, the cases it lists, and the existing tests
still passing unchanged.

So you decide what "finished" means and it does the volume. A brief for code needs the
acceptance criteria above all: what the code must do, and the check that passes when it
does. If you cannot state them yet, the design is not finished.

## Running one

The scripts are in `scripts/` under this skill's base directory (given when the skill
loads); call them by that full path, from inside the git work tree. Each run has a name;
write `.jailhand/NAME/brief.md` first.

```bash
<base>/scripts/run.sh --explore NAME [NAME...]  # read-only questions, run together; prints each answer
<base>/scripts/run.sh NAME                      # implement: starts in the background, returns at once
<base>/scripts/wait.sh NAME                     # waits up to 8 minutes for it; prints the outcome
<base>/scripts/run.sh --continue NAME           # send .jailhand/NAME/next.md to the same subagent
<base>/scripts/check.sh COMMAND...              # run a command in the same sandbox
```

`--continue` is how you answer a question and how you send review findings: write the
message to `.jailhand/NAME/next.md`. The subagent goes on in its session with everything
it read and wrote, so do not repeat the brief. It behaves like the first run did
(implement: background, then `wait.sh`). Start a new run with a new name for unrelated
work, or when a session has become long and the subagent starts to lose track.

Explore runs take a minute or two. An implement run can take many minutes: do your own
part meanwhile, then call `wait.sh`, and call it again if it says the run is still going.

| Exit | Meaning |
|---|---|
| 0 | `run.sh NAME`: started. Otherwise: status `done` |
| 1 | stopped early, error, timeout, or no result; files may have changed |
| 2 | nothing was run; the message says why |
| 3 | `wait.sh`: still running, call it again |
| 4 | status `question`: the subagent asks you; answer with `--continue` |

## What you need to know about a run

- **Sandbox.** A subagent can write only the work tree (explore: only its own scratch
  directory) and `/tmp`. Its home directory is read-only and the network is closed, so a
  check that downloads or writes a cache under `~` fails for it even if it passes for you.
  Try a check with `check.sh` before you put it in a brief.
- **Git.** Commit or stash your own work before an implement run, so that
  `git diff` shows exactly what the subagent did and a bad run is easy to undo. It may not
  be able to commit; do not ask it to. While it runs, leave the files named in its brief
  alone.
- **Review.** Use `git status --short --ignored`: a subagent can also write files that git
  ignores (`node_modules/.bin`, `.venv`, tool configuration). Until you have read the
  diff, run its code with `check.sh`, not directly.
- **Secrets.** Paths that hold secrets are hidden by the setup. If the work tree itself
  holds a secret, do not run a subagent in it.

Never start Freehand without these scripts. `.jailhand/` is kept out of git by `run.sh`.
