# shellcheck shell=bash
# shellcheck disable=SC2034  # pass, fail and friends are read by the test that sources this
# Shared by the contract tests: a throwaway HOME and git identity, the assertions, and node-test style totals.
CORE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d)
SHOW=${SHOW:-0}
pass=0 fail=0 out="" rc=0
export HOME="$WORK/home" GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid
unset KIT_ADAPTER CLAUDECODE HERDR_ENV SPECS_DIR BASE_BRANCH CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_NOTIFY TMUX PROTECTED_TESTS HAWTHORNE_APPROVED
mkdir -p "$HOME" "$WORK/bin"
export PATH="$WORK/bin:$CORE/bin:$PATH"

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); printf 'not ok - %s\n' "$1"; printf '%s\n' "$out" | sed 's/^/    /' | head -n 30; }
run() { out=$("$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ %s\n%s\n' "$*" "$out"; fi; return 0; }
has() { if grep -qE -- "$2" <<<"$out"; then ok; else bad "$1 (wanted /$2/)"; fi; }
hasnt() { if grep -qE -- "$2" <<<"$out"; then bad "$1 (must not match /$2/)"; else ok; fi; }
code() { if [[ "$rc" == "$2" ]]; then ok; else bad "$1 (exit $rc, wanted $2)"; fi; }
eq() { if [[ "$2" == "$3" ]]; then ok; else out="got: $2"$'\n'"wanted: $3"; bad "$1"; fi; }
finish() {
  printf '# tests %d\n# pass %d\n# fail %d\n' "$((pass + fail))" "$pass" "$fail"
  if [[ -n "${KEEP:-}" ]]; then echo "kept $WORK"; else rm -rf "$WORK"; fi
  (( fail == 0 ))
}
new_git() {  # new_git <dir> [<branch>]: a repo with one commit
  mkdir -p "$1"; git init -q -b "${2:-main}" "$1"; printf '# %s\n' "$(basename "$1")" > "$1/README.md"
  git -C "$1" add -A; git -C "$1" commit -qm init
}
