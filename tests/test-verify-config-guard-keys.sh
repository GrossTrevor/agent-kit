#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' literal text: nothing in them may expand here
# release-0-4-0 T1/T2 (R3-R7; D-1 A, campaign D-7 C): the four guard keys a kit hook reads through cfg_get
# (PROTECTED_TESTS, BASE_BRANCH, SPECS_DIR, LOCAL_DB_HOSTS) stop reaching the commands agent-verify starts through
# run_in, unless agent-verify's own environment held them when it started. The driver and module verbs (av_call) keep
# every key; a kit mode's script gets none of the four from repo config (G-6, R17, core-0-6-2 D-4 A). On scratch
# copies of both mocks (tests/mocks/web, tests/mocks/workspace) under $WORK, their VERIFY_STACKS, VERIFY_GRAPHS,
# FORMATTERS and VERIFY_KIT_MODES lines dropped and replaced by a scratch stack module (stack-gk.sh) and a scratch
# kit mode (gkmode). Every key is set in a repo config file (or the environment, where a case says so); the test
# never relies on tests/lib.sh unsetting PROTECTED_TESTS. The driver runs by path.
# A step (gk-step.sh) writes each key it was asked about as KEY=value, or KEY=<unset>, to a file, then, given a payload,
# runs hooks/kit-guard-tests.sh on a scratch repo of its own and writes guard=<exit>.
#   - the four don't reach EXTRA_FAST_CMD, a module's plan step, a workspace plan-root step or E2E_CMD (R4);
#   - a sentinel key (GK_SENTINEL) still does, and the module's plan verb sees all five (R5); a kit mode's script sees
#     the sentinel and none of the four (G-6, R17);
#   - a guard key set in agent-verify's environment reaches the step, and the hook decides as 0.3.2 did (R5, R6);
#   - D-7's repro: the step's guard check still refuses the scratch repo's built-in protected test (a.test.js) while
#     the outer config sets PROTECTED_TESTS=checks/*; run directly with that key exported, the hook allows it (R6);
#   - an AV_GUARD_INHERITED in the environment (design §1's private name) doesn't widen what reaches a step (R4);
#   - [PROPERTY] R5: seeded trials of random non-guard keys (some also in the environment) and a random subset of the
#     guard keys in the environment: a step sees each non-guard key as loaded, each guard key only from the
#     environment; the plan verb sees every key as loaded;
#   - agent-verify --help is unchanged, and a run with no keys in its repo config still passes.
#
# What T2 must provide, as this file pins it:
#   AV_GUARD_KEYS          an array, in lib/verify/config.sh or lib/verify/run.sh, holding exactly the four names.
#   av_guard_env_init      lib/verify/config.sh: once a run, before the config loads (one call line in
#                          bin/agent-verify), records which guard keys agent-verify's own environment held. Whatever it
#                          records with must not be taken from the environment (an inherited value is ignored).
#   av_guard_unexport      lib/verify/run.sh, inside run_in's subshell: stops exporting each guard key the environment
#                          didn't bring, so only the bash -c child loses it. Never initialised (a script that sources
#                          run.sh alone, as a kit mode's may): run_in passes everything, as in 0.3.2.
# Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
GUARD=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS)
# cfg_get and av_load_config let an environment value win: keep the caller's out of every case.
unset "${GUARD[@]}" GK_SENTINEL AV_GUARD_INHERITED SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS \
  TEST_EVIDENCE_REGEX E2E_CMD E2E_FRAMEWORK E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE VENDORED_PATHS \
  IDENTIFIER_PATTERNS CORE_HOME KIT_DIR ROOT LOGDIR MODE VERBOSE AV_KIT_MODE AV_MODE MOCK_CONFIG_TRUST \
  MOCK_TEST_GLOBS MOCK_CALL_LOG CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH
AV="$CORE/bin/agent-verify"
HOOK="$CORE/hooks/kit-guard-tests.sh"
command -v jq >/dev/null 2>&1 || { echo "Bail out! jq is needed to build the hook payloads"; exit 2; }
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Helpers ---------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
at() {  # at <dir> <cmd...>: the command in <dir>, stdin /dev/null; output in $out, exit in $rc
  local d=$1; shift
  raw=$(cd "$d" && "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
envfile() {  # envfile <label> <file> <KEY=value...>: the file a step wrote holds each line, exactly
  local label=$1 f=$2 got l; shift 2
  if [[ ! -f "$f" ]]; then out="$raw"; bad "$label: the step ran and wrote ${f##*/}"; return 0; fi
  got=$(<"$f")
  for l in "$@"; do
    if grep -qxF -- "$l" <<<"$got"; then ok; else out="${f##*/}:"$'\n'"$got"; bad "$label: ${f##*/} has $l"; fi
  done
}
payload() {  # payload <file> <cwd>: an Edit payload for <file>, as Claude Code sends it
  jq -n --arg f "$1" --arg cwd "$2" '{session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
    hook_event_name: "PreToolUse", tool_name: "Edit",
    tool_input: {file_path: $f, old_string: "a", new_string: "b", replace_all: false}}'
}
hook_direct() {  # hook_direct <payload file> [<VAR=value>...]: the test guard run directly, exit in $hrc
  local p=$1; shift
  env KIT_ADAPTER="$KIT_ADAPTER" "$@" "$HOOK" < "$p" > "$WORK/hook.out" 2>&1; hrc=$?
  return 0
}
clean_out() { rm -f "$O"/*.txt; }

# mkkit <mock> <dir>: <dir>/kit is the mock's kit, its stack and kit mode lines replaced by stack-gk.sh and gkmode;
# <dir>/gk-step.sh <out> [<payload>] is the step; every key named in <dir>/keys.txt is written to <out>.
mkkit() {
  local m=$1 d=$2
  mkdir -p "$d/out" || return 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_KIT_MODES)=' "$CORE/tests/mocks/$m/kit/adapter.conf" \
    > "$d/kit/adapter.conf" || return 2
  printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/stack-gk.sh' 'VERIFY_KIT_MODES=gkmode|@KIT@/kit/mode-gk.sh' >> "$d/kit/adapter.conf"
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    printf 'keys=%q hook=%q\n' "$d/keys.txt" "$HOOK"
    printf '%s\n' 'out=$1 payload=${2:-}' \
      'while IFS= read -r k; do [[ -z "$k" ]] || printf "%s=%s\n" "$k" "${!k-<unset>}"; done < "$keys" > "$out"' \
      'if [[ -n "$payload" ]]; then "$hook" < "$payload" > /dev/null 2>&1; echo "guard=$?" >> "$out"; fi' \
      'echo "gk-step: 3 passed"'
  } > "$d/gk-step.sh"
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf 'step=%q o=%q\n' "$d/gk-step.sh" "$d/out"
    printf '%s\n' 'case ${1:-} in' \
      '  detect) echo "gk"; exit 0 ;;' \
      '  plan) "$step" "$o/plan-verb.txt" > /dev/null; printf "step\textra\tgk plan step\t.\t%s %s\n" "$step" "$o/plan-step.txt"; exit 0 ;;' \
      '  plan-root) printf "step\textra\tgk root step\t.\t%s %s\n" "$step" "$o/root-step.txt"; exit 0 ;;' \
      '  *) exit 3 ;;' 'esac'
  } > "$d/kit/stack-gk.sh"
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf 'exec %q %q\n' "$d/gk-step.sh" "$d/out/mode.txt"
  } > "$d/kit/mode-gk.sh"
  chmod 755 "$d/gk-step.sh" "$d/kit/stack-gk.sh" "$d/kit/mode-gk.sh"
  printf '%s\n' "${GUARD[@]}" GK_SENTINEL > "$d/keys.txt"
}

UNSET=(PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>' SPECS_DIR='<unset>' LOCAL_DB_HOSTS='<unset>')
LOADED=(PROTECTED_TESTS='checks/*' BASE_BRANCH=trunk SPECS_DIR=elsewhere LOCAL_DB_HOSTS=db.invalid)

# ---- The pinned names --------------------------------------------------------------------------------------------------
names=$(bash -c 'MODE=fast LOGDIR=$1; . "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || exit 9
  declare -p AV_GUARD_KEYS 2>/dev/null | grep -q "^declare -a" || { echo "AV_GUARD_KEYS is not an array"; exit 0; }
  printf "%s\n" "${AV_GUARD_KEYS[@]}" | sort' _ "$WORK/tmp" "$CORE" 2>&1)
eq "R3: AV_GUARD_KEYS holds exactly the four guard keys" "$names" \
  "$(printf '%s\n' BASE_BRANCH LOCAL_DB_HOSTS PROTECTED_TESTS SPECS_DIR)"
for f in av_guard_env_init av_guard_unexport; do
  got=$(bash -c 'MODE=fast LOGDIR=$1; . "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || exit 9
    declare -F "$3" >/dev/null && echo defined' _ "$WORK/tmp" "$CORE" "$f" 2>&1)
  eq "R3: $f is defined once run.sh and config.sh are sourced" "$got" defined
done
# A script that sources run.sh alone and never loads config (a kit mode's) gets 0.3.2's run_in: everything passes.
got=$(bash -c 'MODE=fast LOGDIR=$1; . "$2/lib/verify/run.sh" || exit 9
  export PROTECTED_TESTS=from-caller GK_SENTINEL=kept
  run_in "$1" '\''printf "%s %s\n" "${PROTECTED_TESTS-<unset>}" "${GK_SENTINEL-<unset>}"'\''' _ "$WORK/tmp" "$CORE" 2>&1)
eq "R5: run_in from run.sh alone, never initialised, passes every key as in 0.3.2" "$got" "from-caller kept"

# ---- One mock ----------------------------------------------------------------------------------------------------------
# run_mock <web|workspace>: OUTER is where fast runs (the repo, or the workspace root), CFG its config file, E2E_DIR where
# e2e runs, BARE a root whose config sets no key, INNER the guard's scratch repo with a.test.js committed on HEAD.
run_mock() {
  local m=$1 d="$WORK/$1" k i t seed n v line s guard_want
  local -a envs keys want_step want_verb
  mkkit "$m" "$d" || { bad "$m: the scratch kit was built"; return 0; }
  export KIT_ADAPTER="$d/kit/adapter.conf"
  O="$d/out"
  local STEP="$d/gk-step.sh" P="$d/payload.json" OUTER CFG E2E_DIR BARE BCFG INNER IREPO
  if [[ "$m" == web ]]; then
    OUTER="$d/repo"; CFG="$OUTER/.kit/mock.conf"; E2E_DIR=$OUTER
    new_git "$OUTER" trunk || return 2
    mkdir -p "$OUTER/.kit" || return 2
    git -C "$OUTER" branch env-base || return 2
    BARE="$d/bare"; BCFG="$BARE/.kit/mock.conf"
    new_git "$BARE" trunk || return 2
    mkdir -p "$BARE/.kit" || return 2
    INNER="$d/inner"; IREPO=$INNER
    new_git "$INNER" work || return 2
    mkdir -p "$INNER/.kit" || return 2
    printf '# synthetic\n' > "$INNER/.kit/mock.conf"
  else
    OUTER="$d/ws"; CFG="$OUTER/.wskit/kit.conf"; E2E_DIR="$OUTER/src/one"
    mkdir -p "$OUTER/.wskit" || return 2
    new_git "$OUTER/src/one" trunk || return 2
    git -C "$OUTER/src/one" branch env-base || return 2
    BARE="$d/bare"; BCFG="$BARE/.wskit/kit.conf"
    mkdir -p "$BARE/.wskit" || return 2
    new_git "$BARE/src/one" trunk || return 2
    INNER="$d/inner"; IREPO="$INNER/src/a"
    mkdir -p "$INNER/.wskit" || return 2
    printf '# synthetic\n' > "$INNER/.wskit/kit.conf"
    new_git "$IREPO" work || return 2
  fi
  printf 'a c synthetic built-in protected test\n' > "$IREPO/a.test.js"
  git -C "$IREPO" add -A || return 2
  git -C "$IREPO" commit -qm "the built-in protected test" || return 2
  payload "$IREPO/a.test.js" "$IREPO" > "$P" || return 2
  printf '# synthetic: no key set here\n' > "$BCFG"
  base_cfg() {  # the outer config: the four guard keys, the sentinel and the two commands
    printf '%s\n' 'PROTECTED_TESTS=checks/*' 'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'LOCAL_DB_HOSTS=db.invalid' \
      'GK_SENTINEL=kept' "EXTRA_FAST_CMD=$STEP $O/extra.txt $P" "E2E_CMD=$STEP $O/e2e.txt"
  }
  base_cfg > "$CFG"
  if [[ "$m" == web ]]; then
    git -C "$OUTER" add -A || return 2
    git -C "$OUTER" commit -qm config || return 2
    git -C "$BARE" add -A || return 2
    git -C "$BARE" commit -qm config || return 2
  fi

  # D-7's repro, run directly: the leaked key is what flips the hook's answer (R6: the hook itself is unchanged).
  hook_direct "$P"
  eq "$m R6 control: the scratch repo's built-in protected test is refused by the hook run directly" "$hrc" 2
  hook_direct "$P" PROTECTED_TESTS='checks/*'
  eq "$m R6 control: with PROTECTED_TESTS=checks/* exported, the same hook allows it (D-7's leak)" "$hrc" 0

  # ---- R4, R5: every key in the repo config ----
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R4: fast with the four guard keys in the repo config exits 0" 0
  has "$m R4: and passes" 'VERIFY fast: PASS'
  envfile "$m R4: EXTRA_FAST_CMD's step" "$O/extra.txt" "${UNSET[@]}" GK_SENTINEL=kept
  envfile "$m D-7 repro: inside the step, the scratch repo's built-in protected test is still refused" \
    "$O/extra.txt" guard=2
  envfile "$m R4: the module's plan step" "$O/plan-step.txt" "${UNSET[@]}" GK_SENTINEL=kept
  envfile "$m R5: the module's plan verb still sees the config" "$O/plan-verb.txt" "${LOADED[@]}" GK_SENTINEL=kept
  if [[ "$m" == workspace ]]; then
    envfile "$m R4: the module's plan-root step" "$O/root-step.txt" "${UNSET[@]}" GK_SENTINEL=kept
  fi

  # ---- R5, R6: a guard key in agent-verify's own environment reaches the step, and the hook decides as in 0.3.2 ----
  clean_out
  at "$OUTER" env BASE_BRANCH=env-base PROTECTED_TESTS='env/*' "$AV" fast --all
  code "$m R5: fast with BASE_BRANCH and PROTECTED_TESTS in the environment exits 0" 0
  envfile "$m R5: EXTRA_FAST_CMD's step gets the environment's guard keys" "$O/extra.txt" \
    BASE_BRANCH=env-base 'PROTECTED_TESTS=env/*' SPECS_DIR='<unset>' LOCAL_DB_HOSTS='<unset>' GK_SENTINEL=kept
  envfile "$m R6: the hook in the step reads the inherited PROTECTED_TESTS, as in 0.3.2" "$O/extra.txt" guard=0
  envfile "$m R5: the plan step gets the environment's guard keys" "$O/plan-step.txt" \
    BASE_BRANCH=env-base 'PROTECTED_TESTS=env/*' SPECS_DIR='<unset>' LOCAL_DB_HOSTS='<unset>' GK_SENTINEL=kept
  envfile "$m R5: the plan verb sees the environment's values and the config's" "$O/plan-verb.txt" \
    BASE_BRANCH=env-base 'PROTECTED_TESTS=env/*' SPECS_DIR=elsewhere LOCAL_DB_HOSTS=db.invalid GK_SENTINEL=kept

  # ---- R4: an AV_GUARD_INHERITED in the environment isn't what agent-verify's environment held ----
  clean_out
  at "$OUTER" env AV_GUARD_INHERITED=" ${GUARD[*]} " "$AV" fast --all
  code "$m R4: fast with AV_GUARD_INHERITED in the environment exits 0" 0
  envfile "$m R4: an inherited AV_GUARD_INHERITED lets no guard key reach the step" "$O/extra.txt" "${UNSET[@]}" guard=2
  envfile "$m R4: nor the plan step" "$O/plan-step.txt" "${UNSET[@]}"

  # ---- R5, narrowed by G-6 (R17, core-0-6-2 D-4 A): a kit mode's script keeps the exported config, but no guard key
  # from repo config ----
  clean_out
  at "$OUTER" env CLAUDECODE=1 "$AV" gkmode
  code "$m R5: the kit mode exits 0" 0
  envfile "$m R17: a kit mode's script gets no guard key from repo config, and still the sentinel" "$O/mode.txt" \
    "${UNSET[@]}" GK_SENTINEL=kept

  # ---- R4: the e2e command ----
  clean_out
  at "$E2E_DIR" "$AV" e2e
  code "$m R4: e2e with E2E_CMD in the repo config exits 0" 0
  envfile "$m R4: E2E_CMD's step" "$O/e2e.txt" "${UNSET[@]}" GK_SENTINEL=kept

  # ---- No key in the repo config: as in 0.3.2 ----
  clean_out
  at "$BARE" env EXTRA_FAST_CMD="$STEP $O/extra.txt" SPECS_DIR=env-specs "$AV" fast
  code "$m: fast with no key in the repo config exits 0" 0
  has "$m: and passes" 'VERIFY fast: PASS'
  envfile "$m R5: with no repo config, the step gets the environment's keys only" "$O/extra.txt" \
    PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>' SPECS_DIR=env-specs LOCAL_DB_HOSTS='<unset>' GK_SENTINEL='<unset>'

  # ---- [PROPERTY] R5: random keys, a random subset of the guard keys in the environment ----
  for t in 1 2 3; do
    seed=$(( ${#m} * 7919 + t * 104729 )); RANDOM=$seed
    envs=(); keys=("${GUARD[@]}" GK_SENTINEL); want_step=(GK_SENTINEL=kept); want_verb=(GK_SENTINEL=kept)
    base_cfg > "$CFG"
    guard_want=2
    for k in "${GUARD[@]}"; do
      line=$(grep -E "^$k=" "$CFG"); line=${line#*=}
      if (( RANDOM % 2 )); then
        v="env$RANDOM"; [[ "$k" != PROTECTED_TESTS ]] || { v="envglob$RANDOM/*"; guard_want=0; }
        envs+=("$k=$v"); want_step+=("$k=$v"); want_verb+=("$k=$v")
      else
        want_step+=("$k=<unset>"); want_verb+=("$k=$line")
      fi
    done
    n=$(( 3 + RANDOM % 4 ))
    for (( i = 1; i <= n; i++ )); do
      k="GKP_T${t}_K$i"; v="cfg$RANDOM"
      printf '%s=%s\n' "$k" "$v" >> "$CFG"
      keys+=("$k")
      if (( RANDOM % 3 == 0 )); then s="env$RANDOM"; envs+=("$k=$s"); v=$s; fi
      want_step+=("$k=$v"); want_verb+=("$k=$v")
    done
    want_step+=("guard=$guard_want")
    printf '%s\n' "${keys[@]}" > "$d/keys.txt"
    clean_out
    at "$OUTER" env "${envs[@]+"${envs[@]}"}" "$AV" fast --all
    code "$m [PROPERTY] R5 seed $seed: fast exits 0" 0
    envfile "$m [PROPERTY] R5 seed $seed (env: ${envs[*]-none}): EXTRA_FAST_CMD's step" "$O/extra.txt" "${want_step[@]}"
    unset 'want_step[${#want_step[@]}-1]'
    envfile "$m [PROPERTY] R5 seed $seed (env: ${envs[*]-none}): the plan step" "$O/plan-step.txt" "${want_step[@]}"
    envfile "$m [PROPERTY] R5 seed $seed (env: ${envs[*]-none}): the plan verb" "$O/plan-verb.txt" "${want_verb[@]}"
  done
  base_cfg > "$CFG"
  printf '%s\n' "${GUARD[@]}" GK_SENTINEL > "$d/keys.txt"
  unset KIT_ADAPTER
}

run_mock web
run_mock workspace

# ---- --help is unchanged ----------------------------------------------------------------------------------------------
export KIT_ADAPTER="$WORK/web/kit/adapter.conf"
mkdir -p "$WORK/nowhere" || exit 2
at "$WORK/nowhere" "$AV" --help
code "agent-verify --help exits 0" 0
eq "agent-verify --help is exactly the header (sed -n 3,20p)" "$raw" "$(sed -n 3,20p "$AV")"
unset KIT_ADAPTER

finish
