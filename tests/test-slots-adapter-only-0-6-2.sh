#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-0-6-2 T18 (R19, G-12; capability-slots D-6 A): VERIFY_GRAPHS, FORMATTERS, SCAN_RULE_PACKS and
# CLIENT_EXPOSED_PREFIXES read the adapter only (KS_ADAPTER_ONLY, lib/slots.sh), as VERIFY_STACKS and the guard keys
# already do. A value in the environment, in a local config file (.agent/*.local.conf) or in the repo config (the
# first REPO_CONFIG entry) is ignored; the kit's adapter value, then the core's default, is what every reader shows:
#   kit-info slots     text and --json, unchanged from the run without the value; ks_value reads kit or core
#   agent-verify diff  its slot lines on stdout and in the report's Capability slots list, unchanged
#   agent-verify paths its slots section, unchanged
#   verify itself      full: no "needs attention" line for the four slots, the semgrep step's --config list, and the
#                      client-exposed scan; diff's affected-package graph (web: a workspace diff lists every package and
#                      never asks a graph); the format hook (kit-format-and-lint.sh), FORMATTERS' consumer
# Both sides: the same values in the kit's adapter do fill the slots and do reach verify, and the kit's value wins over
# a different value in every other layer. The control key, E2E_FRAMEWORK, still reads every layer through the same
# readers, so the layers really are in play.
# The cases tests/test-slots.sh, tests/test-slots-kit-info.sh and tests/test-slots-empty-additive.sh pin after the user's
# G-12 edit (docs/proposals/core-0-6-2-G-12-locked-edit.patch) agree with these.
# Both mocks: the web mock (a repo with a committed and a local config file) and the workspace mock (the root's one
# file). Kits are copies of each mock's kit/ without its E2E_FRAMEWORK, E2E_FRAMEWORK_DIRS, VERIFY_STACKS,
# VERIFY_GRAPHS and FORMATTERS lines, plus what a case needs. semgrep and gitleaks are stubs. The core runs by path.
# Synthetic data only. Needs no git history. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob

WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
KI="$CORE/bin/kit-info"; AV="$CORE/bin/agent-verify"; FMT_HOOK="$CORE/hooks/kit-format-and-lint.sh"
CLEAR=(E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE E2E_FILTER EXTRA_FAST_CMD
  TEST_EVIDENCE_REGEX VERIFY_STACKS VERIFY_GRAPHS FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES GUARD_PROD_RULES
  GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS KIT_CREDENTIALS SKIP
  AGENT_VERIFY_SKIP REQUIRE_TESTS CI FORCE_COLOR NO_COLOR AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD PROTECTED_TESTS ENV_FALLBACK_FROM REQUIRED_TOOLS VERIFY_STAMP
  FORMAL_MODEL IDENTIFIER_PATTERNS FAKE_IDS GITLEAKS_CONFIG VALUE_EXCLUDE AUDIT_VALUES SEMGREP_ENABLE_VERSION_CHECK
  SEMGREP_SEND_METRICS)
unset "${CLEAR[@]}"
ST="$WORK/state"; MODS="$WORK/mods"; PACKS="$WORK/packs"
mkdir -p "$ST" "$MODS" "$PACKS"

# ---- Stubs and synthetic modules ------------------------------------------------------------------------------------
# semgrep: answers --version, and appends every scan's arguments, one a line, to $ST/sg.log. gitleaks finds nothing.
printf '%s\n' '#!/usr/bin/env bash' \
  'for a in "$@"; do [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }; done' \
  "printf '%s\\n' \"\$@\" >> '$ST/sg.log'" \
  'exit 0' > "$WORK/bin/semgrep"
printf '%s\n' '#!/usr/bin/env bash' \
  'case "${1:-}" in' \
  '  version|--version|-v) echo 8.19.0; exit 0 ;;' \
  '  git|dir) exit 0 ;;' \
  '  *) echo "Error: unknown command \"${1:-}\" for \"gitleaks\"" >&2; exit 1 ;;' \
  'esac' > "$WORK/bin/gitleaks"
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
# synthstack.sh: a stack module that applies everywhere; its affected list is synth-mod-pkg, and it has no other verb.
printf '%s\n' '#!/usr/bin/env bash' \
  'case "${1:-}" in' \
  '  detect) exit 0 ;;' \
  "  affected|packages) printf 'synth-mod-pkg\\tthe module said so\\n'; exit 0 ;;" \
  '  *) exit 3 ;;' \
  'esac' > "$MODS/synthstack.sh"
# synthgraph.sh: a graph command; it leaves a mark and answers synth-graph-pkg.
printf '%s\n' '#!/usr/bin/env bash' \
  ": > '$ST/graph-ran'" \
  "printf 'synth-graph-pkg\\tthe graph said so\\n'" \
  'exit 0' > "$MODS/synthgraph.sh"
cp "$MODS/synthgraph.sh" "$MODS/othergraph.sh"
# synthfmt.sh: a formatter module that claims every file, leaves a mark and reports a problem (the hook blocks).
printf '%s\n' '#!/usr/bin/env bash' \
  "[[ \"\${1:-}\" == format ]] || exit 3" \
  ": > '$ST/fmt-ran'" \
  'echo "synthfmt: a synthetic problem"' \
  'exit 1' > "$MODS/synthfmt.sh"
cp "$MODS/synthfmt.sh" "$MODS/otherfmt.sh"
chmod +x "$MODS"/*.sh
printf 'rules: []\n' > "$PACKS/synth-layer.yml"
printf 'rules: []\n' > "$PACKS/synth-other.yml"

# The four keys' synthetic values, and a second set the kit's value must win over.
G="$MODS/synthstack.sh|$MODS/synthgraph.sh"; F="$MODS/synthfmt.sh"; P="$PACKS/synth-layer.yml"; X=SYNTHPUB
G2="$MODS/synthstack.sh|$MODS/othergraph.sh"; F2="$MODS/otherfmt.sh"; P2="$PACKS/synth-other.yml"; X2=OTHERPUB
KEYS=(VERIFY_GRAPHS FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES)
declare -A VAL=([VERIFY_GRAPHS]=$G [FORMATTERS]=$F [SCAN_RULE_PACKS]=$P [CLIENT_EXPOSED_PREFIXES]=$X)
declare -A MARK=([VERIFY_GRAPHS]=synthgraph [FORMATTERS]=synthfmt [SCAN_RULE_PACKS]=synth-layer [CLIENT_EXPOSED_PREFIXES]=SYNTHPUB)
declare -A MARK2=([VERIFY_GRAPHS]=othergraph [FORMATTERS]=otherfmt [SCAN_RULE_PACKS]=synth-other [CLIENT_EXPOSED_PREFIXES]=OTHERPUB)
declare -A SLOT=([VERIFY_GRAPHS]=graph [FORMATTERS]=formatter [SCAN_RULE_PACKS]=scanner-rules [CLIENT_EXPOSED_PREFIXES]=client-prefixes)
ALL_LINES=("VERIFY_GRAPHS=$G" "FORMATTERS=$F" "SCAN_RULE_PACKS=$P" "CLIENT_EXPOSED_PREFIXES=$X")
ALL_LINES2=("VERIFY_GRAPHS=$G2" "FORMATTERS=$F2" "SCAN_RULE_PACKS=$P2" "CLIENT_EXPOSED_PREFIXES=$X2")
SECRET_LINE='const s = process.env.SYNTHPUB_DB_SECRET;'
KB='secret-looking name in a client-exposed env var'

# ---- Pin what this test depends on ----------------------------------------------------------------------------------
got=$(grep -cE '[0-9]{12}' "${BASH_SOURCE[0]}"); eq "this file holds no twelve-digit run" "$got" 0
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"; WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for l in 'REPO_CONFIG=.kit/mock.conf' 'REPO_CONFIG=.agent/mock.local.conf' 'ENABLE_MARKER=.kit/mock.conf' \
  'SCAN_RULE_PACKS=@KIT@/kit/rules.yml' 'CLIENT_EXPOSED_PREFIXES=MOCKPUB'; do
  c=$(grep -cxF -- "$l" "$WEB_A"); eq "the web mock has the line $l" "$c" 1
done
for l in 'ENABLE_MARKER=.wskit/kit.conf' 'REPO_CONFIG=.wskit/kit.conf' 'WORKSPACE_REPOS=src/*'; do
  c=$(grep -cxF -- "$l" "$WS_A"); eq "the workspace mock has the line $l" "$c" 1
done
c=$(grep -cE '^(SCAN_RULE_PACKS|CLIENT_EXPOSED_PREFIXES)=' "$WS_A"); eq "the workspace mock sets neither additive key" "$c" 0
# The four keys are slot choice keys, and verify's consumers read them through ka_val only (the premise of R19).
REG=$(bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/slots.sh" && printf "%s\n" "${KS_SLOTS[@]}"' _ "$CORE") || exit 2
for k in "${KEYS[@]}"; do
  if grep -qE "^${SLOT[$k]}\\|[^|]*\\|[^|]*\\|[^|]*\\|$k\\|" <<<"$REG"; then ok; else out=$REG; bad "precondition: $k is the ${SLOT[$k]} slot's key"; fi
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
declare -A K_PLAIN=() K_ALL=() K_STK=() K_STKG=()
for m in web workspace; do
  K_PLAIN[$m]=$(mkkit "$m" plain) || exit 2
  K_ALL[$m]=$(mkkit "$m" all "${ALL_LINES[@]}") || exit 2
  K_STK[$m]=$(mkkit "$m" stack "VERIFY_STACKS=$MODS/synthstack.sh") || exit 2
  K_STKG[$m]=$(mkkit "$m" stackgraph "VERIFY_STACKS=$MODS/synthstack.sh" "VERIFY_GRAPHS=$G") || exit 2
done

# ---- Roots ----------------------------------------------------------------------------------------------------------
# The web root: main with the repo config committed, then feature with one synthetic exposed name committed.
R_WEB="$WORK/web"
new_git "$R_WEB" main || exit 2
mkdir -p "$R_WEB/.kit" "$R_WEB/.agent" "$R_WEB/src"
printf '# synthetic repo config\n' > "$R_WEB/.kit/mock.conf"
printf '.agent/\n' >> "$R_WEB/.git/info/exclude"
{ git -C "$R_WEB" add -A && git -C "$R_WEB" commit -qm cfg && git -C "$R_WEB" checkout -q -b feature; } || exit 2
printf '%s\n' "$SECRET_LINE" > "$R_WEB/src/pub.js"
{ git -C "$R_WEB" add src/pub.js && git -C "$R_WEB" commit -qm change; } || exit 2
# The workspace root: two repos on dev, each on feature; pkga commits the exposed name.
R_WS="$WORK/ws"
mkdir -p "$R_WS/.wskit"
printf 'BASE_BRANCH=dev\n' > "$R_WS/.wskit/kit.conf"
for p in pkga pkgb; do
  r="$R_WS/src/$p"
  mkdir -p "$r/src" || exit 2
  git init -q -b dev "$r" || exit 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  { git -C "$r" add -A && git -C "$r" commit -qm base && git -C "$r" checkout -q -b feature; } || exit 2
done
printf '%s\n' "$SECRET_LINE" > "$R_WS/src/pkga/src/pub.js"
{ git -C "$R_WS/src/pkga" add src/pub.js && git -C "$R_WS/src/pkga" commit -qm change; } || exit 2
declare -A ROOT=([web]=$R_WEB [workspace]=$R_WS) RCFG=([web]=.kit/mock.conf [workspace]=.wskit/kit.conf)
declare -A RHEAD=([web]='# synthetic repo config' [workspace]='BASE_BRANCH=dev')
declare -A FMT_FILE=([web]=$R_WEB/src/pub.js [workspace]=$R_WS/src/pkga/src/app.js)

cfg() {  # cfg <mock> [<line>...]: the repo config holds its first line and these; the web mock's local file is removed
  local m=$1 l f; shift
  f="${ROOT[$m]}/${RCFG[$m]}"
  printf '%s\n' "${RHEAD[$m]}" > "$f"
  for l in "$@"; do printf '%s\n' "$l" >> "$f"; done
  rm -f "$R_WEB/.agent/mock.local.conf"
}
cfg_local() { printf '%s\n' "$@" > "$R_WEB/.agent/mock.local.conf"; }
ENVS=()
put_layer() {  # put_layer <mock> <layer> <KEY=value>...: the lines in that layer alone (ENVS for the environment)
  local m=$1 layer=$2; shift 2
  cfg "$m"; ENVS=()
  case "$layer" in
    environment) ENVS=("$@") ;;
    repo) cfg "$m" "$@" ;;
    local) cfg_local "$@" ;;
  esac
}

# ---- Helpers --------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
ki() {  # ki <mock> <adapter.conf> <args>...: kit-info by path at the mock's root, with ENVS; $out, $rc
  local m=$1 a=$2 raw; shift 2
  raw=$(cd "${ROOT[$m]}" && env "${ENVS[@]}" KIT_ADAPTER="$a" "$KI" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s kit-info %s\nexit %s\n%s\n' "$m" "${ENVS[*]}" "$*" "$rc" "$out"; fi
  return 0
}
avr() {  # avr <mock> <adapter.conf> <args>...: agent-verify by path at the mock's root, with ENVS; $out, $rc
  local m=$1 a=$2 raw; shift 2
  raw=$(cd "${ROOT[$m]}" && env "${ENVS[@]}" KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify %s\nexit %s\n%s\n' "$m" "${ENVS[*]}" "$*" "$rc" "$out"; fi
  return 0
}
SLOT_RE='^(e2e|stack|graph|formatter|scanner-rules|secrets|prod-guards|client-prefixes|credentials): '
dv() {  # dv <mock> <adapter.conf>: agent-verify diff. DV: its slot lines on stdout, then the report's Capability slots
  # list without markup; RPT: the whole report; $out, $rc
  local m=$1 a=$2 cs
  rm -f "${ROOT[$m]}/.agent/change-report.md" "$ST/graph-ran"
  avr "$m" "$a" diff
  RPT=$(cat "${ROOT[$m]}/.agent/change-report.md" 2>/dev/null)
  cs=$(awk 'f && /^#/ { exit } f && NF { print } /^### Capability slots[[:space:]]*$/ { f = 1 }' <<<"$RPT" |
    sed -E 's/\*\*//g; s/`//g; s/^[[:space:]]*-[[:space:]]+//')
  DV="stdout:"$'\n'"$(grep -E "$SLOT_RE" <<<"$out")"$'\n'"report:"$'\n'"$cs"
}
pv() {  # pv <mock> <adapter.conf>: agent-verify paths; PV: its slots section (from "slots:" up to "tools:")
  local m=$1 a=$2
  avr "$m" "$a" paths
  PV=$(awk '/^tools:/ { f = 0 } f { print } /^slots:/ { f = 1 }' <<<"$out")
}
fv() {  # fv <mock> <adapter.conf>: agent-verify full; SGN: semgrep scans run; SG: the --config values they got; FL: the
  # FAIL label; $out, $rc
  local m=$1 a=$2
  rm -f "$ST/sg.log"; : > "$ST/sg.log"
  rm -f "${ROOT[$m]}/.agent/verify-stamp"
  avr "$m" "$a" full
  SGN=$(grep -cx scan "$ST/sg.log")
  SG=$(awk 'p { print; p = 0 } $0 == "--config" { p = 1 }' "$ST/sg.log")
  FL=$(grep -oE 'FAIL — at "[^"]*"' <<<"$out" | tail -n1); FL=${FL#FAIL — at \"}; FL=${FL%\"}
}
ksv() {  # ksv <mock> <adapter.conf> <KEY>: ks_value in a child bash at the mock's root, with ENVS; KV="<rc>|<KS_V>|<KS_SRC>"
  local m=$1 a=$2
  KV=$(cd "${ROOT[$m]}" && env "${ENVS[@]}" KIT_ADAPTER="$a" bash -c '
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/slots.sh" || exit 9
    ks_value "$2" "$3" >/dev/null; r=$?; printf "%s|%s|%s" "$r" "${KS_V//$'"'\n'"'/,}" "$KS_SRC"' _ "$CORE" "${ROOT[$m]}" "$3" 2>&1)
}
fmt_hook() {  # fmt_hook <mock> <adapter.conf>: the format hook on a Write of FMT_FILE, with ENVS; $out, $rc
  local m=$1 a=$2 payload
  rm -f "$ST/fmt-ran"
  payload=$(jq -n --arg f "${FMT_FILE[$m]}" --arg cwd "${ROOT[$m]}" \
    '{session_id: "s", cwd: $cwd, hook_event_name: "PostToolUse", tool_name: "Write", tool_input: {file_path: $f, content: "x"}}')
  out=$(cd "${ROOT[$m]}" && printf '%s' "$payload" | env "${ENVS[@]}" KIT_ADAPTER="$a" "$FMT_HOOK" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s) %s format hook\nexit %s\n%s\n' "$m" "${ENVS[*]}" "$rc" "$out"; fi
}
same() {  # same <name> <got> <wanted>: like eq, but shows both
  if [[ "$2" == "$3" ]]; then ok; else out="got:"$'\n'"$2"$'\n'"wanted:"$'\n'"$3"; bad "$1"; fi
}
mark_ran() { [[ -e "$ST/$1" ]]; }

# =====================================================================================================================
for m in web workspace; do
  P0=${K_PLAIN[$m]}
  layers=(environment repo); [[ "$m" == web ]] && layers+=(local)
  cfg "$m"

  # ---- Baselines: the plain kit, nothing set anywhere ---------------------------------------------------------------
  ENVS=(); ki "$m" "$P0" slots; B_TXT=$out; B_RC=$rc
  ENVS=(); ki "$m" "$P0" slots --json; B_JSON=$out
  ENVS=(); dv "$m" "$P0"; B_DV=$DV
  code "$m: baseline diff exits 0" 0
  ENVS=(); pv "$m" "$P0"; B_PV=$PV
  code "$m: baseline paths exits 0" 0
  if [[ -n "$B_PV" ]]; then ok; else bad "$m: precondition: paths has a slots section"; fi
  ENVS=(); fv "$m" "$P0"; B_FRC=$rc
  if [[ "$FL" == "risky values"* ]]; then bad "$m: precondition: full with the plain kit doesn't fail at risky values"; else ok; fi
  if (( SGN > 0 )); then ok; else out=$(cat "$ST/sg.log"); bad "$m: precondition: full runs the semgrep step (the stub records a scan)"; fi
  for k in "${KEYS[@]}"; do
    # The web mock's kit sets the two additive keys (rules.yml, MOCKPUB); nothing else sets any of the four.
    want="^${SLOT[$k]}: unfilled"
    [[ "$m" == web && ( $k == SCAN_RULE_PACKS || $k == CLIENT_EXPOSED_PREFIXES ) ]] && want="^${SLOT[$k]}: filled .*\\(kit\\)"
    if grep -qE "$want" <<<"$B_TXT"; then ok; else out=$B_TXT; bad "$m: precondition: with the plain kit, /$want/"; fi
    if grep -qE "${MARK[$k]}|${MARK2[$k]}" <<<"$B_TXT$B_JSON$B_DV$B_PV"; then bad "$m: precondition: no baseline names ${MARK[$k]}"; else ok; fi
    ENVS=(); ksv "$m" "$P0" "$k"; declare "B_KV_$k=$KV"
  done

  # ---- Each key alone in each layer: every reader is as it was without it (G-12) -------------------------------------
  for layer in "${layers[@]}"; do
    for k in "${KEYS[@]}"; do
      T="$m: $k in the $layer"
      put_layer "$m" "$layer" "$k=${VAL[$k]}"; E=(${ENVS[@]+"${ENVS[@]}"})
      ki "$m" "$P0" slots; same "$T: kit-info slots prints what it prints without it" "$out" "$B_TXT"
      code "$T: kit-info slots exits as without it" "$B_RC"
      hasnt "$T: no slot is filled from the $layer" '\((environment|repo: |local: )'
      ENVS=(${E[@]+"${E[@]}"}); ki "$m" "$P0" slots --json; same "$T: kit-info slots --json is unchanged" "$out" "$B_JSON"
      ENVS=(${E[@]+"${E[@]}"}); ki "$m" "$P0" slots "${SLOT[$k]}"
      hasnt "$T: kit-info slots ${SLOT[$k]} doesn't show it" "${MARK[$k]}"
      ENVS=(${E[@]+"${E[@]}"}); dv "$m" "$P0"
      same "$T: diff's slot lines are unchanged" "$DV" "$B_DV"
      if grep -q "${MARK[$k]}" <<<"$RPT"; then out=$RPT; bad "$T: the change report doesn't name it"; else ok; fi
      ENVS=(${E[@]+"${E[@]}"}); pv "$m" "$P0"
      same "$T: paths' slots section is unchanged" "$PV" "$B_PV"
      ENVS=(${E[@]+"${E[@]}"}); ksv "$m" "$P0" "$k"
      bk="B_KV_$k"; eq "$T: ks_value reads the adapter only, as without it" "$KV" "${!bk}"
      if [[ "$KV" == "0|"*"|kit" || "$KV" == "0|"*"|core" ]]; then ok; else out=$KV; bad "$T: ks_value's source is kit or core"; fi
      ENVS=()
    done

    # ---- Verify itself, all four keys in the layer at once ----------------------------------------------------------
    T="$m: the four keys in the $layer"
    put_layer "$m" "$layer" "${ALL_LINES[@]}"; E=(${ENVS[@]+"${ENVS[@]}"})
    fv "$m" "$P0"
    code "$T: full exits as without them" "$B_FRC"
    if [[ "$FL" == "risky values"* ]]; then bad "$T: full doesn't fail at risky values"; else ok; fi
    hasnt "$T: full doesn't flag SYNTHPUB_ as client-exposed" "$KB"
    hasnt "$T: full has no needs-attention line for the four slots" '^[[:space:]]*! (graph|formatter|scanner-rules|client-prefixes):'
    if (( SGN > 0 )); then ok; else bad "$T: full still runs the semgrep step"; fi
    if grep -qF "$P" <<<"$SG"; then out=$SG; bad "$T: semgrep never gets the layer's rule pack"; else ok; fi
    ENVS=(${E[@]+"${E[@]}"}); fmt_hook "$m" "$P0"
    code "$T: the format hook allows (no formatter from the $layer)" 0
    if mark_ran fmt-ran; then bad "$T: the format hook never runs the layer's formatter"; else ok; fi
    if [[ "$m" == web ]]; then
      ENVS=(${E[@]+"${E[@]}"}); dv "$m" "${K_STK[$m]}"
      code "$T: diff with a stack module exits 0" 0
      if mark_ran graph-ran; then bad "$T: diff never runs the layer's graph command"; else ok; fi
      if grep -q synth-mod-pkg <<<"$RPT" && ! grep -q synth-graph-pkg <<<"$RPT"; then ok
      else out=$RPT; bad "$T: diff's affected packages are the module's (synth-mod-pkg), not the layer's graph's"; fi
    fi
    ENVS=()
  done
  cfg "$m"

  # ---- The adapter's value: it fills the slot and reaches verify (the other side) -----------------------------------
  KA_=${K_ALL[$m]}
  T="$m: the four keys in the kit"
  ENVS=(); ki "$m" "$KA_" slots
  if [[ "$out" != "$B_TXT" ]]; then ok; else bad "$T: kit-info slots differs from the plain kit's"; fi
  for k in "${KEYS[@]}"; do
    ENVS=(); ki "$m" "$KA_" slots "${SLOT[$k]}"
    has "$T: ${SLOT[$k]} is filled from the kit with it" "^${SLOT[$k]}: filled .*${MARK[$k]}.*\\(kit\\)"
    ENVS=(); ksv "$m" "$KA_" "$k"
    if [[ "$KV" == "0|"*"${MARK[$k]}"*"|kit" ]]; then ok; else out=$KV; bad "$T: ks_value reads $k from the kit"; fi
  done
  ENVS=(); ki "$m" "$KA_" slots --json
  for k in "${KEYS[@]}"; do has "$T: --json names ${MARK[$k]}" "${MARK[$k]}"; done
  ENVS=(); pv "$m" "$KA_"
  out=$PV
  for k in "${KEYS[@]}"; do has "$T: paths' slots section names ${MARK[$k]}" "${MARK[$k]}"; done
  ENVS=(); fv "$m" "$KA_"
  if [[ "$rc" == 1 && "$FL" == *"risky values"* ]]; then ok; else bad "$T: full fails at risky values (exit $rc, label '$FL')"; fi
  if grep -qF "$P" <<<"$SG"; then ok; else out=$SG; bad "$T: semgrep gets the kit's rule pack"; fi
  ENVS=(); fmt_hook "$m" "$KA_"
  code "$T: the format hook runs the kit's formatter, which blocks" 2
  if mark_ran fmt-ran; then ok; else bad "$T: the kit's formatter ran"; fi
  if [[ "$m" == web ]]; then
    ENVS=(); dv "$m" "${K_STKG[$m]}"
    code "$T: diff with the kit's graph exits 0" 0
    if mark_ran graph-ran; then ok; else out=$RPT; bad "$T: diff runs the kit's graph command"; fi
    if grep -q synth-graph-pkg <<<"$RPT"; then ok; else out=$RPT; bad "$T: diff's affected packages are the graph's (synth-graph-pkg)"; fi
  fi

  # ---- The adapter's value wins over a different value in every other layer -----------------------------------------
  ENVS=(); ki "$m" "$KA_" slots; A_TXT=$out
  ENVS=(); dv "$m" "$KA_"; A_DV=$DV
  for layer in "${layers[@]}"; do
    T="$m: the kit's values, and others in the $layer"
    put_layer "$m" "$layer" "${ALL_LINES2[@]}"; E=(${ENVS[@]+"${ENVS[@]}"})
    ki "$m" "$KA_" slots
    same "$T: kit-info slots shows the kit's values only" "$out" "$A_TXT"
    for k in "${KEYS[@]}"; do hasnt "$T: kit-info slots doesn't show ${MARK2[$k]}" "${MARK2[$k]}"; done
    ENVS=(${E[@]+"${E[@]}"}); dv "$m" "$KA_"
    same "$T: diff's slot lines are the kit's" "$DV" "$A_DV"
    for k in "${KEYS[@]}"; do
      ENVS=(${E[@]+"${E[@]}"}); ksv "$m" "$KA_" "$k"
      if [[ "$KV" == "0|"*"${MARK[$k]}"*"|kit" && "$KV" != *"${MARK2[$k]}"* ]]; then ok
      else out=$KV; bad "$T: ks_value reads $k from the kit, without the $layer's value"; fi
    done
    ENVS=(${E[@]+"${E[@]}"}); fv "$m" "$KA_"
    if grep -qF "$P2" <<<"$SG"; then out=$SG; bad "$T: semgrep gets the kit's pack, not the $layer's"; else ok; fi
    ENVS=()
  done
  cfg "$m"

  # ---- The control: E2E_FRAMEWORK still reads every layer, through the same readers ---------------------------------
  declare -A FW=([environment]=playwright [repo]=hurl [local]=maestro)
  declare -A SRC=([environment]='environment' [repo]="repo: ${RCFG[$m]//./\\.}" [local]='local: \.agent/mock\.local\.conf')
  for layer in "${layers[@]}"; do
    T="$m: the control, E2E_FRAMEWORK in the $layer"
    put_layer "$m" "$layer" "E2E_FRAMEWORK=${FW[$layer]}"; E=(${ENVS[@]+"${ENVS[@]}"})
    ki "$m" "$P0" slots e2e
    has "$T: kit-info fills e2e from the $layer" "^e2e: filled ${FW[$layer]} \\(${SRC[$layer]}\\)"
    ENVS=(${E[@]+"${E[@]}"}); ki "$m" "$P0" slots
    if [[ "$out" != "$B_TXT" ]]; then ok; else bad "$T: kit-info slots differs from the baseline"; fi
    ENVS=(${E[@]+"${E[@]}"}); dv "$m" "$P0"
    if [[ "$DV" != "$B_DV" ]]; then ok; else out=$DV; bad "$T: diff's slot lines differ from the baseline"; fi
    ENVS=(${E[@]+"${E[@]}"}); pv "$m" "$P0"
    if [[ "$PV" != "$B_PV" ]]; then ok; else out=$PV; bad "$T: paths' slots section differs from the baseline"; fi
    ENVS=(${E[@]+"${E[@]}"}); ksv "$m" "$P0" E2E_FRAMEWORK
    if [[ "$KV" == "0|${FW[$layer]}|"* && "$KV" != *"|kit" && "$KV" != *"|core" ]]; then ok
    else out=$KV; bad "$T: ks_value reads it from the $layer"; fi
    ENVS=()
  done
  cfg "$m"
  unset FW SRC
done

finish
