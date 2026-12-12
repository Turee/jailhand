---
name: jailhand
description: Delegate a well-specified, module-level coding task to a cheap subagent - the Freehand harness on a small model - running in a sandbox (Anthropic's sandbox runtime, srt) that can write only the work directory and reach only the model endpoint. Use when you have a module, a file or a function family to implement whose interface, behaviour and test command you can write down completely, and `JAILHAND_API_BASE` is set. Do not use for exploration, design decisions, debugging with an unknown cause, or changes spread thinly over many files.
---

# jailhand

You hand one implementation task to a small model and get back files in your work tree. You
stay responsible for the result: you write the brief, you run the tests yourself afterwards,
you review the diff. The subagent saves your output tokens on the bulk of the implementation;
it does not replace your judgement.

## When to delegate

Delegate when all of these hold:

- The work is one module (a file or a few closely related files) with a clear boundary.
- You can state the interface exactly: names, signatures, types, error behaviour.
- A command exists that checks it (tests, a type check, a build), and it runs in the work
  directory without network access.
- Writing it yourself would take many output tokens (roughly more than 150 lines of code).

Do the work yourself when:

- You do not yet know what to build. Explore and decide first, then delegate the parts.
- The change is small. A brief costs more than a 30-line edit.
- The task needs the network, credentials, or files outside the work directory.
- The cause of a bug is unknown.

A large task is usually: you read the code and design the change, you split it into
modules, you delegate each module (one run per module, one after the other in the same
tree), you integrate and fix what is left.

## Before the first run

Check the tools once, and stop with a clear message to the user if one is missing. Do not
install them yourself unless the user asks.

```bash
for t in srt freehand bwrap socat python3; do command -v "$t" >/dev/null || echo "missing: $t"; done
: "${JAILHAND_API_BASE:?set JAILHAND_API_BASE, e.g. http://host/v1}" "${JAILHAND_MODEL:?set JAILHAND_MODEL}" "${JAILHAND_API_KEY:?set JAILHAND_API_KEY}"
```

- `JAILHAND_API_BASE`: an OpenAI-compatible Chat Completions base URL, ending in `/v1`.
- `JAILHAND_MODEL`: the model name at that endpoint.
- `JAILHAND_API_KEY`: its key. Never write the key into a file, the brief or a commit.

## 1. Write the brief

The brief is everything the subagent knows. It does not see your conversation, and it
does not read `AGENTS.md` or `CLAUDE.md`. Write `.jailhand/brief.md` in the work directory:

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
- Give the check command and make sure it works **before** you delegate: run it once
  yourself. If the test tool is missing in the environment, the subagent wastes its run
  trying to obtain it.
- Point at files by path instead of pasting long code. The subagent can read the whole tree.
- One module per brief. Two briefs are better than one brief with two goals.

## 2. Run the subagent in the sandbox

Run this in the work directory (the root of the git work tree you want changed). It writes
the sandbox settings, keeps `.jailhand/` out of git, and starts Freehand under `srt`.

```bash
mkdir -p .jailhand/home && grep -qxF '.jailhand/' .git/info/exclude 2>/dev/null || echo '.jailhand/' >> .git/info/exclude
host=$(python3 -c 'import os,urllib.parse as u; print(u.urlparse(os.environ["JAILHAND_API_BASE"]).hostname)')
nested=$([ -f /.dockerenv ] && echo true || echo false)
cat > .jailhand/srt.json <<EOF
{
  "network": { "allowedDomains": ["$host"], "deniedDomains": [] },
  "filesystem": {
    "denyRead": ["~/.ssh", "~/.gnupg", "~/.aws", "~/.netrc", "~/.config/gh", "~/.config/gcloud",
                 "~/.claude/.credentials.json", "~/.claude.json", "~/.docker/config.json", "~/.npmrc", "~/.pypirc"],
    "allowWrite": [".", "/tmp"],
    "denyWrite": [".git/hooks", ".git/config"]
  },
  "enableWeakerNestedSandbox": $nested
}
EOF
FREEHAND_HOME="$PWD/.jailhand/home" timeout -k 10 "${JAILHAND_TIMEOUT:-1800}" \
  srt -s .jailhand/srt.json -c 'freehand --provider openai-chat --api-base "$JAILHAND_API_BASE" --model "$JAILHAND_MODEL" --api-key-env JAILHAND_API_KEY -p - --json < .jailhand/brief.md' \
  > .jailhand/out.jsonl 2> .jailhand/err.txt
echo "exit $?"
```

What the sandbox does:

- **Writes** only in the work directory and `/tmp`. Git hooks and git config are read-only.
- **Network** only to the model endpoint's host. Everything else is refused by a proxy.
- **Reads** are open, so that toolchains and harness paths work. The `denyRead` list hides
  paths that hold secrets. **Add every other path on this machine that holds a secret**
  (key files, `.env` files outside the work tree, cloud or registry credentials) to
  `denyRead` before the run. The subagent cannot send data anywhere but the model endpoint,
  but it can copy what it reads into the work tree.
- The key is visible to the subagent in its environment. Use a key that only reaches the
  model endpoint.

Notes:

- The command takes minutes. Run it in the background if your harness allows, and do other
  work that does not touch the same files.
- The default limit is 30 minutes (`JAILHAND_TIMEOUT`, seconds). Exit code 124 means the
  limit was reached.
- In a Docker container the container needs `seccomp=unconfined` for the sandbox to start.
  If `srt` fails with "No permissions to create new namespace", the sandbox is not
  available: tell the user, and do the work yourself. Never run Freehand without `srt`.
- Do not delegate two briefs at once in the same work directory.

## 3. Read the outcome

The exit code is **not** the outcome: Freehand also exits 0 when it stops on a turn limit,
a cost limit or a refusal. Read the last `result` event:

```bash
python3 - <<'EOF'
import json
r = None
for line in open(".jailhand/out.jsonl"):
    try: e = json.loads(line)
    except ValueError: continue
    if e.get("type") == "result": r = e
if r is None: print("NO RESULT: the run was cut off; see .jailhand/err.txt")
else:
    print("status:", r["status"]); print("usage:", r.get("usage")); print(r.get("summary", ""))
EOF
```

- `status: done` - the subagent says it finished. That is a claim, not a proof.
- Any other status (`stopped_max_turns`, `stopped_max_cost`, `stopped_refusal`, `error`),
  or no result - the work is incomplete. Files may still have been changed.

## 4. Verify, then keep or discard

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
  misread rule), `git checkout -- . && git clean -fd -e .jailhand` to reset, and run once more.
- **Wrong twice**: stop delegating this task and do it yourself. Tell the user what the
  subagent could not do.

Do not commit `.jailhand/`. Report to the user which parts were delegated and what you
verified.
