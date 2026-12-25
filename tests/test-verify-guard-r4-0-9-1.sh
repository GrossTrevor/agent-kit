#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the lines' literal text: nothing expands here
# core-0-9-1, fix round 4: review r4's four findings in the EXTRA_FAST_CMD guard.
#   A key split by a backslash after a $'..' escape is lost.
#   A glob in a name=... word hides a later -i where bash doesn't read the word as an assignment.
#   The arithmetic test misses a declaration word or let next to an escape.
#   A key read through its own $ after -- is refused (a false refusal, removed).
#   SETS:  lines with which bash sets a guard key: shown to set it in a child bash, then refused naming it, for every
#          key. One line per opening also goes through agent-verify fast --all.
#   NOSET: lines that set nothing and are refused all the same, named by ADAPTER.md and the guard's comment.
#   RUNS:  lines that set nothing and run: the key read through its own $, R9's list and controls.
# In a line, KEY is the guard key, SPLIT the same with a backslash before its last letter, DSPLIT with two. OP is "=" in
# the environment (in the config, end to end). Needs no git history. Synthetic data only; nothing reaches the network.
# SHOW=1 prints each end-to-end run. GK_SEED replays the generator.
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
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH e A B x y z OP SFX AV_GD AV_DEEP
AV="$CORE/bin/agent-verify"
SEED=${GK_SEED:-7203}
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"
done

# The first of each opening is what goes end to end.
SETS=()
mapfile -t SETS <<'EOF'
export KEY; let ++$'\t'${e}SPLIT; <step>
export KEY; let ++$'\t'${e}\KEY; <step>
export KEY; let ++$'\n'$(:)SPLIT; <step>
export KEY; let $'\t'SPLIT=5; <step>
export KEY; test -v $'a[\t'SPLIT" $OP 5]"; <step>
env -S $'A=1\t'SPLIT=x' '<step>
export KEY; let ++$'\t'$e\KEY; <step>
export KEY; let ++$'\ci'${e}SPLIT; <step>
export KEY; eval $'let\t++${e}SPLIT'; <step>
export KEY; eval $'let\t++${e}DSPLIT'; <step>
v=$'A=1\EKEY=x'; IFS=$'\E'; export $v; <step>
export KEY; shopt -s nullglob; \declare zz=* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" zz=* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; decl"are" zz"="* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; builtin declare zz=* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; c=; $c declare zz=* -i y; y="KEY $OP 5"; <step>
export KEY; : >-i; shopt -s nullglob; \declare zz=* ?i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=* $e-i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=* {-i,} y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=* 2>&1 -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob extglob; eval 'command declare zz=@(q|r) -i y'; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; g=\*; command declare zz=$g -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; eval $'\tcommand declare zz=* -i y'; y="KEY $OP 5"; <step>
export KEY; eval $'\tdeclare -i y'; y="KEY $OP 5"; <step>
export KEY; eval $'declare\t-i y'; y="KEY $OP 5"; <step>
export KEY; eval $'x=1\ntypeset -i y'; y="KEY $OP 5"; <step>
export KEY; eval $'\tlet "++${e}KEY"'; <step>
export KEY; eval $':\nlet "++${e}KEY"'; <step>
export KEY; eval $'\t'de\clare -i y; y="KEY $OP 5"; <step>
export KEY; eval $'\tde\\clare -i y'; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=*';' -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=*\; -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=$(: ')';echo \*) -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=`echo \*;` -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare zz=${g:-;*} -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; o=-i; g=\*; command declare zz=$g $o y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; g=\*; command declare zz=$g ${o:=-i} y; y="KEY $OP 5"; <step>
export KEY; let ++$'\c)'SPLIT; <step>
export KEY; let ++$'\c*'SPLIT; <step>
env -S $'A=\c\\\t'SPLIT=x' '<step>
EOF
E2E=("${SETS[0]}" "${SETS[14]}" "${SETS[24]}")
NOSET=()
mapfile -t NOSET <<'EOF'
export A=* B=$x; echo PROTECTED_TESTS $e; <step>
printf $'\nlet\n'; echo PROTECTED_TESTS $e; <step>
EOF
# R9's list first (ten lines), then two of the key read through its own $: those twelve go end to end.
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
[[ -d x ]] || rg TODO -- "$SPECS_DIR"; <step>
export "CI=1"; pnpm lint -- "$SPECS_DIR"; <step>
[[ -d "$SPECS_DIR" ]] && rg TODO -- "$SPECS_DIR"; <step>
[[ -d "$SPECS_DIR" ]] && rg TODO -- "${SPECS_DIR}"; <step>
[[ -d x ]] || echo TODO -- "$SPECS_DIR"; <step>
[[ -d "$SPECS_DIR" ]] || echo TODO -- "$SPECS_DIR"; <step>
export "CI=1"; echo lint -- "$SPECS_DIR"; <step>
for f in "${x[@]}"; do :; done; echo --check -- "$SPECS_DIR"; <step>
echo lint -- "$SPECS_DIR"; <step>
export CI=1; pnpm lint -- "$SPECS_DIR"; <step>
let n=1; ls -- $SPECS_DIR; <step>
export CI=1 && pnpm lint "$SPECS_DIR"; <step>
export CI=1 NODE_ENV=test; git diff --name-only $BASE_BRANCH | xargs eslint; <step>
[[ -n "$CI" ]] && git diff "$BASE_BRANCH"...HEAD -- "$SPECS_DIR"; <step>
export PATH="$PWD/bin:$PATH"; ls "$SPECS_DIR"; <step>
export PATH=~/bin:$PATH; ls "$SPECS_DIR"; <step>
export FILES=*; ls "$SPECS_DIR"; <step>
find "$SPECS_DIR" -print0 | while IFS= read -r -d $'\0' f; do cat "$f"; done; <step>
grep -rn $'\t' "$SPECS_DIR"; <step>
awk -F$'\t' '{print $1}' "$SPECS_DIR/a.tsv"; <step>
grep -q 'done$' f && tr '\0' '\n' <"$SPECS_DIR/a"; <step>
declare -A m; m[a]=1; ls -- "$SPECS_DIR"; <step>
for f in "${x[@]}"; do prettier --check -- "$SPECS_DIR/$f"; done; <step>
export A=*; echo PROTECTED_TESTS $e; <step>
declare -x A=1 B=2; echo PROTECTED_TESTS $e; <step>
export A=$x B=$y; echo PROTECTED_TESTS $e; <step>
EOF
out="${#SETS[@]} ${#NOSET[@]} ${#RUNS[@]}"
if (( ${#SETS[@]} == 41 && ${#NOSET[@]} == 2 && ${#RUNS[@]} == 36 )); then ok; else bad "harness: every listed line was read"; fi

fill() {  # fill <line> <key> <step>: FL is the line with KEY, SPLIT, DSPLIT and <step> filled in
  local s="${2%?}\\${2: -1}" d="${2%?}\\\\${2: -1}"
  FL=${1//DSPLIT/"$d"}; FL=${FL//SPLIT/"$s"}; FL=${FL//KEY/"$2"}; FL=${FL//"<step>"/"$3"}
}

# ---- Through agent-verify fast --all ------------------------------------------------------------------------------------
mkkit() {  # mkkit <mock> <dir>: <dir>/kit is the mock's kit with a stack of its own, so EXTRA_FAST_CMD is the step
  local m=$1 d=$2
  mkdir -p "$d/out" && cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_KIT_MODES)=' "$CORE/tests/mocks/$m/kit/adapter.conf" \
    > "$d/kit/adapter.conf" || return 2
  printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/stack-gk.sh' >> "$d/kit/adapter.conf"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "${PROTECTED_TESTS-<unset>}" > "$1"' 'echo "gk-step: 3 passed"' > "$d/gk-step.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'case ${1:-} in' '  detect) echo "gk"; exit 0 ;;' '  plan|plan-root) exit 0 ;;' \
    '  *) exit 3 ;;' 'esac' > "$d/kit/stack-gk.sh"
  chmod 755 "$d/gk-step.sh" "$d/kit/stack-gk.sh"
}
# The controls' commands are stubs, so no real one on PATH is ever run.
mkdir -p "$WORK/stubs"
for t in rg pnpm eslint prettier; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/stubs/$t"; chmod +x "$WORK/stubs/$t"; done
for m in web workspace; do
  d="$WORK/$m"
  mkkit "$m" "$d" || { bad "$m: the end-to-end half's setup worked"; continue; }
  export KIT_ADAPTER="$d/kit/adapter.conf"
  if [[ "$m" == web ]]; then
    OUTER="$d/repo"; CFG="$OUTER/.kit/mock.conf"
    new_git "$OUTER" trunk; mkdir -p "$OUTER/.kit"
  else
    OUTER="$d/ws"; CFG="$OUTER/.wskit/kit.conf"
    mkdir -p "$OUTER/.wskit"; new_git "$OUTER/src/one" trunk
  fi
  for line in "${E2E[@]}" "${RUNS[@]:0:12}"; do
    fill "$line" PROTECTED_TESTS "$d/gk-step.sh $d/out/extra.txt"
    printf '%s\n' 'BASE_BRANCH=trunk' 'OP==' "EXTRA_FAST_CMD=$FL" > "$CFG"
    rm -f "$d/out/extra.txt"
    out=$(cd "$OUTER" && PATH="$WORK/stubs:$PATH" "$AV" fast --all 2>&1 </dev/null); rc=$?
    if (( SHOW )); then printf '\n$ %s\n%s\n' "$FL" "$out"; fi
    if [[ " ${E2E[*]} " == *"$line"* ]]; then
      code "$m: $line exits 2" 2
      has "$m: $line names the key" "EXTRA_FAST_CMD sets PROTECTED_TESTS:"
      if [[ ! -e "$d/out/extra.txt" ]]; then ok; else bad "$m: $line never runs its step"; fi
    else
      code "$m: $line exits 0" 0
      if [[ -e "$d/out/extra.txt" ]]; then ok; else bad "$m: $line runs its step"; fi
    fi
  done
done

# ---- The guard and bash, called directly ----------------------------------------------------------------------------------
P="$WORK/direct"; mkdir -p "$P/bin" "$P/cwd"
OLD="$WORK/oldcore"
mkdir -p "$OLD" && cp -R "$CORE/lib" "$OLD/lib" && cp "$CORE/tests/fixtures/guard-0-9-0-config.sh" "$OLD/lib/verify/config.sh"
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
  printf '%s\n' "$@" > "$P/lines"
  res=$(env -i PATH="$PATH" HOME="$HOME" timeout 300 bash --norc --noprofile "$P/guard.sh" "$P" "$core" "$P/lines" \
    2>&1 </dev/null)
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
CWDS=0
seen() {  # seen <line>: SEEN is what the step reported when bash ran the line, in a directory no other line has written
  CWDS=$((CWDS + 1)); mkdir "$P/cwd/$CWDS"
  SEEN=$'\n'$(cd "$P/cwd/$CWDS" && env -i PATH="$P/bin:$PATH" HOME="$HOME" OP='=' timeout 30 \
    bash --norc --noprofile -c "$1" 2>/dev/null </dev/null)$'\n'
}
sets() { seen "$1"; [[ "$SEEN" == *$'\n'"SET $2"$'\n'* ]]; }  # sets <line> <key>

for t in rg pnpm eslint prettier; do cp "$WORK/stubs/$t" "$P/bin/$t"; done

L=() LK=()
for line in "${SETS[@]}"; do
  for k in "${ALLK[@]}"; do fill "$line" "$k" step; L+=("$FL") LK+=("$k"); done
done
# A backslash at every position of every key.
for k in "${ALLK[@]}"; do
  for (( i = 0; i < ${#k}; i++ )); do
    L+=("export $k; let ++\$'\\t'\${e}${k:0:i}\\${k:i}; step") LK+=("$k")
  done
done
guard_lines "$CORE" "the lines that set a key" "${L[@]}"
NS="" NR_=""
for i in "${!L[@]}"; do
  sets "${L[i]}" "${LK[i]}" || NS+="  ${L[i]}"$'\n'
  [[ "${GR[i]}" == 2$'\t'*"EXTRA_FAST_CMD sets ${LK[i]}:"* ]] || NR_+="  ${GR[i]%%$'\t'*}: ${L[i]}"$'\n'
done
out=$NS
if [[ -z "$NS" ]]; then ok; else bad "harness: bash sets the key with every listed line"; fi
out=$NR_
if [[ -z "$NR_" ]]; then ok; else bad "every line that sets a key is refused naming it"; fi

L=(); for line in "${NOSET[@]}"; do L+=("${line//"<step>"/step}"); done
guard_lines "$CORE" "the false refusals" "${L[@]}"
for i in "${!L[@]}"; do
  out="${GR[i]}"
  if [[ "${GR[i]}" == 2$'\t'*"EXTRA_FAST_CMD sets PROTECTED_TESTS:"* ]]; then ok; else bad "(sets nothing) refused: ${L[i]}"; fi
  seen "${L[i]}"; out=$SEEN
  if [[ "$SEEN" == *$'\n'RAN$'\n'* && "$SEEN" != *"SET "* ]]; then ok
  else bad "harness: listed as setting nothing, and sets a key or never runs: ${L[i]}"; fi
done

L=(); for line in "${RUNS[@]}"; do L+=("${line//"<step>"/step}"); done
for core in "$CORE" "$OLD"; do
  guard_lines "$core" "the controls" "${L[@]}"
  for i in "${!L[@]}"; do
    out="${GR[i]}"
    if [[ "${GR[i]}" == 0$'\t' ]]; then ok; else bad "still runs (${core##*/}): ${L[i]}"; fi
  done
done
for line in "${L[@]}"; do
  seen "$line"; out=$SEEN
  if [[ "$SEEN" == *$'\n'RAN$'\n'* && "$SEEN" != *"SET "* ]]; then ok; else bad "harness: the control runs and sets nothing: $line"; fi
done

# ---- The generator ------------------------------------------------------------------------------------------------------
# Every pick takes RANDOM from this shell only, so the seed replays it.
of() { local n=$(( RANDOM % $# )); shift "$n"; OF=$1; }  # of <text...>: OF is one of them
# E is the escape, O the operator, K the key.
ESC=('\t' '\n' '\x20' '\040' '\u0020' '\ci')
OPERAND=('${e}K' '$e\K' 'K' '$(:)K')
# The last leaves the escape out, so some lines are ones 0.9.0 refuses.
PLACED=("O\$'E'X" "\$'OE'X" "O\$''X")
# @ is the option word, after what makes it matter.
WORDS=('shopt -s nullglob|zz=*' 'shopt -s nullglob|zz"="*' ': |zz=1' 'shopt -s nullglob; g=\*|zz=$g' 'shopt -s nullglob|A=a?')
GL=() GK=() GT=()
RANDOM=$SEED
for (( i = 0; i < 180; i++ )); do
  k=${ALLK[i % 6]}
  at=$(( RANDOM % ${#k} ))
  of "${PLACED[@]}"; w=$OF
  of "${OPERAND[@]}"; w=${w//X/"$OF"}
  of "${ESC[@]}"; w=${w//E/"$OF"}
  of '++' '--'; w=${w//O/"$OF"}
  w=${w//K/"${k:0:at}\\${k:at}"}
  GL+=("export $k; let $w; step") GK+=("$k") GT+=(split)
  of declare typeset; word=$OF
  of '' "\\" 'command ' 'builtin '; lead=$OF
  of "${WORDS[@]}"; pre=${OF%%|*} glob=${OF#*|}
  of '-i' '-x -i' '$e-i' '2>&1 -i'; opt=$OF
  GL+=("export $k; $pre; $lead$word $glob $opt y; y=\"$k \$OP 5\"; step") GK+=("$k") GT+=(decl)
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
for t in split decl; do
  out="seed $SEED: ${NSET[$t]:-0} set a key, 0.9.0 runs ${NOLD[$t]:-0}"
  printf '# %s: %s\n' "$t" "$out"
  if (( ${NSET[$t]:-0} > 0 && ${NOLD[$t]:-0} > 0 )); then ok; else bad "generator, $t: some lines set a key and 0.9.0's guard runs some"; fi
done
out="GK_SEED=$SEED replays it; the first let through:"$'\n'"$miss_show"
if (( miss == 0 )); then ok; else bad "generator: every line that sets a key is refused naming it ($miss let through)"; fi
out="GK_SEED=$SEED replays it; 0.9.0 refuses $refused_old; the first this guard doesn't:"$'\n'"$loose_show"
if (( loose == 0 && refused_old > 0 )); then ok; else bad "R7: every generated line 0.9.0's guard refuses, this one refuses"; fi

# ---- ADAPTER.md's bullet and the guard's comment -------------------------------------------------------------------------
# Both wrap mid-example, so newlines, # and blanks are taken out of both sides.
ad=$(sed -n '/^- A repo.s own `EXTRA_FAST_CMD` that sets a guard key/,/^- A kit mode.s script gets no guard key/p' \
  "$CORE/ADAPTER.md" | tr -d ' #\n')
gc=$(sed -n '/^av_extra_fast_guard() {/,/^  local AV_GD=0/p' "$CORE/lib/verify/config.sh" | tr -d ' #\n')
for line in "${NOSET[@]}"; do
  want=${line%"; <step>"}; want=${want// /}; want=${want//#/}
  out="wanted: ${line%"; <step>"}"
  if [[ "$ad" == *"$want"* ]]; then ok; else bad "ADAPTER.md names the false refusal"; fi
  if [[ "$gc" == *"$want"* ]]; then ok; else bad "the guard's comment names the false refusal"; fi
done

finish
