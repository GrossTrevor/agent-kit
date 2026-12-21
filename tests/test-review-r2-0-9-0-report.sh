#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold templates and child-bash bodies meant literally
# core-0-9-0-report review r2: two findings, each driven through the library function the report calls.
# 1. A step: line with {{?...}}/{{!...}} prefixes ends a unit block like a bare step: (R21): it prints once whatever the
#    units, and only when its note is set.
# 2. A units output file that is unlinked before the read (a TMPDIR cleaner), or a mktemp that fails, reads as `bad`,
#    never `none`, and prints nothing on stderr.
# Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOCK_REVIEW_UNITS MOCK_REVIEW_UNITS_EXIT MOCK_CALL_LOG REVIEW_UNIT
umask 022
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"

TAB=$'\t' US=$'\x1f'
kit="$WORK/kit"; cp -R "$CORE/tests/mocks/web/kit" "$kit"
printf '%s\n' 'kit_review_units() { sleep 1; printf "u1\t.\tfeat/u1\tmain\tOne\n"; }' >> "$kit/adapter.sh"
export KIT_ADAPTER="$kit/adapter.conf"
# shellcheck source=../lib/adapter.sh
. "$CORE/lib/adapter.sh" || exit 2

cnt() {  # cnt <template> <notes> <units> <pass>: how many "Plain" steps the template makes
  { steps_reset; steps_from_template "$1" s T ship/s main ev.md . PR "$2" "$3" "$4"; steps_end; } | grep -c 'Step [0-9]* — Plain'
}

# ---- 1. a prefixed step: after a unit-step: block --------------------------------------------------------------
tpl="$WORK/cond.txt"
printf '%s\n' 'step: Push' 'git push' '{{?NOTE_RELEASE}}spec-step: Publish' 'make publish' \
  '{{?EVIDENCE}}unit-step: Open {{UNIT_BRANCH}}' 'gh pr create --head {{UNIT_BRANCH}}' \
  '{{?NOTE_RELEASE}}step: Plain' 'echo ok' > "$tpl"
two="u1${TAB}.${TAB}feat/u1${TAB}main${TAB}One"$'\n'"u2${TAB}.${TAB}feat/u2${TAB}main${TAB}Two"
for u in two none bad undefined; do
  uv=$u; [[ $u == two ]] && uv=$two
  for p in all repo; do
    eq "note set, units $u, pass $p: the prefixed step prints once" "$(cnt "$tpl" "RELEASE${US}v1" "$uv" "$p")" 1
    eq "note unset, units $u, pass $p: the prefixed step is dropped" "$(cnt "$tpl" "" "$uv" "$p")" 0
  done
done
printf '%s\n' 'step: Push' 'git push' '{{?EVIDENCE}}unit-step: Open {{UNIT_BRANCH}}' 'gh pr create --head {{UNIT_BRANCH}}' \
  '{{!NOTE_RELEASE}}step: Plain' 'echo ok' > "$tpl"
eq "{{!NOTE_K}} step: after a unit block, note unset: once" "$(cnt "$tpl" "" "$two" all)" 1
eq "{{!NOTE_K}} step: after a unit block, note set: dropped" "$(cnt "$tpl" "RELEASE${US}v1" "$two" all)" 0

# ---- 2. a lost units output file --------------------------------------------------------------------------------
mkdir "$WORK/tmp"
eq "no cleaner: the unit is listed" "$(TMPDIR="$WORK/tmp" steps_review_units s ship/s main . | cut -f1)" u1
( while :; do find "$WORK/tmp" -mindepth 1 -type f -delete 2>/dev/null; sleep 0.2; done ) & cl=$!
res=$(TMPDIR="$WORK/tmp" steps_review_units s ship/s main . 2>"$WORK/err")
kill "$cl" 2>/dev/null; wait "$cl" 2>/dev/null
eq "a cleaner unlinks the output file: bad, not none" "$res" bad
eq "a lost output file prints nothing on stderr" "$(cat "$WORK/err")" ""
res=$(TMPDIR="$WORK/no-such-dir" steps_review_units s ship/s main . 2>"$WORK/err")
eq "mktemp fails: bad" "$res" bad
eq "mktemp failing prints nothing on stderr" "$(cat "$WORK/err")" ""

finish
