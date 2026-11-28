#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the child bash's body and literal backticks
# core-verify-kit T2 (R23-R26): the interface for kit verify modes, the workspace-root plan, may-be-missing lint steps,
# evidence extras, value excludes and the audit value pass.
# - KA_KEYS has VERIFY_KIT_MODES, TEST_EVIDENCE_EXTRA and VALUE_EXCLUDE (kind l, default empty) and AUDIT_VALUES
#   (kind s, default off), once each; kit-info get, --json and the table show them with no adapter and on both mocks.
# - The workspace mock sets VERIFY_KIT_MODES to two items, with @KIT@ expanded to an absolute path:
#     baseline|<kit>/kit/mode-baseline.sh
#     approve-config|<kit>/kit/mode-approve-config.sh|user
#   Both scripts are executable (100755 in the index, when this core is its own git checkout). Each prints
#   "arg: <a>" per argument, then "env: <NAME>=<value>" lines (R2's variables, MODE, VERBOSE and $MOCK_MODE_ENV),
#   touches $MOCK_MODE_MARK when it's set, and exits ${MOCK_MODE_EXIT:-0}.
# - The web mock sets TEST_EVIDENCE_EXTRA=Tests run: [1-9], VALUE_EXCLUDE=mock-generated/* and AUDIT_VALUES=off.
#   Neither mock sets the other's keys.
# - tests/mocks/workspace/kit/stack-demo.sh answers "plan-root <mode>" from $AV_ROOT/.demo/plan-root-<mode>, and
#   exits 3 printing nothing when that file is missing.
# - MIGRATION.md's "## New adapter keys" has a (0.4.0) row for each key with its default; ADAPTER.md documents
#   VERIFY_KIT_MODES and TEST_EVIDENCE_EXTRA under "### Verification", VALUE_EXCLUDE and AUDIT_VALUES with the
#   scanner keys (VALUE_RULES' table, after its row), plan-root in the verb table and may-be-missing in the plan-line
#   table. AGENTS.md still names agent-verify's help range 3,20 (R25). The CHANGELOG lines are in the spec's
#   release-notes.md (R26; skipped where docs/specs/ isn't shipped), and CHANGELOG.md has no "## Unreleased" heading.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
WSKIT=$(readlink -f "$CORE/tests/mocks/workspace") || { echo "Bail out! no workspace mock"; exit 2; }
SD="$CORE/tests/mocks/workspace/kit/stack-demo.sh"
LISTS=(VERIFY_KIT_MODES TEST_EVIDENCE_EXTRA VALUE_EXCLUDE)

# ---- KA_KEYS: each key once, with its kind -------------------------------------------------------------------------
keys=$(env -u CORE_HOME KIT_ADAPTER="$WORK/none/adapter.conf" bash -c 'set -uo pipefail; . "$1" || exit 9
  printf "%s\n" "${KA_KEYS[@]}"' _ "$CORE/lib/adapter.sh") \
  || { echo "Bail out! can't read KA_KEYS from lib/adapter.sh"; exit 2; }
kinds=$(env -u CORE_HOME KIT_ADAPTER="$WORK/none/adapter.conf" bash -c 'set -uo pipefail; . "$1" || exit 9; ka_load
  for k in VERIFY_KIT_MODES TEST_EVIDENCE_EXTRA VALUE_EXCLUDE AUDIT_VALUES; do printf "%s %s\n" "$k" "${KA_KIND[$k]:-missing}"; done' \
  _ "$CORE/lib/adapter.sh") || { echo "Bail out! can't load lib/adapter.sh"; exit 2; }
out=$keys
for k in "${LISTS[@]}" AUDIT_VALUES; do
  eq "KA_KEYS has $k once" "$(grep -c "^$k|" <<<"$keys")" 1
done
out=$kinds
eq "the three list keys are kind l (a kit's list replaces the default) and AUDIT_VALUES is kind s" "$kinds" \
  "VERIFY_KIT_MODES l"$'\n'"TEST_EVIDENCE_EXTRA l"$'\n'"VALUE_EXCLUDE l"$'\n'"AUDIT_VALUES s"

# ---- kit-info get, --json and the table ----------------------------------------------------------------------------
check_key() {  # check_key <label> <KEY> <get's output> <--json's value, compact> <source in kit-info's table>
  local label=$1 k=$2 j
  run kit-info get "$k"; code "$label: get $k exits 0" 0
  eq "$label: get $k" "$out" "$3"
  j=$(kit-info --json 2>&1)
  out=$j
  eq "$label: --json's $k" "$(jq -c --arg k "$k" '.keys[$k]' <<<"$j" 2>&1)" "$4"
  run kit-info
  has "$label: the table shows $k from the $5" "^$k +$5( |\$)"
}
export KIT_ADAPTER="$WORK/none/adapter.conf"
for k in "${LISTS[@]}"; do check_key "no adapter" "$k" "" "[]" default; done
check_key "no adapter" AUDIT_VALUES off '"off"' default

export KIT_ADAPTER="$WS"
modes="baseline|$WSKIT/kit/mode-baseline.sh"$'\n'"approve-config|$WSKIT/kit/mode-approve-config.sh|user"
check_key "workspace mock" VERIFY_KIT_MODES "$modes" "$(jq -Rnc '[inputs]' <<<"$modes")" adapter
check_key "workspace mock" TEST_EVIDENCE_EXTRA "" "[]" default
check_key "workspace mock" VALUE_EXCLUDE "" "[]" default
check_key "workspace mock" AUDIT_VALUES off '"off"' default

export KIT_ADAPTER="$WEB"
check_key "web mock" VERIFY_KIT_MODES "" "[]" default
check_key "web mock" TEST_EVIDENCE_EXTRA "Tests run: [1-9]" '["Tests run: [1-9]"]' adapter
check_key "web mock" VALUE_EXCLUDE "mock-generated/*" '["mock-generated/*"]' adapter
check_key "web mock" AUDIT_VALUES off '"off"' adapter
unset KIT_ADAPTER

# Neither committed mock sets the other's keys.
out=$(grep -nE '^[[:space:]]*(TEST_EVIDENCE_EXTRA|VALUE_EXCLUDE|AUDIT_VALUES)[[:space:]]*=' "$WS" 2>&1)
eq "the workspace mock sets none of the web mock's three keys" "$out" ""
out=$(grep -nE '^[[:space:]]*VERIFY_KIT_MODES[[:space:]]*=' "$WEB" 2>&1)
eq "the web mock doesn't set VERIFY_KIT_MODES" "$out" ""

# ---- The workspace mock's mode scripts -----------------------------------------------------------------------------
top=$(git -C "$CORE" rev-parse --show-toplevel 2>/dev/null)
self=$(readlink -f "$CORE")
while IFS= read -r item; do
  p=${item#*|}; p=${p%%|*}
  out="item: $item"
  if [[ "$p" == /* ]]; then ok; else bad "VERIFY_KIT_MODES' path is absolute after @KIT@ expands"; fi
  out=$(ls -l "$p" 2>&1)
  if [[ -f "$p" && -x "$p" ]]; then ok; else bad "${p#"$WSKIT/"} exists and is executable"; fi
  rel="tests/mocks/workspace/kit/${p##*/}"
  if [[ -n "$top" && "$top" == "$self" ]]; then
    out=$(git -C "$CORE" ls-files -s -- "$rel" 2>&1)
    if [[ "$out" == 100755\ * ]]; then ok; else bad "$rel is 100755 in the index"; fi
  else
    echo "# not this core's own git checkout: $rel checked executable on disk only"
  fi
done <<<"$modes"
for s in mode-baseline mode-approve-config; do
  f="$WSKIT/kit/$s.sh"
  run env ROOT="$WORK/r" LOGDIR="$WORK/r/.agent/logs" CORE_HOME="$CORE" KIT_DIR="$WSKIT" AV_MODE="$s" AV_KIT_MODE=1 \
    MODE="$s" VERBOSE=0 MOCK_MODE_ENV=MOCK_SENTINEL_VALUE MOCK_SENTINEL_VALUE=synthetic-1 \
    MOCK_MODE_MARK="$WORK/mark-$s" MOCK_MODE_EXIT=4 "$f" 'one two' --flag
  code "$s.sh exits \$MOCK_MODE_EXIT" 4
  eq "$s.sh prints one arg: line per argument, unchanged and in order" "$(grep '^arg: ' <<<"$out")" \
    "arg: one two"$'\n'"arg: --flag"
  has "$s.sh prints \$MOCK_MODE_ENV's variable" '^env: MOCK_SENTINEL_VALUE=synthetic-1$'
  has "$s.sh prints AV_KIT_MODE" '^env: AV_KIT_MODE=1$'
  has "$s.sh prints MODE" "^env: MODE=$s\$"
  has "$s.sh prints VERBOSE" '^env: VERBOSE=0$'
  if [[ -e "$WORK/mark-$s" ]]; then ok; else bad "$s.sh touches \$MOCK_MODE_MARK"; fi
  run env ROOT="$WORK/r" LOGDIR="$WORK/r/.agent/logs" CORE_HOME="$CORE" KIT_DIR="$WSKIT" AV_MODE="$s" AV_KIT_MODE=1 \
    MODE="$s" VERBOSE=0 "$f"
  code "$s.sh exits 0 with MOCK_MODE_EXIT unset" 0
done

# ---- stack-demo.sh's plan-root arm ---------------------------------------------------------------------------------
D="$WORK/demo-root"; mkdir -p "$D"
run env AV_ROOT="$D" "$SD" plan-root fast; code "plan-root fast with no .demo/ exits 3" 3
eq "and prints nothing" "$out" ""
mkdir -p "$D/.demo"; printf 'step\ttest\troot tests\t.\ttrue\n' > "$D/.demo/plan-root-full"
printf 'not a plan-root answer\n' > "$D/.demo/plan-root"
run env AV_ROOT="$D" "$SD" plan-root fast; code "plan-root fast without .demo/plan-root-fast exits 3" 3
eq "and prints nothing (plan-root-full and a bare plan-root file don't answer it)" "$out" ""
run env AV_ROOT="$D" "$SD" plan-root full; code "plan-root full with .demo/plan-root-full exits 0" 0
eq "and prints that file" "$out" "$(printf 'step\ttest\troot tests\t.\ttrue')"
printf 'note\tsynthetic root plan\nstep\tlint\troot lint\t.\ttrue\n' > "$D/.demo/plan-root-fast"
run env AV_ROOT="$D" "$SD" plan-root fast; code "plan-root fast with .demo/plan-root-fast exits 0" 0
eq "and prints that file" "$out" "$(printf 'note\tsynthetic root plan\nstep\tlint\troot lint\t.\ttrue')"

# ---- Reading the docs ----------------------------------------------------------------------------------------------
md_section() {  # md_section <file> <heading line>: the lines after it, up to the next heading of its level or above
  awk -v h="$2" '
    BEGIN { lvl = h; sub(/ .*/, "", lvl); n = length(lvl) }
    { line = $0; sub(/[ \t]+$/, "", line); isfence = (line ~ /^```/) }
    !fence && !isfence && line ~ /^#+ / { m = line; sub(/ .*/, "", m); if (f && length(m) <= n) exit; if (line == h) { f = 1; next } }
    isfence { fence = !fence }
    f { print }' "$1"
}
cells() {  # cells <row>: the row's cells, one a line, trimmed, with \| kept as a bar inside a cell
  local line=$1
  line=${line//\\|/$'\001'}
  CELLS_ROW=$line awk 'BEGIN { s = ENVIRON["CELLS_ROW"]; sub(/^[ \t]*\|/, "", s); sub(/\|[ \t]*$/, "", s); m = split(s, c, "|")
    for (i = 1; i <= m; i++) { gsub(/\001/, "|", c[i]); gsub(/^[ \t]+|[ \t]+$/, "", c[i]); print c[i] } }'
}
unquote() { local c=$1; if [[ "$c" == \`*\` && ${#c} -ge 2 ]]; then c=${c:1:${#c}-2}; fi; printf '%s' "$c"; }
table_at() {  # table_at <file> <ERE for the header row>: that table's rows, header and separator included
  TABLE_HEAD=$2 awk '!on && $0 ~ ENVIRON["TABLE_HEAD"] { on = 1 } on && !/^[[:space:]]*\|/ { exit } on { print }' "$1"
}

# ---- MIGRATION.md (R24) --------------------------------------------------------------------------------------------
MD="$CORE/MIGRATION.md"
keys_tbl=$(md_section "$MD" "## New adapter keys" | grep -E '^[[:space:]]*\|')
for k in "${LISTS[@]}" AUDIT_VALUES; do
  rows=()
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    first=$(cells "$r" | sed -n 1p)
    [[ "$first" =~ ^(.*[^[:space:]])[[:space:]]+\(.*\)$ ]] && first=${BASH_REMATCH[1]}
    [[ "$(unquote "$first")" == "$k" ]] && rows+=("$r")
  done <<<"$keys_tbl"
  out=$keys_tbl
  eq "MIGRATION.md's New adapter keys has one row for $k" "${#rows[@]}" 1
  r=${rows[0]:-}
  mapfile -t c < <(cells "$r")
  out="row: $r"
  if [[ "${c[0]:-}" =~ ^\`?$k\`?[[:space:]]+\(0\.4\.0\)$ ]]; then ok; else bad "$k's row is marked (0.4.0)"; fi
  if [[ $k == AUDIT_VALUES ]]; then
    eq "$k's default is off" "$(unquote "${c[1]:-}")" off
  else
    if [[ "${c[1]:-}" =~ ^\(none(\)|[\;:][[:space:]].*\))$ ]]; then ok; else bad "$k's default is (none)"; fi
  fi
  out="row: $r"
  if [[ -n "${c[2]:-}" && -n "${c[3]:-}" ]]; then ok; else bad "$k's row names its layer and what a kit does"; fi
done

# ---- ADAPTER.md (R23) ----------------------------------------------------------------------------------------------
AD="$CORE/ADAPTER.md"
# Every table row, as "<line number>\t<the heading it sits under>\t<row>".
rows_all=$(awk '
  { line = $0; isfence = (line ~ /^```/) }
  !fence && !isfence && line ~ /^#+ / { h = line; sub(/[ \t]+$/, "", h) }
  isfence { fence = !fence }
  !fence && line ~ /^[ \t]*\|/ { print NR "\t" h "\t" line }' "$AD")
doc_row() {  # doc_row <KEY>: the "<n>\t<heading>\t<row>" lines whose first cell names `KEY`
  local n h r
  while IFS=$'\t' read -r n h r; do
    [[ -n "$r" ]] || continue
    [[ "$(cells "$r" | sed -n 1p)" == *"\`$1\`"* ]] && printf '%s\t%s\t%s\n' "$n" "$h" "$r"
  done <<<"$rows_all"
}
rules=$(doc_row VALUE_RULES)
rules_n=$(cut -f1 <<<"$rules" | head -n1); rules_h=$(cut -f2 <<<"$rules" | head -n1)
out=$rules
if [[ -n "$rules_n" ]]; then ok; else bad "ADAPTER.md has a table row for VALUE_RULES (the scanner keys)"; fi
for k in "${LISTS[@]}" AUDIT_VALUES; do
  got=$(doc_row "$k")
  out=$got
  eq "ADAPTER.md has one table row for $k" "$(grep -c . <<<"$got")" 1
  n=$(cut -f1 <<<"$got" | head -n1); h=$(cut -f2 <<<"$got" | head -n1); r=$(cut -f3- <<<"$got" | head -n1)
  mapfile -t c < <(cells "$r")
  out="row (line $n, under $h): $r"
  case $k in
    VERIFY_KIT_MODES|TEST_EVIDENCE_EXTRA)
      eq "$k is documented under ### Verification" "$h" "### Verification" ;;
    *)
      if [[ -n "$rules_n" && "$h" == "$rules_h" && "$n" -gt "$rules_n" ]]; then ok
      else bad "$k is documented with the scanner keys (VALUE_RULES' table, after its row at line $rules_n)"; fi ;;
  esac
  if [[ $k == AUDIT_VALUES ]]; then
    eq "$k's documented default is off" "$(unquote "${c[1]:-}")" off
  else
    if [[ "${c[1]:-}" =~ ^none ]]; then ok; else bad "$k's documented default is none"; fi
  fi
  if [[ -n "${c[2]:-}" ]]; then ok; else bad "$k's row says what it does"; fi
done

verbs=$(table_at "$AD" '^[[:space:]]*\|[[:space:]]*verb[[:space:]]*\|')
out=$verbs
if [[ -n "$verbs" ]]; then ok; else bad "ADAPTER.md has the stack module verb table"; fi
pr=$(while IFS= read -r l; do [[ "$(cells "$l" | sed -n 1p)" == \`plan-root* ]] && printf '%s\n' "$l"; done <<<"$verbs")
eq "the verb table has one plan-root row" "$(grep -c . <<<"$pr")" 1
planlines=$(table_at "$AD" '^[[:space:]]*\|[[:space:]]*line[[:space:]]*\|')
out=$planlines
has "the plan-line table names may-be-missing" 'may-be-missing'

# ---- AGENTS.md (R25) -----------------------------------------------------------------------------------------------
out=$(grep -nF '`agent-verify` `3,20`' "$CORE/AGENTS.md" 2>&1)
if [[ -n "$out" ]]; then ok; else out=$(grep -n 'agent-verify` `' "$CORE/AGENTS.md" 2>&1); bad "AGENTS.md still names agent-verify's help range 3,20"; fi

# ---- Release notes and CHANGELOG (R26) -----------------------------------------------------------------------------
RN="$CORE/docs/specs/core-verify-kit/release-notes.md"
if [[ -d "$CORE/docs/specs" ]]; then  # docs/specs/ isn't shipped (export-ignore): a vendored copy skips this
  out=$(ls -l "$RN" 2>&1)
  if [[ -f "$RN" && -s "$RN" ]]; then ok; else bad "docs/specs/core-verify-kit/release-notes.md exists and isn't empty"; fi
  notes=$(grep -E '^[[:space:]]*- ' "$RN" 2>/dev/null)
  out=$notes
  if [[ -n "$notes" ]]; then ok; else bad "the release notes hold CHANGELOG lines (- bullets)"; fi
  has "a CHANGELOG line for kit verify modes (C-2) names VERIFY_KIT_MODES" 'VERIFY_KIT_MODES'
  has "a CHANGELOG line for the workspace-root plan (C-3) names plan-root" 'plan-root'
  has "a CHANGELOG line for optional lint tools (C-4) names may-be-missing" 'may-be-missing'
  has "a CHANGELOG line for evidence (C-5) names TEST_EVIDENCE_EXTRA" 'TEST_EVIDENCE_EXTRA'
  has "a CHANGELOG line for value excludes (C-18) names VALUE_EXCLUDE" 'VALUE_EXCLUDE'
  has "a CHANGELOG line for the audit value pass (C-18) names AUDIT_VALUES" 'AUDIT_VALUES'
  has "a CHANGELOG line names the ANSI stripping (R16)" '[Aa][Nn][Ss][Ii]|[Cc]olou?r'
else
  echo "# SKIP the release notes: docs/specs/ isn't shipped, so a vendored copy has none"
fi
out=$(grep -nE '^##[[:space:]]+Unreleased' "$CORE/CHANGELOG.md" 2>&1)
eq "CHANGELOG.md has no ## Unreleased heading" "$out" ""

finish
