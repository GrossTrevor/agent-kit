#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# The second re-review fix for kit-status backlog --check (core-0-7-0-backlog review-r3, R3-1), on a scratch copy of
# each mock's kit (mocks/web: one repo, docs/specs; mocks/workspace: specs at a workspace root):
#   R3-1 (R20, each problem): a kind bl_parse can't read no longer hides a bad status it can: a kind line with an empty
#        kind, or a typo in its label, beside status `maybe` gives two MISMATCH backlog: lines. An entry with neither
#        a kind nor a status read (its kind and status lines swapped) is still one problem.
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

one() {  # one <kind line> <status line>: a backlog of one entry, B-1
  { printf '# Backlog\n\n### B-1: Synthetic entry with an unreadable kind\n%s\n%s\n' "$1" "$2"
    printf -- '- **Source:** none\n- **Revisit when:** none\n\nBody\n'; } > "$BL"
}

cases() {  # cases <mock>
  setup "$1"

  one '- **Kind:**  · **Size:** S · **Target:** none' '- **Status:** maybe · **Filed:** 2026-12-09'
  check
  hasF "$M: R3-1: an empty kind is reported" 'B-1: no kind line'
  hasF "$M: R3-1: the bad status beside an empty kind is reported too" 'B-1: unknown status "maybe"'
  eq "$M: R3-1: an empty kind and a bad status give two lines" "$(nlines)" 2

  one '- **Kindd:** idea · **Size:** S · **Target:** none' '- **Status:** maybe · **Filed:** 2026-12-09'
  check
  hasF "$M: R3-1: a typo in the kind label is reported" 'B-1: no kind line'
  hasF "$M: R3-1: the bad status beside a typo in the kind label is reported too" 'B-1: unknown status "maybe"'
  eq "$M: R3-1: a typo in the kind label and a bad status give two lines" "$(nlines)" 2

  one '- **Kindd:** idea · **Size:** S · **Target:** none' '- **Status:** open · **Filed:** 2026-12-09'
  check
  eq "$M: R3-1: a typo in the kind label with a good status is one line" "$(nlines)" 1

  one '- **Status:** maybe · **Filed:** 2026-12-09' '- **Kind:** idea · **Size:** S · **Target:** none'
  check
  hasF "$M: R3-1: swapped kind and status lines are reported" 'B-1: no kind line'
  eq "$M: R3-1: swapped kind and status lines are still one problem" "$(nlines)" 1
}
cases web
cases workspace

finish
