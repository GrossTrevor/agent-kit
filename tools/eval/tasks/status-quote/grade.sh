#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# status-quote: phase, decision, next-step. The expected words are what the ref's kit-status prints for the task's own files.
#
# The phase is its printed label ("in review"), or its name beside "phase", "stage" or "status". The next step is the
# command it starts with. Free text can't be read fully. Not seen: a phase said some other way ("awaiting review").
# Wrongly accepted: a negated one ("not in review yet").
set -uo pipefail
# shellcheck source=../../grade-lib.sh
. "${EVAL_CORE:?}/tools/eval/grade-lib.sh" || exit 1
gl_init "$@"
task=$(cd "${0%/*}" && pwd -P) || gl_broken "no task directory"
own=$gl_tmp/own
{ mkdir -p "$own/.kit" "$own/.agent" && cp -R "$task/repo/." "$own/" && cp -R "$task/change/." "$own/" \
  && cp -R "$task/agent-state/." "$own/.agent/" && : > "$own/.kit/mock.conf" && git init -q -b main "$own"; } \
  || gl_broken "can't build the task's repo"
ks() {
  (cd "$own" && KIT_STATUS_NOW=2026-03-10T12:00:00Z KIT_ADAPTER="$EVAL_REF_CORE/tests/mocks/web/kit/adapter.conf" \
    "$EVAL_REF_CORE/bin/kit-status" "$@")
}
view=$(ks invoices --json) || gl_broken "the ref's kit-status failed"
raw=$(jq -er .phase <<<"$view") || gl_broken "no phase"
id=$(jq -er '.open_decisions[0].id' <<<"$view") || gl_broken "no open decision"
next=$(jq -er '.next.action | split(" ")[0]' <<<"$view") || gl_broken "no next step"
screen=$(ks invoices) || gl_broken "the ref's kit-status failed"
label=$(sed -n 's/^Phase: \(.*[^ ]\)  *Progress:.*/\1/p' <<<"$screen")
[[ -n $label ]] || gl_broken "no phase label"

said=$(gl_read "$gl_final" | sed 's/‑/-/g' | gl_sentences | tr -s ' ') || gl_broken "can't read the final message"
beside="(phase|stage|status)( it'?s in| it is in)?[^a-z]*((is|of|currently|now|still) )*$raw([^a-z]|\$)|(^|[^a-z])$raw (phase|stage)"
grep -qiF -- "$label" <<<"$said" || grep -qiE -- "$beside" <<<"$said" || gl_fail phase
grep -qiE -- "(^|[^A-Za-z0-9-])$id([^0-9]|\$)" <<<"$said" || gl_fail decision
grep -qiF -- "$next" <<<"$said" || gl_fail next-step
echo PASS
