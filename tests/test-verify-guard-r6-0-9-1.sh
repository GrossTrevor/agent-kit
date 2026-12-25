#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the lines' literal text: nothing expands here
# core-0-9-1, fix round 6 (D-7 A): review r6's two findings in the EXTRA_FAST_CMD guard (R3, R5).
#   NAMED: a quoted or escaped blank, ; or & in a name=... word hides a later -i when the declaration word follows $name
#          and quote marks or a backslash.
#   FIRST: a glob in the first word after a quoted declaration word is missed when that word holds a quoted or escaped
#          ;, & or blank.
#          Both are shown to set each key in a child bash, then refused naming it. A sample also goes through
#          agent-verify fast --all.
#   RUNS:  lines that set nothing and run, on 0.9.0's guard too.
#   FALSE: harmless lines this round newly refuses: refused, and named by ADAPTER.md and the guard's comment (R10).
#   COST:  lines at the 1,024-byte cap (R8).
# In a line, KEY is the guard key and SPLIT the same with a backslash before its last letter. TAB is a tab. OP is "=" in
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
  CLAUDECODE CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH a b d e f g o c A B x y z X OP SFX AV_GD AV_DEEP
AV="$CORE/bin/agent-verify"
SEED=${GK_SEED:-9106}
for t in node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
for t in semgrep gitleaks bwrap codex claude; do  # fast reaches none of them; a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"
done

# The review's lines come first in each list, its already refused controls included.
NAMED=()
mapfile -t NAMED <<'EOF'
export KEY; shopt -s nullglob; $e"declare" zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e'declare' zz=\ * -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e\declare zz=' '* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"typeset" zz="a b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; g=\*; o=-i; $e"declare" zz=" "$g $o y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command $e"declare" zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=\;* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz="&"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=\&? -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz="|"[q] -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e\typeset zz=\ * -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e'typeset' zz=";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; builtin $e"declare" zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; builtin $e"typeset" zz="a b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; ${e}"declare" zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $1"declare" zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e$"declare" zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e""declare zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"decl"are zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e$e"declare" zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "$e"declare zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "$e"'declare' zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz="TAB"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare"TABzz=\TAB*TAB-i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=" "* aa=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=" "* aa=";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" -x zz=" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=" "* -x -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=*" " -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; f() { $e"local" zz=" "* -i y; y="KEY $OP 5"; <step>; }; f
export KEY; shopt -s nullglob; $e"declare" zz=" "* -i y; y=SPLIT" $OP 5"; <step>
EOF
FIRST=()
mapfile -t FIRST <<'EOF'
export KEY; shopt -s nullglob; "declare" ";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" \;* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; \declare ";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; decl"are" "&"? -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; 'typeset' "a;b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" "a b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" a" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; declare a" "* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; \declare a\ * -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command declare a\ * -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; declare ";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" * -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" -x ";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "typeset" "|"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" a\&[q] -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; command "declare" ";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; builtin "typeset" "a b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" "aTABb"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare"TAB";"*TAB-i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" ";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"typeset" "a b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "$e"declare "a;b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; ${e}"declare" "a b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $1"declare" "a;b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" ";"* "a b"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" "a b"* ";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; g=\*; o=-i; "declare" "a b"$g $o y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" "a b"* -x -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "declare" ";"* -i y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; f() { "local" "a;b"* -i y; y="KEY $OP 5"; <step>; }; f
export KEY; shopt -s nullglob; "declare" ";"* -i y; y=SPLIT" $OP 5"; <step>
EOF
SETS=("${NAMED[@]}" "${FIRST[@]}")
E2E=("${NAMED[0]}" "${NAMED[6]}" "${FIRST[0]}" "${FIRST[5]}")
# The first ten go end to end.
RUNS=()
mapfile -t RUNS <<'EOF'
cp "$a"/$b"declare" x; echo PROTECTED_TESTS; <step>
cp "$a"/$b"declare" x; echo PROTECTED_TESTS $e; <step>
ls $d"export" f; echo PROTECTED_TESTS $e; <step>
export A=$b"x y"; ls *; echo PROTECTED_TESTS $e; <step>
grep "export;" x.ts; echo PROTECTED_TESTS $e; <step>
grep "export;" *.ts; echo PROTECTED_TESTS; <step>
grep "export" "my dir"/*.ts; echo PROTECTED_TESTS; <step>
export NODE_OPTIONS="--max-old-space-size=4096 --trace" CI=$X; diff "$SPECS_DIR" $e; <step>
export A="$x y" B="c *"; diff $SPECS_DIR $e; <step>
export PATH="$HOME/my bin:$PATH" NODE_ENV=test; eslint -- "$SPECS_DIR"; <step>
export P=$a"b" Q="c d"; echo PROTECTED_TESTS $e; <step>
echo $a"b c" *; echo PROTECTED_TESTS $e; <step>
echo $e"a;b" *; echo PROTECTED_TESTS $e; <step>
echo "$a"declare *; echo PROTECTED_TESTS; <step>
echo $e"declare" "a b"; echo PROTECTED_TESTS $e; <step>
cp $a"local" b=" "*; echo PROTECTED_TESTS $e; <step>
cp "$a/"$b"export" "my dir/x"; echo PROTECTED_TESTS $e; <step>
export A=$b"declare" C="a b"; echo PROTECTED_TESTS $e; <step>
echo "declare" "a b"; echo PROTECTED_TESTS $e; <step>
echo "declare;" x; echo PROTECTED_TESTS $e; <step>
echo "a; export" "b c"; echo PROTECTED_TESTS $e; <step>
grep "export" "my dir/x.ts"; echo PROTECTED_TESTS $e; <step>
grep -E '(export|declare)' *.ts; echo PROTECTED_TESTS $e; <step>
export JEST_ARGS="--ci *.test.ts" CI=1; diff "$SPECS_DIR" $e; <step>
export MSG="hello $USER" OPTS="-i -x"; diff "$SPECS_DIR" $e; <step>
export MSG="hello $USER"; sed -i s/a/b/ f; diff $SPECS_DIR $e; <step>
export A="x y" B="c $d"; echo SPECS_DIR $e; <step>
export A="a ? b" B=1; echo SPECS_DIR $e; <step>
export A="a b" && eslint "$SPECS_DIR"/**/*.ts -- $e; <step>
local_x="a *b"; echo SPECS_DIR $e; <step>
EOF
FALSE=('grep "export;" *.ts; echo KEY $e' 'grep "declare" "my dir"/*; echo KEY $e' 'echo $a"export" A=" "* -i; echo KEY $e')
out="${#NAMED[@]} ${#FIRST[@]} ${#RUNS[@]}"
if (( ${#NAMED[@]} == 34 && ${#FIRST[@]} == 31 && ${#RUNS[@]} == 30 )); then ok; else bad "harness: every listed line was read"; fi

fill() {  # fill <line> <key> <step>: FL is the line with KEY, SPLIT, TAB and <step> filled in
  local s="${2%?}\\${2: -1}"
  FL=${1//SPLIT/"$s"}; FL=${FL//KEY/"$2"}; FL=${FL//TAB/$'\t'}; FL=${FL//"<step>"/"$3"}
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
# The controls' command is a stub, so no real one on PATH is ever run.
mkdir -p "$WORK/stubs"
printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/stubs/eslint"; chmod +x "$WORK/stubs/eslint"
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
  n=0
  for line in "${E2E[@]}" "${RUNS[@]:0:10}"; do
    n=$((n + 1))
    fill "$line" PROTECTED_TESTS "$d/gk-step.sh $d/out/extra.txt"
    printf '%s\n' 'BASE_BRANCH=trunk' 'OP==' "EXTRA_FAST_CMD=$FL" > "$CFG"
    rm -f "$d/out/extra.txt"
    out=$(cd "$OUTER" && PATH="$WORK/stubs:$PATH" "$AV" fast --all 2>&1 </dev/null); rc=$?
    if (( SHOW )); then printf '\n$ %s\n%s\n' "$FL" "$out"; fi
    if (( n <= ${#E2E[@]} )); then
      code "$m: $line exits 2" 2
      has "$m: $line names the key" "EXTRA_FAST_CMD sets PROTECTED_TESTS:"
      if [[ ! -e "$d/out/extra.txt" ]]; then ok; else bad "$m: $line never runs its step"; fi
    else
      code "$m: $line exits 0" 0
      if [[ -e "$d/out/extra.txt" ]]; then ok; else bad "$m: $line runs its step"; fi
    fi
  done
done
unset d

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
cp "$WORK/stubs/eslint" "$P/bin/eslint"
CWDS=0
seen() {  # seen <line>: SEEN is what the step reported when bash ran the line, in a directory no other line has written
  CWDS=$((CWDS + 1)); mkdir "$P/cwd/$CWDS"
  SEEN=$'\n'$(cd "$P/cwd/$CWDS" && env -i PATH="$P/bin:$PATH" HOME="$HOME" OP='=' timeout 30 \
    bash --norc --noprofile -c "$1" 2>/dev/null </dev/null)$'\n'
}
sets() { seen "$1"; [[ "$SEEN" == *$'\n'"SET $2"$'\n'* ]]; }  # sets <line> <key>
harmless() { seen "$1"; out=$SEEN; [[ "$SEEN" == *$'\n'RAN$'\n'* && "$SEEN" != *"SET "* ]]; }  # harmless <line>

L=()
for line in "${SETS[@]}"; do
  for k in "${ALLK[@]}"; do fill "$line" "$k" step; L+=("$FL"); done
done
guard_lines "$CORE" "the lines that set a key" "${L[@]}"
for i in "${!SETS[@]}"; do
  NS="" NR_=""
  for j in "${!ALLK[@]}"; do
    at=$(( i * ${#ALLK[@]} + j )) k=${ALLK[j]}
    sets "${L[at]}" "$k" || NS+="  ${L[at]}"$'\n'
    [[ "${GR[at]}" == 2$'\t'*"EXTRA_FAST_CMD sets $k:"* ]] || NR_+="  ${GR[at]%%$'\t'*}: ${L[at]}"$'\n'
  done
  out=$NS
  if [[ -z "$NS" ]]; then ok; else bad "harness: bash sets every key with: ${SETS[i]}"; fi
  out=$NR_
  if [[ -z "$NR_" ]]; then ok; else bad "refused naming the key, for every key: ${SETS[i]}"; fi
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
  if harmless "$line"; then ok; else bad "harness: the control runs and sets nothing: $line"; fi
done

# ---- The new false refusals (R10) -----------------------------------------------------------------------------------------
bullet=$(awk '/^- A repo.s own `EXTRA_FAST_CMD` that sets a guard key/ {on = 1} on; on && /^- A kit mode.s script gets no guard key/ {exit}' "$CORE/ADAPTER.md")
comment=$(awk '/^av_extra_fast_guard\(\) \{/ {on = 1; print; next} on && !/^  #/ {exit} on' "$CORE/lib/verify/config.sh")
for line in "${FALSE[@]}"; do
  L=(); for k in "${ALLK[@]}"; do L+=("${line//KEY/"$k"}"); done
  guard_lines "$CORE" "the false refusal $line" "${L[@]}"
  NR_=""
  for j in "${!ALLK[@]}"; do
    [[ "${GR[j]}" == 2$'\t'*"EXTRA_FAST_CMD sets ${ALLK[j]}:"* ]] || NR_+="  ${GR[j]%%$'\t'*}: ${L[j]}"$'\n'
  done
  out=$NR_
  if [[ -z "$NR_" ]]; then ok; else bad "the false refusal is refused naming the key, for every key: $line"; fi
  if harmless "${L[0]}; step"; then ok; else bad "harness: the false refusal sets nothing: $line"; fi
  out="wanted: ${L[0]}"
  if [[ "$bullet" == *"${L[0]}"* ]]; then ok; else bad "ADAPTER.md's bullet names the false refusal: $line"; fi
  if [[ "$comment" == *"${L[0]}"* ]]; then ok; else bad "the guard's comment names the false refusal: $line"; fi
done

# ---- Cost (R8) ----------------------------------------------------------------------------------------------------------
# Each line is its own child, so the limit is per line. All six keys end the line, so every key's checks run.
tail_=" ${ALLK[*]}"
cost() {  # cost <lead> <unit>
  local s=$1
  while (( ${#s} < 1024 )); do s+=$2; done
  s=${s:0:1024 - ${#tail_}}$tail_
  printf '%s\n' "$s" > "$P/cost"
  out=$(env -i PATH="$PATH" HOME="$HOME" timeout 5 bash --norc --noprofile "$P/guard.sh" "$P" "$CORE" "$P/cost" 2>&1 </dev/null)
  rc=$?
  out="child exit $rc, ${#s} bytes: ${out:0:300}"
  if (( rc == 0 && ${#s} == 1024 )) && [[ "$out" == *" bytes: "[02]$'\t'*"end 1" ]]; then ok
  else bad "1,024 bytes of [$2] after [$1]: exit 0 or 2 within 5 s"; fi
}
cost '$e"declare" ' 'zz=" "* '
cost '' '$e"declare" '
cost '"declare" ' '";"* '
cost '' '"declare" "a;b" '

# ---- The generator (R5, R7) -----------------------------------------------------------------------------------------------
# Every pick takes RANDOM from this shell only, so the seed replays it.
of() { local n=$(( RANDOM % $# )); shift "$n"; OF=$1; }  # of <text...>: OF is one of them
SEP=('" "' "' '" '\ ' '"a b"' '";"' '\;' '"&"' '\&' '"a;b"' $'"\t"' '"; "')
PLAIN=('' '' 'q' '$e' '""' '$e"x"')
GL=() GK=()
RANDOM=$SEED
for (( i = 0; i < 240; i++ )); do
  k=${ALLK[i % 6]}
  of '' '' 'command ' 'builtin '; w=$OF
  if (( i % 2 )); then of '$e' '$e' '"$e"' '$e$e'; w+=$OF; fi
  of '"declare"' "'typeset'" 'decl"are"' '"type"set' '""declare'; w+="$OF "
  of '' '' '-x '; w+=$OF
  if (( i % 4 < 2 )); then of zz= 'zz=q' 'aa=1 zz='; w+=$OF; fi
  of "${PLAIN[@]}"; w+=$OF
  of "${SEP[@]}"; w+=$OF
  of "${PLAIN[@]}"; w+=$OF
  of '*' '?' '[q]' '$g'; w+=$OF
  of '' '' "${SEP[@]}"; w+=$OF
  of '-i' '-x -i' '-"i"' '$o' '"$o"' '$e-i' '{-i,}' '2>&1 -i'; w+=" $OF"
  of "\"$k \$OP 5\"" "${k%?}\\${k: -1}\" \$OP 5\""; v=$OF
  # Every eighth line has plain arithmetic too, so 0.9.0's guard refuses some.
  n=""; (( i % 8 )) || n=': $((1)); '
  GL+=("export $k; ${n}shopt -s nullglob; g=\\*; o=-i; $w y; y=$v; step") GK+=("$k")
done
guard_lines "$CORE" "the generated lines" "${GL[@]}"; NEW=("${GR[@]}")
guard_lines "$OLD" "0.9.0's guard on the generated lines" "${GL[@]}"; WAS=("${GR[@]}")
nset=0 nold=0 miss=0 miss_show="" loose=0 loose_show="" refused_old=0
for i in "${!GL[@]}"; do
  if [[ "${WAS[i]}" == 2$'\t'* ]]; then
    refused_old=$((refused_old + 1))
    [[ "${NEW[i]}" == 2$'\t'* ]] || { loose=$((loose + 1)); (( loose > 12 )) || loose_show+="  ${GL[i]}"$'\n'; }
  fi
  sets "${GL[i]}" "${GK[i]}" || continue
  nset=$((nset + 1))
  [[ "${WAS[i]}" != 0$'\t'* ]] || nold=$((nold + 1))
  [[ "${NEW[i]}" == 2$'\t'*"EXTRA_FAST_CMD sets ${GK[i]}:"* ]] \
    || { miss=$((miss + 1)); (( miss > 12 )) || miss_show+="  ${NEW[i]%%$'\t'*}: ${GL[i]}"$'\n'; }
done
out="seed $SEED: $nset of ${#GL[@]} set a key, 0.9.0 runs $nold"
printf '# %s\n' "$out"
if (( nset > 100 && nold > 0 )); then ok; else bad "generator: most lines set a key and 0.9.0's guard runs some"; fi
out="GK_SEED=$SEED replays it; the first let through:"$'\n'"$miss_show"
if (( miss == 0 )); then ok; else bad "generator: every line that sets a key is refused naming it ($miss let through)"; fi
out="GK_SEED=$SEED replays it; 0.9.0 refuses $refused_old; the first this guard doesn't:"$'\n'"$loose_show"
if (( loose == 0 && refused_old > 0 )); then ok; else bad "R7: every generated line 0.9.0's guard refuses, this one refuses"; fi

finish
