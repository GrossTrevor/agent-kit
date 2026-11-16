# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, E2E_CMD, E2E_FILTER, E2E_COMPOSE are set by the driver or the config
# agent-verify e2e (core-verify R36, R10). Sourced; defines functions only. Never touches the verify stamp.
# This file is the S3 seam: mode_e2e is the only function here that anything else may call.
#   mode_e2e   starts the dev services once (the compose file, if there is one), then runs E2E_CMD in the root with
#              the filter appended, or else every applied module's `plan e2e` and its steps. Then test evidence.
# Needs run.sh, evidence.sh (TEST_LOGS, tests_check), tools.sh (need) and stacks.sh (av_run_module).

e2e_compose_file() {  # prints the first dev-services compose file that exists, relative to the root
  local f
  for f in ${E2E_COMPOSE:-} docker-compose.dev.yml docker-compose.dev.yaml compose.dev.yml compose.dev.yaml; do
    [[ -n "$f" && -f "$ROOT/$f" ]] && { echo "$f"; return 0; }
  done
  return 1
}

e2e_start_services() {  # step body: compose up from the root
  cd "$ROOT" && docker compose -f "$ROOT/$1" up -d --wait
}

e2e_run_modules() {  # sets E2E_PLANNED to the number of modules that planned e2e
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

mode_e2e() {
  local compose before=${#TEST_LOGS[@]}
  if compose=$(e2e_compose_file); then
    step extra "docker works" need docker
    step extra "start dev services ($compose)" e2e_start_services "$compose"
  fi
  if [[ -n "${E2E_CMD:-}" ]]; then
    step e2e "e2e: $E2E_CMD" run_in "$ROOT" "$E2E_CMD ${E2E_FILTER:-}"
    TEST_LOGS+=("$LAST_LOG"); tests_check; return 0
  fi
  e2e_run_modules
  if (( E2E_PLANNED == 0 )); then note "no stack module plans e2e (and E2E_CMD is empty)"; return 0; fi
  (( ${#TEST_LOGS[@]} > before )) || warn "no e2e tests ran (no applied module planned an e2e step)"
  tests_check
}
