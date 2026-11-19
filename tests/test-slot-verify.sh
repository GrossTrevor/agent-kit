#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# capability-slots T4 (R8, R16-R20, R31, R36's e2e half; D-3 A): `agent-verify e2e` dispatches on the e2e slot's state.
# Every run calls the core's driver by path ("$CORE/bin/agent-verify e2e") in scratch git repos under $WORK, with stdin
# from /dev/null and an explicit PATH: $WORK/sys mirrors the PATH the test started with, minus docker, npx, bats, hurl,
# maestro, tlc and mockwright, so "missing" really is missing. $WORK/bin/mockwright (the web mock's kit-added framework
# tool) and $WORK/stub-docker/docker are synthetic; a run puts either or both first.
# Kits: copies of the mocks' kit/ without their E2E_FRAMEWORK, E2E_FRAMEWORK_DIRS, VERIFY_STACKS, VERIFY_GRAPHS and
# FORMATTERS lines, plus exactly what a case needs (the demo stack module, which answers from $AV_ROOT/.demo/).
#
# The contract this pins (the wording around it is the implementer's):
#   invalid   FAIL before anything runs: no service, no module, no command. The FAIL line names the file and the key
#             to fix, and the output carries design 4.5's message, "e2e: E2E_FRAMEWORK=<v> in <file> ...".
#   declined  "e2e: none (<reason>)", nothing runs (not even the services), and "VERIFY e2e: PASS (nothing to check)".
#   unfilled  the warning "e2e: no framework chosen" (repeated under "warnings:"), then today's behaviour: E2E_CMD, else
#             the modules' plan e2e steps, else "no stack module plans e2e"; generic test evidence; a PASS.
#   filled    services first (exactly `docker compose -f <file> up -d --wait`), then E2E_CMD, else the modules' planned
#             e2e steps, else the framework's CMD in the root with the filter appended. The TOOL probe comes right
#             before that CMD and only then (D-3 A): a missing tool FAILs naming it, with the framework's INSTALL text.
#             Evidence: E2E_EVIDENCE_REGEX when set; else the framework's EVIDENCE for its CMD, and the generic test
#             evidence (TEST_EVIDENCE_REGEX or its default) for E2E_CMD or a module's step. No evidence: FAIL under
#             REQUIRE_TESTS=1, a PASS with a warning about it under 0. Nothing to run (no E2E_CMD, no module plans an
#             e2e step, FILES match nothing): the warning "e2e: <framework> chosen but no e2e tests here (looked for
#             <globs>)" and a PASS, with no probe and no command.
#   sources   environment, local:<file>, repo:<file> and kit all fill the slot.
#   workspace from inside a repo, the workspace root's REPO_CONFIG choice applies (R31) and the framework runs in that
#             repo; at the workspace root, still "run e2e from inside one repo", and nothing runs.
#   R10       no run changes the stamp's content or mtime, or leaves a temporary stamp beside it.
# Synthetic data only. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD PROTECTED_TESTS ENV_FALLBACK_FROM VERIFY_STACKS VERIFY_GRAPHS \
  FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES REQUIRED_TOOLS VERIFY_STAMP E2E_CMD E2E_COMPOSE E2E_FILTER \
  FORMAL_MODEL E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_NONE_REASON E2E_EVIDENCE_REGEX

# ---- PATH: a mirror of the system's, minus the e2e tools and docker; the stubs beside it ------------------------------
HIDE=(docker npx bats hurl maestro tlc mockwright)
SYS="$WORK/sys"; ST_DOCKER="$WORK/stub-docker"; FX="$WORK/fx"
mkdir -p "$SYS" "$ST_DOCKER" "$FX"
IFS=: read -ra pdirs <<<"$PATH"
for d in "${pdirs[@]}"; do
  [[ -n "$d" && -d "$d" && "$d" != "$WORK/bin" && "$d" != "$CORE/bin" ]] || continue
  find "$d" -mindepth 1 -maxdepth 1 ! -type d -print0 2>/dev/null | xargs -0 -r ln -s -t "$SYS" -- 2>/dev/null
done
for t in "${HIDE[@]}"; do rm -f "$SYS/$t"; done
for t in git jq bash realpath; do
  [[ -e "$SYS/$t" ]] || { out="$t is not on this box's PATH"; bad "precondition: $t is available"; finish; exit 2; }
done

DOCKER_LOG="$WORK/docker.log"; SEQ="$WORK/seq.log"; E2E_LOG="$WORK/e2e.log"; MW_LOG="$WORK/mw.log"
MW_MODE="$WORK/mw-mode"
{
  printf '#!/usr/bin/env bash\nDOCKER_LOG=%q\nSEQ=%q\n' "$DOCKER_LOG" "$SEQ"
  cat <<'EOF'
args=() prev="" f=""
for a in "$@"; do
  if [[ "$prev" == -f ]]; then f=$a; args+=(F); else args+=("$a"); fi
  prev=$a
done
if [[ -n "$f" ]]; then
  if [[ "$f" == /* ]]; then f=$(realpath -m -- "$f"); else f=$(realpath -m -- "$PWD/$f"); fi
fi
printf '%s\t%s\n' "${args[*]}" "$f" >> "$DOCKER_LOG"
echo docker >> "$SEQ"
echo "Container synthetic-db  Started"
exit 0
EOF
} > "$ST_DOCKER/docker"
# mockwright: records "mockwright" in $SEQ and "<physical cwd>\t<args>" in $MW_LOG; $MW_MODE's first line decides:
#   evidence (or no file)  "mockwright: 3 passed", rc 0 (the framework's EVIDENCE)
#   silent                 "mockwright finished", rc 0 (no evidence of any kind)
#   generic                "Tests  4 passed (4)", rc 0 (generic test evidence, not the framework's)
#   custom                 "synthetic-ok 7", rc 0 (neither; only a custom E2E_EVIDENCE_REGEX matches)
#   fail                   "mockwright: 1 failed, synthetic journey broke", rc 1
{
  printf '#!/usr/bin/env bash\nSEQ=%q\nMW_LOG=%q\nMW_MODE=%q\n' "$SEQ" "$MW_LOG" "$MW_MODE"
  cat <<'EOF'
echo mockwright >> "$SEQ"
printf '%s\t%s\n' "$(pwd -P)" "$*" >> "$MW_LOG"
m=evidence
[[ -f "$MW_MODE" ]] && IFS= read -r m < "$MW_MODE"
case "$m" in
  silent) echo "mockwright finished" ;;
  generic) echo "Tests  4 passed (4)" ;;
  custom) echo "synthetic-ok 7" ;;
  fail) echo "mockwright: 1 failed, synthetic journey broke"; exit 1 ;;
  *) echo "mockwright: 3 passed" ;;
esac
exit 0
EOF
} > "$WORK/bin/mockwright"
chmod +x "$ST_DOCKER/docker" "$WORK/bin/mockwright"
P_MW="$ST_DOCKER:$WORK/bin:$CORE/bin:$SYS"   # mockwright on PATH
P_NOMW="$ST_DOCKER:$CORE/bin:$SYS"           # mockwright missing
for t in "${HIDE[@]}"; do
  if [[ -e "$SYS/$t" ]]; then out="$SYS/$t"; bad "precondition: $t is hidden"; fi
done
got=$(PATH="$P_NOMW" command -v mockwright) || got=""
eq "precondition: mockwright isn't on the PATH without the stub" "$got" ""
got=$(PATH="$P_MW" command -v mockwright) || got=""
eq "precondition: the stub mockwright is on the PATH with it" "$got" "$WORK/bin/mockwright"

# Synthetic commands; each records its tag in $SEQ and "<tag>\t<cwd>\t<args>" in $E2E_LOG.
mkfx() {  # mkfx <name> <tag> <exit> <line printed>
  {
    printf '#!/usr/bin/env bash\nSEQ=%q\nE2E_LOG=%q\n' "$SEQ" "$E2E_LOG"
    printf 'echo %q >> "$SEQ"\n' "$2"
    printf 'printf %%s\\\\t%%s\\\\t%%s\\\\n %q "$(pwd -P)" "$*" >> "$E2E_LOG"\n' "$2"
    printf 'echo %q\nexit %d\n' "$4" "$3"
  } > "$FX/$1"
  chmod +x "$FX/$1"
}
mkfx e2e-ok.sh e2e-cmd 0 'Tests  4 passed (4)'
mkfx e2e-tests3.sh e2e-cmd 0 'Tests: 3'
mkfx e2e-custom.sh e2e-cmd 0 'synthetic-ok 7'
mkfx mod1-e2e.sh mod1-e2e 0 '3 passed (3.1s)'
mkfx mod1-silent.sh mod1-e2e 0 'synthetic module suite finished'
mkfx mod1-custom.sh mod1-e2e 0 'synthetic-ok 5'

# ---- Pin the mock lines this test depends on --------------------------------------------------------------------------
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"; MWF="$CORE/tests/mocks/web/kit/e2e/mockwright.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for l in 'VERIFY_STAMP=.agent/verify-stamp' 'REPO_CONFIG=.kit/mock.conf' 'REPO_CONFIG=.agent/mock.local.conf' \
  'ENABLE_MARKER=.kit/mock.conf'; do
  c=$(grep -cxF -- "$l" "$WEB_A"); eq "the web mock has the line $l" "$c" 1
done
for l in 'TOOL=mockwright' 'INSTALL=put the mockwright stub on PATH (the contract tests do)' 'CMD=mockwright run e2e' \
  'FILES=e2e/**/*.mock' 'EVIDENCE=^mockwright: [1-9][0-9]* passed'; do
  c=$(grep -cxF -- "$l" "$MWF"); eq "the mockwright framework file has the line $l" "$c" 1
done
c=$(grep -cE '^SCRIPT=' "$MWF"); eq "the mockwright framework file has no SCRIPT" "$c" 0
for l in 'ENABLE_MARKER=.wskit/kit.conf' 'REPO_CONFIG=.wskit/kit.conf' 'WORKSPACE_REPOS=src/*' \
  'WORKSPACE_MODE=multi-repo-workspace'; do
  c=$(grep -cxF -- "$l" "$WS_A"); eq "the workspace mock has the line $l" "$c" 1
done
c=$(grep -cE '^VERIFY_STAMP=' "$WS_A"); eq "the workspace mock sets no VERIFY_STAMP" "$c" 0
c=$(grep -cE '^LABEL=' "$CORE/lib/slots/e2e/playwright.conf"); eq "the core ships a playwright framework file" "$c" 1
c=$(grep -cxF 'TOOL=npx' "$CORE/lib/slots/e2e/playwright.conf"); eq "playwright's TOOL is npx" "$c" 1

# ---- Kits ---------------------------------------------------------------------------------------------------------------
DROP='^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)='
mkkit() {  # mkkit <mock: web|workspace> <name> [<adapter line>...]: the mock's kit/ without DROP's lines, plus these
  local m=$1 d="$WORK/kits/$2/kit" l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE "$DROP" "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  [[ -f "$d/stack-demo.sh" ]] || cp -p "$CORE/tests/mocks/workspace/kit/stack-demo.sh" "$d/stack-demo.sh" || return 2
  chmod +x "$d/stack-demo.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
K_WEB=$(mkkit web web 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh') || exit 2
K_KITMW=$(mkkit web kitmw 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' \
  'E2E_FRAMEWORK=mockwright') || exit 2
K_WS=$(mkkit workspace ws 'E2E_FRAMEWORK=bats' 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' 'VERIFY_STAMP=.agent/ws-stamp') || exit 2
mkdir -p "$WORK/kits/ws/kit/e2e" && cp -p "$MWF" "$WORK/kits/ws/kit/e2e/mockwright.conf" || exit 2

# ---- Helpers ------------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
ENVS=()
avr() {  # avr <adapter.conf> <PATH> <dir> [args]: agent-verify e2e in <dir> with ENVS; $out without colours, $rc
  local k=$1 p=$2 d=$3 raw; shift 3
  : > "$DOCKER_LOG"; : > "$SEQ"; : > "$E2E_LOG"; : > "$MW_LOG"
  raw=$(cd "$d" && env "${ENVS[@]}" PATH="$p" KIT_ADAPTER="$k" "$AV" e2e "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify e2e %s\nexit %s\n%s\n' "$d" "${ENVS[*]}" "$*" "$rc" "$out"; fi
  ENVS=()
  return 0
}
filehas() {  # filehas <name> <file> <ERE>
  if grep -qE -- "$3" "$2" 2>/dev/null; then ok; else
    local o=$out; out="$2:"$'\n'"$(cat "$2" 2>/dev/null)"$'\n'"wanted /$3/"$'\n'"output:"$'\n'"$o"; bad "$1"; out=$o; fi
}
lines() { local n=0 l; while IFS= read -r l || [[ -n "$l" ]]; do n=$((n + 1)); done < "$1"; echo "$n"; }
seq_is() {  # seq_is <name> <expected, one word a line, joined by spaces>
  local got; got=$(tr '\n' ' ' < "$SEQ"); got=${got% }
  eq "$1" "$got" "$2"
}
passed() {  # passed <tag>
  code "$1: exit 0" 0
  has "$1: PASS" '^VERIFY e2e: PASS'
}
failed() {  # failed <tag> <ERE the FAIL line must match after "FAIL">
  code "$1: exit 1" 1
  has "$1: FAIL line" "^VERIFY e2e: FAIL.*$2"
  hasnt "$1: not a PASS" '^VERIFY e2e: PASS'
}
no_docker() { eq "$1: no services were started" "$(lines "$DOCKER_LOG")" 0; }
TAB=$'\t'

STAMP_EPOCH=1700000000
stamp_reset() { printf 'synthetic-stamp-0001\n' > "$1" && touch -d "@$STAMP_EPOCH" "$1"; }
stamp_untouched() {  # stamp_untouched <tag> <stamp file>
  local f=$2 s
  eq "$1 R10: the stamp's content is untouched" "$(cat "$f" 2>/dev/null)" synthetic-stamp-0001
  eq "$1 R10: the stamp's mtime is untouched" "$(stat -c %Y "$f" 2>/dev/null)" "$STAMP_EPOCH"
  s=("$f"*)
  eq "$1 R10: no temporary stamp left beside it" "${#s[@]}" 1
}

# =========================================================================================================================
# The web mock: a repo's main checkout, on a feature branch, with a stamp
R="$WORK/web"
new_git "$R" main || exit 2
mkdir -p "$R/.kit" "$R/apps/edge" "$R/.agent"
printf '# synthetic repo config\n' > "$R/.kit/mock.conf"
printf 'synthetic app\n' > "$R/apps/edge/README.md"
printf '/.demo/\n/e2e/\n/*.yml\n' > "$R/.gitignore"
git -C "$R" add -A && git -C "$R" commit -qm fixture || exit 2
git -C "$R" checkout -q -b feature || exit 2
RR=$(realpath -m -- "$R")
STAMP="$R/.agent/verify-stamp"

cfg() {  # cfg [<line>...]: the committed repo config holds exactly these lines; no local file
  local l
  printf '# synthetic repo config\n' > "$R/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$R/.kit/mock.conf"; done
  rm -f "$R/.agent/mock.local.conf"
}
cfg_local() { printf '%s\n' "$@" > "$R/.agent/mock.local.conf"; }
journey_on() { mkdir -p "$R/e2e/flows" && printf 'synthetic journey\n' > "$R/e2e/flows/checkout.mock"; }
journey_off() { rm -rf "$R/e2e"; }
compose_on() { printf 'services: {}\n' > "$R/docker-compose.dev.yml"; }
compose_off() { rm -f "$R/docker-compose.dev.yml"; }
mw() { printf '%s\n' "$1" > "$MW_MODE"; }
demo_plan() {  # demo_plan [<plan line>...]: the demo module detects, and plans these e2e lines
  local d="$R/.demo" l
  rm -rf "$d"; mkdir -p "$d"
  printf 'synthetic project\n' > "$d/detect"
  : > "$d/plan-e2e"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/plan-e2e"; done
}
demo_off() { rm -rf "$R/.demo"; mkdir -p "$R/.demo"; printf 'synthetic project\n' > "$R/.demo/detect"; }  # answers 3
L_MOD1="step${TAB}e2e${TAB}demo e2e${TAB}.${TAB}bash $FX/mod1-e2e.sh"
L_MOD1S="step${TAB}e2e${TAB}demo e2e${TAB}.${TAB}bash $FX/mod1-silent.sh"
L_MOD1C="step${TAB}e2e${TAB}demo e2e${TAB}.${TAB}bash $FX/mod1-custom.sh"
INSTALL_RE='put the mockwright stub on PATH \(the contract tests do\)'

# ---- invalid (R20): FAIL before anything runs, naming the file and the key --------------------------------------------
# Everything that could run is there: the services, a module's e2e step, the tool, its tests.
inv_setup() { compose_on; demo_plan "$L_MOD1"; journey_on; mw evidence; stamp_reset "$STAMP"; }
inv_nothing_ran() {
  seq_is "$1: nothing ran (no module step, no framework command)" ''
  no_docker "$1"
  eq "$1: mockwright never ran" "$(lines "$MW_LOG")" 0
  stamp_untouched "$1" "$STAMP"
}

T="invalid: none without E2E_NONE_REASON"
inv_setup; cfg 'E2E_FRAMEWORK=none'
avr "$K_WEB" "$P_MW" "$R"
failed "$T" '\.kit/mock\.conf.*E2E_NONE_REASON'
has "$T: design 4.5's E2 message" 'e2e: E2E_FRAMEWORK=none in \.kit/mock\.conf needs E2E_NONE_REASON'
inv_nothing_ran "$T"

T="invalid: custom without E2E_CMD"
inv_setup; cfg 'E2E_FRAMEWORK=custom'
avr "$K_WEB" "$P_MW" "$R"
failed "$T" '\.kit/mock\.conf.*E2E_CMD'
has "$T: design 4.5's E3 message" 'e2e: E2E_FRAMEWORK=custom in \.kit/mock\.conf needs E2E_CMD'
inv_nothing_ran "$T"

T="invalid: custom without E2E_CMD, set in the local file"
inv_setup; cfg; cfg_local 'E2E_FRAMEWORK=custom'
avr "$K_WEB" "$P_MW" "$R"
failed "$T" '\.agent/mock\.local\.conf.*E2E_CMD'
has "$T: the message names the local file" 'e2e: E2E_FRAMEWORK=custom in \.agent/mock\.local\.conf needs E2E_CMD'
inv_nothing_ran "$T"

T="invalid: a framework this kit doesn't know"
inv_setup; cfg 'E2E_FRAMEWORK=nosuchfw'
avr "$K_WEB" "$P_MW" "$R"
failed "$T" 'E2E_FRAMEWORK=nosuchfw in \.kit/mock\.conf'
has "$T: design 4.5's E1 message" "e2e: E2E_FRAMEWORK=nosuchfw in \\.kit/mock\\.conf isn't a framework this kit knows"
inv_nothing_ran "$T"
cfg

# ---- declined (R18) -----------------------------------------------------------------------------------------------------
T="declined: none with a reason"
inv_setup; cfg 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic library, no user journeys'
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
has "$T: the reason" 'e2e: none \(synthetic library, no user journeys\)'
has "$T: nothing to check" '^VERIFY e2e: PASS \(nothing to check\)'
inv_nothing_ran "$T"
compose_off

# ---- filled (R16, R17, R8) ----------------------------------------------------------------------------------------------
T="filled: mockwright, its tests print the framework's evidence"
cfg 'E2E_FRAMEWORK=mockwright'; journey_on; demo_off; mw evidence; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
seq_is "$T: the framework's command ran, once" mockwright
filehas "$T: CMD ran in the root, as written" "$MW_LOG" "^$RR${TAB}run e2e\$"
hasnt "$T: no 'no framework chosen' warning" 'no framework chosen'
hasnt "$T: no 'chosen but no e2e tests' warning" 'chosen but no e2e tests'
no_docker "$T"
stamp_untouched "$T" "$STAMP"

T="filled: the filter is appended, run from a subdirectory"
stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R/apps/edge" checkout-flow
passed "$T"
filehas "$T: CMD ran in the root with the filter" "$MW_LOG" "^$RR${TAB}run e2e checkout-flow\$"
eq "$T: one run" "$(lines "$MW_LOG")" 1
stamp_untouched "$T" "$STAMP"

T="filled: the dev services start first"
compose_on; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
seq_is "$T: docker, then the framework's command" 'docker mockwright'
eq "$T: docker compose -f <file> up -d --wait" "$(cut -f1 "$DOCKER_LOG")" 'compose -f F up -d --wait'
eq "$T: the compose file" "$(cut -f2 "$DOCKER_LOG")" "$RR/docker-compose.dev.yml"
stamp_untouched "$T" "$STAMP"
compose_off

T="filled: no evidence, REQUIRE_TESTS=1"
mw silent; stamp_reset "$STAMP"
ENVS=(REQUIRE_TESTS=1)
avr "$K_WEB" "$P_MW" "$R"
failed "$T" ''
seq_is "$T: the command did run" mockwright
stamp_untouched "$T" "$STAMP"

T="filled: no evidence, REQUIRE_TESTS unset (the default is 1)"
stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
failed "$T" ''
stamp_untouched "$T" "$STAMP"

T="filled: no evidence, REQUIRE_TESTS=0"
stamp_reset "$STAMP"
ENVS=(REQUIRE_TESTS=0)
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
has "$T: a summary warning" '^warnings:'
has "$T: the warning is about the missing evidence" '^  ! .*(evidence|test results)'
stamp_untouched "$T" "$STAMP"

T="filled: generic test output isn't the framework's evidence"
mw generic; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
failed "$T" ''
seq_is "$T: the command did run" mockwright
stamp_untouched "$T" "$STAMP"

T="filled: the framework's command fails"
mw fail; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
failed "$T" ''
has "$T: its output is shown" 'synthetic journey broke'
stamp_untouched "$T" "$STAMP"
mw evidence

T="filled: nothing to run (R17)"
journey_off; demo_off; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
passed "$T"
has "$T: the warning names the framework and its globs" \
  'e2e: [Mm]ockwright chosen but no e2e tests here \(looked for e2e/\*\*/\*\.mock\)'
has "$T: repeated in the summary's warnings" '^warnings:'
seq_is "$T: nothing ran" ''
hasnt "$T: no tool probe" "$INSTALL_RE"
stamp_untouched "$T" "$STAMP"

T="filled: the tool is missing"
journey_on; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
failed "$T" 'mockwright'
has "$T: the framework's INSTALL text" "$INSTALL_RE"
seq_is "$T: nothing ran" ''
stamp_untouched "$T" "$STAMP"

T="filled: E2E_CMD replaces the framework's command, with no tool probe"
cfg 'E2E_FRAMEWORK=mockwright' "E2E_CMD=bash $FX/e2e-ok.sh"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R" checkout-flow
passed "$T"
seq_is "$T: E2E_CMD ran, and the framework's command didn't" e2e-cmd
filehas "$T: E2E_CMD ran in the root with the filter" "$E2E_LOG" "^e2e-cmd${TAB}$RR${TAB}checkout-flow\$"
hasnt "$T: no INSTALL text" "$INSTALL_RE"
stamp_untouched "$T" "$STAMP"

T="filled: E2E_CMD under mockwright is held to the generic evidence"
cfg 'E2E_FRAMEWORK=mockwright' "E2E_CMD=bash $FX/e2e-tests3.sh"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
passed "$T"
seq_is "$T: E2E_CMD ran" e2e-cmd
stamp_untouched "$T" "$STAMP"

T="filled: playwright, an E2E_CMD printing only 'Tests: 3' passes (parity with the web kit)"
cfg 'E2E_FRAMEWORK=playwright' "E2E_CMD=bash $FX/e2e-tests3.sh"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
passed "$T"
seq_is "$T: E2E_CMD ran" e2e-cmd
hasnt "$T: npx wasn't required" 'npx: '
stamp_untouched "$T" "$STAMP"

T="filled: custom with E2E_CMD"
cfg 'E2E_FRAMEWORK=custom' "E2E_CMD=bash $FX/e2e-ok.sh"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
passed "$T"
seq_is "$T: E2E_CMD ran" e2e-cmd
hasnt "$T: no 'no framework chosen' warning" 'no framework chosen'
stamp_untouched "$T" "$STAMP"

# E2E_EVIDENCE_REGEX replaces the framework's EVIDENCE and the generic pattern alike.
RX='E2E_EVIDENCE_REGEX=^synthetic-ok [0-9]+'
T="E2E_EVIDENCE_REGEX: the framework's command printing it passes"
cfg 'E2E_FRAMEWORK=mockwright' "$RX"; mw custom; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
seq_is "$T: the framework's command ran" mockwright
stamp_untouched "$T" "$STAMP"

T="E2E_EVIDENCE_REGEX: the framework's own evidence no longer counts"
mw evidence; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
failed "$T" ''
stamp_untouched "$T" "$STAMP"

T="E2E_EVIDENCE_REGEX: an E2E_CMD printing it passes"
cfg 'E2E_FRAMEWORK=mockwright' "$RX" "E2E_CMD=bash $FX/e2e-custom.sh"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
passed "$T"
seq_is "$T: E2E_CMD ran" e2e-cmd
stamp_untouched "$T" "$STAMP"

T="E2E_EVIDENCE_REGEX: the generic evidence no longer counts for E2E_CMD"
cfg 'E2E_FRAMEWORK=mockwright' "$RX" "E2E_CMD=bash $FX/e2e-ok.sh"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
failed "$T" ''
stamp_untouched "$T" "$STAMP"

T="E2E_EVIDENCE_REGEX: a module's e2e step printing it passes"
cfg 'E2E_FRAMEWORK=mockwright' "$RX"; demo_plan "$L_MOD1C"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
passed "$T"
seq_is "$T: the module's step ran" mod1-e2e
stamp_untouched "$T" "$STAMP"

T="E2E_EVIDENCE_REGEX: the generic evidence no longer counts for a module's step"
demo_plan "$L_MOD1"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
failed "$T" ''
stamp_untouched "$T" "$STAMP"

T="filled: a module's planned e2e step replaces the framework's command, held to the generic evidence"
cfg 'E2E_FRAMEWORK=mockwright'; demo_plan "$L_MOD1"; journey_on; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
passed "$T"
seq_is "$T: the module's step ran, and the framework's command didn't" mod1-e2e
has "$T: the module's step" 'demo e2e'
hasnt "$T: no tool probe" "$INSTALL_RE"
stamp_untouched "$T" "$STAMP"

T="filled: a module's planned e2e step that prints no test results"
demo_plan "$L_MOD1S"; stamp_reset "$STAMP"
avr "$K_WEB" "$P_NOMW" "$R"
failed "$T" 'test evidence'
seq_is "$T: the module's step ran" mod1-e2e
stamp_untouched "$T" "$STAMP"

# ---- unfilled (R19, read as D-3 A): warn, then today's behaviour -------------------------------------------------------
T="unfilled, with E2E_CMD"
cfg "E2E_CMD=bash $FX/e2e-ok.sh"; demo_plan "$L_MOD1"; journey_on; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
has "$T: the warning" 'e2e: no framework chosen'
has "$T: repeated in the summary's warnings" '^warnings:'
seq_is "$T: E2E_CMD ran, nothing else" e2e-cmd
stamp_untouched "$T" "$STAMP"

T="unfilled, no E2E_CMD: the modules' plan e2e steps"
cfg; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
has "$T: the warning" 'e2e: no framework chosen'
seq_is "$T: the module's step ran, and no framework's command" mod1-e2e
stamp_untouched "$T" "$STAMP"

T="unfilled, no E2E_CMD, no module plans e2e"
demo_off; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
has "$T: the warning" 'e2e: no framework chosen'
has "$T: says no module plans e2e" 'no stack module plans e2e'
seq_is "$T: nothing ran" ''
stamp_untouched "$T" "$STAMP"

# ---- sources: environment, local file, kit ------------------------------------------------------------------------------
T="filled from the environment"
cfg; demo_off; journey_on; mw evidence; stamp_reset "$STAMP"
ENVS=(E2E_FRAMEWORK=mockwright)
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
seq_is "$T: the framework's command ran" mockwright
hasnt "$T: no 'no framework chosen' warning" 'no framework chosen'
stamp_untouched "$T" "$STAMP"

T="filled from the local file"
cfg; cfg_local 'E2E_FRAMEWORK=mockwright'; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
seq_is "$T: the framework's command ran" mockwright
hasnt "$T: no 'no framework chosen' warning" 'no framework chosen'
stamp_untouched "$T" "$STAMP"

T="the local file's choice wins over the committed one"
cfg 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic reason'; cfg_local 'E2E_FRAMEWORK=mockwright'; stamp_reset "$STAMP"
avr "$K_WEB" "$P_MW" "$R"
passed "$T"
seq_is "$T: the framework's command ran" mockwright
hasnt "$T: not declined" 'e2e: none \('
stamp_untouched "$T" "$STAMP"

T="filled from the kit's default"
cfg; stamp_reset "$STAMP"
avr "$K_KITMW" "$P_MW" "$R"
passed "$T"
seq_is "$T: the framework's command ran" mockwright
stamp_untouched "$T" "$STAMP"

T="the repo's choice wins over the kit's default"
cfg 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic reason'; stamp_reset "$STAMP"
avr "$K_KITMW" "$P_MW" "$R"
passed "$T"
has "$T: declined" 'e2e: none \(synthetic reason\)'
seq_is "$T: nothing ran" ''
stamp_untouched "$T" "$STAMP"
cfg

# =========================================================================================================================
# The workspace mock (R31): the choice is the workspace root's. The kit defaults to bats, which isn't on the PATH.
WS="$WORK/ws"
mkdir -p "$WS/.wskit" "$WS/.agent"
for p in pkga pkgb; do
  r="$WS/src/$p"
  mkdir -p "$r/src" "$r/e2e" || exit 2
  git init -q -b dev "$r" || exit 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  printf 'synthetic journey\n' > "$r/e2e/journey.mock"
  { git -C "$r" add -A && git -C "$r" commit -qm base; } || exit 2
done
WSA=$(realpath -m -- "$WS/src/pkga")
WS_STAMP="$WS/.agent/ws-stamp"
ws_cfg() { local l; printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"; for l in "$@"; do printf '%s\n' "$l" >> "$WS/.wskit/kit.conf"; done; }
ws_stamp_kept() {
  stamp_untouched "$1" "$WS_STAMP"
  local s=("$WS"/src/*/.agent/ws-stamp*)
  eq "$1 R10: no stamp inside a repo" "${#s[@]}" 0
}

ws_cfg 'E2E_FRAMEWORK=mockwright'; mw evidence
for d in "$WS/src/pkga" "$WS/src/pkga/src"; do
  T="workspace: from ${d#"$WORK"/}, the workspace root's choice applies"
  stamp_reset "$WS_STAMP"
  avr "$K_WS" "$P_MW" "$d"
  passed "$T"
  eq "$T: one summary line" "$(grep -cE '^VERIFY e2e: ' <<<"$out")" 1
  seq_is "$T: mockwright ran, not bats" mockwright
  filehas "$T: in pkga" "$MW_LOG" "^$WSA${TAB}run e2e\$"
  hasnt "$T: no bats probe" 'bats-core'
  ws_stamp_kept "$T"
done

T="workspace: at the root, still run e2e from inside one repo"
stamp_reset "$WS_STAMP"
avr "$K_WS" "$P_MW" "$WS"
if [[ "$rc" != 0 ]]; then ok; else bad "$T: exits non-zero"; fi
has "$T: says so" 'run e2e from inside one repo'
hasnt "$T: not a PASS" '^VERIFY e2e: PASS'
seq_is "$T: nothing ran" ''
ws_stamp_kept "$T"

T="workspace: the root declines, from inside a repo"
ws_cfg 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace, no journeys'
stamp_reset "$WS_STAMP"
avr "$K_WS" "$P_MW" "$WS/src/pkgb"
passed "$T"
has "$T: the root's reason" 'e2e: none \(synthetic workspace, no journeys\)'
has "$T: nothing to check" '^VERIFY e2e: PASS \(nothing to check\)'
seq_is "$T: nothing ran" ''
ws_stamp_kept "$T"

T="workspace: the root's invalid choice fails from inside a repo, naming the root's file"
ws_cfg 'E2E_FRAMEWORK=custom'
stamp_reset "$WS_STAMP"
avr "$K_WS" "$P_MW" "$WS/src/pkga"
failed "$T" '\.wskit/kit\.conf.*E2E_CMD'
seq_is "$T: nothing ran" ''
ws_stamp_kept "$T"

finish
