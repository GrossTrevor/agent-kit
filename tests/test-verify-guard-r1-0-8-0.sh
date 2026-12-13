#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and the lines' literal text: nothing expands here
# core-0-8-0-guard, review r1's three confirmed findings (docs/specs/core-0-8-0-guard/review.md), each a tightening:
#   F1 (R2, D-1 A): a key split with $'..' or $".." between its letters (env PROTECTED_$'TESTS'$'\075'x <step>) is
#        refused. Each line is checked to set its key in a child bash, refused by av_extra_fast_guard called directly,
#        and refused through $CORE/bin/agent-verify fast --all on scratch copies of both mocks, the step never running;
#   F2 (R7): past the depth limit (33 and 40 nested ${e:- ... }), a brace expansion after the key ({a,b}, {1..3}) is
#        refused as main's guard (tests/fixtures/guard-main-config.sh) refuses it, directly and end to end; the R5
#        controls (the same nesting without a brace expansion or an =, ++, --) still run;
#   F3 (R5): AV_GD in the caller's environment (32, bogus) changes nothing: the same lines are refused and the same
#        controls run, directly and end to end.
# The guard is called as the driver calls it (the structural test file's harness, copied): a child bash under
# set -uo pipefail that sources lib/verify/run.sh and config.sh, EXTRA_FAST_CMD=<line>; av_extra_fast_guard in a
# subshell. Needs no git history. Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
GUARD4=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS)
NEW2=(VENDORED_PATHS IDENTIFIER_PATTERNS)
ALLK=("${GUARD4[@]}" "${NEW2[@]}")
unset "${GUARD4[@]}" "${NEW2[@]}" GK_SENTINEL GK_OK AV_GUARD_INHERITED SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX E2E_CMD E2E_FRAMEWORK E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE VALUE_EXCLUDE \
  CORE_HOME KIT_DIR ROOT LOGDIR MODE VERBOSE AV_KIT_MODE AV_MODE MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG \
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH e s x y SUFFIX AV_GD
AV="$CORE/bin/agent-verify"
FIXTURE="$CORE/tests/fixtures/guard-main-config.sh"
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\necho "%s stub: $*" >> %q\nexit 0\n' "$t" "$WORK/stub-calls" > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done

rep() { RP=""; local i; for (( i = 0; i < $2; i++ )); do RP+=$1; done; }  # rep <text> <n>: RP is <text> <n> times

# ---- The lines -----------------------------------------------------------------------------------------------------------
# F1: a key split by $'..' or $".." between its letters; <step> is the step, which records the guard keys it sees.
F1L=()
mapfile -t F1L <<'EOF'
env PROTECTED_$'TESTS'$'\075'x <step>
env PROTECTED_$"TESTS"$'\075'x <step>
env PROTECTED_$'TESTS'=x <step>
env SPECS_$'DIR'$'\075'x <step>
env BASE_$"BRANCH"$'\075'x <step>
export LOCAL_DB_$'HOSTS'$'\075'x; <step>
env PROTECTED_T$'ESTS'$'\075'x <step>
env PROTECTED_$'TESTS'$"="x <step>
EOF
# F1 controls: the lines that were already refused (a plain double-quote split) stay refused; plain reads still run.
F1K=()
mapfile -t F1K <<'EOF'
env PROTECTED_"TESTS"$'\075'x <step>
env PROTECTED_TESTS$'\075x' <step>
EOF
CTL=()
mapfile -t CTL <<'EOF'
grep -q '^BASE_BRANCH$' f || <step>
grep -q "^BASE_BRANCH$" f || <step>
echo PROTECTED_$'TESTS'; <step>
echo "$SPECS_DIR/$x"; <step>
: PROTECTED_TESTS; : PROTECTED_"TESTS"; <step>
EOF
# F2: past the depth limit a brace expansion after the key; the key is read after $, so R1 does not see it.
nest_open() { rep '${e:-' "$1"; NO=$RP; rep '}' "$1"; NC=$RP; }
F2L=() F2C=()
for n in 33 40; do
  nest_open "$n"
  F2L+=("echo \$SPECS_DIR$NO'{'$NC{a,b}; <step>")
  F2L+=("echo \$SPECS_DIR$NO'{'$NC{1..3}; <step>")
  F2L+=("echo \$BASE_BRANCH\$'x'$NO'{'$NC{a,b}; <step>")
  # R5 controls: the same nesting with no brace expansion and no = or ++ or --
  F2C+=("echo \$SPECS_DIR$NO'x'$NC; <step>")
  F2C+=("echo \$SPECS_DIR$NO'{'$NC; <step>")
  F2C+=("echo \$SPECS_DIR$NO'{x}'$NC; <step>")
done
nest_open 31
F2L+=("echo \$SPECS_DIR$NO'{'$NC{a,b}; <step>")  # inside the limit: refused already, still
# F3: lines the guard refuses with no AV_GD in the environment, and controls that run without it
F3L=()
mapfile -t F3L <<'EOF'
env PROTECTED_TESTS$'\075x' <step>
env PROTECTED_$'TESTS'$'\075'x <step>
env PROTECTED_"TESTS"$e$(: ')')=x <step>
export PROTECTED_TESTS+$e=x; <step>
EOF
F3V=(32 bogus 99 -5)

KEYSPELL=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS)
key_of2() {  # key_of2 <line>: KO is the guard key a line of F1 or F3 names: its letters, quote marks and $'..' dropped
  local t=$1 k; KO=""
  t=${t//\$\'/}; t=${t//\$\"/}; t=${t//[\'\"\\]/}
  for k in "${KEYSPELL[@]}"; do [[ "$t" == *"$k"* ]] && { KO=$k; return 0; }; done
}

# ---- Helpers (copied from tests/test-verify-guard-structural-0-8-0.sh) ----------------------------------------------------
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

# ---- End to end through agent-verify fast --all, on one mock -----------------------------------------------------------
run_mock() {
  local m=$1 d="$WORK/$1" l X KO v
  mkkit "$m" "$d" || { bad "$m: the scratch kit was built"; return 0; }
  export KIT_ADAPTER="$d/kit/adapter.conf"
  O="$d/out"
  local STEP="$d/gk-step.sh" OUTER CFG
  if [[ "$m" == web ]]; then
    OUTER="$d/repo"; CFG="$OUTER/.kit/mock.conf"
    new_git "$OUTER" trunk || return 2
    mkdir -p "$OUTER/.kit" || return 2
  else
    OUTER="$d/ws"; CFG="$OUTER/.wskit/kit.conf"
    mkdir -p "$OUTER/.wskit" || return 2
    new_git "$OUTER/src/one" trunk || return 2
  fi
  cfg() {
    local extra=${1:-"$STEP $O/extra.txt"}; shift || true
    printf '%s\n' 'VENDORED_PATHS=a.test.js' 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+' 'PROTECTED_TESTS=checks/*' \
      'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'LOCAL_DB_HOSTS=db.invalid' 'GK_SENTINEL=kept' \
      "EXTRA_FAST_CMD=$extra" "E2E_CMD=$STEP $O/e2e.txt" "$@" > "$CFG"
  }
  refused() {  # refused <label> <key or ""> <env prefix or ""> <EXTRA_FAST_CMD>
    local label=$1 key=$2 envp=$3 line=$4
    cfg "$line"
    clean_out
    if [[ -n "$envp" ]]; then at "$OUTER" env "$envp" "$AV" fast --all; else at "$OUTER" "$AV" fast --all; fi
    code "$m r1: $label exits 2" 2
    [[ -z "$key" ]] || has "$m r1: $label names $key" "EXTRA_FAST_CMD sets $key"
    absent "$m r1: $label never runs its step" "$O/extra.txt"
  }
  ran() {  # ran <label> <env prefix or ""> <EXTRA_FAST_CMD>
    local label=$1 envp=$2 line=$3
    cfg "$line"
    clean_out
    if [[ -n "$envp" ]]; then at "$OUTER" env "$envp" "$AV" fast --all; else at "$OUTER" "$AV" fast --all; fi
    code "$m r1: $label exits 0" 0
    envfile "$m r1: $label runs its step, with no guard key" "$O/extra.txt" PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>'
  }
  X="$STEP $O/extra.txt"
  for l in "${F1L[@]}" "${F1K[@]}"; do
    key_of2 "$l"
    refused "F1 $l" "$KO" "" "${l//"<step>"/"$X"}"
  done
  for l in "${F2L[@]}"; do refused "F2 ${l:0:60}...(${#l} bytes)" "" "" "${l//"<step>"/"$X"}"; done
  for l in "${F2C[@]}"; do ran "R5 control ${l:0:60}...(${#l} bytes)" "" "${l//"<step>"/"$X"}"; done
  for l in "${CTL[@]}"; do ran "control $l" "" "${l//"<step>"/"$X"}"; done
  for v in "${F3V[@]}"; do
    for l in "${F3L[@]}"; do
      key_of2 "$l"
      refused "F3 AV_GD=$v: $l" "$KO" "AV_GD=$v" "${l//"<step>"/"$X"}"
    done
    for l in "${CTL[@]}" "${F2C[@]:0:2}"; do ran "F3 AV_GD=$v control ${l:0:60}" "AV_GD=$v" "${l//"<step>"/"$X"}"; done
  done
  cfg
  unset KIT_ADAPTER
}
run_mock web || bad "web: the end-to-end half ran (its setup failed)"
run_mock workspace || bad "workspace: the end-to-end half ran (its setup failed)"

# ---- The guard, called directly: one child per guard (the new one in $CORE, main's frozen one in a scratch core) -----------
P="$WORK/prop"; mkdir -p "$P/bin" "$P/cwd"
OLD="$WORK/oldcore"
mkdir -p "$OLD" && cp -R "$CORE/lib" "$OLD/lib" && cp "$FIXTURE" "$OLD/lib/verify/config.sh"
out="$OLD/lib/verify/config.sh"
if cmp -s "$FIXTURE" "$OLD/lib/verify/config.sh"; then ok; else bad "harness: the scratch core holds main's frozen guard"; fi
cat > "$P/guard.sh" <<'EOF'
#!/usr/bin/env bash
# guard.sh <logdir> <core> <lines>: "<exit>\t<output>" per line, then "end <n>"
set -uo pipefail
MODE=fast LOGDIR=$1
. "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || { echo "cannot source"; exit 9; }
ulimit -c 0 2>/dev/null || true
n=0
while IFS= read -r l || [[ -n "$l" ]]; do
  o=$(EXTRA_FAST_CMD=$l; av_extra_fast_guard 2>&1); r=$?
  o=${o//$'\n'/ }
  printf '%s\t%s\n' "$r" "$o"
  n=$((n + 1))
done < "$3"
echo "end $n"
EOF
guard_lines() {  # guard_lines <core> <file> [<AV_GD value>]: GR[] is "<exit>\t<output>" per line of <file>; GRC the child's exit
  local res gd=()
  [[ $# -ge 3 ]] && gd=(AV_GD="$3")
  res=$(env -i PATH="$PATH" HOME="$HOME" "${gd[@]}" timeout 900 bash --norc --noprofile "$P/guard.sh" "$P" "$1" "$2" 2>&1 </dev/null)
  GRC=$?
  mapfile -t GR <<<"$res"
}
# The step a child bash runs: it prints each guard key in its environment.
{
  printf '%s\n' '#!/usr/bin/env bash'
  printf 'for k in %s; do\n' "${ALLK[*]}"
  printf '%s\n' '  [[ -z "${!k+x}" ]] || printf "SET %s=%s\n" "$k" "${!k}"' 'done'
} > "$P/bin/step"
chmod 755 "$P/bin/step"
bash_sets() {  # bash_sets <line> <key>: 0 when bash, running the line (step on PATH, e unset), puts <key> in step's environment
  local v
  v=$(cd "$P/cwd" && env -i PATH="$P/bin:$PATH" HOME="$HOME" bash --norc --noprofile -c "$1" 2>/dev/null </dev/null)
  [[ $'\n'"$v" == *$'\n'"SET $2="* ]]
}
out="bash_sets on PROTECTED_TESTS=x step, MY_PROTECTED_TESTS=x step and echo PROTECTED_TESTS; step"
if bash_sets 'PROTECTED_TESTS=x step' PROTECTED_TESTS && ! bash_sets 'MY_PROTECTED_TESTS=x step' PROTECTED_TESTS \
  && ! bash_sets 'echo PROTECTED_TESTS; step' PROTECTED_TESTS; then ok
else bad "harness: the child bash tells a line that sets a key from one that doesn't"; fi

# F1 (a): each line really sets its key in bash
for l in "${F1L[@]}" "${F1K[@]}"; do
  key_of2 "$l"; s=${l//"<step>"/step}
  out="$s"
  if [[ -n "$KO" ]] && bash_sets "$s" "$KO"; then ok; else bad "F1 harness: bash sets ${KO:-a guard key} on: $s"; fi
done

# The corpus: every line, with the kind it must give. CORP[i] is the line, KIND[i] "R<key>", "RUN" or "BRACE".
CORP=() KIND=()
add() { CORP+=("$2"); KIND+=("$1"); }  # add <kind> <line>
for l in "${F1L[@]}" "${F1K[@]}"; do key_of2 "$l"; add "KEY|$KO" "${l//"<step>"/step}"; done
for l in "${F2L[@]}"; do add "BRACE" "${l//"<step>"/step}"; done
for l in "${F2C[@]}" "${CTL[@]}"; do add RUN "${l//"<step>"/step}"; done
printf '%s\n' "${CORP[@]}" > "$P/corpus"
N=${#CORP[@]}
guard_lines "$CORE" "$P/corpus"; NEWR=("${GR[@]}"); NEWC=$GRC
out="${NEWR[*]: -3}"
if (( NEWC == 0 )) && [[ "${NEWR[N]:-}" == "end $N" ]]; then ok; else bad "the new guard's child read every line (exit $NEWC, wanted 'end $N')"; fi
guard_lines "$OLD" "$P/corpus"; OLDR=("${GR[@]}"); OLDC=$GRC
out="${OLDR[*]: -3}"
if (( OLDC == 0 )) && [[ "${OLDR[N]:-}" == "end $N" ]]; then ok; else bad "main's guard's child read every line (exit $OLDC, wanted 'end $N')"; fi
refuses() { [[ "$1" == 2$'\t'*"EXTRA_FAST_CMD sets $2:"* ]]; }  # refuses <result> <key>
for (( i = 0; i < N; i++ )); do
  l=${CORP[i]} kd=${KIND[i]} r=${NEWR[i]:-missing} ro=${OLDR[i]:-missing}
  out="$r"
  case $kd in
    KEY\|*) k=${kd#KEY|}
      if refuses "$r" "$k"; then ok; else bad "F1: refused directly (exit 2 naming $k): $l"; fi ;;
    BRACE)
      if [[ "$r" == 2$'\t'* ]]; then ok; else bad "F2: refused directly (exit 2): ${l:0:80}...(${#l} bytes)"; fi
      # R7: where main's guard refuses, the new guard does
      if [[ "$ro" == 2$'\t'* && "$r" != 2$'\t'* ]]; then bad "F2 R7: main refuses, the new guard doesn't: ${l:0:80}"; else ok; fi ;;
    RUN)
      if [[ "$r" == 0$'\t' ]]; then ok; else bad "R5/R8: a control still runs (guard exit 0): ${l:0:80}...(${#l} bytes)"; fi ;;
  esac
done
# the 33-deep brace line: main refuses it (so the check above is R7's, not vacuous)
out="${OLDR[N - 1]:-}"
bl=0
for (( i = 0; i < N; i++ )); do
  [[ "${KIND[i]}" == BRACE && "${CORP[i]}" == "echo \$SPECS_DIR\${e:-"* && "${OLDR[i]:-}" == 2$'\t'* ]] && bl=1
done
if (( bl )); then ok; else bad "F2 harness: main's guard refuses at least one of the 33-deep brace lines"; fi

# F3, direct: an inherited AV_GD changes nothing
printf '%s\n' "${F3L[@]//"<step>"/step}" > "$P/f3"
F3N=${#F3L[@]}
printf '%s\n' "${CTL[@]//"<step>"/step}" "${F2C[0]//"<step>"/step}" > "$P/f3c"
F3CN=$(( ${#CTL[@]} + 1 ))
guard_lines "$CORE" "$P/f3"; F3BASE=("${GR[@]}")
guard_lines "$CORE" "$P/f3c"; F3CBASE=("${GR[@]}")
for v in "${F3V[@]}"; do
  guard_lines "$CORE" "$P/f3" "$v"; R=("${GR[@]}"); rc=$GRC
  out="AV_GD=$v: ${R[*]: -3}"
  if (( rc == 0 )) && [[ "${R[F3N]:-}" == "end $F3N" ]]; then ok; else bad "F3 AV_GD=$v: the guard's child read every line (exit $rc)"; fi
  for (( i = 0; i < F3N; i++ )); do
    out="${R[i]:-missing}"
    if [[ "${R[i]:-}" == "${F3BASE[i]}" && "${R[i]:-}" == 2$'\t'* ]]; then ok
    else bad "F3 AV_GD=$v: ${F3L[i]//"<step>"/step} is refused as without AV_GD (got ${R[i]%%$'\t'*})"; fi
  done
  guard_lines "$CORE" "$P/f3c" "$v"; R=("${GR[@]}"); rc=$GRC
  out="AV_GD=$v: ${R[*]: -3}"
  if (( rc == 0 )) && [[ "${R[F3CN]:-}" == "end $F3CN" ]]; then ok; else bad "F3 AV_GD=$v: the guard's child read every control (exit $rc)"; fi
  for (( i = 0; i < F3CN; i++ )); do
    out="${R[i]:-missing}"
    if [[ "${R[i]:-}" == "${F3CBASE[i]}" && "${R[i]:-}" == 0$'\t' ]]; then ok
    else bad "F3 AV_GD=$v: control $i runs as without AV_GD (got ${R[i]%%$'\t'*})"; fi
  done
done

finish
