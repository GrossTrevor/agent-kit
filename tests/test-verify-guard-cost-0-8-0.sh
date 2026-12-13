#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and the lines' literal text: nothing expands here
# core-0-8-0-guard (B-90, B-96; review r3 of core-0-8-0-verify): the EXTRA_FAST_CMD guard's 1,024-byte cap and its cost
# (requirements.md R4-R6; design.md §4; plan.md Needs attention 3 and 6).
#   R4: a 1,024-byte benign line runs; a 1,025-byte one is refused before any scan ("EXTRA_FAST_CMD is over 1024 bytes
#       (1025)", even when it sets a guard key); bytes are counted, not characters, under LC_ALL=C.UTF-8 too; through
#       $CORE/bin/agent-verify fast --all on scratch copies of both mocks (the r10 file's mkkit harness) the 1,025-byte
#       line exits 2 and the step never runs, and the 1,024-byte one runs it.
#   R6: review r3's worst shapes at the cap (SPECS_DIR"$(, $SPECS_DIR"$(, $SPECS_DIR${ and $PROTECTED_TESTS"$( repeated
#       and cut to exactly 1,024 bytes), 500 unclosed ${ and $( after $SPECS_DIR (1,015 bytes), 336 unclosed "$(
#       (1,023 bytes) and 500 (1,515 bytes, over the cap): each decided (exit 0 or 2, never 139) within 5 s, timed with
#       EPOCHREALTIME around the call inside the child, and printed as "# cost <shape>: <seconds> s".
#   B-90: echo SPECS_DIR and 2,000 ${ (4,014 bytes) exits 2 with the cap's message, never 139 (S6's exit criterion).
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
unset "${GUARD4[@]}" "${NEW2[@]}" GK_SENTINEL GK_OK AV_GUARD_INHERITED SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX E2E_CMD E2E_FRAMEWORK E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE VALUE_EXCLUDE \
  CORE_HOME KIT_DIR ROOT LOGDIR MODE VERBOSE AV_KIT_MODE AV_MODE MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG \
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH e s x y SUFFIX AV_GD
AV="$CORE/bin/agent-verify"
CAP=1024 BOUND_US=5000000
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\necho "%s stub: $*" >> %q\nexit 0\n' "$t" "$WORK/stub-calls" > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done

nbytes() { local LC_ALL=C; NBY=${#1}; }  # nbytes <text>: NBY is its length in bytes
nchars() { local LC_ALL=C.UTF-8; NCH=${#1}; }  # nchars <text>: NCH is its length in UTF-8 characters
pad() {  # pad <text> <bytes>: PD is <text>, then " a" and "a" up to exactly <bytes> bytes
  PD=$1; nbytes "$PD"
  while (( NBY + 2 <= $2 )); do PD+=' a'; NBY=$((NBY + 2)); done
  while (( NBY < $2 )); do PD+='a'; NBY=$((NBY + 1)); done
}
rep() { RP=""; local i; for (( i = 0; i < $2; i++ )); do RP+=$1; done; }  # rep <text> <n>: RP is <text> <n> times
cut_to() {  # cut_to <prefix> <unit> <bytes>: CT is <prefix> and <unit> repeated, cut to exactly <bytes> bytes (ASCII)
  CT=$1
  while (( ${#CT} < $3 )); do CT+=$2; done
  CT=${CT:0:$3}
}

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
  if (( SHOW )); then printf '\n$ (%s) %s\n%s\n' "$d" "$*" "${out:0:2000}"; fi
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

# ---- R4 through agent-verify fast --all, on one mock: 1,025 bytes refused, 1,024 bytes runs ----------------------------
run_mock() {
  local m=$1 d="$WORK/$1" X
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
    printf '%s\n' 'VENDORED_PATHS=a.test.js' 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+' 'PROTECTED_TESTS=checks/*' \
      'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'LOCAL_DB_HOSTS=db.invalid' 'GK_SENTINEL=kept' \
      "EXTRA_FAST_CMD=$1" "E2E_CMD=$STEP $O/e2e.txt" > "$CFG"
  }
  X="$STEP $O/extra.txt"
  pad "$X" $((CAP + 1)); local over=$PD
  pad "$X" "$CAP"; local atcap=$PD
  nbytes "$over"; out="${#over} characters"
  if (( NBY == CAP + 1 )); then ok; else bad "$m R4 harness: the long line is $((CAP + 1)) bytes (got $NBY)"; fi
  cfg "$over"
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R4: a $((CAP + 1))-byte EXTRA_FAST_CMD exits 2" 2
  has "$m R4: a $((CAP + 1))-byte EXTRA_FAST_CMD names the cap and its length" "EXTRA_FAST_CMD is over $CAP bytes \\($((CAP + 1))\\)"
  absent "$m R4: a $((CAP + 1))-byte EXTRA_FAST_CMD never runs its step" "$O/extra.txt"
  cfg "$atcap"
  clean_out
  at "$OUTER" "$AV" fast --all
  code "$m R4: a $CAP-byte EXTRA_FAST_CMD exits 0" 0
  envfile "$m R4: a $CAP-byte EXTRA_FAST_CMD runs its step, with no guard key" "$O/extra.txt" \
    PROTECTED_TESTS='<unset>' BASE_BRANCH='<unset>'
  cfg "$X"
  unset KIT_ADAPTER
}

run_mock web
run_mock workspace

# ---- The guard, called directly ------------------------------------------------------------------------------------------
P="$WORK/prop"; mkdir -p "$P"
cat > "$P/tguard.sh" <<'EOF'
#!/usr/bin/env bash
# tguard.sh <logdir> <core> <file>: the guard on the file's one line, timed: "<exit>\t<microseconds>\t<output>"
set -uo pipefail
MODE=fast LOGDIR=$1
. "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || { echo "cannot source"; exit 9; }
ulimit -c 0 2>/dev/null || true
l=""
IFS= read -r l < "$3" || [[ -n "$l" ]] || { echo "no line"; exit 9; }
t0=$EPOCHREALTIME
o=$(EXTRA_FAST_CMD=$l; av_extra_fast_guard 2>&1); r=$?
t1=$EPOCHREALTIME
t0=${t0//[!0-9]/} t1=${t1//[!0-9]/}
o=${o//$'\n'/ }
printf '%s\t%s\t%s\n' "$r" "$((10#$t1 - 10#$t0))" "$o"
EOF
n=0
guard1() {  # guard1 <line> [<VAR=value>...]: the guard on <line> in its own child; GX exit, GUS microseconds, GO output
  local res line f
  n=$((n + 1)); f="$P/line$n"
  printf '%s\n' "$1" > "$f"
  res=$(env -i PATH="$PATH" HOME="$HOME" "${@:2}" timeout 60 bash --norc --noprofile "$P/tguard.sh" "$P" "$CORE" "$f" 2>&1 </dev/null)
  GRC=$?
  line=$(grep -E $'^[0-9]+\t[0-9]+\t' <<<"$res" | tail -n 1)
  GX=${line%%$'\t'*}; line=${line#*$'\t'}; GUS=${line%%$'\t'*}; GO=${line#*$'\t'}
  [[ -n "$GX" ]] || { GX="none (child exit $GRC)"; GUS=0; GO=$res; }
  out="exit $GX, ${GUS} us: ${GO:0:300}"
}
secs() { SECS="$(( $1 / 1000000 )).$(printf '%03d' $(( $1 % 1000000 / 1000 )))"; }  # secs <microseconds>

# R4: the cap, in bytes, before any scan
pad 'true' "$CAP"; L1024=$PD
pad 'true' $((CAP + 1)); L1025=$PD
pad 'env PROTECTED_TESTS=x true' $((CAP + 1)); K1025=$PD
E=$'\xc3\xa9'  # a two-byte letter
rep "$E" 509; U1024="true $RP"a
rep "$E" 510; U1025="true $RP"
for v in L1024 L1025 K1025 U1024 U1025; do
  want=$CAP; [[ "$v" == *1025 ]] && want=$((CAP + 1))
  nbytes "${!v}"; out="$v: $NBY bytes"
  if (( NBY == want )); then ok; else bad "R4 harness: $v is $want bytes (got $NBY)"; fi
done
nchars "$U1025"; out="$NCH characters"
if (( NCH < CAP )); then ok; else bad "R4 harness: the multibyte line has fewer than $CAP characters (got $NCH; is C.UTF-8 installed?)"; fi

guard1 "$L1024"
if [[ "$GX" == 0 && -z "$GO" ]]; then ok; else bad "R4: a $CAP-byte benign line runs (guard exit 0)"; fi
guard1 "$L1025"
if [[ "$GX" == 2 && "$GO" == *"EXTRA_FAST_CMD is over $CAP bytes ($((CAP + 1)))"* ]]; then ok
else bad "R4: a $((CAP + 1))-byte line is refused: EXTRA_FAST_CMD is over $CAP bytes ($((CAP + 1)))"; fi
guard1 "$K1025"
if [[ "$GX" == 2 && "$GO" == *"EXTRA_FAST_CMD is over $CAP bytes ($((CAP + 1)))"* && "$GO" != *"EXTRA_FAST_CMD sets"* ]]; then ok
else bad "R4: a $((CAP + 1))-byte line that sets PROTECTED_TESTS gets the cap's message, before any scan"; fi
guard1 "$U1024" LC_ALL=C.UTF-8
if [[ "$GX" == 0 && -z "$GO" ]]; then ok; else bad "R4: under LC_ALL=C.UTF-8, a $CAP-byte line of two-byte letters runs (guard exit 0)"; fi
guard1 "$U1025" LC_ALL=C.UTF-8
if [[ "$GX" == 2 && "$GO" == *"EXTRA_FAST_CMD is over $CAP bytes ($((CAP + 1)))"* ]]; then ok
else bad "R4: under LC_ALL=C.UTF-8, a $((CAP + 1))-byte line of fewer than $CAP characters is refused, its bytes counted"; fi

# R6 and B-90: each shape decided within 5 s, never 139; the time printed for the lead's exit criterion (2 s)
SHAPES=() SLINES=() SWANT=()
shape() { SHAPES+=("$1"); SLINES+=("$2"); SWANT+=("$3"); }  # shape <label> <line> <bytes>
cut_to 'echo ' 'SPECS_DIR"$(' "$CAP"; shape 'SPECS_DIR"$( repeated, 1024 bytes' "$CT" "$CAP"
cut_to 'echo ' '$SPECS_DIR"$(' "$CAP"; shape '$SPECS_DIR"$( repeated, 1024 bytes' "$CT" "$CAP"
cut_to 'echo ' '$SPECS_DIR${' "$CAP"; shape '$SPECS_DIR${ repeated, 1024 bytes' "$CT" "$CAP"
cut_to 'echo ' '$PROTECTED_TESTS"$(' "$CAP"; shape '$PROTECTED_TESTS"$( repeated, 1024 bytes' "$CT" "$CAP"
rep '${' 500; shape '500 nested ${ after $SPECS_DIR, 1015 bytes' "echo \$SPECS_DIR$RP" 1015
rep '$(' 500; shape '500 nested $( after $SPECS_DIR, 1015 bytes' "echo \$SPECS_DIR$RP" 1015
rep '"$(' 336; shape '336 nested "$( after $SPECS_DIR, 1023 bytes' "echo \$SPECS_DIR$RP" 1023
rep '"$(' 500; shape '500 nested "$( after $SPECS_DIR, 1515 bytes (over the cap)' "echo \$SPECS_DIR$RP" 1515
rep '${' 2000; shape 'B-90: echo SPECS_DIR and 2000 ${, 4014 bytes (over the cap)' "echo SPECS_DIR$RP" 4014
for i in "${!SHAPES[@]}"; do
  lbl=${SHAPES[i]} l=${SLINES[i]} want=${SWANT[i]}
  nbytes "$l"; out="$NBY bytes"
  if (( NBY == want )); then ok; else bad "R6 harness: $lbl is $want bytes (got $NBY)"; fi
  guard1 "$l"
  secs "$GUS"
  printf '# cost %s: %s s\n' "$lbl" "$SECS"
  if [[ "$GX" == 0 || "$GX" == 2 ]]; then ok; else bad "R5/R6: $lbl is decided with exit 0 or 2 (got $GX)"; fi
  if [[ "$GX" == 0 || "$GX" == 2 ]] && (( GUS < BOUND_US )); then ok; else bad "R6: $lbl is decided within 5 s (took $SECS s, exit $GX)"; fi
  if (( want > CAP )); then
    if [[ "$GX" == 2 && "$GO" == *"EXTRA_FAST_CMD is over $CAP bytes ($want)"* ]]; then ok
    else bad "R4: $lbl is refused by the cap (exit 2, EXTRA_FAST_CMD is over $CAP bytes ($want))"; fi
  fi
done

finish
