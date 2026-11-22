#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the child bash's body
# core-install T17 (R51, R52, R53, R58): MIGRATION.md, at the core's root, checked against lib/adapter.sh's KA_KEYS
# and KA_FUNCTIONS as they are now, and against 0.2.3's, which tests/fixtures/keys-0.2.3.tsv holds (so no git history
# is needed). KA_KEYS is read by sourcing lib/adapter.sh in a child bash with no adapter, as the other key tests do.
# MIGRATION_MD=<file> checks another copy instead (a scratch one, for trying the checks).
#
# The rules MIGRATION.md is held to, exactly:
# - Sections are `## <heading>` lines, outside code fences: R51's six, once each and in this order: "Adopting it",
#   "New adapter keys", "New adapter.sh functions", "Renamed commands", "Files a kit deletes after syncing",
#   "Behaviour changes". Each has content before the next heading.
# - A table row is a line starting with `|`. A table's first two rows are its header and separator. Cells are split
#   on `|`, and `\|` is a bar inside a cell (GitHub's table escape, needed inside backticks too). Nothing else is
#   unescaped. Cells are trimmed.
# - A key's row: its first cell is the key, in backticks or not, then optionally a space and a note in parentheses
#   (`SKILL_STATUS` (changed)). A cell naming two keys is no key's row.
# - The default is the second cell. A default that isn't empty is written exactly as KA_KEYS holds it: the string's
#   value in bash, with {{KEY}}, @CORE@ and ~ as written there, and a list's items joined by | (so written \|). It may
#   sit in one pair of backticks. An empty default is written (none), or (none; <note>) or (none: <note>), without
#   backticks.
# - "New adapter keys": the second header cell is "default". Every KA_KEYS key that 0.2.3 didn't have, and every key
#   whose default changed since (SKILL_STATUS), has exactly one row, with its default, and non-empty third (layer) and
#   fourth (what a kit does) cells. TOOLS_CHECK_CMD's default is empty (D-3), and its row says TOOLS_CHECK_CMD=kit-info
#   tools. Every key's row names a key KA_KEYS has.
# - "Renamed commands": the second header cell is "0.3.0 default". Every AGENT_* and SKILL_* key has exactly one row,
#   with its default as above; every key's row names a key KA_KEYS has. The section tells a kit to delete its override.
# - "New adapter.sh functions" names, as a whole word, every KA_FUNCTIONS name that isn't among 0.2.3's four.
# - "Adopting it" is copy-ready steps (CORE-RULES.md): `**Step <n> — ` lines numbered from 1 in order, at least one
#   ```bash fence, each holding exactly one command line (no `$ ` prompt, no # comment), and it names sync-core.sh,
#   kit-install.sh, kit-info health and kit-info tools.
# - Nowhere: a RECONCILE marker, /web-, or a kit's name (tests/test-clean.sh covers people and employers).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

MD=${MIGRATION_MD:-$CORE/MIGRATION.md}
FIXTURE=$CORE/tests/fixtures/keys-0.2.3.tsv
US=$'\x1f'
HEADINGS=("Adopting it" "New adapter keys" "New adapter.sh functions" "Renamed commands"
  "Files a kit deletes after syncing" "Behaviour changes")

# ---- What KA_KEYS and the fixture hold ---------------------------------------------------------------------------
# One "key<TAB>name<TAB>kind<TAB>default" line per KA_KEYS entry, then "function<TAB>name" per KA_FUNCTIONS name; the
# default is split the way ka_load splits it (the description is what follows the last bar).
cur=$(env -u CORE_HOME KIT_ADAPTER="$WORK/none/adapter.conf" bash -c 'set -uo pipefail; . "$1" || exit 9
  for e in "${KA_KEYS[@]}"; do
    key=${e%%|*}; r=${e#*|}; kind=${r%%|*}; r=${r#*|}; printf "key\t%s\t%s\t%s\n" "$key" "$kind" "${r%|*}"
  done
  for f in "${KA_FUNCTIONS[@]}"; do printf "function\t%s\n" "$f"; done' _ "$CORE/lib/adapter.sh") \
  || { echo "Bail out! can't read KA_KEYS from lib/adapter.sh"; exit 2; }
[[ -f "$FIXTURE" ]] || { echo "Bail out! no $FIXTURE"; exit 2; }
old=$(grep -v '^#' "$FIXTURE")

declare -A CUR=() OLD=() OLDFN=()
CURKEYS=(); CURFNS=()
while IFS=$'\t' read -r t name _ def; do
  case $t in key) CUR[$name]=$def; CURKEYS+=("$name") ;; function) CURFNS+=("$name") ;; esac
done <<<"$cur"
n_old=0 n_oldfn=0
while IFS=$'\t' read -r t name _ def; do
  case $t in key) OLD[$name]=$def; n_old=$((n_old + 1)) ;; function) OLDFN[$name]=1; n_oldfn=$((n_oldfn + 1)) ;; esac
done <<<"$old"
eq "the fixture holds 0.2.3's 51 keys" "$n_old" 51
eq "the fixture holds 0.2.3's four functions" "$n_oldfn" 4

# Keys 0.2.3 didn't have, then keys whose default changed, in KA_KEYS order.
NEED=()
for k in "${CURKEYS[@]}"; do
  if [[ -z "${OLD[$k]+set}" || "${OLD[$k]}" != "${CUR[$k]}" ]]; then NEED+=("$k"); fi
done
RENAMED=()
for k in "${CURKEYS[@]}"; do [[ "$k" == AGENT_* || "$k" == SKILL_* ]] && RENAMED+=("$k"); done

# ---- Reading MIGRATION.md ----------------------------------------------------------------------------------------
text=""
if [[ -f "$MD" ]]; then text=$(cat "$MD"); ok; else out="no file at $MD"; bad "MIGRATION.md is at the core's root"; fi

section() {  # section <heading>: the lines after "## <heading>", up to the next # or ## heading outside a fence
  awk -v h="## $1" '
    { line = $0; sub(/[ \t]+$/, "", line); isfence = (line ~ /^```/) }
    !fence && !isfence && line ~ /^##? / { if (f) exit; if (line == h) { f = 1; next } }
    isfence { fence = !fence }
    f { print }' <<<"$text"
}
table() {  # table <heading>: the section's table rows, each "<row number in its table><US><cell><US><cell>..."
  section "$1" | awk -v us="$US" '
    !/^[ \t]*\|/ { n = 0; next }
    { n++; line = $0; gsub(/\\\|/, "\001", line)
      sub(/^[ \t]*\|/, "", line); sub(/\|[ \t]*$/, "", line)
      m = split(line, c, "|"); row = n
      for (i = 1; i <= m; i++) { gsub(/\001/, "|", c[i]); gsub(/^[ \t]+|[ \t]+$/, "", c[i]); row = row us c[i] }
      print row }'
}
unquote() {  # unquote <cell>: drops one pair of surrounding backticks
  local c=$1
  if [[ "$c" == \`*\` && ${#c} -ge 2 ]]; then c=${c:1:${#c}-2}; fi
  printf '%s' "$c"
}
row_key() {  # row_key <first cell>: the key the row is for, or nothing
  local c=$1
  [[ "$c" =~ ^(.*[^[:space:]])[[:space:]]+\(.*\)$ ]] && c=${BASH_REMATCH[1]}
  c=$(unquote "$c")
  [[ "$c" =~ ^[A-Z][A-Z0-9_]*$ ]] && printf '%s' "$c"
}
default_is() {  # default_is <cell> <default>: the cell writes the default by the rules above
  if [[ -z "$2" ]]; then [[ "$1" =~ ^\(none(\)|[\;:][[:space:]].*\))$ ]]
  else [[ "$(unquote "$1")" == "$2" ]]; fi
}
# load_table <heading>: refills, for the section's table, TN[key] (its rows), TDEF[key] (the second cell), TC3[key] and
# TC4[key] (the third and fourth), TROW[key] (the row), THEAD (the second header cell) and TKEYS (every key a row names).
declare -A TN=() TDEF=() TC3=() TC4=() TROW=()
THEAD=""; TKEYS=()
load_table() {
  local line k
  local -a c
  TN=(); TDEF=(); TC3=(); TC4=(); TROW=(); THEAD=""; TKEYS=()
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    IFS=$US read -r -a c <<<"$line"
    if [[ "${c[0]}" == 1 && -z "$THEAD" ]]; then THEAD=${c[2]:-}; continue; fi
    [[ "${c[0]}" == 1 || "${c[0]}" == 2 ]] && continue
    k=$(row_key "${c[1]:-}") || continue
    [[ -n "$k" ]] || continue
    TKEYS+=("$k"); TN[$k]=$(( ${TN[$k]:-0} + 1 ))
    TDEF[$k]=${c[2]:-}; TC3[$k]=${c[3]:-}; TC4[$k]=${c[4]:-}; TROW[$k]=${line//$US/ | }
  done < <(table "$1")
}

# ---- R51: the six sections, in order, each with content ----------------------------------------------------------
seen=()
for h in "${HEADINGS[@]}"; do
  n=$(grep -cxF -- "## $h" <<<"$text")
  out="the file's ## lines:"$'\n'"$(grep -E '^##? ' <<<"$text")"
  eq "MIGRATION.md has the heading '## $h' once" "$n" 1
  body=$(section "$h")
  out="section: [$body]"
  if [[ -n "${body//[[:space:]]/}" ]]; then ok; else bad "'## $h' has content"; fi
  seen+=("$(grep -nxF -- "## $h" <<<"$text" | head -n1 | cut -d: -f1)")
done
sorted=$(printf '%s\n' "${seen[@]}" | sort -n | paste -sd' ')
out="line numbers in R51's order: ${seen[*]}"
if [[ "${seen[*]}" == "$sorted" && ! " ${seen[*]} " =~ "  " ]]; then ok; else bad "the six sections come in R51's order"; fi

# ---- R51: Adopting it is copy-ready steps -------------------------------------------------------------------------
adopt=$(section "Adopting it")
steps=$(sed -nE 's/^\*\*Step ([0-9]+) — .*/\1/p' <<<"$adopt" | paste -sd' ')
want=""; n=$(wc -w <<<"$steps"); for ((i = 1; i <= n; i++)); do want+="${want:+ }$i"; done
out="steps: [$steps]"
if [[ -n "$steps" && "$steps" == "$want" ]]; then ok; else bad "Adopting it's steps are **Step <n> — lines numbered from 1 in order"; fi
fences=$(awk '/^```bash[ \t]*$/ { f = 1; n++; c[n] = 0; bad[n] = 0; next }
  f && /^```/ { f = 0; next }
  f && /[^ \t]/ { c[n]++; if ($0 ~ /^[ \t]*(\$ |#)/) bad[n] = 1 }
  END { for (i = 1; i <= n; i++) print i, c[i], bad[i] }' <<<"$adopt")
out="fence, command lines, prompt or comment: [$fences]"
if [[ -n "$fences" ]]; then ok; else bad "Adopting it has at least one bash fence"; fi
if [[ -n "$fences" ]] && ! grep -qvE '^[0-9]+ 1 0$' <<<"$fences"; then ok
else bad "each bash fence in Adopting it holds exactly one command, with no prompt or comment"; fi
out=$adopt
for w in 'sync-core\.sh' 'kit-install\.sh' 'kit-info health' 'kit-info tools'; do has "Adopting it names ${w//\\/}" "$w"; done

# ---- R52: New adapter keys -----------------------------------------------------------------------------------------
load_table "New adapter keys"
out="header's second cell: [$THEAD]"
eq "New adapter keys' table has default as its second column" "$THEAD" default
for k in "${NEED[@]}"; do
  out="rows: ${TN[$k]:-0}"
  eq "$k (new or changed since 0.2.3) has one row in New adapter keys" "${TN[$k]:-0}" 1
  out="row: ${TROW[$k]:-<none>}"$'\n'"KA_KEYS' default: [${CUR[$k]}]"
  if [[ -n "${TN[$k]:-}" ]] && default_is "${TDEF[$k]}" "${CUR[$k]}"; then ok
  else bad "$k's default cell is KA_KEYS' default"; fi
  if [[ -n "${TC3[$k]:-}" && -n "${TC4[$k]:-}" ]]; then ok; else bad "$k's row names its layer and what a kit does"; fi
done
out="row: ${TROW[TOOLS_CHECK_CMD]:-<none>}"
if [[ "${TROW[TOOLS_CHECK_CMD]:-}" == *'TOOLS_CHECK_CMD=kit-info tools'* ]]; then ok
else bad "TOOLS_CHECK_CMD's row tells a kit to set TOOLS_CHECK_CMD=kit-info tools (D-3)"; fi
stray=(); for k in "${TKEYS[@]}"; do [[ -n "${CUR[$k]+set}" ]] || stray+=("$k"); done
out="not in KA_KEYS: ${stray[*]}"
eq "every key New adapter keys names is in KA_KEYS" "${#stray[@]}" 0

# ---- R53: Renamed commands ----------------------------------------------------------------------------------------
load_table "Renamed commands"
out="header's second cell: [$THEAD]"
eq "Renamed commands' table has 0.3.0 default as its second column" "$THEAD" "0.3.0 default"
for k in "${RENAMED[@]}"; do
  out="rows: ${TN[$k]:-0}"
  eq "$k has one row in Renamed commands" "${TN[$k]:-0}" 1
  out="row: ${TROW[$k]:-<none>}"$'\n'"KA_KEYS' default: [${CUR[$k]}]"
  if [[ -n "${TN[$k]:-}" ]] && default_is "${TDEF[$k]}" "${CUR[$k]}"; then ok
  else bad "$k's 0.3.0 default cell is KA_KEYS' default"; fi
done
stray=(); for k in "${TKEYS[@]}"; do [[ -n "${CUR[$k]+set}" ]] || stray+=("$k"); done
out="not in KA_KEYS: ${stray[*]}"
eq "every key Renamed commands names is in KA_KEYS" "${#stray[@]}" 0
out=$(section "Renamed commands")
if grep -qiE '\bdelete' <<<"$out" && grep -qiE '\boverride' <<<"$out"; then ok
else bad "Renamed commands tells a kit to delete its override to take the default"; fi

# ---- R51: New adapter.sh functions --------------------------------------------------------------------------------
out=$(section "New adapter.sh functions")
for f in "${CURFNS[@]}"; do
  [[ -n "${OLDFN[$f]:-}" ]] && continue
  if grep -qw -- "$f" <<<"$out"; then ok; else bad "New adapter.sh functions lists $f"; fi
done

# ---- R51, R58: nothing left over, and no kit named ----------------------------------------------------------------
out=$(grep -n 'RECONCILE' <<<"$text")
if [[ -z "$out" ]]; then ok; else bad "no RECONCILE marker is left"; fi
out=$(grep -nF '/web-' <<<"$text")
if [[ -z "$out" ]]; then ok; else bad "no /web- command name (old names are written /<prefix>-spec)"; fi
out=$(grep -niE 'web-agent-kit|web agent kit|\bweb kit\b|\bwork kit\b|mock-web-kit|mock-workspace-kit' <<<"$text")
if [[ -z "$out" ]]; then ok; else bad "MIGRATION.md names no kit"; fi

finish
