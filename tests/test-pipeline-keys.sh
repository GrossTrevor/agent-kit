#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal backticks
# core-pipeline T1 (R27, R28; core-workflow D-4, D-5): the five pipeline keys TEST_STACK_HINTS, WORKTREE_DEPS_NOTE,
# REVIEW_CHECKS, ONBOARD_STEPS_FILE and TOOLS_CHECK_CMD, and SKILL_STATUS's new default, kit-status. Each key is in
# KA_KEYS with its kind and a description, as one block right after EVIDENCE_DOCUMENTED. With no adapter, three are
# empty, REVIEW_CHECKS is design.md's seven items in order (none with a comma) and SKILL_STATUS is kit-status.
# TOOLS_CHECK_CMD's default isn't pinned here: core-install changes it later, and tests/test-kit-info.sh already
# compares every default with the fixture. The web mock's values read back; the workspace mock keeps the defaults;
# health names none of the five as an unknown key (R28); ADAPTER.md has the rows. Synthetic data only. Needs no git
# history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key or a slot.
unset TEST_STACK_HINTS WORKTREE_DEPS_NOTE REVIEW_CHECKS ONBOARD_STEPS_FILE TOOLS_CHECK_CMD SKILL_STATUS \
  E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_NONE_REASON

KEYS=(TEST_STACK_HINTS WORKTREE_DEPS_NOTE REVIEW_CHECKS ONBOARD_STEPS_FILE TOOLS_CHECK_CMD)
EMPTY=(TEST_STACK_HINTS WORKTREE_DEPS_NOTE ONBOARD_STEPS_FILE)
declare -A KIND=([TEST_STACK_HINTS]=s [WORKTREE_DEPS_NOTE]=s [REVIEW_CHECKS]=a [ONBOARD_STEPS_FILE]=s [TOOLS_CHECK_CMD]=s)
# design.md, "Adapter keys": the core's REVIEW_CHECKS, in this order.
SEVEN=(
  "authorization gaps (client and server side)"
  "data loss in migrations"
  "injection"
  "secrets in output or logs"
  "cross-package breakage"
  "races"
  "tests that assert implementation details"
)
seven=$(printf '%s\n' "${SEVEN[@]}")
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
NONE="$WORK/none/adapter.conf"
mkdir -p "$WORK/scratch"
cd "$WORK/scratch" || exit 2

# A child bash with lib/adapter.sh sourced against <adapter>; it runs <body> with the remaining arguments.
adapter_bash() {  # adapter_bash <adapter> <body> [args...]
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail; . "$CORE_LIB" || exit 9; '"$body" _ "$@"
}
export CORE_LIB="$CORE/lib/adapter.sh"

# ---- KA_KEYS: each key, its kind and a description; the three empty defaults --------------------------------------
for k in "${KEYS[@]}"; do
  run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
    printf "kind=%s\ndefault=[%s]\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}"; [[ -n "${KA_DOC[$1]//[[:space:]]/}" ]] && echo doc=yes' "$k"
  code "$k is a key in KA_KEYS" 0
  has "$k is kind ${KIND[$k]}" "^kind=${KIND[$k]}\$"
  has "$k has a description" '^doc=yes$'
done
for k in "${EMPTY[@]}"; do
  run adapter_bash "$NONE" 'printf "default=[%s]\n" "${KA_DEFAULT[$1]-<no key>}"' "$k"
  has "$k's default in KA_KEYS is empty" '^default=\[\]$'
done

# One block right after EVIDENCE_DOCUMENTED, in this order (the fixtures' order, so the locked kit-info test holds).
run adapter_bash "$NONE" 'printf "%s\n" "${KA_ORDER[@]}"'
order=$out
out=$(awk 'f && n < 5 { print; n++ } /^EVIDENCE_DOCUMENTED$/ { f = 1 }' <<<"$order")
eq "the five follow EVIDENCE_DOCUMENTED as one block, in order" "$out" "$(printf '%s\n' "${KEYS[@]}")"
for k in "${KEYS[@]}"; do
  out=$(grep -cx -- "$k" <<<"$order")
  eq "$k is registered once" "$out" "1"
done

# ---- No adapter: the defaults, through kit-info ------------------------------------------------------------------
export KIT_ADAPTER="$NONE"
json=$(kit-info --json 2>&1); jrc=$?
out=$json; rc=$jrc; code "kit-info --json works with no adapter" 0
run kit-info; table=$out
for k in "${EMPTY[@]}"; do
  run kit-info get "$k"; code "kit-info get $k with no adapter" 0
  eq "$k is empty with no adapter" "$out" ""
  out=$(jq -r --arg k "$k" '.keys[$k] | type' <<<"$json" 2>&1)
  eq "kit-info --json shows $k as one value (kind s)" "$out" "string"
  out=$table; has "kit-info's table marks $k as default and empty" "^$k +default *\$"
done

run kit-info get REVIEW_CHECKS; code "kit-info get REVIEW_CHECKS with no adapter" 0
eq "REVIEW_CHECKS with no adapter is design.md's seven items, in order" "$out" "$seven"
hasnt "no default REVIEW_CHECKS item holds a comma (a list renders joined by ', ')" ','
out=$(jq -r '.keys.REVIEW_CHECKS | if type == "array" then (length | tostring) + ":" + join("\n") else "not a list: " + tostring end' <<<"$json" 2>&1)
eq "kit-info --json shows REVIEW_CHECKS as a list of the seven" "$out" "7:$seven"
out=$table; has "kit-info's table marks REVIEW_CHECKS as default" '^REVIEW_CHECKS +default +authorization gaps'

run kit-info get TOOLS_CHECK_CMD; code "kit-info get TOOLS_CHECK_CMD with no adapter" 0
tools_default=$out
out=$(jq -r '.keys.TOOLS_CHECK_CMD | type' <<<"$json" 2>&1)
eq "kit-info --json shows TOOLS_CHECK_CMD as one value (kind s)" "$out" "string"
out=$table; has "kit-info's table marks TOOLS_CHECK_CMD as default" '^TOOLS_CHECK_CMD +default'

run kit-info get SKILL_STATUS; code "kit-info get SKILL_STATUS with no adapter" 0
eq "SKILL_STATUS's default is kit-status (D-4)" "$out" "kit-status"
out=$table; has "kit-info's table shows SKILL_STATUS's default as kit-status" '^SKILL_STATUS +default +kit-status *$'

# ---- The web mock: each value reads back ---------------------------------------------------------------------------
web_dir=$(cd "$CORE/tests/mocks/web" && pwd -P) || exit 2
declare -A WEB_WANT=(
  [TEST_STACK_HINTS]='mocktest or mockunit; mockprop for properties'
  [WORKTREE_DEPS_NOTE]="In a worktree, fast links the main checkout's mock_deps on first run (same lockfile)."
  [REVIEW_CHECKS]="$seven"$'\n'"mock bundle leaks"
  [ONBOARD_STEPS_FILE]="$web_dir/kit/onboard-steps.md"
  [TOOLS_CHECK_CMD]='mock-check-tools'
)
export KIT_ADAPTER="$WEB"
run kit-info; table=$out
for k in "${KEYS[@]}"; do
  run kit-info get "$k"; code "kit-info get $k on the web mock" 0
  eq "$k on the web mock reads back exactly" "$out" "${WEB_WANT[$k]}"
  out=$table; has "kit-info's table marks $k as set by the web mock" "^$k +adapter +"
done
run kit-info get REVIEW_CHECKS
out=$(tail -n 1 <<<"$out")
eq "the web mock's REVIEW_CHECKS item comes after the core's seven, never instead of them" "$out" "mock bundle leaks"
run kit-info get SKILL_STATUS; eq "the web mock's SKILL_STATUS is still its own" "$out" "mw-status"

steps="$web_dir/kit/onboard-steps.md"
if [[ -s "$steps" ]]; then ok; else out=""; bad "the file the web mock's ONBOARD_STEPS_FILE names exists and isn't empty"; fi
out=$(cat "$steps" 2>&1)
hasnt "the web mock's onboard steps name no e2e framework (R10)" '(^|[^A-Za-z0-9_])([Pp]laywright|[Hh]url|[Bb]ats|[Mm]aestro|[Cc]ypress)([^A-Za-z0-9_]|$)'
mock_lines=$(grep -E '^(TEST_STACK_HINTS|WORKTREE_DEPS_NOTE|REVIEW_CHECKS|ONBOARD_STEPS_FILE|TOOLS_CHECK_CMD)=' "$WEB")
out=$mock_lines
hasnt "the web mock's five lines name no e2e framework (R10)" '(^|[^A-Za-z0-9_])([Pp]laywright|[Hh]url|[Bb]ats|[Mm]aestro|[Cc]ypress)([^A-Za-z0-9_]|$)'

# ---- The workspace mock: the five at their defaults ----------------------------------------------------------------
export KIT_ADAPTER="$WS"
run kit-info; table=$out
for k in "${EMPTY[@]}"; do
  run kit-info get "$k"; code "kit-info get $k on the workspace mock" 0
  eq "$k is empty on the workspace mock" "$out" ""
done
run kit-info get REVIEW_CHECKS; eq "REVIEW_CHECKS on the workspace mock is the seven" "$out" "$seven"
run kit-info get TOOLS_CHECK_CMD; eq "TOOLS_CHECK_CMD on the workspace mock is the core's default" "$out" "$tools_default"
for k in "${KEYS[@]}"; do
  out=$table; has "kit-info's table marks $k as default on the workspace mock" "^$k +default"
done
run kit-info get SKILL_STATUS; eq "the workspace mock's SKILL_STATUS is still its own" "$out" "ws-status"

# ---- R28: health on a copy of each mock names none of the five as an unknown key -------------------------------------
for m in web workspace; do
  mkdir -p "$WORK/copy-$m"
  cp -R "$CORE/tests/mocks/$m/kit" "$WORK/copy-$m/kit" || exit 2
  export KIT_ADAPTER="$WORK/copy-$m/kit/adapter.conf"
  run kit-info health --no-verify
  has "kit-info health ran its adapter checks on the $m mock copy" '^(PASS|WARN|FAIL) adapter '
  for k in "${KEYS[@]}"; do
    hasnt "kit-info health on the $m mock copy doesn't call $k an unknown key" "^WARN adapter unknown key $k( |\$)"
  done
  run adapter_bash "$KIT_ADAPTER" 'printf "unknown=[%s]\n" "${KA_UNKNOWN[*]}"'
  for k in "${KEYS[@]}"; do
    hasnt "the $m mock copy's parse doesn't count $k as unknown" "^unknown=\\[(.* )?$k( .*)?\\]\$"
  done
done

# ---- ADAPTER.md: a Pipeline templates table after Reviews, a row each, and SKILL_STATUS's row -----------------------
adoc=$(cat "$CORE/ADAPTER.md")
reviews_at=$(grep -n -m1 -E '^### Reviews[[:space:]]*$' <<<"$adoc"); reviews_at=${reviews_at%%:*}
pipe_at=$(grep -n -m1 -E '^### Pipeline templates[[:space:]]*$' <<<"$adoc"); pipe_at=${pipe_at%%:*}
if [[ -n "$pipe_at" ]]; then ok; else out=""; bad "ADAPTER.md has a '### Pipeline templates' heading"; fi
if [[ -n "$pipe_at" && -n "$reviews_at" ]] && (( pipe_at > reviews_at )); then ok
else out="Reviews at ${reviews_at:-none}, Pipeline templates at ${pipe_at:-none}"; bad "ADAPTER.md's Pipeline templates comes after Reviews"; fi
section=$(awk '/^#+ /{ insec = ($0 ~ /^### Pipeline templates[[:space:]]*$/) } insec' <<<"$adoc")
for k in "${KEYS[@]}"; do
  out=$section; has "ADAPTER.md's Pipeline templates table has a row for $k" "^\| \`$k\` \|"
done
for k in "${EMPTY[@]}"; do
  row=$(grep -m1 -E "^\| \`$k\` \|" <<<"$section")
  def=${row#*| \`"$k"\` |}; def=${def%%|*}; def=${def#"${def%%[![:space:]]*}"}
  out=$def; has "ADAPTER.md gives $k an empty default (none or empty)" '^(none|empty)'
done
row=$(grep -m1 -E '^\| `SKILL_STATUS` \|' <<<"$adoc")
if [[ -n "$row" ]]; then ok; else out=""; bad "ADAPTER.md has a row for SKILL_STATUS"; fi
def=${row#*| \`SKILL_STATUS\` |}; def=${def%%|*}
out=$def; has "ADAPTER.md gives SKILL_STATUS's default as kit-status" '`kit-status`'
out=$row; hasnt "ADAPTER.md's SKILL_STATUS row drops the 'pick another' note" '[Pp]ick another'

finish
