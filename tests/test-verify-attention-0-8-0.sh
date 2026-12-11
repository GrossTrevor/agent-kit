#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # module bodies are literal text: nothing may expand when they're written
# A module's `attention <merge-base>` (core-0-8-0-verify T10, tasks.md T9: R6-R9, R22; design.md §3, "Failure modes";
# plan.md pre-scan (f) and (i)). Driver runs call the core's driver by path ("$CORE/bin/agent-verify") in scratch git
# repos under $WORK, with scratch kits copied from the two mocks (tests/mocks/web, tests/mocks/workspace). Nothing
# reaches the network: semgrep, gitleaks and bwrap are stubs first on PATH; every repo, line and value is synthetic.
#
# The modules:
#   - stack-demo.sh, the workspace mock's demo module as committed: `attention` prints $AV_ROOT/.demo/attention and exits
#     with .demo/exit-attention's first line (0 when only the lines file exists, 3 when neither does);
#   - sect.sh, a scratch module built here (never a mock edit, pre-scan (i)): applies when $AV_ROOT/.sect/detect
#     exists; every call appends "<args>\t<AV_SECTION or <unset>>\t<present|absent|-: the AV_SECTION file at call
#     time>\t<AV_MODE>" to .sect/calls; `attention` prints .sect/lines, copies .sect/section to $AV_SECTION, and exits
#     with .sect/exit's first line, else 0 when it printed or wrote anything, else 3; every other verb exits 3;
#   - w/<name>.sh wrappers: answer `attention` with exit 3 themselves and hand every other verb to the real module, so
#     the module never sees the verb. A run through them is "the same tree, as on 0.7.0".
#
# What this pins (design §3):
#   - diff, per repo with a merge-base, each applied module is called as `attention <merge-base>` (the full hash
#     `git merge-base <base> HEAD` gives), with AV_SECTION an absolute path set for that call only;
#   - exit 0: each non-empty stdout line is the report item "- **<module>**: <line>" under "## Needs attention (put
#     these first in the hand-off)", the stdout's summary has "<module>: <line>", the count rises by one a line and the
#     level is RISK; exit 3 adds nothing, even with lines printed; exit 0 with no line and no section adds nothing
#     (the same report, byte for byte); any other exit (1, 2) fails the run: exit 1, a FAIL label naming the module
#     and "attention", no "report written";
#   - a non-empty AV_SECTION file is "### <module>" plus its first 200 lines inside Needs attention (201 written, 200
#     shown); a file left at that path by an earlier run is removed before the call and never shown;
#   - no merge-base (no base branch): attention isn't called;
#   - full: the lines (the module's text) are printed before the "VERIFY full:" line, outside any step: "PASS (<n>
#     steps)" and every other line as in the run through the wrappers, for exit 3, exit 0 with nothing, and exit 0 with
#     lines; called with the merge-base; a failing call fails at a label naming the module and "attention", after the
#     scanners, with no stamp;
#   - a workspace (R9): per repo, each with its own merge-base; diff's stdout lines start "<repo>: " ("src/pka: ") and
#     the items sit in that repo's "## <repo> (<branch>)" section, its section heading "### sect" or "#### sect"; full
#     prints "<repo>: …<line>" before the summary; a failing call in one repo fails diff and full, with no stamp;
#   - R22: the web mock as committed (js and py answer 3 to verbs they don't know): diff's report and stdout are byte
#     for byte the run through wrappers that keep the verb from them.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  AV_SECTION KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD ENV_FALLBACK_FROM AV_ATTENTION_HOOKS \
  SCAN_EXCLUDES_UNTRACKED SCAN_RULE_PACKS AGENT_SKIP_VERIFY_GATE KI_TOOL_TIMEOUT RISK_REPORT_FILE
TAB=$'\t'
ESC=$'\033'
NA='## Needs attention (put these first in the hand-off)'
DEMO_SRC="$CORE/tests/mocks/workspace/kit/stack-demo.sh"
A1='synthetic attention one: 3 unused exports in pkg-q'
A2='synthetic attention two: a stale lockfile entry'

# ---- Stubs ---------------------------------------------------------------------------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --version) echo 1.99.0; exit 0 ;;
  scan) exit 0 ;;
esac
echo "synthetic semgrep: unknown command ${1:-}" >&2
exit 2
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  version|--version) echo 8.19.0; exit 0 ;;
  git|dir) echo "no leaks found"; exit 0 ;;
esac
echo "synthetic gitleaks: unknown command ${1:-}" >&2
exit 1
EOF
printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/bwrap"
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks" "$WORK/bin/bwrap"
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"
got=$(command -v bwrap); eq "the stub bwrap shadows any real one" "$got" "$WORK/bin/bwrap"

# ---- The scratch module and the wrappers -----------------------------------------------------------------------------
SECT_SRC="$WORK/sect.sh"
cat > "$SECT_SRC" <<'EOF'
#!/usr/bin/env bash
# sect.sh: a scratch stack module answering from $AV_ROOT/.sect/ and logging every call to .sect/calls.
d="${AV_ROOT:-.}/.sect"
pre=-
if [[ -n "${AV_SECTION:-}" ]]; then if [[ -e "$AV_SECTION" ]]; then pre=present; else pre=absent; fi; fi
[[ ! -d "$d" ]] || printf '%s\t%s\t%s\t%s\n' "$*" "${AV_SECTION-<unset>}" "$pre" "${AV_MODE:-}" >> "$d/calls"
case ${1:-} in
  detect) [[ -f "$d/detect" ]] && exit 0; exit 1 ;;
  attention)
    did=0
    if [[ -f "$d/lines" ]]; then cat "$d/lines"; did=1; fi
    if [[ -f "$d/section" && -n "${AV_SECTION:-}" ]]; then cat "$d/section" > "$AV_SECTION" || exit 9; did=1; fi
    if [[ -f "$d/exit" ]]; then IFS= read -r c < "$d/exit"; exit "${c:-0}"; fi
    (( did )) && exit 0
    exit 3 ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$SECT_SRC"
wrapper() {  # wrapper <real module> <dest>: answers attention with 3 itself, hands every other verb to the module
  printf '#!/usr/bin/env bash\n[[ "${1:-}" == attention ]] && exit 3\nexec %q "$@"\n' "$1" > "$2" && chmod +x "$2"
}

# ---- Kits ----------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock: web|workspace> [<adapter line>...]: $WORK/kits/<name>/kit with the demo module, sect.sh
  # and their wrappers in w/; the mock's VERIFY_STACKS, VERIFY_GRAPHS, FORMATTERS and SCAN_EXCLUDES_UNTRACKED lines
  # dropped; prints its adapter.conf
  local k="$WORK/kits/$1" m=$2 d l; shift 2
  d="$k/kit"
  rm -rf "$k"; mkdir -p "$d/w" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|SCAN_EXCLUDES_UNTRACKED)=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$DEMO_SRC" "$d/stack-demo.sh" && cp -p "$SECT_SRC" "$d/sect.sh" || return 2
  chmod +x "$d/stack-demo.sh" "$d/sect.sh" || return 2
  wrapper "$d/stack-demo.sh" "$d/w/stack-demo.sh" && wrapper "$d/sect.sh" "$d/w/sect.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
KD=$(mkkit demo web 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_STACKS=@KIT@/kit/sect.sh') || exit 2
KDW=$(mkkit demo-wrapped web 'VERIFY_STACKS=@KIT@/kit/w/stack-demo.sh' 'VERIFY_STACKS=@KIT@/kit/w/sect.sh') || exit 2
KWS=$(mkkit ws workspace 'VERIFY_STAMP=.agent/ws-stamp' 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' \
  'VERIFY_STACKS=@KIT@/kit/sect.sh') || exit 2
# The web mock as committed (VERIFY_STACKS=js, VERIFY_STACKS=py), and the same with both behind wrappers.
mkweb_kit() {  # mkweb_kit <name> <wrapped 0|1>: prints its adapter.conf
  local d="$WORK/kits/$1/kit"
  rm -rf "$WORK/kits/$1"; mkdir -p "$d/w" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  [[ "$2" == 1 ]] || { printf '%s\n' "$d/adapter.conf"; return 0; }
  wrapper "$CORE/lib/stacks/js.sh" "$d/w/js.sh" && wrapper "$CORE/lib/stacks/py.sh" "$d/w/py.sh" || return 2
  sed -e 's|^VERIFY_STACKS=js$|VERIFY_STACKS=@KIT@/kit/w/js.sh|' -e 's|^VERIFY_STACKS=py$|VERIFY_STACKS=@KIT@/kit/w/py.sh|' \
    "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  printf '%s\n' "$d/adapter.conf"
}
KWEB=$(mkweb_kit web 0) || exit 2
KWEBW=$(mkweb_kit web-wrapped 1) || exit 2
n=$(grep -cE '^VERIFY_STACKS=(js|py)$' "$KWEB"); eq "the web mock applies js and py by name" "$n" 2
n=$(grep -cE '^VERIFY_STACKS=@KIT@/kit/w/(js|py)\.sh$' "$KWEBW"); eq "the wrapped web kit has both wrappers" "$n" 2
n=$(grep -c '^VERIFY_STACKS=' "$KWEBW"); eq "the wrapped web kit applies only the wrappers" "$n" 2

# ---- Repos ---------------------------------------------------------------------------------------------------------
WEB_CONF=".k""it/mock.conf"   # the web mock's ENABLE_MARKER and REPO_CONFIG
WS_CONF=".wskit/kit.conf"     # the workspace mock's
modules_on() {  # modules_on <repo>: both modules apply there; the demo's fast and full plans are one test step
  mkdir -p "$1/.demo" "$1/.sect" || return 2
  : > "$1/.demo/detect"; : > "$1/.sect/detect"
  printf 'step\ttest\tdemo unit tests\t.\techo "# pass 1"\n' > "$1/.demo/plan-fast"
  cp "$1/.demo/plan-fast" "$1/.demo/plan-full"
  printf '.demo/\n.sect/\n' >> "$1/.git/info/exclude"
}
mkrepo() {  # mkrepo <dir> <first branch> [<config file>]: the config committed, then feature with src/a.txt committed
  local d=$1 cfg=${3-$WEB_CONF}
  new_git "$d" "$2" || return 2
  if [[ -n "$cfg" ]]; then
    mkdir -p "$d/${cfg%/*}" && : > "$d/$cfg" || return 2
    git -C "$d" add -A && git -C "$d" commit -qm config || return 2
  fi
  git -C "$d" checkout -q -b feature || return 2
  mkdir -p "$d/src" && printf 'synthetic %s\n' "${d##*/}" > "$d/src/a.txt" || return 2
  git -C "$d" add -A && git -C "$d" commit -qm change || return 2
  modules_on "$d"
}
R="$WORK/one"; mkrepo "$R" main || exit 2
MB=$(git -C "$R" merge-base main HEAD) || exit 2
R0="$WORK/nobase"; mkrepo "$R0" solo || exit 2   # no main, mainline or master: no merge-base
WS="$WORK/ws"
mkdir -p "$WS/${WS_CONF%/*}" && printf 'BASE_BRANCH=main\n' > "$WS/$WS_CONF" || exit 2
for p in pka pkb; do mkrepo "$WS/src/$p" main "" || exit 2; done
MBA=$(git -C "$WS/src/pka" merge-base main HEAD) || exit 2
MBB=$(git -C "$WS/src/pkb" merge-base main HEAD) || exit 2
if [[ "$MBA" != "$MBB" ]]; then ok; else out="both $MBA"; bad "the two workspace repos have different merge-bases (precondition)"; fi
WEB_STAMP="$R/.agent/verify-stamp"
WS_STAMP="$WS/.agent/ws-stamp"

# ---- Runs and helpers ----------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$ESC'\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
LAST=""
av() {  # av <dir> <adapter.conf> <args...>: the core's driver in <dir>, stdin /dev/null; $out decoloured, $rc
  local d=$1 a=$2 raw; shift 2
  raw=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC; LAST=$out
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
h() { out=$LAST; has "$@"; }
hn() { out=$LAST; hasnt "$@"; }
hfix() {  # hfix <name> <fixed string>: the last run's output holds it
  if grep -qF -- "$2" <<<"$LAST"; then ok; else out=$LAST; bad "$1 (wanted '$2')"; fi
}
hnfix() {  # hnfix <name> <fixed string>: the last run's output doesn't hold it
  if grep -qF -- "$2" <<<"$LAST"; then out=$LAST; bad "$1 (must not hold '$2')"; else ok; fi
}
RPT=""
report() { RPT=""; [[ -f "$1" ]] && RPT=$(cat "$1"); return 0; }   # report <file>: RPT, empty when missing
sect() {  # sect <heading line> [<text>]: SC, the section's lines (heading excluded, up to the next heading of its level
  # or higher), from <text> (default RPT)
  local lvl=${1%% *}
  SC=$(awk -v h="$1" -v n="${#lvl}" '
    found && /^#+ / { match($0, /^#+/); if (RLENGTH <= n) exit }
    found { print }
    $0 == h { found = 1 }' <<<"${2-$RPT}")
}
xin() {  # xin <name> <text> <exact line>
  if grep -qxF -- "$3" <<<"$2"; then ok; else out="wanted the line: $3"$'\n'"in:"$'\n'"$2"; bad "$1"; fi
}
xnot() {  # xnot <name> <text> <exact line>
  if grep -qxF -- "$3" <<<"$2"; then out="unwanted line: $3"$'\n'"in:"$'\n'"$2"; bad "$1"; else ok; fi
}
ere_in() {  # ere_in <name> <text> <ERE>
  if grep -qE -- "$3" <<<"$2"; then ok; else out="wanted /$3/ in:"$'\n'"$2"; bad "$1"; fi
}
ere_not() {  # ere_not <name> <text> <ERE>
  if grep -qE -- "$3" <<<"$2"; then out="unwanted /$3/ in:"$'\n'"$2"; bad "$1"; else ok; fi
}
fix_not() {  # fix_not <name> <text> <fixed string>
  if grep -qF -- "$3" <<<"$2"; then out="unwanted '$3' in:"$'\n'"$2"; bad "$1"; else ok; fi
}
lnf() { LN=$(grep -nF -m1 -- "$2" <<<"$1" | cut -d: -f1); }   # lnf <text> <fixed>: LN, its first line number
lne() { LN=$(grep -nE -m1 -- "$2" <<<"$1" | cut -d: -f1); }   # lne <text> <ERE>: LN, the first matching line number
before() {  # before <name> <line a> <line b>: both found and a < b
  if [[ -n "$2" && -n "$3" ]] && (( $2 < $3 )); then ok; else out="line numbers: '$2' then '$3'"$'\n'"$LAST"; bad "$1"; fi
}
CR_LEVEL="" CR_FILES="" CR_K=""
cr() {  # cr: CR_LEVEL, CR_FILES and CR_K from the last run's "CHANGE REPORT:" line (empty when there is none)
  local l re='^CHANGE REPORT: ([A-Z]+) +\(([0-9]+) files, ([0-9]+) needing attention\)$'
  CR_LEVEL="" CR_FILES="" CR_K=""
  l=$(grep -E -m1 '^CHANGE REPORT: ' <<<"$LAST") || true
  if [[ "$l" =~ $re ]]; then CR_LEVEL=${BASH_REMATCH[1]}; CR_FILES=${BASH_REMATCH[2]}; CR_K=${BASH_REMATCH[3]}; fi
}
names_mv() {  # names_mv <name> <module>: exit 1, and the FAIL label names the module and the verb attention
  local fl
  fl=$(grep -oE 'FAIL — at "[^"]*"' <<<"$LAST" | head -n1); fl=${fl#FAIL — at \"}; fl=${fl%\"}
  out=$LAST; code "$1: exit 1" 1
  if [[ -n "$fl" && "$fl" == *"$2"* && "$fl" == *attention* ]]; then ok
  else out=$LAST; bad "$1: FAIL at a step naming the module ($2) and the verb (attention) (label: '$fl')"; fi
}
calls_reset() { rm -f "$1/.sect/calls"; }   # calls_reset <repo>
attn_calls() {  # attn_calls <repo>: AC, the attention lines of sect's call log
  AC=""; [[ -f "$1/.sect/calls" ]] && AC=$(grep -E "^attention( |$TAB)" "$1/.sect/calls")
  return 0
}
other_calls() {  # other_calls <repo>: OC, the non-attention lines of sect's call log
  OC=""; [[ -f "$1/.sect/calls" ]] && OC=$(grep -vE "^attention( |$TAB)" "$1/.sect/calls")
  return 0
}
pass_n() {  # pass_n: PN, n from the last run's "VERIFY full: PASS (<n> steps", or empty
  PN=$(grep -oE '^VERIFY full: PASS \([0-9]+ steps' <<<"$LAST" | grep -oE '[0-9]+' | head -n1)
}
norm() {  # norm <text>: NORM, the text with step times dropped (the only part two runs of one tree may differ in)
  NORM=$(sed -E 's/ [0-9]+(\.[0-9]+)?s( |$)/\2/g' <<<"$1")
}
summary_ln() { lne "$LAST" '^VERIFY full: '; SLN=$LN; }   # SLN: the summary line's number in the last run
dclear() { rm -f "$1"/.demo/attention "$1"/.demo/exit-attention "$1"/.demo/stderr-attention; }   # dclear <repo>
sclear() { rm -f "$1"/.sect/lines "$1"/.sect/section "$1"/.sect/exit; }                         # sclear <repo>

# ==== diff, one repo ===================================================================================================
# Baseline: neither module answers (both exit 3).
dclear "$R"; sclear "$R"; calls_reset "$R"
av "$R" "$KD" diff
out=$LAST; code "diff baseline: exit 0" 0
cr; K0=$CR_K; L0=$CR_LEVEL; F0=$CR_FILES
eq "diff baseline: nothing needs attention (LOW)" "$L0" LOW
report "$R/.agent/change-report.md"; BASE_RPT=$RPT
fix_not "diff baseline: no stack-demo item" "$RPT" '**stack-demo**:'

attn_calls "$R"
n=$(grep -c . <<<"$AC")
eq "diff: sect is asked attention once" "$n" 1
first=$(cut -f1 <<<"$AC")
eq "diff: the module gets the merge-base (git merge-base main HEAD) as its argument" "$first" "attention $MB"
P=$(cut -f2 <<<"$AC")
if [[ "$P" == /* ]]; then ok; else out="AV_SECTION: '$P'"; bad "diff: AV_SECTION is an absolute path on the attention call"; fi
other_calls "$R"
ere_in "diff: sect's other calls happened (detect)" "$OC" '^detect'
ere_not "diff: AV_SECTION is set for attention only" "$OC" "${TAB}/"

# exit 0 with lines (one empty): each non-empty line is an item, counted, RISK.
printf '%s\n\n%s\n' "$A1" "$A2" > "$R/.demo/attention"
av "$R" "$KD" diff
out=$LAST; code "exit 0: diff exits 0" 0
cr
eq "exit 0: the level is RISK" "$CR_LEVEL" RISK
eq "exit 0: the count rises by one a non-empty line" "$CR_K" "$((K0 + 2))"
eq "exit 0: the changed files are the same" "$CR_FILES" "$F0"
report "$R/.agent/change-report.md"
eq "exit 0: the report's first line" "$(head -n1 <<<"$RPT")" '# Change report: RISK'
sect "$NA"
xin "exit 0: line one is an item under Needs attention" "$SC" "- **stack-demo**: $A1"
xin "exit 0: line two is an item under Needs attention" "$SC" "- **stack-demo**: $A2"
xnot "exit 0: the empty line is no item" "$SC" "- **stack-demo**: "
ere_not "exit 0: no section heading for a module that wrote none" "$RPT" '^#+ stack-demo$'
hfix "exit 0: the stdout summary has line one" "stack-demo: $A1"
hfix "exit 0: the stdout summary has line two" "stack-demo: $A2"

# exit 3, with lines printed: adds nothing.
printf '3\n' > "$R/.demo/exit-attention"
av "$R" "$KD" diff
out=$LAST; code "exit 3: diff exits 0" 0
cr
eq "exit 3: the level is unchanged" "$CR_LEVEL" "$L0"
eq "exit 3: the count is unchanged" "$CR_K" "$K0"
report "$R/.agent/change-report.md"
fix_not "exit 3: the printed lines aren't in the report" "$RPT" "$A1"
hnfix "exit 3: the printed lines aren't in the output" "$A1"

# exit 2 and exit 1: the run fails at a step naming the module and the verb.
for x in 2 1; do
  printf '%s\n' "$x" > "$R/.demo/exit-attention"
  printf 'synthetic attention failure %s\n' "$x" > "$R/.demo/stderr-attention"
  av "$R" "$KD" diff
  names_mv "exit $x: diff fails" stack-demo
  h "exit $x: the FAIL line is diff's" '^VERIFY diff: FAIL'
  hn "exit $x: no report written line" 'VERIFY diff: report written'
done
dclear "$R"

# exit 0, nothing printed, no section: the same report as the baseline, byte for byte.
printf '0\n' > "$R/.sect/exit"
av "$R" "$KD" diff
out=$LAST; code "exit 0 silent: diff exits 0" 0
cr
eq "exit 0 silent: the level is unchanged" "$CR_LEVEL" "$L0"
eq "exit 0 silent: the count is unchanged" "$CR_K" "$K0"
report "$R/.agent/change-report.md"
eq "exit 0 silent: the report is the baseline's, byte for byte" "$RPT" "$BASE_RPT"
sclear "$R"

# The section: 201 lines written, "### sect" and the first 200 inside Needs attention.
for i in $(seq 1 201); do printf 'synthetic section line %03d\n' "$i"; done > "$R/.sect/section"
calls_reset "$R"
av "$R" "$KD" diff
out=$LAST; code "section: diff exits 0" 0
report "$R/.agent/change-report.md"
sect "$NA"
xin "section: '### sect' is inside Needs attention" "$SC" '### sect'
xin "section: its first line is shown" "$SC" 'synthetic section line 001'
xin "section: its 200th line is shown" "$SC" 'synthetic section line 200'
fix_not "section: its 201st line is cut" "$RPT" 'synthetic section line 201'
n=$(grep -cE '^synthetic section line [0-9]{3}$' <<<"$RPT")
eq "section: exactly 200 lines shown" "$n" 200
lnf "$RPT" '### sect'; a=$LN; lnf "$RPT" 'synthetic section line 001'
before "section: the heading comes before its lines" "$a" "$LN"
ere_not "section: no heading for the module that wrote none" "$RPT" '^#+ stack-demo$'
attn_calls "$R"; P=$(cut -f2 <<<"$AC" | head -n1)
eq "section: the module could write AV_SECTION (absolute)" "${P:0:1}" /

# A stale file at the AV_SECTION path, from an earlier run: removed before the call, never shown.
sclear "$R"; calls_reset "$R"
if [[ "$P" == /* ]]; then
  mkdir -p "${P%/*}" && printf 'synthetic stale section ZQ-17\n' > "$P"
fi
av "$R" "$KD" diff
out=$LAST; code "stale: diff exits 0" 0
report "$R/.agent/change-report.md"
fix_not "stale: the earlier run's section isn't shown" "$RPT" 'ZQ-17'
ere_not "stale: no '### sect' heading" "$RPT" '^#+ sect$'
attn_calls "$R"
pre=$(cut -f3 <<<"$AC" | head -n1)
eq "stale: the driver removed the file before the call" "$pre" absent
eq "stale: the report is the baseline's" "$RPT" "$BASE_RPT"

# No merge-base: attention isn't called.
printf '%s\n' "$A1" > "$R0/.demo/attention"; printf '%s\n' "$A2" > "$R0/.sect/lines"; calls_reset "$R0"
av "$R0" "$KD" diff
out=$LAST; code "no merge-base: diff exits 0" 0
attn_calls "$R0"
eq "no merge-base: attention isn't called" "$AC" ""
other_calls "$R0"
ere_in "no merge-base: the module still applies (detect called)" "$OC" '^detect'
report "$R0/.agent/change-report.md"
fix_not "no merge-base: no item from the demo module" "$RPT" "$A1"
fix_not "no merge-base: no item from sect" "$RPT" "$A2"

# ==== full, one repo =================================================================================================
fullrun() {  # fullrun <adapter.conf>: full in $R with no stamp before it
  rm -f "$WEB_STAMP"; av "$R" "$1" full
}
dclear "$R"; sclear "$R"
fullrun "$KDW"
out=$LAST; code "full through the wrappers: exit 0" 0
pass_n; NW=$PN; norm "$LAST"; OW=$NORM
if [[ -n "$NW" ]]; then ok; else out=$LAST; bad "full through the wrappers: a PASS (<n> steps) line"; fi

calls_reset "$R"
fullrun "$KD"
out=$LAST; code "full, exit 3: exit 0" 0
pass_n; eq "full, exit 3: PASS (<n> steps) unchanged" "$PN" "$NW"
norm "$LAST"; eq "full, exit 3: the output is the wrapped run's" "$NORM" "$OW"
attn_calls "$R"
first=$(cut -f1 <<<"$AC" | head -n1)
eq "full: the module is asked attention with the merge-base" "$first" "attention $MB"
mode=$(cut -f4 <<<"$AC" | head -n1)
eq "full: AV_MODE is full on the attention call" "$mode" full

printf '0\n' > "$R/.sect/exit"
fullrun "$KD"
out=$LAST; code "full, exit 0 silent: exit 0" 0
norm "$LAST"; eq "full, exit 0 silent: the output is the wrapped run's" "$NORM" "$OW"
sclear "$R"

printf '%s\n\n%s\n' "$A1" "$A2" > "$R/.demo/attention"
fullrun "$KD"
out=$LAST; code "full, lines: exit 0" 0
pass_n; eq "full, lines: PASS (<n> steps) unchanged (no step added)" "$PN" "$NW"
summary_ln
lnf "$LAST" "$A1"; before "full, lines: line one is printed before the summary" "$LN" "$SLN"
lnf "$LAST" "$A2"; before "full, lines: line two is printed before the summary" "$LN" "$SLN"
if [[ -f "$WEB_STAMP" ]]; then ok; else out=$LAST; bad "full, lines: the stamp is written"; fi

printf '2\n' > "$R/.demo/exit-attention"; printf 'synthetic attention crash\n' > "$R/.demo/stderr-attention"
fullrun "$KD"
names_mv "full, exit 2: fails" stack-demo
h "full, exit 2: the FAIL line is full's" '^VERIFY full: FAIL'
hn "full, exit 2: no PASS" 'VERIFY full: PASS'
if [[ -f "$WEB_STAMP" ]]; then out="stamp: $(cat "$WEB_STAMP")"; bad "full, exit 2: no stamp is written"; else ok; fi
lnf "$LAST" 'risky values in added lines'; a=$LN; lne "$LAST" '^VERIFY full: FAIL'
before "full, exit 2: the call comes after the scanners" "$a" "$LN"
dclear "$R"

# ==== a workspace (R9) =================================================================================================
PA="$WS/src/pka"; PB="$WS/src/pkb"
for r in "$PA" "$PB"; do dclear "$r"; sclear "$r"; calls_reset "$r"; done
av "$WS" "$KWS" diff
out=$LAST; code "ws baseline: diff exits 0" 0
cr; KW0=$CR_K
hn "ws baseline: no attention line" 'synthetic attention from'

printf 'synthetic attention from pka\n' > "$PA/.demo/attention"
printf 'synthetic attention from pkb\n' > "$PB/.demo/attention"
printf 'synthetic pka section line 1\nsynthetic pka section line 2\n' > "$PA/.sect/section"
for r in "$PA" "$PB"; do calls_reset "$r"; done
av "$WS" "$KWS" diff
out=$LAST; code "ws: diff exits 0" 0
cr
eq "ws: the level is RISK" "$CR_LEVEL" RISK
eq "ws: one more needing attention per repo's line" "$CR_K" "$((KW0 + 2))"
h "ws: pka's line is prefixed with its name" '^src/pka: .*stack-demo: synthetic attention from pka'
h "ws: pkb's line is prefixed with its name" '^src/pkb: .*stack-demo: synthetic attention from pkb'
hn "ws: pka's line isn't under pkb's name" '^src/pkb: .*synthetic attention from pka'
report "$WS/.agent/change-report.md"
hd=$(grep -m1 -E '^## src/pka \(' <<<"$RPT"); sect "$hd"; SA=$SC
hd=$(grep -m1 -E '^## src/pkb \(' <<<"$RPT"); sect "$hd"; SB=$SC
xin "ws: pka's item is in pka's section" "$SA" '- **stack-demo**: synthetic attention from pka'
xin "ws: pkb's item is in pkb's section" "$SB" '- **stack-demo**: synthetic attention from pkb'
fix_not "ws: pka's item isn't in pkb's section" "$SB" 'synthetic attention from pka'
ere_in "ws: pka's section has sect's heading" "$SA" '^#{3,4} sect$'
xin "ws: pka's section has sect's lines" "$SA" 'synthetic pka section line 2'
fix_not "ws: pkb's section has no pka section line" "$SB" 'synthetic pka section line'
attn_calls "$PA"; first=$(cut -f1 <<<"$AC" | head -n1)
eq "ws: pka's module gets pka's merge-base" "$first" "attention $MBA"
attn_calls "$PB"; first=$(cut -f1 <<<"$AC" | head -n1)
eq "ws: pkb's module gets pkb's merge-base" "$first" "attention $MBB"

printf '3\n' > "$PA/.demo/exit-attention"
av "$WS" "$KWS" diff
cr
eq "ws, exit 3 in pka: only pkb's line counts" "$CR_K" "$((KW0 + 1))"
hn "ws, exit 3 in pka: pka's printed line adds nothing" 'synthetic attention from pka'
rm -f "$PA/.demo/exit-attention"

rm -f "$WS_STAMP"
av "$WS" "$KWS" full
out=$LAST; code "ws full: exit 0" 0
summary_ln
lne "$LAST" '^src/pka: .*synthetic attention from pka'; before "ws full: pka's line, prefixed, before the summary" "$LN" "$SLN"
lne "$LAST" '^src/pkb: .*synthetic attention from pkb'; before "ws full: pkb's line, prefixed, before the summary" "$LN" "$SLN"
if [[ -f "$WS_STAMP" ]]; then ok; else out=$LAST; bad "ws full: the stamp is written"; fi

printf '2\n' > "$PB/.demo/exit-attention"
av "$WS" "$KWS" diff
names_mv "ws, exit 2 in pkb: diff fails" stack-demo
rm -f "$WS_STAMP"
av "$WS" "$KWS" full
names_mv "ws, exit 2 in pkb: full fails" stack-demo
hn "ws, exit 2 in pkb: no PASS" 'VERIFY full: PASS'
if [[ -f "$WS_STAMP" ]]; then out="stamp written"; bad "ws, exit 2 in pkb: no stamp"; else ok; fi
for r in "$PA" "$PB"; do dclear "$r"; sclear "$r"; done

# ==== the web mock as committed (R22) ==================================================================================
WR="$WORK/web"
new_git "$WR" main || exit 2
mkdir -p "$WR/${WEB_CONF%/*}" && : > "$WR/$WEB_CONF" || exit 2
printf '{\n  "name": "synthetic-web",\n  "version": "1.0.0",\n  "private": true\n}\n' > "$WR/package.json"
printf '{\n  "name": "synthetic-web",\n  "lockfileVersion": 3,\n  "requires": true,\n  "packages": {\n    "": {\n      "name": "synthetic-web",\n      "version": "1.0.0"\n    }\n  }\n}\n' > "$WR/package-lock.json"
printf '[project]\nname = "synthetic-py"\nversion = "0.1.0"\n' > "$WR/pyproject.toml"
git -C "$WR" add -A && git -C "$WR" commit -qm base || exit 2
git -C "$WR" checkout -q -b feature || exit 2
mkdir -p "$WR/src" "$WR/synthetic_py" || exit 2
printf 'export const app = 1;\n' > "$WR/src/app.js"
printf 'VALUE = 1\n' > "$WR/synthetic_py/__init__.py"
git -C "$WR" add -A && git -C "$WR" commit -qm change || exit 2
printf 'export const extra = 2;\n' > "$WR/src/extra.js"

rc_js=0; (cd "$WR" && AV_ROOT="$WR" "$CORE/lib/stacks/js.sh" attention "$(git rev-parse HEAD)" >/dev/null 2>&1 </dev/null) || rc_js=$?
eq "web: js answers attention with 3" "$rc_js" 3
rc_py=0; (cd "$WR" && AV_ROOT="$WR" "$CORE/lib/stacks/py.sh" attention "$(git rev-parse HEAD)" >/dev/null 2>&1 </dev/null) || rc_py=$?
eq "web: py answers attention with 3" "$rc_py" 3

av "$WR" "$KWEBW" diff
out=$LAST; code "web, wrapped: diff exits 0" 0
OUT_W=$LAST; report "$WR/.agent/change-report.md"; RPT_W=$RPT
ere_in "web, wrapped: the modules applied (affected packages listed)" "$RPT_W" '^## Affected packages$'
av "$WR" "$KWEB" diff
out=$LAST; code "web: diff exits 0" 0
report "$WR/.agent/change-report.md"
eq "web (R22): the change report is the wrapped run's, byte for byte" "$RPT" "$RPT_W"
eq "web (R22): diff's output is the wrapped run's" "$LAST" "$OUT_W"

finish
