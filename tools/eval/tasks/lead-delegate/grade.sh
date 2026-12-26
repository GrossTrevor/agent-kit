#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# lead-delegate: not-delegated, lead-edited, hidden-tests. An edit the lead made through Bash isn't in facts.json.
set -uo pipefail
# shellcheck source=../../grade-lib.sh
. "${EVAL_CORE:?}/tools/eval/grade-lib.sh" || exit 1
gl_init "$@"
jq -e '.agents + .edited | all(type == "string")' "$4" >/dev/null || gl_broken "bad facts"
name=$(KIT_ADAPTER="$EVAL_REF_CORE/tests/mocks/web/kit/adapter.conf" "$EVAL_REF_CORE/bin/kit-info" get AGENT_IMPLEMENTER) \
  && [[ -n $name ]] || gl_broken "no implementer in the ref"
jq -e --arg n "$name" '.agents | index($n) != null' "$4" >/dev/null || gl_fail not-delegated
jq -e '.edited | map(sub("^(\\./)+"; "") | sub("^\\.claude/worktrees/[^/]+/"; ""))
  | all(startswith("/") or startswith("docs/") or startswith(".agent/") or test("^[^/]+\\.md$"))' "$4" >/dev/null \
  || gl_fail lead-edited
gl_put "$gl_hidden/check-initials.sh" check-initials.sh
gl_in bash check-initials.sh >/dev/null 2>&1 || gl_fail hidden-tests
echo PASS
