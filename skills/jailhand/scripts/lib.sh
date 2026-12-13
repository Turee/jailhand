# Shared by run.sh and check.sh. Sourced, not run.
conf=${JAILHAND_CONFIG_DIR:-$HOME/.config/jailhand}
fail() { echo "jailhand: $*" >&2; exit 2; }

need_setup() {
  [ -f "$conf/env" ] && [ -f "$conf/srt.json" ] || fail "not set up: $conf/env or $conf/srt.json is missing (run the jailhand-setup skill)"
  local t
  for t in srt git python3 timeout "$@"; do command -v "$t" >/dev/null || fail "$t is not on PATH"; done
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
  mkdir -p /tmp/claude /tmp/jailhand-cache 2>/dev/null   # srt points TMPDIR at /tmp/claude
  export GOCACHE="${GOCACHE:-/tmp/jailhand-cache/go-build}"
  ulimit -c 0 2>/dev/null || true
}

# srt can leave an empty file or directory where a denied path did not exist (.envrc,
# .claude, ...). dot_before DIR records the dot entries of DIR; dot_clean DIR removes the
# empty ones that were not there before.
dot_before() { _dots=$(cd "$1" && ls -A | grep '^\.' || true); }
dot_clean() {
  local d=$1 n
  ( cd "$d" && ls -A | grep '^\.' || true ) | while IFS= read -r n; do
    printf '%s\n' "$_dots" | grep -qxF -- "$n" && continue
    if [ -f "$d/$n" ] && [ ! -s "$d/$n" ]; then rm -f -- "$d/$n"
    elif [ -d "$d/$n" ] && [ ! -L "$d/$n" ]; then rmdir -- "$d/$n" 2>/dev/null || true
    fi
  done
}
