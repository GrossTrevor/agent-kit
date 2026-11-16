#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, step commands and stub bodies are literal text for the driver: nothing may expand
# The S2a review's follow-ups (core-verify T24: R13, R15 for D-4; R21, R14's evidence for D-6). Driver runs call the
# core's driver by path ("$CORE/bin/agent-verify") in scratch git repos under $WORK, with case kits copied from the web
# mock (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped, plan.md "Pin the mock lines you depend on") and
# then given exactly the VERIFY_STACKS line the case needs. Tools are stubs in $WORK/bin; nothing reaches the network.
# Synthetic data only.
#
# D-4 (decided A): a module's targets count as covered only when its "plan <mode>" exits 0 and the plan runs at least
# one step. Through the demo module (tests/mocks/workspace/kit/stack-demo.sh, answering from $AV_ROOT/.demo/) with the
# target "src" and src/app.sh changed:
#   - no .demo/plan-fast (plan exits 3): PASS, the summary's clause is "untested: 1 files", never "nothing to check",
#     and .agent/verify/untested.txt records "file src/app.sh" (the review's r3-plan-exit3-covers.sh);
#   - a plan of need lines only: the same, the need step still run ("demotool works");
#   - control: a plan with one test step covers src/app.sh: PASS, no untested clause;
#   - two modules, one planning a step for "src", one (ns.sh, the test's own) exiting 3 for "lib": only lib/util.sh is
#     untested ("untested: 1 files"), and untested.txt names lib/util.sh and not src/app.sh.
# D-6 (decided A): a plan-line kind "suite": no SKIP name, and its log is required test evidence like "test".
#   - av_plan_check (sourced) accepts "step\tsuite\t<label>\t<dir>\t<command>"; an unknown kind is still refused;
#   - SKIP=test (and AGENT_VERIFY_SKIP naming every SKIP name) still runs a suite step, while a test step beside it is
#     skipped;
#   - a suite step whose log shows no test results fails at "test evidence in test output" (exit 1, no stamp), its log
#     named in the output, also when a test step beside it shows results; a suite step with results passes that step;
#   - the core's js module plans JS_FAST_CMD as "step\tsuite\tJS fast: <cmd>\t.\t<cmd>" (R21, the web kit runs it
#     whatever SKIP says), and through the driver with SKIP=test: JS_FAST_CMD runs, so a failing one fails the run at
#     its label with no stamp (the review's r6-js-fast-cmd-skipped-by-test.sh), a passing one passes, and a silent one
#     (without SKIP) fails at "test evidence in test output".
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD INSTALL_CMD
TAB=$'\t'
DEMO_SRC="$CORE/tests/mocks/workspace/kit/stack-demo.sh"
EV_LABEL='test evidence in test output'
MARKS="$WORK/marks"; mkdir -p "$MARKS"

# ---- Stubs ---------------------------------------------------------------------------------------------------------
printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/demotool"; chmod +x "$WORK/bin/demotool"   # need's tool
for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
# npm: install succeeds without touching the network; "run <s>" runs the script's body; everything else exits 0
cat > "$WORK/bin/npm" <<'EOF'
#!/usr/bin/env bash
case ${1:-} in
  --version|-v) echo 9.9.9 ;;
  run)
    body=$(jq -r --arg s "${2:-}" '.scripts[$s] // empty' package.json 2>/dev/null)
    [[ -n "$body" ]] || { echo "npm stub: no script ${2:-}"; exit 1; }
    exec bash -c "$body" ;;
  *) : ;;
esac
exit 0
EOF
chmod +x "$WORK/bin/npm"

# ns.sh: a module of the test's own that applies, names "lib" as its only target and has no plan for any mode (exit 3)
NS_SRC="$WORK/ns.sh"
cat > "$NS_SRC" <<'EOF'
#!/usr/bin/env bash
case ${1:-} in
  detect) echo "ns: one synthetic project" ;;
  affected) printf 'lib\tchanged\n' ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$NS_SRC"

# ---- Kits, repos, runs ---------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> [<adapter line>...]: the web mock's kit without its verify lists, the demo module and ns.sh,
  # then the lines; prints its adapter.conf
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  if [[ -f "$DEMO_SRC" ]]; then cp -p "$DEMO_SRC" "$d/stack-demo.sh" || return 2; fi
  cp -p "$NS_SRC" "$d/ns.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
mkrepo() {  # mkrepo <name> [<config line>...]: a kit-enabled repo at $WORK/<name> with src/app.sh committed, then edited,
  # so src/app.sh is always changed source. .demo/ (the cases' input) is ignored.
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" "$d/.demo" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.demo/\n' > "$d/.gitignore"
  printf 'echo one\n' > "$d/src/app.sh"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf 'echo two\n' > "$d/src/app.sh"
  printf '%s\n' "$d"
}
dreset() { rm -rf "$1/.demo" "$1/.agent"; mkdir -p "$1/.demo"; }   # dreset <repo>: no demo answers, no driver state
dput() { printf '%s' "$3" > "$1/.demo/$2"; }                         # dput <repo> <file> <content>
sl() { printf 'step\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4"; }         # sl <kind> <label> <dir> <command>
mk() { printf "echo ran >> '%s/%s'; " "$MARKS" "$1"; }               # mk <name>: a step command's marker part
marked() { [[ -s "$MARKS/$1" ]]; }

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
AVENV=()
av() {  # av <repo> <adapter> <args...>: the driver in <repo> (AVENV added to its environment), stdin /dev/null; output
  # in $out (colours stripped), exit in $rc, the summary line in $SUM
  local d=$1 k=$2 raw; shift 2
  raw=$(cd "$d" && env ${AVENV[@]+"${AVENV[@]}"} KIT_ADAPTER="$k" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  SUM=$(grep -E '^VERIFY [a-z]+: ' <<<"$out" | tail -n1)
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
fail_label() {  # FL: the label of the last 'FAIL — at "<label>"' in $out, or empty
  FL=$(grep -oE 'FAIL — at "[^"]*"' <<<"$out" | tail -n1)
  FL=${FL#FAIL — at \"}; FL=${FL%\"}
}
fails_at() {  # fails_at <name> <label>: exit 1 and the run's FAIL names exactly <label>
  fail_label
  if [[ "$rc" == 1 && "$FL" == "$2" ]]; then ok
  else bad "$1: exit 1 and FAIL at \"$2\" (exit $rc, FAIL label '$FL')"; fi
}
want_untested() {  # want_untested <name> <clause>: a PASS whose summary has exactly that untested clause ("" for none)
  local got=""
  if [[ "$SUM" =~ untested:\ ([^\)]*)\) ]]; then got=${BASH_REMATCH[1]}; fi
  if [[ "$rc" == 0 && "$SUM" == "VERIFY fast: PASS"* && "$got" == "$2" ]]; then
    if [[ -n "$2" || "$SUM" != *untested:* ]]; then ok; return 0; fi
  fi
  out="exit $rc; summary: $SUM"$'\n'"wanted: PASS, untested: '${2:-<no clause>}'"$'\n'"$out"; bad "$1"
}
unt_has() {  # unt_has <name> <repo> <line>: .agent/verify/untested.txt has that line
  local f="$2/.agent/verify/untested.txt"
  if [[ -f "$f" ]] && grep -qxF -- "$3" "$f"; then ok
  else out="untested.txt: $(cat "$f" 2>/dev/null || echo '<none>')"$'\n'"$out"; bad "$1"; fi
}
unt_hasnt() {  # unt_hasnt <name> <repo> <line>: .agent/verify/untested.txt doesn't have that line
  local f="$2/.agent/verify/untested.txt"
  if [[ -f "$f" ]] && grep -qxF -- "$3" "$f"; then out="untested.txt: $(cat "$f")"$'\n'"$out"; bad "$1"; else ok; fi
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

[[ -x "$DEMO_SRC" ]] || { out=""; bad "the demo module (tests/mocks/workspace/kit/stack-demo.sh) is executable"; finish; exit $?; }

# =================================================================================================================
# D-4: coverage counts only a module whose plan exited 0 and ran a step
KDEMO=$(mkkit demo 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh') || exit 2
R=$(mkrepo r-cover) || exit 2

# plan fast exits 3 (no .demo/plan-fast): nothing ran, so src/app.sh is untested (r3)
dreset "$R"; dput "$R" detect 'demo: one synthetic project'; dput "$R" affected "src${TAB}changed"$'\n'
av "$R" "$KDEMO" fast
want_untested "D-4, plan exits 3: PASS with 'untested: 1 files'" '1 files'
hasnt "D-4, plan exits 3: not 'PASS (nothing to check)'" 'nothing to check'
unt_has "D-4, plan exits 3: untested.txt records src/app.sh" "$R" 'file src/app.sh'

# a plan of need lines only: the need step runs, but no step line, so src/app.sh is still untested
dreset "$R"; dput "$R" detect 'demo'; dput "$R" affected "src${TAB}changed"$'\n'
dput "$R" plan-fast "need${TAB}demotool"$'\n'
av "$R" "$KDEMO" fast
has "D-4, need-only plan: the need step ran" 'demotool works'
want_untested "D-4, need-only plan: PASS with 'untested: 1 files'" '1 files'
hasnt "D-4, need-only plan: not 'PASS (nothing to check)'" 'nothing to check'
unt_has "D-4, need-only plan: untested.txt records src/app.sh" "$R" 'file src/app.sh'

# control: one step in the plan covers the module's targets
rm -f "$MARKS"/cov-*
dreset "$R"; dput "$R" detect 'demo'; dput "$R" affected "src${TAB}changed"$'\n'
dput "$R" plan-fast "$(sl test 'demo unit tests (src)' src "$(mk cov-test)echo 'demo: 3 passed'")"$'\n'
av "$R" "$KDEMO" fast
if marked cov-test; then ok; else bad "D-4 control: the plan's step ran"; fi
want_untested "D-4 control: a plan with one step covers src/app.sh (PASS, no untested clause)" ''
unt_hasnt "D-4 control: untested.txt doesn't record src/app.sh" "$R" 'file src/app.sh'

# two modules: the demo plans a step for src, ns.sh applies for lib but exits 3 for plan: only lib/util.sh is untested
KTWO=$(mkkit two 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_STACKS=@KIT@/kit/ns.sh') || exit 2
rm -f "$MARKS"/two-*
dreset "$R"; dput "$R" detect 'demo'; dput "$R" affected "src${TAB}changed"$'\n'
dput "$R" plan-fast "$(sl test 'demo unit tests (src)' src "$(mk two-test)echo 'demo: 3 passed'")"$'\n'
mkdir -p "$R/lib"; printf 'echo util\n' > "$R/lib/util.sh"
av "$R" "$KTWO" fast
if marked two-test; then ok; else bad "D-4, two modules: the demo's step ran"; fi
has "D-4, two modules: ns.sh applied (its detect note)" 'ns: one synthetic project'
want_untested "D-4, two modules: PASS with 'untested: 1 files' (lib/util.sh only)" '1 files'
unt_has "D-4, two modules: untested.txt records lib/util.sh" "$R" 'file lib/util.sh'
unt_hasnt "D-4, two modules: untested.txt doesn't record src/app.sh" "$R" 'file src/app.sh'
rm -rf "${R:?}/lib"

# =================================================================================================================
# D-6: the plan-line kind "suite"
P="$WORK/plancheck"; mkdir -p "$P"
printf 'need\tdemotool\nstep\tsuite\tsuite (root)\t.\techo "demo: 1 passed"\n' > "$P/suite.plan"
hrun "$P" 'av_plan_check "$ROOT/suite.plan"; exit $?'
code "D-6: av_plan_check accepts a step of kind suite" 0
printf 'step\tsuites\tsuite (root)\t.\techo "demo: 1 passed"\n' > "$P/near.plan"
hrun "$P" 'av_plan_check "$ROOT/near.plan"; exit $?'
code "D-6 control: av_plan_check still refuses an unknown kind" 1
has "D-6 control: the refusal names the unknown kind" "unknown step kind 'suites'"
printf 'step\tsuite\tsuite (root)\t.\n' > "$P/short.plan"
hrun "$P" 'av_plan_check "$ROOT/short.plan"; exit $?'
code "D-6: a suite line short of its command is refused like any step line" 1

# SKIP=test still runs a suite step; a test step beside it is skipped (SKIP is in effect)
R=$(mkrepo r-suite-skip 'SKIP=test') || exit 2
rm -f "$MARKS"/sk-*
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "$(sl suite 'demo suite (root)' . "$(mk sk-suite)echo 'demo: 4 passed'")
$(sl test 'demo unit tests (root)' . "$(mk sk-test)echo 'demo: 2 passed'")
"
av "$R" "$KDEMO" fast
code "D-6, SKIP=test: exit 0" 0
if marked sk-suite; then ok; else bad "D-6, SKIP=test: the suite step ran"; fi
has "D-6, SKIP=test: the suite step ran under its label" 'demo suite \(root\)'
if marked sk-test; then bad "D-6, SKIP=test: the test step beside it was skipped (SKIP in effect)"; else ok; fi

# AGENT_VERIFY_SKIP naming every SKIP name still runs it
R=$(mkrepo r-suite-skipall) || exit 2
rm -f "$MARKS"/sa-*
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "$(sl suite 'demo suite (root)' . "$(mk sa-suite)echo 'demo: 4 passed'")"$'\n'
AVENV=("AGENT_VERIFY_SKIP=lint test build mutation")
av "$R" "$KDEMO" fast
AVENV=()
code "D-6, AGENT_VERIFY_SKIP with every name: exit 0" 0
if marked sa-suite; then ok; else bad "D-6, AGENT_VERIFY_SKIP with every name: the suite step ran"; fi

# a suite step with results passes the evidence step
R=$(mkrepo r-suite-ev) || exit 2
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "$(sl suite 'demo suite (root)' . "echo 'demo: 5 passed'")"$'\n'
av "$R" "$KDEMO" fast
code "D-6, suite with results: exit 0" 0
has "D-6, suite with results: its log is test evidence (the evidence step ran)" "$EV_LABEL"
yes_file "D-6, suite with results: the stamp is written" "$R/.agent/verify-stamp"

# a silent suite step fails the evidence step, and its log is named
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "$(sl suite 'demo suite silent' . 'echo nothing to report')"$'\n'
av "$R" "$KDEMO" fast
fails_at "D-6, silent suite" "$EV_LABEL"
has "D-6, silent suite: its log is named" 'fast-[0-9]+-demo-suite-silent\.log'
no_file "D-6, silent suite: no stamp" "$R/.agent/verify-stamp"

# required, like test: a test step's results beside it don't vouch for a silent suite
dreset "$R"; dput "$R" detect 'demo'
dput "$R" plan-fast "$(sl test 'demo unit tests (root)' . "echo 'demo: 3 passed'")
$(sl suite 'demo suite silent' . 'echo nothing to report')
"
av "$R" "$KDEMO" fast
fails_at "D-6, silent suite beside a test step with results" "$EV_LABEL"
has "D-6, silent suite beside a test step: the suite's log is named" 'fast-[0-9]+-demo-suite-silent\.log'
no_file "D-6, silent suite beside a test step: no stamp" "$R/.agent/verify-stamp"

# =================================================================================================================
# D-6 in the core's js module: JS_FAST_CMD is a suite step
if ! command -v node >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
  echo "# node or jq isn't on PATH: js module cases NOT RUN"
  finish; exit $?
fi
JS="$CORE/lib/stacks/js.sh"
mkjs() {  # mkjs <name> [<config line>...]: a kit-enabled npm repo (main) with a package.json committed and
  # src/index.ts added after, so there is changed source; prints its path
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf 'node_modules/\n.agent/\n' > "$d/.gitignore"
  printf '{"name":"solo","version":"1.0.0","scripts":{"test":"echo \\"Tests: 1 passed\\""}}\n' > "$d/package.json"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf 'export const n = 1;\n' > "$d/src/index.ts"
  printf '%s\n' "$d"
}

# the plan line, from the module directly
J=$(mkjs js-plan) || exit 2
FC='echo "js fast: 1 passed"'
mkdir -p "$J/.agent/verify/js"; printf '.\tchanged\n' > "$WORK/targets"; printf 'src/index.ts\n' > "$WORK/changed"
JO=$(cd "$J" && env AV_ROOT="$J" AV_MAIN="$J" AV_MODE=fast AV_ALL=0 AV_STATE="$J/.agent/verify/js" \
  AV_CHANGED="$WORK/changed" AV_TARGETS="$WORK/targets" CORE_HOME="$CORE" KIT_DIR="$CORE/tests/mocks/web/kit" \
  JS_FAST_CMD="$FC" "$JS" plan fast 2>"$WORK/js.err" </dev/null); rc=$?
out="exit $rc"$'\n'"$JO"$'\n'"stderr: $(cat "$WORK/js.err")"
code "js, JS_FAST_CMD: plan fast exits 0" 0
got=$(printf '%s\n' "$JO" | awk -F'\t' '$1=="step" && $2!="install"')
eq "js, JS_FAST_CMD: planned as one suite step (R21)" "$got" "step${TAB}suite${TAB}JS fast: $FC${TAB}.${TAB}$FC"

KJS=$(mkkit js 'VERIFY_STACKS=js') || exit 2

# r6: SKIP=test, a failing JS_FAST_CMD: it runs and fails the run at its label, no stamp
J=$(mkjs js-r6 'SKIP=test' 'JS_FAST_CMD=echo typecheck failed; false') || exit 2
av "$J" "$KJS" fast
fails_at "js, SKIP=test, failing JS_FAST_CMD (r6)" 'JS fast: echo typecheck failed; false'
has "js, SKIP=test, failing JS_FAST_CMD: its output is shown" 'typecheck failed'
no_file "js, SKIP=test, failing JS_FAST_CMD: no stamp" "$J/.agent/verify-stamp"

# SKIP=test, a passing JS_FAST_CMD: it runs, PASS
rm -f "$MARKS"/js-*
J=$(mkjs js-skip-ok 'SKIP=test' "JS_FAST_CMD=echo ran >> $MARKS/js-fast; echo js fast: 2 passed") || exit 2
av "$J" "$KJS" fast
code "js, SKIP=test, passing JS_FAST_CMD: exit 0" 0
if marked js-fast; then ok; else bad "js, SKIP=test, passing JS_FAST_CMD: it ran"; fi
has "js, SKIP=test, passing JS_FAST_CMD: PASS" '^VERIFY fast: PASS'

# no SKIP, a silent JS_FAST_CMD: its log is required evidence
J=$(mkjs js-silent 'JS_FAST_CMD=echo all quiet') || exit 2
av "$J" "$KJS" fast
fails_at "js, silent JS_FAST_CMD" "$EV_LABEL"
no_file "js, silent JS_FAST_CMD: no stamp" "$J/.agent/verify-stamp"

finish
