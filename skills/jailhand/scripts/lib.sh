# Shared by run.sh and check.sh. Sourced, not run.
conf=${JAILHAND_CONFIG_DIR:-$HOME/.config/jailhand}
fail() { echo "jailhand: $*" >&2; exit 2; }

if command -v timeout >/dev/null 2>&1; then
  TIMEOUT_BIN=timeout
elif command -v gtimeout >/dev/null 2>&1; then
  TIMEOUT_BIN=gtimeout
else
  TIMEOUT_BIN=
fi

need_setup() {
  [ -f "$conf/env" ] && [ -f "$conf/srt.json" ] || fail "not set up: $conf/env or $conf/srt.json is missing (run the jailhand-setup skill)"
  local t
  for t in srt git python3 "$@"; do command -v "$t" >/dev/null || fail "$t is not on PATH"; done
  [ -n "$TIMEOUT_BIN" ] || fail "timeout (or gtimeout) is not on PATH"
}

# The sandboxed process inherits this environment. Drop the variables whose names look
# like credentials, except the small model's own key. This is a name filter, not a
# guarantee: a secret under an unusual name stays.
scrub_env() {
  local v
  for v in $(env | sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' |
      grep -iE 'token|api_?key|secret|passw|credential|_key$|_pat$|auth|_dsn$|database_url|access_key' |
      grep -vxE 'JAILHAND_API_KEY|[A-Z_]*MAX_TOKENS|TOKENIZERS_PARALLELISM'); do
    unset "$v"
  done
}

# The home directory is read-only in the sandbox. Point caches that tools write on every
# run at /tmp, so that a build does not fail on them. No core files: a program that the
# sandbox kills would leave one in the work tree, and `git add -A` would commit it.
sandbox_caches() {
  mkdir -p /tmp/claude /tmp/jailhand-cache/go-build /tmp/jailhand-cache/xdg 2>/dev/null   # srt points TMPDIR at /tmp/claude
  export GOCACHE="${GOCACHE:-/tmp/jailhand-cache/go-build}"
  export XDG_CACHE_HOME="${XDG_CACHE_HOME:-/tmp/jailhand-cache/xdg}"
  ulimit -c 0 2>/dev/null || true
}

# srt can leave an empty file or directory where a denied path did not exist (.envrc,
# .claude, ...). dot_before DIR records the dot entries of DIR; dot_clean DIR removes
# only newly created empty placeholders matching denyWrite entries in srt.json.
_dots=
_dots_ready=false
_deny_dots() {
  python3 -c '
import json, sys
try:
    dw = json.load(open(sys.argv[1])).get("filesystem", {}).get("denyWrite", [])
except Exception:
    dw = [".claude", ".husky", ".envrc"]
seen = set()
for p in dw:
    if p.startswith("./"):
        p = p[2:]
    top = p.split("/", 1)[0]
    if top.startswith(".") and top not in (".", "..", ".git") and top not in seen:
        seen.add(top)
        print(top)
' "$conf/srt.json" 2>/dev/null
}
dot_before() {
  _dots=$(cd "$1" && ls -A | grep '^\.' || true)
  _dots_ready=true
}
dot_clean() {
  $_dots_ready || return 0
  local d=$1 n
  _deny_dots | while IFS= read -r n; do
    [ -n "$n" ] || continue
    printf '%s\n' "$_dots" | grep -qxF -- "$n" && continue
    if [ -f "$d/$n" ] && [ ! -s "$d/$n" ]; then rm -f -- "$d/$n"
    elif [ -d "$d/$n" ] && [ ! -L "$d/$n" ]; then rmdir -- "$d/$n" 2>/dev/null || true
    fi
  done
}
