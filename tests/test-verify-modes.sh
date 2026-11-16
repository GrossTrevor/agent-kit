#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# agent-verify formal and e2e (core-verify T18: R35, R36, R10; design.md "diff, audit, paths, formal, e2e": formal is
# the web kit's modes.sh:61-89 unchanged, e2e is modes.sh:33-59 with its JS half asked of the modules' `plan e2e`, and
# lib/verify/e2e.sh is the S3 seam). Every run calls the core's driver by path ("$CORE/bin/agent-verify <mode>") in
# scratch git repos under $WORK, with stdin from /dev/null and an explicit PATH:
#   - $WORK/sys mirrors the PATH the test started with, minus docker and tlc, so "missing" really is missing on any box;
#   - $WORK/stub-tlc/tlc and $WORK/stub-docker/docker are synthetic; a run puts either, both or neither first.
# Kits: a copy of the web mock (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped, then two demo modules:
# stack-demo.sh as committed in the workspace mock, which answers from $AV_ROOT/.demo/, and a copy of it answering from
# $AV_ROOT/.demo2/), the same copy with no stack module, and the workspace mock as committed (run in a linked worktree
# of one of its repos, which is verified alone, as in repo mode; the workspace root itself is T21's). Synthetic only.
#
# Stub contracts (what the implementer's code must call):
#   tlc     the spec is the last argument (".tla" added when it lacks it), the config the argument after -config
#           (else <spec>.cfg); both resolved against tlc's cwd. A file that isn't there: rc 1, no violation text. Else
#           the config's line "\* synthetic-tlc-result: <r>" decides: pass (or no such line) rc 0 "No error has been
#           found."; invariant rc 12 "Error: Invariant Safe is violated."; deadlock rc 11 "Error: Deadlock reached.";
#           temporal rc 13 "Error: Temporal properties were violated."; error rc 1 and no violation text. Every call
#           appends "<resolved config>\t<resolved spec>" to $WORK/tlc.log.
#   docker  appends "<args, the value after -f replaced by F>\t<the -f value resolved against docker's cwd>" to
#           $WORK/docker.log and "docker" to $WORK/seq.log; rc 1 when $WORK/docker-fails exists, else rc 0.
# What this pins (the web kit's text, kept by design.md; wording around it is the implementer's):
#   formal  no formal/ directory: "no formal/ directory", PASS, tlc not needed. Otherwise tlc is required (a missing tlc
#           fails the run, need's "tlc: not installed" shown). For each formal/<model>/<M>.cfg (not *.mutant.cfg):
#           <M>.tla must exist ("no spec for ..<M>.cfg"), the step "TLC <M>.tla must pass" runs the real config and
#           must exit 0, <M>.mutant.cfg must exist ("missing ..<M>.mutant.cfg"), and the step "TLC <M>.mutant.cfg
#           must FAIL" needs a non-zero exit AND a violation ('is violated', 'violated.', 'deadlock reached', any
#           case); a mutant that passes, or fails without one, is a FAIL saying "did NOT produce a violation". No
#           <M>.cfg at all: a FAIL saying "has no". `formal <model>` checks only formal/<model>/.
#   e2e     a dev-services compose file, the first of $E2E_COMPOSE docker-compose.dev.yml docker-compose.dev.yaml
#           compose.dev.yml compose.dev.yaml that exists in the root, starts first, through exactly
#           `docker compose -f <file> up -d --wait`; with one but no docker, the run fails naming docker; a failing
#           start stops the run. With no compose file docker isn't called. Then E2E_CMD, in the root, with
#           `agent-verify e2e <filter>`'s filter appended; it replaces the modules' e2e steps. Else every applied
#           module's `plan e2e`, then its steps. No module plans e2e (and no E2E_CMD): "no stack module plans e2e"
#           and a PASS. Modules planned but no e2e step ran: the warning "no e2e tests ran", and a PASS. Then test
#           evidence: an e2e step or E2E_CMD that prints no test results fails the run (REQUIRE_TESTS=1).
#   R36     lib/verify/e2e.sh defines mode_e2e, nothing else defines it, and no code under bin/, lib/ or hooks/ other
#           than e2e.sh names any other function e2e.sh defines (comment-only lines aside).
#   R10     neither mode, passing or failing, changes the stamp's content or mtime, or writes one where there was none.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD PROTECTED_TESTS ENV_FALLBACK_FROM VERIFY_STACKS FORMATTERS \
  SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES REQUIRED_TOOLS VERIFY_STAMP E2E_CMD E2E_COMPOSE E2E_FILTER FORMAL_MODEL

# ---- PATH: a mirror of the system's, minus docker and tlc; the stubs beside it ------------------------------------------
HIDE=(docker tlc)
SYS="$WORK/sys"; ST_TLC="$WORK/stub-tlc"; ST_DOCKER="$WORK/stub-docker"; FX="$WORK/fx"
mkdir -p "$SYS" "$ST_TLC" "$ST_DOCKER" "$FX"
IFS=: read -ra pdirs <<<"$PATH"
for d in "${pdirs[@]}"; do
  [[ -n "$d" && -d "$d" && "$d" != "$WORK/bin" && "$d" != "$CORE/bin" ]] || continue
  find "$d" -mindepth 1 -maxdepth 1 ! -type d -print0 2>/dev/null | xargs -0 -r ln -s -t "$SYS" -- 2>/dev/null
done
for t in "${HIDE[@]}"; do rm -f "$SYS/$t"; done
for t in git jq bash realpath; do
  [[ -e "$SYS/$t" ]] || { out="$t is not on this box's PATH"; bad "precondition: $t is available"; finish; exit 2; }
done
for t in "${HIDE[@]}"; do
  if [[ -e "$SYS/$t" ]]; then out="$SYS/$t"; bad "precondition: $t is hidden"; fi
done

TLC_LOG="$WORK/tlc.log"; DOCKER_LOG="$WORK/docker.log"; SEQ="$WORK/seq.log"; E2E_LOG="$WORK/e2e.log"
{
  printf '#!/usr/bin/env bash\nTLC_LOG=%q\n' "$TLC_LOG"
  cat <<'EOF'
spec="" cfg="" prev=""
for a in "$@"; do
  [[ "$prev" == -config ]] && cfg=$a
  prev=$a; spec=$a
done
[[ "$spec" == *.tla ]] || spec="$spec.tla"
[[ -n "$cfg" ]] || cfg="${spec%.tla}.cfg"
abs() { if [[ "$1" == /* ]]; then realpath -m -- "$1"; else realpath -m -- "$PWD/$1"; fi; }
printf '%s\t%s\n' "$(abs "$cfg")" "$(abs "$spec")" >> "$TLC_LOG"
echo "TLC2 Version 2.19 (synthetic)"
for f in "$spec" "$cfg"; do
  [[ -f "$f" ]] || { echo "Error: synthetic tlc could not find $f"; exit 1; }
done
r=$(sed -n 's/^\\\* synthetic-tlc-result: *//p' "$cfg" | head -n1)
case "${r:-pass}" in
  pass) echo "Model checking completed. No error has been found."; exit 0 ;;
  invariant) echo "Error: Invariant Safe is violated."; exit 12 ;;
  deadlock) echo "Error: Deadlock reached."; exit 11 ;;
  temporal) echo "Error: Temporal properties were violated."; exit 13 ;;
  *) echo "Error: synthetic tlc stopped early, nothing checked"; exit 1 ;;
esac
EOF
} > "$ST_TLC/tlc"
{
  printf '#!/usr/bin/env bash\nDOCKER_LOG=%q\nSEQ=%q\nFAILS=%q\n' "$DOCKER_LOG" "$SEQ" "$WORK/docker-fails"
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
[[ -e "$FAILS" ]] && { echo "synthetic docker: service synthetic-db failed to start"; exit 1; }
echo "Container synthetic-db  Started"
exit 0
EOF
} > "$ST_DOCKER/docker"
chmod +x "$ST_TLC/tlc" "$ST_DOCKER/docker"
P_ALL="$ST_TLC:$ST_DOCKER:$CORE/bin:$SYS"
P_NOTLC="$ST_DOCKER:$CORE/bin:$SYS"
P_NODOCKER="$ST_TLC:$CORE/bin:$SYS"

# Synthetic commands the e2e runs use; each records itself in $SEQ and its cwd and arguments in $E2E_LOG.
mkfx() {  # mkfx <name> <tag> <exit> <line printed>
  {
    printf '#!/usr/bin/env bash\nSEQ=%q\nE2E_LOG=%q\n' "$SEQ" "$E2E_LOG"
    printf 'echo %q >> "$SEQ"\n' "$2"
    printf 'printf %%s\\\\t%%s\\\\t%%s\\\\n %q "$PWD" "$*" >> "$E2E_LOG"\n' "$2"
    printf 'echo %q\nexit %d\n' "$4" "$3"
  } > "$FX/$1"
  chmod +x "$FX/$1"
}
mkfx e2e-ok.sh e2e-cmd 0 'Tests  4 passed (4)'
mkfx e2e-silent.sh e2e-cmd 0 'synthetic suite finished'
mkfx e2e-bad.sh e2e-cmd 1 'synthetic suite crashed'
mkfx mod1-e2e.sh mod1-e2e 0 '3 passed (3.1s)'
mkfx mod2-e2e.sh mod2-e2e 0 '2 passed (1.0s)'
mkfx mod1-silent.sh mod1-e2e 0 'synthetic module suite finished'
mkfx install.sh install 0 'synthetic install done'

# ---- Kits ---------------------------------------------------------------------------------------------------------------
mkkit_web() {  # mkkit_web <name> [<adapter line>...]: the web mock without its verify lists, plus both demo modules
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$CORE/tests/mocks/workspace/kit/stack-demo.sh" "$d/stack-demo.sh" || return 2
  sed 's#/\.demo"#/.demo2"#' "$CORE/tests/mocks/workspace/kit/stack-demo.sh" > "$d/stack-demo2.sh" || return 2
  chmod +x "$d/stack-demo2.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
K_WEB=$(mkkit_web web 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_STACKS=@KIT@/kit/stack-demo2.sh') || exit 2
K_BARE=$(mkkit_web bare) || exit 2
mkdir -p "$WORK/kits/ws/kit" && cp -R "$CORE/tests/mocks/workspace/kit/." "$WORK/kits/ws/kit/" || exit 2
K_WS="$WORK/kits/ws/kit/adapter.conf"

# Pin the mock lines this test depends on.
for l in 'VERIFY_STAMP=.agent/verify-stamp' 'REPO_CONFIG=.kit/mock.conf' 'ENABLE_MARKER=.kit/mock.conf'; do
  c=$(grep -cxF -- "$l" "$CORE/tests/mocks/web/kit/adapter.conf"); eq "the web mock has the line $l" "$c" 1
done
for l in 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/stack-demo.sh' \
  'ENABLE_MARKER=.wskit/kit.conf' 'WORKSPACE_REPOS=src/*'; do
  c=$(grep -cxF -- "$l" "$K_WS"); eq "the workspace mock has the line $l" "$c" 1
done
c=$(grep -cxF 'd="${AV_ROOT:-.}/.demo2"' "$WORK/kits/web/kit/stack-demo2.sh"); eq "the second demo module reads .demo2/" "$c" 1
c=$(grep -cE '^VERIFY_STAMP=' "$K_WS"); eq "the workspace mock sets no VERIFY_STAMP" "$c" 0

# ---- Helpers ------------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
ENVS=()
avr() {  # avr <adapter.conf> <PATH> <dir> <mode> [arg]: agent-verify in <dir> with ENVS; $out without colours, $rc
  local k=$1 p=$2 d=$3 raw; shift 3
  : > "$TLC_LOG"; : > "$DOCKER_LOG"; : > "$SEQ"; : > "$E2E_LOG"
  raw=$(cd "$d" && env "${ENVS[@]}" PATH="$p" KIT_ADAPTER="$k" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify %s\n%s\n' "$d" "${ENVS[*]}" "$*" "$out"; fi
  ENVS=()
  return 0
}
filehas() {  # filehas <name> <file> <ERE>
  if grep -qE -- "$3" "$2" 2>/dev/null; then ok; else
    local o=$out; out="$2:"$'\n'"$(cat "$2" 2>/dev/null)"$'\n'"wanted /$3/"$'\n'"output:"$'\n'"$o"; bad "$1"; out=$o; fi
}
filehasnt() {  # filehasnt <name> <file> <ERE>
  if grep -qE -- "$3" "$2" 2>/dev/null; then
    local o=$out; out="$2:"$'\n'"$(cat "$2" 2>/dev/null)"$'\n'"must not match /$3/"; bad "$1"; out=$o; else ok; fi
}
lines() { local n=0 l; while IFS= read -r l || [[ -n "$l" ]]; do n=$((n + 1)); done < "$1"; echo "$n"; }
seq_is() {  # seq_is <name> <expected, one word a line, joined by spaces>
  local got; got=$(tr '\n' ' ' < "$SEQ"); got=${got% }
  eq "$1" "$got" "$2"
}
passed() {  # passed <tag> <mode>
  code "$1: exit 0" 0
  has "$1: PASS" "^VERIFY $2: PASS"
  hasnt "$1: the mode exists" "mode $2 needs"
}
failed() {  # failed <tag> <mode> <ERE the FAIL line must match after "FAIL">
  code "$1: exit 1" 1
  has "$1: FAIL line" "^VERIFY $2: FAIL.*$3"
  hasnt "$1: not a PASS" "^VERIFY $2: PASS"
  hasnt "$1: the mode exists" "mode $2 needs"
}
ra() { realpath -m -- "$1"; }

STAMP_EPOCH=1700000000
stamp_reset() { printf 'synthetic-stamp-0001\n' > "$1/.agent/verify-stamp" && touch -d "@$STAMP_EPOCH" "$1/.agent/verify-stamp"; }
stamp_untouched() {  # stamp_untouched <tag> <root>
  local f="$2/.agent/verify-stamp" s
  eq "$1 R10: the stamp's content is untouched" "$(cat "$f" 2>/dev/null)" synthetic-stamp-0001
  eq "$1 R10: the stamp's mtime is untouched" "$(stat -c %Y "$f" 2>/dev/null)" "$STAMP_EPOCH"
  s=("$f"*)
  eq "$1 R10: no temporary stamp left beside it" "${#s[@]}" 1
}
no_stamp() {  # no_stamp <tag> <root>
  local s=("$2"/.agent/verify-stamp*)
  eq "$1 R10: no stamp written" "${#s[@]}" 0
}
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }

# A TLA+ model directory: model <root> <model> <real result|-> <mutant result|-> [spec|nospec]; "-" leaves that cfg out
model() {
  local d="$1/formal/$2"
  mkdir -p "$d"
  [[ "$3" == - ]] || printf 'INVARIANT Safe\n\\* synthetic-tlc-result: %s\n' "$3" > "$d/$2.cfg"
  [[ "$4" == - ]] || printf 'INVARIANT Safe\n\\* synthetic-tlc-result: %s\n' "$4" > "$d/$2.mutant.cfg"
  [[ "${5:-spec}" == nospec ]] || printf -- '---- MODULE %s ----\nVARIABLE x\nInit == x = 0\nNext == x %s = x + 1\nSafe == x >= 0\n====\n' "$2" "'" > "$d/$2.tla"
}
ran_tlc() {  # ran_tlc <name> <root> <model> <cfg file name>: tlc ran that config of that model with its spec
  local d; d=$(ra "$2/formal/$3")
  filehas "$1" "$TLC_LOG" "^$d/$4"$'\t'"$d/$3\\.tla\$"
}

# =========================================================================================================================
# The web mock: a repo's main checkout, on a feature branch, with a stamp
R="$WORK/web"
new_git "$R" main || exit 2
mkdir -p "$R/.kit" "$R/apps/edge"
printf '# synthetic repo config\n' > "$R/.kit/mock.conf"
printf 'synthetic app\n' > "$R/apps/edge/README.md"
printf '/.demo/\n/.demo2/\n/formal/\n/*.yml\n/*.yaml\n/infra/\n' > "$R/.gitignore"
commit_all "$R" fixture || exit 2
git -C "$R" checkout -q -b feature || exit 2
mkdir -p "$R/.agent"
RR=$(ra "$R")

# ---- formal -------------------------------------------------------------------------------------------------------------
T="formal, no formal/ directory, no tlc"
stamp_reset "$R"
avr "$K_WEB" "$P_NOTLC" "$R" formal
passed "$T" formal
has "$T: says so" 'no formal/ directory'
stamp_untouched "$T" "$R"

rm -rf "$R/formal"
model "$R" Counter pass invariant
model "$R" Queue pass deadlock
model "$R" Ring pass temporal
T="formal, three models, each real config passes and each mutant violates"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal
passed "$T" formal
for m in Counter Queue Ring; do
  has "$T: the step for $m.tla" "$m\\.tla must pass"
  has "$T: the step for $m.mutant.cfg" "$m\\.mutant\\.cfg must FAIL"
  ran_tlc "$T: tlc ran $m.cfg with $m.tla" "$R" "$m" "$m\\.cfg"
  ran_tlc "$T: tlc ran $m.mutant.cfg with $m.tla" "$R" "$m" "$m\\.mutant\\.cfg"
done
eq "$T: six tlc runs" "$(lines "$TLC_LOG")" 6
hasnt "$T: no vacuous-mutant message" 'did NOT produce a violation'
stamp_untouched "$T" "$R"

T="formal, run from a subdirectory"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R/apps/edge" formal
passed "$T" formal
ran_tlc "$T: the root's formal/ is checked" "$R" Counter 'Counter\.mutant\.cfg'
stamp_untouched "$T" "$R"

T="formal Counter: one model"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal Counter
passed "$T" formal
ran_tlc "$T: Counter.cfg ran" "$R" Counter 'Counter\.cfg'
ran_tlc "$T: Counter.mutant.cfg ran" "$R" Counter 'Counter\.mutant\.cfg'
filehasnt "$T: Queue wasn't checked" "$TLC_LOG" 'Queue'
filehasnt "$T: Ring wasn't checked" "$TLC_LOG" 'Ring'
stamp_untouched "$T" "$R"

T="formal Nope: a model that isn't there"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal Nope
failed "$T" formal 'has no'
stamp_untouched "$T" "$R"

T="formal, tlc missing"
stamp_reset "$R"
avr "$K_WEB" "$P_NOTLC" "$R" formal
failed "$T" formal ''
has "$T: need's message names tlc" 'tlc: not installed'
eq "$T: nothing was model-checked" "$(lines "$TLC_LOG")" 0
stamp_untouched "$T" "$R"

rm -rf "$R/formal"; model "$R" Counter invariant invariant
T="formal, the real config fails"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal
failed "$T" formal 'Counter\.tla'
has "$T: the violation is shown" 'Invariant Safe is violated'
stamp_untouched "$T" "$R"

rm -rf "$R/formal"; model "$R" Counter pass -
T="formal, a missing mutant"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal
failed "$T" formal 'missing .*Counter\.mutant\.cfg'
stamp_untouched "$T" "$R"

rm -rf "$R/formal"; model "$R" Counter pass pass
T="formal, a vacuous mutant (it passes)"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal
failed "$T" formal 'Counter\.mutant\.cfg'
has "$T: says the mutant produced no violation" 'did NOT produce a violation'
ran_tlc "$T: the mutant did run" "$R" Counter 'Counter\.mutant\.cfg'
stamp_untouched "$T" "$R"

rm -rf "$R/formal"; model "$R" Counter pass error
T="formal, a mutant that fails without a violation"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal
failed "$T" formal 'Counter\.mutant\.cfg'
has "$T: says the mutant produced no violation" 'did NOT produce a violation'
stamp_untouched "$T" "$R"

rm -rf "$R/formal"; model "$R" Counter pass invariant nospec
T="formal, a missing spec"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal
failed "$T" formal 'no spec for .*Counter\.cfg'
stamp_untouched "$T" "$R"

rm -rf "$R/formal"; mkdir -p "$R/formal/Counter"; printf 'synthetic notes\n' > "$R/formal/Counter/README.txt"
T="formal, a formal/ directory with no model"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" formal
failed "$T" formal 'has no'
stamp_untouched "$T" "$R"
rm -rf "$R/formal"

# ---- e2e ----------------------------------------------------------------------------------------------------------------
demo_plan() {  # demo_plan <root> <dir: .demo|.demo2> [<plan line>...]: the module detects, and plans these e2e lines
  local d="$1/$2" l; shift 2
  rm -rf "$d"; mkdir -p "$d"
  printf 'synthetic project\n' > "$d/detect"
  : > "$d/plan-e2e"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/plan-e2e"; done
}
demo_off() {  # demo_off <root> <dir>: the module detects, and answers 3 to plan e2e
  local d="${1:?}/${2:?}"
  rm -rf "$d"; mkdir -p "$d"
  printf 'synthetic project\n' > "$d/detect"
}
TAB=$'\t'
L_INSTALL="step${TAB}install${TAB}demo install${TAB}.${TAB}bash $FX/install.sh"
L_MOD1="step${TAB}e2e${TAB}demo e2e${TAB}.${TAB}bash $FX/mod1-e2e.sh"
L_MOD1S="step${TAB}e2e${TAB}demo e2e${TAB}.${TAB}bash $FX/mod1-silent.sh"
L_MOD2="step${TAB}e2e${TAB}demo2 e2e${TAB}apps/edge${TAB}bash $FX/mod2-e2e.sh"
compose_none() { rm -rf "$R/infra"; rm -f "$R"/*.yml "$R"/*.yaml; }
docker_was() {  # docker_was <tag> <compose file, relative to the root>: one call, exactly `compose -f F up -d --wait`
  eq "$1: docker was called once" "$(lines "$DOCKER_LOG")" 1
  eq "$1: docker compose -f <file> up -d --wait" "$(cut -f1 "$DOCKER_LOG")" 'compose -f F up -d --wait'
  eq "$1: the compose file is $2" "$(cut -f2 "$DOCKER_LOG")" "$RR/$2"
}

T="e2e, E2E_CMD from the repo config"
compose_none; demo_plan "$R" .demo "$L_MOD1"; demo_off "$R" .demo2
printf 'E2E_CMD=bash %s/e2e-ok.sh\n' "$FX" > "$R/.kit/mock.conf"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
seq_is "$T: E2E_CMD ran, and the modules' e2e steps didn't" e2e-cmd
filehas "$T: E2E_CMD ran in the root" "$E2E_LOG" "^e2e-cmd${TAB}$RR${TAB}\$"
eq "$T: no compose file, no docker" "$(lines "$DOCKER_LOG")" 0
stamp_untouched "$T" "$R"
printf '# synthetic repo config\n' > "$R/.kit/mock.conf"

T="e2e <filter>, E2E_CMD from the environment, run from a subdirectory"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh")
avr "$K_WEB" "$P_ALL" "$R/apps/edge" e2e checkout-flow
passed "$T" e2e
filehas "$T: E2E_CMD ran in the root with the filter" "$E2E_LOG" "^e2e-cmd${TAB}$RR${TAB}checkout-flow\$"
stamp_untouched "$T" "$R"

T="e2e, E2E_CMD fails"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-bad.sh")
avr "$K_WEB" "$P_ALL" "$R" e2e
failed "$T" e2e ''
has "$T: its output is shown" 'synthetic suite crashed'
stamp_untouched "$T" "$R"

T="e2e, E2E_CMD prints no test results"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-silent.sh")
avr "$K_WEB" "$P_ALL" "$R" e2e
failed "$T" e2e 'test evidence'
has "$T: the evidence message" 'printed no test results'
stamp_untouched "$T" "$R"

T="e2e, each module's plan e2e steps (no E2E_CMD)"
demo_plan "$R" .demo "$L_INSTALL" "$L_MOD1"; demo_plan "$R" .demo2 "$L_MOD2"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
seq_is "$T: the first module's install and e2e, then the second module's e2e" 'install mod1-e2e mod2-e2e'
filehas "$T: a step runs in its plan's dir" "$E2E_LOG" "^mod2-e2e${TAB}$RR/apps/edge${TAB}\$"
has "$T: the first module's e2e step" 'demo e2e'
has "$T: the second module's e2e step" 'demo2 e2e'
hasnt "$T: no 'no e2e tests ran' warning" 'no e2e tests ran'
stamp_untouched "$T" "$R"

T="e2e, one module plans e2e, the other answers 3"
demo_plan "$R" .demo "$L_MOD1"; demo_off "$R" .demo2
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
seq_is "$T: the planning module's step ran" mod1-e2e
hasnt "$T: no 'no e2e tests ran' warning" 'no e2e tests ran'
stamp_untouched "$T" "$R"

T="e2e, a module's e2e step prints no test results"
demo_plan "$R" .demo "$L_MOD1S"; demo_off "$R" .demo2
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" e2e
failed "$T" e2e 'test evidence'
stamp_untouched "$T" "$R"

T="e2e, modules plan e2e but no e2e step"
demo_plan "$R" .demo "$L_INSTALL"; demo_plan "$R" .demo2
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
seq_is "$T: only the install ran" install
has "$T: the warning" 'no e2e tests ran'
has "$T: repeated in the summary's warnings" '^warnings:'
stamp_untouched "$T" "$R"

T="e2e, no module plans e2e"
demo_off "$R" .demo; demo_off "$R" .demo2
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
has "$T: says so" 'no stack module plans e2e'
seq_is "$T: nothing ran" ''
stamp_untouched "$T" "$R"

T="e2e, no stack module at all"
stamp_reset "$R"
avr "$K_BARE" "$P_ALL" "$R" e2e
passed "$T" e2e
has "$T: says so" 'no stack module plans e2e'
stamp_untouched "$T" "$R"

# Dev services. The compose file is the first that exists of E2E_COMPOSE, then the defaults in order.
T="e2e, the default docker-compose.dev.yml, then E2E_CMD"
compose_none; printf 'services: {}\n' > "$R/docker-compose.dev.yml"; printf 'services: {}\n' > "$R/compose.dev.yml"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh")
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
docker_was "$T" docker-compose.dev.yml
seq_is "$T: services start before the tests" 'docker e2e-cmd'
stamp_untouched "$T" "$R"

T="e2e, E2E_COMPOSE wins over the defaults"
mkdir -p "$R/infra"; printf 'services: {}\n' > "$R/infra/dev-services.yml"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh" E2E_COMPOSE=infra/dev-services.yml)
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
docker_was "$T" infra/dev-services.yml
stamp_untouched "$T" "$R"

T="e2e, the default docker-compose.dev.yaml"
compose_none; printf 'services: {}\n' > "$R/docker-compose.dev.yaml"; printf 'services: {}\n' > "$R/compose.dev.yaml"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh")
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
docker_was "$T" docker-compose.dev.yaml

T="e2e, the default compose.dev.yml, then the modules' steps"
compose_none; printf 'services: {}\n' > "$R/compose.dev.yml"; printf 'services: {}\n' > "$R/compose.dev.yaml"
demo_plan "$R" .demo "$L_MOD1"; demo_plan "$R" .demo2 "$L_MOD2"
stamp_reset "$R"
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
docker_was "$T" compose.dev.yml
seq_is "$T: services start before the modules' steps" 'docker mod1-e2e mod2-e2e'
stamp_untouched "$T" "$R"

T="e2e, the default compose.dev.yaml"
compose_none; printf 'services: {}\n' > "$R/compose.dev.yaml"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh")
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
docker_was "$T" compose.dev.yaml

T="e2e, a compose file but no docker"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh")
avr "$K_WEB" "$P_NODOCKER" "$R" e2e
failed "$T" e2e 'docker'
seq_is "$T: the tests didn't run" ''
stamp_untouched "$T" "$R"

T="e2e, the dev services fail to start"
: > "$WORK/docker-fails"
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh")
avr "$K_WEB" "$P_ALL" "$R" e2e
failed "$T" e2e 'start dev services'
has "$T: docker's output is shown" 'synthetic-db failed to start'
seq_is "$T: the tests didn't run" docker
stamp_untouched "$T" "$R"
rm -f "$WORK/docker-fails"

T="e2e, no compose file: docker isn't called"
compose_none
stamp_reset "$R"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh")
avr "$K_WEB" "$P_ALL" "$R" e2e
passed "$T" e2e
eq "$T: no docker call" "$(lines "$DOCKER_LOG")" 0
stamp_untouched "$T" "$R"

# A repo with no stamp: neither mode writes one.
R2="$WORK/web-nostamp"
new_git "$R2" main || exit 2
mkdir -p "$R2/.kit"; printf '# synthetic repo config\n' > "$R2/.kit/mock.conf"
printf '/.demo/\n/.demo2/\n/formal/\n' > "$R2/.gitignore"
commit_all "$R2" fixture || exit 2
model "$R2" Counter pass invariant
demo_plan "$R2" .demo "$L_MOD1"; demo_off "$R2" .demo2
T="no stamp, formal passes"
avr "$K_WEB" "$P_ALL" "$R2" formal
passed "$T" formal
no_stamp "$T" "$R2"
T="no stamp, e2e passes"
avr "$K_WEB" "$P_ALL" "$R2" e2e
passed "$T" e2e
seq_is "$T: the module's e2e step ran" mod1-e2e
no_stamp "$T" "$R2"

# =========================================================================================================================
# The workspace mock: a linked worktree of one of its repos is verified alone (its own root; the gate is off)
W="$WORK/ws"
mkdir -p "$W/.wskit"
printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
new_git "$W/src/a" main || exit 2
new_git "$W/src/b" main || exit 2
printf '/.demo/\n/.claude/\n/formal/\n' > "$W/src/a/.gitignore"
commit_all "$W/src/a" fixture || exit 2
WSWT="$W/src/a/.claude/worktrees/wt"
git -C "$W/src/a" worktree add -q -b feature/modes "$WSWT" || exit 2
demo_plan "$WSWT" .demo "$L_INSTALL" "$L_MOD1"
printf '.\tsynthetic\n' > "$WSWT/.demo/affected"
model "$WSWT" Counter pass invariant

T="workspace worktree, formal"
avr "$K_WS" "$P_ALL" "$WSWT" formal
passed "$T" formal
ran_tlc "$T: the worktree's model ran" "$WSWT" Counter 'Counter\.mutant\.cfg'
no_stamp "$T" "$WSWT"

T="workspace worktree, the module's plan e2e"
avr "$K_WS" "$P_ALL" "$WSWT" e2e
passed "$T" e2e
seq_is "$T: the module's install and e2e step ran" 'install mod1-e2e'
filehas "$T: in the worktree" "$E2E_LOG" "^mod1-e2e${TAB}$(ra "$WSWT")${TAB}\$"
no_stamp "$T" "$WSWT"

T="workspace worktree, E2E_CMD and compose"
printf 'services: {}\n' > "$WSWT/docker-compose.dev.yml"
ENVS=(E2E_CMD="bash $FX/e2e-ok.sh")
avr "$K_WS" "$P_ALL" "$WSWT" e2e
passed "$T" e2e
eq "$T: docker compose -f <file> up -d --wait" "$(cut -f1 "$DOCKER_LOG")" 'compose -f F up -d --wait'
eq "$T: the worktree's compose file" "$(cut -f2 "$DOCKER_LOG")" "$(ra "$WSWT")/docker-compose.dev.yml"
seq_is "$T: services, then E2E_CMD" 'docker e2e-cmd'
no_stamp "$T" "$WSWT"
eq "workspace R10: no stamp at the workspace root" "$(s=("$W"/.agent/verify-stamp*); echo "${#s[@]}")" 0

# =========================================================================================================================
# R36, statically: e2e.sh is the S3 seam. Only mode_e2e is called from outside it.
E2E="$CORE/lib/verify/e2e.sh"
if [[ -f "$E2E" ]]; then ok; else out="$E2E"; bad "R36: lib/verify/e2e.sh exists"; fi
if [[ -f "$CORE/lib/verify/formal.sh" ]]; then ok; else out="$CORE/lib/verify/formal.sh"; bad "R35: lib/verify/formal.sh exists"; fi
fn_re='^[[:space:]]*(function[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\(\)|^[[:space:]]*function[[:space:]]+([A-Za-z_][A-Za-z0-9_]*)'
defs() {  # defs <file>: the function names it defines, one a line
  local l
  while IFS= read -r l || [[ -n "$l" ]]; do
    [[ "$l" =~ $fn_re ]] || continue
    printf '%s\n' "${BASH_REMATCH[2]:-${BASH_REMATCH[3]}}"
  done < "$1"
}
code_files() {  # every code file under bin/, lib/ and hooks/ except e2e.sh
  local f
  while IFS= read -r -d '' f; do
    [[ "$f" == "$E2E" ]] || printf '%s\n' "$f"
  done < <(find "$CORE/bin" "$CORE/lib" "$CORE/hooks" -type f -print0 2>/dev/null)
}
E2E_DEFS=""
[[ -f "$E2E" ]] && E2E_DEFS=$(defs "$E2E")
if grep -qxF mode_e2e <<<"$E2E_DEFS"; then ok; else out="defined in e2e.sh: $E2E_DEFS"; bad "R36: e2e.sh defines mode_e2e"; fi
others=""
while IFS= read -r f; do
  [[ -n "$f" ]] || continue
  if defs "$f" | grep -qxF mode_e2e; then others+="$f"$'\n'; fi
done < <(code_files)
eq "R36: nothing but e2e.sh defines mode_e2e" "$others" ""
uses=""
while IFS= read -r fn; do
  [[ -n "$fn" && "$fn" != mode_e2e ]] || continue
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    hit=$(grep -nwF -- "$fn" "$f" 2>/dev/null | grep -vE '^[0-9]+:[[:space:]]*#')
    [[ -z "$hit" ]] || uses+="$fn in ${f#"$CORE"/}: $hit"$'\n'
  done < <(code_files)
done <<<"$E2E_DEFS"
eq "R36: no code outside e2e.sh names a function e2e.sh defines, other than mode_e2e" "$uses" ""

finish
