#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and generated lines' literal text: nothing expands here
# core-0-8-0-verify review r2 (R1-R5, B-68), findings 1-5: the EXTRA_FAST_CMD guard also reads
#   1. a double-quoted string that starts with an expansion right after a key, the `=` inside it
#      (env PROTECTED_TESTS"$(: ')')=x");
#   2. $"..." as a double-quoted string, with nested $( ) and ${ } (env PROTECTED_TESTS$"$(: ")")"=x);
#   3. a $( ) holding a ${ } that holds a `)`, and a ${ } holding a $( ) that holds a `}`;
#   4. a key spelled with quote marks or a backslash then an expansion, when the key is also named plainly elsewhere;
#   5. cost: a line over 4096 bytes is refused before any scan, within a few seconds.
# Each repro line is (a) checked to set the key in a child bash, (b) refused by av_extra_fast_guard called directly in a
# child bash that sources lib/verify/run.sh and config.sh, and (c) through $CORE/bin/agent-verify fast --all on scratch
# copies of both mocks (the r9 test's mkkit fixture), the step never running. Controls that only read a key still run
# (rounds 7, 8, b68 and r9). A property generator wraps an expansion and the operator in double quotes and nests ${ } in
# $( ) and the reverse; every generated line after which bash prints the key must be refused. GK_SEED and GK_LINES
# change the generator; the seed is printed on failure. Helpers copied from tests/test-verify-guard-keys-b68-r9-0-8-0.sh.
# Needs no git history. Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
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
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH e s x y SUFFIX
AV="$CORE/bin/agent-verify"
SEED=${GK_SEED:-10268}
GEN=${GK_LINES:-1100}
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\necho "%s stub: $*" >> %q\nexit 0\n' "$t" "$WORK/stub-calls" > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done

# ---- Helpers (copied from tests/test-verify-guard-keys-b68-r9-0-8-0.sh) ----------------------------------------------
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
    code "$m r10: $1 exits 2" 2
    has "$m r10: $1 names $2" "EXTRA_FAST_CMD sets $2"
    absent "$m r10: $1 never runs its step" "$O/extra.txt"
  }
  ran() {  # ran <label> <EXTRA_FAST_CMD>
    cfg "$2"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m r10: $1 exits 0" 0
    envfile "$m r10: $1 runs its step, with no guard key" "$O/extra.txt" PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>'
  }
  local X="$STEP $O/extra.txt"

  # finding 1 (HIGH): a double-quoted string that starts with an expansion right after a key
  refused "env PROTECTED_TESTS\"\${e:+'}'}=x\" <step>" PROTECTED_TESTS "env PROTECTED_TESTS\"\${e:+'}'}=x\" $X"
  refused "env PROTECTED_TESTS\"\$(: ')')=x\" <step>" PROTECTED_TESTS "env PROTECTED_TESTS\"\$(: ')')=x\" $X"
  refused "export PROTECTED_TESTS\"\$(: ')')=x\"; <step>" PROTECTED_TESTS "export PROTECTED_TESTS\"\$(: ')')=x\"; $X"
  # finding 2: $"..." read as a double-quoted string
  refused 'env PROTECTED_TESTS$"$(: ")")"=x <step>' PROTECTED_TESTS "env PROTECTED_TESTS\$\"\$(: \")\")\"=x $X"
  refused 'export PROTECTED_TESTS$"$(: ")")"=x; <step>' PROTECTED_TESTS "export PROTECTED_TESTS\$\"\$(: \")\")\"=x; $X"
  # finding 3: cross-nesting
  refused 'env PROTECTED_TESTS$(: ${x#)})=x <step>' PROTECTED_TESTS "env PROTECTED_TESTS\$(: \${x#)})=x $X"
  refused 'env PROTECTED_TESTS${e:+$(: })}=x <step>' PROTECTED_TESTS "env PROTECTED_TESTS\${e:+\$(: })}=x $X"
  refused 'export PROTECTED_TESTS${e:+$(: })}=x; <step>' PROTECTED_TESTS "export PROTECTED_TESTS\${e:+\$(: })}=x; $X"
  # finding 4: a split key spelling, the key also named plainly elsewhere
  refused ': PROTECTED_TESTS; env PROTECTED_"TESTS"$(: '"'"')'"'"')=x <step>' PROTECTED_TESTS \
    ": PROTECTED_TESTS; env PROTECTED_\"TESTS\"\$(: ')')=x $X"
  refused ': PROTECTED_TESTS; env PROTECTED_TEST\S${e:+'"'"'}'"'"'}=x <step>' PROTECTED_TESTS \
    ": PROTECTED_TESTS; env PROTECTED_TEST\\S\${e:+'}'}=x $X"
  refused ': PROTECTED_TESTS; export PROTECTED_"TESTS"$(: '"'"')'"'"')=x; <step>' PROTECTED_TESTS \
    ": PROTECTED_TESTS; export PROTECTED_\"TESTS\"\$(: ')')=x; $X"

  # controls: only reading a key still runs
  ran 'r7: a default that reads BASE_BRANCH (--base=${BASE_BRANCH:-main})' "$X --base=\${BASE_BRANCH:-main}"
  ran 'r7: a comparison (test "$BASE_BRANCH" = main || <step>)' "test \"\$BASE_BRANCH\" = main || $X"
  ran 'r7: a longer name (MY_BASE_BRANCH=x <step>)' "MY_BASE_BRANCH=x $X"
  ran 'r8: : "$SPECS_DIR$SUFFIX"; <step>' ": \"\$SPECS_DIR\$SUFFIX\"; $X"
  ran "r8: printenv | grep -q '^BASE_BRANCH\$' || <step>" "printenv | grep -q '^BASE_BRANCH\$' || $X"
  ran 'b68: grep -- BASE_BRANCH f; <step>' "grep -- BASE_BRANCH $G >/dev/null; $X"
  ran 'b68: grep BASE_BRANCH --count f; <step>' "grep BASE_BRANCH --count $G >/dev/null; $X"
  ran "r9: a quoted delimiter away from a key (: ')'; <step>)" ": ')' \"}\"; $X"
  ran 'r10: a plain mention and a split one without an expansion (: PROTECTED_TESTS; : PROTECTED_"TESTS"; <step>)' \
    ": PROTECTED_TESTS; : PROTECTED_\"TESTS\"; $X"
  ran 'r10: a double-quoted string with text after the key (printf PROTECTED_TESTS"$x-tail"=value; <step>)' \
    "printf '%s\\n' PROTECTED_TESTS\"\$x-tail\"=value >/dev/null; $X"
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
  res=$(env -i PATH="$PATH" HOME="$HOME" timeout 60 bash --norc --noprofile "$P/guard.sh" "$P" "$CORE" "$1" 2>&1 </dev/null)
  GRC=$?
  mapfile -t GR <<<"$res"
}

cat > "$P/refuse.txt" <<'EOF'
env PROTECTED_TESTS"${e:+'}'}=x" printenv PROTECTED_TESTS
env PROTECTED_TESTS"$(: ')')=x" printenv PROTECTED_TESTS
export PROTECTED_TESTS"$(: ')')=x"
env PROTECTED_TESTS"$(: \))=x" printenv PROTECTED_TESTS
env PROTECTED_TESTS"${e//x/\}}=x" printenv PROTECTED_TESTS
env BASE_BRANCH"${e:+'}'}=x" printenv BASE_BRANCH
env PROTECTED_TESTS$"$(: ")")"=x printenv PROTECTED_TESTS
env PROTECTED_TESTS$"${e:+"}"}"=x printenv PROTECTED_TESTS
export PROTECTED_TESTS$"$(: ")")"=x
env PROTECTED_TESTS$(: ${x#)})=x printenv PROTECTED_TESTS
env PROTECTED_TESTS${e:+$(: })}=x printenv PROTECTED_TESTS
export PROTECTED_TESTS$(: ${x#)})=x
export PROTECTED_TESTS${e:+$(: })}=x
: PROTECTED_TESTS; env PROTECTED_"TESTS"$(: ')')=x printenv PROTECTED_TESTS
: PROTECTED_TESTS; env PROTECTED_TEST\S${e:+'}'}=x printenv PROTECTED_TESTS
: PROTECTED_TESTS; export PROTECTED_"TESTS"$(: ')')=x
env PROTECTED_"TESTS"$(: ')')=x printenv PROTECTED_TESTS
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
: PROTECTED_TESTS; : PROTECTED_"TESTS"; true
printf '%s\n' PROTECTED_TESTS"$x-tail"=value
echo "${PROTECTED_TESTS:-a}" "$(echo ')')" '}'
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
  if [[ "$r" == 2$'\t'*"EXTRA_FAST_CMD sets "* ]]; then ok; else bad "refused (exit 2 naming a guard key): ${RL[i]}"; fi
done
guard_lines "$P/control.txt"
out="${GR[*]: -3}"
if (( GRC == 0 )) && [[ "${GR[${#GR[@]}-1]:-}" == "end ${#CL0[@]}" ]]; then ok; else bad "guard child read every control (exit $GRC)"; fi
for (( i = 0; i < ${#CL0[@]}; i++ )); do
  r=${GR[i]:-missing}; out="$r"
  if [[ "$r" == 0$'\t' ]]; then ok; else bad "control runs (guard exit 0): ${CL0[i]}"; fi
done

# ---- The property: double-quoted expansions, $"...", and ${ } and $( ) nested in each other ------------------------------
keys_out=$(bash -c 'MODE=fast LOGDIR=$1; . "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || exit 9
  printf "%s\n" "${AV_GUARD_KEYS[@]}" "${AV_STEP_HIDDEN_KEYS[@]}"' _ "$P" "$CORE" 2>&1)
krc=$?
KEYS=()
if (( krc == 0 )); then mapfile -t KEYS <<<"$keys_out"; fi
out=$keys_out
if (( krc == 0 && ${#KEYS[@]} >= 6 )); then ok; else bad "R10: the guard keys read from lib/verify/run.sh (exit $krc)"; fi

# Every pick takes RANDOM from the parent shell only, so GK_SEED replays it. EXPS are empty in the child (e, x, y unset,
# no positional parameters); the later ones hold a quoted or escaped delimiter. NEST holds ${ } in $( ) and the reverse,
# each holding the other's closing delimiter.
EXPS=('${e}' '$e' '$(:)' '`:`' '${e:-}' '$1' '$@'
  $'${e:+\'}\'}' '${e:+"}"}' '${e//x/\}}' $'$(: \')\')' '$(: ")")' '$(: \))' $'$(: \'(\')' $'${e:+\'{\'}'
  $'`: \'\\`\'`' '$(case x in x) : ;; esac)' '$(: $(: ")"))' $'$(: "$(: \')\')")')
NEST=('$(: ${x#)})' '${e:+$(: })}' '$(: ${x:+)})' '${e:+$(: ${y:+}})}' '$(: ${x#)} ${y#)})' '${e:-$(: ${x#)})}'
  '${e:+$(: })}${e}' '$(: ${e:+$(: ${x#)})})' '${e:+$(: ${y:+$(: })})}' $'$(: ${x#\')\'})' '${e:+$(: "}")}'
  '$(: "${x#)}")' '${e:+"$(: })"}')
pk() { PK=$(( RANDOM % $1 )); }
pick_exp() { pk "${#EXPS[@]}"; EX=${EXPS[PK]}; }
pick_nest() { pk "${#NEST[@]}"; NX=${NEST[PK]}; }
pick_any() { pk 3; if (( PK == 0 )); then pick_nest; EX=$NX; else pick_exp; fi; }
gen_line() {  # gen_line <key>: LN is a line that puts a double-quoted or nested spelling for <key> where bash assigns
  local k=$1 h t2
  pk 14
  case $PK in
    0) pick_any; LN="env $k\"$EX=x\" printenv $k" ;;
    1) pick_any; LN="env $k\$\"$EX=x\" printenv $k" ;;
    2) pick_any; LN="env $k\$\"$EX\"=x printenv $k" ;;
    3) pick_any; LN="export $k\"$EX=x\"" ;;
    4) pick_any; LN="export $k\$\"$EX\"=x" ;;
    5) pick_any; LN="$k\"$EX\"=x printenv $k" ;;
    6) pick_nest; LN="env $k$NX=x printenv $k" ;;
    7) pick_nest; LN="export $k$NX=x" ;;
    8) pick_nest; LN="env $k\"$NX=x\" printenv $k" ;;
    9) pick_nest; LN="env $k\$\"$NX\"=x printenv $k" ;;
    10) pick_exp; pick_nest; LN="env $k$EX$NX=x printenv $k" ;;
    11) pick_any; h=${k:0:5} t2=${k:5}; LN=": $k; env $h\"$t2\"$EX=x printenv $k" ;;
    12) pick_any; h=${k:0:5} t2=${k:5}; LN=": $k; export $h\"$t2\"$EX=x" ;;
    13) pick_any; LN="env \"$k$EX=x\" printenv $k" ;;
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
printf '# R10 property: seed %s, generated %d, skipped (bash cannot parse) %d, not set by bash %d, checked %d\n' \
  "$SEED" "${#LINES[@]}" "$skipped" "$unset_n" "$checked"
out="seed $SEED: generated ${#LINES[@]}, skipped $skipped, not set $unset_n"
if (( checked >= 200 )); then ok; else bad "R10: at least 200 checked lines (got $checked)"; fi

printf '%s\n' 'env PROTECTED_TESTS=x printenv PROTECTED_TESTS' 'true' > "$P/all"
cat "$P/lines" >> "$P/all"
guard_lines "$P/all"
want=$((checked + 2))
out="${GR[*]: -3}"
if (( GRC == 0 )) && [[ "${GR[${#GR[@]}-1]:-}" == "end $want" ]] && (( ${#GR[@]} == want + 1 )); then ok
else bad "R10: the guard child read every line (exit $GRC, wanted 'end $want')"; fi
out="${GR[0]:-}"
if [[ "${GR[0]:-}" == 2$'\t'*"EXTRA_FAST_CMD sets PROTECTED_TESTS"* ]]; then ok
else bad "R10 harness: env PROTECTED_TESTS=x is refused by the guard called directly"; fi
out="${GR[1]:-}"
if [[ "${GR[1]:-}" == 0$'\t' ]]; then ok; else bad "R10 harness: a plain 'true' passes the guard called directly"; fi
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
else bad "R10: every line that sets a guard key in bash is refused naming it ($nbad of $checked let through, seed $SEED)"; fi

# ---- Cost: a line over the cap is refused within a few seconds; one at the cap still runs ------------------------------
printf '%s\n' "echo $(printf 'PROTECTED_TESTS${%.0s' $(seq 1 600))" > "$P/long1"
printf '%s\n' "echo $(printf 'PROTECTED_TESTS"$(%.0s' $(seq 1 500))" > "$P/long2"
filler=$(printf 'a %.0s' $(seq 1 1900))
printf '%s\n' "true $filler" > "$P/atcap"
for f in long1 long2 atcap; do
  t0=$SECONDS
  guard_lines "$P/$f"
  dt=$((SECONDS - t0))
  out="${GR[0]:-} (${dt}s)"
  if (( dt < 5 )); then ok; else bad "cost: $f is decided within 5 s (took ${dt}s)"; fi
  case $f in
    atcap) if [[ "${GR[0]:-}" == 0$'\t' ]]; then ok; else bad "cost: a ${#filler}-byte benign line still runs"; fi ;;
    *) if [[ "${GR[0]:-}" == 2$'\t'* ]]; then ok; else bad "cost: $f (over the cap) is refused with exit 2"; fi ;;
  esac
done

finish
