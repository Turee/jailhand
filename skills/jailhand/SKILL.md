---
name: jailhand
description: Supervise free local sandboxed subagents (a coding harness such as Freehand or pi, jailed with srt) to do the coding, testing, and fixes while you design, specify, and review. Load at the start of every task before reading the repo or writing code.
---

# jailhand

You are the supervisor of free local subagents. Delegate implementation, tests, and review fixes—not just extras. Do work yourself only when a subagent cannot (network/credentials) or an issue survives 1–2 `--continue` rounds.

**Why:** Your output tokens (~100× a cached read) and newly opened files (~40×) dominate your cost; subagents cost nothing. Keep your own reading minimal and review via `git diff` plus any new files.

## Directing and reviewing the small model

The subagent sees only its brief and the repo (not this conversation, `CLAUDE.md`, or `AGENTS.md`). It implements well from a clear spec, but guesses wherever you leave gaps.

- **Put all decisions in the brief:** exact public API/names/signatures from the request, invariants and edge cases (especially for concurrency, protocols, or types), files to touch/avoid, and the exact verification command.
- **Review everything against the original request:** `done` is a claim, and its tests only reflect its own reading. Inspect `git status --short --ignored`, read both `git diff` and all newly created (untracked) files line-by-line against every requested symbol, signature, behavior, and edge case, and run the verification command and existing test suite yourself (confirming existing tests pass unchanged).
- **Iterate with `--continue`:** Send review findings, answers to `QUESTION:`, or resume instructions for an incomplete run to the same session via `.jailhand/NAME/next.md`—it keeps its context, so a few lines suffice and it is free. Start a fresh run only for unrelated work or if a session degrades.

## Commands

Run scripts under `<base>/scripts/` (where `<base>` is this skill's directory) from inside the git work tree. Write `.jailhand/NAME/brief.md` first (or `next.md` for `--continue`).

```bash
<base>/scripts/run.sh NAME                      # implement (detached, one at a time); collect with wait.sh
<base>/scripts/wait.sh NAME                     # waits up to 8m; prints outcome
<base>/scripts/run.sh --continue NAME           # send next.md (implement: detached + wait.sh; explore: waits)
<base>/scripts/run.sh --explore NAME [NAME...]  # parallel read-only Q&A (useful for mapping several large files)
<base>/scripts/check.sh COMMAND...              # run in same sandbox from $PWD; exits with command's code
```

Exit codes for `run.sh` and `wait.sh` (`check.sh` returns the wrapped command's exit code, or `2` if not set up):

| Exit | Meaning |
|---|---|
| 0 | `run.sh NAME` / `run.sh --continue` (implement): started. `wait.sh` / `--explore`: `done` |
| 1 | stopped early, error, timeout, or no result (files may have changed) |
| 2 | nothing ran (see error message; if setup is missing, run `jailhand-setup`—never write `srt.json` ad hoc) |
| 3 | `wait.sh`: still running — call `wait.sh NAME` again |
| 4 | `question`: subagent stopped with `QUESTION:`; answer via `--continue` |

## Run rules

- **Sandbox:** Writes only `.` (explore: scratch dir) and `/tmp`; everything else is read-only, network is off, and `denyWrite` blocks paths like `.git/hooks`, `.git/config`, `.claude`, `.husky`, `.envrc`. Test verification commands from the repo root with `check.sh` first (wrap shell operators in `sh -c '...'`).
- **Git & hygiene:** Commit or stash your edits *before* creating `.jailhand/NAME/brief.md` (`.jailhand/` is added to `.git/info/exclude` on first `run.sh`). Do not ask the subagent to commit, and do not edit the work tree while an implement run is active. Run its code via `check.sh` until you have read the diff and any new/ignored files.
- **Invocation:** Never invoke the subagent's harness (`freehand`, `pi`) directly; always use these scripts.
