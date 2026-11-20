#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and stub bodies
# capability-slots T9 (D-5: A, the S3b review's F2; R2's note, R3, R25): an empty `KEY=` on the highest repo-config file
# that has the line wins, as cfg_get (lib/common.sh) and av_load_config (lib/verify/config.sh) read it, so the slot
# reports what agent-verify runs.
#   E2E_CMD             `E2E_CMD=` in the local file over `E2E_CMD=<cmd>` in the repo config, with E2E_FRAMEWORK=custom:
#                       ks_value gives the empty value (as cfg_get does, for each way of writing it), `kit-info slots e2e`
#                       says invalid (custom needs E2E_CMD) and exits 1, diff's Needs attention has the e2e invalid line,
#                       and `agent-verify e2e` FAILs without running the repo's command.
#   other repo keys     the same for E2E_NONE_REASON (none without a reason: invalid), E2E_EVIDENCE_REGEX (a bad ERE in the
#                       repo config, blanked locally: filled, and e2e runs) and EXTRA_FAST_CMD (blanked locally: the
#                       stack slot is unfilled, and fast doesn't run it).
#   unchanged           an empty value in a lower file never beats a set one above it, and an empty environment variable
#                       never wins (R2). Without the empty line, the repo config's value applies.
# The web mock (its committed and local files) and the workspace mock with a second REPO_CONFIG entry added to its kit
# (its own mock has one file). Kits are copies of each mock's kit/ without its E2E_FRAMEWORK, E2E_FRAMEWORK_DIRS,
# VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines. The core runs by path ("$CORE/bin/..."). Last, the S3b review's
# repros for F1 and F2 run against this core and must exit 0; where they aren't present (inside a kit, say) that check
# is skipped with a note. Synthetic data only. Needs no git history. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob

RSUB=.agent/review/ship/core-workflow-s3b-capability-slots
REPRO_DIR=${S3B_REPRO_DIR:-}
if [[ -z "$REPRO_DIR" ]]; then
  if [[ -d "$CORE/$RSUB" ]]; then REPRO_DIR="$CORE/$RSUB"
  else
    gcd=$(git -C "$CORE" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || gcd=""
    [[ -n "$gcd" && -d "${gcd%/.git}/$RSUB" ]] && REPRO_DIR="${gcd%/.git}/$RSUB"
  fi
fi

WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
KI="$CORE/bin/kit-info"; AV="$CORE/bin/agent-verify"
CLEAR=(E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE E2E_FILTER EXTRA_FAST_CMD
  TEST_EVIDENCE_REGEX VERIFY_STACKS VERIFY_GRAPHS FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES GUARD_PROD_RULES
  GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS KIT_CREDENTIALS SKIP
  AGENT_VERIFY_SKIP REQUIRE_TESTS CI FORCE_COLOR NO_COLOR AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD PROTECTED_TESTS ENV_FALLBACK_FROM REQUIRED_TOOLS VERIFY_STAMP
  FORMAL_MODEL S3B_REPRO_DIR)
unset "${CLEAR[@]}"
for t in claude node make; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Stubs: the repo's own commands. Each logs its run and prints test evidence ------------------------------------
E2E_LOG="$WORK/e2e.log"; FAST_LOG="$WORK/fast.log"; export E2E_LOG FAST_LOG
for s in synth-e2e synth-e2e-local; do
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s $*" >> "$E2E_LOG"\necho "Tests: 3 passed"\n' "$s" > "$WORK/bin/$s"
  chmod +x "$WORK/bin/$s"
done
printf '#!/usr/bin/env bash\nprintf "synth-fast\\n" >> "$FAST_LOG"\necho "Tests: 2 passed"\n' > "$WORK/bin/synth-fast"
chmod +x "$WORK/bin/synth-fast"

# ---- Pin what this test depends on ----------------------------------------------------------------------------------
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"; WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for l in 'REPO_CONFIG=.kit/mock.conf' 'REPO_CONFIG=.agent/mock.local.conf' 'ENABLE_MARKER=.kit/mock.conf'; do
  c=$(grep -cxF -- "$l" "$WEB_A"); eq "the web mock has the line $l" "$c" 1
done
for l in 'ENABLE_MARKER=.wskit/kit.conf' 'REPO_CONFIG=.wskit/kit.conf' 'WORKSPACE_REPOS=src/*'; do
  c=$(grep -cxF -- "$l" "$WS_A"); eq "the workspace mock has the line $l" "$c" 1
done

# ---- Kits -----------------------------------------------------------------------------------------------------------
DROP='^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)='
mkkit() {  # mkkit <mock> <name> [<adapter line>...]: prints the adapter.conf path
  local m=$1 d="$WORK/kits/$1-$2/kit" l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE "$DROP" "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
declare -A KIT=()
KIT[web]=$(mkkit web plain) || exit 2
KIT[workspace]=$(mkkit workspace local 'REPO_CONFIG=.wskit/local.conf') || exit 2

# ---- Roots ----------------------------------------------------------------------------------------------------------
R_WEB="$WORK/web"
new_git "$R_WEB" main || exit 2
mkdir -p "$R_WEB/.kit" "$R_WEB/.agent"
printf '# synthetic repo config\n' > "$R_WEB/.kit/mock.conf"
printf '.agent/\n' >> "$R_WEB/.git/info/exclude"
{ git -C "$R_WEB" add -A && git -C "$R_WEB" commit -qm cfg && git -C "$R_WEB" checkout -q -b feature; } || exit 2
printf 'synthetic change\n' > "$R_WEB/change.txt"
{ git -C "$R_WEB" add change.txt && git -C "$R_WEB" commit -qm change; } || exit 2
R_WS="$WORK/ws"
mkdir -p "$R_WS/.wskit"
for p in pkga pkgb; do
  r="$R_WS/src/$p"
  mkdir -p "$r/src" || exit 2
  git init -q -b dev "$r" || exit 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  { git -C "$r" add -A && git -C "$r" commit -qm base && git -C "$r" checkout -q -b feature; } || exit 2
  printf 'export const more = 2;\n' > "$r/src/more.js"
done
declare -A ROOT=([web]=$R_WEB [workspace]=$R_WS) RUNAT=([web]=$R_WEB [workspace]=$R_WS/src/pkga)
declare -A RCFG=([web]=.kit/mock.conf [workspace]=.wskit/kit.conf) LCFG=([web]=.agent/mock.local.conf [workspace]=.wskit/local.conf)
declare -A RHEAD=([web]='# synthetic repo config' [workspace]='BASE_BRANCH=dev')

cfg() {  # cfg <mock> [<line>...]: the repo config holds its first line and these; no local file
  local m=$1 l f; shift
  f="${ROOT[$m]}/${RCFG[$m]}"
  printf '%s\n' "${RHEAD[$m]}" > "$f"
  for l in "$@"; do printf '%s\n' "$l" >> "$f"; done
  rm -f "${ROOT[$m]}/${LCFG[$m]}"
}
cfg_local() { local m=$1; shift; printf '%s\n' "$@" > "${ROOT[$m]}/${LCFG[$m]}"; }

# ---- Helpers --------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
ENVS=()
ki() {  # ki <mock> <args>...: kit-info by path at the mock's root, with ENVS; $out, $rc
  local m=$1 raw; shift
  raw=$(cd "${ROOT[$m]}" && env "${ENVS[@]}" KIT_ADAPTER="${KIT[$m]}" "$KI" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s kit-info %s\nexit %s\n%s\n' "$m" "${ENVS[*]}" "$*" "$rc" "$out"; fi
  return 0
}
av() {  # av <mock> <mode>: agent-verify by path, with ENVS (diff at the root, e2e and fast where they run); $out, $rc
  local m=$1 mode=$2 d raw
  d=${ROOT[$m]}; [[ "$mode" == diff ]] || d=${RUNAT[$m]}
  : > "$E2E_LOG"; : > "$FAST_LOG"
  raw=$(cd "$d" && env "${ENVS[@]}" KIT_ADAPTER="${KIT[$m]}" "$AV" "$mode" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify %s\nexit %s\n%s\n' "$d" "${ENVS[*]}" "$mode" "$rc" "$out"; fi
  return 0
}
ksv() {  # ksv <mock> <KEY>: ks_value and cfg_get in a child bash, with ENVS; KV="<rc>|<KS_V>", CG=cfg_get's value
  local m=$1 r
  r=$(cd "${ROOT[$m]}" && env "${ENVS[@]}" KIT_ADAPTER="${KIT[$m]}" bash -c '
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/slots.sh" || exit 9
    ks_value "$2" "$3" >/dev/null; r=$?; printf "%s|%s\n" "$r" "$KS_V"; c=$(cfg_get "$2" "$3"); printf "cg=[%s]" "$c"' \
    _ "$CORE" "${ROOT[$m]}" "$2" 2>&1)
  local cre=$'\n''cg=\[(.*)\]$'
  KV=${r%%$'\n'*}; CG="<none>"
  [[ "$r" =~ $cre ]] && CG=${BASH_REMATCH[1]}
}
logged() {  # logged <name> <log> <wanted line count>
  local n; n=$(grep -c . "$2" 2>/dev/null); n=${n:-0}
  if [[ "$n" == "$3" ]]; then ok; else local o=$out; out="$2 has $n lines: $(cat "$2" 2>/dev/null)"$'\n'"$o"; bad "$1"; out=$o; fi
}
json_state() {  # json_state: the first element's state in $out (kit-info slots <id> --json)
  jq -r 'if type == "array" then .[0].state else .state end' <<<"$out" 2>/dev/null
}
CUSTOM=('E2E_FRAMEWORK=custom' 'E2E_CMD=synth-e2e')

for m in web workspace; do
  RF=${RCFG[$m]}; LF=${LCFG[$m]}; RFRE=${RF//./\\.}
  ENVS=()

  # ---- E2E_CMD: control first, the repo's command applies ----------------------------------------------------------
  T="$m: E2E_CMD in the repo config only"
  cfg "$m" "${CUSTOM[@]}"
  ki "$m" slots e2e
  code "$T: kit-info slots e2e exits 0" 0
  has "$T: filled custom from the repo config" "^e2e: filled custom \\(repo: $RFRE\\)"
  has "$T: it runs the repo's command" '^  run: .*\(synth-e2e\)'
  av "$m" e2e
  code "$T: agent-verify e2e exits 0" 0
  has "$T: agent-verify e2e passes" '^VERIFY e2e: PASS'
  logged "$T: the repo's command ran once" "$E2E_LOG" 1

  # ---- E2E_CMD= in the local file wins, however it's written ------------------------------------------------------
  for line in 'E2E_CMD=' 'export E2E_CMD=' 'E2E_CMD=""' "E2E_CMD=''" '  E2E_CMD=   '; do
    T="$m: [$line] in $LF over E2E_CMD=synth-e2e in $RF"
    cfg "$m" "${CUSTOM[@]}"; cfg_local "$m" "$line"
    ksv "$m" E2E_CMD
    eq "$T: cfg_get reads it as empty (precondition)" "$CG" ""
    eq "$T: ks_value gives the empty value, as cfg_get does" "$KV" "0|"
    ki "$m" slots e2e
    code "$T: kit-info slots e2e exits 1" 1
    has "$T: the slot is invalid: custom needs E2E_CMD" '^e2e: invalid — E2E_FRAMEWORK=custom in .* needs E2E_CMD'
    hasnt "$T: it isn't reported as filled" '^e2e: filled'
    hasnt "$T: it doesn't claim the repo's command runs" 'synth-e2e'
  done
  T="$m: E2E_CMD= in $LF over E2E_CMD=synth-e2e in $RF"
  cfg "$m" "${CUSTOM[@]}"; cfg_local "$m" 'E2E_CMD='
  ki "$m" slots e2e --json
  eq "$T: the JSON's state is invalid" "$(json_state)" invalid
  ki "$m" slots
  code "$T: kit-info slots exits 1" 1
  has "$T: kit-info slots lists e2e as invalid" '^e2e: invalid'
  av "$m" diff
  code "$T: diff exits 0" 0
  has "$T: diff's Needs attention has the e2e invalid line" '^e2e: invalid config — .*needs E2E_CMD'
  has "$T: the change report is RISK" '^CHANGE REPORT: RISK'
  rpt=$(cat "${ROOT[$m]}/.agent/change-report.md" 2>/dev/null)
  if grep -qE 'e2e: invalid config' <<<"$rpt"; then ok; else out=$rpt; bad "$T: the report file has the e2e invalid line"; fi
  av "$m" e2e
  code "$T: agent-verify e2e exits 1, as the slot says" 1
  has "$T: agent-verify e2e FAILs on the missing E2E_CMD" '^VERIFY e2e: FAIL.*needs E2E_CMD'
  logged "$T: the repo's command didn't run" "$E2E_LOG" 0

  # ---- Unchanged: a lower file's empty line, an empty environment variable, a set local value ----------------------
  T="$m: E2E_CMD= in $RF under E2E_CMD=synth-e2e-local in $LF"
  cfg "$m" 'E2E_FRAMEWORK=custom' 'E2E_CMD='; cfg_local "$m" 'E2E_CMD=synth-e2e-local'
  ksv "$m" E2E_CMD; eq "$T: ks_value gives the local value" "$KV" "0|synth-e2e-local"
  ki "$m" slots e2e
  code "$T: kit-info slots e2e exits 0" 0
  has "$T: it runs the local command" '^  run: .*\(synth-e2e-local\)'
  av "$m" e2e
  code "$T: agent-verify e2e exits 0" 0
  if grep -qx 'synth-e2e-local ' "$E2E_LOG" || grep -qx 'synth-e2e-local' "$E2E_LOG"; then ok
  else out=$(cat "$E2E_LOG"); bad "$T: the local command ran"; fi

  T="$m: E2E_CMD empty in the environment over E2E_CMD=synth-e2e in $RF"
  cfg "$m" "${CUSTOM[@]}"
  ENVS=(E2E_CMD=); ksv "$m" E2E_CMD; eq "$T: ks_value gives the repo's value" "$KV" "0|synth-e2e"
  ENVS=(E2E_CMD=); ki "$m" slots e2e
  has "$T: still filled custom from the repo config" "^e2e: filled custom \\(repo: $RFRE\\)"
  ENVS=(E2E_CMD=); av "$m" e2e
  code "$T: agent-verify e2e exits 0" 0
  logged "$T: the repo's command ran" "$E2E_LOG" 1
  ENVS=()

  # ---- E2E_NONE_REASON= in the local file: none without a reason ---------------------------------------------------
  T="$m: E2E_NONE_REASON= in $LF over a reason in $RF"
  cfg "$m" 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic: no journeys here'
  ki "$m" slots e2e
  has "$T: control: declined with the repo's reason" '^e2e: declined none .*synthetic: no journeys here'
  cfg_local "$m" 'E2E_NONE_REASON='
  ksv "$m" E2E_NONE_REASON; eq "$T: ks_value gives the empty value" "$KV" "0|"; eq "$T: as cfg_get does" "$CG" ""
  ki "$m" slots e2e
  code "$T: kit-info slots e2e exits 1" 1
  has "$T: invalid: none needs E2E_NONE_REASON" '^e2e: invalid — E2E_FRAMEWORK=none in .* needs E2E_NONE_REASON'
  hasnt "$T: not declined" '^e2e: declined'
  av "$m" diff
  has "$T: diff's Needs attention has the e2e invalid line" '^e2e: invalid config — .*needs E2E_NONE_REASON'
  av "$m" e2e
  code "$T: agent-verify e2e exits 1, as the slot says" 1
  has "$T: agent-verify e2e FAILs on the missing reason" '^VERIFY e2e: FAIL.*needs E2E_NONE_REASON'

  # ---- E2E_EVIDENCE_REGEX= in the local file blanks the repo's bad ERE ----------------------------------------------
  T="$m: E2E_EVIDENCE_REGEX= in $LF over a bad ERE in $RF"
  cfg "$m" "${CUSTOM[@]}" 'E2E_EVIDENCE_REGEX=(['
  ki "$m" slots e2e
  code "$T: control: kit-info slots e2e exits 1 on the bad ERE" 1
  has "$T: control: invalid on E2E_EVIDENCE_REGEX" '^e2e: invalid — E2E_EVIDENCE_REGEX'
  cfg_local "$m" 'E2E_EVIDENCE_REGEX='
  ksv "$m" E2E_EVIDENCE_REGEX; eq "$T: ks_value gives the empty value" "$KV" "0|"; eq "$T: as cfg_get does" "$CG" ""
  ki "$m" slots e2e
  code "$T: kit-info slots e2e exits 0" 0
  has "$T: filled custom" '^e2e: filled custom'
  hasnt "$T: no evidence line with the bad ERE" 'evidence: /\(\['
  av "$m" e2e
  code "$T: agent-verify e2e exits 0, as the slot says" 0
  has "$T: agent-verify e2e passes" '^VERIFY e2e: PASS'
  logged "$T: the repo's command ran" "$E2E_LOG" 1

  # ---- EXTRA_FAST_CMD= in the local file: the stack slot is unfilled -----------------------------------------------
  T="$m: EXTRA_FAST_CMD= in $LF over EXTRA_FAST_CMD=synth-fast in $RF"
  cfg "$m" 'EXTRA_FAST_CMD=synth-fast'
  ki "$m" slots stack
  has "$T: control: filled from the repo config" "^stack: filled synth-fast \\(repo: $RFRE\\)"
  cfg_local "$m" 'EXTRA_FAST_CMD='
  ksv "$m" EXTRA_FAST_CMD; eq "$T: ks_value gives the empty value" "$KV" "0|"; eq "$T: as cfg_get does" "$CG" ""
  ki "$m" slots stack
  has "$T: the stack slot is unfilled" '^stack: unfilled'
  hasnt "$T: not filled by the repo's command" 'synth-fast'
  av "$m" diff
  has "$T: diff's Needs attention has the stack line" '^stack: no stack module and no EXTRA_FAST_CMD'
  if [[ "$m" == web ]]; then
    av "$m" fast
    logged "$T: fast doesn't run the repo's command either" "$FAST_LOG" 0
    cfg "$m" 'EXTRA_FAST_CMD=synth-fast'
    av "$m" fast
    logged "$T: control: without the empty line, fast runs it" "$FAST_LOG" 1
  fi
  cfg "$m"
done

# =====================================================================================================================
# The S3b review's repros (F1, F2): each exits 1 while its bug is there. Run against this core, from a copy whose
# common.sh points CORE here.
if [[ -n "$REPRO_DIR" && -f "$REPRO_DIR/common.sh" ]]; then
  RC_DIR="$WORK/repros"; mkdir -p "$RC_DIR" || exit 2
  cp -p "$REPRO_DIR"/common.sh "$REPRO_DIR"/repro-*.sh "$RC_DIR/" || exit 2
  n=$(grep -c '^CORE=' "$RC_DIR/common.sh"); eq "the repros' common.sh sets CORE on one line" "$n" 1
  sed -i 's|^CORE=.*|CORE=${REPRO_CORE:?}|' "$RC_DIR/common.sh" || exit 2
  for r in repro-adapter-key-layers.sh repro-additive-repo-layer.sh repro-empty-override.sh; do
    if [[ ! -f "$RC_DIR/$r" ]]; then out="not in $REPRO_DIR"; bad "the repro $r is there"; continue; fi
    out=$(cd "$WORK" && REPRO_CORE="$CORE" bash "$RC_DIR/$r" 2>&1 </dev/null); rc=$?
    if (( SHOW )); then printf '\n$ %s\nexit %s\n%s\n' "$r" "$rc" "$out"; fi
    code "the S3b repro $r exits 0 (its bug is gone)" 0
  done
else
  printf '# note: the S3b repros (%s) aren'"'"'t here; that check is skipped\n' "$RSUB"
fi

finish
