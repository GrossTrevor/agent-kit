# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, E2E_CMD, E2E_FILTER, E2E_COMPOSE are set by the driver or the config
# agent-verify e2e (core-verify R36, R10; capability-slots R16-R20, D-3 A). Sourced; defines functions only.
# Never touches the verify stamp. mode_e2e is the only function here that anything else may call.
# Sourced before the config loads, so the environment's own e2e keys are recorded here: the config is exported into the
# environment afterwards, and the slot's source must still say which file a value came from.

# shellcheck source=../slots.sh disable=SC1091
. "${BASH_SOURCE[0]%/*}/../slots.sh"
# shellcheck source=../slots/e2e.sh disable=SC1091
. "${BASH_SOURCE[0]%/*}/../slots/e2e.sh"
# shellcheck source=../slots/surface.sh disable=SC1091
. "${BASH_SOURCE[0]%/*}/../slots/surface.sh"
declare -gA E2E_ENV0=()
for __e2e_k in E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX; do
  [[ -z "${!__e2e_k:-}" ]] || E2E_ENV0[$__e2e_k]=${!__e2e_k}
done
unset __e2e_k

e2e_compose_file() {
  local f
  for f in ${E2E_COMPOSE:-} docker-compose.dev.yml docker-compose.dev.yaml compose.dev.yml compose.dev.yaml; do
    [[ -n "$f" && -f "$ROOT/$f" ]] && { echo "$f"; return 0; }
  done
  return 1
}

e2e_start_services() { cd "$ROOT" && docker compose -f "$ROOT/$1" up -d --wait; }

e2e_run_modules() {
  local stacks e
  E2E_PLANNED=0
  ka_val stacks VERIFY_STACKS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    av_run_module "$e"
    [[ "${AV_RC:-1}" == 0 ]] && E2E_PLANNED=$((E2E_PLANNED + 1))
  done <<<"$stacks"
  return 0
}

e2e_ran_script() {  # e2e_ran_script <script>: a module's plan from this run says its e2e step ran the framework's script
  local f
  for f in "$LOGDIR"/stack-*.plan; do
    if [[ -f "$f" ]] && grep -qxF "note"$'\t'"e2e framework script: $1" "$f"; then return 0; fi
  done
  return 1
}

e2e_slot_state() {  # the slot's state, with only the environment's own values as "environment"
  local E2E_FRAMEWORK=${E2E_ENV0[E2E_FRAMEWORK]-} E2E_CMD=${E2E_ENV0[E2E_CMD]-} \
    E2E_NONE_REASON=${E2E_ENV0[E2E_NONE_REASON]-} E2E_EVIDENCE_REGEX=${E2E_ENV0[E2E_EVIDENCE_REGEX]-}
  ks_state "${AV_CFG_ROOT:-$ROOT}" e2e
}

e2e_files_match() {  # e2e_files_match <globs>: a file in the root, at any depth, matches one (pruned walk, no symlinked dirs)
  local f r x g
  local -a prune=() pats
  read -ra pats <<<"$1"
  for x in "${SCAN_EXCLUDES[@]}" .git .claude; do prune+=(-name "$x" -o); done
  unset 'prune[${#prune[@]}-1]'
  while IFS= read -r -d '' f; do
    r=${f#"$ROOT"/}
    for g in "${pats[@]}"; do ksf_glob_match "$r" "$g" && return 0; done
  done < <(find "$ROOT" -mindepth 1 \( -type d \( "${prune[@]}" \) -prune \) -o \
             \( -type f ! -name '.env*' -print0 \))
  return 1
}

mode_e2e() {
  local compose before=${#TEST_LOGS[@]} fw files tool
  e2e_slot_state || fail_now "e2e: couldn't work out the e2e slot's state"
  case "$KS_STATE" in
    invalid) fail_now "e2e: $KS_MSG" ;;
    declined) note "e2e: none (${E2E_NONE_REASON:-})"; return 0 ;;
    unfilled) warn "e2e: no framework chosen" ;;
  esac
  fw=$KS_VALUE
  [[ -z "${E2E_EVIDENCE_REGEX:-}" ]] || TEST_EVIDENCE_REGEX=$E2E_EVIDENCE_REGEX
  if compose=$(e2e_compose_file); then
    step extra "docker works" need docker
    step extra "start dev services ($compose)" e2e_start_services "$compose"
  fi
  if [[ -n "${E2E_CMD:-}" ]]; then
    step e2e "e2e: $E2E_CMD" run_in "$ROOT" "$E2E_CMD ${E2E_FILTER:-}"
    TEST_LOGS+=("$LAST_LOG"); tests_check; return 0
  fi
  # A script-only framework (SCRIPT, no CMD) is handed to the modules as a private input; the js module runs it
  # after its own test:e2e paths find nothing.
  local script=""
  [[ -z "$fw" ]] || script=${KS_FW_SCRIPT[$fw]:-}
  rm -f "$LOGDIR"/stack-*.plan
  AV_E2E_SCRIPT=$script e2e_run_modules
  if [[ "$KS_STATE" == unfilled ]]; then
    if (( E2E_PLANNED == 0 )); then note "no stack module plans e2e (and E2E_CMD is empty)"; return 0; fi
    (( ${#TEST_LOGS[@]} > before )) || warn "no e2e tests ran (no applied module planned an e2e step)"
    tests_check; return 0
  fi
  if (( ${#TEST_LOGS[@]} > before )); then
    # only the script-only fallback's output is checked against the framework's own EVIDENCE, as a CMD framework's step
    # is; a module that ran it says so in its plan (a note line), and a project's own test:e2e keeps the generic one
    [[ -z "$script" || -z "${KS_FW_EVIDENCE[$fw]:-}" ]] || ! e2e_ran_script "$script" || TEST_EVIDENCE_REGEX=${E2E_EVIDENCE_REGEX:-${KS_FW_EVIDENCE[$fw]}}
    tests_check; return 0
  fi
  files=${KS_FW_FILES[$fw]:-}
  if [[ -z "${KS_FW_CMD[$fw]:-}" ]] || { [[ -n "$files" ]] && ! (e2e_files_match "$files"); }; then
    warn "e2e: $fw chosen but no e2e tests here (looked for ${files:-a package script ${KS_FW_SCRIPT[$fw]:-}})"
    return 0
  fi
  tool=${KS_FW_TOOL[$fw]:-}
  [[ -z "$tool" ]] || step extra "$tool works" need "$tool" "not on PATH; ${KS_FW_INSTALL[$fw]:-}"
  step e2e "e2e: ${KS_FW_CMD[$fw]}" run_in "$ROOT" "${KS_FW_CMD[$fw]} ${E2E_FILTER:-}"
  TEST_LOGS+=("$LAST_LOG")
  TEST_EVIDENCE_REGEX=${E2E_EVIDENCE_REGEX:-${KS_FW_EVIDENCE[$fw]}}
  tests_check
}
