#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-config-trust T6 (R4, R6, R8, R10, R27, R28): the policy files, the three kit hooks and kit-info health ask the
# kit's kit_config_file which copy to read. Both mocks: a copy of the workspace mock's kit/ (VERIFY_STAMP set, so the
# Stop gate is on, and REPO_CONFIG=.wskit/local.conf added, so both mocks have two config files), and a scratch copy
# of the web mock's kit/ with the two functions appended (declare -f from a child bash that sources the workspace
# mock's adapter.sh). The web mock as it is, with no kit_config_file, is the "function undefined" case. The mock
# protocol is tests/test-kit-info-config-trust.sh's: MOCK_CONFIG_TRUST names a file of tab-separated
# "<role> <path> <exit> <print>" lines (kill: SIGKILL), MOCK_CALL_LOG gets "kit_config_file <path> <role>" a call.
#
# The interface later code calls (design §1, "Policy files", "Entry points prime", "kit-info"):
# - kit__policy_files <dir> <name>: for each policy file it finds, kc_trust <file> deny (deny-commands) or allow
#   (allow-commands), and KIT_POLICY_FILES gets the KC_READ paths: for deny the live file, then on exit 0 the
#   printed copy (R8: the lines in force are the union); for allow the copy on exit 0, nothing on 1 and 2, the file on
#   3. A refusal (a crash, an exit but 0-3, exit 0 without a readable absolute path) adds an entry naming the file to
#   KR_BAD, so kr_compile's KR_BAD makes the shell guard refuse every command. kit_policy_files prints KIT_POLICY_FILES.
# - kit_protected_test <root> <rel> [<cfgroot>] returns 0 (protected) when cfg_get refuses. kit_vendored <root> <rel>
#   [<cfgroot>] returns 2 (neither vendored nor not) when cfg_get refuses, and the test guard refuses on 2.
# - hooks/kit-guard-tests.sh and hooks/kit-require-verify.sh prime (kc_trust_prime on KS_CFG, and KS_ROOT when it
#   differs) right after kit_scope; hooks/kit-guard-bash.sh primes when cwd is in a kit. A refusal goes to kh_refuse:
#   exit 2, the message ending in kit-info health. In a repo the kit isn't on, the bash guard's LOCAL_DB_HOSTS read
#   (cfg_get in is_local) refuses the same way when cfg_get returns 2. One hook process asks each (path, role) once.
# - kit-info health: health_config_trust, when ka_has kit_config_file, prints one line for each config file
#   (kc__config_paths of the current root) and each policy file (deny-commands, allow-commands for $PWD). The line
#   names the file by its absolute path: PASS on exits 0 and 3, WARN on 1 and 2 holding the line the function printed,
#   FAIL otherwise. With the function undefined, no line names those files.
# Fixture commands are harmless synthetic ones (echo t6-..., psql to made-up .test hosts); nothing here runs them.
# Synthetic data only. Needs no git history of this repo. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths, and the mock matches paths exactly
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
export CORE_LIB="$CORE/lib"
GT="$CORE/hooks/kit-guard-tests.sh" GB="$CORE/hooks/kit-guard-bash.sh" GS="$CORE/hooks/kit-require-verify.sh"
KI="$CORE/bin/kit-info"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG AGENT_SKIP_VERIFY_GATE VERIFY_STAMP AGENT_IMPLEMENTER \
  PROTECTED_TESTS VENDORED_PATHS LOCAL_DB_HOSTS DATABASE_URL DIRECT_URL POSTGRES_URL
TRUST="$WORK/trust" CALLS="$WORK/calls.log"
cd "$WORK" || exit 2

# ---- The kits ------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock> [<line>...]: $WORK/kits/<name>/kit, a copy of the mock's kit/ with lines appended
  local d="$WORK/kits/$1/kit" src="$CORE/tests/mocks/$2/kit" l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$src/." "$d/" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
WSF=$(mkkit wsf workspace 'VERIFY_STAMP=.agent/ws-stamp' 'REPO_CONFIG=.wskit/local.conf') || exit 2
WEBF=$(mkkit webf web) || exit 2
WEB="$CORE/tests/mocks/web/kit/adapter.conf"   # the web mock as it is: kit_config_file undefined
fns=$(bash -c 'source "$1" >/dev/null 2>&1; declare -f kit_config_file kit_test_globs' _ "$CORE/tests/mocks/workspace/kit/adapter.sh" 2>&1); frc=$?
out=$fns; rc=$frc; code "declare -f takes both functions from the workspace mock" 0
printf '\n%s\n' "$fns" >> "${WEBF%/*}/adapter.sh"

# ---- The approved copies, and the roots ----------------------------------------------------------------------------
# The live later config file narrows PROTECTED_TESTS and names no vendored path; its approved copy protects checks/*
# and vendors third_party. Each policy file has one line; its copy another.
mkdir -p "$WORK/approved" || exit 2
COPY="$WORK/approved/local.conf" DCOPY="$WORK/approved/deny-commands" ACOPY="$WORK/approved/allow-commands"
printf '%s\n' 'PROTECTED_TESTS=checks/*' 'VENDORED_PATHS=third_party' > "$COPY"
printf '%s\n' '^echo t6-copy-word' > "$DCOPY"
printf '%s\n' '^psql postgres://far\.example\.test/t6-copy' > "$ACOPY"
policies() {  # policies <dir>: the live deny-commands and allow-commands in <dir>
  printf '%s\n' '# synthetic' '^echo t6-live-word' > "$1/deny-commands"
  printf '%s\n' '^psql postgres://far\.example\.test/t6-live' > "$1/allow-commands"
}
files() {  # files <repo>: a test and a source file, committed
  mkdir -p "$1/checks" "$1/src"; printf 'x\n' > "$1/checks/a.sh"; printf 'x\n' > "$1/src/app.sh"
  git -C "$1" add checks/a.sh src/app.sh; git -C "$1" commit -qm t6
}

R="$WORK/web"; new_git "$R" main; mkdir -p "$R/.kit" "$R/.agent"
printf '# t6 web\n' > "$R/.kit/mock.conf"; git -C "$R" add .kit/mock.conf; files "$R"
printf '%s\n' 'PROTECTED_TESTS=other/*' > "$R/.agent/mock.local.conf"
policies "$R/.agent"

W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/.agent"; new_git "$W/src/a" main; files "$W/src/a"
printf '# t6 ws\n' > "$W/.wskit/kit.conf"
printf '%s\n' 'PROTECTED_TESTS=other/*' > "$W/.wskit/local.conf"
policies "$W/.agent"

# Repos the kit isn't on, each with a config file that names a local database host.
PW="$WORK/plain-web"; new_git "$PW" main; mkdir -p "$PW/.agent"
printf '%s\n' 'LOCAL_DB_HOSTS=dbhost.test' > "$PW/.agent/mock.local.conf"
PS="$WORK/plain-ws"; new_git "$PS" main; mkdir -p "$PS/.wskit"
printf '%s\n' 'LOCAL_DB_HOSTS=dbhost.test' > "$PS/.wskit/local.conf"

# ---- Helpers -------------------------------------------------------------------------------------------------------
answer() {  # answer [<role> <path> <exit> <print>]...: MOCK_CONFIG_TRUST, one line per four arguments
  : > "$TRUST"
  while (( $# >= 4 )); do printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$TRUST"; shift 4; done
}
export MOCK_CONFIG_TRUST="$TRUST"; answer config /nowhere 3 -
hrc=0 sout=""
hook() {  # hook <script> <adapter> <dir> <payload>: stderr in $out, stdout in $sout, the exit in $hrc
  ( cd "$3" && printf '%s' "$4" | KIT_ADAPTER="$2" "$1" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n%s\n' "${1##*/}" "$4" "$hrc" "$sout" "$out"; fi
  return 0
}
edit() { jq -n --arg f "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $cwd, tool_input: {file_path: $f, old_string: "x", new_string: "y"}}'; }
bashp() { jq -n --arg c "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Bash", cwd: $cwd, tool_input: {command: $c}}'; }
stopp() { jq -n --arg cwd "$1" '{hook_event_name: "Stop", stop_hook_active: false, background_tasks: [], cwd: $cwd, session_id: "t6"}'; }
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
refused() { hcode "$1: exit 2" 2; has "$1: the message names kit-info health" 'kit-info health'; }
src() {  # src <adapter> <dir> <body> [args...]: <body> in one child bash in <dir>, with the hooks' libraries sourced
  local a=$1 d=$2 body=$3; shift 3
  out=$(cd "$d" && KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
    . "$CORE_LIB/kit-common.sh" || exit 99; . "$CORE_LIB/kit-rules.sh" || exit 99
    '"$body" _ "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s) %s\nexit %s\n%s\n' "$d" "$body" "$rc" "$out"; fi
  return 0
}
calls_once() {  # calls_once <label> <wanted call>...: no kit_config_file call in the log is made twice, and each wanted one is there
  local all dup l
  all=$(grep '^kit_config_file ' "$CALLS" 2>/dev/null)
  dup=$(sort <<<"$all" | uniq -d)
  if [[ -z "$dup" ]]; then ok; else out=$all; bad "$1: a (path, role) is asked more than once in one hook process"; fi
  for l in "${@:2}"; do
    if grep -qxF -- "$l" <<<"$all"; then ok; else out=$all; bad "$1: it asks: $l"; fi
  done
}
health() {  # health <adapter> <dir>: kit-info health --no-verify in <dir>, its output in $out
  out=$(cd "$2" && KIT_ADAPTER="$1" "$KI" health --no-verify 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ (%s) kit-info health\nexit %s\n%s\n' "$2" "$rc" "$out"; fi
  return 0
}
hlevel() {  # hlevel <label> <PASS|WARN|FAIL> <file> [<text>]: a line of that level names <file> (and holds <text>), and none of another level names it
  local lv=$2 f=$3 t=${4:-} l mine="" other="" all=$out
  while IFS= read -r l; do
    [[ "$l" =~ ^(PASS|WARN|FAIL)[[:space:]] && "$l" == *"$f"* ]] || continue
    if [[ "$l" == "$lv "* ]]; then mine+="$l"$'\n'; else other+="$l"$'\n'; fi
  done <<<"$all"
  if [[ -n "$mine" ]]; then ok; else bad "$1: a $lv line names $f"; fi
  if [[ -z "$t" || "$mine" == *"$t"* ]]; then ok; else out=$mine; bad "$1: the $lv line holds the kit's line: $t"; fi
  if [[ -z "$other" ]]; then ok; else out=$other; bad "$1: no line of another level names $f"; fi
  out=$all
}
hnone() {  # hnone <label> <file>: no PASS, WARN or FAIL line names <file>
  local l found="" all=$out
  while IFS= read -r l; do
    [[ "$l" =~ ^(PASS|WARN|FAIL)[[:space:]] && "$l" == *"$2"* ]] && found+="$l"$'\n'
  done <<<"$all"
  if [[ -z "$found" ]]; then ok; else out=$found; bad "$1: no health line names $2"; fi
  out=$all
}

# ---- R8, as a property: the deny lines in force are the live file's plus, on exit 0, the copy's; allow is replaced --
# prop_r8 <dir> <live deny> <live allow> <deny copy> <allow copy> <trust file> <seed> <n>: n random pairs of files and
# answers, each run through kr_compile in a subshell (its own cache). Prints "n=<n> bad=<count>", the exits seen, and
# the first mismatch.
set_of() { local p=$1 e; shift; for e in "$@"; do printf '%s %s\n' "$p" "$e"; done | sort -u; }
prop_r8() {
  local dir=$1 ld=$2 la=$3 dc=$4 ac=$5 tf=$6 n=$8 i e xd xa got gd ga gb wd wa nbad=0 first="" seen=""
  local -a pool=() L C LA CA ex=(0 1 2 3 5 kill missing)
  RANDOM=$7
  for i in 0 1 2 3 4 5 6 7; do pool+=("^echo t6-prop-$i\$"); done
  tline() {  # tline <role> <path> <exit> <copy>
    case $3 in
      missing) printf '%s\t%s\t0\t%s\n' "$1" "$2" "$dir/no-such-copy" ;;
      0) printf '%s\t%s\t0\t%s\n' "$1" "$2" "$4" ;;
      1|2) printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "t6: $1 file waits for approval" ;;
      *) printf '%s\t%s\t%s\t-\n' "$1" "$2" "$3" ;;
    esac
  }
  for (( i = 0; i < n; i++ )); do
    L=(); C=(); LA=(); CA=()
    for e in "${pool[@]}"; do
      (( RANDOM % 2 )) && L+=("$e"); (( RANDOM % 2 )) && C+=("$e")
      (( RANDOM % 2 )) && LA+=("$e"); (( RANDOM % 2 )) && CA+=("$e")
    done
    printf '%s\n' '# live deny' ${L[@]+"${L[@]}"} > "$ld"; printf '%s\n' '# copy' ${C[@]+"${C[@]}"} > "$dc"
    printf '%s\n' '# live allow' ${LA[@]+"${LA[@]}"} > "$la"; printf '%s\n' '# copy' ${CA[@]+"${CA[@]}"} > "$ac"
    xd=${ex[RANDOM % 7]}; xa=${ex[RANDOM % 7]}; seen+=" d$xd a$xa"
    { tline deny "$ld" "$xd" "$dc"; tline allow "$la" "$xa" "$ac"; } > "$tf"
    got=$( kr_compile "$dir"
      for e in ${KR_DENY[@]+"${KR_DENY[@]}"}; do printf 'D %s\n' "${e#*$'\t'}"; done
      for e in ${KR_ALLOW[@]+"${KR_ALLOW[@]}"}; do printf 'A %s\n' "${e#*$'\t'}"; done
      for e in ${KR_BAD[@]+"${KR_BAD[@]}"}; do printf 'B %s\n' "$e"; done )
    gd=""; ga=""; gb=""
    while IFS= read -r e; do
      case $e in "D "*) gd+="$e"$'\n' ;; "A "*) ga+="$e"$'\n' ;; "B "*) gb+="$e"$'\n' ;; esac
    done <<<"$got"
    gd=$(sort -u <<<"${gd%$'\n'}"); ga=$(sort -u <<<"${ga%$'\n'}")
    case $xd in
      0) wd=$(set_of D ${L[@]+"${L[@]}"} ${C[@]+"${C[@]}"}) ;;
      1|2|3) wd=$(set_of D ${L[@]+"${L[@]}"}) ;;
      *) wd=refused ;;
    esac
    case $xa in
      0) wa=$(set_of A ${CA[@]+"${CA[@]}"}) ;;
      1|2) wa="" ;;
      3) wa=$(set_of A ${LA[@]+"${LA[@]}"}) ;;
      *) wa=refused ;;
    esac
    e=""
    if [[ "$wd" == refused ]]; then [[ "$gb" == *"$ld"* ]] || e+="deny exit $xd: no KR_BAD entry names $ld; "
    else
      [[ "$gb" != *"$ld"* ]] || e+="deny exit $xd: KR_BAD names $ld; "
      [[ "$gd" == "$wd" ]] || e+="deny exit $xd: lines [${gd//$'\n'/,}], wanted [${wd//$'\n'/,}]; "
    fi
    if [[ "$wa" == refused ]]; then [[ "$gb" == *"$la"* ]] || e+="allow exit $xa: no KR_BAD entry names $la; "
    else
      [[ "$gb" != *"$la"* ]] || e+="allow exit $xa: KR_BAD names $la; "
      [[ "$ga" == "$wa" ]] || e+="allow exit $xa: lines [${ga//$'\n'/,}], wanted [${wa//$'\n'/,}]; "
    fi
    if [[ -n "$e" ]]; then nbad=$((nbad + 1)); [[ -n "$first" ]] || first="iteration $i: $e"; fi
  done
  printf 'n=%s bad=%s\nseen=%s\n%s\n' "$n" "$nbad" "$seen" "$first"
}

# ---- The cases, for one mock ---------------------------------------------------------------------------------------
cases() {  # cases <label> <adapter> <kit root> <repo> <first config> <later config> <policy dir> <plain repo> <its config>
  local m=$1 a=$2 root=$3 repo=$4 f1=$5 f2=$6 pd=$7 plain=$8 pc=$9 x p
  local ld="$7/deny-commands" la="$7/allow-commands"

  # The test guard reads the approved copy's PROTECTED_TESTS, and its vendored-path ask the copy's VENDORED_PATHS.
  answer config "$f2" 3 -
  hook "$GT" "$a" "$repo" "$(edit "$repo/checks/a.sh" "$repo")"
  hcode "$m exit 3: the live PROTECTED_TESTS (other/*) doesn't cover checks/a.sh" 0
  hook "$GT" "$a" "$repo" "$(edit "$repo/third_party/lib.c" "$repo")"
  hcode "$m exit 3: third_party isn't vendored in the live file" 0; out=$sout; hasnt "$m exit 3: no ask" 'permissionDecision'
  answer config "$f2" 0 "$COPY"
  hook "$GT" "$a" "$repo" "$(edit "$repo/checks/a.sh" "$repo")"
  hcode "$m exit 0: the approved PROTECTED_TESTS (checks/*) protects checks/a.sh" 2; has "$m exit 0: as an existing test" 'is an existing test'
  hook "$GT" "$a" "$repo" "$(edit "$repo/third_party/lib.c" "$repo")"
  hcode "$m exit 0: a vendored path asks, it doesn't block" 0
  out=$sout; has "$m exit 0: the approved VENDORED_PATHS makes third_party/lib.c an ask" '"permissionDecision": *"ask"'

  # R9 in a hook: one process asks each (path, role) once, however many reads it makes.
  answer config "$f2" 0 "$COPY" deny "$ld" 0 "$DCOPY" allow "$la" 0 "$ACOPY"
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" hook "$GT" "$a" "$repo" "$(edit "$repo/checks/a.sh" "$repo")"
  hcode "$m R9: the test guard runs" 2
  calls_once "$m R9: the test guard" "kit_config_file $f1 config" "kit_config_file $f2 config"
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" hook "$GB" "$a" "$repo" "$(bashp 'echo t6-harmless' "$repo")"
  hcode "$m R9: the bash guard runs" 0
  calls_once "$m R9: the bash guard" "kit_config_file $f1 config" "kit_config_file $f2 config" \
    "kit_config_file $ld deny" "kit_config_file $la allow"
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" hook "$GS" "$a" "$repo" "$(stopp "$repo")"
  hcode "$m R9: the Stop gate runs, and passes on a clean tree" 0
  calls_once "$m R9: the Stop gate" "kit_config_file $f1 config" "kit_config_file $f2 config"
  rm -f "$CALLS"

  # R8 in the bash guard: a live deny line refuses at once whatever the answer; a copy-only line only on exit 0.
  for x in 0 1 2 3; do
    if [[ $x == 0 ]]; then answer deny "$ld" 0 "$DCOPY"; else answer deny "$ld" "$x" "t6 deny not approved"; fi
    hook "$GB" "$a" "$repo" "$(bashp 'echo t6-live-word' "$repo")"
    hcode "$m R8 deny exit $x: a line only in the live file refuses" 2; has "$m R8 deny exit $x: as the deny list" 'deny list'
    hook "$GB" "$a" "$repo" "$(bashp 'echo t6-copy-word' "$repo")"
    if [[ $x == 0 ]]; then hcode "$m R8 deny exit 0: a line only in the approved copy refuses too" 2
    else hcode "$m R8 deny exit $x: a line only in the copy doesn't apply" 0; fi
  done
  answer deny "$ld" 0 "$DCOPY"
  hook "$GB" "$a" "$repo" "$(bashp 'echo t6-other-word' "$repo")"
  hcode "$m R8 deny exit 0: a command neither file names passes" 0

  # The allow file's approved copy replaces the live one: exit 0 the copy, 1 and 2 nothing, 3 the live file.
  for x in 0 1 2 3; do
    if [[ $x == 0 ]]; then answer allow "$la" 0 "$ACOPY"; else answer allow "$la" "$x" "t6 allow not approved"; fi
    hook "$GB" "$a" "$repo" "$(bashp 'psql postgres://far.example.test/t6-live' "$repo")"
    if [[ $x == 3 ]]; then hcode "$m allow exit 3: the live allow line exempts its command" 0
    else hcode "$m allow exit $x: the live allow line no longer applies" 2; fi
    hook "$GB" "$a" "$repo" "$(bashp 'psql postgres://far.example.test/t6-copy' "$repo")"
    if [[ $x == 0 ]]; then hcode "$m allow exit 0: the copy's allow line exempts its command" 0
    else hcode "$m allow exit $x: the copy's line doesn't apply" 2; fi
  done

  # kit_policy_files: the KC_READ paths, the live deny file first.
  answer deny "$ld" 0 "$DCOPY" allow "$la" 0 "$ACOPY"
  src "$a" "$repo" 'kit_policy_files "$1" deny-commands; echo ---; kit_policy_files "$1" allow-commands' "$repo"
  eq "$m exit 0: kit_policy_files gives the live deny file then its copy, and the allow copy alone" "$out" "$ld"$'\n'"$DCOPY"$'\n'---$'\n'"$ACOPY"
  answer deny "$ld" 1 - allow "$la" 1 -
  src "$a" "$repo" 'kit_policy_files "$1" deny-commands; echo ---; kit_policy_files "$1" allow-commands' "$repo"
  eq "$m exit 1: the live deny file alone, and no allow file" "$out" "$ld"$'\n'---

  # R8 as a property, through the sourced kr_compile.
  src "$a" "$repo" "$(declare -f set_of prop_r8)"'
    prop_r8 "$@"' "$repo" "$ld" "$la" "$DCOPY.p" "$ACOPY.p" "$TRUST" 6006 80
  code "$m R8 property: runs" 0
  has "$m R8 property: 80 runs, every one with the lines R8 says (union for deny, copy for allow)" '^n=80 bad=0$'
  for p in d0 d1 d2 d3 dkill a0 a1 a2 a3 a5; do has "$m R8 property: covers $p" "^seen=.* $p( |$)"; done
  policies "$pd"   # put the fixed policy files back

  # Refusals: a crash, exit 5 and exit 0 with no readable copy refuse; each hook names kit-info health (R6).
  answer config "$f2" 3 -
  hook "$GT" "$a" "$repo" "$(edit "$repo/src/app.sh" "$repo")"; hcode "$m exit 3: editing a source file passes" 0
  hook "$GB" "$a" "$repo" "$(bashp 'echo t6-harmless' "$repo")"; hcode "$m exit 3: a harmless command passes" 0
  hook "$GS" "$a" "$repo" "$(stopp "$repo")"; hcode "$m exit 3: Stop on a clean tree passes" 0
  for x in kill 5 missing; do
    case $x in missing) answer config "$f2" 0 "$WORK/approved/none.conf" ;; *) answer config "$f2" "$x" - ;; esac
    hook "$GT" "$a" "$repo" "$(edit "$repo/src/app.sh" "$repo")"; refused "$m config $x: the test guard refuses the edit"
    hook "$GB" "$a" "$repo" "$(bashp 'echo t6-harmless' "$repo")"; refused "$m config $x: the bash guard refuses a harmless command"
    hook "$GB" "$a" "$repo" "$(bashp 'true' "$repo")"; refused "$m config $x: and every other one"
    hook "$GS" "$a" "$repo" "$(stopp "$repo")"; refused "$m config $x: the Stop gate blocks"
  done
  answer config "$f2" kill -
  src "$a" "$repo" 'kit_protected_test "$1" src/app.sh "$2"; echo "pt=$?"; kit_vendored "$1" third_party/lib.c "$2"; echo "v=$?"' "$repo" "$root"
  eq "$m config kill: kit_protected_test protects (0) and kit_vendored refuses (2)" "$out" $'pt=0\nv=2'
  answer config "$f2" 3 -
  src "$a" "$repo" 'kit_protected_test "$1" src/app.sh "$2"; echo "pt=$?"; kit_vendored "$1" third_party/lib.c "$2"; echo "v=$?"' "$repo" "$root"
  eq "$m config exit 3: neither protected nor vendored" "$out" $'pt=1\nv=1'
  for x in kill 5; do
    answer deny "$ld" "$x" -
    hook "$GB" "$a" "$repo" "$(bashp 'echo t6-harmless' "$repo")"; refused "$m deny $x: the bash guard refuses every command"
    answer allow "$la" "$x" -
    hook "$GB" "$a" "$repo" "$(bashp 'echo t6-harmless' "$repo")"; refused "$m allow $x: the bash guard refuses every command"
  done
  answer config "$pc" 3 -
  hook "$GB" "$a" "$plain" "$(bashp 'psql postgres://dbhost.test/t6' "$plain")"
  hcode "$m LOCAL_DB_HOSTS exit 3: the repo's local host passes" 0
  answer config "$pc" kill -
  hook "$GB" "$a" "$plain" "$(bashp 'psql postgres://dbhost.test/t6' "$plain")"
  refused "$m LOCAL_DB_HOSTS kill: the local-host read refuses"

  # kit-info health: a line per config and policy file (R10).
  answer config "$f1" 3 - config "$f2" 0 "$COPY" deny "$ld" 1 't6: deny-commands waits for approval' \
    allow "$la" 2 't6: allow-commands waits for approval'
  health "$a" "$root"
  hlevel "$m health exit 3" PASS "$f1"; hlevel "$m health exit 0" PASS "$f2"
  hlevel "$m health deny exit 1" WARN "$ld" 't6: deny-commands waits for approval'
  hlevel "$m health allow exit 2" WARN "$la" 't6: allow-commands waits for approval'
  answer config "$f1" 2 't6: kit.conf waits for approval' config "$f2" 1 't6: local.conf waits for approval' \
    deny "$ld" 0 "$DCOPY" allow "$la" 3 -
  health "$a" "$root"
  hlevel "$m health config exit 2" WARN "$f1" 't6: kit.conf waits for approval'
  hlevel "$m health config exit 1" WARN "$f2" 't6: local.conf waits for approval'
  hlevel "$m health deny exit 0" PASS "$ld"; hlevel "$m health allow exit 3" PASS "$la"
  answer config "$f2" kill - deny "$ld" 5 - allow "$la" 0 "$WORK/approved"
  health "$a" "$root"
  hlevel "$m health config kill" FAIL "$f2"; hlevel "$m health deny exit 5" FAIL "$ld"
  hlevel "$m health allow exit 0 with a directory" FAIL "$la"
  answer config "$f1" 0 "$WORK/approved/none.conf" config "$f2" 7 -
  health "$a" "$root"
  hlevel "$m health config exit 0 with a missing copy" FAIL "$f1"; hlevel "$m health config exit 7" FAIL "$f2"
  answer config /nowhere 3 -
}

cases web "$WEBF" "$R" "$R" "$R/.kit/mock.conf" "$R/.agent/mock.local.conf" "$R/.agent" "$PW" "$PW/.agent/mock.local.conf"
cases workspace "$WSF" "$W" "$W/src/a" "$W/.wskit/kit.conf" "$W/.wskit/local.conf" "$W/.agent" "$PS" "$PS/.wskit/local.conf"

# ---- kit_config_file undefined (the web mock as it is): nothing is asked, the hooks read as 0.3.2, health is silent --
answer '*' '*' kill -
rm -f "$CALLS"
export MOCK_CALL_LOG="$CALLS"
hook "$GT" "$WEB" "$R" "$(edit "$R/src/app.sh" "$R")"; hcode "undefined: editing a source file passes" 0
hook "$GT" "$WEB" "$R" "$(edit "$R/checks/a.sh" "$R")"; hcode "undefined: the live PROTECTED_TESTS applies" 0
hook "$GB" "$WEB" "$R" "$(bashp 'echo t6-harmless' "$R")"; hcode "undefined: a harmless command passes" 0
hook "$GB" "$WEB" "$R" "$(bashp 'echo t6-live-word' "$R")"; hcode "undefined: the live deny line refuses" 2
hook "$GB" "$WEB" "$R" "$(bashp 'echo t6-copy-word' "$R")"; hcode "undefined: the copy's line doesn't apply" 0
hook "$GS" "$WEB" "$R" "$(stopp "$R")"; hcode "undefined: Stop on a clean tree passes" 0
health "$WEB" "$R"
for f in "$R/.kit/mock.conf" "$R/.agent/mock.local.conf" "$R/.agent/deny-commands" "$R/.agent/allow-commands"; do
  hnone "undefined: health" "$f"
done
if [[ -e "$CALLS" ]]; then out=$(<"$CALLS"); bad "undefined: kit_config_file is never called (the call log stays empty)"; else ok; fi
unset MOCK_CALL_LOG

finish
