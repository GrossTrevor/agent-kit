#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch scripts' and the lines' literal text: nothing expands here
# core-0-8-0-guard, review r3's findings P1, P2 and P3 (.agent/review core-0-8-0-guard-r3; requirements.md R5, R7, R9;
# campaign decision core-0-8-0 D-9 A):
#   P1 (R7): past 32 levels of nesting after a key, $$ then a quote mark before a brace group ($$'{a,b}', $$"{a,b}",
#        $$''{a,b}, $$'{1..3}') is refused, as main's frozen guard (tests/fixtures/guard-main-config.sh) refuses it;
#   P2 (R7): past the depth limit, a brace group whose , or .. comes after a key and an expansion inside the group
#        ({xSPECS_DIR${e:-x},b} after a 33-deep expansion holding '{'), or a group that opens before the deep key
#        (SPECS_DIR{xSPECS_DIR + 33 $(echo  + '(}' + 33 ) + ,b}): refused, as main refuses them. Codex's exact lines and
#        the review's candidate lines are checked directly;
#   P3 (R9): the widened false refusal, pinned as refused while main runs them: past the depth limit, a { anywhere on
#        the line followed later by , or .. (quoted or not, closed or not: `; echo '{1'.'.3'`, `; echo {a,`,
#        `; echo {x}; echo a,b`, `echo {x} a, $SPECS_DIR...`). R5's controls past the depth limit, with no { or no , or ..
#        after it, run; depth-31 controls behave as main;
#   R7 property: seeded lines (fixed seeds) from r2's tokens, r3's tokens and the review's composite tokens (a 33-deep
#        block, $$'{a,b}', {xKEY${e:-x},b}, KEY{xKEY<33 $(echo>'(}'<33 )>,b}), plus templates that put a key, a deep
#        block and a composite tail in order: no line main's guard refuses is run by the checkout's guard, and every
#        exit is 0 or 2. A corpus check proves those shapes occur.
# Each line is checked against main's guard and the checkout's, called directly (one child bash each, as the driver
# calls it: set -uo pipefail, lib/verify/run.sh and config.sh sourced, av_extra_fast_guard in a subshell per line), and
# end to end through $CORE/bin/agent-verify fast --all on scratch copies of both mocks (r2's mkkit harness). A setup
# failure in the end-to-end half is a failure, and each mock must run every case. Needs no git history. Synthetic data
# only; nothing reaches the network. SHOW=1 prints each run.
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
rep '${e:-' 33; D33=$RP; rep '}' 33; C33=$RP
rep '${e:-' 31; D31=$RP; rep '}' 31; C31=$RP
rep '${e:-' 40; D40=$RP; rep '}' 40; C40=$RP
rep '$(echo ' 33; P33=$RP; rep ')' 33; Q33=$RP
rep '$(echo ' 31; P31=$RP; rep ')' 31; Q31=$RP
X33="${D33}x$C33" X31="${D31}x$C31" X40="${D40}x$C40"  # nested ${e:- ... x ... }: 33, 31 and 40 levels
B33="$D33'{'$C33" B31="$D31'{'$C31"                    # the same holding a quoted '{' (codex exec #1's block)
S33="$P33'(}'$Q33" S31="$P31'(}'$Q31"                  # nested $(echo ... '(}' ...): the span shape's block
N33="$P33'x'$Q33"                                       # nested $(echo ... 'x' ...): past the limit, and no { at all
sq="'" dq='"' bs=\\

# ---- The lines ------------------------------------------------------------------------------------------------------------
# TAB[i] is "<kind>|<line>"; <step> is the step (the end-to-end half writes the guard keys it sees). Kinds:
#   P1, P2  refused, main refuses it (R7; review r3 P1, P2)    REF  refused, main refuses it (a control that stays refused)
#   PIN     refused, main runs it (R9: the widened false refusal, review r3 P3)
#   RUN     runs, main runs it (R5: a control)
# Lines whose kind starts with d (dP1, dP2, dREF, dPIN) are checked directly only: the review's candidate lines, exactly.
TAB=()
# P1: past the depth limit, $$ then a quote mark before a brace group
TAB+=("P1|echo \$SPECS_DIR$X33\$\$'{a,b}'; <step>")
TAB+=("P1|echo \$SPECS_DIR$X33\$\$\"{a,b}\"; <step>")
TAB+=("P1|echo \$SPECS_DIR$X33\$\$''{a,b}; <step>")
TAB+=("P1|echo \$SPECS_DIR$X33\$\$'{1..3}'; <step>")
TAB+=("P1|echo \$SPECS_DIR$X40\$\$'{a,b}'; <step>")
TAB+=("P1|echo \$PROTECTED_TESTS$X33\$\$'{a,b}'; <step>")
TAB+=("P1|echo \$SPECS_DIR$P33')'$Q33\$\$'{a,b}'; <step>")
TAB+=("REF|echo \$SPECS_DIR$X31\$\$'{a,b}'; <step>")  # depth 31: refused already, still
# P2 (a): a key and an expansion inside the brace group, after the deep expansion
TAB+=("P2|echo \$SPECS_DIR$B33{xSPECS_DIR\${e:-x},b}; <step>")
TAB+=("P2|echo \$SPECS_DIR$B33{xSPECS_DIR\$(echo }),b}; <step>")
TAB+=("P2|echo \$SPECS_DIR$B33{xSPECS_DIR\${e:-x}..b}; <step>")
TAB+=("P2|echo \$PROTECTED_TESTS$B33{xPROTECTED_TESTS\${e:-x},b}; <step>")
TAB+=("REF|echo \$SPECS_DIR$B31{xSPECS_DIR\${e:-x},b}; <step>")  # depth 31
# P2 (b): the group opens before the deep key, so the text after the deep expansion's start holds no {
TAB+=("P2|echo SPECS_DIR{xSPECS_DIR$S33,b}; <step>")
TAB+=("P2|echo SPECS_DIR{xSPECS_DIR$S33..b}; <step>")
TAB+=("P2|echo PROTECTED_TESTS{xPROTECTED_TESTS$S33,b}; <step>")
TAB+=("REF|echo SPECS_DIR{xSPECS_DIR$S31,b}; <step>")  # depth 31
# P3 (R9): past the depth limit, a { followed anywhere later by , or ..: refused, though main runs them
TAB+=("PIN|echo \$SPECS_DIR$X33; echo '{1'.'.3'; <step>")
TAB+=("PIN|echo \$SPECS_DIR$X33; echo {a,; <step>")
TAB+=("PIN|echo \$SPECS_DIR$X33; echo {x}; echo a,b; <step>")
TAB+=("PIN|echo \$SPECS_DIR$X33; echo {x} 1..3; <step>")
TAB+=("PIN|echo {x} a, \$SPECS_DIR$X33; <step>")
TAB+=("PIN|echo {x}.. \$SPECS_DIR$X33; <step>")
# R5 controls past the depth limit: no { anywhere, or no , or .. after the first {: they run, as on main
TAB+=("RUN|echo \$SPECS_DIR$N33; echo a,b; <step>")
TAB+=("RUN|echo \$SPECS_DIR$N33; echo 1..3; <step>")
TAB+=("RUN|echo \$SPECS_DIR$X33; echo {x}; <step>")
TAB+=("RUN|echo \$SPECS_DIR$X33; ls a b; <step>")
TAB+=("RUN|echo a,b \$SPECS_DIR$X33; echo {x}; <step>")
TAB+=("RUN|echo a..b \$SPECS_DIR$X33; <step>")
# depth 31: a confident end, so no brace check: they run, as on main
TAB+=("RUN|echo \$SPECS_DIR$X31; echo '{1'.'.3'; <step>")
TAB+=("RUN|echo \$SPECS_DIR$X31; echo {a,; <step>")
TAB+=("RUN|echo \$SPECS_DIR$X31; echo {x}; echo a,b; <step>")
TAB+=("RUN|echo {x} a, \$SPECS_DIR$X31; <step>")
# The review's candidate lines, exactly (cand-r3.txt, cand-codex.txt, cand-span.txt): checked directly
for k in SPECS_DIR PROTECTED_TESTS; do
  TAB+=("dP1|echo \$$k$X33\$\$${sq}{a,b}${sq}; step")
  TAB+=("dP1|echo \$$k$X33\$\$${dq}{a,b}${dq}; step")
  TAB+=("dP1|echo \$$k$X33\$\$${sq}${sq}{a,b}; step")
  TAB+=("dP1|echo \$$k$X33\$\$${dq}${dq}{a,b}; step")
  TAB+=("dP1|echo \$$k$X33\$\$${sq}{1..3}${sq}; step")
  TAB+=("dP1|echo \$$k$X33\$\$${dq}{1..3}${dq}; step")
  TAB+=("dP1|echo \$$k$X33\$\$${sq}{1.${bs}.3}${sq}; step")
  TAB+=("dREF|echo $k$X33\$\$${sq}{a,b}${sq}; step")
done
TAB+=("dREF|echo \$SPECS_DIR$X31\$\$${sq}{a,b}${sq}; step")
TAB+=("dREF|echo \$SPECS_DIR$X31\$\$${dq}{a,b}${dq}; step")
TAB+=("dP2|echo \$SPECS_DIR$B33{xSPECS_DIR\${e:-x},b}; step")  # codex exec #1, exactly
TAB+=("dREF|echo \$SPECS_DIR$X33{xSPECS_DIR\${e:-x},b}; step")
TAB+=("dREF|echo \$SPECS_DIR$X33{xSPECS_DIR\$(echo }),b}; step")
TAB+=("dREF|echo \$SPECS_DIR$X33{xSPECS_DIR\${e:-x}..b}; step")
TAB+=("dREF|echo \$PROTECTED_TESTS$X33{xPROTECTED_TESTS\${e:-x},b}; step")
TAB+=("dP2|echo \$SPECS_DIR$B33{xSPECS_DIR\$(echo }),b}; step")
TAB+=("dP2|echo \$SPECS_DIR$B33{xSPECS_DIR\${e:-x}..b}; step")
TAB+=("dP2|echo \$PROTECTED_TESTS$B33{xPROTECTED_TESTS\${e:-x},b}; step")
TAB+=("dPIN|echo \$SPECS_DIR$B33; echo {SPECS_DIR\${e:-x},b}; step")  # main runs it: the ; ends the command
TAB+=("dREF|echo \$SPECS_DIR$B31{xSPECS_DIR\${e:-x},b}; step")
TAB+=("dREF|echo \$SPECS_DIR$X33{xSPECS_DIR,b}; step")
TAB+=("dPIN|echo \$SPECS_DIR$X33 {xSPECS_DIR\${e:-x},b}; step")  # main runs it: the blank ends the word
TAB+=("dPIN|echo \$SPECS_DIR$X33; echo \$$bs{a,b}; step")         # codex review P2: main runs it
TAB+=("dPIN|echo \$SPECS_DIR$X33; echo $sq{1$sq.$sq.3$sq")        # codex exec #2, exactly
TAB+=("dPIN|echo \$SPECS_DIR$X33; echo {a,")
TAB+=("dREF|echo SPECS_DIR{xSPECS_DIR$P33'})'$Q33,b}; step")
TAB+=("dREF|echo PROTECTED_TESTS{xPROTECTED_TESTS$P33'})'$Q33,b}; step")
TAB+=("dREF|echo SPECS_DIR{xSPECS_DIR$P33'})'$Q33..b}; step")
TAB+=("dP2|echo SPECS_DIR{xSPECS_DIR$B33,b}; step")
TAB+=("dP2|echo SPECS_DIR{xSPECS_DIR$S33,b}; step")
TAB+=("dP2|echo PROTECTED_TESTS{xPROTECTED_TESTS$S33,b}; step")
TAB+=("dP2|echo SPECS_DIR{xSPECS_DIR$S33..b}; step")
TAB+=("dREF|echo SPECS_DIR{xSPECS_DIR$S31,b}; step")
TAB+=("dREF|echo SPECS_DIR{xSPECS_DIR$P31'})'$Q31,b}; step")
TAB+=("dPIN|echo SPECS_DIR {xSPECS_DIR$P33'})'$Q33,b}; step")  # main runs it: the blank ends the word

# ---- Helpers (copied from tests/test-verify-guard-r2-0-8-0.sh) --------------------------------------------------------------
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
  local m=$1 d="$WORK/$1" row kd l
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
  refused() {  # refused <label> <EXTRA_FAST_CMD>
    cfg "$2"; rm -f "$O"/*.txt
    at "$OUTER" "$AV" fast --all
    E2EN=$((E2EN + 1))
    code "$m r3: $1 exits 2" 2
    absent "$m r3: $1 never runs its step" "$O/extra.txt"
  }
  ran() {  # ran <label> <EXTRA_FAST_CMD>
    cfg "$2"; rm -f "$O"/*.txt
    at "$OUTER" "$AV" fast --all
    E2EN=$((E2EN + 1))
    code "$m r3: $1 exits 0" 0
    envfile "$m r3: $1 runs its step, with no guard key" "$O/extra.txt" PROTECTED_TESTS='<unset>' \
      BASE_BRANCH='<unset>' SPECS_DIR='<unset>' LOCAL_DB_HOSTS='<unset>'
  }
  X="$STEP $O/extra.txt"
  for row in "${TAB[@]}"; do
    kd=${row%%|*} l=${row#*|}
    l=${l//"<step>"/"$X"}
    short "${row#*|}"; SH+=" ($(( ${#row} - ${#kd} - 1 )) bytes)"
    case $kd in
      P1|P2|REF|PIN) refused "$kd $SH" "$l" ;;
      RUN) ran "$kd $SH" "$l" ;;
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
    P1|P2|REF|PIN)
      if [[ "$r" == 2$'\t'* ]]; then ok; else bad "${KIND[i]}: refused directly (exit 2): $SH...(${#CORP[i]} bytes)"; fi ;;
    RUN)
      if [[ "$r" == 0$'\t' ]]; then ok; else bad "${KIND[i]}: runs directly (exit 0, nothing printed): $SH...(${#CORP[i]} bytes)"; fi ;;
    *) bad "harness: kind $kd" ;;
  esac
  # what main's guard does with the line: P1, P2 and REF are R7 (main refuses); RUN is R5 and PIN R9's pin (main runs)
  case $kd in
    P1|P2|REF)
      if [[ "$ro" == 2$'\t'* ]]; then ok; else bad "harness: main's guard refuses ${KIND[i]}: $SH"; fi ;;
    RUN|PIN)
      if [[ "$ro" == 0$'\t' ]]; then ok; else bad "harness: main's guard runs ${KIND[i]}: $SH"; fi ;;
  esac
done

# ---- R7 property: seeded lines, main's guard against the checkout's ---------------------------------------------------------
# r2's token set, r3's fuzz tokens, and the review's composite tokens. Half the lines concatenate random tokens; the other
# half are templates that put a key, a deep block and a composite tail in order (P1 and P2(a)), or open a brace group
# before a key and a deep block (P2(b)), with random tokens between.
T=(PROTECTED_TESTS 'PROTECTED_"TESTS"' "PROTECTED_\$'TESTS'" 'PROTECTED_$"TESTS"' "P\$'ROTECTED_TESTS'" 'SPECS_$"DIR"'
   "SPECS\$'_'DIR" 'B$"A"SE_BRANCH' "BASE_\$'\\'BRANCH" '$SPECS_DIR' '$$' '$$SPECS_DIR' 'SPECS_DIR' 'xBASE_BRANCH'
   '$e' '${e}' '${e:-' '}' '$(' ')' '`' "'" '"' "\\" '=' '+' '++' '--' ',' '..' '{' '{a,b}' '{1..2}' ' ' '$'
   "\$'" '$"' "\$'\\075'" "\$'x'" '$"x"' '$""' "''" '((' '))' 'let ' '[[' 'x' '=x' ';' '$1' '-' "'{'" "')'"
   "$D33" "$C33" "$P33" "$Q33" "$B33" "$P33')'$Q33" 'echo ' 'env ' 'export '
   '$${a,b}' '$${1..2}' '{1.\.3}' "{1'.'.3}" '{1".".3}' "'^BASE_BRANCH\$'" '"^SPECS_DIR$"' '$(case x in x) :;; esac)'
   ' || ' ' && ' 'cp f{,.bak}' "'{a,b}'"
   "$X33" "$P33'x'$Q33" "\$\$'" '$$"' '$$'"\\" '.\.' "'.'" '"."' '{1.' '.3}' 'a,b}' '$"{a,b}"' "\$'{a,b}'"
   '$x' '$-' '$@' "\$\$''" '$$""'
   "\$\$'{a,b}'" '$$"{a,b}"' "\$\$''{a,b}" "\$\$'{1..3}'" '{xSPECS_DIR${e:-x},b}' '{xPROTECTED_TESTS${e:-x},b}'
   "SPECS_DIR{xSPECS_DIR$S33,b}" "PROTECTED_TESTS{xPROTECTED_TESTS$S33..b}" "\$SPECS_DIR$X33" "\$PROTECTED_TESTS$B33")
KT=('$SPECS_DIR' '$PROTECTED_TESTS' '$BASE_BRANCH' 'SPECS_DIR' 'PROTECTED_"TESTS"' "SPECS_\$'DIR'" '$$SPECS_DIR'
    '"$SPECS_DIR"' 'PROTECTED_TESTS')
DT=("$X33" "$B33" "$P33')'$Q33" "$S33" "$X40" "$N33" "$X31" "$B31" "$D33\"x\"$C33")
KN=(SPECS_DIR PROTECTED_TESTS BASE_BRANCH)
SEEDS=(41 42)
PER=250
: > "$P/fuzz"
for seed in "${SEEDS[@]}"; do
  RANDOM=$seed
  for (( i = 0; i < PER; i++ )); do
    l=""; mode=$((RANDOM % 4))
    pre=""; for (( j = RANDOM % 3; j > 0; j-- )); do pre+=${T[RANDOM % ${#T[@]}]}; done
    mid=""; for (( j = RANDOM % 3 - 1; j > 0; j-- )); do mid+=${T[RANDOM % ${#T[@]}]}; done
    kn=${KN[RANDOM % ${#KN[@]}]} dp=${DT[RANDOM % ${#DT[@]}]}
    case $mode in
      0|1)
        mm=$((RANDOM % 8 + 2))
        for (( j = 0; j < mm; j++ )); do l+=${T[RANDOM % ${#T[@]}]}; done ;;
      2)
        TL=("\$\$'{a,b}'" '$$"{a,b}"' "\$\$''{a,b}" '$$""{a,b}' "\$\$'{1..3}'" "\$\$'{1.\\.3}'" '$${a,b}'
            "{x$kn\${e:-x},b}" "{x$kn\$(echo }),b}" "{x$kn\${e:-x}..b}" "{x$kn,b}" '; echo {a,b}' '; ls a b'
            "; echo '{1'.'.3'" '; echo {a,' '; echo {x}' '=x' ' x' '; step')
        l="$pre${KT[RANDOM % ${#KT[@]}]}$dp$mid${TL[RANDOM % ${#TL[@]}]}" ;;
      3)
        ends=(',b}' '..b}' ',b' '}')
        l="$pre$kn{x$kn$dp$mid${ends[RANDOM % ${#ends[@]}]}" ;;
    esac
    (( RANDOM % 2 )) && l+="; step"
    printf '%s\n' "$l" >> "$P/fuzz"
  done
done
mapfile -t FZ < "$P/fuzz"
NF=${#FZ[@]}
# the corpus holds what the property is about: 33-deep blocks, $$ then a quote before a brace group, a key and an
# expansion inside a brace group, and a brace group opened before a key and a 33-deep block, counted only in lines
# under R4's 1,024-byte cap (a longer line is refused before any scan)
re_dd='\$\$('"''"'|""|'"'"'|")\{'
re_in='\{x(SPECS_DIR|PROTECTED_TESTS|BASE_BRANCH)(\$\{e:-x\}|\$\(echo \}\))'
re_sp='(SPECS_DIR|PROTECTED_TESTS|BASE_BRANCH)\{x(SPECS_DIR|PROTECTED_TESTS|BASE_BRANCH)\$\(echo \$\(echo '
c_deep=0 c_dd=0 c_in=0 c_sp=0 c_p1=0
for l in "${FZ[@]}"; do
  (( ${#l} <= 1024 )) || continue
  dl=0; [[ "$l" == *"$D33"* || "$l" == *"$P33"* ]] && { dl=1; c_deep=$((c_deep + 1)); }
  [[ "$l" =~ $re_dd ]] && { c_dd=$((c_dd + 1)); (( dl )) && c_p1=$((c_p1 + 1)); }
  [[ "$l" =~ $re_in ]] && c_in=$((c_in + 1))
  [[ "$l" =~ $re_sp ]] && c_sp=$((c_sp + 1))
done
out="seeds ${SEEDS[*]}, $NF lines: 33-deep $c_deep, \$\$-quote-brace $c_dd (with a 33-deep block $c_p1), key and expansion in a group $c_in, group before a deep key $c_sp"
if (( NF >= 400 && c_deep >= 100 && c_dd >= 20 && c_p1 >= 15 && c_in >= 20 && c_sp >= 20 )); then ok
else bad "property harness: the seeded corpus holds 33-deep blocks, \$\$'{a,b}', {xKEY\${e:-x},b} and KEY{xKEY<33 \$(echo>...,b}"; fi
ts=$SECONDS
both "$P/fuzz" "$NF"
loose=0 badexit=0 mref=0 mrefd=0 lo="" be=""
for (( i = 0; i < NF; i++ )); do
  r=${NEWR[i]:-missing} ro=${OLDR[i]:-missing}
  if [[ "$ro" == 2$'\t'* ]]; then
    mref=$((mref + 1))
    (( ${#FZ[i]} <= 1024 )) && [[ "${FZ[i]}" == *"$D33"* || "${FZ[i]}" == *"$P33"* ]] && mrefd=$((mrefd + 1))
  fi
  if [[ "$ro" == 2$'\t'* && "$r" != 2$'\t'* ]]; then
    loose=$((loose + 1)); (( loose > 8 )) || { short "${FZ[i]}"; lo+="checkout ${r%%$'\t'*}, main 2: $SH"$'\n'; }
  fi
  case $r in
    0$'\t'*|2$'\t'*) ;;
    *) badexit=$((badexit + 1)); (( badexit > 8 )) || { short "${FZ[i]}"; be+="exit ${r%%$'\t'*}: $SH"$'\n'; } ;;
  esac
done
out="main refuses $mref of $NF ($mrefd with a 33-deep block); both guards took $((SECONDS - ts)) s"
if (( mref >= 50 && mrefd >= 30 )); then ok; else bad "property harness: main's guard refuses seeded lines, deep ones among them"; fi
out="$lo"
if (( loose == 0 )); then ok; else bad "R7 property (seeds ${SEEDS[*]}): $loose seeded lines main's guard refuses run on the checkout's"; fi
out="$be"
if (( badexit == 0 )); then ok; else bad "R5 property (seeds ${SEEDS[*]}): $badexit seeded lines exit other than 0 or 2"; fi

finish
