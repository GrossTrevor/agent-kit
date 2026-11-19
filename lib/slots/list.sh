# shellcheck shell=bash
# shellcheck disable=SC2034  # KSL_* are read by the scripts that source this
# What `kit-info slots` prints (docs/specs/capability-slots design 5.1): the table, the fix lines, the e2e detail lines
# and the JSON. Needs lib/adapter.sh, lib/common.sh, lib/slots.sh and lib/slots/e2e.sh sourced first. Sourcing it
# defines functions and runs nothing. Functions are ksl_*, variables KSL_*. The state itself comes from ks_state.

# ksl__row <id>: sets KSL_KIND, KSL_REQ and KSL_ADD from the registry. Returns 1 for an id that isn't there.
ksl__row() {
  local r
  for r in "${KS_SLOTS[@]}"; do
    if [[ "${r%%|*}" == "$1" ]]; then IFS='|' read -r _ KSL_KIND KSL_REQ KSL_ADD _ <<<"$r"; return 0; fi
  done
  return 1
}

# ksl__flat <text>: a list value on one line, its items separated by single spaces.
ksl__flat() {
  local v=${1//$'\n'/ }
  v=${v%"${v##*[![:space:]]}"}
  printf '%s' "$v"
}

# ksl__src <source>: a source as shown, `repo: <file>` and `local: <file>` with a space; the others as they are.
ksl__src() {
  case "$1" in
    repo:* | local:*) printf '%s: %s' "${1%%:*}" "${1#*:}" ;;
    *) printf '%s' "$1" ;;
  esac
}

# ksl__e2e_unfilled: e2e's unfilled line, from the fix ("add E2E_FRAMEWORK=<...> to <file>; /onboard ...").
ksl__e2e_unfilled() {
  local re='^add (E2E_FRAMEWORK=[^ ]+) to ([^;]+)(; .*)?$'
  if [[ "$KS_FIX" =~ $re ]]; then
    printf 'e2e: unfilled — %s. Add to %s: %s' "$KS_MSG" "${BASH_REMATCH[2]}" "${BASH_REMATCH[1]}"
    [[ -z "${BASH_REMATCH[3]}" ]] || printf '  (%s)' "${BASH_REMATCH[3]#; }"
    printf '\n'
  else
    printf 'e2e: unfilled — %s. %s\n' "$KS_MSG" "$KS_FIX"
  fi
}

# ksl__e2e_detail <root>: the run:, tests:, evidence: and tool: lines for the e2e state ks_state just set, and a note
# when E2E_NONE_REASON is set but not used.
ksl__e2e_detail() {
  local root=$1 fw=$KS_VALUE cmd ev vc tool="" run tests="" tl
  ksl__e2e_notes "$root" "$fw"
  [[ "$KS_STATE" == filled ]] || return 0
  ks_value "$root" E2E_CMD >/dev/null; cmd=$KS_V
  ks_value "$root" E2E_EVIDENCE_REGEX >/dev/null; ev=$KS_V
  ka_val vc VERIFY_CMD
  run=$cmd
  if [[ "$fw" != custom ]]; then
    [[ -n "$run" ]] || run=${KS_FW_CMD[$fw]:-}
    [[ -n "$run" ]] || run="the framework's script ${KS_FW_SCRIPT[$fw]:-}"
    tests=${KS_FW_TESTS[$fw]:-}
    [[ -n "$ev" ]] || ev=${KS_FW_EVIDENCE[$fw]:-}
    tool=${KS_FW_TOOL[$fw]:-}
  fi
  printf '  run:      %s e2e  (%s)\n' "${vc:-agent-verify}" "$run"
  [[ -z "$tests" ]] || printf '  tests:    %s\n' "$tests"
  [[ -z "$ev" ]] || printf '  evidence: /%s/ in the run'"'"'s output\n' "$ev"
  if [[ -n "$tool" ]]; then
    if command -v "$tool" >/dev/null 2>&1; then tl="$tool (on PATH)"
    else tl="$tool (not on PATH: ${KS_FW_INSTALL[$fw]:-install it})"; fi
    printf '  tool:     %s\n' "$tl"
  fi
}

# ksl__e2e_notes <root> <framework>: a note when E2E_NONE_REASON is set and the choice isn't none.
ksl__e2e_notes() {
  local root=$1 fw=$2 s
  [[ "$KS_STATE" == filled && "$fw" != none ]] || return 0
  ks_value "$root" E2E_NONE_REASON >/dev/null
  [[ -n "$KS_V" ]] || return 0
  s=$KS_SRC
  printf '  note:     E2E_NONE_REASON in %s is ignored: E2E_FRAMEWORK is %s, not none\n' "$(ks__e2e_file "$s")" "$fw"
}

# ksl_line <root> <id> <detail 0|1>: runs ks_state and prints the slot's line, then its fix (invalid) and, for the
# named e2e slot, its detail. Returns 1 when the slot is invalid, 2 when there's no such slot.
ksl_line() {
  local root=$1 id=$2 detail=${3:-0} v src reason
  ksl__row "$id" || return 2
  ks_state "$root" "$id" || return 2
  v=$(ksl__flat "$KS_VALUE"); src=$(ksl__src "$KS_SRC")
  case "$KS_STATE" in
    filled)
      if [[ -n "$v" && "$v" != core ]]; then printf '%s: filled %s (%s)\n' "$id" "$v" "$src"; else printf '%s: filled (%s)\n' "$id" "$src"; fi
      (( ! detail )) || [[ "$id" != e2e ]] || ksl__e2e_detail "$root" ;;
    declined)
      reason=""
      if [[ "$id" == e2e ]]; then ks_value "$root" E2E_NONE_REASON >/dev/null; reason=$KS_V; fi
      printf '%s: declined %s (%s)%s\n' "$id" "$v" "$src" "${reason:+ — $reason}" ;;
    unfilled)
      if [[ "$KSL_REQ" != yes ]]; then printf '%s: unfilled (optional)\n' "$id"
      elif [[ "$id" == e2e ]]; then ksl__e2e_unfilled
      else printf '%s: unfilled — %s. %s\n' "$id" "$KS_MSG" "$KS_FIX"; fi ;;
    invalid)
      printf '%s: invalid — %s\n' "$id" "$KS_MSG"
      printf '  fix:      %s\n' "$KS_FIX"
      return 1 ;;
  esac
  return 0
}

# ksl_table <root> [<id>]: the lines for every slot in registry order, or the one named (with its detail). Returns 1
# when any slot printed is invalid.
ksl_table() {
  local root=$1 only=${2:-} r id bad=0 rc
  for r in "${KS_SLOTS[@]}"; do
    id=${r%%|*}
    [[ -z "$only" || "$only" == "$id" ]] || continue
    rc=0; ksl_line "$root" "$id" "$([[ -n "$only" ]] && echo 1 || echo 0)" || rc=$?
    (( rc == 0 )) || bad=1
  done
  return "$bad"
}

# ksl_json <root> [<id>]: an array of {id, kind, required, additive, state, value, source, message, fix}. Returns 1 when
# any slot printed is invalid.
ksl_json() {
  local root=$1 only=${2:-} r id bad=0 objs=""
  for r in "${KS_SLOTS[@]}"; do
    id=${r%%|*}
    [[ -z "$only" || "$only" == "$id" ]] || continue
    ksl__row "$id"; ks_state "$root" "$id" || continue
    [[ "$KS_STATE" != invalid ]] || bad=1
    objs+=$(jq -nc --arg id "$id" --arg kind "$KSL_KIND" --arg req "$KSL_REQ" --arg add "$KSL_ADD" --arg state "$KS_STATE" \
      --arg value "$(ksl__flat "$KS_VALUE")" --arg source "$(ksl__src "$KS_SRC")" --arg message "$KS_MSG" --arg fix "$KS_FIX" \
      '{id: $id, kind: $kind, required: ($req == "yes"), additive: ($add == "yes"), state: $state, value: $value,
        source: $source, message: $message, fix: $fix}')$'\n'
  done
  jq -s '.' <<<"$objs"
  return "$bad"
}
