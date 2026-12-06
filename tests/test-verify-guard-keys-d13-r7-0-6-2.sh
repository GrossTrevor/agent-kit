#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' literal text: nothing in them may expand here
# core-0-6-2 review round 7, findings 1 and 2 (D-13 A): EXTRA_FAST_CMD spellings that set a guard key for the step and
# that the first D-13 fix let through now exit 2 naming the key, and the step never runs: make's other command-line
# assignments (:=, ::=, ?=, !=), a ${KEY:=x} default then export, and a name followed by $'' or an ANSI-C escape for
# the `=` (PROTECTED_TESTS$''=x, $'PROTECTED_TESTS\075x'). Controls that still run: a guard key read in a default
# (--base=${BASE_BRANCH:-main}), compared (test "$BASE_BRANCH" = main), or inside a longer name (MY_BASE_BRANCH=x).
# Named limits, not tested here: a nameref, make's spaced NAME = x, a name built by an expansion or spelled with an
# ANSI-C escape inside it. On the fixture and helpers of tests/test-verify-guard-keys-d13-0-6-2.sh, both mocks. Needs
# no git history. Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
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


# run_mock <web|workspace>: OUTER is where fast runs (the repo, or the workspace root), CFG its config file, INNER
# the guard's scratch checkout with a.test.js committed on HEAD (IREPO is its repo).
run_mock() {
  local m=$1 d="$WORK/$1"
  mkkit "$m" "$d" || { bad "$m: the scratch kit was built"; return 0; }
  export KIT_ADAPTER="$d/kit/adapter.conf"
  O="$d/out"
  local STEP="$d/gk-step.sh" P="$d/payload.json" OUTER CFG INNER IREPO
  if [[ "$m" == web ]]; then
    OUTER="$d/repo"; CFG="$OUTER/.kit/mock.conf"
    new_git "$OUTER" trunk || return 2
    mkdir -p "$OUTER/.kit" || return 2
    INNER="$d/inner"; IREPO=$INNER
    new_git "$INNER" work || return 2
    mkdir -p "$INNER/.kit" || return 2
    printf '# synthetic\n' > "$INNER/.kit/mock.conf"
  else
    OUTER="$d/ws"; CFG="$OUTER/.wskit/kit.conf"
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

  # ---- r7: spellings that set a guard key for the step exit 2 naming it, and the step never runs ----
  local mk="make -s -f $d/Makefile t"
  refused() {  # refused <label> <key> <EXTRA_FAST_CMD>
    cfg "$3"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m r7 (was allow): $1 exits 2" 2
    has "$m r7: $1 names $2" "EXTRA_FAST_CMD sets $2"
    absent "$m r7: $1 never runs its step" "$O/extra.txt"
  }
  ran() {  # ran <label> <EXTRA_FAST_CMD>
    cfg "$2"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m r7: $1 exits 0" 0
    envfile "$m r7: $1 runs its step, with no guard key" "$O/extra.txt" PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>'
  }
  printf 't:\n\t@%s %s %s\n' "$STEP" "$O/extra.txt" "$P" > "$d/Makefile"
  refused "make t PROTECTED_TESTS:=x" PROTECTED_TESTS "$mk PROTECTED_TESTS:=x"
  refused "make t PROTECTED_TESTS::=x" PROTECTED_TESTS "$mk PROTECTED_TESTS::=x"
  refused "make t BASE_BRANCH?=x" BASE_BRANCH "$mk BASE_BRANCH?=x"
  refused "make t SPECS_DIR!=echo x" SPECS_DIR "$mk 'SPECS_DIR!=echo x'"
  refused ': \${PROTECTED_TESTS:=x}; export PROTECTED_TESTS; <step>' PROTECTED_TESTS \
    ": \"\${PROTECTED_TESTS:=x}\"; export PROTECTED_TESTS; $STEP $O/extra.txt $P"
  refused "env PROTECTED_TESTS\$''=x <step>" PROTECTED_TESTS "env PROTECTED_TESTS\$''=x $STEP $O/extra.txt $P"
  refused "env \$'PROTECTED_TESTS\\075x' <step>" PROTECTED_TESTS "env \$'PROTECTED_TESTS\\075x' $STEP $O/extra.txt $P"
  refused "env \$'LOCAL_DB_HOSTS\\x3dx' <step>" LOCAL_DB_HOSTS "env \$'LOCAL_DB_HOSTS\\x3dx' $STEP $O/extra.txt $P"

  # ---- Controls: a guard key read, compared or inside a longer name still runs ----
  ran "a default that reads BASE_BRANCH (--base=\${BASE_BRANCH:-main})" \
    "$STEP $O/extra.txt $P --base=\${BASE_BRANCH:-main}"
  ran 'a comparison (test "$BASE_BRANCH" = main || <step>)' "test \"\$BASE_BRANCH\" = main || $STEP $O/extra.txt $P"
  ran "a longer name (MY_BASE_BRANCH=x <step>)" "MY_BASE_BRANCH=x $STEP $O/extra.txt $P"
  cfg
  unset KIT_ADAPTER
}

run_mock web
run_mock workspace

finish
