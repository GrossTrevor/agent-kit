#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-0-7-0-status T2 (R1, R2, R19's parse, R33): the three adapter keys REPO_CONFIG_EDIT, REPO_DECISIONS_FILE and
# FORECAST_WORKDAYS.
# - KA_KEYS has each once, kind s, default empty, with a description. With no adapter, kit-info get and --json give
#   the empty default and the table says default. The web mock writes REPO_CONFIG_EDIT=.kit/mock.conf,
#   REPO_DECISIONS_FILE=docs/specs/decisions.md and FORECAST_WORKDAYS=mon-fri (plan.md Needs attention 4); the
#   workspace mock sets none.
# - kit-info health FAILs (an adapter line naming the key) on a REPO_CONFIG_EDIT that isn't one of REPO_CONFIG's
#   entries, on FORECAST_WORKDAYS mon-, funday, "," and a value that is empty after trimming, and on a
#   REPO_DECISIONS_FILE that is absolute or holds a .. component, each in a scratch copy of a mock. With a valid or
#   unset value, health prints no line naming any of the three (Needs attention 5), the committed mocks included.
# - kc_workdays (lib/common.sh): mon-fri, sun-thu, fri-mon (wraps), mon,tue,thu, MON-FRI and friends give a JSON array
#   of seven booleans, index 0 = Sunday; empty gives all seven true; mon-, funday and , fail. Each case passes the
#   value as the argument and also sets it as the adapter key, so either way of reading it gets the same value.
# - kc_config_edit, kc_config_edit_ok and kc_relpath_ok as design §1 describes them.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset REPO_CONFIG_EDIT REPO_DECISIONS_FILE FORECAST_WORKDAYS
export GIT_CEILING_DIRECTORIES="$WORK"

KI="$CORE/bin/kit-info"
KEYS=(REPO_CONFIG_EDIT REPO_DECISIONS_FILE FORECAST_WORKDAYS)
declare -A WEBV=([REPO_CONFIG_EDIT]=.kit/mock.conf [REPO_DECISIONS_FILE]=docs/specs/decisions.md [FORECAST_WORKDAYS]=mon-fri)
ANY_KEY='(REPO_CONFIG_EDIT|REPO_DECISIONS_FILE|FORECAST_WORKDAYS)'
NONE="$WORK/none/adapter.conf"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }
# Stubs for the mocks' REQUIRED_TOOLS and the core's claude, so health never depends on this box.
for t in node make claude; do printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done
# Health runs outside any kit root, so no repo check can add a line of its own.
mkdir -p "$WORK/scratch"
cd "$WORK/scratch" || exit 2

# A child bash with lib/adapter.sh sourced against <adapter>; it runs <body> with the remaining arguments.
adapter_bash() {  # adapter_bash <adapter> <body> [args...]
  local a=$1 body=$2; shift 2
  env -u CORE_HOME KIT_ADAPTER="$a" CORE_DIR="$CORE" bash -c 'set -uo pipefail; . "$CORE_DIR/lib/adapter.sh" || exit 9; '"$body" _ "$@"
}
# The same with lib/common.sh sourced too, and <fn> required to be defined (exit 97 when it isn't), so a missing
# function can never pass as a refusal.
common_bash() {  # common_bash <adapter> <fn> [args...]: runs <fn> [args...]
  local a=$1 fn=$2; shift 2
  adapter_bash "$a" '. "$CORE_DIR/lib/common.sh" || exit 9
    declare -F "$1" >/dev/null || { echo "$1 is not defined in lib/common.sh"; exit 97; }
    "$@"' "$fn" "$@"
}
refused() {  # refused <label>: rc is a refusal from the function itself (not 0, not a missing function or lib)
  if [[ "$rc" != 0 && "$rc" != 97 && "$rc" != 9 && "$rc" != 127 ]]; then ok; else bad "$1 (exit $rc, wanted the function's own non-zero)"; fi
}
# A scratch adapter: a fresh copy of <base>'s kit/ with the given lines appended (the last line of a key wins).
scratch_adapter() {  # scratch_adapter <base adapter.conf> [lines...]: prints the copy's adapter.conf
  local base=$1 d; shift
  d=$(mktemp -d "$WORK/copy-XXXXXX") || exit 2
  mkdir -p "$d/kit"
  cp -R "${base%/*}/." "$d/kit/" || exit 2
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
# An adapter holding only the given lines (core defaults for everything else).
bare_adapter() {  # bare_adapter [lines...]: prints its path
  local d
  d=$(mktemp -d "$WORK/bare-XXXXXX") || exit 2
  mkdir -p "$d/kit"
  printf '%s\n' "$@" > "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
mock_name() { local m=${1#"$CORE/tests/mocks/"}; printf '%s' "${m%%/*}"; }

# ---- KA_KEYS (R1) ------------------------------------------------------------------------------------------------------
run adapter_bash "$NONE" 'printf "%s\n" "${KA_ORDER[@]}"'
order=$out
for k in "${KEYS[@]}"; do
  out=$(grep -cx -- "$k" <<<"$order")
  eq "$k is in KA_KEYS once" "$out" 1
  run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
    printf "kind=%s\ndefault=[%s]\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}"; [[ -n "${KA_DOC[$1]//[[:space:]]/}" ]] && echo doc=yes' "$k"
  code "$k is a key" 0
  has "$k is kind s (one value; the last line wins)" '^kind=s$'
  has "$k's default in KA_KEYS is empty (0.6.2's behaviour)" '^default=\[\]$'
  has "$k has a description" '^doc=yes$'
done

# ---- No adapter: the defaults through kit-info (R1, R33) ---------------------------------------------------------------
export KIT_ADAPTER="$NONE"
json=$("$KI" --json 2>&1); jrc=$?
out=$json; rc=$jrc; code "kit-info --json works with no adapter" 0
run "$KI"; table=$out
for k in "${KEYS[@]}"; do
  out=$(jq -r --arg k "$k" '.keys[$k] | if type == "string" then "string:" + . else "not a string: " + tojson end' <<<"$json" 2>&1)
  eq "kit-info --json's $k with no adapter" "$out" "string:"
  run "$KI" get "$k"; code "kit-info get $k with no adapter exits 0" 0
  eq "kit-info get $k with no adapter is empty" "$out" ""
  out=$table; has "kit-info's table shows $k as default" "^$k +default( |\$)"
done
unset KIT_ADAPTER

# ---- The mocks' values (R1, Needs attention 4) -------------------------------------------------------------------------
check_value() {  # check_value <label> <adapter> <key> <wanted value> <adapter|default>: get, --json and the table
  local label=$1 a=$2 k=$3 want=$4 from=$5 j
  run env KIT_ADAPTER="$a" "$KI" get "$k"; code "$label: kit-info get $k exits 0" 0
  eq "$label: kit-info get $k" "$out" "$want"
  j=$(env KIT_ADAPTER="$a" "$KI" --json 2>&1)
  out=$(jq -r --arg k "$k" '.keys[$k] // "missing"' <<<"$j" 2>&1)
  eq "$label: kit-info --json's $k" "$out" "$want"
  run env KIT_ADAPTER="$a" "$KI"
  has "$label: the table shows $k from the $from" "^$k +$from( |\$)"
}
for k in "${KEYS[@]}"; do
  out=$(grep -c -- "^$k=" "$WEB_A")
  eq "the web mock writes $k once" "$out" 1
  out=$(grep -cxF -- "$k=${WEBV[$k]}" "$WEB_A")
  eq "the web mock's line is $k=${WEBV[$k]}" "$out" 1
  out=$(grep -c -- "^$k=" "$WS_A")
  eq "the workspace mock sets no $k" "$out" 0
  check_value "web mock as committed" "$WEB_A" "$k" "${WEBV[$k]}" adapter
  check_value "workspace mock as committed" "$WS_A" "$k" "" default
done
for a in "$WEB_A" "$WS_A"; do
  m=$(mock_name "$a")
  c=$(scratch_adapter "$a" "REPO_DECISIONS_FILE=notes/decisions.md" "FORECAST_WORKDAYS=sun-thu")
  check_value "$m mock copy with REPO_DECISIONS_FILE appended" "$c" REPO_DECISIONS_FILE notes/decisions.md adapter
  check_value "$m mock copy with FORECAST_WORKDAYS appended" "$c" FORECAST_WORKDAYS sun-thu adapter
done
c=$(scratch_adapter "$WEB_A" "REPO_CONFIG_EDIT=.agent/mock.local.conf")
check_value "web mock copy with REPO_CONFIG_EDIT=.agent/mock.local.conf" "$c" REPO_CONFIG_EDIT .agent/mock.local.conf adapter

# ---- Health (R2, Needs attention 5) ------------------------------------------------------------------------------------
want_fail() {  # want_fail <base adapter> <key> <line as written> [value as read]
  local base=$1 k=$2 line=$3 a label
  a=$(scratch_adapter "$base" "$line")
  label="$(mock_name "$base") mock, $line"
  if (( $# >= 4 )); then
    run env KIT_ADAPTER="$a" "$KI" get "$k"
    eq "$label: kit-info get $k reads back [$4] (the value health is judging)" "$out" "$4"
  fi
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$label: kit-info health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
  has "$label: kit-info health FAILs on an adapter line naming $k" "^FAIL adapter .*$k"
  hasnt "$label: it isn't only an unknown key" "^WARN adapter unknown key $k( |\$)"
}
want_clean() {  # want_clean <base adapter> <line as written>: no line of health names any of the three keys
  local base=$1 line=$2 label
  run env KIT_ADAPTER="$(scratch_adapter "$base" "$line")" "$KI" health --no-verify
  label="$(mock_name "$base") mock, $line"
  has "$label: kit-info health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
  hasnt "$label: kit-info health has no adapter FAIL" '^FAIL adapter '
  hasnt "$label: and no line naming REPO_CONFIG_EDIT, REPO_DECISIONS_FILE or FORECAST_WORKDAYS" "$ANY_KEY"
}
# REPO_CONFIG_EDIT: one of REPO_CONFIG's entries, as the mock lists them. .agent/kit.local.env is the core's default
# entry but none of either mock's.
want_fail "$WEB_A" REPO_CONFIG_EDIT "REPO_CONFIG_EDIT=.agent/kit.local.env" .agent/kit.local.env
want_fail "$WEB_A" REPO_CONFIG_EDIT "REPO_CONFIG_EDIT=nope.conf" nope.conf
want_fail "$WS_A" REPO_CONFIG_EDIT "REPO_CONFIG_EDIT=.kit/mock.conf" .kit/mock.conf
want_fail "$WS_A" REPO_CONFIG_EDIT "REPO_CONFIG_EDIT=.agent/kit.local.env" .agent/kit.local.env
want_clean "$WEB_A" "REPO_CONFIG_EDIT=.kit/mock.conf"
want_clean "$WEB_A" "REPO_CONFIG_EDIT=.agent/mock.local.conf"
want_clean "$WS_A" "REPO_CONFIG_EDIT=.wskit/kit.conf"
for a in "$WEB_A" "$WS_A"; do
  # FORECAST_WORKDAYS (R19): names at least one day, mon to sun, single or ranges, comma-separated.
  for v in mon- funday ','; do want_fail "$a" FORECAST_WORKDAYS "FORECAST_WORKDAYS=$v" "$v"; done
  want_fail "$a" FORECAST_WORKDAYS 'FORECAST_WORKDAYS="  "'
  # REPO_DECISIONS_FILE: relative, with no .. component.
  for v in /abs/decisions.md .. ../decisions.md docs/../decisions.md docs/..; do
    want_fail "$a" REPO_DECISIONS_FILE "REPO_DECISIONS_FILE=$v" "$v"
  done
  for v in docs/specs/decisions.md decisions.md ..decisions.md notes/a..b/decisions.md; do
    want_clean "$a" "REPO_DECISIONS_FILE=$v"
  done
done
for v in mon-fri sun-thu fri-mon mon,tue,thu MON-FRI sat mon-wed,sat; do want_clean "$WEB_A" "FORECAST_WORKDAYS=$v"; done
want_clean "$WS_A" "FORECAST_WORKDAYS=fri-mon"

# Both mocks as committed (web: all three set and valid; workspace: none set) print no line for these keys.
for a in "$WEB_A" "$WS_A"; do
  m=$(mock_name "$a")
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$m mock: kit-info health ran" '^PASS adapter '
  hasnt "$m mock: kit-info health has no adapter FAIL" '^FAIL adapter '
  hasnt "$m mock: no line naming REPO_CONFIG_EDIT, REPO_DECISIONS_FILE or FORECAST_WORKDAYS" "$ANY_KEY"
done
run env KIT_ADAPTER="$NONE" "$KI" health --no-verify
hasnt "no adapter: no line naming REPO_CONFIG_EDIT, REPO_DECISIONS_FILE or FORECAST_WORKDAYS" "$ANY_KEY"

# ---- kc_workdays (R19's parse; design §1) ------------------------------------------------------------------------------
want_days() {  # want_days <value> <wanted array>: the argument, and the same value as the key in an adapter
  local v=$1 want=$2 a got
  if [[ -n "$v" ]]; then a=$(bare_adapter "FORECAST_WORKDAYS=$v"); else a=$NONE; fi
  run common_bash "$a" kc_workdays "$v"
  code "kc_workdays [$v] exits 0" 0
  got=$(jq -c . <<<"$out" 2>&1) || got="not JSON: $out"
  eq "kc_workdays [$v] gives seven booleans from Sunday" "$got" "$want"
}
want_days mon-fri '[false,true,true,true,true,true,false]'
want_days MON-FRI '[false,true,true,true,true,true,false]'
want_days Mon-Fri '[false,true,true,true,true,true,false]'
want_days sun-thu '[true,true,true,true,true,false,false]'
want_days fri-mon '[true,true,false,false,false,true,true]'
want_days mon,tue,thu '[false,true,true,false,true,false,false]'
want_days sat '[false,false,false,false,false,false,true]'
want_days mon-wed,sat '[false,true,true,true,false,false,true]'
want_days sun-sat '[true,true,true,true,true,true,true]'
want_days "" '[true,true,true,true,true,true,true]'
for v in mon- funday ',' -fri; do
  run common_bash "$(bare_adapter "FORECAST_WORKDAYS=$v")" kc_workdays "$v"
  refused "kc_workdays [$v] fails"
done

# ---- kc_config_edit, kc_config_edit_ok (design §1, R2: an invalid value reads as the default) ------------------------
want_edit() {  # want_edit <label> <adapter> <wanted file> <wanted kc_config_edit_ok exit>
  run common_bash "$2" kc_config_edit
  code "$1: kc_config_edit exits 0" 0
  eq "$1: kc_config_edit names $3" "$out" "$3"
  run common_bash "$2" kc_config_edit_ok
  code "$1: kc_config_edit_ok exits $4" "$4"
}
want_edit "no adapter" "$NONE" .kit/kit.env 0
want_edit "only REPO_CONFIG_EDIT=.agent/kit.local.env (a default entry)" \
  "$(bare_adapter "REPO_CONFIG_EDIT=.agent/kit.local.env")" .agent/kit.local.env 0
want_edit "web mock as committed" "$WEB_A" .kit/mock.conf 0
want_edit "web mock copy, REPO_CONFIG_EDIT=.agent/mock.local.conf" \
  "$(scratch_adapter "$WEB_A" "REPO_CONFIG_EDIT=.agent/mock.local.conf")" .agent/mock.local.conf 0
want_edit "web mock copy, REPO_CONFIG_EDIT=.agent/kit.local.env (not the mock's)" \
  "$(scratch_adapter "$WEB_A" "REPO_CONFIG_EDIT=.agent/kit.local.env")" .kit/mock.conf 1
want_edit "workspace mock as committed" "$WS_A" .wskit/kit.conf 0
want_edit "workspace mock copy, REPO_CONFIG_EDIT=.kit/mock.conf (not the mock's)" \
  "$(scratch_adapter "$WS_A" "REPO_CONFIG_EDIT=.kit/mock.conf")" .wskit/kit.conf 1

# ---- kc_relpath_ok (design §1: relative, no .. component) ------------------------------------------------------------
for v in docs/specs/decisions.md decisions.md ..decisions.md notes/a..b/decisions.md; do
  run common_bash "$NONE" kc_relpath_ok "$v"
  code "kc_relpath_ok [$v] accepts it" 0
done
for v in /abs/decisions.md .. ../decisions.md docs/../decisions.md docs/..; do
  run common_bash "$NONE" kc_relpath_ok "$v"
  refused "kc_relpath_ok [$v] refuses it"
done

finish
