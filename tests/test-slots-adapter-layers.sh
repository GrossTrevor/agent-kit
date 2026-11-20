#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# capability-slots T9 (D-5: A, the S3b review's F1; R2's note, R7, R9, R10): which layers a slot key reads.
#   adapter-only  VERIFY_STACKS and the prod-guards keys (GUARD_PROD_RULES, GUARD_DESTRUCTIVE_DB, GUARD_LOCAL_DB_HOSTS,
#                 GUARD_SNAPSHOT_RULES, PROTECTED_TEST_GLOBS) are read by their consumers only through ka_val, so the
#                 slot reads the kit, then the core. A value in the environment or in a repo-config file changes neither
#                 `kit-info slots` (text and --json) nor `agent-verify diff`'s slot lines; the same value in the kit's
#                 adapter does. The guard hook agrees: a rule kit-info lists is a rule the guard applies.
#   every layer   E2E_FRAMEWORK and the repo keys (KS_REPO_KEYS) still read environment, local, repo, kit, core.
# The other registry keys (VERIFY_GRAPHS, FORMATTERS, SCAN_RULE_PACKS, CLIENT_EXPOSED_PREFIXES) aren't pinned either
# way here: the locked tests/test-slots.sh still layers them (docs/proposals/questions-T9.md).
# Both mocks: the web mock (a repo with a committed and a local config file) and the workspace mock (the root's one
# file). Kits are copies of each mock's kit/ without its E2E_FRAMEWORK, E2E_FRAMEWORK_DIRS, VERIFY_STACKS,
# VERIFY_GRAPHS and FORMATTERS lines, plus what a case needs. The core runs by path ("$CORE/bin/..."). Last, the S3b
# review's repros for F1 and F2 run against this core and must exit 0; where they aren't present (inside a kit, say)
# that check is skipped with a note. Synthetic data only. Needs no git history. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob

# Where the S3b repros are: S3B_REPRO_DIR, else this core's .agent/, else its main checkout's (worked out before
# GIT_CEILING_DIRECTORIES confines git to $WORK).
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
KI="$CORE/bin/kit-info"; AV="$CORE/bin/agent-verify"; GUARD="$CORE/hooks/kit-guard-bash.sh"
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

# ---- Pin what this test depends on ----------------------------------------------------------------------------------
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"; WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for l in 'REPO_CONFIG=.kit/mock.conf' 'REPO_CONFIG=.agent/mock.local.conf' 'ENABLE_MARKER=.kit/mock.conf'; do
  c=$(grep -cxF -- "$l" "$WEB_A"); eq "the web mock has the line $l" "$c" 1
done
for l in 'ENABLE_MARKER=.wskit/kit.conf' 'REPO_CONFIG=.wskit/kit.conf' 'WORKSPACE_REPOS=src/*'; do
  c=$(grep -cxF -- "$l" "$WS_A"); eq "the workspace mock has the line $l" "$c" 1
done
c=$(grep -cE '^REPO_CONFIG=' "$WS_A"); eq "the workspace mock has one REPO_CONFIG entry" "$c" 1

# The premise (D-5's context): the consumers read the adapter-only keys through ka_val, never from the environment or
# a repo-config file. lib/verify/, lib/stacks/, lib/kit-rules.sh, lib/kit-common.sh and hooks/ are the consumers.
CONS=("$CORE/lib/verify" "$CORE/lib/stacks" "$CORE/lib/kit-rules.sh" "$CORE/lib/kit-common.sh" "$CORE/hooks")
ADAPTER_ONLY=(VERIFY_STACKS GUARD_PROD_RULES GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS)
for k in "${ADAPTER_ONLY[@]}" VERIFY_GRAPHS FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES; do
  hits=$(grep -rnE "\\\$\\{?$k([^A-Z0-9_]|\$)|cfg_get[[:space:]]+[^[:space:]]+[[:space:]]+\"?$k\\b" "${CONS[@]}" 2>/dev/null)
  out=$hits; eq "consumers never read $k from the environment or with cfg_get" "$hits" ""
  reads=$(grep -rnE "ka_val[[:space:]]+[a-z_]+[[:space:]]+$k\\b|kr__section[[:space:]]+[A-Z_]+[[:space:]]+$k\\b" "${CONS[@]}" 2>/dev/null)
  if [[ -n "$reads" ]]; then ok; else out="(no ka_val read)"; bad "a consumer reads $k through ka_val (or kr__section)"; fi
done
KS_REPO=$(bash -c '. "$1/lib/slots.sh" && printf "%s\n" "${KS_REPO_KEYS[@]}"' _ "$CORE") || exit 2
for k in E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD TEST_EVIDENCE_REGEX; do
  if grep -qx "$k" <<<"$KS_REPO"; then ok; else out=$KS_REPO; bad "precondition: KS_REPO_KEYS holds $k"; fi
done
for k in "${ADAPTER_ONLY[@]}" E2E_FRAMEWORK; do
  if grep -qx "$k" <<<"$KS_REPO"; then out=$KS_REPO; bad "precondition: $k isn't in KS_REPO_KEYS"; else ok; fi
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
RULE='synthetic layer rule|cmd:synthshipper push'
declare -A K_PLAIN=() K_STACK=() K_GUARD=() K_FW=()
for m in web workspace; do
  K_PLAIN[$m]=$(mkkit "$m" plain) || exit 2
  K_STACK[$m]=$(mkkit "$m" stack 'VERIFY_STACKS=py') || exit 2
  K_GUARD[$m]=$(mkkit "$m" guard "GUARD_PROD_RULES=$RULE") || exit 2
  K_FW[$m]=$(mkkit "$m" fw 'E2E_FRAMEWORK=bats') || exit 2
done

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
printf 'BASE_BRANCH=dev\n' > "$R_WS/.wskit/kit.conf"
for p in pkga pkgb; do
  r="$R_WS/src/$p"
  mkdir -p "$r/src" || exit 2
  git init -q -b dev "$r" || exit 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  { git -C "$r" add -A && git -C "$r" commit -qm base && git -C "$r" checkout -q -b feature; } || exit 2
  printf 'export const more = 2;\n' > "$r/src/more.js"
done
declare -A ROOT=([web]=$R_WEB [workspace]=$R_WS) RCFG=([web]=.kit/mock.conf [workspace]=.wskit/kit.conf)
declare -A RHEAD=([web]='# synthetic repo config' [workspace]='BASE_BRANCH=dev')

cfg() {  # cfg <mock> [<line>...]: the repo config holds its first line and these; the web mock's local file is removed
  local m=$1 l f; shift
  f="${ROOT[$m]}/${RCFG[$m]}"
  printf '%s\n' "${RHEAD[$m]}" > "$f"
  for l in "$@"; do printf '%s\n' "$l" >> "$f"; done
  rm -f "$R_WEB/.agent/mock.local.conf"
}
cfg_local() { printf '%s\n' "$@" > "$R_WEB/.agent/mock.local.conf"; }

# ---- Helpers --------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
ENVS=()
ki() {  # ki <mock> <adapter.conf> <args>...: kit-info by path at the mock's root, with ENVS; $out, $rc
  local m=$1 a=$2 raw; shift 2
  raw=$(cd "${ROOT[$m]}" && env "${ENVS[@]}" KIT_ADAPTER="$a" "$KI" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s kit-info %s\nexit %s\n%s\n' "$m" "${ENVS[*]}" "$*" "$rc" "$out"; fi
  return 0
}
SLOT_RE='^(e2e|stack|graph|formatter|scanner-rules|secrets|prod-guards|client-prefixes|credentials): '
dv() {  # dv <mock> <adapter.conf>: agent-verify diff at the mock's root, with ENVS. DV: its slot lines on stdout, then
  # the report's Capability slots list without markup; $out, $rc
  local m=$1 a=$2 raw rpt cs
  rm -f "${ROOT[$m]}/.agent/change-report.md"
  raw=$(cd "${ROOT[$m]}" && env "${ENVS[@]}" KIT_ADAPTER="$a" "$AV" diff 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify diff\nexit %s\n%s\n' "$m" "${ENVS[*]}" "$rc" "$out"; fi
  rpt=$(cat "${ROOT[$m]}/.agent/change-report.md" 2>/dev/null)
  cs=$(awk 'f && /^#/ { exit } f && NF { print } /^### Capability slots[[:space:]]*$/ { f = 1 }' <<<"$rpt" |
    sed -E 's/\*\*//g; s/`//g; s/^[[:space:]]*-[[:space:]]+//')
  DV="stdout:"$'\n'"$(grep -E "$SLOT_RE" <<<"$out")"$'\n'"report:"$'\n'"$cs"
}
guard() {  # guard <mock> <adapter.conf> <command>: the Bash guard hook on <command> at the mock's root; $rc
  local m=$1 a=$2 payload
  payload=$(jq -n --arg c "$3" --arg cwd "${ROOT[$m]}" \
    '{session_id: "s", cwd: $cwd, hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "x"}}')
  out=$(cd "${ROOT[$m]}" && printf '%s' "$payload" | env "${ENVS[@]}" KIT_ADAPTER="$a" "$GUARD" 2>&1); rc=$?
}
ksv() {  # ksv <mock> <adapter.conf> <KEY>: ks_value in a child bash at the mock's root, with ENVS; KV="<rc>|<KS_V>|<KS_SRC>"
  local m=$1 a=$2
  KV=$(cd "${ROOT[$m]}" && env "${ENVS[@]}" KIT_ADAPTER="$a" bash -c '
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/slots.sh" || exit 9
    ks_value "$2" "$3" >/dev/null; r=$?; printf "%s|%s|%s" "$r" "${KS_V//$'"'\n'"'/,}" "$KS_SRC"' _ "$CORE" "${ROOT[$m]}" "$3" 2>&1)
}
same() {  # same <name> <got> <wanted>: like eq, but shows both
  if [[ "$2" == "$3" ]]; then ok; else out="got:"$'\n'"$2"$'\n'"wanted:"$'\n'"$3"; bad "$1"; fi
}

# =====================================================================================================================
for m in web workspace; do
  P=${K_PLAIN[$m]}
  layers=(environment repo); [[ "$m" == web ]] && layers+=(local)
  cfg "$m"

  # Baselines: the plain kit, nothing set anywhere.
  ENVS=(); ki "$m" "$P" slots; B_TXT=$out; B_RC=$rc
  ENVS=(); ki "$m" "$P" slots --json; B_JSON=$out
  ENVS=(); dv "$m" "$P"; B_DV=$DV
  code "$m: baseline diff exits 0" 0
  if grep -qE '^stack: unfilled' <<<"$B_TXT"; then ok; else out=$B_TXT; bad "$m: precondition: stack is unfilled with the plain kit"; fi
  if grep -qE '^stack: ' <<<"$B_DV"; then ok; else out=$B_DV; bad "$m: precondition: diff has a stack line with the plain kit"; fi
  if grep -q synthshipper <<<"$B_TXT$B_JSON"; then out=$B_TXT; bad "$m: precondition: the baseline has no synthetic rule"; else ok; fi
  ENVS=(); guard "$m" "$P" 'synthshipper push --all'
  code "$m: precondition: the guard lets 'synthshipper push' through with the plain kit" 0

  # VERIFY_STACKS and GUARD_PROD_RULES outside the kit change nothing.
  for layer in "${layers[@]}"; do
    for kv in "VERIFY_STACKS=py" "GUARD_PROD_RULES=$RULE"; do
      k=${kv%%=*}; T="$m: $k in the $layer"
      cfg "$m"; ENVS=()
      case "$layer" in
        environment) ENVS=("$kv") ;;
        repo) cfg "$m" "$kv" ;;
        local) cfg_local "$kv" ;;
      esac
      E=("${ENVS[@]}")
      ki "$m" "$P" slots; same "$T: kit-info slots prints what it prints without it" "$out" "$B_TXT"
      code "$T: kit-info slots exits as without it" "$B_RC"
      ENVS=("${E[@]}"); ki "$m" "$P" slots --json; same "$T: kit-info slots --json is unchanged" "$out" "$B_JSON"
      ENVS=("${E[@]}"); ki "$m" "$P" slots stack
      has "$T: the stack slot is still unfilled" '^stack: unfilled'
      hasnt "$T: no slot is filled from the $layer" "\\((environment|repo: |local: )"
      ENVS=("${E[@]}"); dv "$m" "$P"
      same "$T: diff's slot lines are unchanged" "$DV" "$B_DV"
      ENVS=("${E[@]}"); ksv "$m" "$P" "$k"
      if [[ "$KV" == "0|"*"|kit" || "$KV" == "0|"*"|core" ]]; then ok; else out=$KV; bad "$T: ks_value reads $k from the kit or the core"; fi
      if [[ "$KV" == *py* || "$KV" == *synthshipper* ]]; then out=$KV; bad "$T: ks_value doesn't see the $layer's value"; else ok; fi
      if [[ "$k" == GUARD_PROD_RULES ]]; then
        ENVS=("${E[@]}"); guard "$m" "$P" 'synthshipper push --all'
        code "$T: the guard still lets it through, as kit-info says" 0
      fi
      ENVS=()
    done
  done
  cfg "$m"

  # The other prod-guards keys: the environment and the repo config don't reach ks_value either.
  for k in GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS; do
    case "$k" in
      GUARD_LOCAL_DB_HOSTS) v=synthdb.layer.invalid ;;
      PROTECTED_TEST_GLOBS) v='*.synthlayer' ;;
      *) v='synthetic layer rule|cmd:synthlayer wipe' ;;
    esac
    ENVS=(); ksv "$m" "$P" "$k"; base=$KV
    ENVS=("$k=$v"); ksv "$m" "$P" "$k"; eq "$m: $k in the environment doesn't change ks_value" "$KV" "$base"
    for layer in "${layers[@]}"; do
      [[ "$layer" == environment ]] && continue
      if [[ "$layer" == repo ]]; then cfg "$m" "$k=$v"; else cfg "$m"; cfg_local "$k=$v"; fi
      ENVS=(); ksv "$m" "$P" "$k"; eq "$m: $k in the $layer file doesn't change ks_value" "$KV" "$base"
    done
    cfg "$m"
  done

  # The same values in the kit's adapter do change them (the control).
  T="$m: VERIFY_STACKS=py in the kit"
  ENVS=(); ki "$m" "${K_STACK[$m]}" slots stack
  has "$T: the stack slot is filled from the kit" '^stack: filled py \(kit\)'
  ENVS=(); dv "$m" "${K_STACK[$m]}"
  if grep -qE '^stack: ' <<<"$DV"; then out=$DV; bad "$T: diff has no stack line"; else ok; fi
  ENVS=(VERIFY_STACKS=js); ki "$m" "${K_STACK[$m]}" slots stack
  has "$T: the environment's VERIFY_STACKS=js doesn't override it" '^stack: filled py \(kit\)'
  cfg "$m" 'VERIFY_STACKS=js'
  ENVS=(); ki "$m" "${K_STACK[$m]}" slots stack
  has "$T: the repo config's VERIFY_STACKS=js doesn't override it" '^stack: filled py \(kit\)'
  cfg "$m"

  T="$m: the GUARD_PROD_RULES rule in the kit"
  ENVS=(); ki "$m" "${K_GUARD[$m]}" slots prod-guards
  has "$T: kit-info lists it in the merged list" 'synthshipper push'
  has "$T: from the kit" '^prod-guards: filled .*\(kit\)'
  ENVS=(); ki "$m" "${K_GUARD[$m]}" slots prod-guards --json
  has "$T: and in the JSON" 'synthshipper push'
  ENVS=(); guard "$m" "${K_GUARD[$m]}" 'synthshipper push --all'
  code "$T: the guard blocks it, as kit-info says" 2
  ENVS=(); ki "$m" "${K_GUARD[$m]}" slots
  if [[ "$out" != "$B_TXT" ]]; then ok; else bad "$T: kit-info slots differs from the plain kit's"; fi

  # E2E_FRAMEWORK still reads every layer: kit bats, repo hurl, local maestro, environment playwright.
  K=${K_FW[$m]}
  T="$m: E2E_FRAMEWORK"
  cfg "$m"; ENVS=(); ki "$m" "$K" slots e2e
  has "$T: from the kit" '^e2e: filled bats \(kit\)'
  cfg "$m" 'E2E_FRAMEWORK=hurl'; ENVS=(); ki "$m" "$K" slots e2e
  has "$T: the repo config wins over the kit" "^e2e: filled hurl \\(repo: ${RCFG[$m]//./\\.}\\)"
  if [[ "$m" == web ]]; then
    cfg_local 'E2E_FRAMEWORK=maestro'; ENVS=(); ki "$m" "$K" slots e2e
    has "$T: the local file wins over the repo config" '^e2e: filled maestro \(local: \.agent/mock\.local\.conf\)'
  fi
  ENVS=(E2E_FRAMEWORK=playwright); ki "$m" "$K" slots e2e
  has "$T: the environment wins over every file" '^e2e: filled playwright \(environment\)'
  cfg "$m"

  # The repo keys still read every layer (none is an adapter key, so there's no kit layer for them).
  for k in E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD TEST_EVIDENCE_REGEX; do
    cfg "$m"; ENVS=(); ksv "$m" "$P" "$k"; eq "$m: $k unset anywhere is empty, from the core" "$KV" "0||core"
    cfg "$m" "$k=synth-repo-$k"; ENVS=(); ksv "$m" "$P" "$k"
    eq "$m: $k from the repo config" "$KV" "0|synth-repo-$k|repo:${RCFG[$m]}"
    if [[ "$m" == web ]]; then
      cfg_local "$k=synth-local-$k"; ENVS=(); ksv "$m" "$P" "$k"
      eq "$m: $k from the local file, over the repo config" "$KV" "0|synth-local-$k|local:.agent/mock.local.conf"
    fi
    ENVS=("$k=synth-env-$k"); ksv "$m" "$P" "$k"
    eq "$m: $k from the environment, over every file" "$KV" "0|synth-env-$k|environment"
  done
  cfg "$m"
  T="$m: EXTRA_FAST_CMD"
  cfg "$m" 'EXTRA_FAST_CMD=synth-fast'; ENVS=(); ki "$m" "$P" slots stack
  has "$T: from the repo config fills the stack slot" "^stack: filled synth-fast \\(repo: ${RCFG[$m]//./\\.}\\)"
  cfg "$m"; ENVS=(EXTRA_FAST_CMD=synth-fast); ki "$m" "$P" slots stack
  has "$T: from the environment fills it" '^stack: filled synth-fast \(environment\)'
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
