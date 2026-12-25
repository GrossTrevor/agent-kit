#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the lines' literal text: nothing expands here
# core-0-9-1, fix round 3 addition: a NUL escape in a $'..' string makes bash drop the rest of that string, so the text
# the EXTRA_FAST_CMD guard reads isn't the text bash runs.
#   SETS:  every NUL spelling in every form: shown to set the key in a child bash, then refused naming it, for every key.
#          One line also goes through agent-verify fast --all.
#   NOSET: lines that set nothing and are refused all the same, named by ADAPTER.md and the guard's comment.
#   RUNS:  controls that still run here and on 0.9.0.
# In a line, KEY is the guard key and SPLIT the same key with quote marks in it. OP is "=" in the environment (in the
# config, end to end). Needs no git history. Synthetic data only; nothing reaches the network.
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
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH e A B x y z f OP SFX AV_GD AV_DEEP
AV="$CORE/bin/agent-verify"
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"
done

# Every way to spell a NUL: bash keeps nothing from here to the closing quote.
NUL=()
mapfile -t NUL <<'EOF'
\0zz
\00zz
\000zz
\400zz
\x0zz
\x00zz
\x{0}zz
\x{100}zz
\x{}zz
\x{gzz
\x{0zz
\u0zz
\u0000zz
\U0zz
\U00000000zz
\c@zz
\c`zz
\c zz
EOF
NUL+=($'\\c\xe0\xa0\x80zz')  # \c takes one byte, and e0 is the first of a real UTF-8 character
FORMS=()
mapfile -t FORMS <<'EOF'
export KEY; let ++$'NUL'${e}KEY; <step>
export KEY; declare -x$'NUL' -i y; y="KEY $OP 5"; <step>
export KEY; declare$'NUL' -i y; y="KEY $OP 5"; <step>
export KEY; $'declareNUL' -i y; y="KEY $OP 5"; <step>
export KEY; $'letNUL' ++${e}KEY; <step>
export KEY; let {z=1,++$'NUL'${e}KEY}; <step>
export KEY; let ++$'NUL'${e}SPLIT; <step>
EOF
NOSET=()
mapfile -t NOSET <<'EOF'
printf $'a\0b'; echo PROTECTED_TESTS; <step>
EOF
RUNS=()
mapfile -t RUNS <<'EOF'
printf 'a\0' >f; while read -r -d $'\0' v; do echo PROTECTED_TESTS; done <f; <step>
echo $'\0' $'\00' $'\000' $'\400' PROTECTED_TESTS; <step>
echo $'\x0' $'\x00' $'\x{0}' $'\x{' PROTECTED_TESTS; <step>
echo $'\u0' $'\u0000' $'\U0' $'\c@' PROTECTED_TESTS; <step>
echo $'\040' $'\x09' $'\012' PROTECTED_TESTS; <step>
echo $'\001a' $'\07a' $'\x09a' $'\x0aa' $'\x{10}a' $'\x{41}a' PROTECTED_TESTS; <step>
echo $'\u0041a' $'\U00000041a' $'\c?a' $'\cia' PROTECTED_TESTS; <step>
tr '\0' ' ' </dev/null; echo PROTECTED_TESTS; <step>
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
out="${#NUL[@]} ${#FORMS[@]} ${#NOSET[@]} ${#RUNS[@]}"
if (( ${#NUL[@]} == 19 && ${#FORMS[@]} == 7 && ${#NOSET[@]} == 1 && ${#RUNS[@]} == 18 )); then ok
else bad "harness: every listed line was read"; fi

fill() {  # fill <line> <key> <step>: FL is the line with KEY, SPLIT and <step> filled in
  local split="${2:0:2}\"\"${2:2}"
  FL=${1//KEY/"$2"}; FL=${FL//SPLIT/"$split"}; FL=${FL//"<step>"/"$3"}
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
  for line in "${FORMS[0]//NUL/"${NUL[0]}"}" "echo PROTECTED_TESTS; <step>"; do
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
    bash --norc --noprofile -c "$1" 2>/dev/null </dev/null | tr -d '\0')$'\n'
}

L=() LK=()
for form in "${FORMS[@]}"; do
  for n in "${NUL[@]}"; do
    for k in "${ALLK[@]}"; do fill "${form//NUL/"$n"}" "$k" step; L+=("$FL") LK+=("$k"); done
  done
done
guard_lines "$CORE" "the lines that set a key" "${L[@]}"; NEW=("${GR[@]}")
guard_lines "$OLD" "0.9.0's guard on the same lines" "${L[@]}"; WAS=("${GR[@]}")
NS="" NR_="" old_runs=0
for i in "${!L[@]}"; do
  seen "${L[i]}"; [[ "$SEEN" == *$'\n'"SET ${LK[i]}"$'\n'* ]] || NS+="  ${L[i]}"$'\n'
  [[ "${NEW[i]}" == 2$'\t'*"EXTRA_FAST_CMD sets ${LK[i]}:"* ]] || NR_+="  ${NEW[i]%%$'\t'*}: ${L[i]}"$'\n'
  [[ "${WAS[i]}" != 0$'\t' ]] || old_runs=$((old_runs + 1))
done
out=$NS
if [[ -z "$NS" ]]; then ok; else bad "harness: bash sets the key with every listed line"; fi
out=$NR_
if [[ -z "$NR_" ]]; then ok; else bad "every line that sets a key is refused naming it"; fi
out="0.9.0 runs $old_runs of ${#L[@]}"
if (( old_runs > 0 )); then ok; else bad "harness: the frozen guard lets at least one of these lines run"; fi

L=(); for line in "${NOSET[@]}"; do L+=("${line//"<step>"/step}"); done
guard_lines "$CORE" "the false refusals" "${L[@]}"
for i in "${!L[@]}"; do
  out="${GR[i]}"
  if [[ "${GR[i]}" == 2$'\t'*"EXTRA_FAST_CMD sets PROTECTED_TESTS:"* ]]; then ok; else bad "(sets nothing) refused: ${L[i]}"; fi
  seen "${L[i]}"; out=$SEEN
  if [[ "$SEEN" == *RAN$'\n'* && "$SEEN" != *"SET "* ]]; then ok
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
  if [[ "$SEEN" == *RAN$'\n'* && "$SEEN" != *"SET "* ]]; then ok; else bad "harness: the control runs and sets nothing: $line"; fi
done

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
