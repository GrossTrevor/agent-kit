#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines and config lines are literal text for the driver
# Regression cases for the S2a review findings on core-verify: a plan step that reads stdin must not eat the plan
# (R13), config names that make the driver run a program or change its own state are reserved (R7), and --all gives
# every target the reason "all packages (--all)" (R21). Scratch repos under $WORK; synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE KIT_DIR CORE_HOME \
  GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_KEY_1 GIT_CONFIG_VALUE_1
for t in claude node make; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
strip() { sed 's/\x1b\[[0-9;]*m//g'; }

# mkkit <adapter line>...: a case kit from the web mock without its VERIFY_* and FORMATTERS lines, plus the given lines
mkkit() {
  K="$WORK/kitroot"; rm -rf "$K"; mkdir -p "$K"
  cp -r "$CORE/tests/mocks/web/kit" "$K/kit"
  cp "$CORE/tests/mocks/workspace/kit/stack-demo.sh" "$K/kit/stack-demo.sh"; chmod +x "$K/kit/stack-demo.sh"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$K/kit/adapter.conf"
  local l; for l in "$@"; do printf '%s\n' "$l" >> "$K/kit/adapter.conf"; done
  export KIT_ADAPTER="$K/kit/adapter.conf"
}
# mkrepo [<config line>...]: $R, kit-enabled, main plus branch feat with src/a.txt committed
mkrepo() {
  R="$WORK/repo"; rm -rf "$R"; mkdir -p "$R/.kit"
  git init -q -b main "$R"
  printf 'BASE_BRANCH=main\n' > "$R/.kit/mock.conf"
  local l; for l in "$@"; do printf '%s\n' "$l" >> "$R/.kit/mock.conf"; done
  printf '# r\n' > "$R/README.md"
  git -C "$R" add -A; git -C "$R" commit -qm init
  git -C "$R" checkout -q -b feat
  mkdir -p "$R/src"; printf 'one\n' > "$R/src/a.txt"
  git -C "$R" add -A; git -C "$R" commit -qm change
}
demo_repo() {  # demo_repo [<config line>...]: mkrepo plus the demo module's detect file, ignored by git
  mkrepo "$@"
  mkdir -p "$R/.demo"; echo '.demo/' >> "$R/.git/info/exclude"; : > "$R/.demo/detect"
}
av() { local raw; raw=$(cd "$R" && "$AV" "$@" 2>&1); rc=$?; out=$(strip <<<"$raw"); }

# ---- 1. a step that reads stdin must not eat the rest of the plan --------------------------------------------------
mkkit 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh'
demo_repo
printf 'step\ttest\tunit tests (reads stdin)\t.\techo "3 passed"; cat >/dev/null\n' > "$R/.demo/plan-fast"
printf 'step\tlint\tlint (failing)\t.\tfalse\n' >> "$R/.demo/plan-fast"
printf 'untested\tpkg-b\tno test script\n' >> "$R/.demo/plan-fast"
av fast
code "plan: a stdin-reading step doesn't hide the failing step after it" "$rc" 1
has "plan: fails at the later lint step" 'FAIL — at "lint \(failing\)"'
hasnt "plan: not a PASS" 'PASS'
if [[ -f "$R/.agent/verify-stamp" ]]; then out="stamp written"; bad "plan: no stamp after the failure"; else ok; fi

# ---- 2. GIT_* is reserved: no config line makes the driver's git run a program -------------------------------------
mkkit
MARK="$WORK/config-ran-a-program"
mkrepo 'GIT_CONFIG_COUNT=1' 'GIT_CONFIG_KEY_0=core.fsmonitor' "GIT_CONFIG_VALUE_0=touch $MARK; false"
av fast
if [[ -e "$MARK" ]]; then out="the marker file exists"; bad "git env: config ran a program inside the driver's git"; else ok; fi
has "git env: the line is warned about" 'GIT_CONFIG_COUNT is reserved'
has "git env: every GIT_ line is warned about" 'GIT_CONFIG_VALUE_0 is reserved'

# ---- 3. bash control variables and driver state are reserved --------------------------------------------------------
mkkit
mkrepo 'EXTRA_FAST_CMD=false' 'FUNCNEST=2'
av fast
code "reserved: FUNCNEST can't turn a failing check into a pass" "$rc" 1
has "reserved: FUNCNEST warned" 'FUNCNEST is reserved'
has "reserved: the documented EXTRA_FAST_CMD still runs" 'FAIL'

mkkit 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh'
demo_repo 'AV_COVER=.' 'UNTESTED_FILES=0' 'TEST_LOGS=x' 'OPTIND=9' 'TMOUT=1' 'POSIXLY_CORRECT=1'
printf 'pkg\tchanged\n' > "$R/.demo/affected"
printf 'step\ttest\tunit\tpkg\techo "3 passed"\n' > "$R/.demo/plan-fast"
mkdir -p "$R/pkg"; git -C "$R" add -A >/dev/null; git -C "$R" commit -qm pkg >/dev/null 2>&1
av fast
has "reserved: AV_COVER warned" 'AV_COVER is reserved'
has "reserved: UNTESTED_FILES warned" 'UNTESTED_FILES is reserved'
has "reserved: TEST_LOGS warned" 'TEST_LOGS is reserved'
has "reserved: OPTIND warned" 'OPTIND is reserved'
has "reserved: TMOUT warned" 'TMOUT is reserved'
has "reserved: POSIXLY_CORRECT warned" 'POSIXLY_CORRECT is reserved'
has "reserved: a file outside every target is still untested" 'untested:'

mkkit
mkrepo 'SKIP=lint' 'REQUIRE_TESTS=0' 'EXTRA_FAST_CMD=echo hi' 'TEST_EVIDENCE_REGEX=passed' 'JS_FOO=1' 'INSTALL_CMD=true'
av fast
hasnt "documented keys: none is reserved" 'is reserved'
has "documented keys: EXTRA_FAST_CMD ran" 'PASS'

# ---- 4. --all gives each target the reason "all packages (--all)" -------------------------------------------------
mkkit 'VERIFY_STACKS=@KIT@/kit/probe.sh'
cat > "$K/kit/probe.sh" <<'EOF'
#!/usr/bin/env bash
# a module whose plan notes the targets file it was given
case $1 in
  detect) exit 0 ;;
  packages) printf 'pkgs/a\t@demo/a\npkgs/b\t@demo/b\n' ;;
  affected) exit 3 ;;
  plan) while IFS= read -r l; do printf 'note\ttarget[%s]\n' "$l"; done < "$AV_TARGETS" ;;
esac
EOF
chmod +x "$K/kit/probe.sh"
mkrepo
av fast --all
has "--all: the first target's reason" 'target\[pkgs/a.all packages \(--all\)\]'
has "--all: the second target's reason" 'target\[pkgs/b.all packages \(--all\)\]'
hasnt "--all: no package name as a reason" '@demo/'

finish
