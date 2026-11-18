#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal $(...) and backticks that must never run
# capability-slots T2 (R3, R13, R14, R15, R36, R37): the e2e slot's own state function and its framework files.
# lib/slots/e2e.sh defines ks_state_e2e <root>, which T1's ks_state dispatches to. It sets KS_STATE (filled, declined,
# unfilled or invalid), KS_VALUE, KS_SRC, KS_KEY, KS_MSG and KS_FIX, and validates E1-E7 (design §4.5). The framework
# files (<name>.conf in each E2E_FRAMEWORK_DIRS directory, a later one of the same name replacing an earlier one) are
# parsed, never sourced, with @KIT@ and @CORE@ expanded, into KS_FW_<field>[<name>]. The four core files must equal
# design §4.2's table, pinned below. Kits are built in $WORK from a copy of a mock's kit/, without its E2E lines, plus
# exactly what a case needs; the mocks as committed are checked on their own. Every probe runs in a subshell that
# loads its kit and sources lib/slots/e2e.sh there, so no framework file is read in this process. Synthetic data only.
# Needs no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Every key a slot reads, cleared: agent-verify exports the repo's config (EXTRA_FAST_CMD among it) to the tests it runs.
CLEAR=(E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD
  TEST_EVIDENCE_REGEX VERIFY_STACKS VERIFY_GRAPHS FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES GUARD_PROD_RULES
  GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS KIT_CREDENTIALS)
unset "${CLEAR[@]}"
cd "$WORK" || exit 2

E2E_LIB="$CORE/lib/slots/e2e.sh"
DROP='^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)='
DIRS_LINE='E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e'
FIELDS=(LABEL TOOL INSTALL SCRIPT CMD FILES EVIDENCE SURFACES TESTS)
REPO_RE='^repo:(.*/)?\.kit/mock\.conf$'; LOCAL_RE='^local:(.*/)?\.agent/mock\.local\.conf$'

# ---- Kits, roots and framework files ------------------------------------------------------------------------------
mkkit() {  # mkkit <dir> <mock> [<line>...]: tests/mocks/<mock>/kit copied to <dir>/kit, without its E2E lines, plus each <line>
  local d=$1 mock=$2 l; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$mock/kit" "$d/" || exit 2
  grep -vE "$DROP" "$CORE/tests/mocks/$mock/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
}
fwfile() {  # fwfile <kitdir> <file name> [<line>...]: writes <kitdir>/kit/e2e/<file name>, one <line> a line
  local d=$1/kit/e2e f=$2; shift 2
  mkdir -p "$d" || exit 2
  if (( $# )); then printf '%s\n' "$@" > "$d/$f"; else : > "$d/$f"; fi
}
mkroot() {  # mkroot <dir>: a git repo with both of the web mock's repo-config files, empty
  new_git "$1" >/dev/null 2>&1 || exit 2
  mkdir -p "$1/.kit" "$1/.agent" || exit 2
  : > "$1/.kit/mock.conf"; : > "$1/.agent/mock.local.conf"
}
cfg() {  # cfg <root> [<repo lines> [<local lines>]]: rewrites the root's repo config and local config
  printf '%b' "${2:-}" > "$1/.kit/mock.conf"; printf '%b' "${3:-}" > "$1/.agent/mock.local.conf"
}

# A framework file every check accepts, for the cases that change one thing in it.
OK_FW=('# a comment, and a blank line, as in adapter.conf' '' LABEL=Okwright TOOL=okwright 'INSTALL=nothing to install'
  'CMD=okwright run' 'FILES=e2e/*.ok' 'EVIDENCE=^ok [1-9]' SURFACES=cli 'TESTS=one ok file a journey')
without() {  # without <KEY>: OK_FW without its <KEY>= line, into FW
  local l; FW=()
  for l in "${OK_FW[@]}"; do [[ "$l" == "$1="* ]] || FW+=("$l"); done
}

# ---- The libraries: adapter, common and slots here; lib/slots/e2e.sh only inside each probe ------------------------
K_BASE="$WORK/kbase"; mkkit "$K_BASE" web
export KIT_ADAPTER="$K_BASE/kit/adapter.conf"
# shellcheck source=../lib/adapter.sh
. "$CORE/lib/adapter.sh" || exit 2
# shellcheck source=../lib/common.sh
. "$CORE/lib/common.sh" || exit 2
# shellcheck source=../lib/slots.sh
. "$CORE/lib/slots.sh" || exit 2

PROBE_FW=""  # framework names whose KS_FW_<field> values a probe prints
probe() {  # probe <kitdir> <root> [VAR=value...]: the e2e slot of <root> under <kitdir>'s adapter, with each VAR
  # exported. Only ever run as $(probe ...), so all of it happens in a subshell. Prints RC=, STATE=, VALUE=, SRC=, KEY=,
  # MSG=, FIX=, then FW_<name>_<field>= for each name in PROBE_FW, then ATT=<line> for each ks_attention line.
  local kit=$1 root=$2 a r f n ref l; shift 2
  {
    for a in "$@"; do export "${a%%=*}=${a#*=}"; done
    export KIT_ADAPTER="$kit/kit/adapter.conf"; ka_load
    # shellcheck source=/dev/null
    if [[ -f "$E2E_LIB" ]]; then . "$E2E_LIB" || exit 9; fi
    KS_STATE="<unset>"; KS_VALUE="<unset>"; KS_SRC="<unset>"; KS_KEY="<unset>"; KS_MSG="<unset>"; KS_FIX="<unset>"
    ks_state "$root" e2e >/dev/null 2>&1; r=$?
    printf 'RC=%s\nSTATE=%s\nVALUE=%s\nSRC=%s\nKEY=%s\nMSG=%s\nFIX=%s\n' "$r" "$KS_STATE" "$KS_VALUE" "$KS_SRC" \
      "$KS_KEY" "$KS_MSG" "$KS_FIX"
    [[ -z "$PROBE_FW" ]] || for f in "${FIELDS[@]}"; do  # each KS_FW_<field> must be an associative array
      [[ "$(declare -p "KS_FW_$f" 2>/dev/null)" == "declare -A"* ]] || { printf 'NOFW_%s=1\n' "$f"; continue; }
      for n in $PROBE_FW; do ref="KS_FW_${f}[$n]"; printf 'FW_%s_%s=%s\n' "$n" "$f" "${!ref:-}"; done
    done
    ks_attention "$root" > "$WORK/att.$BASHPID" 2>/dev/null
    while IFS= read -r l; do printf 'ATT=%s\n' "$l"; done < "$WORK/att.$BASHPID"
  }
}
declare -A P=()
parse() {  # parse: reads $res into P[<NAME>] (the first NAME= line of each) and P[ATT] (the e2e attention lines)
  local l
  P=([ATT]="")
  while IFS= read -r l; do
    if [[ "$l" == ATT=e2e:* ]]; then P[ATT]+="${P[ATT]:+$'\n'}${l#ATT=}"
    elif [[ "$l" == [A-Z]*=* && -z "${P[${l%%=*}]+set}" ]]; then P[${l%%=*}]=${l#*=}; fi
  done <<<"$res"
}
got() { printf '%s' "${P[$1]:-}"; }  # got <NAME>: a value parse read
pr() { res=$(probe "$@"); parse; }  # pr <probe args>: probe, then parse
e2e_att() { printf '%s' "${P[ATT]}"; }  # the e2e attention line(s)
msg() { local m=${P[MSG]:-}; printf '%s' "${m#e2e: }"; }  # KS_MSG, with or without design §4.5's "e2e: " prefix
show() { out=$res; }  # for bad(): the whole probe output

# ---- Sourcing lib/slots/e2e.sh -------------------------------------------------------------------------------------
[[ -f "$E2E_LIB" ]] && ok || { out="no $E2E_LIB"; bad "lib/slots/e2e.sh exists"; }
# shellcheck source=/dev/null
res=$( ka_load; . "$E2E_LIB" > "$WORK/source.out" 2>&1; echo "rc=$?"; cat "$WORK/source.out"; declare -F ks_state_e2e )
eq "sourcing lib/slots/e2e.sh succeeds, prints nothing and defines ks_state_e2e" "$res" "rc=0"$'\n'"ks_state_e2e"

# ---- R14: the four core framework files, equal to design §4.2's table ----------------------------------------------
for n in playwright hurl bats maestro; do
  [[ -f "$CORE/lib/slots/e2e/$n.conf" ]] && ok || { out=""; bad "lib/slots/e2e/$n.conf exists"; }
done
declare -A WANT=(
  [playwright.TOOL]='npx'
  [playwright.INSTALL]='npm i -D @playwright/test, then npx playwright install chromium'
  [playwright.SCRIPT]='test:e2e'
  [playwright.CMD]='npx playwright test'
  [playwright.FILES]='playwright.config.*'
  [playwright.EVIDENCE]='[0-9]+ (passed|failed)'
  [playwright.SURFACES]='web-ui http-api'
  [playwright.TESTS]="Playwright tests (*.spec.ts) beside the repo's e2e tests: page for UI journeys, request for HTTP endpoints; start the servers they need, since a sandboxed command's localhost is its own"
  [hurl.TOOL]='hurl'
  [hurl.INSTALL]='install the hurl binary (one file, any OS)'
  [hurl.SCRIPT]=''
  [hurl.CMD]="hurl --test --glob 'e2e/**/*.hurl'"
  [hurl.FILES]='e2e/**/*.hurl'
  [hurl.EVIDENCE]='Executed files:[[:space:]]+[1-9]'
  [hurl.SURFACES]='http-api'
  [hurl.TESTS]='Hurl files (e2e/<journey>.hurl): requests with [Asserts], the base URL from a variable passed in E2E_CMD'
  [bats.TOOL]='bats'
  [bats.INSTALL]='install bats-core (package manager or npm i -D bats)'
  [bats.SCRIPT]=''
  [bats.CMD]='bats --tap -r e2e'
  [bats.FILES]='e2e/**/*.bats'
  [bats.EVIDENCE]='^1\.\.[1-9]'
  [bats.SURFACES]='cli'
  [bats.TESTS]='bats-core tests (e2e/<command>.bats) that run the CLI as a user would: run <cmd>, then assert $status and $output'
  [maestro.TOOL]='maestro'
  [maestro.INSTALL]='install the Maestro CLI; it needs a running emulator or device'
  [maestro.SCRIPT]=''
  [maestro.CMD]='maestro test .maestro/'
  [maestro.FILES]='.maestro/*.yaml .maestro/*.yml'
  [maestro.EVIDENCE]='\[Passed\]|[0-9]+/[0-9]+ Flows? Passed'
  [maestro.SURFACES]='mobile'
  [maestro.TESTS]="Maestro flows (.maestro/<journey>.yaml); they need an emulator, which a sandbox usually lacks, so say when they couldn't run"
)
K_CORE="$WORK/kcore"; mkkit "$K_CORE" web  # no E2E_FRAMEWORK_DIRS line: the core's directory only
R1="$WORK/r1"; mkroot "$R1"
for n in playwright hurl bats maestro; do
  cfg "$R1" "E2E_FRAMEWORK=$n\n"
  PROBE_FW=$n; pr "$K_CORE" "$R1"; PROBE_FW=""
  show; eq "E2E_FRAMEWORK=$n in the repo config: filled" "$(got STATE) $(got VALUE)" "filled $n"
  [[ -n "$(got "FW_${n}_LABEL")" ]] && ok || bad "$n.conf has a LABEL"
  for f in TOOL INSTALL SCRIPT CMD FILES EVIDENCE SURFACES TESTS; do
    v=$(got "FW_${n}_$f"); [[ $f == TESTS ]] && v=${v//\`/}  # design §5.1 prints TESTS without the table's code marks
    eq "$n.conf: $f is design §4.2's" "$v" "${WANT[$n.$f]}"
  done
done

# ---- The mocks as committed ----------------------------------------------------------------------------------------
lines=$(grep -E '^E2E_FRAMEWORK(_DIRS)?=' "$CORE/tests/mocks/web/kit/adapter.conf")
eq "the web mock adds its own framework directory and never sets E2E_FRAMEWORK" "$lines" "$DIRS_LINE"
lines=$(grep -E '^E2E_FRAMEWORK(_DIRS)?=' "$CORE/tests/mocks/workspace/kit/adapter.conf")
eq "the workspace mock sets E2E_FRAMEWORK=bats as its kit default" "$lines" "E2E_FRAMEWORK=bats"
M_WEB="$CORE/tests/mocks/web"; M_WS="$CORE/tests/mocks/workspace"
R2="$WORK/r2"; mkroot "$R2"
pr "$M_WEB" "$R2"; show
eq "the web mock as committed, nothing in the repo: unfilled" "$(got STATE)" "unfilled"
out=$(e2e_att); has "and it has an e2e attention line" '^e2e: '
cfg "$R2" 'E2E_FRAMEWORK=mockwright\n'
PROBE_FW=mockwright; pr "$M_WEB" "$R2"; PROBE_FW=""; show
eq "the web mock as committed knows mockwright, from its own e2e directory" "$(got STATE) $(got VALUE)" "filled mockwright"
out=$(got SRC); has "its source is the repo config" "$REPO_RE"
for pair in LABEL=Mockwright TOOL=mockwright 'CMD=mockwright run e2e' 'FILES=e2e/**/*.mock' \
  'EVIDENCE=^mockwright: [1-9][0-9]* passed' SURFACES=cli; do
  eq "mockwright.conf: ${pair%%=*}" "$(got "FW_mockwright_${pair%%=*}")" "${pair#*=}"
done
[[ -n "$(got FW_mockwright_INSTALL)" && -n "$(got FW_mockwright_TESTS)" ]] && ok || bad "mockwright.conf has INSTALL and TESTS"
cfg "$R2" 'E2E_FRAMEWORK=playwright\n'
pr "$M_WEB" "$R2"; show
eq "mockwright.conf is valid (E6): the web mock with playwright chosen is filled" "$(got STATE) $(got VALUE)" "filled playwright"
W="$WORK/ws"; new_git "$W" >/dev/null 2>&1 || exit 2
pr "$M_WS" "$W"; show
eq "the workspace mock as committed: filled bats, from the kit" "$(got STATE) $(got VALUE) $(got SRC)" "filled bats kit"
out=$(e2e_att); eq "and no e2e attention line" "$out" ""

# ---- R14: a kit adds frameworks, or replaces one by name, with @KIT@ and @CORE@ expanded ---------------------------
K_OVR="$WORK/kovr"; mkkit "$K_OVR" web "$DIRS_LINE"
fwfile "$K_OVR" playwright.conf LABEL=Kitwright TOOL=kitwright 'CMD=@KIT@/kit/kitwright run' 'EVIDENCE=^kit ok' \
  'TESTS=see @CORE@/lib/slots/e2e'
R3="$WORK/r3"; mkroot "$R3"; cfg "$R3" 'E2E_FRAMEWORK=playwright\n'
PROBE_FW="playwright hurl"; pr "$K_OVR" "$R3"; PROBE_FW=""; show
eq "a kit's playwright.conf: the slot is filled playwright" "$(got STATE) $(got VALUE)" "filled playwright"
eq "the kit's playwright.conf replaces the core's: its LABEL wins" "$(got FW_playwright_LABEL)" "Kitwright"
eq "and so does every other field it sets, @KIT@ expanded" "$(got FW_playwright_CMD)" "$(readlink -f "$K_OVR")/kit/kitwright run"
eq "@CORE@ is expanded too" "$(got FW_playwright_TESTS)" "see $CORE_HOME/lib/slots/e2e"
eq "a field the kit's file leaves out is empty, not the core's" "$(got FW_playwright_SCRIPT)" ""
eq "the core's other frameworks stay: hurl is still the core's" "$(got FW_hurl_CMD)" "${WANT[hurl.CMD]}"

# ---- R15: E1-E7, each invalid with design §4.5's message, naming the file to fix ----------------------------------
K_E="$WORK/ke"; mkkit "$K_E" web "$DIRS_LINE"
RE_="$WORK/re"; mkroot "$RE_"
invalid() {  # invalid <what> <wanted message>: the last probe gave invalid with that message
  show; eq "$1: invalid" "$(got STATE)" "invalid"
  eq "$1: the message" "$(msg)" "$2"
  out=$(e2e_att); has "$1: an e2e attention line" '^e2e: '
}
E1_TAIL="isn't a framework this kit knows ("
e1() {  # e1 <what> <file>: the last probe gave E1 for bogus in <file>, listing every known framework
  local m pre="E2E_FRAMEWORK=bogus in $2 $E1_TAIL" list w
  show; eq "$1: invalid" "$(got STATE)" "invalid"
  m=$(msg)
  [[ "$m" == "$pre"*")" ]] && ok || { out="got: $m"$'\n'"wanted: ${pre}<list>)"; bad "$1: the message"; }
  list=${m#"$pre"}; list=${list%)}
  for w in playwright hurl bats maestro mockwright; do
    [[ " ${list//[,|]/ } " == *" $w "* ]] && ok || { out="list: $list"; bad "$1: the list names $w"; }
  done
}
cfg "$RE_" 'E2E_FRAMEWORK=bogus\n'; pr "$K_E" "$RE_"; e1 "E1 in the repo config" ".kit/mock.conf"
cfg "$RE_" '' 'E2E_FRAMEWORK=bogus\n'; pr "$K_E" "$RE_"; e1 "E1 in the local config" ".agent/mock.local.conf"
cfg "$RE_"; pr "$K_E" "$RE_" E2E_FRAMEWORK=bogus; e1 "E1 in the environment" "the environment"
K_E1K="$WORK/ke1k"; mkkit "$K_E1K" web "$DIRS_LINE" E2E_FRAMEWORK=bogus
cfg "$RE_"; pr "$K_E1K" "$RE_"; e1 "E1 as the kit default" "kit/adapter.conf"

cfg "$RE_" 'E2E_FRAMEWORK=none\n'; pr "$K_E" "$RE_"
invalid "E2 in the repo config" "E2E_FRAMEWORK=none in .kit/mock.conf needs E2E_NONE_REASON (why this repo has no e2e)"
cfg "$RE_"; pr "$K_E" "$RE_" E2E_FRAMEWORK=none
invalid "E2 in the environment" "E2E_FRAMEWORK=none in the environment needs E2E_NONE_REASON (why this repo has no e2e)"

cfg "$RE_" '' 'E2E_FRAMEWORK=custom\n'; pr "$K_E" "$RE_"
invalid "E3 in the local config" "E2E_FRAMEWORK=custom in .agent/mock.local.conf needs E2E_CMD (the command that runs the e2e tests)"
cfg "$RE_" 'E2E_FRAMEWORK=custom\n'; pr "$K_E" "$RE_"
invalid "E3 in the repo config" "E2E_FRAMEWORK=custom in .kit/mock.conf needs E2E_CMD (the command that runs the e2e tests)"

cfg "$RE_" 'E2E_FRAMEWORK=none\nE2E_NONE_REASON=synthetic library, no journeys\nE2E_CMD=synthetic-e2e run\n'
pr "$K_E" "$RE_"
invalid "E4 in the repo config" "E2E_FRAMEWORK=none in .kit/mock.conf contradicts E2E_CMD; remove one"
cfg "$RE_" 'E2E_CMD=synthetic-e2e run\n'
pr "$K_E" "$RE_" E2E_FRAMEWORK=none 'E2E_NONE_REASON=synthetic library, no journeys'
invalid "E4 in the environment" "E2E_FRAMEWORK=none in the environment contradicts E2E_CMD; remove one"

cfg "$RE_" 'E2E_FRAMEWORK=playwright\nE2E_EVIDENCE_REGEX=(unclosed\n'; pr "$K_E" "$RE_"
invalid "E5 in the repo config" "E2E_EVIDENCE_REGEX in .kit/mock.conf isn't a valid ERE"
cfg "$RE_" 'E2E_FRAMEWORK=playwright\n' 'E2E_EVIDENCE_REGEX=(unclosed\n'; pr "$K_E" "$RE_"
invalid "E5 in the local config" "E2E_EVIDENCE_REGEX in .agent/mock.local.conf isn't a valid ERE"
cfg "$RE_" 'E2E_FRAMEWORK=playwright\n'; pr "$K_E" "$RE_" 'E2E_EVIDENCE_REGEX=(unclosed'
invalid "E5 in the environment" "E2E_EVIDENCE_REGEX in the environment isn't a valid ERE"
cfg "$RE_" 'E2E_FRAMEWORK=playwright\nE2E_EVIDENCE_REGEX=^synthetic: [0-9]+ ok\n'; pr "$K_E" "$RE_"; show
eq "an E2E_EVIDENCE_REGEX that compiles is no error" "$(got STATE) $(got VALUE)" "filled playwright"

for v in custom none; do
  K7="$WORK/ke7$v"; mkkit "$K7" web "$DIRS_LINE" "E2E_FRAMEWORK=$v"
  cfg "$RE_"; pr "$K7" "$RE_"
  invalid "E7: the kit default is $v" \
    "kit/adapter.conf sets E2E_FRAMEWORK=$v; custom and none are a repo's choice, with its own E2E_CMD or reason"
done

# ---- E6, each way: a malformed framework file makes the slot invalid, never drops a framework silently -------------
e6() {  # e6 <what> <file name> [<line>...]: a kit with that framework file; playwright chosen in the repo is invalid
  local what=$1 name=$2 k; shift 2
  N6=$((N6 + 1)); k="$WORK/k6-$N6"; mkkit "$k" web "$DIRS_LINE"
  fwfile "$k" "$name" "$@"
  pr "$k" "$R6"; show
  eq "E6, $what: invalid" "$(got STATE)" "invalid"
  out=$(msg); has "E6, $what: the message names the file" "^framework file (.*/)?kit/e2e/${name//./\\.}: [^ ]"
}
N6=0; R6="$WORK/r6"; mkroot "$R6"; cfg "$R6" 'E2E_FRAMEWORK=playwright\n'
# The controls: OK_FW, and OK_FW with SCRIPT in place of CMD, are valid.
K6="$WORK/k6ok"; mkkit "$K6" web "$DIRS_LINE"; fwfile "$K6" okwright.conf "${OK_FW[@]}"
without CMD; fwfile "$K6" scriptwright.conf "${FW[@]}" 'SCRIPT=test:e2e'
pr "$K6" "$R6"; show; eq "a well-formed kit file (comments and blank lines allowed) is no error" "$(got STATE)" "filled"
cfg "$R6" 'E2E_FRAMEWORK=okwright\n'; pr "$K6" "$R6"; show
eq "and the kit's framework can be chosen" "$(got STATE) $(got VALUE)" "filled okwright"
cfg "$R6" 'E2E_FRAMEWORK=scriptwright\n'; pr "$K6" "$R6"; show
eq "SCRIPT without CMD is enough" "$(got STATE) $(got VALUE)" "filled scriptwright"
cfg "$R6" 'E2E_FRAMEWORK=playwright\n'
e6 "a line that isn't KEY=value" broken.conf "${OK_FW[@]}" 'not a key value line'
without LABEL; e6 "no LABEL" broken.conf "${FW[@]}"
without EVIDENCE; e6 "no EVIDENCE" broken.conf "${FW[@]}"
without TESTS; e6 "no TESTS" broken.conf "${FW[@]}"
without CMD; e6 "neither SCRIPT nor CMD" broken.conf "${FW[@]}"
without EVIDENCE; e6 "an EVIDENCE that doesn't compile" broken.conf "${FW[@]}" 'EVIDENCE=(unclosed'
e6 "a file named custom.conf" custom.conf "${OK_FW[@]}"
e6 "a file named none.conf" none.conf "${OK_FW[@]}"
e6 "a file named Bad_Name.conf" Bad_Name.conf "${OK_FW[@]}"

# ---- Never sourced: a framework value that would run something is read back literally ------------------------------
K_SN="$WORK/ksn"; mkkit "$K_SN" web "$DIRS_LINE"
MK="$WORK/marker"
fwfile "$K_SN" sneaky.conf "LABEL=\$(touch $MK-label)" "TOOL=\`touch $MK-tool\`" "INSTALL=x; touch $MK-install" \
  'CMD=sneaky run' 'EVIDENCE=^ok' "TESTS=\$(touch $MK-tests)"
RS="$WORK/rs"; mkroot "$RS"; cfg "$RS" 'E2E_FRAMEWORK=sneaky\n'
PROBE_FW=sneaky; pr "$K_SN" "$RS"; PROBE_FW=""; show
eq "a framework file with \$(...) in its values: the slot is filled" "$(got STATE) $(got VALUE)" "filled sneaky"
left=$(compgen -G "$WORK/marker*" || true)
eq "nothing in it ran: no marker file" "$left" ""
eq "LABEL reads back literally" "$(got FW_sneaky_LABEL)" "\$(touch $MK-label)"
eq "TOOL reads back literally" "$(got FW_sneaky_TOOL)" "\`touch $MK-tool\`"
eq "INSTALL reads back literally" "$(got FW_sneaky_INSTALL)" "x; touch $MK-install"

# ---- E2E_NONE_REASON and E2E_CMD outside their own case ------------------------------------------------------------
R8="$WORK/r8"; mkroot "$R8"
cfg "$R8" 'E2E_FRAMEWORK=playwright\nE2E_NONE_REASON=left over from before\n'; pr "$K_E" "$R8"; show
eq "E2E_NONE_REASON with a framework other than none is no error" "$(got STATE) $(got VALUE)" "filled playwright"
cfg "$R8" 'E2E_CMD=synthetic-e2e run\n'; pr "$K_E" "$R8"; show
eq "unfilled, with E2E_CMD set" "$(got STATE)" "unfilled"
out=$(got FIX); has "the fix suggests E2E_FRAMEWORK=custom, since the command exists" 'E2E_FRAMEWORK=custom'
cfg "$R8"; pr "$K_E" "$R8"; show
eq "unfilled, with nothing set" "$(got STATE)" "unfilled"
out=$(got FIX); has "the fix names E2E_FRAMEWORK" 'E2E_FRAMEWORK'; hasnt "and doesn't suggest custom in particular" 'E2E_FRAMEWORK=custom'
pr "$K_E" "$R8" E2E_FRAMEWORK=playwright; show
eq "filled from the environment" "$(got STATE) $(got SRC) $(got KEY)" "filled environment E2E_FRAMEWORK"
out=$(e2e_att); has "R36: its attention line names the key and the environment" '^e2e:.*E2E_FRAMEWORK.*environment'
cfg "$R8" '' 'E2E_FRAMEWORK=hurl\n'; pr "$K_E" "$R8"; show
out=$(e2e_att); has "R36: filled from a local file, its attention line names the key and the file" \
  '^e2e:.*E2E_FRAMEWORK.*(local|mock\.local\.conf)'

# ---- [PROPERTY] R3, R36, R37: all 96 combinations, against the table this test computes -----------------------------
# E2E_FRAMEWORK ∈ {unset, playwright, mockwright, custom, none, bogus} × E2E_CMD set or not × E2E_NONE_REASON set or not
# × source ∈ {environment, local, repo, kit}. E2E_CMD and E2E_NONE_REASON sit in the source's layer, or in the repo
# config when the source is kit. Each case is run alone, then (when it sets a framework above the kit) again with
# every lower layer set to hurl, a valid framework of its own, which must change nothing.
KP="$WORK/kp"; mkkit "$KP" web "$DIRS_LINE"; cp "$KP/kit/adapter.conf" "$KP/kit/adapter.base" || exit 2
RP="$WORK/rp"; mkroot "$RP"
CMD_V='synthetic-e2e run'; WHY_V='synthetic library, no user journeys'
setup() {  # setup <fw> <cmd 0|1> <why 0|1> <src> <lower 0|1>: writes the kit and the root's files, and sets ENVS
  local fw=$1 cmd=$2 why=$3 src=$4 lower=$5 repo="" loc="" kitl="" extra="" at
  ENVS=()
  at=$src; [[ $src == kit ]] && at=repo
  (( cmd )) && extra+="E2E_CMD=$CMD_V"$'\n'
  (( why )) && extra+="E2E_NONE_REASON=$WHY_V"$'\n'
  case $at in
    environment) (( cmd )) && ENVS+=("E2E_CMD=$CMD_V"); (( why )) && ENVS+=("E2E_NONE_REASON=$WHY_V") ;;
    local) loc+=$extra ;;
    repo) repo+=$extra ;;
  esac
  if [[ $fw != unset ]]; then
    case $src in
      environment) ENVS+=("E2E_FRAMEWORK=$fw") ;;
      local) loc+="E2E_FRAMEWORK=$fw"$'\n' ;;
      repo) repo+="E2E_FRAMEWORK=$fw"$'\n' ;;
      kit) kitl="E2E_FRAMEWORK=$fw" ;;
    esac
  fi
  if (( lower )); then
    case $src in
      environment) loc="E2E_FRAMEWORK=hurl"$'\n'"$loc"; repo="E2E_FRAMEWORK=hurl"$'\n'"$repo"; kitl="E2E_FRAMEWORK=hurl" ;;
      local) repo="E2E_FRAMEWORK=hurl"$'\n'"$repo"; kitl="E2E_FRAMEWORK=hurl" ;;
      repo) kitl="E2E_FRAMEWORK=hurl" ;;
    esac
  fi
  printf '%s' "$repo" > "$RP/.kit/mock.conf"; printf '%s' "$loc" > "$RP/.agent/mock.local.conf"
  cp "$KP/kit/adapter.base" "$KP/kit/adapter.conf"; [[ -z "$kitl" ]] || printf '%s\n' "$kitl" >> "$KP/kit/adapter.conf"
}
expect() {  # expect <fw> <cmd> <why> <src>: sets X_STATE, X_VALUE, X_SRC (an ERE) and X_ATT (1 if an e2e attention line)
  local fw=$1 cmd=$2 why=$3 src=$4
  X_VALUE=$fw
  case $fw in
    unset) X_STATE=unfilled; X_VALUE="" ;;
    playwright | mockwright) X_STATE=filled ;;
    custom) if [[ $src == kit ]] || (( ! cmd )); then X_STATE=invalid; else X_STATE=filled; fi ;;
    none) if [[ $src == kit ]] || (( cmd || ! why )); then X_STATE=invalid; else X_STATE=declined; fi ;;
    *) X_STATE=invalid ;;
  esac
  case $src in
    environment) X_SRC='^environment$' ;; local) X_SRC=$LOCAL_RE ;; repo) X_SRC=$REPO_RE ;; kit) X_SRC='^kit$' ;;
  esac
  X_ATT=0
  [[ $X_STATE == unfilled || $X_STATE == invalid || $src == environment || $src == local ]] && X_ATT=1
}
e_one=""; e_att=""; e_prec=""; ncase=0; nprec=0
for fw in unset playwright mockwright custom none bogus; do
  for cmd in 0 1; do
    for why in 0 1; do
      for src in environment local repo kit; do
        ncase=$((ncase + 1)); tag="E2E_FRAMEWORK=$fw cmd=$cmd reason=$why source=$src"
        expect "$fw" "$cmd" "$why" "$src"
        setup "$fw" "$cmd" "$why" "$src" 0
        pr "$KP" "$RP" "${ENVS[@]}"
        st=${P[STATE]:-}; val=${P[VALUE]:-}; sr=${P[SRC]:-}; att=${P[ATT]}
        if [[ ! $st =~ ^(filled|declined|unfilled|invalid)$ || $st != "$X_STATE" ]]; then
          e_one+="$tag: state [$st], wanted $X_STATE"$'\n'
        elif [[ $st == filled || $st == declined ]] && [[ $val != "$X_VALUE" || ! $sr =~ $X_SRC ]]; then
          e_one+="$tag: $st [$val] from [$sr], wanted [$X_VALUE] from /$X_SRC/"$'\n'
        fi
        if (( X_ATT )) && [[ -z "$att" ]]; then e_att+="$tag ($st): no e2e attention line"$'\n'
        elif (( ! X_ATT )) && [[ -n "$att" ]]; then e_att+="$tag ($st): an e2e attention line: $att"$'\n'; fi
        if [[ $fw != unset && $src != kit ]]; then
          nprec=$((nprec + 1))
          setup "$fw" "$cmd" "$why" "$src" 1
          pr "$KP" "$RP" "${ENVS[@]}"
          st2=${P[STATE]:-}; val2=${P[VALUE]:-}; sr2=${P[SRC]:-}
          if [[ $st2 != "$X_STATE" ]]; then
            e_prec+="$tag, lower layers hurl: state [$st2], wanted $X_STATE"$'\n'
          elif [[ $st2 == filled || $st2 == declined ]] && [[ $val2 != "$X_VALUE" || ! $sr2 =~ $X_SRC ]]; then
            e_prec+="$tag, lower layers hurl: $st2 [$val2] from [$sr2], wanted [$X_VALUE] from /$X_SRC/"$'\n'
          fi
        fi
      done
    done
  done
done
eq "the property covers 96 combinations" "$ncase" 96
eq "and 60 of them again with every lower layer set" "$nprec" 60
out=$e_one; [[ -z "$e_one" ]] && ok || bad "R3: each combination is exactly one of filled, declined, unfilled, invalid, the one the table says, with its value and source"
out=$e_att; [[ -z "$e_att" ]] && ok || bad "R36: an e2e attention line iff unfilled, invalid, or from the environment or a local file"
out=$e_prec; [[ -z "$e_prec" ]] && ok || bad "R37: with a lower layer set to another framework, the higher layer wins"

finish
