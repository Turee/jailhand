---
name: jailhand
description: Hand the shovel work of a coding task to free subagents - the Freehand harness on a small local model, each in a sandbox (Anthropic's sandbox runtime, srt) - and keep the hard parts for yourself. Two kinds of run - explore (read-only questions about the code, many in parallel) and implement (write a well-specified module, tests, boilerplate or a mechanical change in the work tree). Use at the start of any coding task in a repository you have not read yet, and whenever there is code to write that you can specify exactly, when jailhand is set up on the machine (`~/.config/jailhand/srt.json` exists). Not for design decisions, debugging with an unknown cause, or anything needing the network or credentials.
---

# jailhand

The subagents cost nothing: they run on a small local model. What you spend is only the
brief you write and the answer you read. Your own tokens are the expensive resource, and
most of them go to reading code and to turns, not to writing.

So split every task like this:

- **You**: decide what to build, design the interfaces, write the hard parts, integrate,
  review, and answer the user.
- **The subagents**: the shovel work. Finding things in the code, summarising modules,
  writing a module to your specification, writing tests, boilerplate, mechanical edits.

The small model implements well from a clear specification, even a large program. Do not
trust it with design: it does not choose the architecture, the interfaces or the
trade-offs. It works for you; you stay responsible for the result.

## Setup

This skill needs the one-time setup done by the `jailhand-setup` skill. It is done when
both files exist:

```bash
ls ~/.config/jailhand/srt.json ~/.config/jailhand/env
```

If one is missing, do not delegate: tell the user to run `jailhand-setup` (or run it when
they ask), and do the work yourself meanwhile. Never write the sandbox settings ad hoc.

## The two kinds of run

The helper scripts are in this skill's directory (the base directory given when the skill
loads), under `scripts/`. Each run has a name and its own directory `.jailhand/NAME/` in
the git work tree; you write `.jailhand/NAME/brief.md` first.

| | Explore | Implement |
|---|---|---|
| Command | `<skill dir>/scripts/run.sh --explore NAME` | `<skill dir>/scripts/run.sh NAME` |
| Can write | only `.jailhand/NAME/` - the work tree is read-only | the work tree |
| At the same time | as many as you like | one |
| Time limit | 10 minutes | 30 minutes |
| You get | an answer with `path:line` evidence | changed files |

In both, the sandbox lets the subagent reach only the model endpoint and hides the paths
that hold secrets. If the work tree itself holds a secret (a `.env` file, a key), move it
out or do not delegate. Never run Freehand without `run.sh`.

## Explore: ask before you read

Before you open many files yourself, split what you need to know into focused questions
and send them all at once. Read the answers, then open only the files that matter.

Good questions have a factual answer that is in the code:

- Where is X implemented, and what calls it?
- What is the public interface of module M (signatures, types, errors)?
- How are the tests run, and which tests cover feature F?
- What conventions does this code follow for errors, logging, naming, file layout?
- Where would a new option have to be wired in (parser, config, docs, tests)?

Do not ask for judgement ("how should we design ...", "is this approach good").

A brief for an explore run, `.jailhand/NAME/brief.md`:

```markdown
# Question
<One focused question. Say what you will use the answer for.>

# Where to look
<Paths or directories to start from, if you know any.>

# Answer format
At most <N> lines. Each fact with `path:line`. Quote the key lines of code.
If you cannot find something, write "not found" instead of guessing.
```

Run them in parallel and wait:

```bash
for n in entrypoints tests-layout config-loading; do
  <skill dir>/scripts/run.sh --explore "$n" > ".jailhand/$n/answer.txt" 2>&1 &
done; wait
cat .jailhand/*/answer.txt
```

One question per run: three small runs are faster and better than one large one. Ask for
short answers, because you pay for every line you read.

Treat the answers as a map, not as proof. Before you base a decision on a fact, open the
cited lines and check it. An answer without `path:line` is a guess.

## Implement: hand over the writing

Delegate when you can write down exactly what is wanted:

- A new module, file or function family with a clear boundary.
- Tests for behaviour you specify.
- Boilerplate: CLI flags, config plumbing, serialisers, adapters, documentation.
- A mechanical change with a clear rule, applied over files you list.

Write it yourself when:

- It is the hard part: subtle concurrency, tricky algorithms, the core of the design.
- It is wiring spread thinly over many existing files. Explaining it costs more than doing it.
- It is small. A brief costs more than a 30-line edit.
- The cause of a bug is unknown.

The usual order for a feature: explore in parallel, design, delegate the new modules one
after the other while you write the hard parts and the wiring, then integrate and verify.
While an implement run is going, work only on files its brief does not name.

A brief for an implement run, `.jailhand/NAME/brief.md`. The brief is everything the
subagent knows: it does not see your conversation and does not read `AGENTS.md` or
`CLAUDE.md`.

```markdown
# Task
<One paragraph: what to build and why it exists.>

# Files
- Create or change: <exact paths>
- Do not change: <tests, public interfaces, anything else that must stay>

# Interface
<Exact signatures, types, exported names, error behaviour. Paste, do not describe.>

# Behaviour
<Rules, edge cases, examples with inputs and expected outputs.>

# Context
<Paths of existing files to read first, and the conventions to follow (style, helpers to reuse).>

# Check
Run `<exact command>` in the current directory. It must pass. Do not install anything and
do not copy tools or libraries into the directory; if the command cannot run, stop and say so.

# Done
Stop when the check passes. Report what you built and anything you could not do.
```

Rules for a good brief:

- Decide everything that needs judgement yourself and write the decision down. A small
  model fills gaps with guesses.
- Make sure the check command works **before** you delegate: run it once yourself. If the
  test tool is missing, the subagent wastes its run trying to obtain it.
- Point at files by path instead of pasting long code. The subagent can read the whole tree.
- One module per brief. Two briefs are better than one brief with two goals.

Run it in the background if your harness allows, and go on with your own part:

```bash
<skill dir>/scripts/run.sh NAME
```

## Read the outcome

`run.sh` ends by printing the outcome. To print it again:

```bash
<skill dir>/scripts/outcome.py NAME
```

It prints the status, the usage and the subagent's final message. Both scripts exit with:

| Exit | Status | Meaning |
|---|---|---|
| 0 | `done` | The subagent says it finished. That is a claim, not a proof. |
| 1 | `stopped_max_turns`, `stopped_max_cost`, `stopped_refusal`, `error`, `no_result` | Incomplete. Files may still have been changed. |
| 2 | - | `run.sh` only: setup missing, no brief, not a git work tree, or a run already going. Nothing was run. |
| 124 | `timeout` | `run.sh` only: the time limit was reached. Files may have been changed. |

The status comes from Freehand's last `result` event, not from its exit code: Freehand
also exits 0 when it stops on a turn limit, a cost limit or a refusal.

## Verify an implement run, then keep or discard

Always, whatever the status says:

1. `git status --short` and `git diff` - look at what changed. Check that nothing outside
   the brief's file list changed, that tests were not edited or weakened, and that no
   copied tools, caches or secrets were left in the tree. Delete stray files.
2. Run the check command yourself.
3. Read the new code as you would review a pull request. Small models leave plausible
   code that misses an edge case of the brief.

Then decide:

- **Good**: keep it and go on.
- **Close** (a few failing cases, style problems): fix it yourself. That is usually
  cheaper than another run.
- **Wrong in a way the brief explains**: improve the brief (the missing decision, the
  misread rule), undo the subagent's changes to the files it touched, and run once more.
- **Wrong twice**: stop delegating this part and do it yourself.

Do not commit `.jailhand/`. Tell the user which parts were delegated and what you verified.
