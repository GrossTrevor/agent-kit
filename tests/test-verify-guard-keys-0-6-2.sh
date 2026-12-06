#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' literal text: nothing in them may expand here
# core-0-6-2 T9/T10 (R17, design §4 G-6): guard keys never reach a verify step, so a step's hooks answer as a direct run
# does. CHANGELOG 0.4.0's "Guard keys" known limit, closed:
#   - a repo-config VENDORED_PATHS and IDENTIFIER_PATTERNS are absent from a step's environment (EXTRA_FAST_CMD, a
#     module's plan step, a workspace plan-root step, E2E_CMD), while an allowed key (GK_SENTINEL) still reaches it;
#     the module's plan verb (driver side) still sees them, and a value agent-verify's own environment held still
#     reaches the step, as for the four guard keys;
#   - an EXTRA_FAST_CMD whose leading assignments set a guard key exits 2 naming the key, and so does one with the key's
#     NAME= anywhere (D-13 A, the user's edit); an ordinary one still runs (a non-guard assignment);
#   - a kit mode's script sees no guard key (the four, VENDORED_PATHS, IDENTIFIER_PATTERNS), and still gets the rest of
#     the repo config;
#   - for each change, the step's test guard used to answer "ask" (VENDORED_PATHS leaked: the edit is vendored) where a
#     direct run refuses (exit 2), and now refuses too.
# On scratch copies of both mocks (tests/mocks/web, tests/mocks/workspace) under $WORK, their stack and kit-mode lines
# replaced by a scratch stack module (stack-gk.sh) and a scratch kit mode (gkmode). The driver runs by path.
# A step (gk-step.sh) writes each key named in keys.txt as KEY=value or KEY=<unset>, then, given a payload, runs
# hooks/kit-guard-tests.sh on a scratch repo of its own (a.test.js committed: a built-in protected test) and writes
# guard=ask (the hook asked), or guard=<exit>.
# Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
GUARD4=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS)
NEW2=(VENDORED_PATHS IDENTIFIER_PATTERNS)
# cfg_get and av_load_config let an environment value win: keep the caller's out of every case.
unset "${GUARD4[@]}" "${NEW2[@]}" GK_SENTINEL GK_OK AV_GUARD_INHERITED SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX E2E_CMD E2E_FRAMEWORK E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE VALUE_EXCLUDE \
  CORE_HOME KIT_DIR ROOT LOGDIR MODE VERBOSE AV_KIT_MODE AV_MODE MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG \
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH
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
  if [[ ! -f "$f" ]]; then bad "$label: the step ran and wrote ${f##*/}"; return 0; fi
  got=$(<"$f")
  for l in "$@"; do
    if grep -qxF -- "$l" <<<"$got"; then ok; else out="${f##*/}:"$'\n'"$got"; bad "$label: ${f##*/} has $l"; fi
  done
}
absent() {  # absent <label> <file>: the step never ran
  if [[ -e "$2" ]]; then out="${2##*/}:"$'\n'"$(cat "$2")"; bad "$1"; else ok; fi
}
payload() {  # payload <file> <cwd>: an Edit payload for <file>, as Claude Code sends it
  jq -n --arg f "$1" --arg cwd "$2" '{session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
    hook_event_name: "PreToolUse", tool_name: "Edit",
    tool_input: {file_path: $f, old_string: "a", new_string: "b", replace_all: false}}'
}
hook_direct() {  # hook_direct <payload file> [<VAR=value>...]: the test guard run directly; hrc is ask or the exit
  local p=$1 o; shift
  o=$(env KIT_ADAPTER="$KIT_ADAPTER" "$@" "$HOOK" < "$p" 2>/dev/null); hrc=$?
  if (( hrc == 0 )) && grep -qE '"permissionDecision": *"ask"' <<<"$o"; then hrc=ask; fi
  return 0
}
clean_out() { rm -f "$O"/*.txt; }

# mkkit <mock> <dir>: <dir>/kit is the mock's kit, its stack and kit-mode lines replaced by stack-gk.sh and gkmode.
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
      'if [[ -n "$payload" ]]; then' \
      '  ho=$("$hook" < "$payload" 2>/dev/null); hr=$?' \
      '  if (( hr == 0 )) && grep -qE "\"permissionDecision\": *\"ask\"" <<<"$ho"; then hr=ask; fi' \
      '  echo "guard=$hr" >> "$out"' \
      'fi' \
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
    printf 'exec %q %q %q\n' "$d/gk-step.sh" "$d/out/mode.txt" "$d/payload.json"
  } > "$d/kit/mode-gk.sh"
  chmod 755 "$d/gk-step.sh" "$d/kit/stack-gk.sh" "$d/kit/mode-gk.sh"
  printf '%s\n' "${GUARD4[@]}" "${NEW2[@]}" GK_SENTINEL GK_OK > "$d/keys.txt"
}

NEW_UNSET=(VENDORED_PATHS='<unset>' IDENTIFIER_PATTERNS='<unset>')
ALL_UNSET=(PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>' SPECS_DIR='<unset>' LOCAL_DB_HOSTS='<unset>' "${NEW_UNSET[@]}")
NEW_LOADED=(VENDORED_PATHS=a.test.js 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+')

# run_mock <web|workspace>: OUTER is where fast runs (the repo, or the workspace root), CFG its config file, E2E_DIR where
# e2e runs, INNER the guard's scratch checkout with a.test.js committed on HEAD (IREPO is its repo).
run_mock() {
  local m=$1 d="$WORK/$1"
  mkkit "$m" "$d" || { bad "$m: the scratch kit was built"; return 0; }
  export KIT_ADAPTER="$d/kit/adapter.conf"
  O="$d/out"
  local STEP="$d/gk-step.sh" P="$d/payload.json" OUTER CFG E2E_DIR INNER IREPO
  if [[ "$m" == web ]]; then
    OUTER="$d/repo"; CFG="$OUTER/.kit/mock.conf"; E2E_DIR=$OUTER
    new_git "$OUTER" trunk || return 2
    mkdir -p "$OUTER/.kit" || return 2
    INNER="$d/inner"; IREPO=$INNER
    new_git "$INNER" work || return 2
    mkdir -p "$INNER/.kit" || return 2
    printf '# synthetic\n' > "$INNER/.kit/mock.conf"
  else
    OUTER="$d/ws"; CFG="$OUTER/.wskit/kit.conf"; E2E_DIR="$OUTER/src/one"
    mkdir -p "$OUTER/.wskit" || return 2
    new_git "$OUTER/src/one" trunk || return 2
    INNER="$d/inner"; IREPO="$INNER/src/a"
    mkdir -p "$INNER/.wskit" || return 2
    printf '# synthetic\n' > "$INNER/.wskit/kit.conf"
    new_git "$IREPO" work || return 2
  fi
  printf 'a c synthetic built-in protected test\n' > "$IREPO/a.test.js"
  git -C "$IREPO" add -A || return 2
  git -C "$IREPO" commit -qm "the built-in protected test" || return 2
  payload "$IREPO/a.test.js" "$IREPO" > "$P" || return 2
  cfg() {  # cfg [<EXTRA_FAST_CMD>] [<line>...]: the outer config, the two new keys and the four, the sentinel, the commands
    local extra=${1:-"$STEP $O/extra.txt $P"}; shift || true
    printf '%s\n' 'VENDORED_PATHS=a.test.js' 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+' 'PROTECTED_TESTS=checks/*' \
      'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'LOCAL_DB_HOSTS=db.invalid' 'GK_SENTINEL=kept' \
      "EXTRA_FAST_CMD=$extra" "E2E_CMD=$STEP $O/e2e.txt" "$@" > "$CFG"
  }
  cfg

  # ---- Controls: what a direct run of the test guard answers ----
  hook_direct "$P"
  eq "$m control: run directly, the hook refuses the scratch repo's built-in protected test" "$hrc" 2
  hook_direct "$P" VENDORED_PATHS=a.test.js
  eq "$m control: with VENDORED_PATHS=a.test.js exported, the same hook asks (the leak G-6 closes)" "$hrc" ask
  hook_direct "$P" PROTECTED_TESTS='checks/*'
  eq "$m control: with PROTECTED_TESTS=checks/* exported, the same hook allows it" "$hrc" 0

  # ---- R17: a repo-config VENDORED_PATHS and IDENTIFIER_PATTERNS don't reach a step; an allowed key does ----
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R17: fast with VENDORED_PATHS and IDENTIFIER_PATTERNS in the repo config exits 0" 0
  has "$m R17: and passes" 'VERIFY fast: PASS'
  envfile "$m R17: EXTRA_FAST_CMD's step" "$O/extra.txt" "${NEW_UNSET[@]}" GK_SENTINEL=kept
  envfile "$m R17 (was ask): inside EXTRA_FAST_CMD's step the hook refuses, as a direct run does" "$O/extra.txt" guard=2
  envfile "$m R17: the module's plan step" "$O/plan-step.txt" "${NEW_UNSET[@]}" GK_SENTINEL=kept
  envfile "$m R17: the module's plan verb (driver side) still sees the config" "$O/plan-verb.txt" \
    "${NEW_LOADED[@]}" GK_SENTINEL=kept
  if [[ "$m" == workspace ]]; then
    envfile "$m R17: the module's plan-root step" "$O/root-step.txt" "${NEW_UNSET[@]}" GK_SENTINEL=kept
  fi

  clean_out
  at "$E2E_DIR" "$AV" e2e
  code "$m R17: e2e with E2E_CMD in the repo config exits 0" 0
  envfile "$m R17: E2E_CMD's step" "$O/e2e.txt" "${NEW_UNSET[@]}" GK_SENTINEL=kept

  # ---- R17: a value agent-verify's own environment held still reaches the step, and the hook answers as directly ----
  clean_out
  at "$OUTER" env VENDORED_PATHS=a.test.js 'IDENTIFIER_PATTERNS=gk-env-[0-9]+' "$AV" fast --all
  code "$m R17: fast with VENDORED_PATHS and IDENTIFIER_PATTERNS in the environment exits 0" 0
  envfile "$m R17: EXTRA_FAST_CMD's step gets the environment's values" "$O/extra.txt" \
    VENDORED_PATHS=a.test.js 'IDENTIFIER_PATTERNS=gk-env-[0-9]+' GK_SENTINEL=kept
  envfile "$m R17: and its hook asks, as a direct run with that environment does" "$O/extra.txt" guard=ask

  # ---- R17: an EXTRA_FAST_CMD that assigns a guard key exits 2 naming it ----
  cfg "PROTECTED_TESTS=x $STEP $O/extra.txt $P"
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R17 (was allow): EXTRA_FAST_CMD=PROTECTED_TESTS=x <step> exits 2" 2
  has "$m R17: and names the key" 'PROTECTED_TESTS'
  absent "$m R17: and its step never runs" "$O/extra.txt"

  cfg "VENDORED_PATHS=a.test.js $STEP $O/extra.txt $P"
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R17 (was ask): EXTRA_FAST_CMD=VENDORED_PATHS=a.test.js <step> exits 2" 2
  has "$m R17: and names the key" 'VENDORED_PATHS'
  absent "$m R17: and its step never runs, so its hook never asks" "$O/extra.txt"

  cfg "IDENTIFIER_PATTERNS=x $STEP $O/extra.txt $P"
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R17: EXTRA_FAST_CMD=IDENTIFIER_PATTERNS=x <step> exits 2" 2
  has "$m R17: and names the key" 'IDENTIFIER_PATTERNS'
  absent "$m R17: and its step never runs" "$O/extra.txt"

  cfg "GK_OK=1 BASE_BRANCH=x $STEP $O/extra.txt $P"
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R17: a guard key in the second leading assignment (GK_OK=1 BASE_BRANCH=x <step>) exits 2" 2
  has "$m R17: and names the key" 'BASE_BRANCH'
  absent "$m R17: and its step never runs" "$O/extra.txt"

  cfg "GK_OK=1 $STEP $O/extra.txt $P"
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R17: an ordinary EXTRA_FAST_CMD with a non-guard assignment (GK_OK=1 <step>) exits 0" 0
  has "$m R17: and passes" 'VERIFY fast: PASS'
  envfile "$m R17: its step runs with the assignment, and its hook refuses" "$O/extra.txt" GK_OK=1 guard=2

  cfg "$STEP $O/extra.txt $P PROTECTED_TESTS=x"
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R17 (D-13 A): a guard key's NAME= as an argument after the command exits 2" 2
  has "$m R17 (D-13 A): and names the key" 'PROTECTED_TESTS'
  absent "$m R17 (D-13 A): and its step never runs" "$O/extra.txt"

  # ---- R17: a kit mode's script sees no guard key, and still gets the rest of the config ----
  cfg
  clean_out
  at "$OUTER" env CLAUDECODE=1 "$AV" gkmode
  code "$m R17: the kit mode exits 0" 0
  envfile "$m R17: a kit mode's script gets no guard key" "$O/mode.txt" "${ALL_UNSET[@]}"
  envfile "$m R17: and still gets the rest of the repo config" "$O/mode.txt" GK_SENTINEL=kept
  envfile "$m R17 (was ask): the kit mode's hook refuses, as a direct run does" "$O/mode.txt" guard=2

  grep -v '^VENDORED_PATHS=' "$CFG" > "$CFG.new" && mv "$CFG.new" "$CFG"
  clean_out
  at "$OUTER" env CLAUDECODE=1 "$AV" gkmode
  code "$m R17: the kit mode with PROTECTED_TESTS only in the config exits 0" 0
  envfile "$m R17 (was allow): the kit mode's hook refuses, as a direct run does" "$O/mode.txt" \
    PROTECTED_TESTS='<unset>' guard=2
  cfg
  unset KIT_ADAPTER
}

run_mock web
run_mock workspace

finish
