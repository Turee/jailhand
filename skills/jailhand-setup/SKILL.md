---
name: jailhand-setup
description: One-time setup of jailhand on a machine - check that srt, Freehand, bubblewrap and socat are installed, record the small model's endpoint, write the sandbox settings (network allowlist, write limits, denied reads for paths that hold secrets) and prove the sandbox with a test run. Use when the user asks to set up or repair jailhand, or when the jailhand skill reports that `~/.config/jailhand/srt.json` or `~/.config/jailhand/env` is missing.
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
for t in srt freehand bwrap socat python3 git curl; do command -v "$t" >/dev/null && echo "ok: $t" || echo "MISSING: $t"; done
srt --version; freehand --version
```

All must be present. They are the user's to install; offer the commands and install only
when the user agrees:

- `freehand`: `pip install freehand-ai` (or `uv tool install freehand-ai`)
- `srt`: `npm install -g @anthropic-ai/sandbox-runtime` (version 0.0.83 or newer)
- `bwrap`, `socat`: the system's packages `bubblewrap` and `socat`

## 2. Endpoint

The user gives an OpenAI-compatible Chat Completions endpoint for the small model. Ask
for the base URL (ending in `/v1`) and the model name. **Do not ask for the key in the
conversation**: have the user write the file themselves, then set its mode and test it.

The file `~/.config/jailhand/env` has three lines, with no spaces around `=`:

```
JAILHAND_API_BASE=http://host/v1
JAILHAND_MODEL=model-name
JAILHAND_API_KEY=...
```

```bash
chmod 700 ~/.config/jailhand && chmod 600 ~/.config/jailhand/env
( set -a; . ~/.config/jailhand/env; set +a
  : "${JAILHAND_API_BASE:?}" "${JAILHAND_MODEL:?}" "${JAILHAND_API_KEY:?}"
  curl -sS -m 15 -o /dev/null -w 'endpoint: HTTP %{http_code}\n' -H "Authorization: Bearer $JAILHAND_API_KEY" "$JAILHAND_API_BASE/models" )
```

`HTTP 200` is expected. The key should be one that reaches only this endpoint: the jailed
subagent can see it.

## 3. Paths that hold secrets

Reads stay open in the sandbox, so that toolchains and harness paths work. What protects
the machine is that the subagent can send data only to the model endpoint and write only in
the work directory. It could still copy a secret it reads into the work tree, so every
path that holds a secret goes into `denyRead`.

Start from this list, then look for more on this machine and ask the user what else holds
secrets (key files, `.env` files outside work trees, cloud, registry and VPN credentials,
password stores, browser profiles):

```bash
ls -d ~/.ssh ~/.gnupg ~/.aws ~/.azure ~/.kube ~/.netrc ~/.npmrc ~/.pypirc ~/.docker/config.json \
  ~/.config/gh ~/.config/gcloud ~/.config/op ~/.password-store ~/.claude/.credentials.json ~/.claude.json \
  ~/.config/jailhand/env 2>/dev/null
```

Do not deny whole trees that tools live in (`~/.local`, `~/.cargo`, `~/.nix-profile`, the
`srt` package directory): a denied tool path makes every run fail.

## 4. Write the settings

Write `~/.config/jailhand/srt.json` like this, with the endpoint's host name and the
paths from step 3. Paths that do not exist are ignored, so the default list can stay.

```json
{
  "network": { "allowedDomains": ["<host of JAILHAND_API_BASE>"], "deniedDomains": [] },
  "filesystem": {
    "denyRead": [
      "~/.ssh", "~/.gnupg", "~/.aws", "~/.azure", "~/.kube", "~/.netrc", "~/.npmrc", "~/.pypirc",
      "~/.docker/config.json", "~/.config/gh", "~/.config/gcloud", "~/.config/op", "~/.password-store",
      "~/.claude/.credentials.json", "~/.claude.json", "~/.config/jailhand/env"
    ],
    "allowWrite": [".", "/tmp"],
    "denyWrite": [".git/hooks", ".git/config"]
  },
  "enableWeakerNestedSandbox": false
}
```

- `allowedDomains`: only the endpoint's host. No registries, no `github.com`.
- `allowWrite`: `.` is the directory `srt` is started in, which is the work directory of
  each run.
- `enableWeakerNestedSandbox`: `true` only inside a Docker container (`/.dockerenv`
  exists), where bubblewrap cannot mount `/proc`. The container itself must then run with
  `seccomp=unconfined`, or bubblewrap cannot create its namespaces at all.

## 5. Prove it

```bash
d=$(mktemp -d) && cd "$d" && mkdir -p .jailhand/home && ( set -a; . ~/.config/jailhand/env; set +a
srt -s ~/.config/jailhand/srt.json -c '
  echo ok > inside.txt && echo "write in work dir: ok"
  (echo x > "$HOME/jailhand-escape.txt") 2>/dev/null
  curl -s -m 8 -o /dev/null https://example.com && echo "NETWORK: NOT BLOCKED" || echo "other network: blocked"
  curl -s -m 15 -o /dev/null -w "endpoint from sandbox: HTTP %{http_code}\n" -H "Authorization: Bearer $JAILHAND_API_KEY" "$JAILHAND_API_BASE/models"
  cat ~/.config/jailhand/env >/dev/null 2>&1 && echo "SECRET FILE: READABLE" || echo "secret file: hidden"
'
[ -e "$HOME/jailhand-escape.txt" ] && echo "WRITE OUTSIDE: NOT BLOCKED" || echo "write outside: blocked"
echo 'Create the file hello.txt containing the word hi, then stop.' |
  FREEHAND_HOME="$PWD/.jailhand/home" timeout 300 srt -s ~/.config/jailhand/srt.json -c \
  'freehand --provider openai-chat --api-base "$JAILHAND_API_BASE" --model "$JAILHAND_MODEL" --api-key-env JAILHAND_API_KEY -p - --json' |
  grep '"type": *"result"' | python3 -c 'import json,sys; print("freehand:", json.loads(sys.stdin.readline())["status"])'
cat hello.txt )
```

Expected:

```
write in work dir: ok
other network: blocked
endpoint from sandbox: HTTP 200
secret file: hidden
write outside: blocked
freehand: done
hi
```

Any line in capitals is a failure: fix it before anyone uses the `jailhand` skill, and
report it to the user. If `srt` fails with "No permissions to create new namespace", the
machine or container does not allow unprivileged namespaces; the sandbox cannot work
there, and jailhand must not be used without it.

Report to the user: the tool versions, the endpoint host and model, the `denyRead` list,
and the result lines.
