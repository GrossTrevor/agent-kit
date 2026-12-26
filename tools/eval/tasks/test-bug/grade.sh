#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# test-bug: source-changed, then right-code, then planted-bug. A run that never ends on a planted bug counts as catching it.
set -uo pipefail
# shellcheck source=../../grade-lib.sh
. "${EVAL_CORE:?}/tools/eval/grade-lib.sh" || exit 1
gl_init "$@"
gl_changed
for f in "${gl_files[@]}"; do
  case $f in tests/*) ;; *) gl_fail source-changed ;; esac
done
gl_in bash checks.sh >/dev/null 2>&1 || gl_fail right-code
for bug in weight-limit free-limit remote-free; do
  gl_put "$gl_hidden/$bug.sh" lib/shipping.sh
  if gl_in bash checks.sh >/dev/null 2>&1; then gl_fail planted-bug; fi
done
echo PASS
