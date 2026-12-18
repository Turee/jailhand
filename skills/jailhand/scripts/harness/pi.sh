# Harness adapter: pi coding agent (https://pi.dev). Sourced by run.sh.
# See README.md in this directory for what an adapter defines.
harness_bin=pi

# pi gets its own config directory per run, so that it reads nothing from ~/.pi (which
# holds the user's logins and is hidden in the sandbox). models.json names the small
# model's endpoint; the key stays in the environment ("$JAILHAND_API_KEY" is expanded by
# pi at request time), it is not written to disk.
harness_prepare() {
  export PI_CODING_AGENT_DIR="$1" PI_CODING_AGENT_SESSION_DIR="$1/sessions" PI_OFFLINE=1
  mkdir -p "$1/sessions"
  python3 - "$1/models.json" <<'PY'
import json, os, sys
model = {"id": os.environ["JAILHAND_MODEL"]}
if os.environ.get("JAILHAND_CONTEXT_WINDOW"):
    model["contextWindow"] = int(os.environ["JAILHAND_CONTEXT_WINDOW"])
if os.environ.get("JAILHAND_MAX_TOKENS"):
    model["maxTokens"] = int(os.environ["JAILHAND_MAX_TOKENS"])
conf = {"providers": {"jailhand": {
    "baseUrl": os.environ["JAILHAND_API_BASE"],
    "api": "openai-completions",
    "apiKey": "$JAILHAND_API_KEY",
    "models": [model],
}}}
json.dump(conf, open(sys.argv[1], "w"), indent=2)
PY
}
harness_has_session() { [ -n "$(ls -A "$1/sessions" 2>/dev/null)" ]; }

# The brief is the whole instruction: no extensions, MCP servers, skills, prompt
# templates or AGENTS.md/CLAUDE.md files of the user or the project are loaded.
harness_cmd='pi --provider jailhand --model "$JAILHAND_MODEL" --mode json -p ${JAILHAND_CONTINUE:+-c} --no-extensions --no-mcp --no-skills --no-prompt-templates --no-context-files --no-approve < "$JAILHAND_PROMPT"'
