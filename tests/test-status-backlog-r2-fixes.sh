#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# The re-review fixes for kit-status backlog --check (core-0-7-0-backlog review-r2, R2-1 and R2-2), on a scratch copy
# of each mock's kit (mocks/web: one repo, docs/specs; mocks/workspace: specs at a workspace root):
#   R2-2 (R20, each problem): an unknown kind no longer hides the same entry's status problem: kind `bogus` with status
#        `maybe` gives two MISMATCH backlog: lines, and so does kind `bogus` merged into an id that isn't in the file.
#        A missing kind line is still one problem, its status unchecked.
#   R2-1 (R20): a clean backlog whose parsed JSON passes 128 KiB gives no MISMATCH backlog: line, and one bad entry in
#        a backlog that size still gives exactly its own line.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE USER_LABEL CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE
unset IDENTIFIER_PATTERNS
KS="$CORE/bin/kit-status"
M="" ROOT="" SPECS="" BL="" CONF="" mm=""

hasF() { if grep -qF -- "$2" <<<"$mm"; then ok; else bad "$1 (wanted the text '$2')"; fi; }

setup() {  # setup <mock>: a scratch copy of the mock's kit, and a kit-enabled repo (web) or workspace at $WORK/<mock>
  M=$1; ROOT="$WORK/$1"
  mkdir -p "$WORK/kits/$1"
  cp -R "$CORE/tests/mocks/$1/kit" "$WORK/kits/$1/" || { echo "Bail out! can't copy the $1 mock" >&2; exit 2; }
  export KIT_ADAPTER="$WORK/kits/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; CONF="$ROOT/.kit/mock.conf"; SPECS=docs/specs
         printf '.agent/\n' >> "$ROOT/.git/info/exclude" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; CONF="$ROOT/.wskit/kit.conf"; new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  mkdir -p "$ROOT/$SPECS"; BL="$ROOT/$SPECS/backlog.md"
  printf 'BASE_BRANCH=main\n' > "$CONF"
}
ks() { out=$(cd "$ROOT" && "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n(%s) $ kit-status %s\n%s\nexit %s\n' "$M" "$*" "$out" "$rc"; fi; return 0; }
check() { ks --check; mm=$(grep -E '^MISMATCH +backlog:' <<<"$out"); }
nlines() { if [[ -z "$mm" ]]; then echo 0; else grep -c . <<<"$mm"; fi; }

entry() {  # entry <n> <kind> <status>: one entry, as kit-status writes it
  printf '\n### B-%s: Synthetic entry number %s, with a title of ordinary length for a backlog line\n' "$1" "$1"
  printf -- '- **Kind:** %s · **Size:** M · **Target:** v0.8.0\n' "$2"
  printf -- '- **Status:** %s · **Filed:** 2026-12-09 by lead\n' "$3"
  printf -- '- **Source:** a synthetic review of a synthetic stage, long enough to be an ordinary source line\n'
  printf -- '- **Revisit when:** none\n\nBody of entry %s.\n' "$1"
}
big() {  # big <n> [<bad n>]: n clean entries, the bad one (if any) with an unknown status
  local i
  { printf '# Backlog\n\nWork found but not done.\n'
    for (( i = 1; i <= $1; i++ )); do
      if [[ "${2:-}" == "$i" ]]; then entry "$i" follow-up maybe; else entry "$i" follow-up open; fi
    done; } > "$BL"
}

cases() {  # cases <mock>
  local bytes
  setup "$1"

  # ---- R2-2: an unknown kind and a status problem in the same entry --------------------------------------------------
  { printf '# Backlog\n'; entry 1 bogus maybe; } > "$BL"
  check
  hasF "$M: R2-2: the unknown kind is reported" 'B-1: unknown kind "bogus"'
  hasF "$M: R2-2: the unknown status is reported too" 'B-1: unknown status "maybe"'
  eq "$M: R2-2: two problems in one entry give two lines" "$(nlines)" 2

  { printf '# Backlog\n'; entry 1 bogus 'merged into B-9'; } > "$BL"
  check
  hasF "$M: R2-2: the unknown kind is reported beside a merge" 'B-1: unknown kind "bogus"'
  hasF "$M: R2-2: the merge into a missing id is reported too" "B-1: merged into B-9, which isn't in the file"
  eq "$M: R2-2: unknown kind and a bad merge give two lines" "$(nlines)" 2

  { printf '# Backlog\n'; entry 1 bogus open; entry 2 idea maybe; } > "$BL"
  check
  eq "$M: R2-2: an unknown kind with a good status is one line, and a bad status alone is one" "$(nlines)" 2

  { printf '# Backlog\n\n### B-1: Synthetic no kind line\n'
    printf -- '- **Status:** maybe · **Filed:** 2026-12-09\n- **Source:** none\n- **Revisit when:** none\n\nBody\n'; } > "$BL"
  check
  hasF "$M: R2-2: a missing kind line is still reported" 'B-1: no kind line'
  eq "$M: R2-2: a missing kind line is still one problem" "$(nlines)" 1

  # ---- R2-1: a backlog whose parsed JSON passes 128 KiB --------------------------------------------------------------
  big 700
  ks backlog list --status all --json
  code "$M: R2-1: list --json reads the big backlog" 0
  bytes=$(printf '%s' "$out" | wc -c)
  if (( bytes > 131072 )); then ok; else bad "$M: R2-1: the parsed backlog passes 128 KiB (it was $bytes bytes)"; fi
  check
  eq "$M: R2-1: a clean big backlog gives no MISMATCH backlog line" "$(nlines)" 0
  if grep -qF 'Argument list too long' <<<"$out"; then bad "$M: R2-1: --check hit the argument limit"; else ok; fi

  big 700 650
  check
  hasF "$M: R2-1: one bad entry in a big backlog is reported" 'B-650: unknown status "maybe"'
  eq "$M: R2-1: one bad entry in a big backlog gives one line" "$(nlines)" 1
}
cases web
cases workspace

finish
