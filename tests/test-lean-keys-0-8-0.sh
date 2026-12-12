#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the backticks are the templates' and docs' Markdown, matched as text, never expanded
# core-0-8-0-lean T6 (tasks.md T5): TASK_SIZE_NOTE's renders and health check, B-102's guidance for a workspace's second
# opinion, and the lean, advisory and backlog text T1 pinned (R1, R2, R5-R12, R14). Renders with the core's kit-info by
# path ("$CORE/bin/kit-info render <template> <out>"), with KIT_ADAPTER on scratch copies of both mocks' kits
# (tests/mocks/web, tests/mocks/workspace). A scratch adapter is the mock's adapter.conf without its TASK_SIZE_NOTE line,
# plus the case's own (the web mock's line is replaced, never doubled; the workspace mock has none). Runs from $WORK,
# outside any repo; semgrep, gitleaks, bwrap, codex and the Claude CLI (plus node and make, the mocks' REQUIRED_TOOLS)
# are stubs first on PATH, so nothing reaches the network or a model. Synthetic data only.
#   - R5, R6: the planner holds `- ~200 changed lines per task.` once at the default, and the web mock's own line; the
#     workspace planner is the render of its adapter with the key written out at the default, byte for byte, and the
#     0.7.0 planner's (its template with the line written in); WORKFLOW-RULES holds `Small tasks (<value>)` once.
#   - R14 [PROPERTY]: 200 cases (fixed seed, printed on failure, LEAN_KEYS_SEED overrides it), half on each mock, set
#     the key to a value from the safe alphabet (letters, digits, spaces, ~ - , . ( )), never starting or ending with a
#     space (the adapter's parser trims those). The planner holds exactly one `- <value>.` line and is otherwise the
#     default render with the default line replaced; WORKFLOW-RULES holds `Small tasks (<value>)` once; health prints
#     no line naming the key, and prints and exits as at the default.
#   - R7: `kit-info health` with the key empty, holding `{{` or holding a backtick prints exactly one
#     `FAIL adapter TASK_SIZE_NOTE …` line, exits 1, and otherwise prints the valid output line for line; both mocks as
#     committed, the key left out, written at the default and at the web value print no line naming the key.
#   - R12: ADAPTER.md's SECOND_OPINION_CMD row and MIGRATION.md's 0.8.0 SECOND_OPINION_CMD row name `<repo>`,
#     `codex -C <repo> review --base <base>` and `codex -C * review *`.
#   - R1, R2, R8-R11: pinned-text.md's sentences, by phrase from whitespace-flattened renders of both mocks.
# No WARN for SECOND_OPINION_CMD is tested: R13 is deferred (D-2 B, backlog B-105).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
KI="$CORE/bin/kit-info"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
unset TASK_SIZE_NOTE
for t in semgrep gitleaks bwrap codex claude node make; do  # node and make are the mocks' REQUIRED_TOOLS
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t" && chmod +x "$WORK/bin/$t" || exit 2
done
cd "$WORK" || exit 2
mkdir -p "$WORK/r" "$WORK/prop" || exit 2

PLAN="$CORE/agents/planner.md"
RULES="$CORE/rules/WORKFLOW-RULES.md"
KEY='TASK_SIZE_NOTE'
KEY_OUT='@@KEY_OUT-DEFAULT@@'   # set_note: leave the key out of the adapter, so the core's default applies
D_NOTE='~200 changed lines per task'
W_NOTE='~150 changed lines of code and ~150 of tests per task'
MARK='@@@@ lean-keys: workflow rules @@@@'
ALL="$WORK/all.tpl"   # the planner and WORKFLOW-RULES in one file, for one render a property case
{ cat "$PLAN"; printf '%s\n' "$MARK"; cat "$RULES"; } > "$ALL" || exit 2

hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntf() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text: $2)"; else ok; fi; }
count_of() {  # count_of <text> <needle>: how many times the needle occurs in the text (pure bash)
  local s=$1 n=0
  while [[ "$s" == *"$2"* ]]; do s=${s#*"$2"}; n=$((n + 1)); done
  printf '%s\n' "$n"
}
lines_eq() {  # lines_eq <file> <line>: how many lines of the file are exactly that line
  local c
  c=$(grep -cxF -- "$2" "$1")
  printf '%s\n' "${c:-0}"
}

kit_copy() {  # kit_copy <name> <mock: web|workspace>: $WORK/kits/<name>/kit, the mock's kit unchanged; prints adapter.conf
  local d="$WORK/kits/$1/kit"
  rm -rf "$WORK/kits/$1"; mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$2/kit/." "$d/" || return 2
  printf '%s\n' "$d/adapter.conf"
}
# The mocks' adapters without their TASK_SIZE_NOTE line (the web mock has one, the workspace mock none).
BASE_web=$(grep -v "^$KEY=" "$CORE/tests/mocks/web/kit/adapter.conf") || exit 2
BASE_workspace=$(grep -v "^$KEY=" "$CORE/tests/mocks/workspace/kit/adapter.conf") || exit 2
got=$(grep -c "^$KEY=" "$CORE/tests/mocks/web/kit/adapter.conf")
eq "fixture: the web mock's adapter sets the key once" "$got" 1
got=$(grep -cxF "$KEY=$W_NOTE" "$CORE/tests/mocks/web/kit/adapter.conf")
eq "fixture: the web mock's value is the kit's stricter rule" "$got" 1
got=$(grep -c "^$KEY=" "$CORE/tests/mocks/workspace/kit/adapter.conf")
eq "fixture: the workspace mock's adapter doesn't set the key" "$got" 0
got=$(lines_eq "$PLAN" "- {{$KEY}}.")
eq "fixture: the planner template has the size line once" "$got" 1
set_note() {  # set_note <adapter.conf> <mock> <value>: the mock's adapter with this key line; $KEY_OUT leaves it out
  local base
  case "$2" in web) base=$BASE_web ;; workspace) base=$BASE_workspace ;; *) return 2 ;; esac
  {
    printf '%s\n' "$base"
    [[ "$3" == "$KEY_OUT" ]] || printf '%s=%s\n' "$KEY" "$3"
  } > "$1"
}
render_to() {  # render_to <adapter.conf> <template> <out>: $rc is kit-info's exit
  KIT_ADAPTER="$1" "$KI" render "$2" "$3" 2>"$3.err" </dev/null; rc=$?
  if (( SHOW )); then printf '\n$ kit-info render %s (%s)\nexit %s\n' "$2" "$1" "$rc"; cat "$3.err"; fi
  return 0
}
render2() {  # render2 <adapter.conf> <prefix>: <prefix>-plan.md and <prefix>-rules.md; each must exit 0
  render_to "$1" "$PLAN" "$2-plan.md"; code "render the planner ($2)" 0
  render_to "$1" "$RULES" "$2-rules.md"; code "render WORKFLOW-RULES ($2)" 0
}
same_file() {  # same_file <label> <got> <wanted>
  if cmp -s "$2" "$3"; then ok; else out=$(diff "$3" "$2" | head -n 20); bad "$1"; fi
}
size_line() {  # size_line <label> <planner render> <rules render> <value>: one `- <value>.` line, one Small tasks (<value>)
  local n
  n=$(lines_eq "$2" "- $4."); eq "$1: the planner has exactly one \`- $4.\` line" "$n" 1
  n=$(count_of "$(<"$3")" "Small tasks ($4)"); eq "$1: WORKFLOW-RULES holds \`Small tasks ($4)\` once" "$n" 1
}

# ---- R5, R6: the renders -----------------------------------------------------------------------------------------
# The 0.7.0 planner: today's template with the size line written in, as 0.7.0 had it.
P07="$WORK/planner-070.md"
while IFS= read -r line || [[ -n "$line" ]]; do
  if [[ "$line" == "- {{$KEY}}." ]]; then printf '%s\n' "- $D_NOTE."; else printf '%s\n' "$line"; fi
done < "$PLAN" > "$P07" || exit 2
got=$(grep -c "$KEY" "$P07")
eq "fixture: the 0.7.0 planner template doesn't name the key" "$got" 0
for m in web workspace; do
  A=$(kit_copy "def-$m" "$m") || exit 2
  P="$WORK/r/$m-committed"
  render2 "$A" "$P"
  set_note "$A" "$m" "$KEY_OUT" || exit 2
  render2 "$A" "$WORK/r/$m-absent"
  size_line "R5 ($m, the key left out)" "$WORK/r/$m-absent-plan.md" "$WORK/r/$m-absent-rules.md" "$D_NOTE"
  set_note "$A" "$m" "$D_NOTE" || exit 2
  render2 "$A" "$WORK/r/$m-explicit"
  size_line "R5 ($m, the default written out)" "$WORK/r/$m-explicit-plan.md" "$WORK/r/$m-explicit-rules.md" "$D_NOTE"
  same_file "R6 ($m): the key left out renders the planner the default written out renders" "$WORK/r/$m-absent-plan.md" "$WORK/r/$m-explicit-plan.md"
  same_file "R5 ($m): the key left out renders WORKFLOW-RULES the default written out renders" "$WORK/r/$m-absent-rules.md" "$WORK/r/$m-explicit-rules.md"
  render_to "$A" "$P07" "$WORK/r/$m-070.md"; code "render the 0.7.0 planner ($m)" 0
  same_file "R6 ($m): at the default, the planner renders as the 0.7.0 planner, byte for byte" "$WORK/r/$m-explicit-plan.md" "$WORK/r/$m-070.md"
  # The property renders both templates in one call: that is the two renders, one after the other.
  render_to "$A" "$ALL" "$WORK/r/$m-all.md"; code "render both templates as one ($m)" 0
  { cat "$WORK/r/$m-explicit-plan.md"; printf '%s\n' "$MARK"; cat "$WORK/r/$m-explicit-rules.md"; } > "$WORK/r/$m-all-wanted.md"
  same_file "fixture ($m): both templates rendered as one equal the two renders" "$WORK/r/$m-all.md" "$WORK/r/$m-all-wanted.md"
done
# The workspace mock doesn't set the key: its planner is the default's, byte for byte, and 0.7.0's.
size_line "R5 (workspace as committed)" "$WORK/r/workspace-committed-plan.md" "$WORK/r/workspace-committed-rules.md" "$D_NOTE"
same_file "R6 (workspace as committed): the planner equals the render with the key written out at its default" \
  "$WORK/r/workspace-committed-plan.md" "$WORK/r/workspace-explicit-plan.md"
same_file "R6 (workspace as committed): the planner equals the 0.7.0 planner's render" \
  "$WORK/r/workspace-committed-plan.md" "$WORK/r/workspace-070.md"
same_file "R5 (workspace as committed): WORKFLOW-RULES equals the render with the key written out at its default" \
  "$WORK/r/workspace-committed-rules.md" "$WORK/r/workspace-explicit-rules.md"
# The web mock states its stricter rule.
size_line "R5 (web as committed)" "$WORK/r/web-committed-plan.md" "$WORK/r/web-committed-rules.md" "$W_NOTE"
got=$(lines_eq "$WORK/r/web-committed-plan.md" "- $D_NOTE.")
eq "R5 (web as committed): no default size line in the planner" "$got" 0
got=$(count_of "$(<"$WORK/r/web-committed-rules.md")" "Small tasks ($D_NOTE)")
eq "R5 (web as committed): no default Small tasks in WORKFLOW-RULES" "$got" 0
D=$(<"$WORK/r/web-explicit-plan.md")
E=${D/$'\n'"- $D_NOTE."$'\n'/$'\n'"- $W_NOTE."$'\n'}
R=$(<"$WORK/r/web-committed-plan.md")
eq "R5 (web as committed): the planner is the default render with the size line replaced" "$R" "$E"
for m in web workspace; do
  out=$(<"$WORK/r/$m-committed-plan.md"); hasntf "R5 ($m): no template key left in the planner" "{{$KEY}}"
  out=$(<"$WORK/r/$m-committed-rules.md"); hasntf "R5 ($m): no template key left in WORKFLOW-RULES" "{{$KEY}}"
done

# ---- R1, R2, R8-R11: the pinned text --------------------------------------------------------------------------------
flat() { tr '[:space:]' ' ' | tr -s ' '; }   # whitespace (line breaks included) as single spaces
part() {  # part <file> <first-line ERE> <end-line ERE>: the lines from the first to before the end, flattened
  sed -n "/$2/,/$3/p" "$1" | sed '$d' | flat
}
for m in web workspace; do
  A="$WORK/kits/def-$m/kit/adapter.conf"
  kit_copy "def-$m" "$m" >/dev/null || exit 2   # back to the mock as committed
  for t in agents/implementer.md agents/reviewer.md skills/hawthorne/SKILL.md skills/moab/SKILL.md skills/ship/SKILL.md; do
    n=${t//\//-}
    render_to "$A" "$CORE/$t" "$WORK/r/$m-$n"; code "render $t ($m)" 0
  done
  # R1: the implementer.
  out=$(flat < "$WORK/r/$m-agents-implementer.md")
  hasf "R1 ($m): the least code" '- Write the least code that does the task.'
  hasf "R1 ($m): what already exists first" "Before adding anything, use what the repo, the language's standard library or the platform already has."
  hasf "R1 ($m): nothing the task doesn't ask for" "No abstraction, option or config the task doesn't ask for, and no new dependency unless the spec gives the reason."
  hasf "R1 ($m): delete what is left unused" 'Delete what your change leaves unused.'
  hasf "R1 ($m): never cut the safety code" 'Never cut validation, security, accessibility or error handling to save lines.'
  hasf "R1 ($m): comments follow CORE-RULES" '- Comments say why, not what (CORE-RULES.md, Code comments).'
  # R2: the reviewer's step 6 exception and step 7 line.
  R2F="$WORK/r/$m-agents-reviewer.md"
  out=$(part "$R2F" '^6\. ' '^7\. ')
  hasf "R2 ($m): step 6 has the bloat exception" "Bloat is the one exception: code the branch adds that repeats what the repo, the language's standard library or the platform already has, that nothing uses, or that the spec didn't ask for."
  hasf "R2 ($m): step 6 reports bloat as advisory, never changing the verdict" 'Report it as advisory, with no repro; it never changes the verdict.'
  out=$(part "$R2F" '^7\. ' '^8\. ')
  hasf "R2 ($m): step 7 has the advisory line" '- `- [advisory]` lines (bloat only): file:line, and what to reuse or remove'
  hasf "R2 ($m): step 7 maps it to status advisory in the JSON" 'An `[advisory]` line is a finding with `status` `advisory`.'
  hasf "R2 ($m): step 7 keeps the JSON kind" '(`kind` `review`).'
  # R8: the reviewer's step 9.
  out=$(sed -n '/^9\. /,$p' "$R2F" | flat)
  hasf "R8 ($m): step 9 says a backlog entry is not a brief" "9. Anything you found that this branch won't fix is a backlog entry, not a brief (CORE-RULES.md, Backlog):"
  hasf "R8 ($m): step 9 names what goes there" 'a `[dropped]` line that is real but out of scope, or a known limit.'
  hasf "R8 ($m): step 9 lists them under ## Backlog" 'List each under `## Backlog` at the end of the review file, as `- <kind>: <title>` (`follow-up`, `idea`, `kit-issue` or `limit`) with a line of detail.'
  hasf "R8 ($m): step 9 leaves filing to the lead" 'The lead files them with `kit-status backlog add`.'
  got=$(grep -c '^9\. ' "$R2F"); eq "R8 ($m): one step 9" "$got" 1
  # R9: the Hawthorne lead.
  out=$(sed -n "/^Anything else in a subagent's output/,/^\$/p" "$WORK/r/$m-skills-hawthorne-SKILL.md" | flat)
  hasf "R9 ($m): a backlog entry is not a question" "A backlog entry is not a question: a review's \`## Backlog\` line, a confirmed finding the fix round leaves unfixed, an entry an agent lists in its final message."
  hasf "R9 ($m): file it" 'File each with `kit-status backlog add` (CORE-RULES.md, Backlog).'
  hasf "R9 ($m): when the run refuses, Known limits" "If the run refuses that, list it under Known limits in the spec's \`release-notes.md\` and in its evidence file; the check-in files it."
  # R10: the Moab check-in's step 3.
  out=$(part "$WORK/r/$m-skills-moab-SKILL.md" '^3\. \*\*Morning actions' '^4\. ')
  hasf "R10 ($m): the check-in reads Filed for later" 'Then the backlog: **Filed for later** shows what the night filed.'
  hasf "R10 ($m): the check-in files what the night couldn't" "File what it listed but couldn't (a review's \`## Backlog\`, release-notes.md's Known limits, an exit criterion's note) with \`kit-status backlog add\`."
  # R11: the ship skill's review step.
  out=$(part "$WORK/r/$m-skills-ship-SKILL.md" '^8\. \*\*Review' '^9\. ')
  hasf "R11 ($m): advisories go to an implementer only when small and inside the task" '`[advisory]` (bloat) lines go to the implementer when the fix is small and inside the task'"'"'s files; otherwise leave them.'
  hasf "R11 ($m): backlog lines and unfixed findings are filed" 'File each `## Backlog` line and each confirmed finding left unfixed with `kit-status backlog add` (CORE-RULES.md, Backlog).'
done

# ---- R12: a workspace's second opinion, in the docs ------------------------------------------------------------------
r12_row() {  # r12_row <label> <file> <row prefix>
  local row n
  row=$(grep -F -- "$3" "$2")
  n=$(grep -cF -- "$3" "$2")
  eq "R12 ($1): one row" "$n" 1
  out=$row
  hasf "R12 ($1): names <repo>" '<repo>'
  hasf "R12 ($1): gives the workspace example" 'codex -C <repo> review --base <base>'
  hasf "R12 ($1): names the allow rule's shape" 'codex -C * review *'
  if grep -qi 'workspace' <<<"$row"; then ok; else bad "R12 ($1): says it is for a multi-repo workspace"; fi
}
r12_row "ADAPTER.md, the SECOND_OPINION_CMD row" "$CORE/ADAPTER.md" '| `SECOND_OPINION_CMD` |'
r12_row "MIGRATION.md, the 0.8.0 SECOND_OPINION_CMD row" "$CORE/MIGRATION.md" '| `SECOND_OPINION_CMD` (0.8.0) |'

# ---- R7: kit-info health ------------------------------------------------------------------------------------------
ki_health() {  # ki_health <adapter.conf>: $out and $rc
  out=$(KIT_ADAPTER="$1" "$KI" health "$NV" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health (%s)\nexit %s\n%s\n' "$1" "$rc" "$out"; fi
  return 0
}
no_key_line() { hasnt "$1: no line naming $KEY" "$KEY"; }
# health_bad <label> <mock> <adapter.conf> <value>: one FAIL line naming the key, exit 1, and the valid output ($V)
# otherwise.
health_bad() {
  local label=$1 m=$2 A=$3 lines rest h
  set_note "$A" "$m" "$4" || exit 2
  ki_health "$A"; h=$out   # eq overwrites $out when it fails, so each check starts from h
  code "R7 ($m, $label): health exits 1" 1
  lines=$(grep -c "^FAIL adapter $KEY" <<<"$h")
  eq "R7 ($m, $label): exactly one FAIL adapter $KEY line" "$lines" 1
  lines=$(grep -c "$KEY" <<<"$h")
  eq "R7 ($m, $label): no other line names the key" "$lines" 1
  out=$h; has "R7 ($m, $label): the FAIL line names the key and says why" "^FAIL adapter ${KEY}[ :=,].*[[:alnum:]]"
  out=$h; hasnt "R7 ($m, $label): no PASS line for the key" "^PASS .*$KEY"
  rest=$(grep -v "^FAIL adapter $KEY" <<<"$h")
  eq "R7 ($m, $label): otherwise the valid output, line for line" "$rest" "$V"
}
for m in web workspace; do
  A=$(kit_copy "health-$m" "$m") || exit 2
  ki_health "$A"; C_OUT=$out; C_RC=$rc
  no_key_line "R7 ($m as committed)"
  code "R7 ($m as committed): health exits 0" 0
  set_note "$A" "$m" "$D_NOTE" || exit 2
  ki_health "$A"; V=$out; RV=$rc
  no_key_line "R7 ($m, the default written out)"
  eq "R7 ($m, the default written out): the committed adapter's output" "$V" "$C_OUT"
  eq "R7 ($m, the default written out): the committed adapter's exit" "$RV" "$C_RC"
  set_note "$A" "$m" "$KEY_OUT" || exit 2
  ki_health "$A"; no_key_line "R7 ($m, the key left out)"; eq "R7 ($m, the key left out): the same output" "$out" "$V"
  code "R7 ($m, the key left out): the same exit" "$RV"
  set_note "$A" "$m" "$W_NOTE" || exit 2
  ki_health "$A"; no_key_line "R7 ($m, the web mock's value)"; eq "R7 ($m, the web mock's value): the same output" "$out" "$V"
  code "R7 ($m, the web mock's value): the same exit" "$RV"

  health_bad 'empty' "$m" "$A" ''
  health_bad 'empty, written as ""' "$m" "$A" '""'
  health_bad '{{ in the middle' "$m" "$A" '~200 {{ changed lines per task'
  health_bad '{{ at the start' "$m" "$A" '{{ lines per task'
  health_bad 'a backtick pair' "$m" "$A" '~200 `changed` lines per task'
  health_bad 'one backtick at the end' "$m" "$A" '~200 changed lines per task`'
done

# ---- R14: the property --------------------------------------------------------------------------------------------
SEED=${LEAN_KEYS_SEED:-8085}
CASES=200
WORKERS=4
RANDOM=$SEED
ALPHA='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 ~-,.()'
EDGE=('~' '-' '.' ',' '(' ')' '()' 'a  b' '(~150) lines, - ok.' "$W_NOTE")   # short and punctuation-only values first
: > "$WORK/prop/cases.tsv"
i=0
while (( i < CASES )); do
  if (( i < ${#EDGE[@]} )); then v=${EDGE[i]}
  else
    n=$((RANDOM % 48 + 1)) v=""
    while (( n-- > 0 )); do v+=${ALPHA:RANDOM % ${#ALPHA}:1}; done
    [[ "$v" != ' '* && "$v" != *' ' ]] || continue   # the adapter's parser trims these; the property is about the value
  fi
  if (( i % 2 )); then m=workspace; else m=web; fi
  printf '%s\t%s\t%s\n' "$i" "$m" "$v" >> "$WORK/prop/cases.tsv"
  i=$((i + 1))
done
got=$(grep -c '' "$WORK/prop/cases.tsv"); eq "R14: $CASES cases generated (seed $SEED)" "$got" "$CASES"

prop_worker() {  # prop_worker <w>: the cases whose number % WORKERS is w; one 'ok <i>' or 'bad <i> <why>' line each
  local w=$1 m i v A D E R RP RR n ho hr
  local -A CONF=() DEF=() HOUT=() HRC=()
  for m in web workspace; do
    CONF[$m]=$(kit_copy "prop-$w-$m" "$m") || { echo "bad -1 worker $w: no kit copy"; return 0; }
    set_note "${CONF[$m]}" "$m" "$D_NOTE" || { echo "bad -1 worker $w: no adapter"; return 0; }
    KIT_ADAPTER="${CONF[$m]}" "$KI" render "$PLAN" "$WORK/prop/def-$w-$m.md" 2>/dev/null </dev/null || { echo "bad -1 worker $w: the default render failed"; return 0; }
    DEF[$m]=$(<"$WORK/prop/def-$w-$m.md")
    HOUT[$m]=$(KIT_ADAPTER="${CONF[$m]}" "$KI" health "$NV" 2>&1 </dev/null); HRC[$m]=$?
  done
  while IFS=$'\t' read -r i m v; do
    (( i % WORKERS == w )) || continue
    A=${CONF[$m]}
    set_note "$A" "$m" "$v" || { echo "bad $i could not write the adapter"; continue; }
    if ! KIT_ADAPTER="$A" "$KI" render "$ALL" "$WORK/prop/case-$i.md" 2>"$WORK/prop/case-$i.err" </dev/null; then
      echo "bad $i the render exited non-zero: $(head -n 2 "$WORK/prop/case-$i.err")"; continue
    fi
    R=$(<"$WORK/prop/case-$i.md")
    RP=${R%%$'\n'"$MARK"$'\n'*}; RR=${R#*$'\n'"$MARK"$'\n'}
    if [[ "$RP" == "$R" || "$RR" == "$R" ]]; then echo "bad $i the render has no marker line"; continue; fi
    n=$(grep -cxF -- "- $v." <<<"$RP")
    [[ "$n" == 1 ]] || { echo "bad $i the planner has $n lines '- $v.', not 1"; continue; }
    D=${DEF[$m]}
    E=${D/$'\n'"- $D_NOTE."$'\n'/$'\n'"- $v."$'\n'}
    if [[ "$RP" != "$E" ]]; then
      printf '%s\n' "$E" > "$WORK/prop/case-$i.wanted"; printf '%s\n' "$RP" > "$WORK/prop/case-$i.plan"
      echo "bad $i the planner isn't the default render with the size line replaced"; continue
    fi
    n=$(count_of "$RR" "Small tasks ($v)")
    [[ "$n" == 1 ]] || { echo "bad $i WORKFLOW-RULES holds 'Small tasks ($v)' $n times, not once"; continue; }
    ho=$(KIT_ADAPTER="$A" "$KI" health "$NV" 2>&1 </dev/null); hr=$?
    if grep -q "$KEY" <<<"$ho"; then echo "bad $i health names the key: $(grep "$KEY" <<<"$ho" | head -n 2 | tr '\n' ' ')"; continue; fi
    [[ "$hr" == "${HRC[$m]}" ]] || { echo "bad $i health exits $hr, not ${HRC[$m]} as at the default"; continue; }
    [[ "$ho" == "${HOUT[$m]}" ]] || { echo "bad $i health prints other than at the default"; continue; }
    echo "ok $i"
  done < "$WORK/prop/cases.tsv"
}
for (( w = 0; w < WORKERS; w++ )); do prop_worker "$w" > "$WORK/prop/res-$w" 2>&1 & done
wait
cat "$WORK"/prop/res-[0-9]* > "$WORK/prop/results" || exit 2
got=$(grep -c '^ok [0-9]' "$WORK/prop/results"); n_bad=$(grep -c '^bad ' "$WORK/prop/results")
eq "R14: every one of the $CASES cases reported (seed $SEED)" "$((got + n_bad))" "$CASES"
if (( got == CASES && n_bad == 0 )); then ok; else
  shown=0
  while IFS= read -r line; do
    [[ "$line" == bad* ]] || continue
    shown=$((shown + 1)); (( shown <= 5 )) || continue
    i=${line#bad }; i=${i%% *}
    out="case: $(grep "^$i"$'\t' "$WORK/prop/cases.tsv" | cut -f2- | sed 's/\t/ | /g')"
    if [[ -f "$WORK/prop/case-$i.wanted" ]]; then out+=$'\n'$(diff "$WORK/prop/case-$i.wanted" "$WORK/prop/case-$i.plan" | head -n 12); fi
    bad "R14 [PROPERTY] seed $SEED (LEAN_KEYS_SEED=$SEED reruns it): $line"
  done < "$WORK/prop/results"
  out="$n_bad of $CASES cases failed"; bad "R14 [PROPERTY] seed $SEED: one size line with the value, the rest the default render, one Small tasks, no health line"
fi

finish
