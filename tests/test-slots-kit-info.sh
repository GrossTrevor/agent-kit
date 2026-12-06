#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# capability-slots T3 (R5, R7, R9, R11, R14, R15, R20, R38; D-1 A): `kit-info slots [<id>] [--json]`, the `slots` lines
# in `kit-info health`, the header's `kit-info slots` line, and ADAPTER.md's slot sections, on both mock kits.
#   - `kit-info slots` prints one line per registry id, `<id>: <state> ...`, in registry order. e2e unfilled is design
#     §5.1's line, naming the first REPO_CONFIG file; an optional unfilled slot is `<id>: unfilled (optional)`; list
#     values are space-joined (`stack: filled js py (kit)`), an additive one merged, the lower layer first (R7);
#   - `kit-info slots e2e`: `e2e: filled <fw> (<source>)` with `run:`, `tests:`, `evidence:` and `tool:` lines, `e2e:
#     declined none (<source>) — <reason>`, `e2e: invalid — <message>`, and a note when E2E_NONE_REASON is ignored;
#   - `--json`: an array of {id, kind, required, additive, state, value, source, message, fix};
#   - exit 1 when a slot is invalid, 2 on a usage error or outside any kit root, else 0;
#   - health: `FAIL slots <message>` for E6 and E7 everywhere, and for E1-E5 in a repo; an unfilled slot or a missing
#     tool is never a WARN or FAIL there; both mocks as committed have no FAIL line; a missing slot library is a FAIL
#     slots line, not a crash.
# Kits are built in $WORK from a copy of a mock's kit/, without its E2E lines, plus exactly what a case needs; the mocks
# as committed are checked on their own. The registry and KS_REPO_KEYS are read from lib/slots.sh, never copied here.
# kit-info runs by path ($CORE/bin/kit-info). Needs no git history. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Every key a slot reads, cleared: agent-verify exports the repo's config (EXTRA_FAST_CMD among it) to the tests it runs.
CLEAR=(E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD
  TEST_EVIDENCE_REGEX VERIFY_STACKS VERIFY_GRAPHS FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES GUARD_PROD_RULES
  GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS KIT_CREDENTIALS)
unset "${CLEAR[@]}"
cd "$WORK" || exit 2

KI="$CORE/bin/kit-info"
DROP='^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)='
DIRS_LINE='E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e'
MW="$CORE/tests/mocks/web/kit/e2e/mockwright.conf"
DASH='—'

# Health checks each REQUIRED_TOOLS entry with command -v; a stand-in only where the box lacks one.
for t in git jq claude node make; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
# The mockwright stub, on PATH only for the cases that add $WORK/stub.
mkdir -p "$WORK/stub" "$WORK/scratch"
printf '#!/usr/bin/env bash\necho "mockwright: 1 passed"\n' > "$WORK/stub/mockwright"; chmod +x "$WORK/stub/mockwright"

# ---- Kits, roots and helpers ---------------------------------------------------------------------------------------
mkkit() {  # mkkit <dir> <mock> <drop ERE> [<line>...]: tests/mocks/<mock>/kit copied to <dir>/kit, without the lines
  # matching <drop ERE>, plus each <line>
  local d=$1 mock=$2 drop=$3 l; shift 3
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$mock/kit" "$d/" || exit 2
  grep -vE "$drop" "$CORE/tests/mocks/$mock/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
}
fwfile() {  # fwfile <kitdir> <file name> [<line>...]: writes <kitdir>/kit/e2e/<file name>, one <line> a line
  local d=$1/kit/e2e f=$2; shift 2
  mkdir -p "$d" || exit 2
  printf '%s\n' "$@" > "$d/$f"
}
mkroot() {  # mkroot <dir>: a clean git repo on main, its repo config (.kit/mock.conf) committed and .agent/ excluded
  new_git "$1" >/dev/null 2>&1 || exit 2
  mkdir -p "$1/.kit" "$1/.agent" || exit 2
  : > "$1/.kit/mock.conf"; : > "$1/.agent/mock.local.conf"
  printf '.agent/\n' >> "$1/.git/info/exclude"
  git -C "$1" add .kit/mock.conf && git -C "$1" commit -qm "repo config" || exit 2
}
cfg() {  # cfg <root> [<repo lines> [<local lines>]]: rewrites and commits the repo config, rewrites the local one
  printf '%b' "${2:-}" > "$1/.kit/mock.conf"; printf '%b' "${3:-}" > "$1/.agent/mock.local.conf"
  git -C "$1" add .kit/mock.conf && git -C "$1" commit -qm cfg --allow-empty >/dev/null || exit 2
}
ki() {  # ki <dir> <adapter> <args>...: kit-info by path in <dir>; stdout and stderr into out, the status into rc
  local d=$1 a=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KI" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s) kit-info %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
kij() {  # kij <dir> <adapter> <args>...: as ki, with stdout only (the JSON) in out
  local d=$1 a=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KI" "$@" 2>"$WORK/stderr"); rc=$?
  return 0
}
line_of() {  # line_of <prefix>: the first line of $out that starts with <prefix> (a fixed string)
  local l
  while IFS= read -r l; do [[ "$l" == "$1"* ]] && { printf '%s' "$l"; return 0; }; done <<<"$out"
  return 1
}
count_of() {  # count_of <prefix>: how many lines of $out start with <prefix>
  local l n=0
  while IFS= read -r l; do [[ "$l" == "$1"* ]] && n=$((n + 1)); done <<<"$out"
  printf '%s' "$n"
}
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }  # a fixed substring
fw_field() { sed -n "s/^$1=//p" "$MW" | head -n1; }  # fw_field <KEY>: mockwright.conf's value, as committed

# ---- The registry, read from lib/slots.sh ---------------------------------------------------------------------------
K_TBL="$WORK/ktbl"; mkkit "$K_TBL" web "$DROP|^FORMATTERS="  # web mock, no E2E lines and no formatter
A_TBL="$K_TBL/kit/adapter.conf"
export KIT_ADAPTER="$A_TBL"
# shellcheck source=../lib/adapter.sh
. "$CORE/lib/adapter.sh" || exit 2
# shellcheck source=../lib/common.sh
. "$CORE/lib/common.sh" || exit 2
# shellcheck source=../lib/slots.sh
. "$CORE/lib/slots.sh" || exit 2
unset KIT_ADAPTER
IDS=(); declare -A SK_KIND=() SK_REQ=() SK_ADD=() SK_KEYS=()
for r in "${KS_SLOTS[@]}"; do
  IFS='|' read -r id kind req add keys _ <<<"$r"
  IDS+=("$id"); SK_KIND[$id]=$kind; SK_REQ[$id]=$req; SK_ADD[$id]=$add; SK_KEYS[$id]=$keys
done
(( ${#IDS[@]} > 0 )) && ok || { out=""; bad "lib/slots.sh's KS_SLOTS has rows"; }

R_WEB="$WORK/webrepo"; mkroot "$R_WEB"

# ---- kit-info slots: the table (R5, R9, R11) -------------------------------------------------------------------------
ki "$R_WEB" "$A_TBL" slots
code "web: kit-info slots exits 0 with nothing invalid" 0
hasnt "web: slots is a kit-info command" 'unknown command'
for id in "${IDS[@]}"; do
  eq "web: exactly one '$id: ' line" "$(count_of "$id: ")" 1
done
order=""; while IFS= read -r l; do
  for id in "${IDS[@]}"; do [[ "$l" == "$id: "* ]] && order+="$id "; done
done <<<"$out"
eq "web: the slot lines are in registry order" "$order" "$(printf '%s ' "${IDS[@]}")"
has "web: e2e is design §5.1's unfilled line, naming the first REPO_CONFIG file" \
  "^e2e: unfilled $DASH no framework chosen\. Add to \.kit/mock\.conf: E2E_FRAMEWORK=<[^>]+>"
choices=$(line_of "e2e: " | sed -nE 's/.*E2E_FRAMEWORK=<([^>]*)>.*/\1/p')
for c in playwright hurl bats maestro custom none; do
  if [[ "|$choices|" == *"|$c|"* ]]; then ok; else out="choices: $choices"; bad "web: the e2e fix offers $c (R14)"; fi
done
ki "$R_WEB" "$A_TBL" slots
has "web: an optional slot left empty is 'unfilled (optional)' (R5)" '^formatter: unfilled \(optional\)'
has "web: a list value is space-joined, with its source" '^stack: filled js py \(kit\)$'

# R11, the core's layer: an empty adapter leaves e2e unset; the always-on secrets slot is filled.
K_CORE="$WORK/kcore"; mkdir -p "$K_CORE/kit"; : > "$K_CORE/kit/adapter.conf"
R_CORE="$WORK/corerepo"; new_git "$R_CORE" >/dev/null 2>&1; mkdir -p "$R_CORE/.kit"; : > "$R_CORE/.kit/kit.env"
ki "$R_CORE" "$K_CORE/kit/adapter.conf" slots
code "core defaults: slots exits 0 (unfilled is never an error)" 0
has "core defaults: e2e is unfilled, and the fix names the default repo config" "^e2e: unfilled $DASH .*Add to \.kit/kit\.env: E2E_FRAMEWORK="
has "core defaults: secrets is filled" '^secrets: filled'

# ---- The workspace mock as committed -------------------------------------------------------------------------------
A_WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
WS="$WORK/ws"; mkdir -p "$WS/.wskit" "$WS/src"; printf 'BASE_BRANCH=main\n' > "$WS/.wskit/kit.conf"
new_git "$WS/src/pkga" >/dev/null 2>&1; printf 'test -f README.md\n' > "$WS/src/pkga/build.sh"
git -C "$WS/src/pkga" add build.sh && git -C "$WS/src/pkga" commit -qm build || exit 2
ki "$WS" "$A_WS" slots
code "workspace as committed: slots exits 0" 0
has "workspace as committed: e2e is the kit's bats" '^e2e: filled bats \(kit\)$'

# ---- kit-info slots e2e: the detail lines (R9, R14) --------------------------------------------------------------------
K_MW="$WORK/kmw"; mkkit "$K_MW" web "$DROP" "$DIRS_LINE"; A_MW="$K_MW/kit/adapter.conf"
cfg "$R_WEB" 'E2E_FRAMEWORK=mockwright\n'
ki "$R_WEB" "$A_MW" slots e2e
code "filled: slots e2e exits 0" 0
eq "filled: the first line is the state, value and source" "$(head -n1 <<<"$out")" "e2e: filled mockwright (repo: .kit/mock.conf)"
hasnt "filled: only the slot named" '^stack: '
run_l=$(grep -E '^[[:space:]]+run:[[:space:]]' <<<"$out" | head -n1)
if [[ "$run_l" == *"mock-verify e2e"* && "$run_l" == *"$(fw_field CMD)"* ]]; then ok
else bad "filled: the run: line names VERIFY_CMD's e2e mode and the framework's CMD"; fi
tests_l=$(grep -E '^[[:space:]]+tests:[[:space:]]' <<<"$out" | head -n1)
if [[ -n "$(fw_field TESTS)" && "$tests_l" == *"$(fw_field TESTS)"* ]]; then ok
else bad "filled: the tests: line is the framework's TESTS"; fi
ev_l=$(grep -E '^[[:space:]]+evidence:[[:space:]]' <<<"$out" | head -n1)
if [[ "$ev_l" == *"/$(fw_field EVIDENCE)/"* ]]; then ok; else bad "filled: the evidence: line shows /EVIDENCE/"; fi
tool_l=$(grep -E '^[[:space:]]+tool:[[:space:]]' <<<"$out" | head -n1 | sed -E 's/^[[:space:]]+tool:[[:space:]]+//')
eq "filled, no stub: tool: names the tool and its INSTALL text" "$tool_l" "mockwright (not on PATH: $(fw_field INSTALL))"
hasnt "filled: nothing is noted as ignored" '[Ii]gnored'
PATH="$WORK/stub:$PATH" ki "$R_WEB" "$A_MW" slots e2e
tool_l=$(grep -E '^[[:space:]]+tool:[[:space:]]' <<<"$out" | head -n1 | sed -E 's/^[[:space:]]+tool:[[:space:]]+//')
eq "filled, with the stub: tool: says it's on PATH" "$tool_l" "mockwright (on PATH)"
code "filled, with the stub: exits 0" 0

cfg "$R_WEB" 'E2E_FRAMEWORK=mockwright\nE2E_NONE_REASON=a synthetic leftover reason\n'
ki "$R_WEB" "$A_MW" slots e2e
code "an ignored E2E_NONE_REASON: still exits 0" 0
eq "an ignored E2E_NONE_REASON: still filled" "$(head -n1 <<<"$out")" "e2e: filled mockwright (repo: .kit/mock.conf)"
has "an ignored E2E_NONE_REASON is noted as ignored" 'E2E_NONE_REASON.*[Ii]gnored|[Ii]gnored.*E2E_NONE_REASON'

cfg "$R_WEB" 'E2E_FRAMEWORK=none\nE2E_NONE_REASON=a library with no user journeys\n'
ki "$R_WEB" "$A_TBL" slots e2e
code "declined: exits 0" 0
eq "declined: the line gives the source and the reason" "$(head -n1 <<<"$out")" \
  "e2e: declined none (repo: .kit/mock.conf) $DASH a library with no user journeys"

cfg "$R_WEB" 'E2E_FRAMEWORK=bogus\n'
ki "$R_WEB" "$A_TBL" slots e2e
code "invalid: slots e2e exits 1 (R9, R20)" 1
has "invalid: the line is 'invalid — <message>', naming the file and the key" \
  "^e2e: invalid $DASH (e2e: )?E2E_FRAMEWORK=bogus in \.kit/mock\.conf isn't a framework this kit knows"
ki "$R_WEB" "$A_TBL" slots
code "invalid: the whole table exits 1 too" 1
for id in "${IDS[@]}"; do eq "invalid: the table still has its '$id: ' line" "$(count_of "$id: ")" 1; done

# ---- --json -----------------------------------------------------------------------------------------------------------
cfg "$R_WEB" ''
kij "$R_WEB" "$A_TBL" slots --json
code "json: exits 0" 0
if jq -e 'type == "array"' >/dev/null 2>&1 <<<"$out"; then ok; else bad "json: an array"; fi
eq "json: one object a registry id, in order" "$(jq -r '.[].id' 2>/dev/null <<<"$out" | paste -sd' ')" "${IDS[*]}"
eq "json: every object has exactly id kind required additive state value source message fix" \
  "$(jq -r '[.[] | keys_unsorted | sort | join(" ")] | unique | join(";")' 2>/dev/null <<<"$out")" \
  "additive fix id kind message required source state value"
yn='if . == true or . == "yes" then "yes" elif . == false or . == "no" then "no" else "?" end'
want=""; for id in "${IDS[@]}"; do want+="$id ${SK_KIND[$id]} ${SK_REQ[$id]} ${SK_ADD[$id]}"$'\n'; done
eq "json: kind, required and additive are the registry's" \
  "$(jq -r ".[] | \"\(.id) \(.kind) \(.required | $yn) \(.additive | $yn)\"" 2>/dev/null <<<"$out")" "${want%$'\n'}"
eq "json: e2e is unfilled" "$(jq -r '.[] | select(.id == "e2e") | .state' 2>/dev/null <<<"$out")" unfilled
fix=$(jq -r '.[] | select(.id == "e2e") | .fix' 2>/dev/null <<<"$out")
if [[ "$fix" == *E2E_FRAMEWORK=* && "$fix" == *.kit/mock.conf* ]]; then ok
else out="fix: $fix"; bad "json: e2e's fix names E2E_FRAMEWORK and .kit/mock.conf"; fi

cfg "$R_WEB" 'E2E_FRAMEWORK=mockwright\n'
kij "$R_WEB" "$A_MW" slots e2e --json
code "json, one slot: exits 0" 0
eq "json, one slot: an array of the one named" "$(jq -r 'if type == "array" then [.[].id] | join(" ") else "not an array" end' 2>/dev/null <<<"$out")" e2e
eq "json, one slot: state and value" "$(jq -r '.[0] | "\(.state) \(.value)"' 2>/dev/null <<<"$out")" "filled mockwright"
src=$(jq -r '.[0].source' 2>/dev/null <<<"$out")
if [[ "$src" =~ ^repo:\ ?\.kit/mock\.conf$ ]]; then ok; else out="source: $src"; bad "json, one slot: the source is the repo config"; fi

cfg "$R_WEB" 'E2E_FRAMEWORK=bogus\n'
kij "$R_WEB" "$A_TBL" slots --json
code "json, invalid: exits 1" 1
eq "json, invalid: e2e is invalid" "$(jq -r '.[] | select(.id == "e2e") | .state' 2>/dev/null <<<"$out")" invalid
m=$(jq -r '.[] | select(.id == "e2e") | .message' 2>/dev/null <<<"$out")
if [[ "$m" == *"E2E_FRAMEWORK=bogus in .kit/mock.conf"* ]]; then ok; else out="message: $m"; bad "json, invalid: the message names the file and the key"; fi
f=$(jq -r '.[] | select(.id == "e2e") | .fix' 2>/dev/null <<<"$out")
[[ -n "$f" && "$f" != null ]] && ok || { out="fix: $f"; bad "json, invalid: a fix (R9)"; }

# ---- Usage errors and no kit root: exit 2 ------------------------------------------------------------------------------
cfg "$R_WEB" ''
ki "$R_WEB" "$A_TBL" slots nosuchslot
code "an unknown slot is a usage error" 2
hasnt "an unknown slot: from slots, not the dispatcher" 'unknown command: slots'
ki "$R_WEB" "$A_TBL" slots --nosuchflag
code "an unknown flag is a usage error" 2
hasnt "an unknown flag: from slots, not the dispatcher" 'unknown command: slots'
ki "$WORK/scratch" "$A_TBL" slots
code "outside any kit root: exit 2" 2
hasnt "outside any kit root: from slots, not the dispatcher" 'unknown command: slots'

# ---- Additive: the merged list, the lower layer first (R7) ------------------------------------------------------------
K_SCAN="$WORK/kscan"; mkkit "$K_SCAN" web "$DROP" 'SCAN_RULE_PACKS=@KIT@/kit/more.yml'; : > "$K_SCAN/kit/more.yml"
cfg "$R_WEB" 'SCAN_RULE_PACKS=.semgrep/extra.yml\n'
SCAN_RULE_PACKS=synthetic/env.yml ki "$R_WEB" "$K_SCAN/kit/adapter.conf" slots
code "additive: exits 0" 0
sl=$(line_of "scanner-rules: ")
# G-12 (capability-slots D-6 A): SCAN_RULE_PACKS reads the adapter only, so the repo's and the environment's packs
# are ignored and the line shows only what verify reads.
want="$K_SCAN/kit/rules.yml $K_SCAN/kit/more.yml"
if [[ "$sl" == "scanner-rules: filled $want"* && "$sl" != *extra.yml* && "$sl" != *env.yml* ]]; then ok
else out="got: $sl"$'\n'"wanted: scanner-rules: filled $want ..., with no extra.yml or env.yml"; bad "additive, G-12: the kit's packs, in order, and not the repo's or the environment's"; fi

# ---- health: the slots lines (R20, D-1 A, R38) -------------------------------------------------------------------------
ki "$WORK/scratch" "$A_MW" health --no-verify
code "health, valid kit, no kit root: exits 0" 0
hasnt "health, valid kit, no kit root: no FAIL" '^FAIL'

K_E6="$WORK/ke6"; mkkit "$K_E6" web "$DROP" "$DIRS_LINE"; fwfile "$K_E6" broken.conf 'LABEL=Broken' 'this is not a key value line'
ki "$WORK/scratch" "$K_E6/kit/adapter.conf" health --no-verify
code "E6, a malformed framework file: health exits 1, with no kit root" 1
has "E6: a FAIL slots line naming the file" '^FAIL slots .*framework file .*/kit/e2e/broken\.conf'
K_E6B="$WORK/ke6b"; mkkit "$K_E6B" web "$DROP" "$DIRS_LINE"
fwfile "$K_E6B" custom.conf LABEL=Reserved 'CMD=reserved run' 'EVIDENCE=^ok' 'TESTS=one file a journey'
ki "$WORK/scratch" "$K_E6B/kit/adapter.conf" health --no-verify
code "E6, a reserved name: health exits 1" 1
has "E6, a reserved name: a FAIL slots line naming the file" '^FAIL slots .*framework file .*/kit/e2e/custom\.conf'

for v in none custom; do
  K_E7="$WORK/ke7-$v"; mkkit "$K_E7" web "$DROP" "E2E_FRAMEWORK=$v"
  ki "$WORK/scratch" "$K_E7/kit/adapter.conf" health --no-verify
  code "E7, the adapter sets $v: health exits 1, with no kit root" 1
  has "E7, $v: a FAIL slots line naming kit/adapter.conf" "^FAIL slots .*kit/adapter\.conf sets E2E_FRAMEWORK=$v"
done

cfg "$R_WEB" ''
ki "$R_WEB" "$A_MW" health --no-verify
code "health in a repo, e2e unfilled: exits 0" 0
hasnt "health in a repo, e2e unfilled: no FAIL" '^FAIL'
hasnt "health in a repo: an unfilled slot is never a WARN or FAIL" '^(WARN|FAIL) slots'
cfg "$R_WEB" 'E2E_FRAMEWORK=mockwright\n'
ki "$R_WEB" "$A_MW" health --no-verify
code "health in a repo, filled, the tool not on PATH: exits 0" 0
hasnt "health in a repo: a missing framework tool is never a WARN or FAIL" '^(WARN|FAIL) slots'

declare -a E_CFG=(
  'E2E_FRAMEWORK=bogus\n'
  'E2E_FRAMEWORK=none\n'
  'E2E_FRAMEWORK=custom\n'
  'E2E_FRAMEWORK=none\nE2E_NONE_REASON=a library with no user journeys\nE2E_CMD=synthetic-e2e run\n'
  'E2E_FRAMEWORK=mockwright\nE2E_EVIDENCE_REGEX=(unclosed\n'
)
declare -a E_RE=(
  "E2E_FRAMEWORK=bogus in \.kit/mock\.conf isn't a framework this kit knows"
  'E2E_FRAMEWORK=none in \.kit/mock\.conf needs E2E_NONE_REASON'
  'E2E_FRAMEWORK=custom in \.kit/mock\.conf needs E2E_CMD'
  'E2E_FRAMEWORK=none in \.kit/mock\.conf contradicts E2E_CMD'
  "E2E_EVIDENCE_REGEX in \.kit/mock\.conf isn't a valid ERE"
)
for i in 0 1 2 3 4; do
  cfg "$R_WEB" "${E_CFG[i]}"
  ki "$R_WEB" "$A_MW" health --no-verify
  code "E$((i + 1)) in a repo: health exits 1" 1
  has "E$((i + 1)) in a repo: a FAIL slots line with its message" "^FAIL slots .*${E_RE[i]}"
done
cfg "$R_WEB" ''

# The mocks as committed (R38): no FAIL line, from a scratch directory and in a root.
A_WEBC="$CORE/tests/mocks/web/kit/adapter.conf"
ki "$WORK/scratch" "$A_WEBC" health --no-verify
code "web as committed, no kit root: health exits 0" 0
hasnt "web as committed, no kit root: no FAIL" '^FAIL'
ki "$R_WEB" "$A_WEBC" health --no-verify
code "web as committed, in a repo: health exits 0" 0
hasnt "web as committed, in a repo: no FAIL" '^FAIL'
ki "$WS" "$A_WS" health --no-verify
code "workspace as committed: health exits 0" 0
hasnt "workspace as committed: no FAIL" '^FAIL'

# A missing slot library is a FAIL slots line, not a crash: a copy of the core without lib/slots.sh.
CC="$WORK/core-copy"; mkdir -p "$CC"
for p in bin lib hooks templates VERSION; do [[ -e "$CORE/$p" ]] && cp -R "$CORE/$p" "$CC/"; done
rm -f "$CC/lib/slots.sh"
out=$(cd "$WORK/scratch" && KIT_ADAPTER="$A_MW" "$CC/bin/kit-info" health --no-verify 2>&1); rc=$?
code "no lib/slots.sh: health exits 1, not a crash" 1
has "no lib/slots.sh: a FAIL slots line" '^FAIL slots '
has "no lib/slots.sh: the other checks still ran" '^PASS adapter '
out=$(cd "$WORK/scratch" && KIT_ADAPTER="$A_MW" "$CC/bin/kit-info" 2>&1); rc=$?
code "no lib/slots.sh: plain kit-info still works" 0

# ---- ADAPTER.md (R6(b), R11, R13) ----------------------------------------------------------------------------------------
ADOC=$(cat "$CORE/ADAPTER.md")
out=$ADOC
has "ADAPTER.md has '### Capability slots'" '^### Capability slots'
has "ADAPTER.md has '### Repo config keys'" '^### Repo config keys'
cell() {  # cell <row> <n>: a table row's nth cell, trimmed (a \| inside a cell stays text)
  local r=${1//\\|/$'\x01'} n=$2 i c
  r=${r#|}
  for (( i = 1; i < n; i++ )); do r=${r#*|}; done
  c=${r%%|*}; c=${c//$'\x01'/\\|}
  c=${c#"${c%%[![:space:]]*}"}; c=${c%"${c##*[![:space:]]}"}
  printf '%s' "$c"
}
rows_for() {  # rows_for <KEY> <text>: the table rows whose first cell names `KEY` or `KEY <args>`
  local key=$1 l c re
  re="[ ,]\`${key}( [^\`]*)?\`[ ,]"
  while IFS= read -r l; do
    [[ "$l" == '|'* ]] || continue
    c=$(cell "$l" 1)
    [[ " $c " =~ $re ]] && printf '%s\n' "$l"
  done <<<"$2"
  return 0
}
row=$(rows_for E2E_FRAMEWORK "$ADOC" | head -n1)
[[ -n "$row" ]] && ok || { out=""; bad "ADAPTER.md has a row for E2E_FRAMEWORK"; }
def=$(cell "$row" 2)
[[ "$def" =~ ^(none|empty|unset) ]] && ok || { out="default: $def"; bad "ADAPTER.md: E2E_FRAMEWORK's default is empty"; }
row=$(rows_for E2E_FRAMEWORK_DIRS "$ADOC" | head -n1)
[[ -n "$row" ]] && ok || { out=""; bad "ADAPTER.md has a row for E2E_FRAMEWORK_DIRS"; }
def=$(cell "$row" 2)
[[ "$def" == *'@CORE@/lib/slots/e2e'* ]] && ok || { out="default: $def"; bad "ADAPTER.md: E2E_FRAMEWORK_DIRS's default is @CORE@/lib/slots/e2e"; }

RSEC=$(awk '/^#+ /{ insec = ($0 ~ /^### Repo config keys/) } insec' "$CORE/ADAPTER.md")
for k in "${KS_REPO_KEYS[@]}"; do
  row=$(rows_for "$k" "$RSEC" | head -n1)
  if [[ -n "$row" ]]; then ok; else out=""; bad "ADAPTER.md's Repo config keys has a row for $k"; continue; fi
  def=$(cell "$row" 2)
  [[ -n "$def" ]] && ok || { out=$row; bad "ADAPTER.md: $k's row gives its default"; }
done

for id in "${IDS[@]}"; do
  for k in ${SK_KEYS[$id]}; do
    rows=$(rows_for "$k" "$ADOC")
    if [[ -z "$rows" ]]; then out=""; bad "ADAPTER.md has a row for $k (slot $id)"; continue; fi
    nos=$(grep -vF "(slot: $id)" <<<"$rows")
    if [[ -z "$nos" ]]; then ok; else out=$nos; bad "R6(b): every ADAPTER.md row for $k names (slot: $id)"; fi
  done
done

# ---- kit-info --help -------------------------------------------------------------------------------------------------------
run "$KI" --help
code "--help exits 0" 0
has "the header names kit-info slots" '^#   kit-info slots'
eq "the header still ends on the Exit line" "$(tail -n1 <<<"$out" | grep -c 'Exit: 0 fine, 1 a FAIL, 2 usage\.$')" 1
help=$out
# shellcheck disable=SC2016  # the backticks are markdown
range=$(grep -oE '`kit-info` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | head -n1 | grep -oE '[0-9]+,[0-9]+')
[[ -n "$range" ]] && ok || { out=""; bad "AGENTS.md names kit-info's --help range"; }
eq "AGENTS.md's kit-info range is what --help prints" "$(sed -n "${range:-1,1}p" "$KI")" "$help"

finish
