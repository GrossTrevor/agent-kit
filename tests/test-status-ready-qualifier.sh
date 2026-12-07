#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# The evidence qualifier (core-0-7-0-status T10, tasks.md T9, C-38: R18; design §7). On a scratch repo for each mock
# (mocks/web, one repo; mocks/workspace, specs at a workspace root), eleven specs, each with its own evidence file
# (linked with `kit-status set <slug> link evidence`) and phase:
#   - qualified, in a phase that shows it: `READY — …` (verified), `READY – …` (handoff), `READY - …` (pr-open),
#     `READY -- …` (verified), `READY — …` (pr-open);
#   - qualified, in a phase that doesn't: review, in-progress, merged;
#   - plain `READY` (verified, pr-open), and `NOT READY — …` (verified), which isn't READY at all.
#   1. R18: `--line` adds ` · READY — <qualifier>` (every dash spelling shown as `—`, the qualifier without the dash
#      or the spaces around it) for the five qualified specs in verified, handoff or pr-open, and for none of the others.
#   2. R18: the screen's block for each of those five holds `READY — <qualifier>`; the other blocks hold no `READY`
#      (the NOT READY spec's next step quotes its evidence, so `NOT READY` is set aside before looking).
#   3. design §7: the view's `ready_qualifier` is the qualifier for those five, and null for the others.
#   4. R18: `--report` lists `<title>: verified, with a caveat: <qualifier>` under "Risks to dates" for those five
#      only (a handoff or pr-open spec is "verified, with a caveat" too, as R18 words it).
#   5. Control: the detail's Files line still shows the evidence's first line as written (it did before T10).
# Cases 1-4 fail until T10 lands; 5 passes before and after. Synthetic data only. SHOW=1 prints each command's output,
# KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-12-07T09:00:00Z
KS="$CORE/bin/kit-status"
M="" ROOT="" SPECS=""

setup() {  # setup <mock>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<mock>, and cd there
  M=$1
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  ROOT="$WORK/$1"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  cd "$ROOT" || exit 2
}

# slug | title | phase | how the phase is set (set or mark) | evidence first line | qualifier the line must show, or -
SPECS_TABLE=(
  'em-verified|Alpha widget|verified|set|READY — upload retries untested|upload retries untested'
  'en-handoff|Bravo widget|handoff|set|READY – slow on large exports|slow on large exports'
  'hy-pr|Charlie widget|pr-open|mark|READY - footer checked by hand|footer checked by hand'
  'dd-verified|Delta widget|verified|set|READY -- rehearsed only on a laptop|rehearsed only on a laptop'
  'em-pr|Echo widget|pr-open|mark|READY — two browsers skipped|two browsers skipped'
  'q-review|Foxtrot widget|review|set|READY — hidden while in review|-'
  'q-progress|Golf widget|in-progress|set|READY — hidden while in progress|-'
  'q-merged|Hotel widget|merged|mark|READY — hidden once merged|-'
  'plain-verified|India widget|verified|set|READY|-'
  'plain-pr|Juliet widget|pr-open|mark|READY|-'
  'not-ready|Kilo widget|verified|set|NOT READY — two tests fail|-'
)

make_specs() {
  local row slug title phase how ev q
  for row in "${SPECS_TABLE[@]}"; do
    IFS='|' read -r slug title phase how ev q <<<"$row"
    mkdir -p "$SPECS/$slug" .agent/evidence
    printf '# %s\n\nSynthetic.\n' "$title" > "$SPECS/$slug/requirements.md"
    printf '%s\n\nSynthetic evidence.\n' "$ev" > ".agent/evidence/$slug.md"
    run "$KS" init "$slug" --title "$title"; code "$M: init $slug" 0
    run "$KS" set "$slug" link evidence ".agent/evidence/$slug.md"; code "$M: link $slug's evidence" 0
    if [[ $how == set ]]; then run "$KS" set "$slug" phase "$phase"
    else run "$KS" mark "$slug" "$phase"; fi
    code "$M: $slug to $phase" 0
  done
}

block_of() {  # block_of <slug> <screen>: the spec's block, from its header line to the next blank line
  awk -v s="$1" 'index($0, s "  ") == 1 { on = 1 } on && $0 == "" { exit } on { print }' <<<"$2"
}
section_of() {  # section_of <heading> <report>: the bullets under **<heading>**
  awk -v h="**$1**" '$0 == h { on = 1; next } on && $0 == "" { exit } on { print }' <<<"$2"
}
no_ready() {  # no_ready <text>: succeeds when <text> holds no READY once every NOT READY is set aside
  local t=${1//NOT READY/NOT-RDY}
  [[ $t != *READY* ]]
}

cases() {  # cases <mock>
  local row slug title phase how ev q screen blk report risks n want
  setup "$1"
  make_specs

  run "$KS"; code "$M: the screen prints" 0; screen=$out
  run "$KS" --report --no-record; code "$M: the report prints" 0; report=$out
  risks=$(section_of 'Risks to dates' "$report")

  n=0
  for row in "${SPECS_TABLE[@]}"; do
    IFS='|' read -r slug title phase how ev q <<<"$row"

    # 1: --line.
    run "$KS" "$slug" --line; code "$M: $slug's line prints" 0
    if [[ $q != - ]]; then
      if grep -qF -- " · READY — $q" <<<"$out" && grep -qE -- " · READY — $q( · |$)" <<<"$out"; then ok
      else bad "$M: R18: $slug ($phase, \"$ev\"): the line adds ' · READY — $q'"; fi
      hasnt "$M: R18: $slug: the line shows the qualifier without its dash" "READY — [-—–]"
    else
      if no_ready "$out"; then ok; else bad "$M: R18: $slug ($phase, \"$ev\"): the line adds no READY qualifier"; fi
    fi

    # 2: the screen's block.
    blk=$(block_of "$slug" "$screen")
    if [[ -n "$blk" ]]; then ok; else out=$screen; bad "$M: $slug has a block on the screen"; fi
    if [[ $q != - ]]; then
      if [[ $blk == *"READY — $q"* ]]; then ok
      else out=$blk; bad "$M: R18: $slug ($phase, \"$ev\"): its screen block shows 'READY — $q'"; fi
    else
      if no_ready "$blk"; then ok; else out=$blk; bad "$M: R18: $slug ($phase, \"$ev\"): its screen block shows no READY qualifier"; fi
    fi

    # 3: the view's ready_qualifier (design §7).
    run "$KS" "$slug" --json; code "$M: $slug's view prints" 0
    if [[ $q != - ]]; then want=$(jq -cn --arg q "$q" '$q'); else want=null; fi
    eq "$M: design §7: $slug's ready_qualifier" "$(jq -c '.ready_qualifier' <<<"$out" 2>/dev/null || echo '(no json)')" "$want"

    # 4: the report's risks.
    if [[ $q != - ]]; then
      n=$((n + 1))
      if grep -qxF -- "- $title: verified, with a caveat: $q" <<<"$risks"; then ok
      else out=$report; bad "$M: R18: the report's risks say '$title: verified, with a caveat: $q'"; fi
    else
      if grep -qF -- "$title: verified, with a caveat" <<<"$report"; then out=$report; bad "$M: R18: the report names no caveat for $slug ($phase, \"$ev\")"
      else ok; fi
    fi

    # 5: control: the detail's Files line shows the evidence's first line, as it did before.
    run "$KS" "$slug"; code "$M: $slug's detail prints" 0
    has "$M: control: $slug's detail still shows its evidence's first line" "^  evidence: \.agent/evidence/$slug\.md: "
    if grep -qF -- "  evidence: .agent/evidence/$slug.md: $ev" <<<"$out"; then ok
    else bad "$M: control: $slug's detail quotes the evidence's first line as written"; fi
  done
  out=$risks
  eq "$M: R18: the report has one caveat per qualified spec in verified, handoff or pr-open" \
    "$(grep -c -- ': verified, with a caveat: ' <<<"$risks")" "$n"
}
cases web
cases workspace

finish
