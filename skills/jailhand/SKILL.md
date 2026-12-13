---
name: jailhand
description: Delegate reading and writing code to free local subagents to save your own tokens. A small model in the Freehand harness, sandboxed with srt, answers questions about a repository (many in parallel) and writes code to acceptance criteria you define, then fixes it after your review. Use at the start of every coding task, before you read the repository or write code. Not for design decisions or anything that needs the network or credentials.
---

# jailhand

You have subagents that cost nothing. They run a small local model, so the only price of
a run is the brief you write and the answer you read.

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
- **Fix what you find.** You review its code anyway. Send your review findings back as
  the brief of another run; a fix run is as free as the first one.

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
  already passed. Code whose difficulty is concurrency, a protocol or a type-level design
  is design: write that core yourself and delegate what surrounds it.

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
<base>/scripts/check.sh COMMAND...              # run a command in the same sandbox
```

Explore runs take a minute or two. An implement run can take many minutes: do your own
part meanwhile, then call `wait.sh`, and call it again if it says the run is still going.

| Exit | Meaning |
|---|---|
| 0 | `run.sh NAME`: started. Otherwise: status `done` |
| 1 | stopped early, error, timeout, or no result; files may have changed |
| 2 | nothing was run; the message says why |
| 3 | `wait.sh`: still running, call it again |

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
