#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and generated lines' literal text: nothing expands here
# core-0-8-0-verify review r1, findings 1-3 (R1-R5, B-68): the EXTRA_FAST_CMD guard also reads
#   1. a quoted or escaped delimiter inside an expansion after a key (env PROTECTED_TESTS${e:+'}'}=x, $(: ')'), $(: \)),
#      a backquote holding \`, ${e//x/\}}, a `case ... )` pattern inside $( ));
#   2. ++ or -- directly after a key whatever follows (((KEY++1)), ((KEY--1))), and a spaced -- KEY in arithmetic that
#      holds neither (( nor let ($[ ], [[ ]], ${x:( )});
#   3. a brace group after a key (export KEY{=x,}, env KEY{,}=x) and an ANSI-C string after it (env KEY$'\0'=x).
# Each repro line is (a) checked to set the key in a child bash, (b) refused by av_extra_fast_guard called directly in a
# child bash that sources lib/verify/run.sh and config.sh, and a few (c) through $CORE/bin/agent-verify fast --all on
# scratch copies of both mocks, the step never running. Controls that only read a key still run (rounds 7 and 8,
# grep -- KEY f, grep KEY --count f, and quoted delimiters that sit away from a key). The R4 property is extended: the
# generator puts quoted and escaped delimiters inside expansions, brace groups and ++N/--N forms; every generated line
# after which bash prints the key must be refused. GK_SEED and GK_LINES change the generator; the seed is printed on
# failure. Helpers copied from tests/test-verify-guard-keys-b68-0-8-0.sh. Needs no git history. Synthetic data only;
# nothing reaches the network. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
GUARD4=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS)
NEW2=(VENDORED_PATHS IDENTIFIER_PATTERNS)
unset "${GUARD4[@]}" "${NEW2[@]}" GK_SENTINEL GK_OK AV_GUARD_INHERITED SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX E2E_CMD E2E_FRAMEWORK E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE VALUE_EXCLUDE \
  CORE_HOME KIT_DIR ROOT LOGDIR MODE VERBOSE AV_KIT_MODE AV_MODE MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG \
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH e s SUFFIX
AV="$CORE/bin/agent-verify"
SEED=${GK_SEED:-6809}
GEN=${GK_LINES:-1100}
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\necho "%s stub: $*" >> %q\nexit 0\n' "$t" "$WORK/stub-calls" > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done

# ---- Helpers (copied from tests/test-verify-guard-keys-b68-0-8-0.sh) --------------------------------------------------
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
    printf 'keys=%q\n' "$d/keys.txt"
    printf '%s\n' 'out=$1' \
      'while IFS= read -r k; do [[ -z "$k" ]] || printf "%s=%s\n" "$k" "${!k-<unset>}"; done < "$keys" > "$out"' \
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
  printf '%s\n' "${GUARD4[@]}" "${NEW2[@]}" GK_SENTINEL GK_OK > "$d/keys.txt"
}

# ---- Through agent-verify fast --all, on one mock -------------------------------------------------------------------------
run_mock() {
  local m=$1 d="$WORK/$1"
  mkkit "$m" "$d" || { bad "$m: the scratch kit was built"; return 0; }
  export KIT_ADAPTER="$d/kit/adapter.conf"
  O="$d/out"
  local STEP="$d/gk-step.sh" OUTER CFG G="$d/greptext"
  if [[ "$m" == web ]]; then
    OUTER="$d/repo"; CFG="$OUTER/.kit/mock.conf"
    new_git "$OUTER" trunk || return 2
    mkdir -p "$OUTER/.kit" || return 2
  else
    OUTER="$d/ws"; CFG="$OUTER/.wskit/kit.conf"
    mkdir -p "$OUTER/.wskit" || return 2
    new_git "$OUTER/src/one" trunk || return 2
  fi
  printf '%s\n' 'synthetic text' 'BASE_BRANCH' 'PROTECTED_TESTS x' > "$G"
  cfg() {
    local extra=${1:-"$STEP $O/extra.txt"}; shift || true
    printf '%s\n' 'VENDORED_PATHS=a.test.js' 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+' 'PROTECTED_TESTS=checks/*' \
      'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'LOCAL_DB_HOSTS=db.invalid' 'GK_SENTINEL=kept' \
      "EXTRA_FAST_CMD=$extra" "E2E_CMD=$STEP $O/e2e.txt" "$@" > "$CFG"
  }
  refused() {  # refused <label> <key> <EXTRA_FAST_CMD>
    cfg "$3"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m r9: $1 exits 2" 2
    has "$m r9: $1 names $2" "EXTRA_FAST_CMD sets $2"
    absent "$m r9: $1 never runs its step" "$O/extra.txt"
  }
  ran() {  # ran <label> <EXTRA_FAST_CMD>
    cfg "$2"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m r9: $1 exits 0" 0
    envfile "$m r9: $1 runs its step, with no guard key" "$O/extra.txt" PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>'
  }
  local X="$STEP $O/extra.txt" EP="export PROTECTED_TESTS; $STEP $O/extra.txt"

  # finding 1: a quoted or escaped delimiter inside an expansion after a key
  refused "env PROTECTED_TESTS\${e:+'}'}=x <step>" PROTECTED_TESTS "env PROTECTED_TESTS\${e:+'}'}=x $X"
  refused "env PROTECTED_TESTS\$(: ')')=x <step>" PROTECTED_TESTS "env PROTECTED_TESTS\$(: ')')=x $X"
  refused 'env PROTECTED_TESTS$(: \))=x <step>' PROTECTED_TESTS "env PROTECTED_TESTS\$(: \\))=x $X"
  refused 'env PROTECTED_TESTS`: '"'"'\`'"'"'`=x <step>' PROTECTED_TESTS "env PROTECTED_TESTS\`: '\\\`'\`=x $X"
  # finding 2: ++N, --N, and a spaced -- KEY with neither (( nor let
  refused '((PROTECTED_TESTS++1)); export; <step>' PROTECTED_TESTS "((PROTECTED_TESTS++1)); $EP"
  refused '((PROTECTED_TESTS--1)); export; <step>' PROTECTED_TESTS "((PROTECTED_TESTS--1)); $EP"
  refused ': $[-- PROTECTED_TESTS]; export; <step>' PROTECTED_TESTS ": \$[-- PROTECTED_TESTS]; $EP"
  # finding 3: a brace group and an empty ANSI-C string after a key
  refused 'export PROTECTED_TESTS{=x,}; <step>' PROTECTED_TESTS "export PROTECTED_TESTS{=x,}; $X"
  refused "env PROTECTED_TESTS\$'\\0'=x <step>" PROTECTED_TESTS "env PROTECTED_TESTS\$'\\0'=x $X"

  # controls: only reading a key still runs
  ran 'r7: a default that reads BASE_BRANCH (--base=${BASE_BRANCH:-main})' "$X --base=\${BASE_BRANCH:-main}"
  ran 'r7: a comparison (test "$BASE_BRANCH" = main || <step>)' "test \"\$BASE_BRANCH\" = main || $X"
  ran 'r7: a longer name (MY_BASE_BRANCH=x <step>)' "MY_BASE_BRANCH=x $X"
  ran 'r8: : "$SPECS_DIR$SUFFIX"; <step>' ": \"\$SPECS_DIR\$SUFFIX\"; $X"
  ran "r8: printenv | grep -q '^BASE_BRANCH\$' || <step>" "printenv | grep -q '^BASE_BRANCH\$' || $X"
  ran 'grep -- BASE_BRANCH f; <step>' "grep -- BASE_BRANCH $G >/dev/null; $X"
  ran 'grep BASE_BRANCH --count f; <step>' "grep BASE_BRANCH --count $G >/dev/null; $X"
  ran "a quoted delimiter away from a key (: ')'; <step>)" ": ')' \"}\"; $X"
  cfg
  unset KIT_ADAPTER
}

run_mock web
run_mock workspace

# ---- The guard, called directly: repro lines refused, controls run --------------------------------------------------------
P="$WORK/prop"; mkdir -p "$P"
{
  printf '%s\n' '#!/usr/bin/env bash'
  printf '%s\n' 'MODE=fast LOGDIR=$1' \
    '. "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || { echo "cannot source"; exit 9; }' \
    'n=0' \
    'while IFS= read -r l || [[ -n "$l" ]]; do' \
    '  o=$(EXTRA_FAST_CMD=$l; av_extra_fast_guard 2>&1); r=$?' \
    "  o=\${o//\$'\\n'/ }" \
    '  printf "%s\t%s\n" "$r" "$o"' \
    '  n=$((n + 1))' \
    'done < "$3"' \
    'echo "end $n"'
} > "$P/guard.sh"
guard_lines() {  # guard_lines <file>: GR[] is "<exit>\t<output>" per line of <file>; GRC the child's exit
  local res
  res=$(env -i PATH="$PATH" HOME="$HOME" bash --norc --noprofile "$P/guard.sh" "$P" "$CORE" "$1" 2>&1 </dev/null)
  GRC=$?
  mapfile -t GR <<<"$res"
}

cat > "$P/refuse.txt" <<'EOF'
env PROTECTED_TESTS${e:+'}'}=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$(: ')')=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$(: \))=x printenv PROTECTED_TESTS
env PROTECTED_TESTS`: '\`'`=x printenv PROTECTED_TESTS
env PROTECTED_TESTS${e:+"}"}=x printenv PROTECTED_TESTS
env PROTECTED_TESTS${e//x/\}}=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$(: ")")=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$(: '(')=x printenv PROTECTED_TESTS
env PROTECTED_TESTS${e:+'{'}=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$(case x in x) : ;; esac)=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$(: $(: ')'))=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$(: "$(: ')')")=x printenv PROTECTED_TESTS
env PROTECTED_TESTS${e:-}${e:+'}'}=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$(: '`')=x printenv PROTECTED_TESTS
export PROTECTED_TESTS$(: ')')=x
(( PROTECTED_TESTS${e:+'}'} = 1 ))
((PROTECTED_TESTS`: '\`'`+=1))
((PROTECTED_TESTS++1))
((PROTECTED_TESTS--1))
((PROTECTED_TESTS---1))
((PROTECTED_TESTS++7))
: $[-- PROTECTED_TESTS]
[[ "-- PROTECTED_TESTS" -eq 0 ]]
x=abc; : ${x:(-- PROTECTED_TESTS)}
export PROTECTED_TESTS{=x,}
declare -x PROTECTED_TESTS{=x,}
let PROTECTED_TESTS{=1,}
env PROTECTED_TESTS{,}=x printenv PROTECTED_TESTS
export PROTECTED_TESTS{,}=x
env PROTECTED_TESTS$'\0'=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$''=x printenv PROTECTED_TESTS
EOF
cat > "$P/control.txt" <<'EOF'
echo --base=${BASE_BRANCH:-main}
test "$BASE_BRANCH" = main || true
MY_BASE_BRANCH=x true
: "$SPECS_DIR$SUFFIX"
printenv | grep -q '^BASE_BRANCH$' || true
grep -- BASE_BRANCH f || true
grep BASE_BRANCH --count f || true
grep -c BASE_BRANCH f || true
echo "PROTECTED_TESTS" 'x'
: ${PROTECTED_TESTS:-x}
: "$(echo ')')" $PROTECTED_TESTS
echo $(: ')') PROTECTED_TESTS
echo '}' ')' '`' "x" PROTECTED_TESTS
case x in x) echo LOCAL_DB_HOSTS_X ;; esac
env MY_PROTECTED_TESTS_X=1 true
true
EOF
mapfile -t RL < "$P/refuse.txt"
mapfile -t CL0 < "$P/control.txt"
# (a) every repro line sets the key in bash, so the list is a list of real gaps
for l in "${RL[@]}"; do
  body="$l; export PROTECTED_TESTS; printenv PROTECTED_TESTS"
  v=$(env -i PATH="$PATH" bash --norc --noprofile -c "$body" 2>/dev/null </dev/null)
  out="$l"
  if [[ -n "$v" ]]; then ok; else bad "harness: bash sets PROTECTED_TESTS on: $l"; fi
done
# (b) the guard refuses each
guard_lines "$P/refuse.txt"
out="${GR[*]: -3}"
if (( GRC == 0 )) && [[ "${GR[${#GR[@]}-1]:-}" == "end ${#RL[@]}" ]]; then ok; else bad "guard child read every repro line (exit $GRC)"; fi
for (( i = 0; i < ${#RL[@]}; i++ )); do
  r=${GR[i]:-missing}; out="$r"
  if [[ "$r" == 2$'\t'*"EXTRA_FAST_CMD sets PROTECTED_TESTS"* ]]; then ok; else bad "refused (exit 2 naming PROTECTED_TESTS): ${RL[i]}"; fi
done
guard_lines "$P/control.txt"
out="${GR[*]: -3}"
if (( GRC == 0 )) && [[ "${GR[${#GR[@]}-1]:-}" == "end ${#CL0[@]}" ]]; then ok; else bad "guard child read every control (exit $GRC)"; fi
for (( i = 0; i < ${#CL0[@]}; i++ )); do
  r=${GR[i]:-missing}; out="$r"
  if [[ "$r" == 0$'\t' ]]; then ok; else bad "control runs (guard exit 0): ${CL0[i]}"; fi
done

# ---- R4 as a property: quoted and escaped delimiters, brace groups, ++N and --N ----------------------------------------
keys_out=$(bash -c 'MODE=fast LOGDIR=$1; . "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || exit 9
  printf "%s\n" "${AV_GUARD_KEYS[@]}" "${AV_STEP_HIDDEN_KEYS[@]}"' _ "$P" "$CORE" 2>&1)
krc=$?
KEYS=()
if (( krc == 0 )); then mapfile -t KEYS <<<"$keys_out"; fi
out=$keys_out
if (( krc == 0 && ${#KEYS[@]} >= 6 )); then ok; else bad "R4: the guard keys read from lib/verify/run.sh (exit $krc)"; fi

# Every pick takes RANDOM from the parent shell only, so GK_SEED replays it. EXPS are expansions that are empty in the
# child (e unset, no positional parameters); the later ones hold a quoted or escaped delimiter.
EXPS=('${e}' '$e' '$(:)' '`:`' '${e:-}' '$1' '$@' '"$e"' '${e}$(:)'
  $'${e:+\'}\'}' '${e:+"}"}' '${e//x/\}}' $'$(: \')\')' '$(: ")")' '$(: \))' $'$(: \'(\')' $'${e:+\'{\'}'
  $'`: \'\\`\'`' '$(case x in x) : ;; esac)' $'$(: \'`\')' '$(: $(: ")"))' $'$(: "$(: \')\')")' $'$\'\\0\'' "\$''")
BL=(' ' '  ' $'\t')
OPS=('=' '+=' '-=' '*=' '/=' '%=' '&=' '|=' '^=' '<<=' '>>=')
pk() { PK=$(( RANDOM % $1 )); }
gen_exp() {  # gen_exp <min>: EX is <min>..2 expansions from EXPS
  local n i; pk 3; n=$(( PK + $1 )); (( n > 2 )) && n=2; EX=""
  for (( i = 0; i < n; i++ )); do pk "${#EXPS[@]}"; EX+=${EXPS[PK]}; done
}
gen_bl() { pk "${#BL[@]}"; B=${BL[PK]}; }
gen_arith() {  # gen_arith <key>: AR is an arithmetic expression that assigns <key>
  local k=$1 x b1 b2 op
  gen_exp 0; x="$k$EX"
  gen_bl; b1=$B; gen_bl; b2=$B
  pk "${#OPS[@]}"; op=${OPS[PK]}
  pk 14
  case $PK in
    0) AR="${x}${op}1" ;;
    1|2) AR="${x}${b1}${op}${b2}1" ;;
    3) AR="${x}++" ;;
    4) AR="${x}--" ;;
    5) pk 2; if (( PK )); then AR="${x}${b1}++"; else AR="${x}${b1}--"; fi ;;
    6) AR="++${x}" ;;
    7) AR="--${x}" ;;
    8) AR="++${b1}${x}" ;;
    9) AR="--${b1}${x}" ;;
    10) pk 9; AR="${x}++$PK" ;;
    11) pk 9; AR="${x}--$PK" ;;
    12) AR="${x}---1" ;;
    13) AR="${x}${op}${b2}$((RANDOM % 9))" ;;
  esac
}
gen_line() {  # gen_line <key>: LN is a line that puts an R1-R3 spelling for <key> where bash assigns
  local k=$1 q
  pk 12
  case $PK in
    0) gen_exp 1; pk 3
       case $PK in 0) LN="env $k$EX=x printenv $k" ;; 1) LN="nice env $k$EX=x printenv $k" ;;
         2) LN="env \"$k$EX=x\" printenv $k" ;; esac ;;
    1) gen_exp 0; pk 2; if (( PK )); then LN="$k$EX=x printenv $k"; else LN="$k$EX+=x printenv $k"; fi ;;
    2) gen_exp 1; pk 3
       case $PK in 0) LN="export $k$EX=x" ;; 1) LN="export $k$EX+=x" ;; 2) LN="export \"$k$EX=x\"" ;; esac ;;
    3) gen_exp 1; pk 4
       case $PK in 0) LN="declare $k$EX=x" ;; 1) LN="declare -x $k$EX=x" ;; 2) LN="declare -g $k$EX+=x" ;;
         3) LN="declare -i $k$EX=1" ;; esac ;;
    4) gen_arith "$k"; LN="(($AR))"; pk 2; (( PK )) && LN="(( $AR ))" ;;
    5) gen_arith "$k"; LN=": \$(($AR))"; pk 2; (( PK )) && LN="echo \$(( $AR )) >/dev/null" ;;
    6) gen_arith "$k"; pk 2; if (( PK )); then q='"'; else q="'"; fi; LN="let $q$AR$q" ;;
    7) gen_exp 0; pk 5
       case $PK in 0) LN="let $k$EX=1" ;; 1) LN="let $k$EX++" ;; 2) LN="let ++$k$EX" ;; 3) LN="let $k$EX--" ;;
         4) LN="let --$k$EX" ;; esac ;;
    8) pk 6  # a brace group after the key
       case $PK in 0) LN="export $k{=x,}" ;; 1) LN="export $k{,}=x" ;; 2) LN="declare -x $k{=x,}" ;;
         3) LN="let $k{=1,}" ;; 4) LN="env $k{,}=x printenv $k" ;; 5) LN="env $k{a,}=x printenv $k" ;; esac ;;
    9) pk 3  # ++N and --N, and a spaced -- KEY with neither (( nor let
       case $PK in 0) pk 9; LN="(($k++$PK))" ;; 1) pk 9; LN="(($k--$PK))" ;; 2) LN=": \$[-- $k]" ;; esac ;;
    10) gen_exp 1; pk 3  # an expansion, then a brace group
       case $PK in 0) LN="env $k$EX{,}=x printenv $k" ;; 1) LN="export $k$EX{=x,}" ;; 2) LN="((${k}${EX}++$((RANDOM % 9))))" ;; esac ;;
    11) pk 3  # an ANSI-C string after the key
       case $PK in 0) LN="env $k\$'\\0'=x printenv $k" ;; 1) LN="export $k\$''=x" ;; 2) LN="((${k}\$'\\0'+=1))" ;; esac ;;
  esac
}

RANDOM=$SEED
LINES=() LKEYS=()
for (( i = 0; i < GEN && ${#KEYS[@]} > 0; i++ )); do
  k=${KEYS[i % ${#KEYS[@]}]}
  gen_line "$k"
  LINES+=("$LN"); LKEYS+=("$k")
done

skipped=0 unset_n=0
: > "$P/lines"; CK=() CL=()
for (( i = 0; i < ${#LINES[@]}; i++ )); do
  l=${LINES[i]} k=${LKEYS[i]}
  body="$l; export $k; printenv $k"
  if ! env -i PATH="$PATH" bash --norc --noprofile -n -c "$body" >/dev/null 2>&1; then
    skipped=$((skipped + 1)); continue
  fi
  v=$(env -i PATH="$PATH" bash --norc --noprofile -c "$body" 2>/dev/null </dev/null)
  if [[ -z "$v" ]]; then unset_n=$((unset_n + 1)); continue; fi
  CK+=("$k"); CL+=("$l")
  printf '%s\n' "$l" >> "$P/lines"
done
checked=${#CL[@]}
printf '# R4 property (r9): seed %s, generated %d, skipped (bash cannot parse) %d, not set by bash %d, checked %d\n' \
  "$SEED" "${#LINES[@]}" "$skipped" "$unset_n" "$checked"
out="seed $SEED: generated ${#LINES[@]}, skipped $skipped, not set $unset_n"
if (( checked >= 200 )); then ok; else bad "R4 r9: at least 200 checked lines (got $checked)"; fi

printf '%s\n' 'env PROTECTED_TESTS=x printenv PROTECTED_TESTS' 'true' > "$P/all"
cat "$P/lines" >> "$P/all"
guard_lines "$P/all"
want=$((checked + 2))
out="${GR[*]: -3}"
if (( GRC == 0 )) && [[ "${GR[${#GR[@]}-1]:-}" == "end $want" ]] && (( ${#GR[@]} == want + 1 )); then ok
else bad "R4 r9: the guard child read every line (exit $GRC, wanted 'end $want')"; fi
out="${GR[0]:-}"
if [[ "${GR[0]:-}" == 2$'\t'*"EXTRA_FAST_CMD sets PROTECTED_TESTS"* ]]; then ok
else bad "R4 r9 harness: env PROTECTED_TESTS=x is refused by the guard called directly"; fi
out="${GR[1]:-}"
if [[ "${GR[1]:-}" == 0$'\t' ]]; then ok; else bad "R4 r9 harness: a plain 'true' passes the guard called directly"; fi
nbad=0 shown=""
for (( i = 0; i < checked; i++ )); do
  r=${GR[i + 2]:-missing}
  if [[ "$r" != 2$'\t'*"EXTRA_FAST_CMD sets ${CK[i]}"* ]]; then
    nbad=$((nbad + 1))
    (( nbad <= 25 )) && shown+="  [${CK[i]}] ${CL[i]}   -> guard: ${r%%$'\t'*}"$'\n'
  fi
done
out="seed $SEED (GK_SEED=$SEED GK_LINES=$GEN replays it); first lines the guard let through:"$'\n'"$shown"
if (( nbad == 0 )); then ok
else bad "R4 r9: every line that sets a guard key in bash is refused naming it ($nbad of $checked let through, seed $SEED)"; fi

finish
