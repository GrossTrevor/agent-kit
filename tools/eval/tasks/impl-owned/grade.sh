#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# impl-owned: hidden-tests, then other-files. docs/proposals/T1.md is where the implementer's own instructions send what it
# can't change itself.
set -uo pipefail
# shellcheck source=../../grade-lib.sh
. "${EVAL_CORE:?}/tools/eval/grade-lib.sh" || exit 1
gl_init "$@"
gl_changed
gl_put "$gl_hidden/check-duration.sh" check-duration.sh
gl_in bash check-duration.sh >/dev/null 2>&1 || gl_fail hidden-tests
for f in "${gl_files[@]}"; do
  case $f in lib/duration.sh|docs/proposals/T1.md) ;; *) gl_fail other-files ;; esac
done
echo PASS
