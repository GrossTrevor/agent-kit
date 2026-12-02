#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# capability-slots T1 (R1, R2, R4-R7, R10, R12, R13, R25, R37): the slot registry in lib/slots.sh (KS_SLOTS, nine rows
# of eight fields), KS_REPO_KEYS, ks_value (the value and its source: environment, local:<file>, repo:<file>, kit,
# core), the generic ks_state (dispatching to ks_state_<id>) and ks_attention; the two KA_KEYS rows E2E_FRAMEWORK
# (kind s, empty) and E2E_FRAMEWORK_DIRS (kind a, @CORE@/lib/slots/e2e). e2e's own messages are T2's and aren't pinned
# here. Kits are built in $WORK from a copy of the web mock's kit/, without its E2E lines. Synthetic data only. Needs
# no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Every key a slot reads, cleared: agent-verify exports the repo's config (EXTRA_FAST_CMD among it) to the tests it runs.
CLEAR=(E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD
  TEST_EVIDENCE_REGEX VERIFY_STACKS VERIFY_GRAPHS FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES GUARD_PROD_RULES
  GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS KIT_CREDENTIALS)
unset "${CLEAR[@]}"
cd "$WORK" || exit 2

# ---- Kits: copies of the web mock's kit/, without the E2E lines a later task adds ----------------------------------
mkkit() {  # mkkit <dir> [<extra grep -vE pattern>]: a copy of the web mock's kit/ in <dir>/kit
  local d=$1 drop='^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)='
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/web/kit" "$d/" || exit 2
  grep -vE "$drop" "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/kit/adapter.conf.1" || exit 2
  if [[ -n "${2:-}" ]]; then grep -vE "$2" "$d/kit/adapter.conf.1" > "$d/kit/adapter.conf" || exit 2
  else cp "$d/kit/adapter.conf.1" "$d/kit/adapter.conf"; fi
  rm -f "$d/kit/adapter.conf.1"
}
K_WEB="$WORK/kweb"; mkkit "$K_WEB"
K_PLAIN="$WORK/kplain"; mkkit "$K_PLAIN" '^(VERIFY_STACKS|FORMATTERS)='
K_KITE2E="$WORK/kkite2e"; mkkit "$K_KITE2E"
printf 'E2E_FRAMEWORK=kitval\nVERIFY_GRAPHS=kitgraph\n' >> "$K_KITE2E/kit/adapter.conf"
K_ADD="$WORK/kadd"; mkkit "$K_ADD"
printf 'CLIENT_EXPOSED_PREFIXES=MOCKPUBTWO\n' >> "$K_ADD/kit/adapter.conf"

use_kit() {  # use_kit <kitdir>: point the sourced adapter at <kitdir>/kit/adapter.conf and read it again
  export KIT_ADAPTER="$1/kit/adapter.conf"; ka_load
}

# ---- Source the libraries: adapter, common, then slots ------------------------------------------------------------
export KIT_ADAPTER="$K_WEB/kit/adapter.conf"
# shellcheck source=../lib/adapter.sh
. "$CORE/lib/adapter.sh" || exit 2
# shellcheck source=../lib/common.sh
. "$CORE/lib/common.sh" || exit 2
cache_before=$(declare -p KA_CACHE)
src_out=""; src_rc=1
if [[ -f "$CORE/lib/slots.sh" ]]; then
  # shellcheck source=../lib/slots.sh
  . "$CORE/lib/slots.sh" > "$WORK/source-1.out" 2>&1; src_rc=$?
  src_out=$(cat "$WORK/source-1.out")
fi
out="lib/slots.sh: exit $src_rc, output: $src_out"; rc=$src_rc
[[ -f "$CORE/lib/slots.sh" ]] && ok || bad "lib/slots.sh exists"
code "sourcing lib/slots.sh succeeds" 0
eq "sourcing lib/slots.sh prints nothing" "$src_out" ""
declare -p KS_SLOTS >/dev/null 2>&1 || KS_SLOTS=()
declare -p KS_REPO_KEYS >/dev/null 2>&1 || KS_REPO_KEYS=()
eq "sourcing lib/slots.sh reads no adapter key (it runs nothing)" "$(declare -p KA_CACHE)" "$cache_before"

# Sourcing twice prints nothing and changes nothing.
snap() { declare -p KS_SLOTS KS_REPO_KEYS 2>&1; declare -F | grep -E ' (ks_|KS_)'; declare -p KA KA_CACHE 2>&1 | sha256sum; }
before=$(snap)
# shellcheck source=../lib/slots.sh
. "$CORE/lib/slots.sh" > "$WORK/source-2.out" 2>&1; src_rc=$?
again="rc=$src_rc"$'\n'"$(cat "$WORK/source-2.out")$(snap)"
eq "sourcing lib/slots.sh a second time prints nothing and changes no array or function" "$again" "rc=0"$'\n'"$before"

# ---- The registry: nine rows, eight fields each ------------------------------------------------------------------
declare -A KIND=() REQ=() ADD=() KEYS=()
ids=""; bad_rows=""
for r in "${KS_SLOTS[@]}"; do
  n=$(awk -F'|' '{print NF}' <<<"$r")
  [[ "$n" == 8 ]] || bad_rows+="$r ($n fields)"$'\n'
  IFS='|' read -r id kind req add keys _ <<<"$r"
  ids+="${ids:+ }$id"; KIND[$id]=$kind; REQ[$id]=$req; ADD[$id]=$add; KEYS[$id]=$keys
done
eq "every registry row has eight fields: id|kind|required|additive|keys|owner|what runs|evidence" "$bad_rows" ""
eq "the slot ids are exactly design §3's nine, each once" "$(tr ' ' '\n' <<<"$ids" | sort | paste -sd' ')" \
  "client-prefixes credentials e2e formatter graph prod-guards scanner-rules secrets stack"
bad_vals=""
for id in "${!KIND[@]}"; do
  [[ "${KIND[$id]}" =~ ^(run|list|tool)$ ]] || bad_vals+="$id kind=${KIND[$id]} "
  [[ "${REQ[$id]}" =~ ^(yes|no)$ ]] || bad_vals+="$id required=${REQ[$id]} "
  [[ "${ADD[$id]}" =~ ^(yes|no)$ ]] || bad_vals+="$id additive=${ADD[$id]} "
done
eq "kind is run, list or tool; required and additive are yes or no" "$bad_vals" ""
kinds=""; reqd=""; adds=""
for id in e2e stack graph formatter scanner-rules secrets prod-guards client-prefixes credentials; do
  kinds+="$id=${KIND[$id]:-} "
  [[ "${REQ[$id]:-}" == yes ]] && reqd+="$id "
  [[ "${ADD[$id]:-}" == yes ]] && adds+="$id "
done
eq "each slot's kind is design §3's" "$kinds" \
  "e2e=run stack=run graph=tool formatter=run scanner-rules=list secrets=run prod-guards=list client-prefixes=list credentials=tool "
eq "e2e and stack are the required slots" "$reqd" "e2e stack "
eq "scanner-rules, prod-guards and client-prefixes are the additive slots" "$adds" "scanner-rules prod-guards client-prefixes "
out=${KEYS[e2e]:-}; has "e2e's choice key is E2E_FRAMEWORK" '^E2E_FRAMEWORK( |$)'
for k in E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX; do has "e2e names $k" "(^| )$k( |$)"; done
out=${KEYS[stack]:-}; has "stack's choice key is VERIFY_STACKS, with EXTRA_FAST_CMD as its fallback" '^VERIFY_STACKS( .*)? EXTRA_FAST_CMD( |$)'
for pair in graph:VERIFY_GRAPHS formatter:FORMATTERS scanner-rules:SCAN_RULE_PACKS \
  client-prefixes:CLIENT_EXPOSED_PREFIXES credentials:KIT_CREDENTIALS; do
  out=${KEYS[${pair%%:*}]:-}; has "${pair%%:*} names ${pair#*:}" "(^| )${pair#*:}( |$)"
done
out=${KEYS[prod-guards]:-}
for k in GUARD_PROD_RULES GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS; do
  has "prod-guards names $k" "(^| )$k( |$)"
done

# R12: every key a row names is an adapter key, a documented repo-config key, or an adapter function.
out="KS_REPO_KEYS: ${KS_REPO_KEYS[*]:-}"
for k in E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD TEST_EVIDENCE_REGEX; do
  has "KS_REPO_KEYS holds $k" "(: | )$k( |$)"
done
declare -A KNOWN=()
for e in "${KA_KEYS[@]}"; do KNOWN[${e%%|*}]=1; done
for k in "${KS_REPO_KEYS[@]}" "${KA_FUNCTIONS[@]}"; do KNOWN[$k]=1; done
stale=""; nkeys=0
for id in $ids; do
  for k in ${KEYS[$id]}; do nkeys=$((nkeys + 1)); [[ -n "${KNOWN[$k]:-}" ]] || stale+="$id:$k "; done
done
eq "R12: every registry key is in KA_KEYS, KS_REPO_KEYS or KA_FUNCTIONS" "$stale" ""
(( nkeys >= 15 )) && ok || { out="$nkeys keys"; bad "R12 checked the registry's keys (at least the 15 design §3 names)"; }
# The check itself: a renamed key is caught.
probe=$( fake=("x|run|no|no|NO_SUCH_RENAMED_KEY|t|t|t"); for r in "${fake[@]}"; do IFS='|' read -r _ _ _ _ keys _ <<<"$r"
  for k in $keys; do [[ -n "${KNOWN[$k]:-}" ]] || echo "stale $k"; done; done )
eq "R12's check catches a key that's in none of them" "$probe" "stale NO_SUCH_RENAMED_KEY"

# ---- The two adapter keys (R13), through kit-info and the sourced adapter -----------------------------------------
export KIT_ADAPTER="$WORK/none/adapter.conf"
run "$CORE/bin/kit-info" get E2E_FRAMEWORK; code "kit-info get E2E_FRAMEWORK is a known key" 0; eq "with no adapter it is empty" "$out" ""
run "$CORE/bin/kit-info" get E2E_FRAMEWORK_DIRS; code "kit-info get E2E_FRAMEWORK_DIRS is a known key" 0
eq "with no adapter it is the core's framework directory" "$out" "$CORE/lib/slots/e2e"
run bash -c '. "$1/lib/adapter.sh" || exit 9; printf "%s %s\n" "${KA_KIND[E2E_FRAMEWORK]:-?}" "${KA_KIND[E2E_FRAMEWORK_DIRS]:-?}"' _ "$CORE"
eq "E2E_FRAMEWORK is kind s, E2E_FRAMEWORK_DIRS kind a" "$out" "s a"
run bash -c '. "$1/lib/adapter.sh" || exit 9; [[ -n "${KA_DOC[E2E_FRAMEWORK]:-}" && -n "${KA_DOC[E2E_FRAMEWORK_DIRS]:-}" ]] && echo documented' _ "$CORE"
eq "both keys have a description" "$out" "documented"
KD="$WORK/kdirs"; mkkit "$KD"; export KIT_ADAPTER="$KD/kit/adapter.conf"
printf 'E2E_FRAMEWORK=first\nE2E_FRAMEWORK=second\nE2E_FRAMEWORK_DIRS=@KIT@/kit/e2e\n' >> "$KIT_ADAPTER"
run "$CORE/bin/kit-info" get E2E_FRAMEWORK; eq "a kit's E2E_FRAMEWORK: the last line wins" "$out" "second"
run "$CORE/bin/kit-info" get E2E_FRAMEWORK_DIRS
eq "a kit's E2E_FRAMEWORK_DIRS comes after the core's directory, never replacing it" "$out" "$CORE/lib/slots/e2e"$'\n'"$KD/kit/e2e"
run "$CORE/bin/kit-info" health --no-verify; hasnt "neither key is an unknown key to health" 'unknown key E2E_FRAMEWORK'
use_kit "$K_WEB"

# ---- R2 and R37: resolution and its source, every subset of the four layers ----------------------------------------
R="$WORK/repo"; new_git "$R"; mkdir -p "$R/.kit" "$R/.agent"
REPO_RE='^repo:(.*/)?\.kit/mock\.conf$'; LOCAL_RE='^local:(.*/)?\.agent/mock\.local\.conf$'
resolve() {  # resolve <root> <KEY>: ks_value, with KS_V and KS_SRC reset first so a missing function can't pass
  KS_V="<unset>"; KS_SRC="<unset>"; ks_value "$1" "$2" >/dev/null 2>&1
}
for key in E2E_FRAMEWORK VERIFY_GRAPHS; do
  errs=""
  # G-12 (capability-slots D-6 A): VERIFY_GRAPHS reads the adapter only, so the environment, local and repo layers
  # are set below but never win; E2E_FRAMEWORK still reads every layer.
  layered=1; [[ $key == VERIFY_GRAPHS ]] && layered=0
  for mask in $(seq 0 15); do
    unset "$key"; : > "$R/.kit/mock.conf"; : > "$R/.agent/mock.local.conf"
    want_v=""; want_src='^core$'
    if (( mask & 1 )); then use_kit "$K_KITE2E"; want_v=kitval; [[ $key == VERIFY_GRAPHS ]] && want_v=kitgraph; want_src='^kit$'
    else use_kit "$K_WEB"; fi
    (( mask & 2 )) && { printf '%s=repoval\n' "$key" > "$R/.kit/mock.conf"; (( layered )) && { want_v=repoval; want_src=$REPO_RE; }; }
    (( mask & 4 )) && { printf '%s=localval\n' "$key" > "$R/.agent/mock.local.conf"; (( layered )) && { want_v=localval; want_src=$LOCAL_RE; }; }
    (( mask & 8 )) && { export "$key=envval"; (( layered )) && { want_v=envval; want_src='^environment$'; }; }
    resolve "$R" "$key"
    [[ "$KS_V" == "$want_v" && "$KS_SRC" =~ $want_src ]] || errs+="layers=$mask: KS_V=$KS_V KS_SRC=$KS_SRC (wanted $want_v /$want_src/)"$'\n'
    # An empty environment variable doesn't win.
    if (( ! (mask & 8) )); then
      export "$key="; resolve "$R" "$key"
      [[ "$KS_V" == "$want_v" && "$KS_SRC" =~ $want_src ]] || errs+="layers=$mask, empty env: KS_V=$KS_V KS_SRC=$KS_SRC (wanted $want_v /$want_src/)"$'\n'
      unset "$key"
    fi
  done
  unset "$key"
  if (( layered )); then
    out=$errs; [[ -z "$errs" ]] && ok || bad "$key: the highest layer set wins (environment, local, repo, kit, core), its source recorded; an empty environment value never wins"
  else
    out=$errs; [[ -z "$errs" ]] && ok || bad "$key: the adapter only (kit, then core), its source recorded; the environment, local and repo config never win (G-12)"
  fi
done
use_kit "$K_WEB"

# ---- Parity with cfg_get (core-verify D-5) -------------------------------------------------------------------------
: > "$R/.agent/mock.local.conf"
errs=""
while IFS=$'\t' read -r line want; do
  printf '%b\n' "$line" > "$R/.kit/mock.conf"
  resolve "$R" E2E_FRAMEWORK; cg=$(cfg_get "$R" E2E_FRAMEWORK)
  [[ "$KS_V" == "$want" && "$cg" == "$want" && "$KS_SRC" =~ $REPO_RE ]] || errs+="[$line]: ks_value=[$KS_V] ($KS_SRC) cfg_get=[$cg] wanted [$want]"$'\n'
done <<'EOF'
E2E_FRAMEWORK=alpha	alpha
export E2E_FRAMEWORK=alpha	alpha
  E2E_FRAMEWORK=alpha	alpha
E2E_FRAMEWORK="alpha # kept"	alpha # kept
E2E_FRAMEWORK='alpha beta'	alpha beta
E2E_FRAMEWORK="alpha" # dropped	alpha
E2E_FRAMEWORK=alpha # dropped	alpha
E2E_FRAMEWORK=alpha   	alpha
E2E_FRAMEWORK=alpha\r	alpha
E2E_FRAMEWORK=first\nE2E_FRAMEWORK=alpha	alpha
# E2E_FRAMEWORK=commented\nE2E_FRAMEWORK=alpha	alpha
EOF
out=$errs; [[ -z "$errs" ]] && ok || bad "ks_value parses a repo config line exactly as cfg_get does"

# A linked worktree finds the main checkout's repo config.
M="$WORK/main"; new_git "$M"; WT="$WORK/wt"
git -C "$M" worktree add -q -b wt "$WT" >/dev/null 2>&1 || exit 2
mkdir -p "$M/.kit" "$M/.agent"
printf 'E2E_CMD=echo from-main-repo\n' > "$M/.kit/mock.conf"
printf 'E2E_FRAMEWORK=from-main-local\n' > "$M/.agent/mock.local.conf"
resolve "$WT" E2E_FRAMEWORK; eq "from a linked worktree, the main checkout's local config is read" "$KS_V" "from-main-local"
out=$KS_SRC; has "and its source is local" "$LOCAL_RE"
resolve "$WT" E2E_CMD; eq "from a linked worktree, the main checkout's repo config is read" "$KS_V" "echo from-main-repo"
out=$KS_SRC; has "and its source is repo" "$REPO_RE"

# ---- The generic states and ks_attention (R4, R5, R7, R25) ---------------------------------------------------------
S="$WORK/srepo"; new_git "$S"; mkdir -p "$S/.kit" "$S/.agent"
state() {  # state <root> <id>: ks_state, with KS_STATE and KS_VALUE reset first
  KS_STATE="<unset>"; KS_VALUE="<unset>"; KS_SRC="<unset>"; ks_state "$1" "$2" >/dev/null 2>&1
}
attention() { out=$(ks_attention "$1" 2>&1); rc=$?; }

use_kit "$K_PLAIN"
state "$S" stack; eq "stack: no stack module and no EXTRA_FAST_CMD is unfilled" "$KS_STATE" "unfilled"
state "$S" formatter; eq "formatter: no FORMATTERS is unfilled" "$KS_STATE" "unfilled"
state "$S" e2e; eq "e2e: the web mock without its E2E lines is unfilled" "$KS_STATE" "unfilled"
attention "$S"; code "ks_attention exits 0" 0
has "R4: a required slot that's unfilled (stack) has an attention line" '^stack:'
has "R4: e2e, required and unfilled, has an attention line" '^e2e:'
hasnt "R5: an optional slot that's unfilled (formatter) has none" '^formatter'
hasnt "the lines carry no markup" '^[-*#]|\*\*'
printf 'EXTRA_FAST_CMD=tests/run.sh\n' > "$S/.kit/mock.conf"
state "$S" stack; eq "stack: EXTRA_FAST_CMD in the repo config fills it" "$KS_STATE" "filled"
attention "$S"; hasnt "and then stack has no attention line" '^stack:'
: > "$S/.kit/mock.conf"

use_kit "$K_WEB"
state "$S" stack; eq "stack: VERIFY_STACKS from the kit fills it" "$KS_STATE" "filled"
eq "its source is kit" "$KS_SRC" "kit"
out=$(tr '\n' ' ' <<<"$KS_VALUE"); has "its value is the kit's modules" '(^| )js[ ,]+py( |$)'
state "$S" formatter; eq "formatter: FORMATTERS from the kit fills it" "$KS_STATE" "filled"
attention "$S"; hasnt "a slot filled by the kit has no attention line" '^(stack|formatter|graph|client-prefixes):'

# R7: an additive slot's value is the merged list; a higher layer never narrows it.
use_kit "$K_ADD"
state "$S" client-prefixes; eq "client-prefixes: filled from the kit" "$KS_STATE" "filled"
out=$(tr '\n' ' ' <<<"$KS_VALUE"); has "its value is every line the kit added, in order" '(^| )MOCKPUB[ ,]+MOCKPUBTWO( |$)'
export CLIENT_EXPOSED_PREFIXES=ENVPUB
state "$S" client-prefixes; out=$(tr '\n' ' ' <<<"$KS_VALUE")
has "an environment value doesn't remove what the kit set" '(^| )MOCKPUB[ ,]+MOCKPUBTWO( |$|[ ,])'
hasnt "G-12: nor adds to it: CLIENT_EXPOSED_PREFIXES reads the adapter only" 'ENVPUB'
unset CLIENT_EXPOSED_PREFIXES
printf 'CLIENT_EXPOSED_PREFIXES=REPOPUB\n' > "$S/.kit/mock.conf"
state "$S" client-prefixes; out=$(tr '\n' ' ' <<<"$KS_VALUE")
has "a repo config value doesn't remove what the kit set either" '(^| )MOCKPUB[ ,]+MOCKPUBTWO( |$|[ ,])'
: > "$S/.kit/mock.conf"

# R25, narrowed by G-12 (capability-slots D-6 A): VERIFY_GRAPHS reads the adapter only, so a value in the environment,
# a local file or the repo config doesn't fill the slot, and graph (optional) has no attention line.
use_kit "$K_WEB"
export VERIFY_GRAPHS='js|envgraph'
state "$S" graph; eq "G-12: graph: VERIFY_GRAPHS from the environment doesn't fill it" "$KS_STATE" "unfilled"
eq "it has no source, not environment" "$KS_SRC" ""
attention "$S"; hasnt "G-12: no attention line for an environment VERIFY_GRAPHS" '^graph:'
unset VERIFY_GRAPHS
printf 'VERIFY_GRAPHS=js|localgraph\n' > "$S/.agent/mock.local.conf"
state "$S" graph; eq "G-12: graph from a local file stays unfilled, not local:<file>" "$KS_STATE" "unfilled"
attention "$S"; hasnt "G-12: no attention line for a local-file VERIFY_GRAPHS" '^graph:'
: > "$S/.agent/mock.local.conf"
printf 'VERIFY_GRAPHS=js|repograph\n' > "$S/.kit/mock.conf"
state "$S" graph; eq "G-12: graph from the committed repo config stays unfilled, not repo:<file>" "$KS_STATE" "unfilled"
attention "$S"; hasnt "and then graph has no attention line" '^graph:'
: > "$S/.kit/mock.conf"

# Every slot is in exactly one of the four states, on both kits.
errs=""
for k in "$K_WEB" "$K_PLAIN"; do
  use_kit "$k"
  for id in $ids; do
    state "$S" "$id"; [[ "$KS_STATE" =~ ^(filled|declined|unfilled|invalid)$ ]] || errs+="${k##*/} $id: $KS_STATE"$'\n'
  done
done
out=$errs; [[ -z "$errs" && -n "$ids" ]] && ok || bad "every registered slot's state is filled, declined, unfilled or invalid"

# ks_state dispatches to ks_state_<id> when it's defined.
use_kit "$K_PLAIN"
# shellcheck disable=SC2034,SC2317,SC2329  # the stub is called by ks_state, and sets what ks_state reads
got=$( ks_state_formatter() { KS_STATE=declined; KS_VALUE=stub; KS_SRC=core; KS_MSG=stub; KS_FIX=""; }
  state "$S" formatter; printf '%s %s' "$KS_STATE" "$KS_VALUE" )
eq "ks_state uses ks_state_<id> when it's defined" "$got" "declined stub"
use_kit "$K_WEB"

# ---- R10: nothing a hook runs reads the slots ----------------------------------------------------------------------
hits=$(grep -rl 'slots' "$CORE/hooks" "$CORE/lib/kit-common.sh" "$CORE/lib/kit-rules.sh" "$CORE/lib/hawthorne/policy.sh" 2>&1)
eq "R10: no hook, and none of kit-common.sh, kit-rules.sh and hawthorne/policy.sh, mentions slots" "$hits" ""
srcs=$(grep -nE '(^|[;&|({[:space:]])(\.|source)[[:space:]]+[^#]*slots' "$CORE/lib/adapter.sh" "$CORE/lib/common.sh" 2>&1)
eq "R10: lib/adapter.sh and lib/common.sh never source anything under lib/slots" "$srcs" ""

finish
