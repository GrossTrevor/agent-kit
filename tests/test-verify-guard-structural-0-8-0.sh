#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and the lines' literal text: nothing expands here
# core-0-8-0-guard (B-90, B-96; review r3 of core-0-8-0-verify): the EXTRA_FAST_CMD guard's structural rule and its
# depth limit (requirements.md R1-R3, R5, R7-R9, R11; design.md §2-§3).
#   R11: review r3's 26 repro lines (f1-split, f2-brace, f3-bq-in-dq, f4-op-in-exp and f4-config-value), written out
#        below, each (a) checked to set its key in a child bash (env -i, a step that dumps its environment, e unset,
#        SUFFIX==x for the config-value lines), (b) refused by av_extra_fast_guard called directly, naming the key, and
#        (c) refused through $CORE/bin/agent-verify fast --all on scratch copies of both mocks (the r10 file's mkkit
#        harness), the step never running, SUFFIX==x in the scratch repo config for the config-value lines;
#   R1:  each guard key followed directly by each expansion start, plain and split, with no = on the line: refused;
#   R2:  $'..' and $".." with a confident end after a key refused; regex anchors ('^KEY$', "^KEY$") still run;
#   R3:  a key, + and an expansion, and a key, blanks and an expansion on an arithmetic line: refused;
#   R9:  the four new false refusals, pinned as refused; ADAPTER.md's paragraph and the guard's comment name the rule's
#        cap (1024), depth (32), the four examples and the script file;
#   R8:  controls that only read a key still run, directly and end to end (the step runs);
#   R5:  nesting past 32 levels is "no confident end" (unsure), never exit 139; the depth counter is never left raised;
#   R1 property: a seeded generator (GK_SEED, GK_LINES; the seed is printed on failure), every line bash sets a guard
#        key with is refused naming it; R5 property: seeded random nesting under 1,024 bytes exits 0 or 2;
#   R7 property: every line the guard on main refuses, the new guard refuses. Main's guard is
#        tests/fixtures/guard-main-config.sh, a frozen byte-for-byte copy of lib/verify/config.sh on main at c4730e0
#        (unchanged since 58390be, S1's review r2 round), sourced from a scratch core copy in $WORK, in its own child.
# The guard is called as the driver calls it: a child bash under set -uo pipefail that sources lib/verify/run.sh and
# config.sh, EXTRA_FAST_CMD=<line>; av_extra_fast_guard in a subshell. Needs no git history. Synthetic data only;
# nothing reaches the network. SHOW=1 prints each run.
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
SEED=${GK_SEED:-80096}
GEN=${GK_LINES:-600}
NGEN=${GK_NEST:-240}
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\necho "%s stub: $*" >> %q\nexit 0\n' "$t" "$WORK/stub-calls" > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done

# ---- Review r3's repro lines (R11), written out: <step> is the step, which records the guard keys it sees -------------
R3L=()
mapfile -t R3L <<'EOF'
env PROTECTED_"TESTS"$e$(: ')')=x <step>
env PROTECTED_"TESTS"$1$(: ')')=x <step>
env PROTECTED_"TESTS""$e"$(: ')')=x <step>
env PROTECTED_TEST\S$e${e:+'}'}=x <step>
export PROTECTED_"TESTS"$e$(: ')')=x; <step>
export SPEC'S_DIR'$*$(: ${x#)})${e:+$(: })}=x; <step>
true && export LOCAL_DB_'HOSTS'$"$e"$(: ")")$!=x; <step>
env PROTECTED_TESTS${e:+{}=x <step> }
env PROTECTED_TESTS"${e:+{}=x}" <step>
export PROTECTED_TESTS${e//={}+=x; <step> }
env PROTECTED_TESTS${e#{([}=x <step> }
env PROTECTED_TESTS$(: "`: ")"`")=x <step>; : `:`
env PROTECTED_TESTS$(: "`echo ")"`")=x <step>; echo `:`
env PROTECTED_TESTS${e:+"`: "}"`"}=x <step>; : `:`
env PROTECTED_TESTS${e:-=x} <step>
env PROTECTED_TESTS"${e:-=}"x <step>
env PROTECTED_TESTS$(echo =x) <step>
env PROTECTED_TESTS`echo =x` <step>
env PROTECTED_TESTS$'\075x' <step>
env PROTECTED_TESTS`: =/`${#+=x <step> }
export PROTECTED_TESTS+$e=x; <step>
export PROTECTED_TESTS+$()=x; <step>
((PROTECTED_TESTS $e = 1)); export PROTECTED_TESTS; <step>
((PROTECTED_TESTS+$e=1)); export PROTECTED_TESTS; <step>
env PROTECTED_TESTS$SUFFIX <step>
env PROTECTED_TESTS$(cat sfx.txt 2>/dev/null || echo =x) <step>
EOF
# Controls that only read a key (R2's anchors, R3's no-arithmetic line, R8's list): they run, and so does the step.
CTL=()
mapfile -t CTL <<'EOF'
grep -q '^BASE_BRANCH$' f || <step>
grep -q "^BASE_BRANCH$" f || <step>
echo PROTECTED_TESTS $e; <step>
echo "$SPECS_DIR/$x"; <step>
cp -r "$SPECS_DIR"/a b; <step>
echo SPECS_DIR/$x; <step>
echo BASE_BRANCH:$x; <step>
printf '%s\n' "${SPECS_DIR}${x}"; <step>
echo "SPECS_DIR is $SPECS_DIR"; <step>
: PROTECTED_TESTS; : PROTECTED_"TESTS"; <step>
EOF
key_of() {  # key_of <line>: KO is the guard key the line names once quote marks and backslashes are gone
  local t=${1//[\'\"\\]/} k; KO=""
  for k in "${ALLK[@]}"; do [[ "$t" == *"$k"* ]] && { KO=$k; return 0; }; done
}
cfgval() { [[ "$1" == *SUFFIX* || "$1" == *sfx.txt* ]]; }  # cfgval <line>: a config-value line (SUFFIX==x in the config)

# ---- Helpers (copied from tests/test-verify-guard-keys-b68-r10-0-8-0.sh) ----------------------------------------------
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

# ---- R11 and the controls through agent-verify fast --all, on one mock ---------------------------------------------------
run_mock() {
  local m=$1 d="$WORK/$1" l X KO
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
  refused() {  # refused <label> <key> <EXTRA_FAST_CMD> [<config line>...]
    local label=$1 key=$2; shift 2
    cfg "$@"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m structural: $label exits 2" 2
    has "$m structural: $label names $key" "EXTRA_FAST_CMD sets $key"
    absent "$m structural: $label never runs its step" "$O/extra.txt"
  }
  ran() {  # ran <label> <EXTRA_FAST_CMD>
    cfg "$2"
    clean_out
    at "$OUTER" "$AV" fast --all
    code "$m structural: $1 exits 0" 0
    envfile "$m structural: $1 runs its step, with no guard key" "$O/extra.txt" PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>'
  }
  X="$STEP $O/extra.txt"
  for l in "${R3L[@]}"; do
    key_of "$l"
    if cfgval "$l"; then refused "R11 $l" "$KO" "${l//"<step>"/"$X"}" 'SUFFIX==x'
    else refused "R11 $l" "$KO" "${l//"<step>"/"$X"}"; fi
  done
  for l in "${CTL[@]}"; do ran "control $l" "${l//"<step>"/"$X"}"; done
  cfg
  unset KIT_ADAPTER
}

run_mock web || bad "web: the end-to-end half ran (its setup failed)"
run_mock workspace || bad "workspace: the end-to-end half ran (its setup failed)"

# ---- The guard, called directly: one child per guard (the new one in $CORE, main's frozen one in a scratch core) ---------
P="$WORK/prop"; mkdir -p "$P/bin" "$P/cwd"
OLD="$WORK/oldcore"
mkdir -p "$OLD" && cp -R "$CORE/lib" "$OLD/lib" && cp "$FIXTURE" "$OLD/lib/verify/config.sh"
out="$OLD/lib/verify/config.sh"
if cmp -s "$FIXTURE" "$OLD/lib/verify/config.sh"; then ok; else bad "R7 harness: the scratch core holds main's frozen guard"; fi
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
guard_lines() {  # guard_lines <core> <file>: GR[] is "<exit>\t<output>" per line of <file>; GRC the child's exit
  local res
  res=$(env -i PATH="$PATH" HOME="$HOME" timeout 900 bash --norc --noprofile "$P/guard.sh" "$P" "$1" "$2" 2>&1 </dev/null)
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
  local v sfx=()
  cfgval "$1" && sfx=(SUFFIX==x)
  v=$(cd "$P/cwd" && env -i PATH="$P/bin:$PATH" HOME="$HOME" "${sfx[@]}" bash --norc --noprofile -c "$1" 2>/dev/null </dev/null)
  [[ $'\n'"$v" == *$'\n'"SET $2="* ]]
}
out="bash_sets on PROTECTED_TESTS=x step, MY_PROTECTED_TESTS=x step and echo PROTECTED_TESTS; step"
if bash_sets 'PROTECTED_TESTS=x step' PROTECTED_TESTS && ! bash_sets 'MY_PROTECTED_TESTS=x step' PROTECTED_TESTS \
  && ! bash_sets 'echo PROTECTED_TESTS; step' PROTECTED_TESTS; then ok
else bad "harness: the child bash tells a line that sets a key from one that doesn't"; fi

# The corpus: every line the direct checks read, with its kind. CORP[i] is the line, KIND[i] what it must give.
CORP=() KIND=()
add() { CORP+=("$2"); KIND+=("$1"); }  # add <kind> <line>

# R11 (a): every repro line sets its key in bash, so the list is a list of real gaps; (b) below.
for l in "${R3L[@]}"; do
  key_of "$l"; s=${l//"<step>"/step}
  out="$s"
  if [[ -n "$KO" ]] && bash_sets "$s" "$KO"; then ok; else bad "R11 harness: bash sets ${KO:-a guard key} on: $s"; fi
  add "R11|$KO" "$s"
done

# R1: each key directly followed by each expansion start, plain and split, no = on the line.
EXPS1=('${e}' '$(:)' '$e' '$1' '$@' '$*' '$#' '$?' '$$' '$!' '$-' '`:`')
spell() {  # spell <key> <form>: SP is <key> spelled plain, split by double or single quote marks, or with a backslash
  local k=$1
  case $2 in
    plain) SP=$k ;;
    dq) SP="${k%%_*}_\"${k#*_}\"" ;;
    sq) SP="${k:0:4}'${k:4}'" ;;
    bs) SP="${k:0:${#k}-1}\\${k: -1}" ;;
  esac
}
FORMS=(plain dq sq bs)
for k in "${ALLK[@]}"; do
  for f in "${FORMS[@]}"; do
    spell "$k" "$f"
    for x1 in "${EXPS1[@]}"; do add "R1|$k|$f" "echo $SP$x1"; done
  done
done
# R2, R3 and the four new false refusals (R9), each refused naming its key.
add 'R2|PROTECTED_TESTS' "env PROTECTED_TESTS\$'\\075x' step"
add 'R2|PROTECTED_TESTS' "env PROTECTED_TESTS\$''=x step"
# R2 on a split key: R1's conditions read the spelling in the line itself, so a key split by quote marks or a backslash
# and then $'..' with a confident end is refused too (bash sets the key on each; t alone reads PROTECTED_TESTS075=x).
add 'R2|PROTECTED_TESTS' "export PROTECTED_\"TESTS\"\$'\\075'=x; step"
add 'R2|PROTECTED_TESTS' "env PROTECTED_TEST\\S\$'\\075x' step"
add 'R2|BASE_BRANCH' "env BASE_B'RANCH'\$'\\x3dx' step"
add 'R3|PROTECTED_TESTS' 'export PROTECTED_TESTS+$e=x'
add 'R3|PROTECTED_TESTS' 'export PROTECTED_TESTS+$()=x'
add 'R3|PROTECTED_TESTS' 'export PROTECTED_TESTS+"$e"=x'
add 'R3|PROTECTED_TESTS' '((PROTECTED_TESTS $e = 1))'
FR=('grep "PROTECTED_TESTS$x" f' "printf '%s\\n' PROTECTED_TESTS\"\$x-tail\"=value" 'echo SPECS_DIR$1'
  "grep -q '^BASE_BRANCH\$' f && echo 'done'")
FRK=(PROTECTED_TESTS PROTECTED_TESTS SPECS_DIR BASE_BRANCH)
for i in "${!FR[@]}"; do add "FR|${FRK[i]}" "${FR[i]}"; done
for i in "${!CORP[@]}"; do  # R2's lines with a step: bash sets the key on each
  [[ "${KIND[i]}" == R2\|* && "${CORP[i]}" == *step* ]] || continue
  out="${CORP[i]}"
  if bash_sets "${CORP[i]}" "${KIND[i]#R2|}"; then ok; else bad "R2 harness: bash sets ${KIND[i]#R2|} on: ${CORP[i]}"; fi
done
# R8 (and R2's anchors, R3's control): the same controls as end to end, the step a plain word.
for l in "${CTL[@]}"; do add CTL "${l//"<step>"/step}"; done
for l in 'echo "$SPECS_DIR/$x"' 'cp -r "$SPECS_DIR"/a b' 'echo SPECS_DIR/$x' 'echo BASE_BRANCH:$x' \
  "printf '%s\\n' \"\${SPECS_DIR}\${x}\"" 'echo "SPECS_DIR is $SPECS_DIR"' ': PROTECTED_TESTS; : PROTECTED_"TESTS"' \
  "grep -q '^BASE_BRANCH\$' f || true" 'grep -q "^BASE_BRANCH$" f || true' 'echo PROTECTED_TESTS $e'; do
  add CTL "$l"
done

# R5: nesting past the depth limit is unsure: refused with an = after it, run without; never 139.
nest_br() { NB=""; local i; for (( i = 0; i < $1; i++ )); do NB+='${e:-'; done; for (( i = 0; i < $1; i++ )); do NB+='}'; done; }
nest_dq() {  # nest_dq <n>: ND is <n> balanced nested "$( )"
  local i; ND=""
  for (( i = 1; i < $1; i++ )); do ND+='"$(: '; done
  ND+='"$(:)"'
  for (( i = 1; i < $1; i++ )); do ND+=')"'; done
}
rep() { RP=""; local i; for (( i = 0; i < $2; i++ )); do RP+=$1; done; }  # rep <text> <n>: RP is <text> <n> times
nest_br 33; add 'X|0|33 nested ${ after $SPECS_DIR, no =' "echo \$SPECS_DIR$NB"
add 'X|2|33 nested ${ after $SPECS_DIR, then =x' "echo \$SPECS_DIR$NB=x"
nest_dq 33; add 'X|0|33 nested "$( after $SPECS_DIR, no =' "echo \$SPECS_DIR$ND"
add 'X|2|33 nested "$( after $SPECS_DIR, then =x' "echo \$SPECS_DIR$ND=x"
rep '${' 500; add 'X|02|500 nested ${ after $SPECS_DIR' "echo \$SPECS_DIR$RP"
rep '$(' 500; add 'X|02|500 nested $( after $SPECS_DIR' "echo \$SPECS_DIR$RP"
nest_br 33; add 'X|0|the counter is not left raised: $SPECS_DIR${e}x=1, then $PROTECTED_TESTS and 33 nested ${' \
  "echo \$SPECS_DIR\${e}x=1; echo \$PROTECTED_TESTS$NB"

# ---- The generators. Every pick takes RANDOM from this shell only, so GK_SEED replays it. -----------------------------
# R1 property: a key, optional split quote marks or a backslash, 0 to 2 simple expansions, then any expansion (a quoted
# delimiter, a bare {, a backquote inside "...", an = from a value) and =x. e, x and y are unset; no positional parameters.
SIMPLE=('$e' '$1' '"$e"' '$"$e"' '$*')
ANYX=('${e}' '$e' '$(:)' '`:`' '${e:-}' '$1' '$@' '$*' $'${e:+\'}\'}' '${e:+"}"}' '${e//x/\}}' $'$(: \')\')'
  '$(: ")")' '$(: \))' $'$(: \'(\')' $'${e:+\'{\'}' '$(: ${x#)})' '${e:+$(: })}' '${e:+{}' '${e#{([}' '${e//={}'
  '$(: "`: ")"`")' '${e:+"`: "}"`"}' '"${e:+{}"' '$(echo =)' '`echo =`' '${e:-=}' $'$\'\\075\'' $'$\'\''
  '$"$e"' '"$e"' '$"$(: ")")"' '"$(: \))"' $'$\'\\x3d\'')
pk() { PK=$(( RANDOM % $1 )); }
gen_line() {  # gen_line <key>: LN is a line that may set <key> in bash
  local k=$1 body="" n j
  pk 4; spell "$k" "${FORMS[PK]}"; body=$SP
  pk 3; n=$PK
  for (( j = 0; j < n; j++ )); do pk "${#SIMPLE[@]}"; body+=${SIMPLE[PK]}; done
  pk "${#ANYX[@]}"; body+="${ANYX[PK]}=x"
  pk 5
  case $PK in
    0) LN="env $body step" ;;
    1) LN="export $body; step" ;;
    2) LN="true && export $body; step" ;;
    3) LN=": $k; env $body step" ;;
    4) LN="export ${body/"$SP"/"$SP+"}; step" ;;  # R3: a + between the key and the expansions
  esac
}
# R5 property: random runs of expansion starts, closers, quote marks and = after a key, cut to at most 1,024 bytes.
NPRE=('echo $SPECS_DIR' 'echo SPECS_DIR' 'env PROTECTED_TESTS' 'echo $PROTECTED_TESTS"' ': ${BASE_BRANCH' 'echo $LOCAL_DB_HOSTS$')
NTOK=('${' '$(' '"$(' '"' '}' ')' 'e:-' ': ' "'" '`' '=x' ' ' '$"' "\$'" "\\" 'x' '${e:-' '$("')
nest_line() {
  local n j
  pk "${#NPRE[@]}"; LN=${NPRE[PK]}
  pk 420; n=$((PK + 1))
  for (( j = 0; j < n; j++ )); do pk "${#NTOK[@]}"; LN+=${NTOK[PK]}; done
  LN=${LN:0:1024}
}

RANDOM=$SEED
gen_set=0 gen_unset=0
for (( i = 0; i < GEN; i++ )); do
  k=${ALLK[i % ${#ALLK[@]}]}
  gen_line "$k"
  if bash_sets "$LN" "$k"; then add "GEN|$k" "$LN"; gen_set=$((gen_set + 1))
  else add GENX "$LN"; gen_unset=$((gen_unset + 1)); fi
done
for (( i = 0; i < NGEN; i++ )); do nest_line; add NEST "$LN"; done
printf '# R1 property: seed %s, generated %d, set by bash %d, not set %d; R5 property: %d nesting lines\n' \
  "$SEED" "$GEN" "$gen_set" "$gen_unset" "$NGEN"
out="seed $SEED (GK_SEED=$SEED GK_LINES=$GEN replays it): set $gen_set, not set $gen_unset"
if (( gen_set >= 200 )); then ok; else bad "R1 property: at least 200 generated lines that bash sets a key with (got $gen_set)"; fi

# R7's extra corpus: the refuse and control lists of the r9 and r10 files, copied.
OLDL=()
mapfile -t OLDL <<'EOF'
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
: PROTECTED_TESTS; : PROTECTED_"TESTS"; true
echo "${PROTECTED_TESTS:-a}" "$(echo ')')" '}'
EOF
for l in "${OLDL[@]}"; do add OLD "$l"; done

# ---- Both guards over the whole corpus ------------------------------------------------------------------------------
printf '%s\n' "${CORP[@]}" > "$P/corpus"
N=${#CORP[@]}
guard_lines "$CORE" "$P/corpus"; NEWR=("${GR[@]}"); NEWC=$GRC
out="${NEWR[*]: -3}"
if (( NEWC == 0 )) && [[ "${NEWR[N]:-}" == "end $N" ]]; then ok; else bad "the new guard's child read every line (exit $NEWC, wanted 'end $N')"; fi
guard_lines "$OLD" "$P/corpus"; OLDR=("${GR[@]}"); OLDC=$GRC
out="${OLDR[*]: -3}"
if (( OLDC == 0 )) && [[ "${OLDR[N]:-}" == "end $N" ]]; then ok; else bad "main's guard's child read every line (exit $OLDC, wanted 'end $N')"; fi

declare -A AGG_N=() AGG_BAD=() AGG_SHOW=()
agg() {  # agg <group> <good 0|1> <line> <result>: one check per group, listing the first lines that failed it
  AGG_N[$1]=$(( ${AGG_N[$1]:-0} + 1 ))
  if (( ! $2 )); then
    AGG_BAD[$1]=$(( ${AGG_BAD[$1]:-0} + 1 ))
    (( ${AGG_BAD[$1]} <= 12 )) && AGG_SHOW[$1]+="  $3   -> guard: ${4%%$'\t'*} ${4#*$'\t'}"$'\n'
  fi
  return 0
}
refuses() { [[ "$1" == 2$'\t'*"EXTRA_FAST_CMD sets $2:"* ]]; }  # refuses <result> <key>
r7_bad=0 r7_show="" odd=0 odd_show=""
for (( i = 0; i < N; i++ )); do
  l=${CORP[i]} kd=${KIND[i]} r=${NEWR[i]:-missing} ro=${OLDR[i]:-missing}
  # R7: old 2 => new 2, on every line
  if [[ "$ro" == 2$'\t'* && "$r" != 2$'\t'* ]]; then
    r7_bad=$((r7_bad + 1)); (( r7_bad <= 25 )) && r7_show+="  [$kd] $l   -> main: ${ro%%$'\t'*}, new: ${r%%$'\t'*}"$'\n'
  fi
  # R5: exit 0 or 2 only, on every line
  if [[ "$r" != 0$'\t'* && "$r" != 2$'\t'* ]]; then
    odd=$((odd + 1)); (( odd <= 12 )) && odd_show+="  [$kd] ${l:0:120}   -> ${r%%$'\t'*}"$'\n'
  fi
  case $kd in
    R11\|*|R2\|*|R3\|*|FR\|*)
      k=${kd#*|} out="$r"
      if refuses "$r" "$k"; then ok; else bad "${kd%%|*}: refused directly (exit 2 naming $k): $l"; fi ;;
    CTL)
      out="$r"
      if [[ "$r" == 0$'\t' ]]; then ok; else bad "R8: a control still runs (guard exit 0): $l"; fi ;;
    R1\|*)
      k=${kd#R1|}; k=${k%|*}
      if refuses "$r" "$k"; then agg "${kd}" 1 "$l" "$r"; else agg "${kd}" 0 "$l" "$r"; fi ;;
    GEN\|*)
      if refuses "$r" "${kd#GEN|}"; then agg GEN 1 "$l" "$r"; else agg GEN 0 "$l" "$r"; fi ;;
    NEST)
      if [[ "$r" == [02]$'\t'* ]]; then agg NEST 1 "$l" "$r"; else agg NEST 0 "${l:0:120}" "$r"; fi ;;
    X\|*)
      want=${kd#X|}; want=${want%%|*} label=${kd#X|*|} got=${r%%$'\t'*} out="$r"
      if [[ "$want" == *"$got"* && ( "$got" == 0 || "$got" == 2 ) ]]; then ok
      else bad "R5: $label gives ${want/02/0 or 2} (got $got)"; fi ;;
  esac
done
for g in "${!AGG_N[@]}"; do
  n=${AGG_N[$g]} b=${AGG_BAD[$g]:-0}
  case $g in
    R1\|*) what="R1: ${g#R1|} directly followed by each expansion start, no = on the line, is refused naming it" ;;
    GEN) what="R1 property: every generated line that sets a guard key in bash is refused naming it (seed $SEED, GK_SEED=$SEED GK_LINES=$GEN replays it)" ;;
    NEST) what="R5 property: random nesting under 1,024 bytes exits 0 or 2 (seed $SEED, GK_SEED=$SEED GK_NEST=$NGEN replays it)" ;;
  esac
  out="first lines that failed it:"$'\n'"${AGG_SHOW[$g]:-}"
  if (( b == 0 )); then ok; else bad "$what ($b of $n failed)"; fi
done
out="seed $SEED (GK_SEED=$SEED GK_LINES=$GEN GK_NEST=$NGEN replays it); first lines main's guard refuses and the new one doesn't:"$'\n'"$r7_show"
if (( r7_bad == 0 )); then ok; else bad "R7 property: every line main's guard refuses, the new guard refuses ($r7_bad of $N let through)"; fi
out="first lines:"$'\n'"$odd_show"
if (( odd == 0 )); then ok; else bad "R5: the guard exits 0 or 2 on every line, never 139 ($odd of $N did not)"; fi

# ---- R5: the scanners past the depth limit, and the counter after they return ----------------------------------------
nest_br 40; B40=$NB; nest_br 30; B30=$NB; nest_dq 40; D40=$ND
dres=$(env -i PATH="$PATH" HOME="$HOME" timeout 60 bash --norc --noprofile -c '
  set -uo pipefail
  MODE=fast LOGDIR=$1
  . "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || { echo "cannot source"; exit 9; }
  ulimit -c 0 2>/dev/null || true
  av_guard_end "$3"; r1=$?; g1=${AV_GD:-0}
  av_guard_dq "$4"; r2=$?; g2=${AV_GD:-0}
  av_guard_end "$5"; r3=$?; g3=${AV_GD:-0}
  av_guard_end "\${e}"; r4=$?; g4=${AV_GD:-0}
  echo "end40=$r1 gd=$g1 dq40=$r2 gd=$g2 end30=$r3 gd=$g3 shallow=$r4 gd=$g4"' _ "$P" "$CORE" "$B40" "$D40" "$B30" 2>&1 </dev/null)
drc=$?
out="$dres (child exit $drc)"
if (( drc == 0 )); then ok; else bad "R5: the scanners return on 40-deep input (child exit $drc)"; fi
if [[ "$dres" == *"end40=1 "* ]]; then ok; else bad "R5: av_guard_end on 40 nested \${ has no confident end (returns 1)"; fi
if [[ "$dres" == *"dq40=1 "* ]]; then ok; else bad "R5: av_guard_dq on 40 nested \"\$( has no confident end (returns 1)"; fi
if [[ "$dres" == *"end30=0 "* ]]; then ok; else bad "R5: av_guard_end on 30 nested \${ still finds its end (returns 0)"; fi
if [[ "$dres" == *"shallow=0 "* ]]; then ok; else bad "R5: after a deep scan, av_guard_end still reads \${e} (returns 0)"; fi
gds=$(grep -o 'gd=[^ ]*' <<<"$dres" | sort -u | tr '\n' ' ')
if [[ "$gds" == "gd=0 " ]]; then ok; else bad "R5: \${AV_GD:-0} is 0 after av_guard_end and av_guard_dq return (got: ${gds:-none})"; fi

# ---- R9: ADAPTER.md's EXTRA_FAST_CMD bullet and the guard's comment -------------------------------------------------------
flat() {  # flat <text>: FL is <text> with newlines, # and runs of blanks each one space
  local s=$1
  s=${s//$'\n'/ }; s=${s//$'\t'/ }; s=${s//#/ }
  while [[ "$s" == *'  '* ]]; do s=${s//'  '/ }; done
  FL=$s
}
ad="" inb=0
mapfile -t AD < "$CORE/ADAPTER.md"
for l in "${AD[@]}"; do
  [[ "$l" == "- A repo's own \`EXTRA_FAST_CMD\` that sets a guard key"* ]] && inb=1
  (( inb )) && ad+="$l"$'\n'
  [[ "$l" == "- A kit mode's script gets no guard key." ]] && (( inb )) && break
done
gc="" inb=0
mapfile -t GCL < "$CORE/lib/verify/config.sh"
for l in "${GCL[@]}"; do
  if (( inb == 0 )); then
    [[ "$l" == "av_extra_fast_guard() {"* ]] || continue
    inb=1; gc+="${l#*\{}"$'\n'; continue
  fi
  [[ "$l" =~ ^[[:space:]]*# ]] || break
  gc+="$l"$'\n'
done
out="ADAPTER.md: ${#ad} bytes; config.sh comment: ${#gc} bytes"
if [[ -n "$ad" && "$ad" == *"- A kit mode's script gets no guard key."* && -n "$gc" ]]; then ok
else bad "R9 harness: found ADAPTER.md's EXTRA_FAST_CMD bullet and av_extra_fast_guard's comment"; fi
for doc in adapter comment; do
  if [[ "$doc" == adapter ]]; then flat "$ad"; else flat "$gc"; fi
  out="$FL"
  for want in 1024 32 'script file' "${FR[@]}"; do
    if [[ "$FL" == *"$want"* ]]; then ok; else bad "R9: the $doc names $want"; fi
  done
done
flat "$ad"; out="$FL"
if [[ "$FL" != *4096* ]]; then ok; else bad "R9: ADAPTER.md's EXTRA_FAST_CMD bullet no longer says 4096"; fi

finish
