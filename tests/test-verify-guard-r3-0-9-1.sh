#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the lines' literal text: nothing expands here
# core-0-9-1, fix round 3: review r3's two openings in the EXTRA_FAST_CMD guard.
#   A $'..' escape between ++ or -- and a key hides the expansion before it.
#   A glob or a tilde among a declaration's option words may be, or hide, -i.
#   SETS:  lines with which bash sets a guard key: shown to set it in a child bash, then refused naming it, for every
#          key. One line per opening also goes through agent-verify fast --all.
#   NOSET: lines that set nothing and are refused all the same, named by ADAPTER.md and the guard's comment.
#   RUNS:  controls that still run here and on 0.9.0, the last three holding bash to "no option is read after a name".
# In a line, KEY is the guard key. OP is "=" in the environment (in the config, end to end). Needs no git history.
# Synthetic data only; nothing reaches the network. SHOW=1 prints each end-to-end run. GK_SEED replays the generator.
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
SEED=${GK_SEED:-4931}
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"
done

# The escape lines first, then the declaration lines: the end-to-end half takes the first of each.
SETS=()
mapfile -t SETS <<'EOF'
export KEY; let ++$'\t'${e}KEY; <step>
export KEY; let ++$'\n'${e}KEY; <step>
export KEY; let ++$'\x20'${e}KEY; <step>
export KEY; let ++$'\040'$e"KEY"; <step>
export KEY; let --$'\t'$1KEY; <step>
export KEY; let -- --$'\t'$@KEY; <step>
export KEY; let $'++\t'${e}KEY; <step>
export KEY; let ++${e}$'\t'KEY; <step>
export KEY; let ++$'\u0020'${e}KEY; <step>
export KEY; let ++$'\ci'${e}KEY; <step>
export KEY; : $'; x'; let ++$'\t'${e}KEY; <step>
export KEY; let ++$'\040\040'$@KEY; <step>
export KEY; let ++$'\t'KEY; <step>
export KEY; : >-i; declare ?i y; y="KEY $OP 5"; <step>
export KEY; HOME=-i; declare ~ y; y="KEY $OP 5"; <step>
export KEY; HOME=-i; declare -x ~ y; y="KEY $OP 5"; <step>
export KEY; : >-i; declare -? y; y="KEY $OP 5"; <step>
export KEY; : >-i; declare -x -? y; y="KEY $OP 5"; <step>
export KEY; : >-i; declare -* y; y="KEY $OP 5"; <step>
export KEY; : >-i; declare * y; y="KEY $OP 5"; <step>
export KEY; : >-i; declare -[i] y; y="KEY $OP 5"; <step>
export KEY; PWD=-i; declare ~+ y; y="KEY $OP 5"; <step>
export KEY; OLDPWD=-i; declare ~- y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; declare zz? -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; declare zz* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; declare -x zz[0] -i y; y="KEY $OP 5"; <step>
export KEY; : >-x; declare ?x -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; declare zz-=* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; declare zz.=* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; declare zz"="* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; typeset zz? -i y; y="KEY $OP 5"; <step>
export KEY; f() { shopt -s nullglob; local zz? -i y; y="KEY $OP 5"; <step>; }; f
export KEY; : >-i; shopt -s extglob; eval 'declare +(-i) y'; y="KEY $OP 5"; <step>
export KEY; : >-i; shopt -s extglob; eval 'declare @(-i) y'; y="KEY $OP 5"; <step>
export KEY; : >-i; shopt -s extglob; eval 'declare !(zz) y'; y="KEY $OP 5"; <step>
EOF
E2E=("${SETS[0]}" "${SETS[13]}")
NOSET=()
mapfile -t NOSET <<'EOF'
printf $'\nPROTECTED_TESTS=x\n' >f; <step>
export "A=1"; echo PROTECTED_TESTS $e; <step>
export ~x; echo PROTECTED_TESTS $e; <step>
declare -p zz?; echo PROTECTED_TESTS $e; <step>
grep 'export ' f; echo PROTECTED_TESTS $e; <step>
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
export A=*; echo PROTECTED_TESTS $e; <step>
export PATH=$PATH:x; echo PROTECTED_TESTS $e; <step>
export A; echo PROTECTED_TESTS $e; <step>
declare -x A=1 B=2; echo PROTECTED_TESTS $e; <step>
readonly A && echo PROTECTED_TESTS $e; <step>
export PATH="$PATH:x"; echo PROTECTED_TESTS $e; <step>
printf $'a\tb\n'; echo PROTECTED_TESTS $e; <step>
ls zz?; echo PROTECTED_TESTS $e; <step>
declare y -i z; y="PROTECTED_TESTS $OP 5"; <step>
declare - -i y; y="PROTECTED_TESTS $OP 5"; <step>
declare + -i y; y="PROTECTED_TESTS $OP 5"; <step>
EOF
out="${#SETS[@]} ${#NOSET[@]} ${#RUNS[@]}"
if (( ${#SETS[@]} == 35 && ${#NOSET[@]} == 5 && ${#RUNS[@]} == 21 )); then ok; else bad "harness: every listed line was read"; fi

fill() {  # fill <line> <key> <step>: FL is the line with KEY and <step> filled in
  FL=${1//KEY/"$2"}; FL=${FL//"<step>"/"$3"}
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
  for line in "${E2E[@]}" "echo PROTECTED_TESTS; <step>"; do
    fill "$line" PROTECTED_TESTS "$d/gk-step.sh $d/out/extra.txt"
    printf '%s\n' 'BASE_BRANCH=trunk' 'OP==' "EXTRA_FAST_CMD=$FL" > "$CFG"
    rm -f "$d/out/extra.txt"
    out=$(cd "$OUTER" && "$AV" fast --all 2>&1 </dev/null); rc=$?
    if (( SHOW )); then printf '\n$ %s\n%s\n' "$FL" "$out"; fi
    if [[ "$line" != "echo "* ]]; then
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

L=() LK=()
for line in "${SETS[@]}"; do
  for k in "${ALLK[@]}"; do fill "$line" "$k" step; L+=("$FL") LK+=("$k"); done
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
# E is the escape, O the operator, K the key, X the operand.
ESC=('\t' '\n' '\x20' '\040' '\u0020' '\U00000020' '\ci' '\r' "\\\\")
OPERAND=('${e}K' '$e"K"' '$1K' '$@K' 'K' '${e}'"\$'E'"'K')
PLACED=("O\$'E'X" "\$'OE'X" "O\$'EE'X")
WRAP=('let X' '((X))' 'a=(1); : ${a[X]}' 'x=abc; : ${x: X}')
# @ is the option word, after what makes it matter.
WORDS=(':|zz?' 'shopt -s nullglob|zz*' 'shopt -s nullglob|zz[0]' ': >-i|?i' ': >-i|-?' ': >-i|-*' ': >-i|*' ': >-i|-[i]'
  'HOME=-i|~' 'PWD=-i|~+' 'OLDPWD=-i|~-' 'shopt -s nullglob|zz-=*' ':|A=*' ':|z')
GL=() GK=() GT=()
RANDOM=$SEED
for (( i = 0; i < 240; i++ )); do
  k=${ALLK[i % 6]}
  of "${PLACED[@]}"; w=$OF
  of "${OPERAND[@]}"; w=${w//X/"$OF"}
  of "${ESC[@]}"; w=${w//E/"$OF"}
  of '++' '--'; w=${w//O/"$OF"}
  w=${w//K/"$k"}
  of "${WRAP[@]}"; ln=${OF//X/"$w"}
  GL+=("export $k; $ln; step") GK+=("$k") GT+=(escape)
  of declare typeset local; word=$OF
  of '' '-x ' '-g ' '-x -g '; opts=$OF
  of "${WORDS[@]}"; pre=${OF%%|*} glob=${OF#*|}
  of ' y' ' -i y'
  ln="$pre; $word $opts$glob$OF; y=\"$k \$OP 5\""
  [[ "$word" != local ]] || ln="f() { $ln; }; f"
  GL+=("export $k; $ln; step") GK+=("$k") GT+=(decl)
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
for t in escape decl; do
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
