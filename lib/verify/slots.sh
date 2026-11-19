# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, AV_CFG_ROOT are set by the driver
# The capability slots in agent-verify's reports (capability-slots R4, R20-R26, R31; design 5.2-5.4). Sourced; defines
# functions and records the environment's own slot values (the config is exported into the environment afterwards).
#   av_slot_lines     the Needs attention lines (ks_attention), with only the environment's own values as "environment"
#   av_slots_attention  an AV_ATTENTION_HOOKS hook: in full only, "needs attention:" then "  ! <line>"
#   av_slots_check    in full: the step "slots valid", only when a slot is invalid
#   av_paths_slots    paths: one kit-info slots line per registry slot, indented
# shellcheck source=../slots.sh disable=SC1091
. "${BASH_SOURCE[0]%/*}/../slots.sh"
# shellcheck source=../slots/e2e.sh disable=SC1091
. "${BASH_SOURCE[0]%/*}/../slots/e2e.sh"
# shellcheck source=../slots/list.sh disable=SC1091
. "${BASH_SOURCE[0]%/*}/../slots/list.sh"

declare -gA AV_SLOT_ENV0=()
AV_SLOT_KEYS=()
for __r in "${KS_SLOTS[@]}"; do
  IFS='|' read -r _ _ _ _ __ks _ <<<"$__r"
  for __k in $__ks; do
    [[ "$__k" =~ ^[A-Z][A-Z0-9_]*$ ]] || continue
    AV_SLOT_KEYS+=("$__k")
    [[ -z "${!__k:-}" ]] || AV_SLOT_ENV0[$__k]=${!__k}
  done
done
unset __r __k __ks

av_slot_env() {  # in a subshell: the slot keys as the environment had them before the config loaded
  local k
  for k in "${AV_SLOT_KEYS[@]}"; do
    if [[ -n "${AV_SLOT_ENV0[$k]+x}" ]]; then export "$k=${AV_SLOT_ENV0[$k]}"; else unset "$k"; fi
  done
}
av_slot_lines() { ( av_slot_env; ks_attention "${AV_CFG_ROOT:-$ROOT}" ); }
av_slot_invalid() { local l; l=$(av_slot_lines) || return 0; grep -E '^[a-z0-9-]+: invalid config' <<<"$l" || true; }

av_slots_attention() {
  [[ "${MODE:-}" == full ]] || return 0
  local l; l=$(av_slot_lines) || return 0
  [[ -n "$l" ]] || return 0
  echo "needs attention:"
  while IFS= read -r l; do printf '  ! %s\n' "$l"; done <<<"$l"
}
AV_ATTENTION_HOOKS+=(av_slots_attention)

av_slots_fail() { printf '%s\n' "$1"; return 1; }
av_slots_check() {
  local bad; bad=$(av_slot_invalid)
  [[ -n "$bad" ]] || return 0
  step extra "slots valid" av_slots_fail "$bad"
}

av_paths_slots() { ( av_slot_env; ksl_table "${AV_CFG_ROOT:-$ROOT}" ) | sed 's/^/  /'; return 0; }
