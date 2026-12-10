#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# SCAN_EXCLUDES_UNTRACKED in kit-info (core-0-8-0-verify T6: R11, R13, R23; plan.md pre-scan (g)). Calls the core's
# kit-info by path ("$CORE/bin/kit-info") from $WORK, outside any repo, with scratch copies of the two mocks
# (tests/mocks/web, tests/mocks/workspace) and of kits built from them. Synthetic data only.
#   - get: empty with no adapter and on the workspace mock; mock-out on the web mock (its adapter.conf's one added
#     line); a value in the environment is never read (adapter-only); a kit's items come one a line, in order;
#   - health: one "FAIL scan-excludes <item>: <why>" line for each invalid item (absolute, a .. segment, *, ?, [, a
#     leading -, a tab; the item as written, or as printf %q writes it), on both mocks, and exit 1; nothing at all for
#     a valid one (no PASS line): with only valid items, health's output and exit are the same as with the key unset,
#     and the web mock's own mock-out prints nothing.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
KI="$CORE/bin/kit-info"
unset SCAN_EXCLUDES_UNTRACKED
TAB=$'\t'
for t in claude node make; do  # the mocks' REQUIRED_TOOLS, so a missing tool can't change health's exit
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
cd "$WORK" || exit 2

mock_copy() {  # mock_copy <name> <mock: web|workspace>: $WORK/kits/<name>/kit, the mock's kit unchanged; prints adapter.conf
  local d="$WORK/kits/$1/kit"
  rm -rf "$WORK/kits/$1"; mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$2/kit/." "$d/" || return 2
  printf '%s\n' "$d/adapter.conf"
}
set_items() {  # set_items <adapter.conf> <mock> [<item>...]: the mock's adapter.conf without SCAN_EXCLUDES_UNTRACKED, plus one line an item
  local a=$1 m=$2 i; shift 2
  grep -v '^SCAN_EXCLUDES_UNTRACKED=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$a" || return 2
  for i in "$@"; do printf 'SCAN_EXCLUDES_UNTRACKED=%s\n' "$i" >> "$a"; done
}
ki() {  # ki <adapter.conf> <args...>: kit-info with that adapter; $out and $rc
  local a=$1; shift
  out=$(KIT_ADAPTER="$a" "$KI" "$@" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ kit-info %s\nexit %s\n%s\n' "$*" "$rc" "$out"; fi
  return 0
}
fail_line_for() {  # fail_line_for <item>: exactly one 'FAIL scan-excludes <item>: <why>' line in $out, the why non-empty
  local q l n=0
  printf -v q '%q' "$1"
  while IFS= read -r l; do
    if [[ "$l" == "FAIL scan-excludes $1: "?* || "$l" == "FAIL scan-excludes $q: "?* ]]; then n=$((n + 1)); fi
  done <<<"$out"
  [[ "$n" == 1 ]]
}

# ---- get ---------------------------------------------------------------------------------------------------------
NONE="$WORK/none/adapter.conf"
ki "$NONE" get SCAN_EXCLUDES_UNTRACKED
code "get, no adapter: exit 0" 0
eq "get, no adapter: empty (the default)" "$out" ""
out=$(SCAN_EXCLUDES_UNTRACKED=out KIT_ADAPTER="$NONE" "$KI" get SCAN_EXCLUDES_UNTRACKED 2>&1); rc=$?
code "get, no adapter, the key in the environment: exit 0" 0
eq "R11: get, no adapter: the environment's value is never read" "$out" ""

AW=$(mock_copy ws workspace) || exit 2
ki "$AW" get SCAN_EXCLUDES_UNTRACKED
code "get, workspace mock: exit 0" 0
eq "get, workspace mock: empty" "$out" ""

AM=$(mock_copy web web) || exit 2
ki "$AM" get SCAN_EXCLUDES_UNTRACKED
code "get, web mock: exit 0" 0
eq "R23: get, web mock: mock-out (the mock's adapter.conf sets it)" "$out" "mock-out"
got=$(KIT_ADAPTER="$AM" "$KI" --json 2>/dev/null | jq -c '.keys.SCAN_EXCLUDES_UNTRACKED')
eq "R23: --json, web mock: a list holding mock-out" "$got" '["mock-out"]'
out=$(SCAN_EXCLUDES_UNTRACKED=out KIT_ADAPTER="$AM" "$KI" get SCAN_EXCLUDES_UNTRACKED 2>&1); rc=$?
eq "R11: get, web mock: the environment's value is never read" "$out" "mock-out"

AK=$(mock_copy items web) || exit 2
set_items "$AK" web gen/out art/ .cache-x || exit 2
ki "$AK" get SCAN_EXCLUDES_UNTRACKED
eq "get: a kit's items, one a line, in order" "$out" $'gen/out\nart/\n.cache-x'

# ---- health: nothing for a valid item ------------------------------------------------------------------------------
AH=$(mock_copy health web) || exit 2
set_items "$AH" web || exit 2
ki "$AH" health --no-verify; H_UNSET=$out; RC_UNSET=$rc
out=$H_UNSET; hasnt "health, key unset: no scan-excludes line" 'scan-excludes'
set_items "$AH" web mock-out gen/out art/ .cache-x a.b/c-d_e || exit 2
ki "$AH" health --no-verify
hasnt "health, valid items only: no scan-excludes line, no PASS line" 'scan-excludes|SCAN_EXCLUDES_UNTRACKED'
eq "health, valid items only: the same output as with the key unset" "$out" "$H_UNSET"
eq "health, valid items only: the same exit as with the key unset" "$rc" "$RC_UNSET"
ki "$AM" health --no-verify
hasnt "health, the web mock as it is (mock-out): no scan-excludes line" 'scan-excludes'
ki "$AW" health --no-verify
hasnt "health, the workspace mock as it is: no scan-excludes line" 'scan-excludes'

# ---- health: a FAIL for each invalid item --------------------------------------------------------------------------
INVALID=('/abs-out' 'x/../dd-out' '..' 'sta*-out' 'qm-ou?' '[b]rk-out' '-dash-out' "tab${TAB}out")
set_items "$AH" web ok-out "${INVALID[@]}" || exit 2
got=$(grep -c "^SCAN_EXCLUDES_UNTRACKED=tab${TAB}out\$" "$AH"); eq "fixture: the tab item is one adapter line with a tab inside" "$got" 1
ki "$AH" health --no-verify
code "R13: health with invalid items exits 1" 1
for it in "${INVALID[@]}"; do
  if fail_line_for "$it"; then ok; else bad "R13: health FAILs '$it' once, as 'FAIL scan-excludes <item>: <why>'"; fi
done
got=$(grep -c '^FAIL scan-excludes ' <<<"$out")
eq "R13: one FAIL scan-excludes line per invalid item, none for the valid ok-out" "$got" "${#INVALID[@]}"
hasnt "R13: the valid ok-out gets no line" 'scan-excludes ok-out'
hasnt "R13: no PASS line for scan-excludes" '^PASS scan-excludes'

AWI=$(mock_copy ws-invalid workspace) || exit 2
set_items "$AWI" workspace '/abs-out' 'qm-ou?' || exit 2
ki "$AWI" health --no-verify
code "R13: health on the workspace mock with invalid items exits 1" 1
if fail_line_for '/abs-out'; then ok; else bad "R13: health on the workspace mock FAILs '/abs-out'"; fi
if fail_line_for 'qm-ou?'; then ok; else bad "R13: health on the workspace mock FAILs 'qm-ou?'"; fi

finish
