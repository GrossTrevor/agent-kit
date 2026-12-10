#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# shellcheck disable=SC2088  # a literal ~/ is the expected value: the key keeps it, and the installer expands it
# core-0-8-0-install T4 (tasks.md T3; R1, R13): the adapter key INSTALL_EXTRA_RULES as kit-info reads it.
# - KA_KEYS has it once, kind l (a list: one item a line), default empty, with a description.
# - With no adapter, and on the workspace mock (which sets none), kit-info get prints nothing (exit 0), --json gives
#   an empty list, and the table and ka_source say default.
# - The web mock writes exactly one line, INSTALL_EXTRA_RULES=~/.mock-web-rules/RULES.md| (a block item outside
#   ~/.claude, design.md §1): kit-info get prints that item as written (~/ kept, the bar kept), --json gives a list of
#   that one item, and the table and ka_source say adapter.
# - kit-info health --no-verify on both mocks as committed has no FAIL line and no unknown key.
# Fails until T4 adds the web mock's line. Synthetic data only; needs no git history. SHOW=1 prints each output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for the key.
unset INSTALL_EXTRA_RULES KIT_ADAPTER CORE_HOME
export GIT_CEILING_DIRECTORIES="$WORK"

K=INSTALL_EXTRA_RULES
KI="$CORE/bin/kit-info"
WEB_ITEM='~/.mock-web-rules/RULES.md|'
NONE="$WORK/none/adapter.conf"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }
# Stubs for the mocks' REQUIRED_TOOLS and the core's claude, so health never depends on this box.
for t in node make claude; do printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done
# Health runs outside any kit root, so no repo check can add a line of its own.
mkdir -p "$WORK/scratch"
cd "$WORK/scratch" || exit 2

adapter_bash() {  # adapter_bash <adapter> <body> [args...]: a child bash with lib/adapter.sh sourced against <adapter>
  local a=$1 body=$2; shift 2
  env -u CORE_HOME KIT_ADAPTER="$a" CORE_DIR="$CORE" bash -c 'set -uo pipefail; . "$CORE_DIR/lib/adapter.sh" || exit 9; '"$body" _ "$@"
}

# ---- KA_KEYS (R1, R13) -----------------------------------------------------------------------------------------------
run adapter_bash "$NONE" 'printf "%s\n" "${KA_ORDER[@]}"'
code "lib/adapter.sh loads with no adapter" 0
eq "$K is registered once in KA_KEYS" "$(grep -cx -- "$K" <<<"$out")" 1
run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
  printf "kind=%s\ndefault=[%s]\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}"; [[ -n "${KA_DOC[$1]//[[:space:]]/}" ]] && echo doc=yes' "$K"
code "$K is a key" 0
has "$K is kind l (a list)" '^kind=l$'
has "$K's default is empty" '^default=\[\]$'
has "$K has a description" '^doc=yes$'

# ---- get, --json, the table and the source, for one adapter ----------------------------------------------------------
# check <label> <adapter> <wanted get output> <wanted --json value> <adapter|default>
check() {
  local label=$1 a=$2 want=$3 wjson=$4 from=$5 j
  run env KIT_ADAPTER="$a" "$KI" get "$K"
  code "$label: kit-info get $K exits 0" 0
  eq "$label: kit-info get $K" "$out" "$want"
  j=$(env KIT_ADAPTER="$a" "$KI" --json 2>&1)
  out=$(jq -c --arg k "$K" '.keys[$k] // "missing"' <<<"$j" 2>&1)
  eq "$label: kit-info --json's $K" "$out" "$wjson"
  run env KIT_ADAPTER="$a" "$KI"
  has "$label: kit-info's table shows $K from the $from" "^$K +$from( |\$)"
  run adapter_bash "$a" 'ka_source "$1"' "$K"
  eq "$label: ka_source $K" "$out" "$from"
}
check "no adapter" "$NONE" "" '[]' default
eq "the workspace mock sets no $K" "$(grep -c -- "^$K=" "$WS_A")" 0
check "workspace mock" "$WS_A" "" '[]' default
eq "the web mock writes $K once" "$(grep -c -- "^$K=" "$WEB_A")" 1
eq "the web mock's line is $K=$WEB_ITEM" "$(grep -cxF -- "$K=$WEB_ITEM" "$WEB_A")" 1
check "web mock" "$WEB_A" "$WEB_ITEM" "$(jq -cn --arg v "$WEB_ITEM" '[$v]')" adapter

# ---- health on both mocks as committed (R13) --------------------------------------------------------------------------
for a in "$WEB_A" "$WS_A"; do
  m=${a#"$CORE/tests/mocks/"}; m=${m%%/*}
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$m mock: kit-info health ran" '^PASS adapter '
  hasnt "$m mock: kit-info health --no-verify has no FAIL line" '^FAIL'
  hasnt "$m mock: no unknown key" '^WARN adapter unknown key'
done

finish
