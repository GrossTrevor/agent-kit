#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and the lines' literal text: nothing expands here
# shellcheck disable=SC2030,SC2031  # each mock's subshell counts its own checks and hands them over in a file
# core-0-9-1, fix round 1: the openings review r1 found in the EXTRA_FAST_CMD guard (R1-R3, R10).
#   SETS:  lines with which bash sets a guard key: each is shown to set it in a child bash, then refused naming it.
#   NOSET: lines that set nothing and are refused all the same (false refusals), and that ADAPTER.md and the guard's
#          comment name.
#   RUNS:  controls that still run.
#   The first SETS line of each finding, NOSET and RUNS also go through agent-verify fast --all on both mocks.
#   A seeded generator crosses the prefixes that let lines through with plain and split keys and with arithmetic, brace
#   and plain wrappers; 0.9.0's guard (tests/fixtures/guard-0-9-0-config.sh) is compared on every line.
# In a line, KEY is the guard key, SPL the key split by double quote marks, BSL split by a backslash. OP is "=" and SFX
# "=x" in the environment (in the config, end to end). GK_SEED changes the generator's seed; a failure prints it.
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
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH a b e f n s x y URL X Y Z OP SFX AV_GD AV_DEEP
AV="$CORE/bin/agent-verify"
FIXTURE="$CORE/tests/fixtures/guard-0-9-0-config.sh"
SEED=${GK_SEED:-52817}
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\necho "%s stub: $*" >> %q\nexit 0\n' "$t" "$WORK/stub-calls" > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done

# ---- The lines ---------------------------------------------------------------------------------------------------------
# <finding>|<line>
SETS=()
mapfile -t SETS <<'EOF'
F1|export KEY; ((++$e"KEY")); <step>
F1|export KEY; let ++"$e"KEY; <step>
F1|export KEY; let ++$e\KEY; <step>
F1|export KEY; ((-- $e"SPL")); <step>
F1|export KEY; a=(1); : ${a[$e"KEY" $OP 5]}; <step>
F1|export KEY; a=(1); : ${a[-- $e"KEY"]}; <step>
F1|export KEY; x=abc; : ${x: $e"KEY" $OP 1}; <step>
F1|export KEY; a=([$e"KEY" $OP 5]=1); <step>
F1|export KEY; : $(($e"KEY" $OP 5)); <step>
F1|env $e"SPL"=x <step>
F1|env $e"SPL"$SFX <step>
F1|env "$e"BSL=x <step>
F1|export KEY; (($e"SPL"=3)); <step>
F1|export KEY; (($e"SPL"++)); <step>
F1|env $e$""SPL=x <step>
F2|export {$[a[0] + "0"],KEY}=x; <step>
F2|env {$[a[0] + ${b:-1}],KEY}=x <step>
F2|export {$[a[0] + $e 0],KEY}=x; <step>
F2|export {$[a[0] + (0)],KEY}=x; <step>
F3|export {$<(: a b),KEY}=x; <step>
F3|env {X$>(: a b),SPL}=x <step>
F4|export KEY; x=abc; : ${x:""-1,KEY $OP 5}; <step>
F4|export KEY; x=abc; : ${x:"+1",KEY $OP 5}; <step>
F4|export KEY; x=abc; : ${x:"-1,KEY $OP 5"}; <step>
F4|export KEY; set -- a b; : ${@:""+1,KEY $OP 5}; <step>
F5|export KEY; declare $e -i y; y="KEY $OP 5"; <step>
F5|export KEY; declare -x$e -i y; y="KEY $OP 5"; <step>
F5|export KEY; declare -${e}i y; y="KEY $OP 5"; <step>
F5|export KEY; declare {-x,-i} y; y="KEY $OP 5"; <step>
F5|export KEY; declare -{x,i} y; y="KEY $OP 5"; <step>
F5|export KEY; typeset -x >/dev/null -i y; y="KEY $OP 5"; <step>
F5|export KEY; $e"declare" -i y; y="KEY $OP 5"; <step>
P|env {X,$$' a ',KEY}=x <step>
P|env {"`echo "a b"`",KEY}=x <step>
P|env {$[1 + 1],KEY}=x <step>
P|env {<(: a b),KEY}=x <step>
P|env {>(: a b),KEY}=x <step>
EOF
NOSET=()
mapfile -t NOSET <<'EOF'
echo ${URL:-http://x}; echo PROTECTED_TESTS $e; <step>
echo ${URL:-http://x}; grep -- PROTECTED_TESTS f; <step>
ls {a,b}/PROTECTED_TESTS; <step>
declare -i n=1; echo PROTECTED_TESTS $e; <step>
jq '{a, SPECS_DIR}' f; <step>
echo "$(dirname "$0")"; echo {a,b} PROTECTED_TESTS; <step>
((n = 1)); echo "$e"PROTECTED_TESTS $e; <step>
export $e; echo PROTECTED_TESTS $e; <step>
echo $[a[0] + 1] {a,b} PROTECTED_TESTS; <step>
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
echo $e"PROTECTED_TESTS"; <step>
echo "$e"PROTECTED_TESTS; <step>
declare -x y; echo PROTECTED_TESTS; <step>
echo ${x:-a}; echo PROTECTED_TESTS $e; <step>
echo ${x:-""}; echo PROTECTED_TESTS $e; <step>
export Y=$e; echo PROTECTED_TESTS $e; <step>
echo $<(: a) PROTECTED_TESTS; <step>
EOF
out="${#SETS[@]} ${#NOSET[@]} ${#RUNS[@]}"
if (( ${#SETS[@]} == 37 && ${#NOSET[@]} == 9 && ${#RUNS[@]} == 17 )); then ok; else bad "harness: every listed line was read"; fi

fill() {  # fill <line> <key> <step>: FL is the line with KEY, SPL, BSL and <step> filled in
  FL=${1//KEY/"$2"}; FL=${FL//SPL/"${2%_*}_\"${2##*_}\""}; FL=${FL//BSL/"${2%_*}_\\${2##*_}"}; FL=${FL//"<step>"/"$3"}
}

# ---- Through agent-verify fast --all ------------------------------------------------------------------------------------
NONE_SET=(); for k in "${ALLK[@]}"; do NONE_SET+=("$k=<unset>"); done
E2E_SETS=() ; last=""
for ent in "${SETS[@]}"; do [[ "${ent%%|*}" == "$last" ]] || E2E_SETS+=("$ent"); last=${ent%%|*}; done
mkkit() {  # mkkit <mock> <dir>: <dir>/kit is the mock's kit with a stack of its own whose step reports its environment
  local m=$1 d=$2
  mkdir -p "$d/out" || return 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_KIT_MODES)=' "$CORE/tests/mocks/$m/kit/adapter.conf" \
    > "$d/kit/adapter.conf" || return 2
  printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/stack-gk.sh' >> "$d/kit/adapter.conf"
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    printf 'keys=%q\n' "$d/keys.txt"
    printf '%s\n' 'out=$1' \
      'while IFS= read -r k; do [[ -z "$k" ]] || printf "%s=%s\n" "$k" "${!k-<unset>}"; done < "$keys" > "$out"' \
      'echo "gk-step: 3 passed"'
  } > "$d/gk-step.sh"
  {
    printf '%s\n' '#!/usr/bin/env bash' 'case ${1:-} in' '  detect) echo "gk"; exit 0 ;;' '  plan|plan-root) exit 0 ;;' \
      '  *) exit 3 ;;' 'esac'
  } > "$d/kit/stack-gk.sh"
  chmod 755 "$d/gk-step.sh" "$d/kit/stack-gk.sh"
  printf '%s\n' "${ALLK[@]}" GK_SENTINEL OP SFX > "$d/keys.txt"
}
run_mock() {
  local m=$1 d="$WORK/$1" ent k line X O OUTER CFG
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
  fast() {  # fast <EXTRA_FAST_CMD>: exit in $rc, output in $out
    printf '%s\n' 'PROTECTED_TESTS=checks/*' 'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'GK_SENTINEL=kept' 'OP==' \
      'SFX==x' "EXTRA_FAST_CMD=$1" > "$CFG" || return 2
    rm -f "$O"/*.txt
    out=$(cd "$OUTER" && "$AV" fast --all 2>&1 </dev/null); rc=$?
    if (( SHOW )); then printf '\n$ %s\n%s\n' "$1" "$out"; fi
  }
  refused() {  # refused <label> <line>
    local k=PROTECTED_TESTS
    [[ "$2" != *SPECS_DIR* ]] || k=SPECS_DIR
    fast "$2"
    code "$m: $1 exits 2" 2
    has "$m: $1 names the key" "EXTRA_FAST_CMD sets $k:"
    if [[ ! -e "$O/extra.txt" ]]; then ok; else bad "$m: $1 never runs its step"; fi
  }
  for ent in "${E2E_SETS[@]}"; do
    fill "${ent#*|}" PROTECTED_TESTS "$X"; refused "${ent%%|*} ${ent#*|}" "$FL"
  done
  for line in "${NOSET[@]}"; do refused "(sets nothing) $line" "${line//"<step>"/"$X"}"; done
  for line in "${RUNS[@]}"; do
    fast "${line//"<step>"/"$X"}"
    code "$m: $line exits 0" 0
    out=$(cat "$O/extra.txt" 2>/dev/null)
    for k in GK_SENTINEL=kept "${NONE_SET[@]}"; do
      if grep -qxF -- "$k" <<<"$out"; then ok; else bad "$m: $line runs its step with $k"; fi
    done
  done
}
for m in web workspace; do  # side by side: each has its own kit, repo and output
  ( pass=0 fail=0; run_mock "$m" || bad "$m: the end-to-end half's setup worked"
    printf '%s %s\n' "$pass" "$fail" > "$WORK/$m.count" ) > "$WORK/$m.log" 2>&1 &
done
wait
for m in web workspace; do
  p="" f=""; [[ -f "$WORK/$m.count" ]] && read -r p f < "$WORK/$m.count"
  cat "$WORK/$m.log"
  pass=$((pass + ${p:-0})) fail=$((fail + ${f:-0}))
  out="passed ${p:-none}, failed ${f:-none}"
  if [[ -n "$f" ]] && (( p + f > 100 )); then ok; else bad "$m: the lines went through agent-verify fast --all"; fi
done

# ---- The guard and bash, called directly ----------------------------------------------------------------------------------
P="$WORK/direct"; mkdir -p "$P/bin" "$P/cwd"
OLD="$WORK/oldcore"
mkdir -p "$OLD" && cp -R "$CORE/lib" "$OLD/lib" && cp "$FIXTURE" "$OLD/lib/verify/config.sh"
cat > "$P/guard.sh" <<'EOF'
#!/usr/bin/env bash
# guard.sh <logdir> <core> <lines>: "<exit>\t<output>" per line, then "end <n>"
set -uo pipefail
MODE=fast LOGDIR=$1
. "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || { echo "cannot source"; exit 9; }
n=0
while IFS= read -r l || [[ -n "$l" ]]; do
  o=$(EXTRA_FAST_CMD=$l; av_extra_fast_guard 2>&1); r=$?
  printf '%s\t%s\n' "$r" "${o//$'\n'/ }"
  n=$((n + 1))
done < "$3"
echo "end $n"
EOF
guard_lines() {  # guard_lines <core> <label> <line...>: GR[] is "<exit>\t<output>" per line
  local core=$1 label=$2 res; shift 2
  printf '%s\n' "$@" > "$P/lines.${core##*/}"
  res=$(env -i PATH="$PATH" HOME="$HOME" timeout 600 bash --norc --noprofile "$P/guard.sh" "$P" "$core" \
    "$P/lines.${core##*/}" 2>&1 </dev/null)
  mapfile -t GR <<<"$res"
  out="${GR[*]: -2}"
  if [[ "${GR[$#]:-}" == "end $#" ]]; then ok; else bad "$label: the guard's child read every line (wanted 'end $#')"; fi
}
{
  printf '%s\n' '#!/usr/bin/env bash'
  printf 'for k in %s; do\n' "${ALLK[*]}"
  printf '%s\n' '  [[ -z "${!k+x}" ]] || printf "SET %s\n" "$k"' 'done' 'echo RAN'
} > "$P/bin/step"
chmod 755 "$P/bin/step"
seen() {  # seen <line>: SEEN is what the step reported when bash ran the line
  SEEN=$'\n'$(cd "$P/cwd" && env -i PATH="$P/bin:$PATH" HOME="$HOME" OP='=' SFX='=x' timeout 30 \
    bash --norc --noprofile -c "$1" 2>/dev/null </dev/null)$'\n'
}
sets() { seen "$1"; [[ "$SEEN" == *$'\n'"SET $2"$'\n'* ]]; }  # sets <line> <key>
SEEN="" out="PROTECTED_TESTS=x step, and two lines that set nothing"
if sets 'PROTECTED_TESTS=x step' PROTECTED_TESTS && ! sets 'export PROTECTED_TESTS; step' PROTECTED_TESTS \
  && ! sets 'MY_PROTECTED_TESTS=x step' PROTECTED_TESTS; then ok
else bad "harness: the child bash tells a line that sets a key from one that doesn't"; fi

# 33 levels of empty nesting after the key: these rules read the line itself, so depth must not matter.
DEEP=""; for (( i = 0; i < 33; i++ )); do DEEP+='${e:-'; done; for (( i = 0; i < 33; i++ )); do DEEP+='}'; done
L=() LK=() LI=()
for i in "${!SETS[@]}"; do
  line=${SETS[i]#*|}
  for k in "${ALLK[@]}"; do fill "$line" "$k" step; L+=("$FL") LK+=("$k") LI+=("$i"); done
  if [[ "$line" == *KEY* ]]; then
    k=${ALLK[i % 6]}
    fill "${line//KEY\}/"KEY$DEEP}"}" "$k" step; L+=("$FL") LK+=("$k") LI+=("$i")
  fi
done
guard_lines "$CORE" "the lines that set a key" "${L[@]}"
NS=() NR_=()
for i in "${!L[@]}"; do
  j=${LI[i]}
  sets "${L[i]}" "${LK[i]}" || NS[j]+="${L[i]//"$DEEP"/<33 deep>}"$'\n'
  [[ "${GR[i]}" == 2$'\t'*"EXTRA_FAST_CMD sets ${LK[i]}:"* ]] || NR_[j]+="${GR[i]%%$'\t'*}: ${L[i]//"$DEEP"/<33 deep>}"$'\n'
done
for i in "${!SETS[@]}"; do
  out=${NS[i]:-}
  if [[ -z "$out" ]]; then ok; else bad "harness: bash sets the key: ${SETS[i]}"; fi
  out=${NR_[i]:-}
  if [[ -z "$out" ]]; then ok; else bad "refused naming the key: ${SETS[i]}"; fi
done

L=(); for line in "${NOSET[@]}"; do L+=("${line//"<step>"/step}"); done
guard_lines "$CORE" "the false refusals" "${L[@]}"
for i in "${!L[@]}"; do
  out="${GR[i]}"
  if [[ "${GR[i]}" == 2$'\t'*"EXTRA_FAST_CMD sets "* ]]; then ok; else bad "(sets nothing) refused: ${L[i]}"; fi
  seen "${L[i]}"; out=$SEEN
  if [[ "$SEEN" != *"SET "* ]]; then ok; else bad "harness: listed as setting nothing, and sets a key: ${L[i]}"; fi
done
guard_lines "$OLD" "0.9.0's guard on the false refusals" "${L[@]}"
for i in "${!L[@]}"; do
  out="${GR[i]}"
  if [[ "${GR[i]}" == 0$'\t' ]]; then ok; else bad "new since 0.9.0, so 0.9.0's guard runs it: ${L[i]}"; fi
done

L=(); for line in "${RUNS[@]}"; do L+=("${line//"<step>"/step}"); done
guard_lines "$CORE" "the controls" "${L[@]}"
for i in "${!L[@]}"; do
  out="${GR[i]}"
  if [[ "${GR[i]}" == 0$'\t' ]]; then ok; else bad "still runs: ${L[i]}"; fi
  seen "${L[i]}"; out=$SEEN
  if [[ "$SEEN" == *$'\n'RAN$'\n'* && "$SEEN" != *"SET "* ]]; then ok; else bad "harness: the control runs and sets nothing: ${L[i]}"; fi
done

# ---- The generator ------------------------------------------------------------------------------------------------------
# Every pick takes RANDOM from this shell only, so the seed replays it.
of() { local n=$(( RANDOM % $# )); shift "$n"; OF=$1; }  # of <text...>: OF is one of them
# @ is the key. Quoted prefixes stand before the key anywhere; the others are a brace group's earlier member.
QUOTE=('$e"@"' '"$e"@' '$e\@' '$e""@' '$e$""@' '"$e""@"' '${e}$e"@"' '$e"$f"@')
MEMBER=('$[a[0] + 0]' '$[a[0] + "0"]' '$[a[0] + ${b:-1}]' '$[a[0] + (0)]' '$<(: a b)' '$>(: a b)' '$$<(: a b)' '"$e" x$<(: a)')
ARITH=('((++@@))' '((-- @@))' '((@@=3))' '((@@++))' 'let ++@@' 'a=(1); : ${a[@@ $OP 5]}' 'x=abc; : ${x: @@ $OP 1}'
  'a=([@@ $OP 5]=1)' 'x=abc; : ${x:""-1,@@ $OP 5}' 'x=abc; : ${x:\+1,@@ $OP 5}' 'x=abc; : ${x:"+1",@@ $OP 5}'
  'declare $e -i y; y="@@ $OP 5"' 'declare -${e}i y; y="@@ $OP 5"' 'typeset >/dev/null -i y; y="@@ $OP 5"'
  '$e"declare" -i y; y="@@ $OP 5"' 'declare {-x,-i} y; y="@@ $OP 5"')
BRACE=('env {@@,X}=x' 'env {X,@@}=x' 'export {@@,X}=x;' 'env {X,{Y,@@}}=x')
PLAIN=('env @@=x' 'env @@$SFX' 'export @@=x;' 'env @@{=x,}')
GL=() GK=() GT=()
RANDOM=$SEED
for (( i = 0; i < 700; i++ )); do
  k=${ALLK[i % 6]}
  of "$k" "${k%_*}_\"${k##*_}\"" "${k%_*}_\\${k##*_}"; sp=$OF
  case $(( RANDOM % 4 )) in
    0) t=arith; of "${QUOTE[@]}"; w=${OF//@/"$sp"}; of "${ARITH[@]}"; ln="export $k; ${OF//@@/"$w"}; step" ;;
    1) t=brace; of "${QUOTE[@]}"; w=${OF//@/"$sp"}; of "${BRACE[@]}"; ln="${OF//@@/"$w"} step" ;;
    2) t=member; of "${MEMBER[@]}"; w="$OF,$sp"; of "env {@@}=x" "export {@@}=x;"; ln="${OF//@@/"$w"} step" ;;
    *) t=plain; of "${QUOTE[@]}"; w=${OF//@/"$sp"}; of "${PLAIN[@]}"; ln="${OF//@@/"$w"} step" ;;
  esac
  GL+=("$ln") GK+=("$k") GT+=("$t")
done
guard_lines "$CORE" "the generated lines" "${GL[@]}"; NEW=("${GR[@]}")
guard_lines "$OLD" "0.9.0's guard on the generated lines" "${GL[@]}"; WAS=("${GR[@]}")
declare -A NSET=() NOLD=()
miss=0 miss_show="" loose=0 loose_show="" refused_old=0
for i in "${!GL[@]}"; do
  if [[ "${WAS[i]}" == 2$'\t'* ]]; then
    refused_old=$((refused_old + 1))
    [[ "${NEW[i]}" == 2$'\t'* ]] || { loose=$((loose + 1)); (( loose > 12 )) || loose_show+="  ${GL[i]}"$'\n'; }
  fi
  sets "${GL[i]}" "${GK[i]}" || continue
  t=${GT[i]}
  NSET[$t]=$(( ${NSET[$t]:-0} + 1 ))
  [[ "${WAS[i]}" != 0$'\t'* ]] || NOLD[$t]=$(( ${NOLD[$t]:-0} + 1 ))
  [[ "${NEW[i]}" == 2$'\t'*"EXTRA_FAST_CMD sets ${GK[i]}:"* ]] \
    || { miss=$((miss + 1)); (( miss > 12 )) || miss_show+="  ${NEW[i]%%$'\t'*}: ${GL[i]}"$'\n'; }
done
for t in arith brace member plain; do
  out="seed $SEED: ${NSET[$t]:-0} set a key, 0.9.0 runs ${NOLD[$t]:-0}"
  printf '# %s: %s\n' "$t" "$out"
  if (( ${NSET[$t]:-0} > 0 && ${NOLD[$t]:-0} > 0 )); then ok; else bad "generator, $t: some lines set a key and 0.9.0's guard runs some"; fi
done
out="GK_SEED=$SEED replays it; the first let through:"$'\n'"$miss_show"
if (( miss == 0 )); then ok; else bad "generator: every line that sets a key is refused naming it ($miss let through)"; fi
out="GK_SEED=$SEED replays it; 0.9.0 refuses $refused_old; the first this guard doesn't:"$'\n'"$loose_show"
if (( loose == 0 && refused_old > 0 )); then ok; else bad "R7: every generated line 0.9.0's guard refuses, this one refuses"; fi

# ---- ADAPTER.md's bullet and the guard's comment -------------------------------------------------------------------------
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
  [[ "$l" == "- A kit mode's script gets no guard key." ]] && break
  (( inb )) && ad+="$l"$'\n'
done
gc="" inb=0
mapfile -t GCL < "$CORE/lib/verify/config.sh"
for l in "${GCL[@]}"; do
  if (( inb == 0 )); then [[ "$l" == "av_extra_fast_guard() {"* ]] && { inb=1; gc+="${l#*\{}"$'\n'; }; continue; fi
  [[ "$l" =~ ^[[:space:]]*# ]] || break
  gc+="$l"$'\n'
done
# The comment wraps mid-example, so blanks are taken out of both sides.
NAMED=('${URL:-http://x}' '{a,b}/PROTECTED_TESTS' 'declare -i n=1' '{a, SPECS_DIR}' '$(dirname "$0")'
  'echo "$e"PROTECTED_TESTS $e' 'export $e; echo PROTECTED_TESTS $e' 'echo $[a[0] + 1] {a,b} PROTECTED_TESTS')
for doc in adapter comment; do
  if [[ "$doc" == adapter ]]; then flat "$ad"; else flat "$gc"; fi
  have=${FT// /}
  for want in "${NAMED[@]}"; do
    out="wanted: $want"
    if [[ -n "$have" && "$have" == *"${want// /}"* ]]; then ok; else bad "R10: the $doc names the false refusal $want"; fi
  done
done

finish
