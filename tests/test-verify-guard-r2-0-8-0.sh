#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and the lines' literal text: nothing expands here
# core-0-8-0-guard, review r2's findings N1 and N2 (docs/specs/core-0-8-0-guard/review-r2.md; requirements.md R2, R5,
# R7, R9; campaign decision core-0-8-0 D-9 A), and review r2's N3 lesson for the end-to-end half:
#   N1 (R7): past the depth limit (33 and 40 nested ${e:- ... } holding '{', or 33 nested $( ... ')' ...)), a brace
#        group main's frozen guard (tests/fixtures/guard-main-config.sh) still finds is refused: after $$ ($${a,b},
#        $${1..2}) and with its .. split by a backslash or quote ({1.\.3}, {1'.'.3}, {1".".3}). The depth-31 and -32
#        forms, r1's {a,b} form and the shallow $$ forms are controls that stay refused;
#   N2 (R2, R5): lines main runs, with no confident end after a key that isn't the depth limit, run again: the R2
#        anchors ('^BASE_BRANCH$', "^BASE_BRANCH$", '^SPECS_DIR$') followed by a brace group, and a case inside $( )
#        after a key followed by cp f{,.bak} or awk '{print $1, $2}'. The same with an = after the key stays refused;
#   R9: the one false refusal left, pinned as refused: past 32 levels of nesting after a key, any later brace group
#        with , or .., quoted or not (`; ls {a,b}`, '{a,b}' inside the nesting). The same nesting with no brace group runs;
#   R7 property: seeded lines (fixed seeds, fuzz-r2's tokens plus N1's and N2's), split keys, $$, brace groups and
#        33-deep openers: no line main's guard refuses is run by the checkout's guard, and every exit is 0 or 2.
# Each line is checked against main's guard and the checkout's, called directly (one child bash each, as the driver
# calls it: set -uo pipefail, lib/verify/run.sh and config.sh sourced, av_extra_fast_guard in a subshell per line), and
# end to end through $CORE/bin/agent-verify fast --all on scratch copies of both mocks (the r1 file's mkkit harness).
# A setup failure in the end-to-end half is a failure, and each mock must run every case (review r2 N3). Needs no git
# history. Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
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
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH e s x y SUFFIX AV_GD AV_DEEP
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
nest() { rep '${e:-' "$1"; NO=$RP; rep '}' "$1"; NC=$RP; }  # nest <n>: NO opens n nested ${e:- ..., NC closes them

# ---- The lines ------------------------------------------------------------------------------------------------------------
# TAB[i] is "<kind>|<line>"; <step> is the step (the end-to-end half writes the guard keys it sees). Kinds:
#   N1   refused, main refuses it (R7; review r2 N1)        REF  refused, main refuses it (a control that stays refused)
#   KEY:<k> refused naming <k>, main refuses it            N2   runs, main runs it (R2, R5; review r2 N2)
#   RUN  runs, main runs it (a control)                     PIN  refused, main runs it (R9: the false refusal left)
# Lines whose kind starts with d (dN2, dN1) are checked directly only: the candidate files' exact text, with no step.
TAB=()
for n in 33 40; do
  nest "$n"
  TAB+=("N1|echo \$SPECS_DIR$NO'{'$NC\$\${a,b}; <step>")
  TAB+=("N1|echo \$SPECS_DIR$NO'{'$NC\$\${1..2}; <step>")
  TAB+=("N1|echo \$PROTECTED_TESTS$NO'{'$NC\$\${a,b}; <step>")
  TAB+=("REF|echo \$SPECS_DIR$NO'{'$NC{a,b}; <step>")  # r1's F2 line: refused already, still
done
nest 33
TAB+=("N1|echo \$SPECS_DIR$NO'{'$NC{1.\\.3}; <step>")
TAB+=("N1|echo \$SPECS_DIR$NO'{'$NC{1'.'.3}; <step>")
TAB+=("N1|echo \$SPECS_DIR$NO'{'$NC{1\".\".3}; <step>")
TAB+=("N1|echo \$SPECS_DIR$NO'{'$NC\$\${1.\\.3}; <step>")
rep '$(echo ' 33; PO=$RP; rep ')' 33; PC=$RP; rep '$(' 32; PP=$RP
TAB+=("N1|echo \$SPECS_DIR$PO')'$PC\$\${a,b}; <step>")
TAB+=("N1|echo \$SPECS_DIR$PP\$(echo ')'$PC{1.\\.3}; <step>")
TAB+=("dN1|echo \$SPECS_DIR$PP\$(echo ')'$PC{1.\\.3}")  # codex exec #1, exactly
for n in 31 32; do  # inside the limit: refused already, still
  nest "$n"
  TAB+=("REF|echo \$SPECS_DIR$NO'{'$NC\$\${a,b}; <step>")
  TAB+=("REF|echo \$SPECS_DIR$NO'{'$NC\$\${1..2}; <step>")
  TAB+=("REF|echo \$SPECS_DIR$NO'{'$NC{1.\\.3}; <step>")
done
TAB+=("REF|echo \$SPECS_DIR\${e:-'{'}\$\${a,b}; <step>")
TAB+=("REF|echo \$SPECS_DIR\$\${a,b}; <step>")
# N2: no confident end after the key, not at the depth limit; main runs these
TAB+=("N2|grep -q '^BASE_BRANCH\$' f || echo {a,b}; <step>")
TAB+=("N2|grep -q \"^BASE_BRANCH\$\" f || echo {a,b}; <step>")
TAB+=("N2|grep -q '^SPECS_DIR\$' list && cp x{,.bak}; <step>")
TAB+=("N2|grep -q '^PROTECTED_TESTS\$' f || echo {1..3}; <step>")
TAB+=("N2|echo \$SPECS_DIR\$(case x in x) echo y;; esac); cp f{,.bak}; <step>")
TAB+=("N2|echo \$SPECS_DIR\$(case x in x) echo y;; esac) | awk '{print \$1, \$2}'; <step>")
TAB+=("N2|echo \$SPECS_DIR\$(case x in x) echo y;; esac); echo {1..3}; <step>")
TAB+=("dN2|grep -q '^BASE_BRANCH\$' f || echo {a,b}")
TAB+=("dN2|grep -q \"^BASE_BRANCH\$\" f || echo {a,b}")
TAB+=("RUN|echo \$SPECS_DIR\$(case x in x) echo y;; esac); cp f f.bak; <step>")
TAB+=("RUN|grep -q '^BASE_BRANCH\$' f || <step>")
# the same shapes with an = after the key: refused, as on main
TAB+=("KEY:SPECS_DIR|echo \$SPECS_DIR\$(case x in x) echo y;; esac); SPECS_DIR=x <step>")
TAB+=("KEY:BASE_BRANCH|env BASE_\$'BRANCH'\$\"\$(case x in x) :;; esac)\"=x <step>")
TAB+=("REF|: BASE_BRANCH\$\"x\$(case x in x) :;; esac)\" =; <step>")
# R9: past 32 levels after a key, a brace group with , or .. anywhere later, quoted or not: refused (main runs them)
nest 33
TAB+=("PIN|echo \$SPECS_DIR$NO'x'$NC; ls {a,b}; <step>")
TAB+=("PIN|echo \$SPECS_DIR$NO'x'$NC; echo {1..3}; <step>")
TAB+=("PIN|echo \$SPECS_DIR$NO'{a,b}'$NC; <step>")
TAB+=("PIN|echo \$SPECS_DIR$NO\"{a,b}\"$NC; <step>")
TAB+=("PIN|echo \$SPECS_DIR$NO'x'$NC; echo '{a,b}'; <step>")
# R5 controls: the same nesting with no brace group (and no =, ++ or --) runs
TAB+=("RUN|echo \$SPECS_DIR$NO'x'$NC; ls a b; <step>")
TAB+=("RUN|echo \$SPECS_DIR$NO'{'$NC; <step>")
TAB+=("RUN|echo \$SPECS_DIR$NO'{x}'$NC; <step>")

# ---- Helpers (copied from tests/test-verify-guard-r1-0-8-0.sh) --------------------------------------------------------------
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
short() {  # short <line>: SH is <line> for a label, each run of nesting openers or closers shown once (the byte count
  local a  # beside it tells the depths apart)
  SH=$1
  for a in '${e:-' '}' '$(echo ' '$(' ')'; do
    while [[ "$SH" == *"$a$a"* ]]; do SH=${SH//"$a$a"/"$a"}; done
  done
  SH=${SH:0:110}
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
  } > "$d/gk-step.sh" || return 2
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf 'step=%q o=%q\n' "$d/gk-step.sh" "$d/out"
    printf '%s\n' 'case ${1:-} in' \
      '  detect) echo "gk"; exit 0 ;;' \
      '  plan) "$step" "$o/plan-verb.txt" > /dev/null; printf "step\textra\tgk plan step\t.\t%s %s\n" "$step" "$o/plan-step.txt"; exit 0 ;;' \
      '  plan-root) printf "step\textra\tgk root step\t.\t%s %s\n" "$step" "$o/root-step.txt"; exit 0 ;;' \
      '  *) exit 3 ;;' 'esac'
  } > "$d/kit/stack-gk.sh" || return 2
  {
    printf '%s\n' '#!/usr/bin/env bash'
    printf 'exec %q %q\n' "$d/gk-step.sh" "$d/out/mode.txt"
  } > "$d/kit/mode-gk.sh" || return 2
  chmod 755 "$d/gk-step.sh" "$d/kit/stack-gk.sh" "$d/kit/mode-gk.sh" || return 2
  printf '%s\n' "${GUARD4[@]}" "${NEW2[@]}" GK_SENTINEL GK_OK > "$d/keys.txt"
}

# ---- End to end through agent-verify fast --all, on one mock ------------------------------------------------------------
# A setup failure is a failure (bad before every return), and the caller checks the status and the number of cases run.
E2EN=0
run_mock() {
  local m=$1 d="$WORK/$1" row kd l k
  E2EN=0
  mkkit "$m" "$d" || { bad "$m: the scratch kit was built"; return 2; }
  export KIT_ADAPTER="$d/kit/adapter.conf"
  O="$d/out"
  local STEP="$d/gk-step.sh" OUTER CFG X
  if [[ "$m" == web ]]; then
    OUTER="$d/repo"; CFG="$OUTER/.kit/mock.conf"
    new_git "$OUTER" trunk || { bad "$m: the scratch repo was made"; return 2; }
    mkdir -p "$OUTER/.kit" || { bad "$m: the scratch repo's config dir was made"; return 2; }
  else
    OUTER="$d/ws"; CFG="$OUTER/.wskit/kit.conf"
    mkdir -p "$OUTER/.wskit" || { bad "$m: the scratch workspace's config dir was made"; return 2; }
    new_git "$OUTER/src/one" trunk || { bad "$m: the scratch workspace's repo was made"; return 2; }
  fi
  cfg() {
    printf '%s\n' 'VENDORED_PATHS=a.test.js' 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+' 'PROTECTED_TESTS=checks/*' \
      'BASE_BRANCH=trunk' 'SPECS_DIR=elsewhere' 'LOCAL_DB_HOSTS=db.invalid' 'GK_SENTINEL=kept' \
      "EXTRA_FAST_CMD=$1" "E2E_CMD=$STEP $O/e2e.txt" > "$CFG"
  }
  refused() {  # refused <label> <key or ""> <EXTRA_FAST_CMD>
    cfg "$3"; rm -f "$O"/*.txt
    at "$OUTER" "$AV" fast --all
    E2EN=$((E2EN + 1))
    code "$m r2: $1 exits 2" 2
    [[ -z "$2" ]] || has "$m r2: $1 names $2" "EXTRA_FAST_CMD sets $2"
    absent "$m r2: $1 never runs its step" "$O/extra.txt"
  }
  ran() {  # ran <label> <EXTRA_FAST_CMD>
    cfg "$2"; rm -f "$O"/*.txt
    at "$OUTER" "$AV" fast --all
    E2EN=$((E2EN + 1))
    code "$m r2: $1 exits 0" 0
    envfile "$m r2: $1 runs its step, with no guard key" "$O/extra.txt" PROTECTED_TESTS='<unset>' \
      BASE_BRANCH='<unset>' SPECS_DIR='<unset>' LOCAL_DB_HOSTS='<unset>'
  }
  X="$STEP $O/extra.txt"
  for row in "${TAB[@]}"; do
    kd=${row%%|*} l=${row#*|}
    l=${l//"<step>"/"$X"}
    short "${row#*|}"; SH+=" ($(( ${#row} - ${#kd} - 1 )) bytes)"
    case $kd in
      N1|REF|PIN) refused "$kd $SH" "" "$l" ;;
      KEY:*) k=${kd#KEY:}; refused "$kd $SH" "$k" "$l" ;;
      N2|RUN) ran "$kd $SH" "$l" ;;
      d*) ;;
      *) bad "harness: kind $kd" ;;
    esac
  done
  unset KIT_ADAPTER
  return 0
}
NE2E=0
for row in "${TAB[@]}"; do [[ "${row%%|*}" == d* ]] || NE2E=$((NE2E + 1)); done
for m in web workspace; do
  out=""
  run_mock "$m" || bad "$m: the end-to-end half ran (setup failed)"
  eq "$m: the end-to-end half ran every case" "$E2EN" "$NE2E"
done

# ---- The guard, called directly: one child per guard (the checkout's in $CORE, main's frozen one in a scratch core) ---------
P="$WORK/prop"; mkdir -p "$P"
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
guard_lines() {  # guard_lines <core> <file>: GR[] is "<exit>\t<output>" per line of <file>; GRC the child's exit
  local res
  res=$(env -i PATH="$PATH" HOME="$HOME" timeout 900 bash --norc --noprofile "$P/guard.sh" "$P" "$1" "$2" 2>&1 </dev/null)
  GRC=$?
  mapfile -t GR <<<"$res"
}
both() {  # both <file> <n>: NEWR[] and OLDR[] are the checkout's and main's results; each child must read all <n> lines
  guard_lines "$CORE" "$1"; NEWR=("${GR[@]}")
  out="${NEWR[*]: -3}"
  if (( GRC == 0 )) && [[ "${NEWR[$2]:-}" == "end $2" ]]; then ok; else bad "the checkout's guard's child read every line of ${1##*/} (exit $GRC, wanted 'end $2')"; fi
  guard_lines "$OLD" "$1"; OLDR=("${GR[@]}")
  out="${OLDR[*]: -3}"
  if (( GRC == 0 )) && [[ "${OLDR[$2]:-}" == "end $2" ]]; then ok; else bad "main's guard's child read every line of ${1##*/} (exit $GRC, wanted 'end $2')"; fi
}

CORP=() KIND=()
for row in "${TAB[@]}"; do KIND+=("${row%%|*}"); l=${row#*|}; CORP+=("${l//"<step>"/step}"); done
printf '%s\n' "${CORP[@]}" > "$P/corpus"
N=${#CORP[@]}
both "$P/corpus" "$N"
for (( i = 0; i < N; i++ )); do
  kd=${KIND[i]#d} r=${NEWR[i]:-missing} ro=${OLDR[i]:-missing}
  short "${CORP[i]}"
  out="checkout: $r"$'\n'"main: $ro"
  case $kd in
    N1|REF|PIN)
      if [[ "$r" == 2$'\t'* ]]; then ok; else bad "$kd: refused directly (exit 2): $SH...(${#CORP[i]} bytes)"; fi ;;
    KEY:*) k=${kd#KEY:}
      if [[ "$r" == 2$'\t'*"EXTRA_FAST_CMD sets $k:"* ]]; then ok; else bad "$kd: refused directly, naming $k: $SH"; fi ;;
    N2|RUN)
      if [[ "$r" == 0$'\t' ]]; then ok; else bad "$kd: runs directly (exit 0, nothing printed): $SH...(${#CORP[i]} bytes)"; fi ;;
    *) bad "harness: kind $kd" ;;
  esac
  # what main's guard does with the line: the kinds above are R7 (main refuses), R2/R5 (main runs) or R9's pin (main runs)
  case $kd in
    N1|REF|KEY:*)
      if [[ "$ro" == 2$'\t'* ]]; then ok; else bad "harness: main's guard refuses $kd: $SH"; fi ;;
    N2|RUN|PIN)
      if [[ "$ro" == 0$'\t' ]]; then ok; else bad "harness: main's guard runs $kd: $SH"; fi ;;
  esac
done

# ---- R7 property: seeded lines, main's guard against the checkout's ---------------------------------------------------------
rep '${e:-' 33; D33=$RP; rep '}' 33; C33=$RP
T=(PROTECTED_TESTS 'PROTECTED_"TESTS"' "PROTECTED_\$'TESTS'" 'PROTECTED_$"TESTS"' "P\$'ROTECTED_TESTS'" 'SPECS_$"DIR"'
   "SPECS\$'_'DIR" 'B$"A"SE_BRANCH' "BASE_\$'\\'BRANCH" '$SPECS_DIR' '$$' '$$SPECS_DIR' 'SPECS_DIR' 'xBASE_BRANCH'
   '$e' '${e}' '${e:-' '}' '$(' ')' '`' "'" '"' "\\" '=' '+' '++' '--' ',' '..' '{' '{a,b}' '{1..2}' ' ' '$'
   "\$'" '$"' "\$'\\075'" "\$'x'" '$"x"' '$""' "''" '((' '))' 'let ' '[[' 'x' '=x' ';' '$1' '-' "'{'" "')'"
   "$D33" "$C33" "$PO" "$PC" "$D33'{'$C33" "$PO')'$PC" 'echo ' 'env ' 'export '
   '$${a,b}' '$${1..2}' '{1.\.3}' "{1'.'.3}" '{1".".3}' "'^BASE_BRANCH\$'" '"^SPECS_DIR$"' '$(case x in x) :;; esac)'
   ' || ' ' && ' 'cp f{,.bak}' "'{a,b}'" "\$SPECS_DIR$D33'{'$C33" "\$BASE_BRANCH$PO')'$PC")
SEEDS=(31 32)
PER=250
: > "$P/fuzz"
for seed in "${SEEDS[@]}"; do
  RANDOM=$seed
  for (( i = 0; i < PER; i++ )); do
    l=""; mm=$((RANDOM % 8 + 2))
    for (( j = 0; j < mm; j++ )); do l+=${T[RANDOM % ${#T[@]}]}; done
    printf '%s\n' "$l" >> "$P/fuzz"
  done
done
mapfile -t FZ < "$P/fuzz"
NF=${#FZ[@]}
# the corpus holds what the property is about: split keys, $$, brace groups and 33-deep openers
c_split=0 c_dd=0 c_brace=0 c_deep=0
for l in "${FZ[@]}"; do
  [[ "$l" == *"_\$'"* || "$l" == *"_\$\""* || "$l" == *"P\$'"* || "$l" == *"S\$'"* || "$l" == *"B\$\""* ]] && c_split=$((c_split + 1))
  [[ "$l" == *'$$'* ]] && c_dd=$((c_dd + 1))
  [[ "$l" == *'{'*','*'}'* || "$l" == *'{'*'..'*'}'* ]] && c_brace=$((c_brace + 1))
  [[ "$l" == *"$D33"* || "$l" == *"$PO"* ]] && c_deep=$((c_deep + 1))
done
out="seeds ${SEEDS[*]}, $NF lines: split $c_split, \$\$ $c_dd, brace $c_brace, 33-deep $c_deep"
if (( NF >= 300 && c_split >= 20 && c_dd >= 20 && c_brace >= 20 && c_deep >= 20 )); then ok
else bad "property harness: the seeded corpus holds split keys, \$\$, brace groups and 33-deep openers"; fi
both "$P/fuzz" "$NF"
loose=0 badexit=0 mref=0 lo="" be=""
for (( i = 0; i < NF; i++ )); do
  r=${NEWR[i]:-missing} ro=${OLDR[i]:-missing}
  [[ "$ro" == 2$'\t'* ]] && mref=$((mref + 1))
  if [[ "$ro" == 2$'\t'* && "$r" != 2$'\t'* ]]; then
    loose=$((loose + 1)); (( loose > 8 )) || { short "${FZ[i]}"; lo+="checkout ${r%%$'\t'*}, main 2: $SH"$'\n'; }
  fi
  case $r in
    0$'\t'*|2$'\t'*) ;;
    *) badexit=$((badexit + 1)); (( badexit > 8 )) || { short "${FZ[i]}"; be+="exit ${r%%$'\t'*}: $SH"$'\n'; } ;;
  esac
done
out="main refuses $mref of $NF"
if (( mref >= 20 )); then ok; else bad "property harness: main's guard refuses some seeded lines"; fi
out="$lo"
if (( loose == 0 )); then ok; else bad "R7 property (seeds ${SEEDS[*]}): $loose seeded lines main's guard refuses run on the checkout's"; fi
out="$be"
if (( badexit == 0 )); then ok; else bad "R5 property (seeds ${SEEDS[*]}): $badexit seeded lines exit other than 0 or 2"; fi

finish
