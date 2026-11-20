#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# capability-slots T8 (R4, R30, R32-R35; core-workflow D-13: A): the pipeline templates take their e2e wording from
# the slot at run time. agents/planner.md, agents/test-writer.md, agents/verifier.md and skills/onboard/SKILL.md
# render with `kit-info render` under both mock kits (exit 0, no {{ left); each reads `kit-info slots e2e`; the planner
# puts "e2e: no framework chosen" under `## Needs attention` (R33); the test-writer writes e2e only in the slot's
# framework (R34); the verifier's evidence states the slot (R35); the onboard skill runs `kit-info slots` for every
# required slot (R4), suggests, briefs and files with `kit-status decision add repo`, and pins the kit default only
# when the suggestion agrees (R30, D-13: A). No framework is named in agents/, skills/ or rules/ except on a line that
# uses {{E2E_FRAMEWORK}} (R32), and the onboard skill names the kit's default only when the adapter sets one.
# Phrases are read from flattened text, because prose wraps mid-phrase. Synthetic data only. Needs no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset KIT_ADAPTER WORKSPACE_MODE E2E_FRAMEWORK E2E_FRAMEWORK_DIRS VERIFY_CMD AGENT_TEST_WRITER SKILL_ONBOARD \
  AGENT_PLANNER ENABLE_MARKER

TPL=(agents/planner.md agents/test-writer.md agents/verifier.md skills/onboard/SKILL.md)
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
FW='playwright|hurl|bats|maestro'
mkdir -p "$WORK/scratch" "$WORK/out"
cd "$WORK/scratch" || exit 2

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
short() { local o=$out; out="${o:0:300}..."; bad "$1"; out=$o; }   # bad, showing only the start of a flattened text
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else short "$1 (wanted the text '$2')"; fi; }
hasE() { if grep -qiE -- "$2" <<<"$out"; then ok; else short "$1 (wanted /$2/, any case)"; fi; }
slug() { local s=${1%.md}; s=${s%/SKILL}; printf '%s' "${s##*/}"; }   # agents/planner.md -> planner, skills/onboard/SKILL.md -> onboard

missing=()
for t in "${TPL[@]}"; do [[ -f "$CORE/$t" ]] || missing+=("$t"); done
if (( ${#missing[@]} )); then out="missing: ${missing[*]}"; bad "the four templates exist"; finish; exit 1; fi

# ---- Kits built in $WORK: a copy of the web mock's kit/ with no e2e lines, then what each case adds ---------------------
# stripped_kit <name> [<line>...]: the web mock's kit/ under $WORK/<name>/kit, its E2E_FRAMEWORK and E2E_FRAMEWORK_DIRS
# lines removed and <line>s appended; prints the adapter's path
stripped_kit() {
  local name=$1 f; shift
  mkdir -p "$WORK/$name" || exit 2
  cp -R "$CORE/tests/mocks/web/kit" "$WORK/$name/kit" || exit 2
  f="$WORK/$name/kit/adapter.conf"
  grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$f" || exit 2
  if (( $# )); then printf '%s\n' "$@" >> "$f"; fi
  printf '%s\n' "$f"
}
BARE=$(stripped_kit bare) || exit 2
PW=$(stripped_kit pw 'E2E_FRAMEWORK=playwright') || exit 2

# What this test reads from the adapters, so a changed mock fails here, by name, and not as a phrase further down.
pin() {  # pin <label> <adapter> <key> <value>
  run env KIT_ADAPTER="$2" kit-info get "$3"
  eq "$1: $3 (what this test pins)" "$(paste -sd'|' <<<"$out")" "$4"
}
pin web "$WEB" VERIFY_CMD mock-verify;              pin ws "$WS" VERIFY_CMD ws-verify
pin web "$WEB" AGENT_TEST_WRITER mw-test-writer
pin web "$WEB" ENABLE_MARKER .kit/mock.conf
pin ws "$WS" E2E_FRAMEWORK bats
pin bare "$BARE" E2E_FRAMEWORK '';                  pin pw "$PW" E2E_FRAMEWORK playwright

# ---- Every template renders under both mocks as committed, and under the two $WORK kits ----------------------------
declare -A R=()
for a in web:"$WEB" ws:"$WS" bare:"$BARE" pw:"$PW"; do
  n=${a%%:*} f=${a#*:}
  for t in "${TPL[@]}"; do
    s=$(slug "$t")
    run env KIT_ADAPTER="$f" kit-info render "$CORE/$t"
    code "$n: kit-info render $t exits 0" 0
    if [[ -n "$out" ]]; then ok; else bad "$n: the $s render isn't empty"; fi
    hasnt "$n: no {{ is left in the $s render" '\{\{'
    R[$n,$s]="$WORK/out/$n-$s.md"
    printf '%s\n' "$out" > "${R[$n,$s]}"
  done
done

# ---- Each reads the slot at run time (R32) -------------------------------------------------------------------------
for n in web ws; do
  for t in "${TPL[@]}"; do
    s=$(slug "$t")
    out=$(flat < "${R[$n,$s]}")
    hasF "$n: the $s render runs \`kit-info slots e2e\` (R32)" '`kit-info slots e2e`'
  done
done

# ---- Planner (R33, design §7) --------------------------------------------------------------------------------------
out=$(flat < "${R[web,planner]}")
hasF "web: planner says 'e2e: no framework chosen' (R33)" 'e2e: no framework chosen'
hasF "web: planner names plan.md's ## Needs attention heading (R33)" '## Needs attention'
hasE "web: planner puts it first under ## Needs attention (R33)" 'e2e: no framework chosen.{0,10} first under .{0,20}## Needs attention'
hasE "web: planner keeps it out of ## Open questions (R33)" 'not under .?## Open questions'
hasE "web: planner never picks a framework itself (R33)" "(don't|do not|never) pick a framework yourself"
hasE "web: planner plans no e2e tasks when the slot is declined, quoting the reason (§7)" '`none`: no e2e tasks.{0,5} quote its reason'
hasF "web: planner's e2e task is the kit's test-writer, verified with the kit's e2e mode (§7)" \
  'mw-test-writer task for an e2e test in that framework, verified with `mock-verify e2e`'

# ---- Test-writer (R34) ---------------------------------------------------------------------------------------------
out=$(flat < "${R[web,test-writer]}")
hasE "web: test-writer writes e2e only in the framework the slot reports (R34)" \
  'e2e tests only in the framework `kit-info slots e2e` reports'
hasF "web: test-writer writes them as the slot's tests: line says (R34)" '`tests:` line'
hasE "web: test-writer writes none for none or no framework chosen, and says so (R34)" \
  "reports \`none\` or no framework chosen, write none.{0,40}final message"

# ---- Verifier (R35) ------------------------------------------------------------------------------------------------
out=$(flat < "${R[web,verifier]}")
hasF "web: verifier runs the kit's e2e mode unless the slot says none (§7)" \
  '`mock-verify e2e` when the change touches user journeys, API routes or the database, unless `kit-info slots e2e` says `none`'
hasF "web: verifier's evidence states the framework and its result (R35)" 'the framework and its result'
hasF "web: verifier's evidence states none and its reason (R35)" '`none` and its reason'
hasE "web: verifier puts 'e2e: no framework chosen' under Needs attention (R35)" \
  'e2e: no framework chosen.{0,5} under .{0,10}needs attention'

# ---- Onboard (R4, R30, D-13: A) ------------------------------------------------------------------------------------
out=$(flat < "${R[web,onboard]}")
hasF "web: onboard runs \`kit-info slots\` for every slot (R4, §7 generic half)" '`kit-info slots`'
hasE "web: onboard files a brief for each required slot that's unfilled (R4)" 'required slot'
hasF "web: onboard runs \`kit-info slots suggest e2e\` (R30)" 'kit-info slots suggest e2e'
hasF "web: onboard runs \`kit-info slots brief e2e\` (R30)" 'kit-info slots brief e2e'
hasF "web: onboard files with \`kit-status decision add repo\` (R30)" 'kit-status decision add repo'
hasF "web: onboard writes E2E_FRAMEWORK=<framework> into the repo's config (R30)" 'E2E_FRAMEWORK=<'
hasE "web: onboard pins it only when the kit default fills the slot and the suggestion agrees (R30, D-13: A)" \
  "default.{0,40}suggestion.{0,20}agrees"

# ---- The kit's default, only from {{E2E_FRAMEWORK}} (R32) ----------------------------------------------------------
out=$(grep -F 'default e2e framework is' "${R[pw,onboard]}")
eq "pw: onboard renders the kit-default line, naming playwright" \
  "$(grep -cE "This kit's default e2e framework is playwright\b" <<<"$out")" 1
out=$(grep -F 'default e2e framework is' "${R[bare,onboard]}")
eq "bare: onboard renders no kit-default line without E2E_FRAMEWORK" "$out" ""
out=$(grep -F 'default e2e framework is' "${R[ws,onboard]}")
eq "ws (as committed): onboard's kit-default line names bats" \
  "$(grep -cE "This kit's default e2e framework is bats\b" <<<"$out")" 1
# With no kit default, no framework word reaches any rendered template.
for t in "${TPL[@]}"; do
  s=$(slug "$t")
  out=$(grep -niwE -- "$FW" "${R[bare,$s]}")
  eq "bare: the $s render names no framework when the kit sets no default (R32)" "$out" ""
done
# Rendering with a default changes only the {{?E2E_FRAMEWORK}} lines: everything else is the bare render, byte for byte
# (once the kit's own directory, which @KIT@ paths name, reads the same).
for t in "${TPL[@]}"; do
  s=$(slug "$t")
  sed "s|$WORK/pw/|$WORK/bare/|g" "${R[pw,$s]}" > "$WORK/out/pw-$s.norm" || exit 2
  out=$(diff "${R[bare,$s]}" "$WORK/out/pw-$s.norm" | grep -E '^[<>]' | grep -viE "default.{0,20}playwright")
  eq "pw: the $s render differs from bare only on lines naming the kit's default" "$out" ""
done

# ---- Sources: no framework name outside a {{E2E_FRAMEWORK}} line (R32) ---------------------------------------------
# fw_outside <dir>: lines under <dir>'s agents/ skills/ rules/ that name a framework and don't use {{E2E_FRAMEWORK}}
fw_outside() {
  local hits
  hits=$(cd "$1" && grep -rwiE -- "$FW" agents/ skills/ rules/)
  grep -vF '{{E2E_FRAMEWORK}}' <<<"$hits"
}
# The check itself must catch a planted name, or it proves nothing.
mkdir -p "$WORK/plant/agents" "$WORK/plant/skills/x" "$WORK/plant/rules" || exit 2
printf '%s\n' 'Write the e2e tests in Hurl.' > "$WORK/plant/agents/a.md"
printf '%s\n' '{{?E2E_FRAMEWORK}}The default is {{E2E_FRAMEWORK}}, as with maestro.' 'combats and playwrights' \
  > "$WORK/plant/skills/x/SKILL.md"
printf '%s\n' 'Prefer BATS here.' > "$WORK/plant/rules/r.md"
out=$(fw_outside "$WORK/plant")
eq "the framework-name check flags exactly the planted lines" "$out" \
  "$(printf '%s\n' 'agents/a.md:Write the e2e tests in Hurl.' 'rules/r.md:Prefer BATS here.')"
out=$(fw_outside "$CORE")
eq "agents/ skills/ rules/: every line naming a framework uses {{E2E_FRAMEWORK}} (R32)" "$out" ""

finish
