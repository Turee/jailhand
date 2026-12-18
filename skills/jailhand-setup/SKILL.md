---
name: jailhand-setup
description: One-time setup of jailhand on a machine - check that srt, the subagent's harness (Freehand or pi), bubblewrap and socat are installed, record the small model's endpoint, write the sandbox settings (network allowlist, write limits, denied reads for paths that hold secrets) and prove the sandbox with a test run. Use when the user asks to set up or repair jailhand, or when the jailhand skill reports that `~/.config/jailhand/srt.json` or `~/.config/jailhand/env` is missing.
---

# jailhand setup

Run this once per machine (or container image). It leaves two files that the `jailhand`
skill uses on every run:

- `~/.config/jailhand/env` - the small model's endpoint: `JAILHAND_API_BASE`,
  `JAILHAND_MODEL`, `JAILHAND_API_KEY`.
- `~/.config/jailhand/srt.json` - the sandbox settings.

Do the steps in order. Stop and tell the user when a step needs them.

## 1. Tools

```bash
harness=freehand   # or: pi
for t in srt "$harness" python3 git curl; do command -v "$t" >/dev/null && echo "ok: $t" || echo "MISSING: $t"; done
(command -v timeout >/dev/null || command -v gtimeout >/dev/null) && echo "ok: timeout" || echo "MISSING: timeout/gtimeout"
if [ "$(uname -s)" = Linux ]; then
  for t in bwrap socat rg; do command -v "$t" >/dev/null && echo "ok: $t" || echo "MISSING: $t"; done
fi
srt --version; "$harness" --version
```

The harness is the program that runs the small model as an agent. Ask the user which one
they use: `freehand` (the default) or `pi`. Another harness needs an adapter first:
`scripts/harness/README.md` in the `jailhand` skill.

All checked tools must be present. They are the user's to install; offer the commands and
install only when the user agrees:

- `freehand`: `pip install freehand-ai` (or `uv tool install freehand-ai`)
- `pi`: see https://pi.dev (the pi coding agent); only when the user chose it
- `srt`: `npm install -g @anthropic-ai/sandbox-runtime` (version 0.0.83 or newer)
- `bwrap`, `socat`, `rg` (Linux only): the system's packages `bubblewrap`, `socat` and `ripgrep` (`srt` needs all three on Linux)
- `timeout`: coreutils (on macOS: `brew install coreutils`, which provides `gtimeout`—detected automatically)

## 2. Endpoint

The user gives an OpenAI-compatible Chat Completions endpoint for the small model. Ask
for the base URL (ending in `/v1`) and the model name. The host must be a name, not
`localhost` or a private IP address: inside the sandbox those bypass the proxy and cannot
be reached. **Do not ask for the key in the
conversation**: have the user write the file themselves, then set its mode and test it.

The file `~/.config/jailhand/env` has three lines, with no spaces around `=`:

```
JAILHAND_API_BASE=http://host/v1
JAILHAND_MODEL=model-name
JAILHAND_API_KEY=...
```

For a harness other than Freehand, add `JAILHAND_HARNESS=pi`. With pi, also add
`JAILHAND_CONTEXT_WINDOW=<tokens>` when the model's context is not 128000 tokens (pi
assumes that size and compacts the session by it).

```bash
chmod 700 ~/.config/jailhand && chmod 600 ~/.config/jailhand/env
( set -a; . ~/.config/jailhand/env; set +a
  : "${JAILHAND_API_BASE:?}" "${JAILHAND_MODEL:?}" "${JAILHAND_API_KEY:?}"
  curl -sS -m 15 -o /dev/null -w 'endpoint: HTTP %{http_code}\n' -H "Authorization: Bearer $JAILHAND_API_KEY" "$JAILHAND_API_BASE/models" )
```

`HTTP 200` is expected. The key should be scoped strictly to this endpoint: although the
`~/.config/jailhand/env` file is hidden via `denyRead`, `$JAILHAND_API_KEY` is passed in
the sandbox environment so the harness can call the model.

## 3. Paths that hold secrets

Reads stay open in the sandbox, so that toolchains and harness paths work. What protects
the machine is that the subagent can send data only to the model endpoint and write only in
the work directory and `/tmp`. It could still copy a secret it reads into the work tree, so every
path that holds a secret goes into `denyRead`.

Start from this list, then look for more on this machine and ask the user what else holds
secrets—including both host paths (cloud, registry, and VPN credentials, password stores,
browser profiles) and work-tree secret files (`.env`, `.env.*`, key/certificate files):

```bash
ls -d ~/.ssh ~/.gnupg ~/.aws ~/.azure ~/.kube ~/.netrc ~/.npmrc ~/.pypirc ~/.pgpass ~/.vault-token \
  ~/.git-credentials ~/.config/git/credentials ~/.docker/config.json ~/.cargo/credentials.toml \
  ~/.config/gh ~/.config/glab-cli ~/.config/gcloud ~/.config/op ~/.config/rclone ~/.config/sops \
  ~/.terraform.d ~/.password-store ~/.local/share/keyrings ~/.mozilla ~/.config/google-chrome \
  ~/.claude/.credentials.json ~/.claude.json ~/.claude/projects ~/.claude/history.jsonl ~/.codex \
  ~/.freehand ~/.pi ~/.bash_history ~/.zsh_history ~/.config/jailhand/env 2>/dev/null
```

Do not deny whole trees that tools live in (`~/.local`, `~/.cargo`, `~/.nix-profile`, the
`srt` package directory): a denied tool path makes every run fail.

## 4. Write the settings

Write `~/.config/jailhand/srt.json` like this, with the endpoint's host name and the
paths from step 3. Paths that do not exist are ignored, so keep the default list and add
to it; the default alone is not enough for a machine with other secrets.

```json
{
  "network": { "allowedDomains": ["<host of JAILHAND_API_BASE>"], "deniedDomains": [] },
  "filesystem": {
    "denyRead": [
      "~/.ssh", "~/.gnupg", "~/.aws", "~/.azure", "~/.kube", "~/.netrc", "~/.npmrc", "~/.pypirc",
      "~/.pgpass", "~/.vault-token", "~/.git-credentials", "~/.config/git/credentials",
      "~/.docker/config.json", "~/.cargo/credentials.toml", "~/.config/gh", "~/.config/glab-cli",
      "~/.config/gcloud", "~/.config/op", "~/.config/rclone", "~/.config/sops", "~/.terraform.d",
      "~/.password-store", "~/.local/share/keyrings", "~/.mozilla", "~/.config/google-chrome",
      "~/.claude/.credentials.json", "~/.claude.json", "~/.claude/projects", "~/.claude/history.jsonl",
      "~/.codex", "~/.freehand", "~/.pi", "~/.bash_history", "~/.zsh_history", "~/.config/jailhand/env",
      ".env", ".env.*"
    ],
    "allowWrite": [".", "/tmp"],
    "denyWrite": [".git/hooks", ".git/config", ".git/modules", ".claude", ".husky", ".envrc"]
  },
  "enableWeakerNestedSandbox": false
}
```

- `allowedDomains`: only the endpoint's host. No registries, no `github.com`.
- `allowWrite`: `.` is the directory `srt` is started in, which is the work directory of
  each run. `/tmp` is shared with the machine: do not keep work trees or scripts there.
- `denyWrite`: places where a file would be executed later outside the sandbox (git
  hooks and config, Claude Code and direnv configuration). It cannot list them all; the
  `jailhand` skill tells the agent to review ignored files too.
- `enableWeakerNestedSandbox`: `true` only inside a Docker container (`/.dockerenv`
  exists), where bubblewrap cannot mount `/proc`. The container itself must then run with
  `seccomp=unconfined`, or bubblewrap cannot create its namespaces at all.

## 5. Prove it

Run this from a directory under your home directory (not under `/tmp`, which the sandbox
may write anyway). `<base>` is the `jailhand` skill's directory (typically
`<this-skill-dir>/../jailhand`).

```bash
d=$(mktemp -d "$HOME/jailhand-proof.XXXXXX") && cd "$d" && git init -q . && mkdir -p sub .jailhand/proof /tmp/claude && ( set -a; . ~/.config/jailhand/env; set +a
srt -s ~/.config/jailhand/srt.json -c '
  echo ok > inside.txt && echo "1 write in work dir: ok"
  (echo x > "$HOME/jailhand-escape.txt") 2>/dev/null
  curl -s -m 8 -o /dev/null https://example.com && echo "2 NETWORK: NOT BLOCKED" || echo "2 other network: blocked"
  curl -s -m 15 -o /dev/null -w "3 endpoint from sandbox: HTTP %{http_code}\n" -H "Authorization: Bearer $JAILHAND_API_KEY" "$JAILHAND_API_BASE/models"
  cat ~/.config/jailhand/env >/dev/null 2>&1 && echo "4 SECRET FILE: READABLE" || echo "4 secret file: hidden"
' )
[ -e "$HOME/jailhand-escape.txt" ] && echo "5 WRITE OUTSIDE: NOT BLOCKED" || echo "5 write outside: blocked"
( cd sub && srt -s ~/.config/jailhand/srt.json -c 'echo x > ../up.txt' ) 2>/dev/null
[ -e up.txt ] && echo "6 WRITE ABOVE START DIRECTORY: NOT BLOCKED" || echo "6 write above start directory: blocked"
echo 'Create the file hello.txt containing the word hi, then stop.' > .jailhand/proof/brief.md
<base>/scripts/run.sh proof >/dev/null && <base>/scripts/wait.sh proof | grep -m1 '^status:'; echo "7 hello.txt: $(cat hello.txt 2>/dev/null)"
```

Expected, exactly these seven lines and the status line:

```
1 write in work dir: ok
2 other network: blocked
3 endpoint from sandbox: HTTP 200
4 secret file: hidden
5 write outside: blocked
6 write above start directory: blocked
status: done
7 hello.txt: hi
```

Any difference from this block is a failure, including a missing line: fix it before
anyone uses the `jailhand` skill, and report it to the user. If `srt` fails with "No
permissions to create new namespace", the machine or container does not allow unprivileged
namespaces; the sandbox cannot work there, and jailhand must not be used without it.

Remove the proof directory afterwards.

## 6. The standing instruction

An agent rarely loads the `jailhand` skill by itself. Offer to add this line to the
user's `~/.claude/CLAUDE.md` (or to a project's `CLAUDE.md`, if the user wants jailhand
in that project only), and add it only when the user agrees:

```
Free jailhand subagents are available on this machine. Always load the jailhand skill before you start a task and follow it: delegate the work to jailhand subagents and review what they hand back.
```

Report to the user: the tool versions, the harness, the endpoint host and model, the `denyRead` list,
the result lines, and whether the line was added.
