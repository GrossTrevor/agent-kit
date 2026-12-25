#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and the lines' literal text: nothing expands here
# core-0-9-1: the EXTRA_FAST_CMD guard's two properties (requirements.md R5 and R7; the listed lines are in
# tests/test-verify-guard-holes-0-9-1.sh).
#   R5: seeded lines that put R1-R4's forms (brace groups, positional parameters, arithmetic in a subscript, a substring, an
#       integer declaration or an array's list, a string with no confident end) together with 0.8.0's (split keys, empty
#       expansions, 33 levels of nesting after the key): every line with which bash sets a guard key for the step is
#       refused. Not vacuous: lines must set a key, some of them past 32 levels, and 0.9.0's guard must run some of both.
#   R7: nothing loosens. Every line 0.9.0's guard refuses, this one refuses: over the generated lines, whether they set a
#       key or not, and over the lines the 15 guard files from before 0.9.1 hold.
# 0.9.0's guard is tests/fixtures/guard-0-9-0-config.sh, a byte-for-byte copy of lib/verify/config.sh at the tag v0.9.0
# (`git show v0.9.0:lib/verify/config.sh`), sourced from a scratch core in its own child. It is shown to be the one that
# loaded: it runs B-119's line.
# GK_SEED and GK_LINES change the seed and the number of lines; a failure prints both. Needs no git history. Synthetic
# data only; nothing reaches the network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
ALLK=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS VENDORED_PATHS IDENTIFIER_PATTERNS)
SEED=${GK_SEED:-91191}
GEN=${GK_LINES:-6000}
REPLAY="GK_SEED=$SEED GK_LINES=$GEN replays it"
FIXTURE="$CORE/tests/fixtures/guard-0-9-0-config.sh"
P="$WORK/prop"; mkdir -p "$P/bin" "$P/cwd"
OLD="$WORK/oldcore"
mkdir -p "$OLD" && cp -R "$CORE/lib" "$OLD/lib" && cp "$FIXTURE" "$OLD/lib/verify/config.sh"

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
  printf '%s\t%s\n' "$r" "${o//$'\n'/ }"
  n=$((n + 1))
done < "$3"
echo "end $n"
EOF
guard_file() {  # guard_file <core> <lines> <results>
  env -i PATH="$PATH" HOME="$HOME" timeout 1800 bash --norc --noprofile "$P/guard.sh" "$P" "$1" "$2" > "$3" 2>&1 </dev/null
}
{
  printf '%s\n' '#!/usr/bin/env bash'
  printf 'for k in %s; do\n' "${ALLK[*]}"
  printf '%s\n' '  [[ -z "${!k+x}" ]] || printf "SET %s\n" "$k"' 'done'
} > "$P/bin/step"
chmod 755 "$P/bin/step"
sets() {  # sets <line> <key>: 0 when bash, running the line, puts <key> in the step's environment
  local v
  v=$(cd "$P/cwd" && env -i PATH="$P/bin:$PATH" HOME="$HOME" OP='=' SFX='=x' timeout 30 \
    bash --norc --noprofile -c "$1" 2>/dev/null </dev/null)
  [[ $'\n'"$v"$'\n' == *$'\n'"SET $2"$'\n'* ]]
}
out="PROTECTED_TESTS=x step, and two lines that set nothing"
if sets 'PROTECTED_TESTS=x step' PROTECTED_TESTS && ! sets 'export PROTECTED_TESTS; step' PROTECTED_TESTS \
  && ! sets 'set -a; : $PROTECTED_TESTS; step' PROTECTED_TESTS; then ok
else bad "harness: the child bash tells a line that sets a key from one that doesn't"; fi

# ---- The generator. Every pick takes RANDOM from this shell only, so the seed replays it. ----------------------------------
# The nesting must expand to nothing: filler that leaves one character makes another name, and no line would set the key.
DEEP=""; for (( i = 0; i < 33; i++ )); do DEEP+='${e:-'; done; for (( i = 0; i < 33; i++ )); do DEEP+='}'; done
CASEQ='$"x$(case x in x) :;; esac)"'  # its end can't be found with confidence
EMPTY=('$e' '${e}' '$(:)' '`:`' '$1' '$@' "''" '""' '${e:-}' '$(case x in x) :;; esac)')
MID=('' '' '' '' "$DEEP" "$DEEP" "\$e$DEEP" "''$DEEP" '$e' '$(:)' '"$e"' "''" "$CASEQ")
BPRE=('' '$1' '$9' '$1$2' '$e' '$@' "''" '$(:)' '${e:-}')
BEFORE=('' 'X,' 'X,{Y,' '{X,Z},' '"a b",' "'a b'," 'a\ b,' '$(: a b),' '${e# b},' '{')
AFTER=(',X}=x' '}=x' ',X}$SFX' ',X}{=x,}' ',{Y,Z}}=x' '}}=x' ',X}+=x')
OPS=('++$1' '--$1' '-- $1' '++ $1' '++$1$2' '++${e}' '--$@' '++$(:)' '++`:`' '-- ${e}' '++$*$e' '++' '--')
SUB=('KEY $OP 5' '-- KEY' '++ KEY' '$1KEY $OP 5' '--${e}KEY' 'KEY $OP 5' '++$1KEY')
ARITH=('a=(1); : ${a[@@]}; step' 'a[@@]=1; step' 'x=abc; : ${x: @@}; step' 'x=abc; : ${x:0:@@}; step'
  'declare -i y; y="@@"; step' 'declare +x -i y; y="@@"; step' 'typeset -xi y; y="@@"; step' 'a=([@@]=1); step'
  'f() { local -i y; y="@@"; }; f; step' "test -v 'a[@@]'; step" '((@@)); step' 'let "@@"; step' ': $((@@)); step')
# The free half joins any part to any other, so most of its lines set nothing: they are R7's.
FPRE=('' '$1' '$9' '{' '{X,' '{X,{Y,' '{"a b",' '{$(: a b),' '"' '$@' '$e' "''" '$$' "\\" '{$1' '++$1' '++${e}' '--')
FSUF=('=x' ',X}=x' '}=x' '}}=x' ',X}$SFX' ',X}{=x,}' '{=x,}' '$SFX' '+=x' '"=x' ' $OP 5' '++' '')
FWR=('env @@ step' 'export @@; step' 'set -a; ((@@)); step' 'set -a; a=(1); : ${a[@@]}; step' 'set -a; x=abc; : ${x: @@}; step'
  'set -a; a[@@]=1; step' 'set -a; declare -i y; y="@@"; step' 'set -a; let "@@"; step' '@@ step' 'set -a; a=([@@]=1); step')
pk() { PK=$(( RANDOM % $1 )); }
of() { pk $#; shift "$PK"; OF=$1; }  # of <text...>: OF is one of them
spelled() {  # spelled <key>: SP is the key, plain half of the time
  local k=$1
  pk 8
  case $PK in
    0) SP="${k%_*}_\"${k##*_}\"" ;;
    1) SP="${k:0:${#k}-1}\\${k: -1}" ;;
    2) SP="${k%_*}_\$'${k##*_}'" ;;
    3) SP="${k:0:3}''${k:3}" ;;
    *) SP=$k ;;
  esac
}
gen_line() {  # gen_line <key>: LN is a line that may set the key, DP 1 when the nesting is right after it
  local k=$1 w mid
  spelled "$k"; of "${MID[@]}"; mid=$OF
  DP=0; [[ "$mid" == *"$DEEP"* ]] && DP=1
  pk 8
  case $PK in
    0|1|2)  # R1, with R2 inside the group
      of "${BEFORE[@]}"; w="{$OF"; of "${BPRE[@]}"; w+="$OF$SP$mid"; of "${AFTER[@]}"; w+=$OF
      pk 2; if (( PK )); then LN="env $w step"; else LN="export $w; step"; fi ;;
    3)  # R2, and an operator's rule
      of "${BPRE[@]}"; w="$OF$SP$mid"; pk 3; case $PK in 0) w+='=x' ;; 1) w+='$SFX' ;; *) w+='{=x,}' ;; esac
      pk 2; if (( PK )); then LN="env $w step"; else LN="export $w; step"; fi ;;
    4)  # R2, ++ and -- with parameters or any expansion between them and the key
      of "${OPS[@]}"; w="$OF$SP$mid"; pk 3
      case $PK in 0) LN="export $k; (($w)); step" ;; 1) LN="export $k; let \"$w\"; step" ;; *) LN="set -a; : \$(($w)); step" ;; esac ;;
    5|6)  # R3, and arithmetic R3 reads
      of "${SUB[@]}"; w=${OF//KEY/"$SP$mid"}; of "${ARITH[@]}"; LN="export $k; ${OF//@@/"$w"}" ;;
    7)  # any part next to any other
      of "${FPRE[@]}"; w="$OF$SP"; of "${EMPTY[@]}"; pk 2; (( PK )) && w+=$OF
      w+=$mid; of "${FSUF[@]}"; w+=$OF; of "${FWR[@]}"; LN=${OF//@@/"$w"} ;;
  esac
}

# ---- R7's lines from the guard files that came before 0.9.1 ---------------------------------------------------------------
# Every text line that names a key, as it stands (their here-documents hold one line each), and every line they build with a
# call or an append at the start of a line (`TAB+=("Q1|SPECS_DIR|echo ...")`, `refused <label> <key> <line>`), read back by
# running just those lines in an empty child bash whose functions print their arguments.
LOCKED=(test-verify-config-guard-keys-review-s3 test-verify-config-guard-keys test-verify-guard-cost-0-8-0
  test-verify-guard-keys-0-6-2 test-verify-guard-keys-b68-0-8-0 test-verify-guard-keys-b68-r10-0-8-0
  test-verify-guard-keys-b68-r9-0-8-0 test-verify-guard-keys-d13-0-6-2 test-verify-guard-keys-d13-r7-0-6-2
  test-verify-guard-keys-d13-r8-0-6-2 test-verify-guard-r1-0-8-0 test-verify-guard-r2-0-8-0 test-verify-guard-r3-0-8-0
  test-verify-guard-r4-0-8-0 test-verify-guard-structural-0-8-0)
cat > "$P/built.sh" <<'EOF'
#!/usr/bin/env bash
# built.sh <test file>: the guard lines the file builds, one per line
X=step TAB=() F1L=() F2L=() F3L=()
refused() { printf '%s\n' "$@"; }
add() { printf '%s\n' "${@:2}"; }
call='^[[:space:]]*(refused|add)[[:space:]]+["'\'']'
own='^((rep|nest|nest_open|nest_br)(\(\)|[[:space:]])|[A-Z][0-9][0-9]=|(TAB|F[123]L)\+=\()'
while IFS= read -r l; do
  [[ "$l" =~ $call || "$l" =~ $own ]] && eval "$l"
done < "$1"
for l in "${TAB[@]}" "${F1L[@]}" "${F2L[@]}" "${F3L[@]}"; do
  while [[ "$l" =~ ^(d?[A-Z][A-Za-z0-9:_]*|-)\|(.*)$ ]]; do l=${BASH_REMATCH[2]}; done
  printf '%s\n' "$l"
done
EOF
LINES_IN=0
declare -A SEEN=()
CORP=() KIND=()
take() {  # take <kind> <text>: one more line for the corpus, once; a text of over 1,024 bytes is refused unread by both
  local l=$2
  l=${l//"<step>"/step}
  [[ -n "$l" && -z "${SEEN[$l]+x}" && ${#l} -le 1024 && "$l" != *$'\n'* ]] || return 0
  SEEN[$l]=1; CORP+=("$l"); KIND+=("$1"); LINES_IN=$((LINES_IN + 1))
}
nob="" nbuilt=0
for f in "${LOCKED[@]}"; do
  tf="$CORE/tests/$f.sh"
  if [[ ! -r "$tf" ]]; then nob+="$f is missing"$'\n'; continue; fi
  while IFS= read -r l; do
    [[ "$l" == *_* ]] || continue
    take "LOCKED|$f" "${l#"${l%%[![:space:]]*}"}"
  done < "$tf"
  mapfile -t BT < <(cd "$P/cwd" && env -i PATH="$P/bin:$PATH" HOME="$HOME" timeout 60 bash --norc --noprofile "$P/built.sh" "$tf" 2>/dev/null </dev/null)
  b0=$LINES_IN
  for l in "${BT[@]}"; do take "BUILT|$f" "$l"; done
  nbuilt=$((nbuilt + LINES_IN - b0))
done
out=$nob
if [[ -z "$nob" ]]; then ok; else bad "R7 harness: every guard file from before 0.9.1 was read"; fi

# ---- The generated lines -----------------------------------------------------------------------------------------------------
RANDOM=$SEED
NL0=${#CORP[@]}
GL=() GK=() GD=()
for (( i = 0; i < GEN; i++ )); do
  k=${ALLK[i % 6]}
  gen_line "$k"
  GL+=("$LN") GK+=("$k") GD+=("$DP")
done
mark() {  # mark <first> <last>: the numbers of the lines in that range with which bash sets their key
  local i
  for (( i = $1; i < $2; i++ )); do if sets "${GL[i]}" "${GK[i]}"; then echo "$i"; fi; done
}
JOBS=4 per=$(( (GEN + 3) / 4 ))
for (( j = 0; j < JOBS; j++ )); do
  to=$(( (j + 1) * per )); (( to > GEN )) && to=$GEN
  mark "$((j * per))" "$to" > "$P/sets.$j" &
done
wait
declare -A GSET=()
for (( j = 0; j < JOBS; j++ )); do while read -r i; do GSET[$i]=1; done < "$P/sets.$j"; done
CORP+=("${GL[@]}")

# ---- Both guards over every line --------------------------------------------------------------------------------------------
N=${#CORP[@]}
printf '%s\n' "${CORP[@]}" > "$P/corpus"
printf '%s\n' 'env {PROTECTED_TESTS,X}=x step' >> "$P/corpus"  # B-119's line, last: only 0.9.0's guard runs it
guard_file "$CORE" "$P/corpus" "$P/new" &
guard_file "$OLD" "$P/corpus" "$P/old" &
wait
mapfile -t NEWR < "$P/new"; mapfile -t OLDR < "$P/old"
out="new: ${NEWR[*]: -1}, 0.9.0: ${OLDR[*]: -1}, wanted: end $((N + 1))"
if [[ "${NEWR[N + 1]:-}" == "end $((N + 1))" && "${OLDR[N + 1]:-}" == "end $((N + 1))" ]]; then ok
else bad "harness: both guards read every line"; fi
out="0.9.0's guard on env {PROTECTED_TESTS,X}=x step: ${OLDR[N]:-missing}"
if [[ "${OLDR[N]:-}" == 0$'\t' ]] && cmp -s "$FIXTURE" "$OLD/lib/verify/config.sh"; then ok
else bad "R7 harness: the frozen guard is the one that loaded (it runs B-119's line)"; fi

short() { SH=${1//"$DEEP"/<33 deep>}; }
nset=0 ndeep=0 oldrun=0 olddeep=0 miss=0 miss_show=""
for (( i = 0; i < GEN; i++ )); do
  [[ -n "${GSET[$i]+x}" ]] || continue
  r=${NEWR[NL0 + i]:-missing} ro=${OLDR[NL0 + i]:-missing}
  nset=$((nset + 1)); (( GD[i] )) && ndeep=$((ndeep + 1))
  if [[ "$ro" == 0$'\t'* ]]; then oldrun=$((oldrun + 1)); (( GD[i] )) && olddeep=$((olddeep + 1)); fi
  if [[ "$r" != 2$'\t'*"EXTRA_FAST_CMD sets ${GK[i]}:"* ]]; then
    miss=$((miss + 1)); short "${GL[i]}"
    (( miss <= 25 )) && miss_show+="  exit ${r%%$'\t'*}: $SH"$'\n'
  fi
done
printf '# R5: seed %s, %d lines, %d set a key (%d past the depth limit); 0.9.0 runs %d of them (%d past it)\n' \
  "$SEED" "$GEN" "$nset" "$ndeep" "$oldrun" "$olddeep"
tally="seed $SEED ($REPLAY): $nset set a key, $ndeep past the depth limit; 0.9.0's guard runs $oldrun and $olddeep"
out=$tally
if (( nset > 0 )); then ok; else bad "R5 isn't vacuous: some generated lines set a key"; fi
if (( ndeep > 0 )); then ok; else bad "R5 isn't vacuous: some lines past 32 levels of nesting set a key"; fi
if (( oldrun > 0 )); then ok; else bad "R5 isn't vacuous: 0.9.0's guard runs some of the lines that set a key"; fi
if (( olddeep > 0 )); then ok; else bad "R5 isn't vacuous: 0.9.0's guard runs some of those past 32 levels"; fi
out="$tally; the first let through:"$'\n'"$miss_show"
if (( miss == 0 )); then ok; else bad "R5: every generated line that sets a guard key is refused naming it ($miss of $nset let through; $REPLAY)"; fi

loose=0 loose_show="" odd=0 odd_show="" refl=0 refb=0 refg=0
for (( i = 0; i < N; i++ )); do
  r=${NEWR[i]:-missing} ro=${OLDR[i]:-missing} kd=${KIND[i]:-GEN}
  if [[ "$ro" == 2$'\t'* ]]; then
    case $kd in LOCKED*) refl=$((refl + 1)) ;; BUILT*) refb=$((refb + 1)) ;; *) refg=$((refg + 1)) ;; esac
    if [[ "$r" != 2$'\t'* ]]; then
      loose=$((loose + 1)); short "${CORP[i]}"
      (( loose <= 25 )) && loose_show+="  [$kd] exit ${r%%$'\t'*}: $SH"$'\n'
    fi
  fi
  if [[ "$r" != [02]$'\t'* ]]; then
    odd=$((odd + 1)); short "${CORP[i]}"
    (( odd <= 12 )) && odd_show+="  [$kd] exit ${r%%$'\t'*}: $SH"$'\n'
  fi
done
printf '# R7: 0.9.0 refuses %d lines as the older guard files hold them, %d they build (of %d), %d generated\n' "$refl" "$refb" "$nbuilt" "$refg"
out="as they stand $refl, built $refb, generated $refg"
if (( refl >= 300 && refb >= 150 && refg > 0 )); then ok
else bad "R7 isn't vacuous: 0.9.0's guard refuses many lines of the older guard files (300 as they stand, 150 built) and generated ones"; fi
out="$REPLAY; the first that 0.9.0 refuses and this guard doesn't:"$'\n'"$loose_show"
if (( loose == 0 )); then ok; else bad "R7: every line 0.9.0's guard refuses, this one refuses ($loose of $((refl + refb + refg)) let through; $REPLAY)"; fi
out="$REPLAY; the first:"$'\n'"$odd_show"
if (( odd == 0 )); then ok; else bad "R8: the guard gives exit 0 or 2 on every line ($odd of $N didn't; $REPLAY)"; fi

finish
