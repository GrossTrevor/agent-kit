#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and the lines' literal text: nothing expands here
# shellcheck disable=SC2030,SC2031  # each mock's subshell counts its own checks and hands them over in a file
# core-0-9-1 (B-119, B-120, B-121, B-112, B-115): the EXTRA_FAST_CMD guard's holes in 0.9.0 (requirements.md R1-R4, R6,
# R8-R10; the property half is tests/test-verify-guard-property-0-9-1.sh).
#   SETS: lines with which bash sets a guard key. For all six guard keys, spelled plain and split, each is (a) shown to
#        set the key in a child bash (env -i, a step that reports its environment), then (b) refused, naming the key, by
#        av_extra_fast_guard called directly. Plain and split, it is also (c) refused through
#        $CORE/bin/agent-verify fast --all on scratch copies of both mocks, the step never running.
#        (d) R6: the same lines with 33 levels of empty nesting right after the key: they still set it, and are refused.
#   NOSET: lines that set NOTHING and are refused all the same, so (a) can't be asked of them: B-112's (R4: the split key
#        must be read as the plain one is), the declarations bash itself rejects (R3), and R10's false refusals, which
#        0.9.0's guard (tests/fixtures/guard-0-9-0-config.sh) runs.
#   RUNS: R9's controls run, directly and end to end, and the step is shown to have run with no guard key.
#   COST: R8's shapes at the 1,024-byte cap give exit 0 or 2 within 5 s, timed inside the child.
#   DOCS: ADAPTER.md's EXTRA_FAST_CMD bullet and the guard's comment state R1-R4 and R10's false refusals, and the comment
#        past the depth limit says where a new rule goes (R6). The checks look for a form's spelling, not for a sentence.
# In a line, KEY is the guard key in the spelling under test, NAME the same key always plain, <step> the step. OP is "="
# and SFX "=x" in the environment (in the config, end to end). An unset key marked for export isn't in the environment
# until the line sets it, so `export NAME` first never makes a line look like it sets the key.
# Needs no git history. Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
ALLK=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS VENDORED_PATHS IDENTIFIER_PATTERNS)
unset "${ALLK[@]}" GK_SENTINEL AV_GUARD_INHERITED SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX E2E_CMD E2E_FRAMEWORK E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE VALUE_EXCLUDE \
  CORE_HOME KIT_DIR ROOT LOGDIR MODE VERBOSE AV_KIT_MODE AV_MODE MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG \
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH a e f n s x y X Y Z OP SFX AV_GD AV_DEEP
AV="$CORE/bin/agent-verify"
FIXTURE="$CORE/tests/fixtures/guard-0-9-0-config.sh"
CAP=1024 BOUND_US=5000000
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\necho "%s stub: $*" >> %q\nexit 0\n' "$t" "$WORK/stub-calls" > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done

# ---- The lines ---------------------------------------------------------------------------------------------------------
# SETS: <requirement>|<split spellings that set the key: d K_"EY", b KE\Y, a K_$'EY'>|<line>. The plain spelling always
# does. Inside (( )) and "..." bash keeps a backslash and $'..' as text, so those spellings name no key there.
SETS=()
mapfile -t SETS <<'EOF'
R1|dba|env {KEY,X}=x <step>
R1|dba|export {KEY,X}=x; <step>
R1|dba|env {X,KEY}=x <step>
R1|dba|env {X,{Y,KEY}}=x <step>
R1|dba|env {{KEY,Y},X}=x <step>
R1|dba|env {X,{Y,{KEY,Z}}}=x <step>
R1|dba|env X=1 {KEY,Y}=x <step>
R1|dba|env {KEY,X}$SFX <step>
R1|dba|export {KEY,X}{=x,}; <step>
R1|dba|export {"a b",KEY,X}=x; <step>
R1|dba|export {'a b',KEY}=x; <step>
R1|dba|export {a\ b,KEY}=x; <step>
R1|dba|export {$e"a b",{X,KEY}}=x; <step>
R1|dba|env {$(: a b),KEY}=x <step>
R1|dba|env {`: a b`,KEY}=x <step>
R1|dba|env {${e# b},KEY}=x <step>
R1 R2|dba|env {$1KEY,X}=x <step>
R2|dba|env $1KEY=x <step>
R2|dba|env $9KEY=x <step>
R2|dba|env $1$2KEY=x <step>
R2|dba|env $1KEY$SFX <step>
R2|dba|export $1KEY=x; <step>
R2|dba|export $1KEY{=x,}; <step>
R2|d|export NAME; (($1KEY=3)); <step>
R2|d|export NAME; (($9KEY = 3)); <step>
R2|d|export NAME; (($1KEY++)); <step>
R2|d|export NAME; (($1KEY $OP 3)); <step>
R2|d|export NAME; ((++$1KEY)); <step>
R2|d|export NAME; ((--$1KEY)); <step>
R2|d|export NAME; ((-- $1KEY)); <step>
R2|d|export NAME; ((++ $1KEY)); <step>
R2|d|export NAME; ((++$1$2KEY)); <step>
R2|dba|export NAME; let ++$1KEY; <step>
R2|dba|export NAME; let ++$1$2KEY; <step>
R2 D-4|d|export NAME; ((++${e}KEY)); <step>
R2 D-4|d|export NAME; ((--$@KEY)); <step>
R2 D-4|d|export NAME; ((++$(:)KEY)); <step>
R2 D-4|d|export NAME; ((--`:`KEY)); <step>
R2 D-4|d|export NAME; ((++$*${e}KEY)); <step>
R2 D-4|d|export NAME; ((++ ${e} KEY)); <step>
R2 D-4|d|export NAME; let "--${e}KEY"; <step>
R2 D-4|d|export NAME; : $((++${e:-}KEY)); <step>
R3|d|export NAME; a=(1); : ${a[KEY $OP 5]}; <step>
R3|d|export NAME; a=(1); : ${a[-- KEY]}; <step>
R3|d|export NAME; a[KEY $OP 5]=1; <step>
R3|d|export NAME; test -v 'a[KEY $OP 5]'; <step>
R3|d|export NAME; x=abc; : ${x: KEY $OP 1}; <step>
R3|d|export NAME; x=abc; : ${x:0:KEY $OP 1}; <step>
R3|d|export NAME; x=abc; : ${x: -- KEY}; <step>
R3|d|export NAME; declare -i y; y="KEY $OP 5"; <step>
R3|d|export NAME; declare +x -i y; y="KEY $OP 5"; <step>
R3|d|export NAME; declare -x -i y; y="KEY $OP 5"; <step>
R3|d|export NAME; declare -xi y; y="KEY $OP 5"; <step>
R3|d|export NAME; typeset -i y; y="KEY $OP 5"; <step>
R3|d|export NAME; f() { local -i y; y="KEY $OP 5"; }; f; <step>
R3 D-4|dba|export NAME; a=([KEY $OP 5]=1); <step>
R3 D-4|dba|export NAME; declare -a a=([KEY $OP 5]=1); <step>
EOF
# NOSET: <why>|<key a refusal must name>|<line>. bash sets no guard key with any of them. R10's are false refusals.
NOSET=()
mapfile -t NOSET <<'EOF'
R4|BASE_BRANCH|: BASE_$'BRANCH'$"x$(case x in x) :;; esac)" =; <step>
R4|PROTECTED_TESTS|: PROTECTED_"TESTS"$"x$(case x in x) :;; esac)" ++; <step>
R4|SPECS_DIR|: SPECS_DI\R$"x$(case x in x) :;; esac)" --; <step>
R4|BASE_BRANCH|: BASE_'BRANCH'+$"x$(case x in x) :;; esac)" =; <step>
R4|LOCAL_DB_HOSTS|: LOCAL_DB_'HOSTS'"$'x" =; <step>
R3|PROTECTED_TESTS|export -i y="PROTECTED_TESTS $OP 5"; <step>
R3|BASE_BRANCH|readonly -i y="BASE_BRANCH $OP 5"; <step>
R10|PROTECTED_TESTS|grep -E '{PROTECTED_TESTS,x}' f; <step>
R10|SPECS_DIR|jq '{SPECS_DIR, a}' f; <step>
R10|PROTECTED_TESTS|ls x[0-9]; echo PROTECTED_TESTS $e; <step>
R10|PROTECTED_TESTS|ls x[0-9]; grep -- PROTECTED_TESTS f; <step>
R10|PROTECTED_TESTS|echo ${x:0:3}; echo PROTECTED_TESTS $e; <step>
R10|PROTECTED_TESTS|echo ${a[0]}; echo PROTECTED_TESTS $e; <step>
R10|BASE_BRANCH|grep -q '^BASE_'BRANCH'$' f || X=1; <step>
R10|PROTECTED_TESTS|((n = 1)); echo --${e}PROTECTED_TESTS; <step>
R10|PROTECTED_TESTS|a=([0]=1); echo PROTECTED_TESTS $e; <step>
EOF
RUNS=()
mapfile -t RUNS <<'EOF'
cp {a,b} "$SPECS_DIR"; <step>
cp {a,b} "${SPECS_DIR}/"; <step>
echo {a,b} PROTECTED_TESTS; <step>
{ echo PROTECTED_TESTS; echo a,b; }; <step>
echo $1 PROTECTED_TESTS; <step>
echo PROTECTED_TESTS $e; <step>
ls x[0-9]; echo PROTECTED_TESTS; <step>
a=([0]=1); echo PROTECTED_TESTS; <step>
echo --${e}PROTECTED_TESTS; <step>
((n++)); echo PROTECTED_TESTS; <step>
EOF
out="${#SETS[@]} ${#NOSET[@]} ${#RUNS[@]}"
if (( ${#SETS[@]} == 57 && ${#NOSET[@]} == 16 && ${#RUNS[@]} == 10 )); then ok; else bad "harness: every listed line was read"; fi

spell() {  # spell <key> <p|d|b|a>: SP is <key> plain, or split by double quote marks, a backslash or $'..'
  local k=$1
  case $2 in
    p) SP=$k ;;
    d) SP="${k%_*}_\"${k##*_}\"" ;;
    b) SP="${k:0:${#k}-1}\\${k: -1}" ;;
    a) SP="${k%_*}_\$'${k##*_}'" ;;
  esac
}
fill() {  # fill <line> <key> <spelled key> <step>: FL is the line with KEY, NAME and <step> filled in
  FL=${1//NAME/"$2"}; FL=${FL//KEY/"$3"}; FL=${FL//"<step>"/"$4"}
}

# ---- Helpers (copied from tests/test-verify-guard-structural-0-8-0.sh) ------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
at() {  # at <dir> <cmd...>: the command in <dir>, stdin /dev/null; output in $out, exit in $rc
  local d=$1 raw; shift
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
  printf '%s\n' "${ALLK[@]}" GK_SENTINEL OP SFX > "$d/keys.txt"
}

# ---- Every line through agent-verify fast --all, on one mock ----------------------------------------------------------------
NONE_SET=(); for k in "${ALLK[@]}"; do NONE_SET+=("$k=<unset>"); done
run_mock() {
  local m=$1 d="$WORK/$1" i ent why sp line k X O OUTER CFG
  mkkit "$m" "$d" || return 2
  export KIT_ADAPTER="$d/kit/adapter.conf"
  O="$d/out" X="$d/gk-step.sh $d/out/extra.txt"
  if [[ "$m" == web ]]; then
    OUTER="$d/repo"; CFG="$OUTER/.kit/mock.conf"
    new_git "$OUTER" trunk || return 2
    mkdir -p "$OUTER/.kit" || return 2
  else
    OUTER="$d/ws"; CFG="$OUTER/.wskit/kit.conf"
    mkdir -p "$OUTER/.wskit" || return 2
    new_git "$OUTER/src/one" trunk || return 2
  fi
  fast() {  # fast <EXTRA_FAST_CMD>
    printf '%s\n' 'VENDORED_PATHS=a.test.js' 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+' 'PROTECTED_TESTS=checks/*' \
      'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'LOCAL_DB_HOSTS=db.invalid' 'GK_SENTINEL=kept' 'OP==' 'SFX==x' \
      "EXTRA_FAST_CMD=$1" > "$CFG" || return 2
    rm -f "$O"/*.txt
    at "$OUTER" "$AV" fast --all
  }
  refused() {  # refused <label> <key> <line>
    fast "$3"
    code "$m: $1 exits 2" 2
    has "$m: $1 names $2" "EXTRA_FAST_CMD sets $2:"
    absent "$m: $1 never runs its step" "$O/extra.txt"
  }
  for i in "${!SETS[@]}"; do
    ent=${SETS[i]}; why=${ent%%|*}; ent=${ent#*|}; sp=${ent%%|*}; line=${ent#*|}
    k=${ALLK[i % 6]}
    fill "$line" "$k" "$k" "$X"; refused "$why ${FL//"$X"/<step>}" "$k" "$FL"
    k=${ALLK[(i + 1) % 6]}
    spell "$k" "${sp:i % ${#sp}:1}"
    fill "$line" "$k" "$SP" "$X"; refused "$why ${FL//"$X"/<step>}" "$k" "$FL"
  done
  for ent in "${NOSET[@]}"; do
    why=${ent%%|*}; ent=${ent#*|}; k=${ent%%|*}; line=${ent#*|}
    refused "$why (sets nothing) $line" "$k" "${line//"<step>"/"$X"}"
  done
  for line in "${RUNS[@]}"; do
    fast "${line//"<step>"/"$X"}"
    code "$m: R9 $line exits 0" 0
    envfile "$m: R9 $line runs its step, with no guard key" "$O/extra.txt" GK_SENTINEL=kept OP== SFX==x "${NONE_SET[@]}"
  done
  return 0
}
E2E_WANT=$(( 3 * (2 * ${#SETS[@]} + ${#NOSET[@]}) + (1 + 9) * ${#RUNS[@]} ))  # the checks one mock makes when it all ran
for m in web workspace; do  # side by side: each has its own kit, repo and output
  ( pass=0 fail=0; run_mock "$m" || bad "$m: the end-to-end half's setup worked"
    printf '%s %s\n' "$pass" "$fail" > "$WORK/$m.count" ) > "$WORK/$m.log" 2>&1 &
done
wait
for m in web workspace; do
  p="" f=""; [[ -f "$WORK/$m.count" ]] && read -r p f < "$WORK/$m.count"
  cat "$WORK/$m.log"
  pass=$((pass + ${p:-0})) fail=$((fail + ${f:-0}))
  out="passed ${p:-none}, failed ${f:-none}, wanted $E2E_WANT in all"
  # a control whose step never ran makes one check in place of nine, so a failure may lower the count
  if [[ -n "$f" ]] && (( f > 0 || p + f == E2E_WANT )); then ok; else bad "$m: every line went through agent-verify fast --all"; fi
done

# ---- The guard and bash, called directly ----------------------------------------------------------------------------------
P="$WORK/direct"; mkdir -p "$P/bin" "$P/cwd"
OLD="$WORK/oldcore"
mkdir -p "$OLD" && cp -R "$CORE/lib" "$OLD/lib" && cp "$FIXTURE" "$OLD/lib/verify/config.sh"
cat > "$P/guard.sh" <<'EOF'
#!/usr/bin/env bash
# guard.sh <logdir> <core> <lines>: "<exit>\t<microseconds>\t<output>" per line, then "end <n>"
set -uo pipefail
MODE=fast LOGDIR=$1
. "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || { echo "cannot source"; exit 9; }
ulimit -c 0 2>/dev/null || true
n=0
while IFS= read -r l || [[ -n "$l" ]]; do
  b=${EPOCHREALTIME/[.,]/}
  o=$(EXTRA_FAST_CMD=$l; av_extra_fast_guard 2>&1); r=$?
  u=$((${EPOCHREALTIME/[.,]/} - b))
  printf '%s\t%s\t%s\n' "$r" "$u" "${o//$'\n'/ }"
  n=$((n + 1))
done < "$3"
echo "end $n"
EOF
guard_lines() {  # guard_lines <core> <label> <line...>: GX[] is the exit and GO[] the output per line, GU[] the time
  local core=$1 label=$2 res r i; shift 2
  printf '%s\n' "$@" > "$P/lines"
  res=$(env -i PATH="$PATH" HOME="$HOME" timeout 600 bash --norc --noprofile "$P/guard.sh" "$P" "$core" "$P/lines" 2>&1 </dev/null)
  mapfile -t GR <<<"$res"
  GX=() GU=() GO=()
  for (( i = 0; i < $#; i++ )); do
    r=${GR[i]:-missing}; GX+=("${r%%$'\t'*}"); r=${r#*$'\t'}; GU+=("${r%%$'\t'*}"); GO+=("${r#*$'\t'}")
  done
  out="${GR[*]: -2}"
  if [[ "${GR[$#]:-}" == "end $#" ]]; then ok; else bad "$label: the guard's child read every line (wanted 'end $#')"; fi
}
{
  printf '%s\n' '#!/usr/bin/env bash'
  printf 'for k in %s; do\n' "${ALLK[*]}"
  printf '%s\n' '  [[ -z "${!k+x}" ]] || printf "SET %s\n" "$k"' 'done' 'echo RAN'
} > "$P/bin/step"
chmod 755 "$P/bin/step"
seen() {  # seen <line>: SEEN is what the step reported when bash ran the line (step on PATH, no positional parameters)
  SEEN=$'\n'$(cd "$P/cwd" && env -i PATH="$P/bin:$PATH" HOME="$HOME" OP='=' SFX='=x' timeout 30 \
    bash --norc --noprofile -c "$1" 2>/dev/null </dev/null)$'\n'
}
sets() { seen "$1"; [[ "$SEEN" == *$'\n'"SET $2"$'\n'* ]]; }  # sets <line> <key>
SEEN="" out="PROTECTED_TESTS=x step, and three lines that set nothing"
if sets 'PROTECTED_TESTS=x step' PROTECTED_TESTS && ! sets 'MY_PROTECTED_TESTS=x step' PROTECTED_TESTS \
  && ! sets 'export PROTECTED_TESTS; step' PROTECTED_TESTS && ! sets 'set -a; : $PROTECTED_TESTS; step' PROTECTED_TESTS; then ok
else bad "harness: the child bash tells a line that sets a key from one that doesn't"; fi

DEEP=""; for (( i = 0; i < 33; i++ )); do DEEP+='${e:-'; done; for (( i = 0; i < 33; i++ )); do DEEP+='}'; done
L=() LK=() LI=() LW=()
for i in "${!SETS[@]}"; do
  ent=${SETS[i]}; ent=${ent#*|}; sp=${ent%%|*}; line=${ent#*|}
  for k in "${ALLK[@]}"; do
    for (( j = -1; j < ${#sp}; j++ )); do
      if (( j < 0 )); then SP=$k; else spell "$k" "${sp:j:1}"; fi
      fill "$line" "$k" "$SP" step; L+=("$FL") LK+=("$k") LI+=("$i") LW+=(flat)
    done
  done
  k=${ALLK[i % 6]}
  fill "$line" "$k" "$k$DEEP" step; L+=("$FL") LK+=("$k") LI+=("$i") LW+=(deep)
  spell "$k" "${sp:0:1}"
  fill "$line" "$k" "$SP$DEEP" step; L+=("$FL") LK+=("$k") LI+=("$i") LW+=(deep)
done
guard_lines "$CORE" "the lines that set a key" "${L[@]}"
declare -A NS=() NR=() TOT=()
for i in "${!L[@]}"; do
  g="${LW[i]} ${LI[i]}"
  TOT[$g]=$(( ${TOT[$g]:-0} + 1 ))
  sets "${L[i]}" "${LK[i]}" || NS[$g]+="${L[i]//"$DEEP"/<33 deep>}"$'\n'
  [[ "${GX[i]}" == 2 && "${GO[i]}" == *"EXTRA_FAST_CMD sets ${LK[i]}:"* ]] \
    || NR[$g]+="exit ${GX[i]}: ${L[i]//"$DEEP"/<33 deep>}"$'\n'
done
for i in "${!SETS[@]}"; do
  why=${SETS[i]%%|*} line=${SETS[i]##*|}
  for w in flat deep; do
    g="$w $i" lab="$why"; [[ "$w" == deep ]] && lab="R6, 33 levels after the key, $why"
    out=${NS[$g]:-}
    if [[ -z "$out" ]] && (( ${TOT[$g]:-0} >= 2 )); then ok; else bad "harness: bash sets the key ($lab, ${TOT[$g]:-0} lines): $line"; fi
    out=${NR[$g]:-}
    if [[ -z "$out" ]] && (( ${TOT[$g]:-0} >= 2 )); then ok; else bad "$lab: refused directly, naming the key: $line"; fi
  done
done

L=() LK=()
for ent in "${NOSET[@]}"; do ent=${ent#*|}; LK+=("${ent%%|*}"); ent=${ent#*|}; L+=("${ent//"<step>"/step}"); done
guard_lines "$CORE" "the lines that set nothing" "${L[@]}"
for i in "${!L[@]}"; do
  out="exit ${GX[i]}: ${GO[i]}"
  if [[ "${GX[i]}" == 2 && "${GO[i]}" == *"EXTRA_FAST_CMD sets ${LK[i]}:"* ]]; then ok
  else bad "${NOSET[i]%%|*} (sets nothing): refused directly, naming ${LK[i]}: ${L[i]}"; fi
  seen "${L[i]}"; out=$SEEN
  if [[ "$SEEN" != *"SET "* ]]; then ok; else bad "harness: the line is listed as setting nothing, and sets a key: ${L[i]}"; fi
done
guard_lines "$OLD" "0.9.0's guard" 'env {PROTECTED_TESTS,X}=x step' "${L[@]}"
out="exit ${GX[0]}"
if [[ "${GX[0]}" == 0 ]]; then ok; else bad "harness: the frozen guard is 0.9.0's, which runs B-119's line"; fi
for i in "${!L[@]}"; do
  [[ "${NOSET[i]}" == R10\|* ]] || continue
  out="exit ${GX[i + 1]}: ${GO[i + 1]}"
  if [[ "${GX[i + 1]}" == 0 ]]; then ok; else bad "R10: a new false refusal, so 0.9.0's guard runs it: ${L[i]}"; fi
done

L=(); for line in "${RUNS[@]}"; do L+=("${line//"<step>"/step}"); done
guard_lines "$CORE" "R9's controls" "${L[@]}"
for i in "${!L[@]}"; do
  out="exit ${GX[i]}: ${GO[i]}"
  if [[ "${GX[i]}" == 0 && -z "${GO[i]}" ]]; then ok; else bad "R9: still runs (guard exit 0): ${L[i]}"; fi
  seen "${L[i]}"; out=$SEEN
  if [[ "$SEEN" == *$'\n'RAN$'\n'* && "$SEEN" != *"SET "* ]]; then ok; else bad "harness: the control runs its step and sets nothing: ${L[i]}"; fi
done

# ---- R8: the cost at the cap. Nothing else runs beside it. ------------------------------------------------------------------
cut_to() {  # cut_to <unit> <tail>: CT is <unit> repeated, then <tail>, at exactly the cap
  CT=""; while (( ${#CT} < CAP )); do CT+=$1; done
  CT=${CT:0:CAP - ${#2}}$2
}
K=PROTECTED_TESTS
L=()
for u in '{' "{$K," "{X_$K," "{a,X_$K " "{\"a b\",X$K," '"{' "'{'" '{"' '{$(' '{${e}' '{`:`' '{a,' '{..' '$1' "\$1$K" '++$1' '++${e}' '(($' \
  '++$(' 'a[' "a[$K " '${x:' ']=' 'declare -x ' "PROTECTED_\"TESTS\"\$\"" "BASE_'BRANCH'\$'" "X$K\${" "{X,SPECS_DI\\R\${e:-"; do
  cut_to "$u" ""; L+=("$CT")
  cut_to "$u" ",$K"; L+=("$CT")
  cut_to "$u" " ((X_$K"; L+=("$CT")
done
guard_lines "$CORE" "the cost lines" "${L[@]}"
worst=0
for i in "${!L[@]}"; do
  out="${#L[i]} bytes, exit ${GX[i]}, ${GU[i]} us: ${L[i]:0:60}...${L[i]: -20}"
  if (( ${#L[i]} == CAP )) && [[ "${GX[i]}" == [02] ]]; then ok; else bad "R8: a line at the cap gives exit 0 or 2"; fi
  if [[ "${GU[i]}" =~ ^[0-9]+$ ]] && (( GU[i] < BOUND_US )); then ok; else bad "R8: a line at the cap is decided within 5 s"; fi
  if [[ "${GU[i]}" =~ ^[0-9]+$ ]] && (( GU[i] > worst )); then worst=${GU[i]}; fi
done
printf '# cost: %d lines at %d bytes, the slowest %d ms\n' "${#L[@]}" "$CAP" "$((worst / 1000))"

# ---- R10 and R6: ADAPTER.md's bullet and the guard's comments -----------------------------------------------------------------
flat() {  # flat <text>: FT is <text> with newlines, # and runs of blanks each one space
  local s=$1
  s=${s//$'\n'/ }; s=${s//$'\t'/ }; s=${s//#/ }
  while [[ "$s" == *'  '* ]]; do s=${s//'  '/ }; done
  FT=$s
}
ad="" inb=0
mapfile -t AD < "$CORE/ADAPTER.md"
for l in "${AD[@]}"; do
  [[ "$l" == "- A repo's own \`EXTRA_FAST_CMD\` that sets a guard key"* ]] && inb=1
  (( inb )) && ad+="$l"$'\n'
  [[ "$l" == "- A kit mode's script gets no guard key." ]] && (( inb )) && break
done
gc="" lim="" inb=0 inl=0
mapfile -t GCL < "$CORE/lib/verify/config.sh"
for l in "${GCL[@]}"; do
  [[ "$l" == *"# LIMIT:"* ]] && inl=1
  if (( inl )); then if [[ "$l" =~ ^[[:space:]]*# ]]; then lim+="$l"$'\n'; else inl=0; fi; fi
  if (( inb == 0 )); then
    [[ "$l" == "av_extra_fast_guard() {"* ]] && { inb=1; gc+="${l#*\{}"$'\n'; }
  elif (( inb == 1 )); then
    if [[ "$l" =~ ^[[:space:]]*# ]]; then gc+="$l"$'\n'; else inb=2; fi
  fi
done
out="bullet ${#ad} bytes, comment ${#gc} bytes, LIMIT ${#lim} bytes"
if [[ "$ad" == *"- A kit mode's script gets no guard key."* && -n "$gc" && -n "$lim" ]]; then ok
else bad "R10 harness: found ADAPTER.md's bullet, the guard's comment and its LIMIT comment"; fi
kn='(PROTECTED_TESTS|BASE_BRANCH|SPECS_DIR|LOCAL_DB_HOSTS|VENDORED_PATHS|IDENTIFIER_PATTERNS|KEY|NAME)'  # how the texts write a key
exp='(\$[A-Za-z@*{(]|`:`)'
says() {  # says <what> <ERE>: both texts match
  local doc
  for doc in adapter comment; do
    if [[ "$doc" == adapter ]]; then flat "$ad"; else flat "$gc"; fi
    if [[ "$FT" =~ $2 ]]; then ok; else out="wanted /$2/"; bad "R10: the $doc states $1"; fi
  done
}
says "R1: a key inside a brace group, by an example" "\\{([^ \`]*,)?${kn}[,}][^ \`]*="
says "R2: a key right after a positional parameter" "\\\$[0-9]${kn}"
says "R2, D-4: ++ or --, an expansion, then a key, in arithmetic" "(\\(\\(|let )(\\+\\+|--) ?${exp}[^ ]*${kn}|(\\+\\+|--).{0,120}expansions?.{0,40}between"
says "R3: a subscript" "[Ss]ubscript"
says "R3: a substring offset or length" "[Ss]ubstring|[Oo]ffset"
says "R3: the integer attribute" "[Ii]nteger|(declare|typeset|local) (.x )*-i"
says "R3, D-4: a subscript with no name before it" "\\]="
says "R4: a split key and a string with no confident end" "[Ss]plit.{0,60}(\\\$'|\\\$\").{0,60}(no confident end|no end|unterminated|can't be found)|(\\\$'|\\\$\").{0,60}(no confident end|no end|unterminated|can't be found).{0,60}split"
says "R10: a key in braces that sets nothing" "(grep|jq) [^\`]*\\{([^\`]*,)?${kn}|in (braces|a brace group).{0,40}sets nothing"
says "R10: a glob that looks like a subscript" "x\\[0-9\\]|[Gg]lob"
says "R10: -- KEY on a line with a subscript" "-- ${kn}.{0,200}([Ss]ubscript|[Gg]lob)|([Ss]ubscript|[Gg]lob|\\[0-9\\]).{0,200}-- ${kn}"
says "R10: a substring, a key, a blank and an expansion" "\\\$\\{x:0:3\\}"
says "R10: a split key's anchor with an = later" "\\^[A-Z_]*['\"\\\\]+[A-Z_]+['\"\\\\]*\\\$|split.{0,40}anchor"
says "R10: --, an expansion and a key on a line with arithmetic" "(echo|printf|grep)[^\`]* (\\+\\+|--)${exp}[^ ]*${kn}"
flat "$lim"; out=$FT
if [[ "$FT" =~ new\ (rule|check) && "$FT" =~ (av_guard_struct|[Ss]tructural\ check) ]]; then ok
else bad "R6: the comment past the depth limit says a new rule goes in the structural check"; fi

finish
