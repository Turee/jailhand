# Harness adapter: Freehand (https://pypi.org/project/freehand-ai/). Sourced by run.sh.
# See README.md in this directory for what an adapter defines.
harness_bin=freehand

# Freehand keeps its sessions under FREEHAND_HOME.
harness_prepare() { export FREEHAND_HOME="$1"; }
harness_has_session() { [ -n "$(ls -A "$1/sessions" 2>/dev/null)" ]; }

harness_cmd='freehand --provider openai-chat --api-base "$JAILHAND_API_BASE" --model "$JAILHAND_MODEL" --api-key-env JAILHAND_API_KEY ${JAILHAND_CONTINUE:+-c} -p - --json < "$JAILHAND_PROMPT"'
