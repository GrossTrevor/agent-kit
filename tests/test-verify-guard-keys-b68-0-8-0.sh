#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and generated lines' literal text: nothing expands here
# core-0-8-0-verify R1-R5 (B-68, the attended review of core-0-6-2's round-8 guard fix): an EXTRA_FAST_CMD that sets a
# guard key through an expansion between the name and the `=` (env PROTECTED_TESTS${e}=x), through ++ or -- next to the
# name, a spaced arithmetic operator or let, then exports it, exits 2 naming the key, and its step never runs. Controls
# that only read a key (rounds 7 and 8, grep -- KEY f, grep KEY --count f) still run. R5's documented false refusals
# (a key before a backslash, KEY${s}=x in a grep pattern, a spaced KEY = x or KEY ++ argument) are refused. R4 as a
# property: generated lines over every key of AV_GUARD_KEYS and AV_STEP_HIDDEN_KEYS that put an R1-R3 spelling where bash
# assigns (env or a command prefix, export, declare, ((...)), $((...)), let); each runs in a child bash with the key
# unset and `; export KEY; printenv KEY` appended, and every line that printed a value must make av_extra_fast_guard
# (called directly, in one child bash that sources lib/verify/run.sh and config.sh) exit 2 naming the key. GK_SEED and
# GK_LINES change the generator; the seed is printed with every failure. On the fixture and helpers of
# tests/test-verify-guard-keys-d13-0-6-2.sh (copied, the test-guard payload left out), both mocks. Needs no git history.
# Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
GUARD4=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS)
NEW2=(VENDORED_PATHS IDENTIFIER_PATTERNS)
# cfg_get and av_load_config let an environment value win: keep the caller's out of every case. e and s are the
# expansions the lines use; they must be unset in the step.
unset "${GUARD4[@]}" "${NEW2[@]}" GK_SENTINEL GK_OK AV_GUARD_INHERITED SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX E2E_CMD E2E_FRAMEWORK E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE VALUE_EXCLUDE \
  CORE_HOME KIT_DIR ROOT LOGDIR MODE VERBOSE AV_KIT_MODE AV_MODE MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG \
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH e s SUFFIX
AV="$CORE/bin/agent-verify"
SEED=${GK_SEED:-6808}
GEN=${GK_LINES:-900}
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\necho "%s stub: $*" >> %q\nexit 0\n' "$t" "$WORK/stub-calls" > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done

# ---- Helpers (copied from tests/test-verify-guard-keys-d13-0-6-2.sh) ---------------------------------------------------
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
# gk-step.sh <out> writes each key of keys.txt as KEY=value (or KEY=<unset>) to <out>, then prints test results.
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

# ---- Through agent-verify fast --all, on one mock ------------------------------------------------------------------------
# run_mock <web|workspace>: OUTER is where fast runs (the repo, or the workspace root), CFG its config file.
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
  cfg() {  # cfg [<EXTRA_FAST_CMD>] [<line>...]: the outer config, the two new keys and the four, the sentinel, the commands
    local extra=${1:-"$STEP $O/extra.txt"}; shift || true
    printf '%s\n' 'VENDORED_PATHS=a.test.js' 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+' 'PROTECTED_TESTS=checks/*' \
      'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'LOCAL_DB_HOSTS=db.invalid' 'GK_SENTINEL=kept' \
      "EXTRA_FAST_CMD=$extra" "E2E_CMD=$STEP $O/e2e.txt" "$@" > "$CFG"
  }
  refused() {  # refused <label> <key> <EXTRA_FAST_CMD>
    cfg "$3"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m b68: $1 exits 2" 2
    has "$m b68: $1 names $2" "EXTRA_FAST_CMD sets $2"
    absent "$m b68: $1 never runs its step" "$O/extra.txt"
  }
  ran() {  # ran <label> <EXTRA_FAST_CMD>
    cfg "$2"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m b68: $1 exits 0" 0
    envfile "$m b68: $1 runs its step, with no guard key" "$O/extra.txt" PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>'
  }
  local X="$STEP $O/extra.txt" EP="export PROTECTED_TESTS; $STEP $O/extra.txt"

  # ---- R1-R3: each line of the B-68 review exits 2 naming the key, and the step never runs ----
  refused 'env PROTECTED_TESTS${e}=x <step> (R1)' PROTECTED_TESTS "env PROTECTED_TESTS\${e}=x $X"
  refused 'env PROTECTED_TESTS$e=x <step> (R1)' PROTECTED_TESTS "env PROTECTED_TESTS\$e=x $X"
  refused 'env PROTECTED_TESTS$(:)=x <step> (R1)' PROTECTED_TESTS "env PROTECTED_TESTS\$(:)=x $X"
  refused '((PROTECTED_TESTS++)); export; <step> (R3)' PROTECTED_TESTS "((PROTECTED_TESTS++)); $EP"
  refused '((++PROTECTED_TESTS)); export; <step> (R3)' PROTECTED_TESTS "((++PROTECTED_TESTS)); $EP"
  refused '(( PROTECTED_TESTS-- )); export; <step> (R3)' PROTECTED_TESTS "(( PROTECTED_TESTS-- )); $EP"
  refused '(( PROTECTED_TESTS = 1 )); export; <step> (R2)' PROTECTED_TESTS "(( PROTECTED_TESTS = 1 )); $EP"
  refused '(( PROTECTED_TESTS += 1 )); export; <step> (R2)' PROTECTED_TESTS "(( PROTECTED_TESTS += 1 )); $EP"
  refused 'let "PROTECTED_TESTS = 1"; export; <step> (R2)' PROTECTED_TESTS "let \"PROTECTED_TESTS = 1\"; $EP"

  # ---- Controls: lines that only read a guard key still run (rounds 7 and 8, and R3's grep twins) ----
  ran 'r7: a default that reads BASE_BRANCH (--base=${BASE_BRANCH:-main})' "$X --base=\${BASE_BRANCH:-main}"
  ran 'r7: a comparison (test "$BASE_BRANCH" = main || <step>)' "test \"\$BASE_BRANCH\" = main || $X"
  ran 'r7: a longer name (MY_BASE_BRANCH=x <step>)' "MY_BASE_BRANCH=x $X"
  ran 'r8: : "$SPECS_DIR$SUFFIX"; <step>' ": \"\$SPECS_DIR\$SUFFIX\"; $X"
  ran "r8: printenv | grep -q '^BASE_BRANCH\$' || <step>" "printenv | grep -q '^BASE_BRANCH\$' || $X"
  ran 'R3: grep -- BASE_BRANCH f; <step>' "grep -- BASE_BRANCH $G >/dev/null; $X"
  ran 'R3: grep BASE_BRANCH --count f; <step>' "grep BASE_BRANCH --count $G >/dev/null; $X"

  # ---- R5: the documented false refusals are refused (exit 2 naming the key, the step never runs) ----
  refused "R5: a key before a backslash (grep -q 'PROTECTED_TESTS\\s' f)" PROTECTED_TESTS \
    "grep -q 'PROTECTED_TESTS\\s' $G; $X"
  refused 'R5: grep -q "PROTECTED_TESTS${s}=x" f' PROTECTED_TESTS "grep -q \"PROTECTED_TESTS\${s}=x\" $G; $X"
  refused 'R5: a spaced argument (echo SPECS_DIR = x)' SPECS_DIR "echo SPECS_DIR = x >/dev/null; $X"
  refused 'R5: a ++ argument (echo LOCAL_DB_HOSTS ++)' LOCAL_DB_HOSTS "echo LOCAL_DB_HOSTS ++ >/dev/null; $X"
  cfg
  unset KIT_ADAPTER
}

run_mock web
run_mock workspace

# ---- R4 as a property: generated lines where bash assigns, each one bash does set refused ----------------------------
P="$WORK/prop"; mkdir -p "$P"
keys_out=$(bash -c 'MODE=fast LOGDIR=$1; . "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || exit 9
  printf "%s\n" "${AV_GUARD_KEYS[@]}" "${AV_STEP_HIDDEN_KEYS[@]}"' _ "$P" "$CORE" 2>&1)
krc=$?
KEYS=()
if (( krc == 0 )); then mapfile -t KEYS <<<"$keys_out"; fi
out=$keys_out
if (( krc == 0 && ${#KEYS[@]} >= 6 )); then ok; else bad "R4: the guard keys read from lib/verify/run.sh (exit $krc)"; fi

# The generator. Every pick takes RANDOM from the parent shell only (no subshell between picks), so GK_SEED replays it.
# EXPS are expansions that are empty in the child (e unset, no positional parameters); BL the blanks.
EXPS=('${e}' '$e' '$(:)' '`:`' '${e:-}' '${e:+${e}}' '$( (:) )' '$1' '$@' '$*' '"$e"' '${e}$(:)' '$e$e')
BL=(' ' '  ' $'\t')
OPS=('=' '+=' '-=' '*=' '/=' '%=' '&=' '|=' '^=' '<<=' '>>=')
pk() { PK=$(( RANDOM % $1 )); }
gen_exp() {  # gen_exp <min>: EX is <min>..3 expansions from EXPS (none when 0 and the dice say so)
  local n i; pk 3; n=$(( PK + $1 )); (( n > 3 )) && n=3; EX=""
  for (( i = 0; i < n; i++ )); do pk "${#EXPS[@]}"; EX+=${EXPS[PK]}; done
}
gen_bl() { pk "${#BL[@]}"; B=${BL[PK]}; }
gen_arith() {  # gen_arith <key>: AR is an arithmetic expression that assigns <key> (R1-R3 spellings), EX after the key
  local k=$1 x b1 b2 op
  gen_exp 0; x="$k$EX"
  gen_bl; b1=$B; gen_bl; b2=$B
  pk "${#OPS[@]}"; op=${OPS[PK]}
  pk 10
  case $PK in
    0) AR="${x}${op}1" ;;            # R1 when EX holds an expansion
    1|2) AR="${x}${b1}${op}${b2}1" ;; # R2
    3) AR="${x}++" ;;                # R3
    4) AR="${x}--" ;;
    5) pk 2; if (( PK )); then AR="${x}${b1}++"; else AR="${x}${b1}--"; fi ;;
    6) AR="++${x}" ;;
    7) AR="--${x}" ;;
    8) AR="++${b1}${x}" ;;
    9) AR="--${b1}${x}" ;;
  esac
}
gen_line() {  # gen_line <key>: LN is a line that puts an R1-R3 spelling for <key> where bash assigns
  local k=$1 q
  pk 8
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
  esac
}

RANDOM=$SEED
LINES=() LKEYS=()
for (( i = 0; i < GEN && ${#KEYS[@]} > 0; i++ )); do
  k=${KEYS[i % ${#KEYS[@]}]}
  gen_line "$k"
  LINES+=("$LN"); LKEYS+=("$k")
done

# Run each line in a child bash with every key unset (env -i), `; export KEY; printenv KEY` appended. A line bash can't
# parse is skipped and counted; a line after which printenv printed nothing set no key, and isn't checked.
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
printf '# R4 property: seed %s, generated %d, skipped (bash cannot parse) %d, not set by bash %d, checked %d\n' \
  "$SEED" "${#LINES[@]}" "$skipped" "$unset_n" "$checked"
out="seed $SEED: generated ${#LINES[@]}, skipped $skipped, not set $unset_n"
if (( checked >= 200 )); then ok; else bad "R4: at least 200 checked lines (got $checked)"; fi
for k in "${KEYS[@]}"; do
  n=0
  for (( i = 0; i < checked; i++ )); do [[ "${CK[i]}" != "$k" ]] || n=$((n + 1)); done
  out="seed $SEED"
  if (( n > 0 )); then ok; else bad "R4: at least one checked line for $k"; fi
done

# The guard, called directly: one child bash sources run.sh and config.sh (MODE=fast LOGDIR=<scratch>), then runs
# av_extra_fast_guard in a subshell per line. Two sentinels first: a plain key assignment (refused before B-68 too) and
# a plain step, so a broken harness can't read as every line refused, or as none.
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
printf '%s\n' 'env PROTECTED_TESTS=x printenv PROTECTED_TESTS' 'true' > "$P/all"
cat "$P/lines" >> "$P/all"
res=$(env -i PATH="$PATH" HOME="$HOME" bash --norc --noprofile "$P/guard.sh" "$P" "$CORE" "$P/all" 2>&1 </dev/null)
grc=$?
RES=()
mapfile -t RES <<<"$res"
want=$((checked + 2))
out=$(printf '%s\n' "$res" | tail -n 5)
if (( grc == 0 )) && [[ "${RES[${#RES[@]}-1]:-}" == "end $want" ]] && (( ${#RES[@]} == want + 1 )); then ok
else bad "R4: the guard child read every line (exit $grc, wanted 'end $want')"; fi
out="${RES[0]:-}"
if [[ "${RES[0]:-}" == 2$'\t'*"EXTRA_FAST_CMD sets PROTECTED_TESTS"* ]]; then ok
else bad "R4 harness: env PROTECTED_TESTS=x is refused by the guard called directly"; fi
out="${RES[1]:-}"
if [[ "${RES[1]:-}" == 0$'\t'* ]]; then ok; else bad "R4 harness: a plain 'true' passes the guard called directly"; fi
nbad=0 shown=""
for (( i = 0; i < checked; i++ )); do
  r=${RES[i + 2]:-missing}
  if [[ "$r" != 2$'\t'*"EXTRA_FAST_CMD sets ${CK[i]}"* ]]; then
    nbad=$((nbad + 1))
    (( nbad <= 25 )) && shown+="  [${CK[i]}] ${CL[i]}   -> guard: ${r%%$'\t'*}"$'\n'
  fi
done
out="seed $SEED (GK_SEED=$SEED GK_LINES=$GEN replays it); first lines the guard let through:"$'\n'"$shown"
if (( nbad == 0 )); then ok
else bad "R4: every line that sets a guard key in bash is refused naming it ($nbad of $checked let through, seed $SEED)"; fi

finish
