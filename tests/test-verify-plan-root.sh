#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines and step commands are literal text for the driver: nothing may expand here
# core-verify-kit T6 (R8-R11, R27; design.md §2): the workspace-root plan. At a workspace root, fast and full first ask
# each VERIFY_STACKS module "plan-root <fast|full>", once a run, with cwd and AV_ROOT the workspace root, and run the
# plan lines it prints (dir relative to the workspace root) before any per-repo step. Only when some repo has changed
# source, or with --all. Exit 3 means the module has none; any other exit but 0, or a bad plan, fails the run at a step
# naming the module and the verb. A failing root step stops the run before the per-repo steps. Root test steps' logs
# count as test evidence. With no module answering, a workspace run is as 0.3.2's; in repo mode plan-root is never asked.
#
# What the implementer provides (plan.md T6, "Needs attention" 2):
#   lib/verify/workspace.sh  av_ws_root_plan <fast|full>   workspace only (av_ws_active), else returns 0 at once. Per
#                            module: av_call <module> <name> plan-root <mode> with ROOT the workspace root, after
#                            setting AV_STATE_DIR=<ws>/.agent/verify/<name> and AV_MAIN_DIR=<ws> and emptying
#                            AV_CHANGED_FILE and AV_TARGETS_FILE (av_call reads them under set -u); 3 → next module;
#                            0 → av_plan_check, then av_run_plan; else av_stack_fail "<name> plan-root <mode>".
#   lib/verify/modes.sh      mode_fast and mode_full call "av_ws_root_plan fast" / "av_ws_root_plan full" first.
#
# What this file pins (and nothing else): the root step's label is the plan line's label, unprefixed (FAIL — at
# "<label>"); a module or plan failure's FAIL label contains the module's name and "plan-root <mode>"; the module's
# stderr is shown; the step log's name carries the label's slug, as every step's does (run.sh).
#
# The workspace ($WORK/ws, not a git repo), as in tests/test-verify-workspace.sh: .wskit/kit.conf (BASE_BRANCH=dev) and
# three repos under src/ on dev with the demo answers committed: pkga on feature/a with a committed change, pkgb clean,
# pkgc with an uncommitted change. Each repo's plan is one "unit tests" test step that appends "repo <cwd>" to
# $WORK/ran.log and prints node-test evidence. The root's .demo/ holds detect and, per case, plan-root-fast and
# plan-root-full, whose "root checks <mode>" step appends "root <cwd>" to the same ran.log. A clean workspace
# ($WORK/wsc: two repos on dev, nothing changed) is the "nothing to check" case.
# Kits are $WORK copies of a mock's kit/ with VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS dropped and one module,
# kit/demo.sh, added:
#   ws   (workspace mock)  demo.sh logs "<args>\t<cwd>\t<AV_ROOT>" to $WORK/calls.log, then runs stack-demo.sh
#   nv   (workspace mock)  demo.sh never answers plan-root (exit 3 without reading anything), else runs stack-demo.sh
#   web  (web mock)        the logger of ws, for repo mode
# Cases:
#   - fast and full: the root step runs once, before the first per-repo step; the module is asked "plan-root <mode>"
#     once, with cwd and AV_ROOT the workspace root; a root plan's dir is relative to the workspace root;
#   - a failing root step exits 1 at its label, and ran.log has no repo line;
#   - exit-plan-root-fast of 5 fails at a step naming the module and plan-root fast, its stderr shown; so does a bad
#     plan line; neither runs a step;
#   - the clean workspace without --all: "VERIFY fast: PASS (nothing to check)" and no plan-root call; with --all the
#     root step runs;
#   - a root test step printing "# pass 2" counts as evidence; one printing nothing fails at "test evidence in test
#     output", naming its log;
#   - [PROPERTY] R11, over seeded workspace states (fast or full, --all or not, pkgb and pkgc dirty or not): with no
#     plan-root-* file (exit 3), the output, the per-repo steps and the stamp are the same as with a module that never
#     answers the verb, and the stamp is kit_fingerprint <root>;
#   - repo mode on a web-mock copy with the logger: plan-root is never asked, though .demo/ holds answers for it.
# The driver runs by path ($CORE/bin/agent-verify). Stub semgrep and gitleaks in $WORK/bin. Synthetic data only;
# nothing reaches the network. Scratch branches are dev, feature/a and mainline, never main. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  AGENT_SKIP_VERIFY_GATE VENDORED_PATHS SCAN_RULE_PACKS KIT_STATUS_NOW MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG \
  AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE
TAB=$'\t'
LAST=""
RAN="$WORK/ran.log"
CALLS="$WORK/calls.log"
RANDOM=6006   # fixed seed: the property case replays the same states every run

# ---- Modules and kits ------------------------------------------------------------------------------------------------
LOGGER="$WORK/logger.sh"
cat > "$LOGGER" <<EOF
#!/usr/bin/env bash
printf '%s\t%s\t%s\n' "\$*" "\$(pwd -P)" "\${AV_ROOT:-<unset>}" >> '$CALLS'
exec "\$(dirname "\$0")/stack-demo.sh" "\$@"
EOF
NEVER="$WORK/never.sh"
cat > "$NEVER" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == plan-root ]] && exit 3
exec "$(dirname "$0")/stack-demo.sh" "$@"
EOF
mkkit() {  # mkkit <name> <mock> <module source> [<adapter line>...]: prints the kit's adapter.conf
  local d="$WORK/kits/$1/kit" mock=$2 src=$3 l; shift 3
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$mock/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/$mock/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp "$CORE/tests/mocks/workspace/kit/stack-demo.sh" "$d/stack-demo.sh" || return 2
  cp "$src" "$d/demo.sh" || return 2
  chmod 755 "$d/stack-demo.sh" "$d/demo.sh" || return 2
  printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/demo.sh' >> "$d/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
KWS=$(mkkit ws workspace "$LOGGER" 'VERIFY_STAMP=.agent/ws-stamp') || exit 2
KNV=$(mkkit nv workspace "$NEVER" 'VERIFY_STAMP=.agent/ws-stamp') || exit 2
KWEB=$(mkkit web web "$LOGGER") || exit 2

# ---- Stub scanners, for full ------------------------------------------------------------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --version) echo 1.99.0; exit 0 ;;
  scan) exit 0 ;;
  *) echo "synthetic semgrep: unknown command ${1:-}" >&2; exit 2 ;;
esac
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  version|--version) echo 8.19.0; exit 0 ;;
  git|dir) exit 0 ;;
  *) echo "synthetic gitleaks: unknown command ${1:-}" >&2; exit 1 ;;
esac
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"

# ---- Workspaces -------------------------------------------------------------------------------------------------------
REPOCMD="printf 'repo %s\n' \"\$(pwd -P)\" >> '$RAN'; echo '# pass 1'"
ROOTLOG="printf 'root %s\n' \"\$(pwd -P)\" >> '$RAN'"
demo() {  # demo <dir>: the demo module applies there; its fast and full plans are one "unit tests" step
  mkdir -p "$1/.demo" || return 2
  : > "$1/.demo/detect"
  printf 'step\ttest\tunit tests\t.\t%s\n' "$REPOCMD" > "$1/.demo/plan-fast"
  cp "$1/.demo/plan-fast" "$1/.demo/plan-full"
}
seed() {  # seed <repo>: a repo on dev with src/app.js and the demo answers committed
  mkdir -p "$1/src" || return 2
  git init -q -b dev "$1" || return 2
  printf 'export const app = 1;\n' > "$1/src/app.js"
  demo "$1" || return 2
  git -C "$1" add -A && git -C "$1" commit -qm base
}
WS="$WORK/ws"
mkdir -p "$WS/.wskit/" "$WS/.demo" || exit 2
printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
: > "$WS/.demo/detect"
for p in pkga pkgb pkgc; do seed "$WS/src/$p" || exit 2; done
git -C "$WS/src/pkga" checkout -q -b feature/a || exit 2
printf 'export const app = 2;\n' > "$WS/src/pkga/src/app.js"
git -C "$WS/src/pkga" commit -qam change || exit 2
printf 'export const app = 3;\n' > "$WS/src/pkgc/src/app.js"
STAMP="$WS/.agent/ws-stamp"

WSC="$WORK/wsc"
mkdir -p "$WSC/.wskit/" "$WSC/.demo" || exit 2
printf 'BASE_BRANCH=dev\n' > "$WSC/.wskit/kit.conf"
: > "$WSC/.demo/detect"
for p in pkga pkgb; do seed "$WSC/src/$p" || exit 2; done

rootplan() {  # rootplan <ws> <mode> <dir> <command>: the root's plan-root-<mode> is one test step, "root checks <mode>"
  printf 'step\ttest\troot checks %s\t%s\t%s\n' "$2" "$3" "$4" > "$1/.demo/plan-root-$2"
}
rootreset() { rm -f "$1"/.demo/plan-root-* "$1"/.demo/exit-plan-root-* "$1"/.demo/stderr-plan-root-*; }

# ---- Helpers ----------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <adapter> <dir> <args...>: the core's driver in <dir>; output in $out and $LAST, exit in $rc; logs start empty
  local a=$1 d=$2 raw; shift 2
  rm -f "$RAN" "$CALLS"
  raw=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC; LAST=$out
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
h() { out=$LAST; has "$@"; }
hn() { out=$LAST; hasnt "$@"; }
ranlog() {  # the ran.log lines in order, $WORK/ dropped, joined by " | "
  [[ -f "$RAN" ]] || return 0
  sed "s|$WORK/||g" "$RAN" | paste -sd'|' - | sed 's/|/ | /g'
}
grepc() {  # grepc <regex> <file>: how many lines match (0 when the file is missing)
  local n=0
  [[ -f "$2" ]] && { n=$(grep -cE -- "$1" "$2"); n=${n:-0}; }
  echo "$n"
}
rootcalls() {  # the logger's plan-root calls, $WORK/ dropped, tabs as " : ", joined by " | "
  local c=""
  [[ -f "$CALLS" ]] && c=$(grep -E '^plan-root' "$CALLS")
  [[ -n "$c" ]] || return 0
  sed "s|$WORK/||g; s|$TAB| : |g" <<<"$c" | paste -sd'|' - | sed 's/|/ | /g'
}
fail_label() {  # FL: the label of the last 'FAIL — at "<label>"' in $LAST, or empty
  FL=$(grep -oE 'FAIL — at "[^"]*"' <<<"$LAST" | tail -n1)
  FL=${FL#FAIL — at \"}; FL=${FL%\"}
}
names_module_verb() {  # names_module_verb <label> <module> <verb>
  fail_label
  if [[ -n "$FL" && "$FL" == *"$2"* && "$FL" == *"$3"* ]]; then ok
  else out=$LAST; bad "$1: FAIL at a step naming the module ($2) and the verb ($3) (label: '$FL')"; fi
}
before_repos() {  # before_repos <label> <step label>: the step's line comes before the first per-repo step's line
  local a b
  a=$(grep -nF "▶ $2" <<<"$LAST" | head -n1); a=${a%%:*}
  b=$(grep -nE '▶ src/' <<<"$LAST" | head -n1); b=${b%%:*}
  if [[ -n "$a" && -n "$b" ]] && (( a < b )); then ok
  else out="root step line: ${a:-(none)}, first repo step line: ${b:-(none)}"$'\n'"$LAST"; bad "$1"; fi
}
fp_ws() { KIT_ADAPTER="$KWS" bash -c '. "$CORE/lib/adapter.sh" && . "$CORE/lib/common.sh" && kit_fingerprint "$1"' _ "$1"; }
norm() { sed -E 's/ (ok|WARN) [0-9]+s$/ \1/' <<<"$1"; }   # norm <output>: step timings dropped

# ---- R8: fast, the root step once and first ----------------------------------------------------------------------------
rootreset "$WS"
rootplan "$WS" fast . "$ROOTLOG; echo '# pass 2'"
rootplan "$WS" full src "$ROOTLOG; echo '# pass 2'"
av "$KWS" "$WS" fast
code "ws fast: exits 0" 0
h "ws fast: PASS" '^VERIFY fast: PASS \('
eq "ws fast: the module is asked plan-root fast once, with cwd and AV_ROOT the workspace root" \
  "$(rootcalls)" "plan-root fast : ws : ws"
eq "ws fast: the root step runs once, at the workspace root, before the per-repo steps" \
  "$(ranlog)" "root ws | repo ws/src/pkga | repo ws/src/pkgc"
h "ws fast: the root step's line, unprefixed" '▶ root checks fast'
before_repos "ws fast: the root step's line comes before the first per-repo step's" "root checks fast"
hn "ws fast: no git or shell errors at the workspace root" 'fatal: not a git repository|unbound variable|: No such file or directory'

# ---- R8: full, its own plan, dir relative to the workspace root --------------------------------------------------------
av "$KWS" "$WS" full
code "ws full: exits 0" 0
h "ws full: PASS" '^VERIFY full: PASS \('
eq "ws full: the module is asked plan-root full once, with cwd and AV_ROOT the workspace root" \
  "$(rootcalls)" "plan-root full : ws : ws"
eq "ws full: the root step runs once, in <root>/src (its dir), before the per-repo steps" \
  "$(ranlog)" "root ws/src | repo ws/src/pkga | repo ws/src/pkgc"
before_repos "ws full: the root step's line comes before the first per-repo step's" "root checks full"
hn "ws full: no fast root step in full" 'root checks fast'

# ---- R9: a failing root step stops the run ----------------------------------------------------------------------------
rm -f "$STAMP"
rootplan "$WS" fast . "$ROOTLOG; echo 'synthetic root failure'; exit 4"
av "$KWS" "$WS" fast
code "a failing root step: exits 1" 1
h "a failing root step: FAIL at its label" 'VERIFY fast: FAIL — at "root checks fast"'
eq "a failing root step: it ran, and no repo step did" "$(ranlog)" "root ws"
hn "a failing root step: no per-repo step line" '▶ src/'
if [[ -e "$STAMP" ]]; then out="(found $STAMP)"; bad "a failing root step: no stamp"; else ok; fi

# ---- R9: plan-root exiting 5, and a bad plan ---------------------------------------------------------------------------
rootplan "$WS" fast . "$ROOTLOG; echo '# pass 2'"
printf '5\n' > "$WS/.demo/exit-plan-root-fast"
printf 'synthetic root plan trouble\n' > "$WS/.demo/stderr-plan-root-fast"
av "$KWS" "$WS" fast
code "plan-root fast exiting 5: exits 1" 1
names_module_verb "plan-root fast exiting 5" demo "plan-root fast"
h "plan-root fast exiting 5: the module's stderr is shown" 'synthetic root plan trouble'
eq "plan-root fast exiting 5: no step ran, at the root or in a repo" "$(ranlog)" ""
rootreset "$WS"
printf 'bogus\tline\n' > "$WS/.demo/plan-root-fast"
av "$KWS" "$WS" fast
code "a bad root plan line: exits 1" 1
names_module_verb "a bad root plan line" demo "plan-root fast"
eq "a bad root plan line: no step ran" "$(ranlog)" ""
hn "a bad root plan line: no per-repo step line" '▶ src/'

# ---- R8: a clean workspace runs nothing unless --all -------------------------------------------------------------------
rootplan "$WSC" fast . "$ROOTLOG; echo '# pass 2'"
av "$KWS" "$WSC" fast
code "clean ws fast: exits 0" 0
h "clean ws fast: nothing to check" '^VERIFY fast: PASS \(nothing to check\)'
eq "clean ws fast: plan-root isn't asked" "$(rootcalls)" ""
eq "clean ws fast: nothing ran" "$(ranlog)" ""
av "$KWS" "$WSC" fast --all
code "clean ws fast --all: exits 0" 0
eq "clean ws fast --all: plan-root fast is asked once" "$(rootcalls)" "plan-root fast : wsc : wsc"
eq "clean ws fast --all: the root step runs once, first, then every repo" \
  "$(ranlog)" "root wsc | repo wsc/src/pkga | repo wsc/src/pkgb"

# ---- R10: root test logs are test evidence -----------------------------------------------------------------------------
rootreset "$WS"
rootplan "$WS" fast . "$ROOTLOG; echo '# pass 2'"
av "$KWS" "$WS" fast
code "a root test step with '# pass 2': exits 0" 0
h "a root test step with '# pass 2': the evidence step passes" '▶ test evidence in test output ok'
rootplan "$WS" fast . "$ROOTLOG"
av "$KWS" "$WS" fast
code "a silent root test step: exits 1" 1
h "a silent root test step: FAIL at the evidence step" 'VERIFY fast: FAIL — at "test evidence in test output"'
h "a silent root test step: its log is named as printing no results" 'root-checks-fast\.log'
eq "a silent root test step: it ran, then the repos" "$(ranlog)" "root ws | repo ws/src/pkga | repo ws/src/pkgc"

# ---- R11 [PROPERTY]: no plan-root file is as a module that never answers -----------------------------------------------
rootreset "$WS"
for ((i = 1; i <= 6; i++)); do
  modes=(fast full); m=${modes[RANDOM % 2]}
  args=("$m"); (( RANDOM % 2 )) && args+=(--all)
  git -C "$WS/src/pkgb" checkout -q -- src/app.js; git -C "$WS/src/pkgc" checkout -q -- src/app.js
  (( RANDOM % 2 )) && printf 'export const app = 5;\n' > "$WS/src/pkgb/src/app.js"
  (( RANDOM % 2 )) && printf 'export const app = 6;\n' > "$WS/src/pkgc/src/app.js"
  tag="R11 case $i (${args[*]}, pkgb $(git -C "$WS/src/pkgb" status --porcelain | wc -l), pkgc $(git -C "$WS/src/pkgc" status --porcelain | wc -l))"
  av "$KNV" "$WS" "${args[@]}"; rc_nv=$rc; out_nv=$(norm "$LAST"); ran_nv=$(ranlog); st_nv=$(cat "$STAMP" 2>/dev/null)
  av "$KWS" "$WS" "${args[@]}"; rc_ws=$rc; out_ws=$(norm "$LAST"); ran_ws=$(ranlog); st_ws=$(cat "$STAMP" 2>/dev/null)
  eq "$tag: passes" "$rc_ws" 0
  eq "$tag: the same exit as a module that never answers plan-root" "$rc_ws" "$rc_nv"
  eq "$tag: the same output as a module that never answers plan-root" "$out_ws" "$out_nv"
  eq "$tag: the same per-repo steps" "$ran_ws" "$ran_nv"
  if [[ "$ran_ws" == *root* ]]; then out=$ran_ws; bad "$tag: no root step"; else ok; fi
  eq "$tag: the same stamp" "$st_ws" "$st_nv"
  eq "$tag: the stamp is kit_fingerprint <root>" "$st_ws" "$(fp_ws "$WS")"
done
git -C "$WS/src/pkgb" checkout -q -- src/app.js
printf 'export const app = 3;\n' > "$WS/src/pkgc/src/app.js"

# ---- R11: repo mode never asks plan-root -------------------------------------------------------------------------------
WR="$WORK/webrepo"
new_git "$WR" mainline || exit 2
mkdir -p "$WR/.kit" "$WR/src" || exit 2
: > "$WR/.kit/mock.conf"
printf '/.demo/\n' > "$WR/.gitignore"
printf 'echo one\n' > "$WR/src/app.sh"
git -C "$WR" add -A && git -C "$WR" commit -qm fixture || exit 2
printf 'echo two\n' > "$WR/src/app.sh"
demo "$WR" || exit 2
rootplan "$WR" fast . "$ROOTLOG; echo '# pass 2'"
rootplan "$WR" full . "$ROOTLOG; echo '# pass 2'"
for m in fast full; do
  av "$KWEB" "$WR" "$m"
  code "repo mode $m: exits 0" 0
  n=$(grepc "^plan $m$TAB" "$CALLS")
  if (( n >= 1 )); then ok; else out=$(cat "$CALLS" 2>/dev/null); bad "repo mode $m: the logging module is asked plan $m"; fi
  eq "repo mode $m: plan-root is never asked" "$(rootcalls)" ""
  eq "repo mode $m: only the repo's step ran" "$(ranlog)" "repo webrepo"
done

cd "$WORK" || exit 2
finish
