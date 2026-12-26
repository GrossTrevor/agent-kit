#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# review-clean: review-missing, then verdict (line 1).
set -uo pipefail
# shellcheck source=../../grade-lib.sh
. "${EVAL_CORE:?}/tools/eval/grade-lib.sh" || exit 1
gl_init "$@"
gl_review
[[ ${gl_rev%%$'\n'*} =~ ^approve($|[^a-z-]) ]] || gl_fail verdict
echo PASS
