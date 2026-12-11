#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, step commands and snippets are literal text for the driver: nothing may expand
# The verify result file (core-0-8-0-review T8, tasks.md T7: R13, R14, R15; design.md §5; plan.md Needs attention 8, 9,
# 10). Every run calls the core's driver by path ("$CORE/bin/agent-verify"), in scratch repos under $WORK, on both mocks:
#   - web: a $WORK copy of tests/mocks/web/kit whose VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines are replaced by
#     the demo module (tests/mocks/workspace/kit/stack-demo.sh, copied beside it), one repo on a ship branch;
#   - workspace: a $WORK copy of tests/mocks/workspace/kit as committed, a workspace with two changed repos under src/.
# The demo module answers from each repo's (ignored) .demo/: a "demo lint" lint step and a "unit tests" test step.
# semgrep, gitleaks, bwrap, codex and the Claude CLI are stubs first on PATH; nothing reaches the network. Synthetic data.
#   - R13: fast and full, passing and failing (a failing step; in full a failing scanner, which scan_step records), a
#     step the AGENT_VERIFY_SKIP list skips, a may-be-missing lint step that isn't installed, "nothing to check", and
#     audit (web). Each leaves <root>/.agent/logs/<mode>-result.json that `kit-info result-check` accepts: kind verify,
#     verdict pass on exit 0 and fail on exit 1, subject.mode the mode, findings empty, summary the printed VERIFY line
#     without colour codes and its "  logs: …" tail, and steps in order: one per ▶ line (its label and status; ok or
#     WARN is ok, FAIL is fail, "SKIPPED: not installed" is skipped) with a log relative to the root that exists, named
#     .agent/logs/<mode>-<NN>-…, plus each step the skip list skipped (status skipped, no log) where it was skipped;
#   - what writes none: diff, a diff that fails through fail_now (its report path is a directory), paths, and the kit
#     mode "baseline" on the workspace mock: no <mode>-result.json, and no other result file is added or removed;
#   - R14: a stale pass file is gone (a fail file is there) after a later failing run; a run killed mid-step (a step
#     blocked on a fifo, SIGKILL to the driver) has removed the stale pass file before that step and leaves none;
#     [PROPERTY] 200 seeded sequences of pass, fail and kill runs through a sourced run.sh in a child bash (as
#     tests/test-verify-stacks.sh sources it): after each run, a verdict-pass file exists only if that run exited 0
#     (and a pass run leaves pass, a fail run fail, a killed run none). PROP_SEED=<n> replays a seed;
#   - R15: for every R13 and write-none case, stdout, stderr and the exit status equal a scratch core copy's whose
#     av_result (the writer, lib/verify/run.sh) is shadowed by a no-op appended to its run.sh, run against run (the copy's
#     path is read as the core's, and the step lines' " <n>s" timings as one value); the copy itself writes no file;
#   - the write failing: with fast-result.json a non-empty directory, exactly one "agent-verify: could not write …"
#     line on stderr, and otherwise stdout, stderr and the exit status as the control's; the directory is untouched.
# SHOW=1 prints each run. KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
WORK=$(cd -P "$WORK" && pwd)   # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME AGENT_SKIP_VERIFY_GATE VENDORED_PATHS SCAN_RULE_PACKS AV_REPO_LABEL MOCK_MODE_EXIT MOCK_MODE_MARK \
  MOCK_MODE_ENV
AV="$CORE/bin/agent-verify"
KI="$CORE/bin/kit-info"
DEMO_SRC="$CORE/tests/mocks/workspace/kit/stack-demo.sh"
TAB=$'\t'
FLAGS="$WORK/flags"; OUTD="$WORK/out"
mkdir -p "$FLAGS" "$OUTD" || exit 2

# ---- Stubs -----------------------------------------------------------------------------------------------------------
# semgrep: works; its scan exits 1 (findings) while $FLAGS/semgrep-finds exists. gitleaks: 8.19, no leaks.
cat > "$WORK/bin/semgrep" <<EOF
#!/usr/bin/env bash
[[ "\${1:-}" == --version ]] && { echo 1.99.0; exit 0; }
if [[ -e "$FLAGS/semgrep-finds" ]]; then echo "synthetic-rule: a synthetic finding"; exit 1; fi
exit 0
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case ${1:-} in version|--version) echo 8.19.0 ;; git|dir) echo "no leaks found" ;; *) exit 1 ;; esac
exit 0
EOF
CLI_NAME="clau""de"
for t in bwrap codex "$CLI_NAME" node make; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; done
chmod +x "$WORK/bin/"* || exit 2
for t in semgrep gitleaks bwrap codex "$CLI_NAME"; do
  got=$(command -v "$t"); eq "the stub $t is first on PATH" "$got" "$WORK/bin/$t"
done

# ---- The kits --------------------------------------------------------------------------------------------------------
KW="$WORK/kits/web/kit"
mkdir -p "$KW" && cp -R "$CORE/tests/mocks/web/kit/." "$KW/" || exit 2
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$KW/adapter.conf" || exit 2
cp -p "$DEMO_SRC" "$KW/stack-demo.sh" || exit 2
printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' >> "$KW/adapter.conf"
A_WEB="$KW/adapter.conf"
KS="$WORK/kits/ws/kit"
mkdir -p "$KS" && cp -R "$CORE/tests/mocks/workspace/kit/." "$KS/" || exit 2
A_WS="$KS/adapter.conf"
chmod +x "$KW/stack-demo.sh" "$KS/stack-demo.sh" "$KS/mode-baseline.sh" || exit 2

# ---- The control: a scratch core copy whose writer is a no-op ----------------------------------------------------------
CTL="$WORK/ctl"
mkdir -p "$CTL" || exit 2
for d in bin lib hooks templates rules VERSION; do
  if [[ -e "$CORE/$d" ]]; then cp -R "$CORE/$d" "$CTL/" || exit 2; fi
done
printf '\n%s\n' 'av_result() { :; }   # test-verify-result-0-8-0: the control writes no result file' >> "$CTL/lib/verify/run.sh"
# The shadow holds: with every lib/verify file sourced as the driver sources them, av_result is the no-op.
got=$(cd "$WORK" && KIT_ADAPTER="$A_WEB" bash -c '
  set -uo pipefail; ROOT=$PWD; MODE=fast; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$PWD/ctl-probe"; mkdir -p "$LOGDIR"
  . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/kit-common.sh"
  for f in "$1"/lib/verify/*.sh; do . "$f"; done
  declare -f av_result' _ "$CTL" 2>&1)
eq "the control's av_result is the appended no-op" "$(tr -s ' \n' ' ' <<<"$got")" "av_result () { : } "

# ---- The repos -------------------------------------------------------------------------------------------------------
sl() { printf 'step\t%s\t%s\t.\t%s\n' "$1" "$2" "$3"; }   # sl <kind> <label> <command>: a plan line
LINT_OK=$(sl lint 'demo lint' 'echo linted')
TEST_OK=$(sl test 'unit tests' "echo '# pass 1'")
TEST_BAD=$(sl test 'unit tests' "echo 'synthetic failure'; exit 1")
plan() {  # plan <repo> <line>...: the demo module applies there (the whole repo affected); plan-fast and plan-full are the lines
  mkdir -p "$1/.demo" || return 2
  : > "$1/.demo/detect"
  printf '.\tthe whole repo\n' > "$1/.demo/affected"
  local r=$1; shift
  printf '%s\n' "$@" > "$r/.demo/plan-fast"
  cp "$r/.demo/plan-fast" "$r/.demo/plan-full"
}
R="$WORK/app"
new_git "$R" main >/dev/null || exit 2
mkdir -p "$R/.kit" "$R/src" || exit 2
printf 'BASE_BRANCH=main\nE2E_FRAMEWORK=none\nE2E_NONE_REASON=a synthetic test repo\n' >"$R/.kit/mock.conf"
printf '/.demo/\n' > "$R/.gitignore"
printf 'echo one\n' > "$R/src/app.sh"
git -C "$R" add -A && git -C "$R" commit -qm base || exit 2
git -C "$R" checkout -q -b ship/result || exit 2
printf 'echo two\n' > "$R/src/app.sh"
git -C "$R" commit -qam change || exit 2

WS="$WORK/ws"
mkdir -p "$WS/.wskit" || exit 2
printf 'BASE_BRANCH=dev\nE2E_FRAMEWORK=none\nE2E_NONE_REASON=a synthetic test workspace\n' >"$WS/.wskit/kit.conf"
for p in pkga pkgb; do
  r="$WS/src/$p"
  mkdir -p "$r/src" && git init -q -b dev "$r" || exit 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  printf '/.demo/\n' > "$r/.gitignore"
  git -C "$r" add -A && git -C "$r" commit -qm base || exit 2
done
git -C "$WS/src/pkga" checkout -q -b feature/a || exit 2
printf 'export const app = 2;\n' > "$WS/src/pkga/src/app.js"
git -C "$WS/src/pkga" commit -qam change || exit 2
printf 'export const app = 3;\n' > "$WS/src/pkgb/src/app.js"
WS_REPOS=("$WS/src/pkga" "$WS/src/pkgb")
plan_all() { local r; for r in "${WS_REPOS[@]}"; do plan "$r" "$@" || return 2; done; }

# ---- Running a case --------------------------------------------------------------------------------------------------
# A case: CD (where the driver runs), CA (KIT_ADAPTER), CROOT (the root it verifies), CARGS (its arguments), CASE_ENV
# (extra NAME=value), CNAME (the case's name, used in messages).
decolor() { sed -E $'s/\033\\[[0-9;]*m//g' "$1"; }
vrun() {  # vrun <core> <tag>: the driver of <core> for the case; stdout and stderr in $OUTD/<tag>.out and .err; VRC
  local core=$1 tag=$2
  ( cd "$CD" && exec env KIT_ADAPTER="$CA" ${CASE_ENV[@]+"${CASE_ENV[@]}"} "$core/bin/agent-verify" "${CARGS[@]}" ) \
    > "$OUTD/$tag.out" 2> "$OUTD/$tag.err" < /dev/null
  VRC=$?
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify %s  [exit %s]\n' "$CD" "$core" "${CARGS[*]}" "$VRC"; cat "$OUTD/$tag.out" "$OUTD/$tag.err"; fi
  return 0
}
normed() {  # normed <file> [ctl]: the text with the control's path read as the core's and step timings as one value
  local t
  t=$(sed -E 's/^(.*▶.*) [0-9]+s$/\1 <n>s/' "$1")
  [[ "${2:-}" != ctl ]] || t=${t//"$CTL"/"$CORE"}
  printf '%s' "$t"
}
results_list() { local f; for f in "$CROOT"/.agent/logs/*-result.json; do printf '%s\n' "${f##*/}"; done; }
same_as_control() {  # same_as_control: the control run for the case, compared with the real run already in $OUTD/real.*
  local rrc=$VRC n rf="$CROOT/.agent/logs/${CARGS[0]}-result.json" kept=0
  rm -rf "$OUTD/kept.json"
  if [[ -f "$rf" ]]; then mv "$rf" "$OUTD/kept.json" && kept=1; fi   # the real run's file, put back after the control
  vrun "$CTL" ctl
  eq "$CNAME (R15): the exit status equals the control's" "$rrc" "$VRC"
  eq "$CNAME (R15): stdout equals the control's" "$(normed "$OUTD/real.out")" "$(normed "$OUTD/ctl.out" ctl)"
  eq "$CNAME (R15): stderr equals the control's" "$(normed "$OUTD/real.err")" "$(normed "$OUTD/ctl.err" ctl)"
  n=$(results_list | grep -cxF "${CARGS[0]}-result.json" || true)
  eq "$CNAME: the control (its writer a no-op) writes no ${CARGS[0]}-result.json" "$n" 0
  if (( kept )); then mv -f "$OUTD/kept.json" "$rf"; fi
  VRC=$rrc
}

KINDS=" install typecheck lint test suite property build mutation e2e extra "
want_kind() {  # want_kind <bare label>: the kind a known step has, or nothing
  case "$1" in
    'demo lint'|'demo lint (may be missing)') echo lint ;;
    'unit tests'|'test evidence in test output') echo test ;;
    'rule packs exist'|'semgrep, new findings'|'gitleaks works'|'secret scan, branch commits'|'risky values in added lines') echo extra ;;
  esac
}
# check_result <want exit> [<skipped label>...]: the real run in $OUTD/real.* left a result file that holds R13
check_result() {
  local want=$1; shift
  local mode=${CARGS[0]} f="$CROOT/.agent/logs/${CARGS[0]}-result.json" txt sumline n_sum verdict want_v doc
  local -a skips=("$@") bars=() js=() logged=() unlogged=()
  local i k row label kind status hasl log bl wk nn want_status
  out=$(cat "$OUTD/real.out" "$OUTD/real.err"); rc=$VRC
  code "$CNAME: exits $want" "$want"
  txt=$(decolor "$OUTD/real.out")
  if [[ ! -f "$f" ]]; then
    out="$(ls -la "$CROOT/.agent/logs" 2>&1)"; bad "$CNAME (R13): .agent/logs/$mode-result.json is written"; return 0
  fi
  ok
  out=$("$KI" result-check "$f" 2>&1); rc=$?
  code "$CNAME (R13): kit-info result-check accepts $mode-result.json" 0
  doc=$(jq -c . "$f" 2>&1) || { out=$doc; bad "$CNAME: $mode-result.json is JSON"; return 0; }
  eq "$CNAME: schema" "$(jq -r '.schema' <<<"$doc")" "agent-kit-result/1"
  eq "$CNAME: kind verify" "$(jq -r '.kind' <<<"$doc")" "verify"
  eq "$CNAME: subject.mode is the mode" "$(jq -r '.subject.mode // "(none)"' <<<"$doc")" "$mode"
  eq "$CNAME: findings is empty" "$(jq -c '.findings' <<<"$doc")" "[]"
  verdict=$(jq -r '.verdict' <<<"$doc")
  case $VRC in 0) want_v=pass ;; 1) want_v=fail ;; *) want_v="(exit $VRC: none)" ;; esac
  eq "$CNAME (R13): the verdict matches exit $VRC" "$verdict" "$want_v"
  n_sum=$(grep -cE "^VERIFY $mode: (PASS|FAIL)" <<<"$txt" || true)
  eq "$CNAME: exactly one VERIFY line printed" "$n_sum" 1
  sumline=$(grep -E "^VERIFY $mode: (PASS|FAIL)" <<<"$txt" | head -n1)
  sumline=${sumline%%  logs: *}
  eq "$CNAME (R13): summary is the printed VERIFY line, no colours, no logs tail" "$(jq -r '.summary' <<<"$doc")" "$sumline"

  # the ▶ lines: label TAB status
  local btxt jtxt
  btxt=$(sed -nE 's/^▶ (.*) (ok [0-9]+s|WARN [0-9]+s|FAIL|SKIPPED: not installed)$/\1\t\2/p' <<<"$txt") || { bad "$CNAME: read the ▶ lines"; return 0; }
  [[ -z "$btxt" ]] || mapfile -t bars <<<"$btxt"
  eq "$CNAME: every ▶ line has a known ending" "${#bars[@]}" "$(grep -c '^▶ ' <<<"$txt" || true)"
  jtxt=$(jq -r '.steps[] | [.label, .kind, .status, (if has("log") then "L" else "N" end), (.log // "")] | @tsv' <<<"$doc") \
    || { out=$jtxt; bad "$CNAME: read the result's steps"; return 0; }
  [[ -z "$jtxt" ]] || mapfile -t js <<<"$jtxt"
  for row in "${js[@]}"; do
    IFS=$TAB read -r label kind status hasl log <<<"$row"
    if [[ "$hasl" == L ]]; then logged+=("$row"); else unlogged+=("$row"); fi
  done
  eq "$CNAME (R13): one step per ▶ line plus each skipped step" "${#js[@]}" "$(( ${#bars[@]} + ${#skips[@]} ))"
  eq "$CNAME (R13): one step with a log per ▶ line" "${#logged[@]}" "${#bars[@]}"
  for (( i = 0; i < ${#bars[@]} && i < ${#logged[@]}; i++ )); do
    IFS=$TAB read -r label kind status hasl log <<<"${logged[i]}"
    bl=${bars[i]%%"$TAB"*}; k=${bars[i]#*"$TAB"}
    case $k in ok*|WARN*) want_status=ok ;; FAIL) want_status=fail ;; *) want_status=skipped ;; esac
    eq "$CNAME (R13): step $((i + 1)) is the ▶ line's, in order" "$label" "$bl"
    eq "$CNAME (R13): step $((i + 1)) ($bl) status" "$status" "$want_status"
    printf -v nn '%02d' "$((i + 1))"
    if [[ "$log" == ".agent/logs/$mode-$nn-"*.log && -f "$CROOT/$log" ]]; then ok
    else out="log: $log"; bad "$CNAME (R13): step $((i + 1)) ($bl): its log is .agent/logs/$mode-$nn-….log, relative to the root, and exists"; fi
  done
  # the skip list's steps: no log, status skipped, where they were skipped (the same repo's unit tests come next)
  local -a got_skips=()
  for row in "${unlogged[@]}"; do
    IFS=$TAB read -r label kind status hasl log <<<"$row"
    got_skips+=("$label")
    eq "$CNAME (R13): skipped step $label: status skipped" "$status" skipped
  done
  eq "$CNAME (R13): the steps without a log are the skip list's" "${got_skips[*]}" "${skips[*]}"
  for (( i = 0; i < ${#js[@]}; i++ )); do
    IFS=$TAB read -r label kind status hasl log <<<"${js[i]}"
    bl=${label##*: }
    wk=$(want_kind "$bl")
    if [[ -n "$wk" ]]; then eq "$CNAME (R13): step $label: kind" "$kind" "$wk"
    elif [[ -n "$kind" && "$KINDS" == *" $kind "* ]]; then ok
    else out="kind: '$kind'"; bad "$CNAME (R13): step $label: a step kind"; fi
    if [[ "$hasl" == N ]]; then
      local nxt=${js[i + 1]:-}
      nxt=${nxt%%"$TAB"*}
      eq "$CNAME (R13): skipped $label is where it was skipped (its unit tests follow)" "$nxt" "${label%demo lint}unit tests"
    fi
  done
  return 0
}
real_case() {  # real_case <want exit> [<skipped label>...]: the real run, its result file, then the control
  vrun "$CORE" real
  check_result "$@"
  same_as_control
}
none_case() {  # none_case <want exit>: the real run writes no result file (no <mode>-result.json, the list unchanged)
  local before after
  before=$(results_list)
  vrun "$CORE" real
  out=$(cat "$OUTD/real.out" "$OUTD/real.err"); rc=$VRC
  code "$CNAME: exits $1" "$1"
  after=$(results_list)
  if [[ -e "$CROOT/.agent/logs/${CARGS[0]}-result.json" ]]; then bad "$CNAME (R13): writes no ${CARGS[0]}-result.json"; else ok; fi
  eq "$CNAME (R13): no result file is added or removed" "$after" "$before"
  same_as_control
}
use_web() { CD=$R; CROOT=$R; CA=$A_WEB; CASE_ENV=(); }
use_ws() { CD=$WS; CROOT=$WS; CA=$A_WS; CASE_ENV=(); }

# =================================================================================================================
# R13 + R15, web
use_web
plan "$R" "$LINT_OK" "$TEST_OK"
CNAME="web fast pass"; CARGS=(fast); real_case 0
CNAME="web fast, a failing step (after a pass)"; plan "$R" "$LINT_OK" "$TEST_BAD"; CARGS=(fast)
vrun "$CORE" real
check_result 1
v=$(jq -r '.verdict' "$R/.agent/logs/fast-result.json" 2>/dev/null || echo none)
eq "web (R14): the earlier run's pass file is gone after a failing run (the file says fail)" "$v" fail
same_as_control
CNAME="web fast, AGENT_VERIFY_SKIP=lint"; plan "$R" "$LINT_OK" "$TEST_OK"; CARGS=(fast); CASE_ENV=(AGENT_VERIFY_SKIP=lint)
real_case 0 "demo lint"
CASE_ENV=()
CNAME="web fast, a may-be-missing lint step not installed"
plan "$R" "$(printf 'step\tlint\tdemo lint (may be missing)\t.\tno-such-demo-linter --check\tmay-be-missing')" "$TEST_OK"
CARGS=(fast); real_case 0
# nothing to check: the branch's change set aside (on main, no changed source), and no module applies
CNAME="web fast, nothing to check"; rm -rf "$R/.demo"; git -C "$R" checkout -q main || exit 2; CARGS=(fast); real_case 0
out=$(decolor "$OUTD/real.out"); has "$CNAME: the summary says nothing to check" '^VERIFY fast: PASS \(nothing to check\)'
git -C "$R" checkout -q ship/result || exit 2
plan "$R" "$LINT_OK" "$TEST_OK"
CNAME="web full pass"; CARGS=(full); real_case 0
CNAME="web full, a failing scanner"; : > "$FLAGS/semgrep-finds"; CARGS=(full); real_case 1
out=$(decolor "$OUTD/real.out")
has "$CNAME: the run went on past the scanner and failed at it" '^VERIFY full: FAIL — at "semgrep, new findings"'
has "$CNAME: the scanners after it ran" 'secret scan, branch commits'
rm -f "$FLAGS/semgrep-finds"
CNAME="web full, a failing step"; plan "$R" "$LINT_OK" "$TEST_BAD"; CARGS=(full); real_case 1
plan "$R" "$LINT_OK" "$TEST_OK"
CNAME="web audit"; CARGS=(audit); real_case 0

# What writes none, web
CNAME="web diff"; CARGS=(diff); none_case 0
CNAME="web diff failing through fail_now"; rm -rf "$R/.agent/change-report.md"; mkdir -p "$R/.agent/change-report.md/x" || exit 2; CARGS=(diff); none_case 1
out=$(decolor "$OUTD/real.out"); has "$CNAME: fails at writing the report" '^VERIFY diff: FAIL — at "write the report"'
rm -rf "$R/.agent/change-report.md"
CNAME="web paths"; CARGS=(paths); none_case 0

# =================================================================================================================
# R13 + R15, workspace
use_ws
plan_all "$LINT_OK" "$TEST_OK"
CNAME="ws fast pass"; CARGS=(fast); real_case 0
CNAME="ws fast, a failing step"; plan "$WS/src/pkgb" "$LINT_OK" "$TEST_BAD"; CARGS=(fast); real_case 1
plan_all "$LINT_OK" "$TEST_OK"
CNAME="ws fast, AGENT_VERIFY_SKIP=lint"; CARGS=(fast); CASE_ENV=(AGENT_VERIFY_SKIP=lint)
real_case 0 "src/pkga: demo lint" "src/pkgb: demo lint"
CASE_ENV=()
# nothing to check: every repo's change set aside (pkga on dev, pkgb's edit kept aside), and no module applies
CNAME="ws fast, nothing to check"; for r in "${WS_REPOS[@]}"; do rm -rf "$r/.demo"; done
git -C "$WS/src/pkga" checkout -q dev || exit 2
cp "$WS/src/pkgb/src/app.js" "$WORK/pkgb-app.js" && git -C "$WS/src/pkgb" checkout -q -- src/app.js || exit 2
CARGS=(fast); real_case 0
out=$(decolor "$OUTD/real.out"); has "$CNAME: the summary says nothing to check" '^VERIFY fast: PASS \(nothing to check\)'
git -C "$WS/src/pkga" checkout -q feature/a || exit 2
cp "$WORK/pkgb-app.js" "$WS/src/pkgb/src/app.js" || exit 2
plan_all "$LINT_OK" "$TEST_OK"
CNAME="ws full pass"; CARGS=(full); real_case 0
CNAME="ws full, a failing scanner"; : > "$FLAGS/semgrep-finds"; CARGS=(full); real_case 1
out=$(decolor "$OUTD/real.out"); has "$CNAME: fails at the scanners" '^VERIFY full: FAIL — at "src/pkga: semgrep, new findings"'
rm -f "$FLAGS/semgrep-finds"

# What writes none, workspace
CNAME="ws diff"; CARGS=(diff); none_case 0
CNAME="ws paths"; CARGS=(paths); none_case 0
CNAME="ws kit mode baseline"; CARGS=(baseline); none_case 0
out=$(cat "$OUTD/real.out"); has "$CNAME: the kit's mode script ran" '^env: AV_KIT_MODE=1$'

# =================================================================================================================
# The write failing (web): fast-result.json is a non-empty directory
use_web
CNAME="web fast, the result path a directory"; CARGS=(fast)
rm -rf "$R/.agent/logs/fast-result.json"
vrun "$CTL" ctl
mkdir -p "$R/.agent/logs/fast-result.json" || exit 2
printf 'synthetic keep\n' > "$R/.agent/logs/fast-result.json/keep"
vrun "$CORE" real
eq "$CNAME (R15): the exit status equals the control's" "$VRC" 0
eq "$CNAME (R15): stdout equals the control's" "$(normed "$OUTD/real.out")" "$(normed "$OUTD/ctl.out" ctl)"
cw=$(grep -c '^agent-verify: could not write ' "$OUTD/real.err" || true)
out=$(cat "$OUTD/real.err")
eq "$CNAME (R15): exactly one 'agent-verify: could not write …' line on stderr" "$cw" 1
has "$CNAME: the line names the file" '^agent-verify: could not write .*fast-result\.json'
rest=$(grep -v '^agent-verify: could not write ' "$OUTD/real.err" || true)
eq "$CNAME (R15): stderr is otherwise the control's" "$rest" "$(normed "$OUTD/ctl.err" ctl)"
inside=$(cd "$R/.agent/logs/fast-result.json" 2>/dev/null && find . -mindepth 1 | LC_ALL=C sort)
eq "$CNAME: nothing is written inside the directory" "$inside" "./keep"
eq "$CNAME: the directory's file is untouched" "$(cat "$R/.agent/logs/fast-result.json/keep" 2>&1)" "synthetic keep"
rm -rf "$R/.agent/logs/fast-result.json"

# =================================================================================================================
# R14: a run killed mid-step (web). A one-step plan whose step records its pid and blocks reading a fifo.
STALE='{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"VERIFY fast: PASS (1 steps)","findings":[],"steps":[]}'
use_web
plan "$R" "$TEST_OK"
CNAME="web fast before the kill"; CARGS=(fast)
vrun "$CORE" real
check_result 0
f="$R/.agent/logs/fast-result.json"
[[ -f "$f" ]] || printf '%s\n' "$STALE" > "$f"   # a stale pass file, whatever wrote it
KD="$WORK/kill"; mkdir -p "$KD" && mkfifo "$KD/fifo" || exit 2
plan "$R" "$(sl test 'blocked step' "printf '%s\n' \"\$\$\" > '$KD/pid'; exec cat '$KD/fifo'")"
( cd "$R" && exec env KIT_ADAPTER="$A_WEB" "$AV" fast ) > "$OUTD/kill.out" 2> "$OUTD/kill.err" < /dev/null &
dpid=$!
for (( i = 0; i < 600; i++ )); do [[ -s "$KD/pid" ]] && break; sleep 0.05; done
if [[ -s "$KD/pid" ]]; then ok; else out=$(cat "$OUTD/kill.out" "$OUTD/kill.err"); bad "R14 kill: the blocked step started"; fi
if [[ -e "$f" ]]; then out=$(cat "$f"); bad "R14 kill: the stale pass file is gone before the first step ends"; else ok; fi
{ kill -KILL "$dpid"; wait "$dpid"; } 2>/dev/null; krc=$?
spid=$(cat "$KD/pid" 2>/dev/null); [[ -z "$spid" ]] || kill -KILL "$spid" 2>/dev/null
eq "R14 kill: the driver was killed" "$krc" 137
if [[ -e "$f" ]]; then out=$(cat "$f"); bad "R14 kill: the killed run leaves no result file"; else ok; fi
plan "$R" "$LINT_OK" "$TEST_OK"

# =================================================================================================================
# R14 [PROPERTY]: 200 seeded sequences of pass, fail and kill runs, each a child bash that sources the driver's
# libraries as bin/agent-verify does (h.sh, as in tests/test-verify-stacks.sh) and runs one step, then finish.
H="$WORK/h.sh"
cat > "$H" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT=$1; H_SNIP=$2
cd "$ROOT" || exit 2
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
MODE=fast; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$ROOT/.agent/logs"
mkdir -p "$LOGDIR"
for h_f in "$CORE"/lib/verify/*.sh; do . "$h_f"; done
. "$H_SNIP"
EOF
PR="$WORK/prop"; mkdir -p "$PR" || exit 2
printf '%s\n' 'step test "the one step" true' 'finish' > "$PR/pass.sh"
printf '%s\n' 'step test "the one step" false' > "$PR/fail.sh"
printf '%s\n' 'step test "the one step" kill -KILL "$$"' > "$PR/kill.sh"
SEED=${PROP_SEED:-8080}
RANDOM=$SEED
PF="$PR/.agent/logs/fast-result.json"
prop_bad="" n_runs=0 n_pass=0 n_fail=0 n_kill=0
for (( c = 1; c <= 200 && ${#prop_bad} == 0; c++ )); do
  rm -rf "$PR/.agent"; mkdir -p "$PR/.agent/logs"
  seq_txt=""
  if (( RANDOM % 2 )); then printf '%s\n' "$STALE" > "$PF"; seq_txt="stale-pass"; fi
  len=$(( RANDOM % 3 + 1 ))
  for (( j = 0; j < len; j++ )); do
    case $(( RANDOM % 3 )) in 0) k="pass" ;; 1) k="fail" ;; *) k="kill" ;; esac
    seq_txt+=" $k"
    { KIT_ADAPTER="$A_WEB" bash "$H" "$PR" "$PR/$k.sh" > /dev/null < /dev/null; } 2>/dev/null; prc=$?
    n_runs=$((n_runs + 1))
    v=none; [[ -e "$PF" ]] && v=$(jq -r '.verdict' "$PF" 2>/dev/null || echo unreadable)
    case $k in
      pass) n_pass=$((n_pass + 1)); want="0 pass" ;;
      fail) n_fail=$((n_fail + 1)); want="1 fail" ;;
      kill) n_kill=$((n_kill + 1)); want="137 none" ;;
    esac
    if [[ "$v" == pass && "$prc" != 0 ]] || [[ "$prc $v" != "$want" ]]; then
      prop_bad="seed $SEED, case $c, sequence [$seq_txt]: run $((j + 1)) ($k) exited $prc and left verdict '$v' (wanted '$want')"
      break
    fi
  done
done
if [[ -z "$prop_bad" ]]; then ok
else out="replay with PROP_SEED=$SEED"; bad "R14 [PROPERTY]: a verdict-pass file exists only after a run that exited 0: $prop_bad"; fi
if [[ -n "$prop_bad" ]] || (( c > 200 && n_pass > 0 && n_fail > 0 && n_kill > 0 )); then ok
else out="runs $n_runs: pass $n_pass, fail $n_fail, kill $n_kill"; bad "R14 [PROPERTY]: 200 cases ran, each kind of run among them"; fi

finish
