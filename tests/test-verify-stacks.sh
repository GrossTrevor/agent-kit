#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, step commands and snippets are literal text for the driver: nothing may expand
# The stack module protocol (core-verify T5: R8a, R12, R16, R18, R19, R20; design.md "Stack modules"). Driver runs call
# the core's driver by path ("$CORE/bin/agent-verify"), in scratch git repos under $WORK, with case kits copied from the
# web mock (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped, plan.md "Pin the mock lines you depend on")
# and then given exactly the VERIFY_STACKS line the case needs. Tools are stubs in $WORK/bin; nothing reaches the
# network. Synthetic data only.
#   - the demo module (tests/mocks/workspace/kit/stack-demo.sh) answers every verb from $AV_ROOT/.demo/, as pinned below;
#   - a kit module by path (@KIT@ expanded) and a bare name (a module in a scratch core copy's lib/stacks/), and
#     @CORE@, all run: detect, then targets (affected, else "."), then plan <mode>, then the plan's lines;
#   - exit 3 is accepted for affected, packages and plan; detect's 1 means "doesn't apply" (no plan is run);
#   - [PROPERTY] R20, 50 seeded faults through the driver (an exit the verb doesn't allow, an unknown line kind, a step
#     line short of its five fields, an unknown step kind): exit 1, FAIL at a step whose label names the module and the
#     verb, the module's stderr shown, no step of the plan (nor need, nor EXTRA_FAST_CMD) run, and no stamp written;
#   - [PROPERTY] the sourced plan check, av_plan_check <file>, over 50 seeded plans: 0 if and only if every line is valid;
#   - a missing, a non-executable, and an unknown bare-name module fail the same way, naming the module;
#   - need lines run "<tool> works"; note and warn lines print; untested lines give R12's warning, count in
#     "untested: <k> packages" and are recorded in .agent/verify/untested.txt as "package <name>";
#   - test, property and e2e steps count as test evidence; a silent one fails at "test evidence in test output"; the
#     other kinds' logs neither need nor give evidence;
#   - SKIP and AGENT_VERIFY_SKIP by kind apply to module steps (lint, test+property, build, mutation; the other kinds
#     answer to no name), with one SKIPPED BY CONFIG line per name;
#   - the module is called with the repo root as cwd (the driver run from a subdirectory), stdin from /dev/null (the
#     driver given a pipe with data), and the AV_* environment, CORE_HOME, KIT_DIR and the exported repo config;
#   - the workspace mock as committed: its VERIFY_STACKS line, an executable demo module, and health with no FAIL.
#
# The demo module's file protocol (the implementer writes tests/mocks/workspace/kit/stack-demo.sh to match it):
#   key       for "plan <mode>" it is plan-<mode>; for "scan <sub>" scan-<sub>; for every other verb, the verb itself
#   output    if $AV_ROOT/.demo/<key> exists, it is printed to stdout byte for byte (cat), whatever the cwd
#   stderr    if $AV_ROOT/.demo/stderr-<key> exists, it is printed to stderr byte for byte
#   exit      if $AV_ROOT/.demo/exit-<key> exists, its first line is the exit status; otherwise detect exits 0 when
#             .demo/detect exists and 1 when it doesn't, and every other verb exits 0 when .demo/<key> exists and 3
#             when it doesn't. The output and stderr files are printed whatever the exit status
#   It is pure bash (#!/usr/bin/env bash), reads nothing else, and writes nothing.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME PROBE_CFG
TAB=$'\t'
DEMO_SRC="$CORE/tests/mocks/workspace/kit/stack-demo.sh"
EV_FAIL='FAIL — at "test evidence in test output"'
MARKS="$WORK/marks"; mkdir -p "$MARKS"
RANDOM=5115   # fixed seed: both property cases replay the same 50 cases every run

# ---- Stubs ---------------------------------------------------------------------------------------------------------
printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/demotool"; chmod +x "$WORK/bin/demotool"   # need's tool
for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# The probe: a synthetic module of the test's own, for the environment cases. Each call writes how it was called to
# probe-<verb words>.log beside itself (no environment needed to find it), then answers like a small module.
PROBE_SRC="$WORK/probe.sh"
cat > "$PROBE_SRC" <<'EOF'
#!/usr/bin/env bash
log="$(dirname "$0")/probe-$(printf '%s' "$*" | tr -c 'A-Za-z0-9' '-').log"
fd0=$(readlink /proc/self/fd/0 2>/dev/null || echo unknown)
stdin=$(cat)
{
  printf 'cwd\t%s\n' "$(pwd -P)"
  printf 'fd0\t%s\n' "$fd0"
  printf 'stdin\t%s\n' "$stdin"
  for k in AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE CORE_HOME KIT_DIR PROBE_CFG; do
    printf 'env\t%s=%s\n' "$k" "${!k-<unset>}"
  done
  if [[ -n "${AV_STATE:-}" && -d "$AV_STATE" ]]; then printf 'statedir\tyes\n'; fi
  if [[ -n "${AV_CHANGED:-}" && -f "$AV_CHANGED" ]]; then sed 's/^/changed\t/' "$AV_CHANGED"; fi
  if [[ -n "${AV_TARGETS:-}" && -f "$AV_TARGETS" ]]; then sed 's/^/target\t/' "$AV_TARGETS"; fi
} > "$log"
case ${1:-} in
  detect) echo "probe: one synthetic project" ;;
  affected) if [[ -f .probe/affected ]]; then cat .probe/affected; else exit 3; fi ;;
  plan) printf 'step\ttest\tprobe unit tests\t.\techo "probe: 3 passed"\n' ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$PROBE_SRC"

# ---- Kits and repos ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> [<adapter line>...]: $WORK/kits/<name>/kit, the web mock's kit without its verify lists, plus
  # the demo module (if the mock has it), the probe and a non-executable module; prints its adapter.conf
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  if [[ -f "$DEMO_SRC" ]]; then cp -p "$DEMO_SRC" "$d/stack-demo.sh" || return 2; fi
  cp -p "$PROBE_SRC" "$d/probe.sh" || return 2
  printf '#!/usr/bin/env bash\nexit 0\n' > "$d/noexec.sh"; chmod 644 "$d/noexec.sh"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
mkrepo() {  # mkrepo <name> [<config line>...]: a kit-enabled repo at $WORK/<name> with sub/ and src/app.sh committed, then
  # src/app.sh edited, so there is always changed source. .demo/ and .probe/ are ignored: they are the cases' inputs.
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/sub" "$d/src" "$d/.demo" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.demo/\n/.probe/\n' > "$d/.gitignore"
  printf 'keep\n' > "$d/sub/keep.txt"
  printf 'echo one\n' > "$d/src/app.sh"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf 'echo two\n' > "$d/src/app.sh"
  printf '%s\n' "$d"
}
dreset() { rm -rf "$1/.demo" "$1/.agent/verify-stamp"; mkdir -p "$1/.demo"; }   # dreset <repo>: no demo answers, no stamp
dput() { printf '%s' "$3" > "$1/.demo/$2"; }                                     # dput <repo> <file> <content>
sl() { printf 'step\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4"; }                     # sl <kind> <label> <dir> <command>
mk() { printf "echo ran >> '%s/%s'; " "$MARKS" "$1"; }                           # mk <name>: a step command's marker part
marked() { [[ -s "$MARKS/$1" ]]; }

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av_with() {  # av_with <driver> <dir> <args...>: a driver in <dir>, stdin /dev/null; colours stripped in $out, exit in $rc
  local drv=$1 d=$2 raw; shift 2
  raw=$(cd "$d" && "$drv" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s %s\n%s\n' "$d" "$drv" "$*" "$out"; fi
  return 0
}
av() { av_with "$AV" "$@"; }
fail_label() {  # FL: the label of the last 'FAIL — at "<label>"' in $out, or empty
  FL=$(grep -oE 'FAIL — at "[^"]*"' <<<"$out" | tail -n1)
  FL=${FL#FAIL — at \"}; FL=${FL%\"}
}
names_module_verb() {  # names_module_verb <label> <module> <verb>: the FAIL label names both
  fail_label
  if [[ -n "$FL" && "$FL" == *"$2"* && "$FL" == *"$3"* ]]; then ok
  else bad "$1: FAIL at a step naming the module ($2) and the verb ($3) (label: '$FL')"; fi
}
no_file() { if [[ -e "$2" ]]; then out="(found $2)"$'\n'"$out"; bad "$1"; else ok; fi; }
yes_file() { if [[ -s "$2" ]]; then ok; else out="(no $2)"$'\n'"$out"; bad "$1"; fi; }

# The driver's libraries, sourced as bin/agent-verify sources them: h.sh <root> <snippet>.
H="$WORK/h.sh"
cat > "$H" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT=$1; H_SNIP=$2
cd "$ROOT" || exit 2
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
MODE=${H_MODE:-fast}; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$ROOT/.agent/logs"
mkdir -p "$LOGDIR"
for h_f in "$CORE"/lib/verify/*.sh; do . "$h_f"; done
. "$H_SNIP"
EOF
hrun() {  # hrun <root> <snippet text>: output in $out (colours stripped), exit in $rc
  local raw
  printf '%s\n' "$2" > "$1/snip.sh"
  raw=$(bash "$H" "$1" "$1/snip.sh" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ h.sh %s\n%s\n' "$1" "$out"; fi
  return 0
}

if [[ -f "$CORE/lib/verify/stacks.sh" ]]; then ok; else out=""; bad "lib/verify/stacks.sh exists (design.md's layout)"; fi

# =================================================================================================================
# The demo module answers every verb from $AV_ROOT/.demo/, exactly as the header pins it (called directly)
DD="$WORK/demo-direct"; mkdir -p "$DD/.demo" "$WORK/elsewhere"
demo() {  # demo <args...>: the mock's demo module with AV_ROOT=$DD, run from another directory; $dout, $derr, $rc
  dout=$(cd "$WORK/elsewhere" && AV_ROOT="$DD" "$DEMO_SRC" "$@" 2>"$WORK/demo.err" </dev/null); rc=$?
  derr=$(cat "$WORK/demo.err")
}
if [[ -f "$DEMO_SRC" && -x "$DEMO_SRC" ]]; then
  ok
  first=$(head -n1 "$DEMO_SRC")
  eq "the demo module is pure bash (its shebang)" "$first" '#!/usr/bin/env bash'
  demo detect; out=$dout; code "demo: no .demo/detect: detect exits 1" 1
  eq "demo: no .demo/detect: detect prints nothing" "$dout" ""
  printf 'two demo packages\n' > "$DD/.demo/detect"
  demo detect; out=$dout; code "demo: .demo/detect: detect exits 0" 0
  eq "demo: detect prints .demo/detect" "$dout" "two demo packages"
  for v in packages affected rules tools paths; do
    demo "$v"; out=$dout; code "demo: no .demo/$v: $v exits 3" 3
  done
  printf 'pkgs/a\talpha\npkgs/b\tbeta\n' > "$DD/.demo/packages"
  demo packages; out=$dout; code "demo: .demo/packages: exit 0" 0
  eq "demo: packages prints .demo/packages verbatim" "$dout" "pkgs/a${TAB}alpha"$'\n'"pkgs/b${TAB}beta"
  demo plan fast; out=$dout; code "demo: no .demo/plan-fast: plan fast exits 3" 3
  printf 'note\tdemo note\nstep\ttest\tunit (a)\tpkgs/a\techo "1 passed" | cat\n' > "$DD/.demo/plan-fast"
  demo plan fast; out=$dout; code "demo: .demo/plan-fast: plan fast exits 0" 0
  eq "demo: plan fast prints .demo/plan-fast verbatim" "$dout" "$(cat "$DD/.demo/plan-fast")"
  demo plan full; out=$dout; code "demo: plan full reads .demo/plan-full, not plan-fast (exit 3)" 3
  eq "demo: plan full prints nothing without .demo/plan-full" "$dout" ""
  printf 'x.sh:1: demo-rule a finding\n' > "$DD/.demo/scan-new"
  demo scan new; out=$dout; code "demo: scan new reads .demo/scan-new" 0
  eq "demo: scan new prints .demo/scan-new" "$dout" "x.sh:1: demo-rule a finding"
  printf '7\n' > "$DD/.demo/exit-plan-fast"; printf 'demo stderr words\n' > "$DD/.demo/stderr-plan-fast"
  demo plan fast; out=$dout; code "demo: .demo/exit-plan-fast overrides the status" 7
  eq "demo: the output is still printed with an exit override" "$dout" "$(cat "$DD/.demo/plan-fast")"
  eq "demo: .demo/stderr-plan-fast goes to stderr" "$derr" "demo stderr words"
  printf '3\n' > "$DD/.demo/exit-detect"
  demo detect; out=$dout; code "demo: .demo/exit-detect overrides detect's status too" 3
  rm -f "$DD/.demo/detect"; printf '0\n' > "$DD/.demo/exit-detect"
  demo detect; out=$dout; code "demo: exit-detect 0 without .demo/detect exits 0" 0
else
  out=""; bad "tests/mocks/workspace/kit/stack-demo.sh exists and is executable"
fi

# =================================================================================================================
# A kit module by path (@KIT@ expanded): detect, targets, plan fast, then its lines, run in <root>/<dir>
KIT_PATH=$(mkkit path 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh') || exit 2
export KIT_ADAPTER=$KIT_PATH
R=$(mkrepo r-path) || exit 2
dreset "$R"; dput "$R" detect 'demo: one synthetic project'
dput "$R" plan-fast "note${TAB}demo-note-4471
warn${TAB}demo-warning-9032
need${TAB}demotool
$(sl lint 'demo lint (root)' . "$(mk path-lint)echo linted")
$(sl test 'demo unit tests (sub)' sub "$(mk path-test)pwd -P > '$MARKS/path-test-cwd'; echo 'demo: 3 passed'")
"
rm -f "$MARKS"/path-*
av "$R" fast
code "path module: fast exits 0" 0
has "path module: fast PASS" 'VERIFY fast: PASS'
has "path module: the lint step ran, under its label" 'demo lint \(root\)'
has "path module: the test step ran, under its label" 'demo unit tests \(sub\)'
has "path module: need ran as '<tool> works'" 'demotool works'
has "path module: the note line printed" 'demo-note-4471'
has "path module: the warn line printed" 'demo-warning-9032'
has "path module: its test step was evidence" 'test evidence in test output'
if marked path-lint && marked path-test; then ok; else out=$(ls "$MARKS"); bad "path module: both plan steps ran"; fi
got=$(cat "$MARKS/path-test-cwd" 2>/dev/null); want=$(cd "$R/sub" && pwd -P)
eq "path module: a step runs in <root>/<dir>" "$got" "$want"
yes_file "path module: a PASS writes the stamp" "$R/.agent/verify-stamp"

# full asks plan full, not plan fast
R=$(mkrepo r-path-full 'SKIP="semgrep gitleaks"') || exit 2
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "$(sl test 'demo fast-only' . "$(mk pf-fast)echo '3 passed'")
"
dput "$R" plan-full "$(sl build 'demo build (full)' . "$(mk pf-build)echo built")
$(sl test 'demo unit (full)' . "$(mk pf-test)echo '2 passed'")
"
rm -f "$MARKS"/pf-*
av "$R" full
code "path module, full: exit 0" 0
has "path module, full: PASS" 'VERIFY full: PASS'
if marked pf-build && marked pf-test; then ok; else bad "path module, full: plan full's steps ran"; fi
if marked pf-fast; then bad "path module, full: plan fast's steps didn't run"; else ok; fi

# =================================================================================================================
# A bare name (a module in a scratch core copy's lib/stacks/) and @CORE@ run the same way
SC="$WORK/core"; mkdir -p "$SC" || exit 2
for d in bin lib hooks templates rules VERSION; do
  if [[ -e "$CORE/$d" ]]; then cp -R "$CORE/$d" "$SC/" || exit 2; fi
done
mkdir -p "$SC/lib/stacks" || exit 2
if [[ -f "$DEMO_SRC" ]]; then cp -p "$DEMO_SRC" "$SC/lib/stacks/demo.sh" || exit 2; fi
for entry in 'demo' '@CORE@/lib/stacks/demo.sh'; do
  k=$(mkkit "bare-${entry//[^a-z]/}" "VERIFY_STACKS=$entry") || exit 2
  R=$(mkrepo "r-bare-${entry//[^a-z]/}") || exit 2
  dreset "$R"; dput "$R" detect 'demo'
  dput "$R" plan-fast "$(sl test 'demo unit (core module)' . "$(mk bare-test)echo '3 passed'")
"
  rm -f "$MARKS"/bare-*
  KIT_ADAPTER=$k av_with "$SC/bin/agent-verify" "$R" fast
  code "VERIFY_STACKS=$entry (scratch core): exit 0" 0
  has "VERIFY_STACKS=$entry (scratch core): PASS" 'VERIFY fast: PASS'
  if marked bare-test; then ok; else bad "VERIFY_STACKS=$entry (scratch core): the core module's step ran"; fi
done

# =================================================================================================================
# Exit 3 where the table allows it, and detect's 1
R=$(mkrepo r-exit3 'SKIP="semgrep gitleaks"') || exit 2
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "$(sl test 'demo unit (exit3)' . "$(mk e3-test)echo '3 passed'")
"
rm -f "$MARKS"/e3-*
av "$R" fast     # no .demo/affected: affected exits 3, so the target is "."
code "affected exits 3: still exit 0" 0
has "affected exits 3: PASS" 'VERIFY fast: PASS'
if marked e3-test; then ok; else bad "affected exits 3: the plan still ran (target '.')"; fi
dput "$R" affected "sub${TAB}demo reason
"
rm -f "$MARKS"/e3-*
av "$R" fast
code "affected prints a target: exit 0" 0
if marked e3-test; then ok; else bad "affected prints a target: the plan ran"; fi
rm -f "$R/.demo/affected" "$MARKS"/e3-*
av "$R" fast --all   # no .demo/packages: packages (if asked) exits 3
code "--all with packages exiting 3: exit 0" 0
has "--all with packages exiting 3: PASS" 'VERIFY fast: PASS'
rm -f "$R/.demo/plan-fast"
av "$R" fast
code "plan fast exits 3: exit 0" 0
has "plan fast exits 3: PASS" 'VERIFY fast: PASS'
hasnt "plan fast exits 3: no FAIL" 'FAIL'
av "$R" full
code "plan full exits 3: exit 0" 0
has "plan full exits 3: PASS" 'VERIFY full: PASS'
dreset "$R"   # no .demo/detect: detect exits 1, so the module doesn't apply and is never asked for a plan
dput "$R" plan-fast "$(sl test 'demo unit (no detect)' . "$(mk e3-nodetect)echo '3 passed'")
"
rm -f "$MARKS"/e3-*
av "$R" fast
code "detect exits 1: exit 0" 0
has "detect exits 1: PASS" 'VERIFY fast: PASS'
if marked e3-nodetect; then bad "detect exits 1: no plan was asked for or run"; else ok; fi

# =================================================================================================================
# [PROPERTY] R20 through the driver: 50 seeded faults fail at a step naming the module and verb, with its stderr,
# before any step runs, and with no stamp written
pick() { local a=("$@"); P=${a[RANDOM % ${#a[@]}]}; }
KINDS=(install typecheck lint test property build mutation e2e extra)
vline() {  # vline <marks file>: VL is one valid plan line; a step line appends to the marks file when it runs
  case $((RANDOM % 7)) in
    0|1|2) pick "${KINDS[@]}"; local k=$P; pick . sub
       VL=$(sl "$k" "demo $k step $RANDOM" "$P" "echo ran >> '$1'; echo 'demo: 3 passed'") ;;
    3) VL="need${TAB}demotool" ;;
    4) VL="note${TAB}demo note $RANDOM" ;;
    5) VL="warn${TAB}demo warning $RANDOM" ;;
    6) VL="untested${TAB}pkg-$RANDOM${TAB}no test script" ;;
  esac
}
fline() {  # fline <class 3|4|5>: FLN is one invalid plan line of that class
  case $1 in
    3) pick run Step steps exec check info error untest needs NOTE '#' skip
       FLN="$P${TAB}demo text${TAB}.${TAB}echo hi" ;;
    4) case $((RANDOM % 4)) in
         0) FLN="step" ;;
         1) FLN="step${TAB}test" ;;
         2) FLN="step${TAB}test${TAB}demo short" ;;
         3) FLN="step${TAB}test${TAB}demo short${TAB}." ;;
       esac ;;
    5) pick unit Test deploy formal scan lints publish TEST e2e2 tests unit-test check
       FLN=$(sl "$P" 'demo bad kind' . 'echo hi') ;;
  esac
}
R=$(mkrepo r-prop 'SKIP="semgrep gitleaks"' "EXTRA_FAST_CMD=echo ran >> '$MARKS/prop-extra'; echo 'extra: 3 passed'") || exit 2
BADEXIT_DETECT=(2 3 4 5 8 64 99 126)
BADEXIT_OTHER=(1 2 4 5 9 64 99 126)
p_rc=() p_label=() p_stderr=() p_ran=() p_stamp=() p_summary=()
for i in $(seq 1 50); do
  m=fast; (( RANDOM % 3 )) || m=full
  cls=$((RANDOM % 6))
  dreset "$R"; rm -f "$MARKS/prop-steps" "$MARKS/prop-extra"
  dput "$R" detect 'demo'
  tok="demo-stderr-$i-$RANDOM"
  plan="" n=$((1 + RANDOM % 4)) at=$((RANDOM % 5))
  (( cls >= 3 )) && fline "$cls"
  for j in $(seq 0 "$n"); do
    if (( cls >= 3 && j == at % (n + 1) )); then plan+="$FLN"$'\n'; fi
    vline "$MARKS/prop-steps"; plan+="$VL"$'\n'
  done
  dput "$R" "plan-$m" "$plan"
  case $cls in
    0) verb=detect; pick "${BADEXIT_DETECT[@]}"; dput "$R" exit-detect "$P"; dput "$R" stderr-detect "$tok" ;;
    1) verb=affected; pick "${BADEXIT_OTHER[@]}"; dput "$R" affected ".${TAB}demo"$'\n'
       dput "$R" exit-affected "$P"; dput "$R" stderr-affected "$tok" ;;
    2) verb=plan; pick "${BADEXIT_OTHER[@]}"; dput "$R" "exit-plan-$m" "$P"; dput "$R" "stderr-plan-$m" "$tok" ;;
    *) verb=plan; dput "$R" "stderr-plan-$m" "$tok" ;;
  esac
  printf -v desc 'case %d (%s, class %d, verb %s):\n%s' "$i" "$m" "$cls" "$verb" "      | ${plan//$'\n'/$'\n'      | }"
  av "$R" "$m"
  [[ "$rc" == 1 ]] || p_rc+=("$desc"$'\n'"    exit $rc")
  fail_label
  [[ -n "$FL" && "$FL" == *stack-demo* && "$FL" == *"$verb"* ]] || p_label+=("$desc"$'\n'"    label: '$FL'")
  grep -qF -- "$tok" <<<"$out" || p_stderr+=("$desc")
  if [[ -e "$MARKS/prop-steps" || -e "$MARKS/prop-extra" ]] || grep -qF 'demotool works' <<<"$out"; then p_ran+=("$desc"); fi
  [[ ! -e "$R/.agent/verify-stamp" ]] || p_stamp+=("$desc")
  grep -qE "VERIFY $m: FAIL" <<<"$out" || p_summary+=("$desc"$'\n'"$(tail -n3 <<<"$out")")
done
prop() {  # prop <label> <failing case descriptions...>
  local l=$1; shift
  if (( $# == 0 )); then ok; else out=$(printf '%s\n' "$@" | head -n 24); bad "[PROPERTY] R20: $l ($# of 50 cases)"; fi
}
prop "every seeded fault exits 1" "${p_rc[@]}"
prop "every seeded fault prints VERIFY <mode>: FAIL" "${p_summary[@]}"
prop "the FAIL is at a step naming the module and the verb" "${p_label[@]}"
prop "the module's stderr is shown" "${p_stderr[@]}"
prop "no step runs (plan steps, need, EXTRA_FAST_CMD) before the fault fails the run" "${p_ran[@]}"
prop "no stamp is written" "${p_stamp[@]}"

# A missing, a non-executable, and an unknown bare-name module fail the same way, naming the module
for entry in '@KIT@/kit/nope.sh|nope' '@KIT@/kit/noexec.sh|noexec' 'nosuchstack|nosuchstack'; do
  e=${entry%%|*}; name=${entry##*|}
  k=$(mkkit "bad-$name" "VERIFY_STACKS=$e") || exit 2
  R=$(mkrepo "r-bad-$name" "EXTRA_FAST_CMD=echo ran >> '$MARKS/bad-$name'; echo 'extra: 3 passed'") || exit 2
  dreset "$R"
  KIT_ADAPTER=$k av "$R" fast
  code "VERIFY_STACKS=$e: exit 1" 1
  has "VERIFY_STACKS=$e: FAIL" 'VERIFY fast: FAIL — at "'
  fail_label
  if [[ "$FL" == *"$name"* ]]; then ok; else bad "VERIFY_STACKS=$e: the FAIL step names the module ($name; label '$FL')"; fi
  no_file "VERIFY_STACKS=$e: no stamp written" "$R/.agent/verify-stamp"
  no_file "VERIFY_STACKS=$e: EXTRA_FAST_CMD didn't run" "$MARKS/bad-$name"
done

# =================================================================================================================
# [PROPERTY] the plan check, sourced: av_plan_check <file> returns 0 if and only if every line is valid
HR="$WORK/h/plancheck"; mkdir -p "$HR/sub" "$HR/plans" || exit 2
expect=()
for i in $(seq 1 50); do
  plan="" n=$((1 + RANDOM % 5)) badat=-1
  if (( RANDOM % 2 )); then badat=$((RANDOM % (n + 1))); fline $((3 + RANDOM % 3)); fi
  for j in $(seq 0 "$n"); do
    if (( j == badat )); then plan+="$FLN"$'\n'; fi
    vline "$WORK/never"; plan+="$VL"$'\n'
  done
  printf '%s' "$plan" > "$HR/plans/$i"
  if (( badat >= 0 )); then expect+=(bad); else expect+=(good); fi
done
hrun "$HR" 'declare -F av_plan_check >/dev/null || { echo "av_plan_check is not defined"; exit 9; }
for i in $(seq 1 50); do
  if av_plan_check "$ROOT/plans/$i" >/dev/null 2>&1; then echo "result $i good"; else echo "result $i bad"; fi
done'
code "av_plan_check is defined once the libraries are sourced" 0
wrong=()
for i in $(seq 1 50); do
  got=$(grep -E "^result $i (good|bad)$" <<<"$out" | awk '{print $3}')
  [[ "$got" == "${expect[$((i - 1))]}" ]] || wrong+=("plan $i: wanted ${expect[$((i - 1))]}, got '${got:-nothing}':"$'\n'"$(sed 's/^/      | /' "$HR/plans/$i")")
done
if (( ${#wrong[@]} == 0 )); then ok
else out=$(printf '%s\n' "${wrong[@]}" | head -n 30); bad "[PROPERTY] av_plan_check is 0 iff every line is valid (${#wrong[@]} of 50 wrong)"; fi

# =================================================================================================================
# need: a missing tool fails at "<tool> works", with the fix line
R=$(mkrepo r-need) || exit 2
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "need${TAB}nosuchtool-5150
$(sl test 'demo unit (need)' . "$(mk need-test)echo '3 passed'")
"
rm -f "$MARKS"/need-*
av "$R" fast
code "need for a missing tool: exit 1" 1
has "need for a missing tool: FAIL at '<tool> works'" 'FAIL — at "nosuchtool-5150 works"'
has "need for a missing tool: the fix line" 'fix: '
if marked need-test; then bad "need for a missing tool: the steps after it didn't run"; else ok; fi
no_file "need for a missing tool: no stamp" "$R/.agent/verify-stamp"

# =================================================================================================================
# untested lines: R12's warning, the summary's package count, and untested.txt's "package <name>" lines
R=$(mkrepo r-untested) || exit 2
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "untested${TAB}pkg-alpha${TAB}no test script
untested${TAB}pkg-beta${TAB}only the placeholder test script
$(sl test 'demo unit (gamma)' . "echo 'demo: 3 passed'")
"
av "$R" fast
code "untested lines: still exit 0" 0
has "untested: R12's warning for the first package" 'pkg-alpha has no tests \(no test script\) — changes there are untested'
has "untested: R12's warning for the second package" 'pkg-beta has no tests \(only the placeholder test script\) — changes there are untested'
has "untested: the summary counts both packages" 'VERIFY fast: PASS \([0-9]+ steps; untested: 2 packages'
PASS_RE=$("$CORE/bin/kit-info" get VERIFY_PASS_REGEX) || exit 2
s=$(grep -E 'VERIFY fast: (PASS|FAIL)' <<<"$out" | tail -n1)
if grep -qE -- "$PASS_RE" <<<"$s"; then ok; else out=$s; bad "untested: the summary still matches VERIFY_PASS_REGEX"; fi
u=$(cat "$R/.agent/verify/untested.txt" 2>/dev/null)
out=$u
has "untested.txt lists package pkg-alpha" '^package pkg-alpha$'
has "untested.txt lists package pkg-beta" '^package pkg-beta$'
yes_file "untested lines: a PASS still writes the stamp" "$R/.agent/verify-stamp"
dput "$R" plan-fast "untested${TAB}pkg-solo${TAB}no test script
"
av "$R" fast
has "one untested line, no steps: untested: 1 packages" 'VERIFY fast: PASS \([0-9]+ steps; untested: 1 packages'

# =================================================================================================================
# Test evidence: test, property and e2e steps count; a silent one fails; other kinds neither need nor give it
R=$(mkrepo r-evidence) || exit 2
for k in test property e2e; do
  dreset "$R"; dput "$R" detect 'demo'
  dput "$R" plan-fast "$(sl "$k" "demo $k (loud)" . "echo 'demo $k: 4 passed'")
"
  av "$R" fast
  code "a loud $k step: exit 0" 0
  has "a loud $k step: the evidence step ran on its log" 'test evidence in test output'
  l=$(cat "$R/.agent/last-tests" 2>/dev/null)
  eq "a loud $k step: .agent/last-tests says yes" "${l%% *}" yes
  dput "$R" plan-fast "$(sl "$k" "demo $k (silent)" . "echo 'demo $k: done'")
"
  rm -f "$R/.agent/verify-stamp"   # the loud run's stamp: the silent run must not write a new one
  av "$R" fast
  code "a silent $k step: exit 1" 1
  has "a silent $k step: FAIL at the evidence step" "$EV_FAIL"
  no_file "a silent $k step: no stamp" "$R/.agent/verify-stamp"
done
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "$(sl lint 'demo lint (loud)' . "echo 'lint: 3 passed'")
$(sl test 'demo unit (silent)' . "echo 'nothing to report'")
"
av "$R" fast
code "a lint log's results don't vouch for a silent test step: exit 1" 1
has "a lint log's results don't vouch for a silent test step: FAIL at the evidence step" "$EV_FAIL"
for k in install typecheck lint build mutation extra; do
  dreset "$R"; dput "$R" detect 'demo'
  dput "$R" plan-fast "$(sl "$k" "demo $k (silent)" . "echo done")
"
  av "$R" fast
  code "a silent $k step needs no evidence: exit 0" 0
  hasnt "a silent $k step: no evidence step" 'test evidence in test output'
done

# =================================================================================================================
# SKIP by kind applies to module steps (R8a): lint, test (test and property), build, mutation; the rest answer to none
allplan() {  # allplan <tag>: one step of each kind, each marking $MARKS/<tag>-<kind>; lint twice
  local k p=""
  for k in "${KINDS[@]}"; do p+=$(sl "$k" "demo $k ($1)" . "$(mk "$1-$k")echo 'demo: 3 passed'")$'\n'; done
  p+=$(sl lint "demo lint again ($1)" . "$(mk "$1-lint")echo linted")$'\n'
  printf '%s' "$p"
}
skipcase() {  # skipcase <tag> <config SKIP or -> <env AGENT_VERIFY_SKIP or -> <skipped kinds...>
  local tag=$1 cfg=$2 envs=$3 k want n r; shift 3
  if [[ "$cfg" == - ]]; then r=$(mkrepo "r-skip-$tag") || exit 2
  else r=$(mkrepo "r-skip-$tag" "SKIP=\"$cfg\"") || exit 2; fi
  dreset "$r"; dput "$r" detect 'demo'; dput "$r" plan-fast "$(allplan "$tag")"$'\n'
  rm -f "$MARKS/$tag"-*
  if [[ "$envs" == - ]]; then av "$r" fast; else AGENT_VERIFY_SKIP=$envs av "$r" fast; fi
  code "SKIP case $tag: exit 0" 0
  for k in "${KINDS[@]}"; do
    want=run; [[ " $* " == *" $k "* ]] && want=skipped
    if marked "$tag-$k"; then got=run; else got=skipped; fi
    eq "SKIP case $tag: the $k step is $want" "$got" "$want"
  done
  for n in lint test build mutation; do
    k=$(grep -cE "^! SKIPPED BY CONFIG: $n$" <<<"$out")
    if [[ " ${cfg//\"/} $envs " == *" $n "* ]]; then
      eq "SKIP case $tag: one SKIPPED BY CONFIG: $n line" "$k" 1
    else
      eq "SKIP case $tag: no SKIPPED BY CONFIG: $n line" "$k" 0
    fi
  done
  SKIP_REPO=$r
}
skipcase lint lint - lint
skipcase test test - test property
skipcase build build - build
skipcase mut mutation - mutation
skipcase none 'install typecheck e2e extra' -
skipcase avs - lint lint
no_file "AGENT_VERIFY_SKIP=lint: no stamp written" "$SKIP_REPO/.agent/verify-stamp"

# =================================================================================================================
# The module is called with the repo root as cwd, stdin from /dev/null, and the AV_* environment
KIT_PROBE=$(mkkit probe 'VERIFY_STACKS=@KIT@/kit/probe.sh') || exit 2
KD=$(readlink -f "${KIT_PROBE%/kit/adapter.conf}")
R=$(mkrepo r-probe 'PROBE_CFG=from-config' 'SKIP="semgrep gitleaks"') || exit 2
RP=$(cd "$R" && pwd -P)
CP=$(readlink -f "$CORE")
plog() { cat "$KD/kit/probe-$1.log" 2>/dev/null; }
probe_run() {  # probe_run <args...>: the driver from <repo>/sub, stdin a pipe that holds data
  local raw
  rm -f "$KD"/kit/probe-*.log
  raw=$(cd "$R/sub" && printf 'stdin-data-6613\n' | KIT_ADAPTER=$KIT_PROBE "$AV" "$@" 2>&1); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s/sub) agent-verify %s\n%s\n' "$R" "$*" "$out"; fi
}
envis() {  # envis <label> <log> <KEY> <ERE for the value>
  local v
  v=$(grep -E "^env${TAB}$3=" <<<"$2" | head -n1); v=${v#*=}
  if [[ "$v" =~ $4 ]]; then ok; else out="$3=$v"; bad "$1: $3 (wanted /$4/)"; fi
}
rq() { printf '%s' "$1" | sed 's/[][\.*^$+?(){}|/]/\\&/g'; }   # rq <text>: the text as an ERE
probe_run fast
code "probe: fast from a subdirectory: exit 0" 0
has "probe: fast PASS" 'VERIFY fast: PASS'
all=$(cat "$KD"/kit/probe-*.log 2>/dev/null)
dl=$(plog detect); pl=$(plog plan-fast); al=$(plog affected)
if [[ -n "$dl" ]]; then ok; else out=$(ls "$KD/kit"); bad "probe: detect was called"; fi
if [[ -n "$pl" ]]; then ok; else out=$(ls "$KD/kit"); bad "probe: plan fast was called"; fi
if [[ -n "$al" ]]; then ok; else out=$(ls "$KD/kit"); bad "probe: affected was called"; fi
cwds=$(grep -E "^cwd${TAB}" <<<"$all" | sort -u)
eq "probe: every call's cwd is the repo root (not the subdirectory the driver ran in)" "$cwds" "cwd${TAB}$RP"
sd=$(grep -E "^stdin${TAB}." <<<"$all")
out=$sd; if [[ -z "$sd" ]]; then ok; else bad "probe: no call read the driver's stdin (stdin is /dev/null)"; fi
if [[ -e /proc/self/fd/0 ]]; then
  f0=$(grep -E "^fd0${TAB}" <<<"$all" | sort -u)
  eq "probe: every call's stdin is /dev/null" "$f0" "fd0${TAB}/dev/null"
fi
for lg in dl pl al; do
  lv=${!lg}
  envis "probe ($lg)" "$lv" AV_ROOT "^($(rq "$RP")|$(rq "$R"))/?$"
  envis "probe ($lg)" "$lv" AV_MAIN "^($(rq "$RP")|$(rq "$R"))/?$"
  envis "probe ($lg)" "$lv" AV_MODE '^fast$'
  envis "probe ($lg)" "$lv" AV_ALL '^(|0|<unset>)$'
  envis "probe ($lg)" "$lv" AV_STATE "^($(rq "$RP")|$(rq "$R"))/\.agent/verify/probe/?$"
  envis "probe ($lg)" "$lv" CORE_HOME "^($(rq "$CP")|$(rq "$CORE"))/?$"
  envis "probe ($lg)" "$lv" KIT_DIR "^$(rq "$KD")/?$"
  envis "probe ($lg)" "$lv" PROBE_CFG '^from-config$'
  out=$lv; has "probe ($lg): AV_STATE exists as a directory" "^statedir${TAB}yes$"
done
out=$al; has "probe: AV_CHANGED, for affected, is a file listing the changed source" "^changed${TAB}(.*/)?src/app\.sh$"
out=$pl; has "probe: AV_TARGETS, for plan, is '.' when affected exits 3" "^target${TAB}\.(${TAB}.*)?$"
mkdir -p "$R/.probe"; printf 'sub\tprobe reason 31\n' > "$R/.probe/affected"
probe_run fast
pl=$(plog plan-fast)
out=$pl; has "probe: AV_TARGETS holds affected's lines" "^target${TAB}sub${TAB}probe reason 31$"
out=$pl; hasnt "probe: AV_TARGETS has no '.' when affected named a target" "^target${TAB}\.(${TAB}.*)?$"
rm -f "$R/.probe/affected"
probe_run full
pl=$(plog plan-full)
if [[ -n "$pl" ]]; then ok; else out=$(ls "$KD/kit"); bad "probe: full asks plan full"; fi
envis "probe (plan full)" "$pl" AV_MODE '^full$'
probe_run fast --all
pl=$(plog plan-fast)
envis "probe (fast --all)" "$pl" AV_ALL '^1$'

# =================================================================================================================
# The workspace mock as committed: its VERIFY_STACKS line, the demo module, and health with no FAIL
WSA="$CORE/tests/mocks/workspace/kit/adapter.conf"
c=$(grep -cxF 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' "$WSA")
eq "the workspace mock has exactly one line VERIFY_STACKS=@KIT@/kit/stack-demo.sh" "$c" 1
mkdir -p "$WORK/out"
cd "$WORK/out" || exit 2
KIT_ADAPTER=$WSA run "$CORE/bin/kit-info" health
code "workspace mock as committed: health exits 0" 0
hasnt "workspace mock as committed: no FAIL line" '^FAIL'
has "workspace mock as committed: health PASSes its VERIFY_STACKS entry" '^PASS.*VERIFY_STACKS entry .*stack-demo\.sh'

finish
