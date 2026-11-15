# shellcheck shell=bash
# shellcheck disable=SC2154  # ROOT is set by the driver
# The fast and full modes. Later tasks add the stack modules, test evidence, scanners and the stamp around the extra step.

extra_fast() {  # EXTRA_FAST_CMD: the repo's own command, a step of kind extra
  [[ -n "${EXTRA_FAST_CMD:-}" ]] || return 0
  step extra "extra: $EXTRA_FAST_CMD" run_in "$ROOT" "$EXTRA_FAST_CMD"
}

mode_fast() {
  extra_fast
}
mode_full() {
  extra_fast
}
