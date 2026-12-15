# Prompt iterations, 2026-12-13

Goal: lower the frontier model's cost per task with the jailhand skill while keeping the
pass rate. Each iteration changes `skills/jailhand/SKILL.md` and runs the jailhand arm
(`evals/run-arm2.sh`: Claude Code 2.1.346, `claude-opus-5-5`, medium effort, one system
prompt line that says to load the skill) on three tasks, one attempt each. Cost is the list
price Claude Code reports. One attempt per task is noisy: the same setup on one task has
differed by 20% between runs, so only large and consistent changes mean something.

Prices derived from the runs: output 20 USD per million tokens, cache write (new context)
8, cache read 0.20. In the baseline, output is 45% of the cost, cache writes 34%, cache
reads 21%.

| Iteration | Skill commit | valibot | opa | cliffy | Total | Passed | Subagent runs (explore / implement) |
|---|---|---|---|---|---|---|---|
| baseline (no skill) | - | 4.05 | 1.21 | 1.51 | 6.77 | 3/3 | - |
| 1 | 7239951 | 3.70 | 0.87 | 1.52 | 6.09 | 3/3 | 0 / 1 |
| 2 | 1652d8c | 1.54 | 0.82 | 0.93 | 3.29 | 3/3 | 0 / 4 |
| 3 | ecc0d52 | 1.70 | 0.85 | 0.81 | 3.36 | 3/3 | 0 / 5 |
| 4 | b1b22d2 | 1.16 | 0.90 | 0.67 | 2.73 | 3/3 | 0 / 3 |
| 5 (reverted) | d64bfae | 2.80 (fail) | 0.77 | 0.81 | 4.38 | 2/3 | 0 / 4 |
| 6 | ebff841 | 1.40 | 0.73 | 0.83 | 2.96 | 3/3 | 0 / 7 |

## Iteration 1: the short skill

What the small model can and cannot do, the commands, the sandbox. Result: Claude loaded
the skill in every run and then wrote the feature itself. The only delegation was one
implement run for website documentation pages in valibot. No explore runs. The lower total
is within noise: opa did not delegate at all and still came out 28% cheaper than its
baseline run.

## Iteration 2: state what the agent's own work costs

Added a section with the measured cost split (output 45%, new context 34%, re-reads 21%)
and the sentence that the saving is in the main work: have a subagent write the
implementation and its tests; delegating only extras saves nothing. The description now
says to use the skill at the start of every coding task. (The same commit carries the
review's script fixes.)

Result: total 3.29 against 6.77 for the baseline, 51% lower, and all three tasks pass.
Claude designed the change, wrote a long brief with exact types and behaviour, and handed
the implementation and its tests to a subagent in every run (valibot: two runs). Its own
output fell from 139k to 64k tokens over the three tasks and its new context from 261k
to 156k. This is the first change that is larger than the noise and the same in all tasks.

Per task (baseline -> iteration 2): turns 76 -> 36, 29 -> 25, 29 -> 25; agent minutes
16.1 -> 17.5, 20.4 -> 3.8, 4.7 -> 12.8. Wall time did not improve: Claude waits for the
subagent.

Problems seen:

- cliffy: Claude Code stopped the background subagent after 10 minutes ("[killed]"). The
  work tree was nearly complete and Claude finished it, so the task passed, but a longer
  job would have been lost. Fix for iteration 3: `run.sh NAME` starts the run detached in
  its own session and returns; `wait.sh` waits at most 8 minutes and says to call again.
- opa: `go` failed in the sandbox because srt sets `TMPDIR=/tmp/claude` and that directory
  did not exist, and because the Go build cache is under the read-only home. Claude found
  both with `check.sh` and put the environment variables into the brief. Fix: the scripts
  create `/tmp/claude`.
- cliffy: a `core.543` file was left in the work tree by the subagent run.
- Still no explore runs.

## Iteration 3: detached implement runs (mechanics only)

No change to the wording about what to delegate. `run.sh NAME` starts the run detached,
`wait.sh` waits at most 8 minutes, the scripts create srt's temp directory.

Result: total 3.36, all three pass. This repeats iteration 2 (3.29) within noise, so the
saving of about half holds on a second measurement. The cliffy subagent ran to the end
this time (76 model calls, 89k output tokens of its own) and was not stopped.

Where Claude's remaining cost is, over the three tasks: output 64k tokens (1.28 USD),
new context 155k tokens (1.24 USD), re-reads 4.2M tokens (0.84 USD). Reading is now as
large as writing.

Seen: opa again needed `GOCACHE` set by hand in the brief (the Go build cache is under the
read-only home); valibot tried to start a second implement run for documentation while
the first was going and was refused by the lock; still no explore runs.

## Iteration 4: say that reading is the next cost, point to explore

Added a paragraph: once a subagent does the writing, what you read is the largest part of
what is left; send explore runs for what the design needs and open only the lines they
cite. The scripts also set `GOCACHE` to a directory under `/tmp`.

Result: total 2.73, all three pass. Claude still ran no explore: it reads with its own
`grep` and `sed`. Its new context did fall, from 155k to 119k tokens, so the paragraph may
have made it read less, but this is one measurement and the totals of the same prompt
differed by this much before. In opa Claude did not delegate at all this time and the
run cost about the same (0.90) as with delegation (0.82, 0.85): on that task the
change is small enough that delegation does not matter.

Where Claude's output goes now (cliffy): about 4k tokens are visible (the brief 2.5k,
commands, messages) out of 12k, so most of the rest is thinking. In valibot and opa Claude
still writes the core itself (about 7k tokens of code each) and delegates tests.

## Iteration 5: several implement runs at once (reverted)

Removed the one-at-a-time lock and said that implement runs can go in parallel when their
briefs name different files. Result: valibot failed and cost 2.80; opa and cliffy as before.

The failure is not in Claude's code. A program that the sandbox killed left a core file
(`library/core.1002`) in the work tree, Claude committed it with the rest, and the
grader's `git apply` stopped on the binary file, so none of the implementation was
applied (0/10 new tests). An earlier run had left `core.543` in cliffy without harm. This
is a defect of the scripts that would hit a real user too.

The cost was also higher: Claude used both parallel runs (tests, docs) but spent 66 turns
and 42 minutes, mostly on its own rework of the type design and on waiting. So the change
did not lower the cost. Reverted: the lock and the iteration 4 text are back.

Fixed in the scripts for iteration 6: core files are switched off for everything that
runs in the sandbox (`ulimit -c 0`), and empty dot files that srt leaves in the work tree
for denied paths that do not exist (`.envrc`, `.claude`) are removed after a run. Claude
had noticed those placeholders in three runs and cleaned them by hand.

## Iteration 6: the iteration 4 text again, with the core file fix

Result: total 2.96, all three pass; no core file or placeholder in any patch. Three
measurements of the same wording about delegation (iterations 3, 4, 6) give 3.36, 2.73 and
2.96: a mean of 3.02 against 6.77 for the baseline, 55% lower, with 9 of 9 trials passing.

## Iteration 7: validation on the seven tasks the prompt was not tuned on

The iteration 6 skill, unchanged, on the other seven tasks of the baseline.

| Task | Baseline | With skill | Subagent runs |
|---|---|---|---|
| dateutil | 1.83, fail (66/67) | 1.35, pass | 1 |
| kcp-go | 1.40, pass | 1.17, fail (2/30 new tests) | 1 |
| kea | 2.21, fail (empty patch, harness) | 1.44, fail (11/12) | 2 |
| onedump | 0.93, pass | 0.63, fail (15/82) | 1 |
| skrub | 1.53, pass | 1.24, pass | 1 |
| testem | 1.78, fail (88/90) | 1.39, fail (84/90) | 4 |
| vulture | 1.09, pass | 0.69, fail (4 existing tests) | 1 |
| total | 10.77, 4/7 | 7.91, 2/7 | |

The cost is 27% lower, and quality is worse: three tasks that passed in the baseline
fail, one that failed passes. All ten tasks together: baseline 17.54 USD and 7 passed,
with the skill 10.87 USD (iteration 6 for the three loop tasks) and 5 passed.

The three regressions, each with the subagent's own tests passing and Claude's review
finding nothing:

- kcp-go: the stream multiplexer hangs in a hidden priority test (timeout after 3
  minutes). Claude had seen that the subagent's own priority test was broken, replaced
  the test and went on.
- onedump: the hidden tests of the new `encryption` package do not build against the
  code. The package was written by the subagent from Claude's brief.
- vulture: four existing parametrised tests are missing from the report: their ids
  changed.

So the result on the three loop tasks did not carry over. The prompt was tuned on tasks
where delegation happened to be safe; one run per task also means that each single
pass or fail can be chance, but three against one is the wrong direction.

## Iteration 8: say what failed after delegation, and what to review against

Added to the skill, as measured facts: the three failures above; code whose difficulty is
concurrency, a protocol or a type-level design is design, so write that core yourself;
review against the original request (names, signatures, listed cases, existing tests
unchanged), not against the brief or the subagent's tests. Run on the three regressed tasks.

| Task | Baseline | Iteration 7 | Iteration 8 |
|---|---|---|---|
| kcp-go | 1.40, pass | 1.17, fail | 0.99, pass |
| onedump | 0.93, pass | 0.63, fail | 0.73, pass |
| vulture | 1.09, pass | 0.69, fail | 1.01, pass |
| total | 3.42, 3/3 | 2.49, 0/3 | 2.73, 3/3 |

All three pass again, 20% below the baseline. Claude now wrote the core itself in each
run ("it's concurrency-heavy, so I'm not handing it to the subagent") and delegated the
test suite, then checked the subagent's tests against the request.

## Iteration 9: the iteration 8 skill on the other seven tasks

No change to the skill. With iteration 8 this gives one run of the final skill (commit
18e11c1) on all ten tasks.

| Task | Baseline | Final skill | Subagent runs |
|---|---|---|---|
| cliffy | 1.51, pass | 1.54, pass | 1 |
| dateutil | 1.83, fail (66/67) | 0.90, fail (66/67) | 1 |
| kcp-go | 1.40, pass | 0.99, pass | 1 |
| kea | 2.21, fail (empty patch, harness) | 1.58, fail (11/12) | 1 |
| onedump | 0.93, pass | 0.73, pass | 1 |
| opa | 1.21, pass | 0.82, pass | 1 |
| skrub | 1.53, pass | 0.99, pass | 1 |
| testem | 1.78, fail (88/90) | 1.34, fail (89/90) | 3 |
| valibot | 4.05, pass | 1.51, pass | 3 |
| vulture | 1.09, pass | 1.01, pass | 1 |
| total | 17.54, 7/10 | 11.41, 7/10 | |

The same seven tasks pass as in the baseline, and the cost is 35% lower (17.54 -> 11.41
USD list price). Agent time per task went up, from 9.7 to 17.4 minutes on average:
Claude waits for the subagent (skrub 45 minutes, valibot 36).

## What the nine iterations say

- Claude does not delegate the main work until the skill states what its own work costs
  (iteration 2). After that it delegates in every run.
- Told only about cost, it delegates too much: cost fell by about half on the three loop
  tasks, but on the seven other tasks three that passed alone failed (iteration 7).
- Told also what failed and what to review against, it writes the hard core itself and
  delegates tests and surrounding code: the baseline's passes are kept at 35% lower cost
  (iterations 8 and 9).
- It never used an explore run in 37 trials. Its own grep is cheaper for it than a brief.
- Parallel implement runs did not lower the cost (iteration 5, reverted).

Limits: one run per task and arm, so a single pass or fail can be chance, and totals of
the same prompt on the same three tasks ranged from 2.73 to 3.36. The skill text now
quotes failures from these same tasks, so the ten tasks are no longer a clean test of it;
a fresh set of tasks is needed to confirm the 35%.

## Run 10: supervisor role, continued sessions, subagent skill (3638f49 / 4e00d4c)

Changes since iteration 9: the skill says the agent's task is to delegate any task and
review (the advice to write the hard core itself is gone); `run.sh --continue NAME`;
every subagent gets `skills/jailhand/subagent/SKILL.md` and can stop with a `QUESTION:`.
The standing line in the system prompt says to always load the skill and follow it.
All ten tasks, one run each, agent time limit 90 minutes (was 54).

| Task | Cost | Result | Minutes | Implement runs | Continued |
|---|---|---|---|---|---|
| cliffy | $0.72 | pass | 16 | 1 | 0 |
| dateutil | $0.68 | pass 67/67 | 8 | 1 | 0 |
| kcp-go | $0.61 | pass 30/30 | 31 | 1 | 0 |
| kea | $1.02 | fail 2/12 | 27 | 1 | 1 |
| onedump | $0.72 | fail 15/82 | 17 | 2 | 0 |
| opa | $0.57 | pass | 14 | 1 | 1 |
| skrub | $0.66 | pass | 44 | 1 | 0 |
| testem | $0.91 | fail 80/90 | 43 | 3 | 0 |
| valibot | $1.42 | pass | 19 | 3 | 1 |
| vulture | $0.82 | pass | 14 | 1 | 1 |
| **Total** | **$8.10** | **7/10** | 23.3 mean | | |

Against the baseline ($17.54, 7/10) the cost is 54% lower; against iterations 8 and 9
($11.41, 7/10) it is 29% lower. The passing set differs: dateutil passes for the first
time, onedump fails again as in iteration 7 (the hidden `encryption` tests do not build
against the subagent's package), kea and testem fail as in every run. No subagent asked a
question, and no explore run was used. Four of ten trials continued a session for review
findings.

## Run 11: Sonnet 5.5 at xhigh effort, alone and with jailhand (2026-12-15)

`claude-sonnet-5-5`, `xhigh`, Claude Code 2.1.347, one run per task, 3-hour limit, two
trials at a time per arm. The skill is the shortened version with `subagent/ROLE.md`,
run from the work tree on top of `aa62d97` before it was committed.

| Task | Sonnet alone | Min | Sonnet + jailhand | Min |
|---|---|---|---|---|
| cliffy | $2.39 pass | 12 | $1.09 pass | 13 |
| dateutil | $2.94 fail 65/67 | 16 | $0.66 fail 66/67 (rerun) | 10 |
| kcp-go | $3.44 pass (rerun) | 34 | $0.82 pass (rerun) | 40 |
| kea | $4.53 fail 11/12 (rerun) | 33 | $1.72 fail 11/12 (rerun) | 41 |
| onedump | $1.47 fail 15/82 | 10 | $0.58 pass (rerun) | 15 |
| opa | $1.17 pass | 15 | $0.56 pass | 11 |
| skrub | $2.29 pass | 18 | $0.73 pass | 35 |
| valibot | $4.46 pass | 29 | $1.19 pass | 29 |
| vulture | $2.56 fail, 4 existing tests | 16 | $0.88 pass | 15 |
| **Nine tasks** | **$25.25, 5/9** | 20 mean | **$8.23, 7/9** | 23 mean |
| testem | $2.99 fail 84/90 (rerun) | 19 | not completed | |

With jailhand the nine tasks cost 67% less and two more pass (onedump, vulture).

"Rerun": the account's usage limit cut the first trial, so it was replaced. The cut
onedump trial with jailhand had already passed 82/82. The testem rerun with jailhand was
stopped when the operator ended the bench.

On the same nine tasks: Opus medium alone $15.76, 7/9; Opus medium with the run 10 skill
$7.19, 7/9. Those runs used an older Claude Code, and run 10 a longer skill, so they do
not isolate the model.
