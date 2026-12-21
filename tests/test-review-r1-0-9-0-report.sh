#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold templates and child-bash bodies meant literally
# core-0-9-0-report review r1: six findings, each driven through the library function the report calls.
# 1. A conditional prefix ({{?NOTE_K}}, {{!NOTE_K}}, {{?EVIDENCE}}) on a spec-step: or unit-step: line still makes it a
#    header; a conditional step: behaves as before.
# 2. A defined kit_review_units that exits 127 reads as `bad`, not `undefined`; exit 3 and an undefined function still
#    read as `undefined`.
# 3. hw_action_records leaves out scripts newer than the run's finished_at; with no finished_at the start bound alone.
# 4. A kit function that ignores TERM is killed within about 12 s (timeout -k 2 10).
# 5. A C1 control (U+009B, U+0085) in a unit field reads as `bad`.
# 6. A filled-in note or unit value that makes a bare ~~~, # or > line on a note: line is wrapped in parentheses.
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
printf '%s\n' 'kit_review_units() {' '  case ${R1_MODE:-} in' '    missing) no-such-command-for-r1 ;;' \
  '    one) return 1 ;;' '    three) return 3 ;;' '    stubborn) trap "" TERM; sleep 16; return 0 ;;' \
  '    *) cat "${R1_FILE:-/dev/null}" ;;' '  esac' '}' >> "$kit/adapter.sh"
export KIT_ADAPTER="$kit/adapter.conf"
# shellcheck source=../lib/adapter.sh
. "$CORE/lib/adapter.sh" || exit 2

gen() {  # gen <template file> <evidence or -> <notes> <units>: the steps the template makes
  { steps_reset; steps_from_template "$1" s T ship/s main "$2" . PR "$3" "$4" all; steps_end; }
}

# ---- 1. conditional spec-step: / unit-step: headers -------------------------------------------------------------
tpl="$WORK/cond.txt"
printf '%s\n' 'step: Push' 'git push' '{{?NOTE_RELEASE}}spec-step: Publish' 'make publish' \
  '{{?EVIDENCE}}unit-step: Open {{UNIT_BRANCH}}' 'gh pr create --head {{UNIT_BRANCH}}' \
  '{{?NOTE_RELEASE}}step: Plain' 'echo ok' > "$tpl"
units="u1${TAB}.${TAB}feat/u1${TAB}main${TAB}One"$'\n'"u2${TAB}.${TAB}feat/u2${TAB}main${TAB}Two"
out=$(gen "$tpl" ev.md "RELEASE${US}v1" "$units")
hasnt "conditional headers: no header printed as a command line" '^(spec-step|unit-step):'
eq "conditional unit-step: repeats per unit" "$(grep -c 'Open feat/u' <<<"$out")" 2
has "conditional spec-step: is a step" 'Publish'
has "conditional step: still a step" 'Plain'
out=$(gen "$tpl" - "RELEASE${US}v1" "$units")
eq "{{?EVIDENCE}} unit-step: dropped without evidence" "$(grep -c 'Open feat/u' <<<"$out")" 0
hasnt "{{?EVIDENCE}} unit-step: without evidence leaves no header line" '^(spec-step|unit-step):'
out=$(gen "$tpl" ev.md "" "$units")
hasnt "unset note: spec-step: not printed" 'Publish'
printf '%s\n' 'step: Push' 'git push' '{{!NOTE_RELEASE}}unit-step: Open {{UNIT_BRANCH}}' 'gh pr create --head {{UNIT_BRANCH}}' > "$tpl"
out=$(gen "$tpl" - "" "$units")
eq "{{!NOTE_K}} unit-step: repeats per unit when the note is unset" "$(grep -c 'Open feat/u' <<<"$out")" 2

# ---- 2. exit 127 and exit 3 -------------------------------------------------------------------------------------
eq "exit 127 of the function itself is bad" "$(R1_MODE=missing steps_review_units s ship/s main .)" bad
eq "exit 1 is bad" "$(R1_MODE=one steps_review_units s ship/s main .)" bad
eq "exit 3 is undefined" "$(R1_MODE=three steps_review_units s ship/s main .)" undefined

# ---- 4. a function that ignores TERM ----------------------------------------------------------------------------
t0=$SECONDS
out=$(R1_MODE=stubborn steps_review_units s ship/s main .)
el=$((SECONDS - t0))
eq "a function ignoring TERM is bad" "$out" bad
if (( el <= 13 )); then ok; else out="took $el s"; bad "a function ignoring TERM ends within about 12 s"; fi

# ---- 5. C1 controls in unit fields ------------------------------------------------------------------------------
csi=$'\xc2\x9b' nel=$'\xc2\x85'
for ch in "$csi" "$nel"; do
  printf '%s\n' "u1${TAB}.${TAB}feat/u1${TAB}main${TAB}a${ch}b" > "$WORK/units"
  eq "a C1 control in a unit title is bad" "$(R1_FILE="$WORK/units" steps_review_units s ship/s main .)" bad
done
printf '%s\n' "u1${TAB}.${TAB}feat/u1${TAB}main${TAB}caf"$'\xc3\xa9' > "$WORK/units"
eq "a title with an accented letter is still a unit" "$(R1_FILE="$WORK/units" steps_review_units s ship/s main . | cut -f1)" u1

# ---- 6. bare ~~~, # and > lines from notes and unit values ------------------------------------------------------------
tpl="$WORK/note.txt"
printf '%s\n' 'step: Open {{NOTE_STACK}}' 'note: {{NOTE_STACK}}' 'gh pr view' 'step: Then check' 'gh pr checks' > "$tpl"
for v in '~~~' '## Evidence' '> quoted'; do
  out=$(gen "$tpl" - "STACK${US}${v}" undefined)
  if grep -qxF -- "$v" <<<"$out"; then out="$v is a bare line"$'\n'"$out"; bad "note '$v' makes no bare line"; else ok; fi
  has "note '$v' is wrapped in parentheses" "^\\($v\\)\$|^\\( $v\\)\$"
done
printf '%s\n' 'unit-step: Open {{UNIT}}' 'note: {{UNIT_TITLE}}' 'gh pr view {{UNIT_BRANCH}}' > "$tpl"
for v in '~~~' '# Head' '> quoted'; do
  uu="u1${TAB}.${TAB}feat/u1${TAB}main${TAB}${v}"
  out=$(gen "$tpl" - "" "$uu")
  if grep -qxF -- "$v" <<<"$out"; then out="$v is a bare line"$'\n'"$out"; bad "unit title '$v' makes no bare line"; else ok; fi
  has "unit title '$v' is wrapped in parentheses" "^\\($v\\)\$|^\\( $v\\)\$"
done
out=$(gen "$tpl" - "" "u1${TAB}.${TAB}feat/u1${TAB}main${TAB}~~~ \$(x)")
has "a hostile command-line value is still printf %q'd" 'gh pr view feat/u1'

# ---- 3. scripts written after the run ended ---------------------------------------------------------------------
actions() {  # actions <finished_at json value>: the records hw_action_records lists, in a scratch repo
  (
    . "$CORE/lib/common.sh"; . "$CORE/lib/hawthorne/policy.sh"; . "$CORE/lib/hawthorne/run.sh"
    . "$CORE/lib/hawthorne/overlay.sh"; . "$CORE/lib/hawthorne/session.sh"; . "$CORE/lib/hawthorne/report.sh"
    MAIN=$WORK/repo$2; rm -rf "$MAIN"; new_git "$MAIN"
    HW_DIR=$MAIN/.agent/hawthorne; mkdir -p "$HW_DIR"; RUN_JSON=$HW_DIR/run-x.json; RUN=x
    jq -n --argjson fin "$1" '{schema: 1, base: "main", specs: [{slug: "s", ship: "ship/s"}], tasks: [],
      log: [{at: "2026-12-20T00:00:00Z", text: "started"}], finished_at: $fin}' > "$RUN_JSON"
    AD=$MAIN/$(ka_get ACTIONS_DIR); mkdir -p "$AD"
    printf '#!/usr/bin/env bash\n' > "$AD/before.sh"; touch -d @1797552000 "$AD/before.sh"
    printf '#!/usr/bin/env bash\n' > "$AD/during.sh"; touch -d @1797730000 "$AD/during.sh"
    printf '#!/usr/bin/env bash\n' > "$AD/after.sh"; touch -d @1797814800 "$AD/after.sh"
    hw_action_records | cut -f2 | sed 's|.*/||' | sort | paste -sd' '
  )
}
eq "a finished run lists only what changed during it" "$(actions '"2026-12-20T08:00:00Z"' a)" "during.sh"
eq "a live run (no finished_at) keeps the start bound only" "$(actions null b)" "after.sh during.sh"
eq "a malformed finished_at keeps the start bound only" "$(actions '"not a date"' c)" "after.sh during.sh"

finish
