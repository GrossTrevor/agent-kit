#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# capability-slots T5 (R4, R20-R26, R31 for reporting; D-1 A): the slot lines in `agent-verify diff`, `full` and
# `paths`, and none in `fast`. Every run calls the core's driver by path ("$CORE/bin/agent-verify") in scratch git
# repos under $WORK, with stdin from /dev/null. Kits: copies of the mocks' kit/ without their E2E_FRAMEWORK,
# E2E_FRAMEWORK_DIRS (and, for the web mock, VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS) lines, plus exactly what a
# case needs. The web repo's committed config sets EXTRA_FAST_CMD (a stub printing test evidence), so the stack slot is
# filled from the repo and e2e is the only slot whose state changes from case to case.
#
# The contract this pins (the wording around it is the implementer's):
#   diff     a `### Capability slots` list under `## Needs attention`, one line per slot that is required and unfilled,
#            invalid, or filled from the environment or a local file. Each line's text, without list markup (`- `,
#            `**`, backticks), starts "<id>: ". e2e unfilled starts exactly "e2e: no framework chosen". The stdout summary
#            repeats the lines without markup. Only invalid lines count toward "N needing attention", and they make the
#            level RISK. Unfilled, environment and local leave the first line, level and count as a committed choice's.
#   full     before the summary: a line "needs attention:", then each slot line as "  ! <line>". The summary stays the
#            last line, matches the default VERIFY_PASS_REGEX, and the stamp is written. An invalid slot is a step
#            "slots valid" that FAILs (naming the file and the key), and no stamp is written. A valid config adds no
#            step: unfilled and declined print the same summary line.
#   R25      an environment or local choice's line names E2E_FRAMEWORK, where it came from (the environment, or the
#            local file) and the committed config file. A choice in the committed config is never "environment".
#   fast     output (step timings stripped) identical across unfilled, invalid, declined, filled from the repo and
#            filled from the environment; every one passes.
#   paths    the slots: block keeps its four lines first, then one line per registry slot (registry order), each
#            "<id>: <state> ..." with the value and source.
#   R31      the workspace mock: one e2e line for the workspace in diff's report, its summary and paths, not one a repo.
# Synthetic data only. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
# lib.sh's eq, except that a failure leaves $out as it was, for the checks after it
eq() { if [[ "$2" == "$3" ]]; then ok; else local o=$out; out="got: $2"$'\n'"wanted: $3"; bad "$1"; out=$o; fi; }
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD PROTECTED_TESTS ENV_FALLBACK_FROM VERIFY_STACKS VERIFY_GRAPHS \
  FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES REQUIRED_TOOLS VERIFY_STAMP E2E_CMD E2E_COMPOSE E2E_FILTER \
  FORMAL_MODEL E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_NONE_REASON E2E_EVIDENCE_REGEX KIT_CREDENTIALS \
  GUARD_PROD_RULES GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS

# ---- Stubs: the only test command fast and full run --------------------------------------------------------------------
printf '#!/usr/bin/env bash\necho "vstub ok: 3 passed"\n' > "$WORK/bin/vstub"
chmod +x "$WORK/bin/vstub"

# ---- Pin the mock lines this test depends on --------------------------------------------------------------------------
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"; WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for l in 'VERIFY_STAMP=.agent/verify-stamp' 'REPO_CONFIG=.kit/mock.conf' 'REPO_CONFIG=.agent/mock.local.conf' \
  'ENABLE_MARKER=.kit/mock.conf'; do
  c=$(grep -cxF -- "$l" "$WEB_A"); eq "the web mock has the line $l" "$c" 1
done
c=$(grep -cE '^LABEL=' "$CORE/tests/mocks/web/kit/e2e/mockwright.conf"); eq "the web mock ships the mockwright framework" "$c" 1
for l in 'ENABLE_MARKER=.wskit/kit.conf' 'REPO_CONFIG=.wskit/kit.conf' 'WORKSPACE_REPOS=src/*' \
  'WORKSPACE_MODE=multi-repo-workspace'; do
  c=$(grep -cxF -- "$l" "$WS_A"); eq "the workspace mock has the line $l" "$c" 1
done

# ---- Kits ---------------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <mock> <name> <drop ERE> [<adapter line>...]: the mock's kit/ without the dropped lines, plus these
  local m=$1 d="$WORK/kits/$2/kit" drop=$3 l; shift 3
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE "$drop" "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
DROP_WEB='^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)='
K_WEB=$(mkkit web web "$DROP_WEB" 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e') || exit 2
K_KIT=$(mkkit web kitmw "$DROP_WEB" 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' 'E2E_FRAMEWORK=mockwright') || exit 2
K_WS=$(mkkit workspace ws '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)=') || exit 2

PASS_RE=$(KIT_ADAPTER="$K_WEB" "$CORE/bin/kit-info" get VERIFY_PASS_REGEX) || exit 2
eq "the kit leaves VERIFY_PASS_REGEX at the adapter's default" "$PASS_RE" 'VERIFY [a-z0-9]+: PASS'

# The registry's slot ids, in order, from the core's own lib/slots.sh (it defines arrays and functions only).
IDS=$(bash -c '. "$1/lib/slots.sh" && for r in "${KS_SLOTS[@]}"; do printf "%s\n" "${r%%|*}"; done' _ "$CORE") || exit 2
NIDS=$(grep -c . <<<"$IDS")
if (( NIDS > 0 )) && grep -qx e2e <<<"$IDS"; then ok; else out=$IDS; bad "precondition: the registry lists e2e"; fi

# ---- Helpers ------------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
ENVS=()
avk() {  # avk <adapter.conf> <dir> <mode>: the core's driver in <dir> with ENVS; $out without colours, $rc
  local k=$1 d=$2 raw; shift 2
  raw=$(cd "$d" && env "${ENVS[@]}" KIT_ADAPTER="$k" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify %s\nexit %s\n%s\n' "$d" "${ENVS[*]}" "$*" "$rc" "$out"; fi
  ENVS=()
  return 0
}
norm() {  # norm <text>: each line without list markup (a leading "- ", ** and backticks)
  sed -E 's/\*\*//g; s/`//g; s/^[[:space:]]*-[[:space:]]+//' <<<"$1"
}
na_sect() {  # na_sect <report>: NA, the lines under "## Needs attention" up to the next "## " heading
  NA=$(awk 'f && /^## / { exit } f { print } /^## Needs attention/ { f = 1 }' <<<"$1")
}
cs_sect() {  # cs_sect <text>: CS, the lines under "### Capability slots" up to the next heading, without markup
  local s
  s=$(awk 'f && /^#/ { exit } f && NF { print } /^### Capability slots[[:space:]]*$/ { f = 1 }' <<<"$1")
  CS=$(norm "$s")
}
cnt() { local n; n=$(grep -cE -- "$2" <<<"$1"); echo "${n:-0}"; }   # cnt <text> <ERE>: matching lines
ere_in() { if grep -qE -- "$3" <<<"$2"; then ok; else local o=$out; out="$2"$'\n'"(wanted /$3/)"; bad "$1"; out=$o; fi; }
ere_not() { if grep -qE -- "$3" <<<"$2"; then local o=$out; out="$2"$'\n'"(must not match /$3/)"; bad "$1"; out=$o; else ok; fi; }
cr_parse() {  # cr_parse: CR_LEVEL, CR_FILES, CR_N from $out's CHANGE REPORT line
  local re='^CHANGE REPORT: ([A-Z]+)  \(([0-9]+) files, ([0-9]+) needing attention\)'
  local l; l=$(grep -m1 -E '^CHANGE REPORT: ' <<<"$out")
  CR_LEVEL=""; CR_FILES=""; CR_N=""
  if [[ "$l" =~ $re ]]; then CR_LEVEL=${BASH_REMATCH[1]}; CR_FILES=${BASH_REMATCH[2]}; CR_N=${BASH_REMATCH[3]}; fi
}
report() { RPT=$(cat "$1/.agent/change-report.md" 2>/dev/null); }
diff_ok() {  # diff_ok <tag>: exit 0, one summary line, last
  code "$1: exit 0" 0
  eq "$1: one VERIFY line" "$(cnt "$out" '^VERIFY ')" 1
  has "$1: the summary line" '^VERIFY diff: report written'
}
last_line() { local l; l=$(grep -E . <<<"$1" | tail -n1); printf '%s' "$l"; }
lnum() { local n; n=$(grep -nE -m1 -- "$2" <<<"$1" | cut -d: -f1); echo "${n:-0}"; }   # lnum <text> <ERE>: first line no.
blk() {  # blk <header>: BLK, the indented lines right after the line "<header>:" in $out (up to the first unindented one)
  BLK=$(awk -v h="$1:" '
    found && /^[[:space:]]+[^[:space:]]/ { print; next }
    found { exit }
    { t = $0; sub(/[[:space:]]+$/, "", t); if (t == h) found = 1 }' <<<"$out")
}
untime() { sed -E 's/ [0-9]+s$//; s/[[:space:]]+$//' <<<"$1"; }   # step timings stripped

# =========================================================================================================================
# The web mock: a repo on a feature branch, with one committed change and its committed config always modified
R="$WORK/web"
new_git "$R" main || exit 2
mkdir -p "$R/.kit" "$R/lib"
printf '# synthetic repo config, as committed\n' > "$R/.kit/mock.conf"
git -C "$R" add -A && git -C "$R" commit -qm config || exit 2
git -C "$R" checkout -q -b feature || exit 2
printf 'synthetic_util() { :; }\n' > "$R/lib/util.sh"
git -C "$R" add -A && git -C "$R" commit -qm util || exit 2
STAMP="$R/.agent/verify-stamp"
CFG_BASE=('# synthetic repo config' 'EXTRA_FAST_CMD=vstub ok' 'SKIP="semgrep gitleaks values"')
cfg() {  # cfg [<line>...]: the committed config file holds the base lines and these; no local file
  local l
  : > "$R/.kit/mock.conf"
  for l in "${CFG_BASE[@]}" "$@"; do printf '%s\n' "$l" >> "$R/.kit/mock.conf"; done
  rm -f "$R/.agent/mock.local.conf"
}
cfg_local() { mkdir -p "$R/.agent" && printf '%s\n' "$@" > "$R/.agent/mock.local.conf"; }
REASON='synthetic repo without user journeys'

# ---- diff: a committed choice is the baseline -------------------------------------------------------------------------
T="diff, filled from the repo"
cfg 'E2E_FRAMEWORK=mockwright'
avk "$K_WEB" "$R" diff
diff_ok "$T"
cr_parse; B_LEVEL=$CR_LEVEL; B_N=$CR_N; B_FILES=$CR_FILES
report "$R"; B_FIRST=$(head -n1 <<<"$RPT")
if [[ -n "$B_LEVEL" && "$B_LEVEL" != RISK ]]; then ok; else bad "$T: precondition: a level below RISK (got '$B_LEVEL')"; fi
ere_not "$T: no Capability slots list" "$RPT" '^### Capability slots'
ere_not "$T: no slot line in the summary" "$out" '^(- )?(e2e|stack): '
ere_not "$T: a committed value never reads as the environment's" "$out$RPT" 'environment'

# ---- diff: unfilled (R4, R21, R22, the DoD line) ----------------------------------------------------------------------
T="diff, unfilled"
cfg
avk "$K_WEB" "$R" diff
diff_ok "$T"
cr_parse
eq "$T R22: the level is the committed choice's" "$CR_LEVEL" "$B_LEVEL"
eq "$T R22: the count is the committed choice's" "$CR_N" "$B_N"
eq "$T: the same changed files" "$CR_FILES" "$B_FILES"
report "$R"
eq "$T R22: the report's first line is the committed choice's" "$(head -n1 <<<"$RPT")" "$B_FIRST"
ere_in "$T: the report has ## Needs attention" "$RPT" '^## Needs attention'
na_sect "$RPT"
ere_in "$T: ### Capability slots is under ## Needs attention" "$NA" '^### Capability slots[[:space:]]*$'
cs_sect "$RPT"
eq "$T: one e2e line in the list" "$(cnt "$CS" '^e2e: ')" 1
ere_in "$T R21: the e2e line starts exactly 'e2e: no framework chosen'" "$CS" '^e2e: no framework chosen'
ere_not "$T: the stack slot (filled from the repo) has no line" "$CS" '^stack: '
eq "$T: the summary repeats the e2e line once" "$(cnt "$out" 'e2e: no framework chosen')" 1
ere_in "$T: the summary's line, without markup" "$out" '^(- )?e2e: no framework chosen'
hasnt "$T: no needs attention: block in diff (full only)" '^needs attention:'

# ---- diff: invalid (R20) ----------------------------------------------------------------------------------------------
T="diff, invalid"
cfg 'E2E_FRAMEWORK=custom'
avk "$K_WEB" "$R" diff
diff_ok "$T"
cr_parse
eq "$T R20: the level is RISK" "$CR_LEVEL" RISK
eq "$T R22: an invalid line counts once" "$CR_N" "$((B_N + 1))"
report "$R"
eq "$T: the report's first line" "$(head -n1 <<<"$RPT")" '# Change report: RISK'
na_sect "$RPT"
ere_in "$T: ### Capability slots is under ## Needs attention" "$NA" '^### Capability slots[[:space:]]*$'
cs_sect "$RPT"
eq "$T: one e2e line in the list" "$(cnt "$CS" '^e2e: ')" 1
ere_in "$T: the e2e line names the file and the key" "$CS" '^e2e: .*\.kit/mock\.conf.*E2E_CMD|^e2e: .*E2E_CMD.*\.kit/mock\.conf'
ere_in "$T: the summary names the file and the key" "$out" '^(- )?e2e: .*\.kit/mock\.conf.*E2E_CMD|^(- )?e2e: .*E2E_CMD.*\.kit/mock\.conf'

# ---- diff: the environment and a local file (R25) ---------------------------------------------------------------------
T="diff, from the environment"
cfg
ENVS=(E2E_FRAMEWORK=mockwright)
avk "$K_WEB" "$R" diff
diff_ok "$T"
cr_parse
eq "$T R22: the level is the committed choice's" "$CR_LEVEL" "$B_LEVEL"
eq "$T R22: the count is the committed choice's" "$CR_N" "$B_N"
report "$R"
eq "$T R22: the report's first line" "$(head -n1 <<<"$RPT")" "$B_FIRST"
na_sect "$RPT"
ere_in "$T: ### Capability slots is under ## Needs attention" "$NA" '^### Capability slots[[:space:]]*$'
cs_sect "$RPT"
eq "$T: one e2e line in the list" "$(cnt "$CS" '^e2e: ')" 1
ere_in "$T R25: the line names the key and the environment" "$CS" '^e2e: .*E2E_FRAMEWORK.*environment'
ere_in "$T R25: the line names the committed config" "$CS" '^e2e: .*\.kit/mock\.conf'
ere_not "$T: not the unfilled line" "$CS" 'no framework chosen'
ere_in "$T: the summary has the line" "$out" '^(- )?e2e: .*E2E_FRAMEWORK.*environment'

T="diff, from a local file"
cfg; cfg_local 'E2E_FRAMEWORK=mockwright'
avk "$K_WEB" "$R" diff
diff_ok "$T"
cr_parse
eq "$T R22: the level is the committed choice's" "$CR_LEVEL" "$B_LEVEL"
eq "$T R22: the count is the committed choice's" "$CR_N" "$B_N"
report "$R"
eq "$T R22: the report's first line" "$(head -n1 <<<"$RPT")" "$B_FIRST"
cs_sect "$RPT"
eq "$T: one e2e line in the list" "$(cnt "$CS" '^e2e: ')" 1
ere_in "$T R25: the line names the key and the local file" "$CS" '^e2e: .*E2E_FRAMEWORK.*\.agent/mock\.local\.conf'
ere_in "$T R25: the line names the committed config" "$CS" '^e2e: .*\.kit/mock\.conf'
ere_not "$T R25: a local file isn't the environment" "$CS" 'environment'
ere_in "$T: the summary has the line" "$out" '^(- )?e2e: .*E2E_FRAMEWORK.*\.agent/mock\.local\.conf'

# ---- diff: declined, and filled from the kit: no slot line ------------------------------------------------------------
T="diff, declined"
cfg 'E2E_FRAMEWORK=none' "E2E_NONE_REASON=$REASON"
avk "$K_WEB" "$R" diff
diff_ok "$T"
cr_parse
eq "$T: the level is the committed choice's" "$CR_LEVEL" "$B_LEVEL"
eq "$T: the count is the committed choice's" "$CR_N" "$B_N"
report "$R"
ere_not "$T: no Capability slots list" "$RPT" '^### Capability slots'
ere_not "$T: no slot line in the summary" "$out" '^(- )?(e2e|stack): '

T="diff, filled from the kit"
cfg
avk "$K_KIT" "$R" diff
diff_ok "$T"
cr_parse
eq "$T: the level is the committed choice's" "$CR_LEVEL" "$B_LEVEL"
eq "$T: the count is the committed choice's" "$CR_N" "$B_N"
report "$R"
ere_not "$T: no Capability slots list" "$RPT" '^### Capability slots'
ere_not "$T: no slot line in the summary" "$out" '^(- )?(e2e|stack): '

# ---- full (R23, R20, R25) ---------------------------------------------------------------------------------------------
full_pass() {  # full_pass <tag> <ERE of the attention line after "  ! ">: the block before the summary, the stamp
  local T=$1 n_na n_sum last
  code "$T: exit 0" 0
  eq "$T: one VERIFY line" "$(cnt "$out" '^VERIFY ')" 1
  last=$(last_line "$out")
  ere_in "$T R23: the summary is the last line and matches VERIFY_PASS_REGEX" "$last" "$PASS_RE"
  ere_in "$T: the summary's form" "$last" '^VERIFY full: PASS \([0-9]+ steps'
  n_na=$(lnum "$out" '^needs attention:$'); n_sum=$(lnum "$out" '^VERIFY full: ')
  if (( n_na > 0 && n_na < n_sum )); then ok; else bad "$T R23: a 'needs attention:' line before the summary"; fi
  ere_in "$T R23: the attention line" "$(tail -n +"$((n_na > 0 ? n_na : 1))" <<<"$out")" "^  ! $2"
  if [[ -f "$STAMP" ]]; then ok; else bad "$T R23: the stamp is written"; fi
}
T="full, unfilled"
cfg; rm -f "$STAMP"
avk "$K_WEB" "$R" full
full_pass "$T" 'e2e: no framework chosen'
eq "$T: the e2e line once" "$(cnt "$out" 'e2e: no framework chosen')" 1
U_SUM=$(grep -m1 -E '^VERIFY full: ' <<<"$out")

T="full, invalid"
cfg 'E2E_FRAMEWORK=custom'; rm -f "$STAMP"
avk "$K_WEB" "$R" full
code "$T R20: exit 1" 1
has "$T R20: FAILs at slots valid" '^VERIFY full: FAIL.*slots valid'
hasnt "$T: not a PASS" '^VERIFY full: PASS'
has "$T R20: names the file" '\.kit/mock\.conf'
has "$T R20: names the key" 'E2E_CMD'
if [[ -e "$STAMP" ]]; then bad "$T R20: no stamp is written"; else ok; fi

T="full, from the environment"
cfg; rm -f "$STAMP"
ENVS=(E2E_FRAMEWORK=mockwright)
avk "$K_WEB" "$R" full
full_pass "$T" 'e2e: .*E2E_FRAMEWORK.*environment'

T="full, from a local file"
cfg; cfg_local 'E2E_FRAMEWORK=mockwright'; rm -f "$STAMP"
avk "$K_WEB" "$R" full
full_pass "$T" 'e2e: .*E2E_FRAMEWORK.*\.agent/mock\.local\.conf'

T="full, declined"
cfg 'E2E_FRAMEWORK=none' "E2E_NONE_REASON=$REASON"; rm -f "$STAMP"
avk "$K_WEB" "$R" full
code "$T: exit 0" 0
hasnt "$T: no needs attention: block" '^needs attention:'
hasnt "$T: no e2e line" 'e2e: '
if [[ -f "$STAMP" ]]; then ok; else bad "$T: the stamp is written"; fi
eq "$T R23: a valid config adds no step: the summary is unfilled's" "$(grep -m1 -E '^VERIFY full: ' <<<"$out")" "$U_SUM"

# ---- fast never changes (R26) -----------------------------------------------------------------------------------------
cfg
avk "$K_WEB" "$R" fast   # once first, so a first run's notes don't count
fast_as() {  # fast_as <tag> <kit>: fast passes, prints no slot line, and its output (timings stripped) is unfilled's
  local T=$1
  avk "$2" "$R" fast
  code "$T R26: exit 0" 0
  has "$T R26: PASS" '^VERIFY fast: PASS'
  hasnt "$T R26: no slot line" 'needs attention:|Capability slots|no framework chosen|e2e: |slots valid'
  if [[ -z "${F_REF+x}" ]]; then F_REF=$(untime "$out"); ok
  else eq "$T R26: the output is unfilled's, timings stripped" "$(untime "$out")" "$F_REF"; fi
}
unset F_REF
cfg; fast_as "fast, unfilled" "$K_WEB"
cfg 'E2E_FRAMEWORK=custom'; fast_as "fast, invalid" "$K_WEB"
cfg 'E2E_FRAMEWORK=none' "E2E_NONE_REASON=$REASON"; fast_as "fast, declined" "$K_WEB"
cfg 'E2E_FRAMEWORK=mockwright'; fast_as "fast, filled from the repo" "$K_WEB"
cfg; ENVS=(E2E_FRAMEWORK=mockwright); fast_as "fast, from the environment" "$K_WEB"

# ---- paths (R24) --------------------------------------------------------------------------------------------------------
paths_block() {  # paths_block <tag>: the slots block's four lines first, then one line per registry slot, in order
  local T=$1 want got i id line
  code "$T: exit 0" 0
  blk slots
  want=$'VERIFY_STACKS\nFORMATTERS\nrule packs\nclient-exposed prefixes'
  got=$(head -n4 <<<"$BLK" | sed -E 's/^[[:space:]]+//; s/:.*//')
  eq "$T: the block's four lines come first" "$got" "$want"
  eq "$T R24: then one line per registry slot" "$(grep -c . <<<"$BLK")" "$((4 + NIDS))"
  i=5
  while IFS= read -r id; do
    line=$(sed -n "${i}p" <<<"$BLK")
    ere_in "$T R24: line $i is $id's, with its state" "$line" "^[[:space:]]+$id: (filled|declined|unfilled|invalid)"
    i=$((i + 1))
  done <<<"$IDS"
  SLOT_LINES=$(tail -n +5 <<<"$BLK")
}
T="paths, unfilled"
cfg
avk "$K_WEB" "$R" paths
paths_block "$T"
ere_in "$T R24: e2e is unfilled" "$SLOT_LINES" '^[[:space:]]+e2e: unfilled'
ere_in "$T R24: stack shows its value and source" "$SLOT_LINES" '^[[:space:]]+stack: filled .*vstub ok.*\.kit/mock\.conf'
ere_not "$T: nothing reads as the environment's" "$SLOT_LINES" 'environment'

T="paths, filled from the repo"
cfg 'E2E_FRAMEWORK=mockwright'
avk "$K_WEB" "$R" paths
paths_block "$T"
ere_in "$T R24: e2e's state, value and source" "$SLOT_LINES" '^[[:space:]]+e2e: filled mockwright .*repo.*\.kit/mock\.conf'

T="paths, from the environment"
cfg
ENVS=(E2E_FRAMEWORK=mockwright)
avk "$K_WEB" "$R" paths
paths_block "$T"
ere_in "$T R24: e2e's source is the environment" "$SLOT_LINES" '^[[:space:]]+e2e: filled mockwright .*environment'

# =========================================================================================================================
# The workspace mock (R31): two repos with changes; the e2e choice is the workspace root's, so one line for all of it
WS="$WORK/ws"
mkdir -p "$WS/.wskit"
printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
for p in pkga pkgb; do
  r="$WS/src/$p"
  mkdir -p "$r/src" || exit 2
  git init -q -b dev "$r" || exit 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  { git -C "$r" add -A && git -C "$r" commit -qm base && git -C "$r" checkout -q -b feature; } || exit 2
  printf 'export const more = 2;\n' > "$r/src/more.js"
done

T="workspace diff, unfilled"
avk "$K_WS" "$WS" diff
diff_ok "$T"
report "$WS"
eq "$T: the report has both repos' sections (precondition)" "$(cnt "$RPT" '^## src/pkg[ab] ')" 2
eq "$T R31: one Capability slots list" "$(cnt "$RPT" '^#+ Capability slots')" 1
eq "$T R31: one e2e line in the report" "$(cnt "$(norm "$RPT")" '^e2e: no framework chosen')" 1
eq "$T R31: one e2e line in the summary" "$(cnt "$out" 'e2e: no framework chosen')" 1

T="workspace paths, unfilled"
avk "$K_WS" "$WS" paths
code "$T: exit 0" 0
blk slots
eq "$T R31: one e2e line in the slots block" "$(cnt "$BLK" '^[[:space:]]+e2e: ')" 1
ere_in "$T: it's unfilled" "$BLK" '^[[:space:]]+e2e: unfilled'

finish
