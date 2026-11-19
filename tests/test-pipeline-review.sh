#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal backticks and {{KEY}}s
# core-pipeline review findings 1-7 (.agent/review/ship/core-workflow-s3a-core-pipeline.md), one case each, on the
# rendered templates under the web mock, the workspace mock and a web+E2E_FRAMEWORK copy:
#   1 WORKFLOW-RULES applies in every repo (D-2 A); only the Definition of done is limited to the enable marker
#   2 the reviewer's change-report sentence has no stray continuation when RISK_REPORT_CMD is unset
#   3 onboard keeps an e2e slot the repo already filled or declined, and files nothing
#   4 the full-mode item names its scanners, and a client-exposed line follows CLIENT_EXPOSED_PREFIXES
#   5 ship says what {branch} is
#   6 ship's cleanup step comes before the optional after-deploy step, and "Fill in" names the action script's path
#   7 WORKFLOW-RULES keeps "with a Codex second opinion"
# Synthetic data only. Needs no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset KIT_ADAPTER WORKSPACE_MODE E2E_FRAMEWORK CLIENT_EXPOSED_PREFIXES RISK_REPORT_CMD REVIEW_UNIT VERIFY_CMD

WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
mkdir -p "$WORK/scratch" "$WORK/webe2e"
cd "$WORK/scratch" || exit 2
cp -R "$CORE/tests/mocks/web/kit" "$WORK/webe2e/kit" || exit 2
printf '%s\n' 'E2E_FRAMEWORK=playwright' >> "$WORK/webe2e/kit/adapter.conf"
E2E="$WORK/webe2e/kit/adapter.conf"

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
hasfx() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
# render <adapter> <template path under core>: sets out
render() { run env KIT_ADAPTER="$1" "$CORE/bin/kit-info" render "$CORE/$2"; code "render $2 under $(basename "$(dirname "$(dirname "$1")")")" 0; }
# section <heading prefix>: from that heading to the next heading of the same level, exclusive, from $out
section() {
  awk -v h="$1" '
    found && index($0, lvl " ") == 1 { exit }
    !found && index($0, h) == 1 { found = 1; lvl = substr(h, 1, index(h, " ") - 1) }
    found { print }' <<<"$out"
}

for AD in "$WEB" "$WS" "$E2E"; do
  N=$(basename "$(dirname "$(dirname "$AD")")")

  # ---- 1: rules scope ----
  render "$AD" rules/WORKFLOW-RULES.md
  head=$(awk 'index($0, "## ") == 1 { exit } { print }' <<<"$out" | flat)
  dod=$(section '## Definition of done' | sed -n 2p)
  marker=$(KIT_ADAPTER="$AD" "$CORE/bin/kit-info" get ENABLE_MARKER)
  if grep -qiF 'in a repo that has' <<<"$head"; then
    out="$head"; bad "1 [$N] the header limits the whole file to repos with the marker"
  elif grep -qF 'every coding agent in every repo' <<<"$head"; then ok
  else out="$head"; bad "1 [$N] the header says it applies in every repo"; fi
  out="$head"
  hasfx "1 [$N] the header ties the marker limit to the Definition of done" "only the Definition of done below is limited to a repo with $marker"
  out="$dod"; hasfx "1 [$N] Definition of done keeps the marker qualifier" "In a repo with $marker"

  # ---- 4, 7: the full item and the Codex line, still from the rules render ----
  render "$AD" rules/WORKFLOW-RULES.md
  full=$(section '## Definition of done' | grep -F -- "$(KIT_ADAPTER="$AD" "$CORE/bin/kit-info" get VERIFY_FULL_MODE)\`:" | flat)
  out="$full"
  has "4 [$N] the full item names secrets" 'secrets'
  has "4 [$N] the full item names committed env files" 'committed env files'
  pre=$(KIT_ADAPTER="$AD" "$CORE/bin/kit-info" get CLIENT_EXPOSED_PREFIXES)
  render "$AD" rules/WORKFLOW-RULES.md
  dod=$(section '## Definition of done' | flat)
  if [[ -n "$pre" ]]; then
    out="$dod"
    hasfx "4 [$N] Definition of done has a client-exposed line naming the prefixes" "client-exposed prefix ($pre)"
  else
    out="$dod"; hasnt "4 [$N] no prefixes, so no client-exposed prefix line" 'client-exposed prefix'
  fi
  render "$AD" rules/WORKFLOW-RULES.md; out=$(flat <<<"$out")
  has "7 [$N] the review step keeps the Codex second opinion" 'review with a Codex second opinion'

  # ---- 2: reviewer ----
  render "$AD" agents/reviewer.md
  step=$(sed -n '/^2\. Risk paths/,/^3\./p' <<<"$out")
  rc=$(KIT_ADAPTER="$AD" "$CORE/bin/kit-info" get RISK_REPORT_CMD)
  out="$step"
  if [[ -n "$rc" ]]; then has "2 [$N] with a change report, the sentence is whole" 'Every "Needs attention" item \(risk$'
  else hasnt "2 [$N] without a change report, no stray continuation line" '^   paths, dependency changes, deleted tests\) must be explained'; fi

  # ---- 3: onboard ----
  render "$AD" skills/onboard/SKILL.md
  step=$(section '## 5. Choose the e2e framework' | flat)
  out="$step"
  has "3 [$N] a slot the repo's own config already filled or declined is kept" "already (filled|chose|chosen|declined)"
  has "3 [$N] and nothing is filed for it" 'file nothing'
  has "3 [$N] the brief is still filed otherwise" 'kit-status decision add repo --file'

  # ---- 5, 6: ship ----
  render "$AD" skills/ship/SKILL.md
  bp=$(KIT_ADAPTER="$AD" "$CORE/bin/kit-info" get BRANCH_PREFIX)
  flatship=$(flat <<<"$out")
  out="$flatship"
  has "5 [$N] ship says what {branch} is" "\`\{branch\}\` is \`${bp}<slug>\`"
  render "$AD" skills/ship/SKILL.md
  clean=$(grep -nE '^\*\*Step [0-9]+ .*(clean|worktree)' <<<"$out" | head -n 1 | cut -d: -f1)
  dep=$(grep -nE '^\*\*Step [0-9]+ .*after each deploy' <<<"$out" | head -n 1 | cut -d: -f1)
  if [[ -n "$clean" && -n "$dep" ]] && (( clean < dep )); then ok
  else out="cleanup at line '${clean:-none}', after-deploy at line '${dep:-none}'"; bad "6 [$N] the cleanup step comes before the after-deploy step"; fi
  render "$AD" skills/ship/SKILL.md
  out=$(flat <<<"$out")
  has "6 [$N] 'Fill in' names the action script's path" "Fill in [^.]*action script's path"
done

finish
