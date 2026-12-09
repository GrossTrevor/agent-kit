#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with backticks
# kit-status --check's backlog lines (core-0-7-0-backlog T4, tasks.md T3: R20; design §2, §5, §8; plan.md T4 and
# pre-scan (e)). On a scratch copy of each mock's kit (mocks/web: one repo, docs/specs; mocks/workspace: specs at a
# workspace root outside any repo), each with one tracked spec (bl-demo) so --check has a spec to look at:
#   1. With no backlog file, --check prints no line naming the backlog. That output and exit are the baseline.
#   2. A clean, hand-written backlog.md (every kind, every status form, a gap in the ids, a kit-issue's Versions line)
#      gives no `MISMATCH  backlog:` line, and --check exits as the baseline did.
#   3. Each R20 problem, alone in an otherwise clean hand-written file, gives exactly one `MISMATCH  backlog:` line
#      naming the entry, it's the only MISMATCH, the count line says "1 mismatch", and --check exits 1: a duplicate
#      id, an id out of order, an unknown kind, an unknown status, `merged into` an id that isn't in the file, an
#      entry missing its kind line, and one missing its status line. Two problems give two lines.
#   4. --check <slug> doesn't run the backlog checks (plan.md T4): a broken file gives it no backlog line.
#   5. With the file moved away again, --check's output and exit are byte for byte the baseline's: two runs of the
#      same tree, no fixture.
# Fails until T4 lands: --check has no backlog lines. Synthetic data only; no git history needed.
# SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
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
M="" ROOT="" SPECS="" BL=""
HEADER='Work found but not done. Managed by `kit-status backlog`: add with `kit-status backlog add`, never by hand.'
BLINE='^MISMATCH[[:space:]]+backlog: '

setup() {  # setup <mock>: a scratch copy of the mock's kit, and a kit-enabled repo (web) or workspace at $WORK/<mock>
  M=$1; ROOT="$WORK/$1"
  mkdir -p "$WORK/kits/$1"
  cp -R "$CORE/tests/mocks/$1/kit" "$WORK/kits/$1/" || { echo "Bail out! can't copy the $1 mock" >&2; exit 2; }
  export KIT_ADAPTER="$WORK/kits/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs
         printf '.agent/\n' >> "$ROOT/.git/info/exclude" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  mkdir -p "$ROOT/$SPECS/bl-demo"; BL="$ROOT/$SPECS/backlog.md"
  printf '%s\n' '# Requirements' '' 'Synthetic: a spec for --check to look at.' > "$ROOT/$SPECS/bl-demo/requirements.md"
  ks init bl-demo
  [[ "$rc" == 0 ]] || { printf '%s\n' "$out" >&2; echo "Bail out! kit-status init bl-demo ($M)" >&2; exit 2; }
}
ks() { out=$(cd "$ROOT" && "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n(%s) $ kit-status %s\n%s\nexit %s\n' "$M" "$*" "$out" "$rc"; fi; return 0; }
nlines() {  # nlines <ERE>: how many lines of $out match
  local l; l=$(grep -E -- "$1" <<<"$out"); if [[ -z "$l" ]]; then echo 0; else wc -l <<<"$l" | tr -d ' '; fi
}

# Entry lines, hand-written as design §2 shows them. The problem cases swap one of these for a broken one.
head_() { printf '%s\n' '# Backlog' '' "$HEADER" ''; }
entry() {  # entry <n> <title> <kind line or -> <status line or -> [<extra labelled line>]: one entry and its text
  printf '### B-%s: %s\n' "$1" "$2"
  [[ "$3" == - ]] || printf '%s\n' "$3"
  [[ "$4" == - ]] || printf '%s\n' "$4"
  [[ -z "${5:-}" ]] || printf '%s\n' "$5"
  printf '%s\n' '- **Source:** synthetic review' '- **Revisit when:** none' '' "Synthetic text for entry $1." ''
}
K() { printf -- '- **Kind:** %s · **Size:** %s · **Target:** %s' "$1" "$2" "$3"; }
S() { printf -- '- **Status:** %s · **Filed:** 2026-12-08 by lead' "$1"; }
write_clean() {  # every kind, every status form, a gap (B-3 missing), a kit-issue's Versions line
  { head_
    entry 1 'Synthetic widget cache' "$(K follow-up M v0.8.0)" "$(S open)"
    entry 2 'Synthetic guard quirk' "$(K kit-issue S none)" "$(S 'done v0.7.0')" '- **Versions:** core 0.6.2, mock-kit 1.0.0'
    entry 4 'Synthetic gadget idea' "$(K idea '?' none)" "$(S 'specced bl-demo')"
    entry 5 'Synthetic known limit' "$(K limit L v1.x)" "$(S 'merged into B-1')"
    entry 6 'Synthetic dropped item' "$(K follow-up S none)" "$(S 'dropped: no longer synthetic')"
    entry 7 'Synthetic reopened item' "$(K idea M v0.9.0)" "$(S open)"
  } > "$BL"
}
three() {  # three <entry 2's kind line> <entry 2's status line> [<n1> <n2> <n3>]: B-1 and B-3 clean around entry 2
  { head_
    entry "${3:-1}" 'Synthetic first item' "$(K follow-up M none)" "$(S open)"
    entry "${4:-2}" 'Synthetic second item' "$1" "$2"
    entry "${5:-3}" 'Synthetic third item' "$(K idea S none)" "$(S open)"
  } > "$BL"
}
one_problem() {  # one_problem <label> <ERE the line must hold>: exactly one backlog MISMATCH, the only one, and exit 1
  local n o=$out l; n=$(nlines "$BLINE")
  eq "$M: R20: $1 gives one MISMATCH backlog: line" "$n" 1; out=$o
  if (( n == 1 )); then
    l=$(grep -E -- "$BLINE" <<<"$out")
    if grep -qE -- "$2" <<<"$l"; then ok; else bad "$M: R20: $1: the line names it (/$2/)"; fi
  fi
  eq "$M: R20: $1 is the only MISMATCH" "$(nlines '^MISMATCH')" 1; out=$o
  has "$M: R20: $1 is counted in the CHECK line" '^CHECK: 1 mismatch,'
  code "$M: R20: $1 exits 1" 1
}

cases() {  # cases <mock>
  local base base_rc o
  setup "$1"

  # ---- 1: no file: the baseline --------------------------------------------------------------------------------
  ks --check
  base=$out base_rc=$rc
  hasnt "$M: R20: with no backlog file no line names the backlog" '[Bb]acklog'
  has "$M: the baseline has its CHECK line" '^CHECK: '

  # ---- 2: a clean file ---------------------------------------------------------------------------------------------
  write_clean
  ks --check
  eq "$M: R20: a clean file gives no MISMATCH backlog: line" "$(nlines "$BLINE")" 0
  code "$M: R20: a clean file exits as the baseline did" "$base_rc"

  # ---- 3: each problem, alone -------------------------------------------------------------------------------------
  three "$(K follow-up S none)" "$(S open)" 1 2 2
  ks --check
  one_problem 'a duplicate id (B-2 twice)' 'B-2([^0-9]|$)'

  three "$(K follow-up S none)" "$(S open)" 1 3 2
  ks --check
  one_problem 'an id out of order (B-2 after B-3)' 'B-2([^0-9]|$)'

  three "$(K bug S none)" "$(S open)"
  ks --check
  one_problem 'an unknown kind (bug)' 'B-2([^0-9]|$).*bug|bug.*B-2([^0-9]|$)'

  three "$(K follow-up S none)" "$(S pending)"
  ks --check
  one_problem 'an unknown status (pending)' 'B-2([^0-9]|$).*pending|pending.*B-2([^0-9]|$)'

  three "$(K follow-up S none)" "$(S 'merged into B-9')"
  ks --check
  one_problem 'merged into an id that is not in the file (B-9)' 'B-9([^0-9]|$)'

  three - "$(S open)"
  ks --check
  one_problem 'an entry missing its kind line' 'B-2([^0-9]|$)'

  three "$(K follow-up S none)" -
  ks --check
  one_problem 'an entry missing its status line' 'B-2([^0-9]|$)'

  { head_
    entry 1 'Synthetic first item' "$(K bug M none)" "$(S open)"
    entry 2 'Synthetic second item' "$(K idea S none)" "$(S open)"
    entry 3 'Synthetic third item' "$(K idea S none)" "$(S pending)"
  } > "$BL"
  ks --check
  o=$out
  eq "$M: R20: two problems give two MISMATCH backlog: lines" "$(nlines "$BLINE")" 2; out=$o
  has "$M: R20: two problems are counted in the CHECK line" '^CHECK: 2 mismatches,'
  code "$M: R20: two problems exit 1" 1

  # ---- 4: --check <slug> doesn't run the backlog checks ------------------------------------------------------------
  ks --check bl-demo
  eq "$M: --check <slug> gives no MISMATCH backlog: line" "$(nlines "$BLINE")" 0

  # ---- 5: the file moved away: the baseline, byte for byte ---------------------------------------------------------
  mv "$BL" "$WORK/$M-backlog-away.md"
  ks --check
  eq "$M: R20: with the file moved away, --check's output is the baseline's" "$out" "$base"
  code "$M: R20: with the file moved away, --check exits as the baseline did" "$base_rc"
}
cases web
cases workspace

finish
