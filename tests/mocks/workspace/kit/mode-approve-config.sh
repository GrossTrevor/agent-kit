#!/usr/bin/env bash
# A kit verify mode (VERIFY_KIT_MODES "approve-config", marked user), a test double: prints what it was given, then
# exits as told.
#   stdout   "arg: <a>" per argument, then "env: <NAME>=<value>" for each variable a kit mode is given, MODE,
#            VERBOSE and the one $MOCK_MODE_ENV names (unset ones print as empty)
#   effect   touches $MOCK_MODE_MARK, if it's set
#   exit     ${MOCK_MODE_EXIT:-0}
set -uo pipefail
for a in "$@"; do printf 'arg: %s\n' "$a"; done
for n in ROOT LOGDIR CORE_HOME KIT_DIR AV_MODE AV_KIT_MODE MODE VERBOSE ${MOCK_MODE_ENV:-}; do
  printf 'env: %s=%s\n' "$n" "${!n-}"
done
[[ -n "${MOCK_MODE_MARK:-}" ]] && touch "$MOCK_MODE_MARK"
exit "${MOCK_MODE_EXIT:-0}"
