#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-config-trust T10 (R16-R20, R27, R28): the test guard's protected-test globs gain the ones the kit's
# kit_test_globs prints for a root, only ever adding, and a crashing or unknown answer refuses every edit under that
# root. Both mocks: the workspace mock as it is (it defines both functions), and a scratch copy of the web mock's kit/
# with the two functions appended (declare -f from a child bash that sources the workspace mock's adapter.sh). The web
# mock as it is, with no kit_test_globs, is the "function undefined" case. The mock protocol is
# tests/test-kit-info-config-trust.sh's: MOCK_TEST_GLOBS names a file of tab-separated "<root> <exit> <glob>" lines;
# the mock prints the glob of every line whose root matches (none for -) and exits with the first one's code (kill:
# SIGKILL, before printing), or 3 with no match. MOCK_CALL_LOG gets "kit_test_globs <root>" a call.
#
# The interface later code calls (design §3):
# - kit_protected_test <root> <rel> [<cfgroot>]: as 0.3.2 (a PROTECTED_TESTS config value replaces the built-in and
#   kit globs; a cfg_get refusal protects), then, when ka_has kit_test_globs, the globs `ka_call kit_test_globs <root>`
#   prints are added to whichever set is in force (R17), matched as the others are ([[ $rel == $g ]]). Asked at most
#   once per root per process (R16), cached in KC_TGLOBS["<root>"]. Each printed line has its trailing space dropped;
#   blank lines and lines starting with # are skipped. Exit 0: the lines are added. Exit 3: nothing is added, even
#   if it printed lines (R18). Any other exit, or a crash: KC_TGLOBS_BAD["<root>"] is set to a reason naming
#   kit_test_globs and <root>, and kit_protected_test returns 0 for every <rel> under that root (R19). Undefined:
#   kit_test_globs is never called (R20).
# - hooks/kit-guard-tests.sh: when kit_protected_test protects a file and KC_TGLOBS_BAD[$root] is set, kh_refuse with
#   it before the base-branch check, so new files are refused too: exit 2, a message naming kit_test_globs and ending
#   in kit-info health. The root is hook_root's (the edited file's repo).
# - kit-info health: when ka_has kit_test_globs, for each repo of the root (kc_repos), a FAIL line naming
#   kit_test_globs and the repo's absolute path when its answer is a crash or an exit other than 0 and 3. No FAIL line
#   names kit_test_globs on exits 0 and 3; with the function undefined, no line names it at all.
# Synthetic data only. Needs no git history of this repo. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths, and the mock matches roots exactly
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
export CORE_LIB="$CORE/lib"
GT="$CORE/hooks/kit-guard-tests.sh" KI="$CORE/bin/kit-info"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG AGENT_SKIP_VERIFY_GATE VERIFY_STAMP AGENT_IMPLEMENTER \
  PROTECTED_TESTS VENDORED_PATHS
TG="$WORK/test-globs" CALLS="$WORK/calls.log" PATHS="$WORK/paths"
cd "$WORK" || exit 2

# ---- The kits ------------------------------------------------------------------------------------------------------
WEB="$CORE/tests/mocks/web/kit/adapter.conf"        # the web mock as it is: kit_test_globs undefined
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"   # defines both functions, inert unless a MOCK_* variable is set
WEBF="$WORK/kits/webf/kit/adapter.conf"
mkdir -p "${WEBF%/*}" || exit 2
cp -R "$CORE/tests/mocks/web/kit/." "${WEBF%/*}/" || exit 2
fns=$(bash -c 'source "$1" >/dev/null 2>&1; declare -f kit_config_file kit_test_globs' _ "$CORE/tests/mocks/workspace/kit/adapter.sh" 2>&1); rc=$?
out=$fns; code "declare -f takes both functions from the workspace mock" 0
printf '\n%s\n' "$fns" >> "${WEBF%/*}/adapter.sh"

# ---- The roots -----------------------------------------------------------------------------------------------------
# Each repo has, committed on main: qa/check_a.txt (no built-in or kit glob covers it), tests/old.sh (a built-in glob
# does), checks/a.sh (only the PROTECTED_TESTS value below does) and src/app.sh (a source file).
files() {  # files <repo>
  mkdir -p "$1/qa" "$1/tests" "$1/checks" "$1/src"
  local f; for f in qa/check_a.txt tests/old.sh checks/a.sh src/app.sh; do printf 'x\n' > "$1/$f"; done
  git -C "$1" add qa/check_a.txt tests/old.sh checks/a.sh src/app.sh; git -C "$1" commit -qm t10
}
webrepo() {  # webrepo <dir>: a repo the web kit is on
  new_git "$1" main; mkdir -p "$1/.kit" "$1/.agent"; printf '# t10 web\n' > "$1/.kit/mock.conf"
  git -C "$1" add .kit/mock.conf; files "$1"
}
R1="$WORK/web1" R2="$WORK/web2"; webrepo "$R1"; webrepo "$R2"
W="$WORK/ws"; mkdir -p "$W/.wskit"; printf '# t10 ws\n' > "$W/.wskit/kit.conf"
new_git "$W/src/a" main; files "$W/src/a"; new_git "$W/src/b" main; files "$W/src/b"
PT='PROTECTED_TESTS=checks/* *.t qa/keep/*'
pt_on() { printf '%s\n' "# t10" "$PT" > "$1"; }   # pt_on <config file>: a repo PROTECTED_TESTS
pt_off() { printf '%s\n' "# t10" > "$1"; }        # pt_off <config file>: none

# ---- Helpers -------------------------------------------------------------------------------------------------------
tglobs() {  # tglobs [<root> <exit> <glob>]...: MOCK_TEST_GLOBS, one line per three arguments (none: every root exits 3)
  : > "$TG"
  while (( $# >= 3 )); do printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$TG"; shift 3; done
}
export MOCK_TEST_GLOBS="$TG"; tglobs
hrc=0 sout=""
hook() {  # hook <adapter> <dir> <payload>: the test guard; stderr in $out, stdout in $sout, the exit in $hrc
  ( cd "$2" && printf '%s' "$3" | KIT_ADAPTER="$1" "$GT" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n%s\n' "${GT##*/}" "$3" "$hrc" "$sout" "$out"; fi
  return 0
}
edit() { jq -n --arg f "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $cwd, tool_input: {file_path: $f, old_string: "x", new_string: "y"}}'; }
ed() { hook "$1" "$2" "$(edit "$2/$3" "$2")"; }  # ed <adapter> <root> <rel>: an Edit of <root>/<rel>, from <root>
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
blocked() { hcode "$1: exit 2" 2; has "$1: as an existing test" 'is an existing test'; }
refused() {  # refused <label>: exit 2, naming kit_test_globs and kit-info health
  hcode "$1: exit 2" 2; has "$1: the message names kit_test_globs" 'kit_test_globs'
  has "$1: the message names kit-info health" 'kit-info health'
}
src() {  # src <adapter> <dir> <body> [args...]: <body> in one child bash in <dir>, with the hooks' libraries sourced
  local a=$1 d=$2 body=$3; shift 3
  out=$(cd "$d" && KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
    . "$CORE_LIB/kit-common.sh" || exit 99; . "$CORE_LIB/kit-rules.sh" || exit 99
    '"$body" _ "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s) %s\nexit %s\n%s\n' "$d" "$body" "$rc" "$out"; fi
  return 0
}
health() {  # health <adapter> <dir>: kit-info health --no-verify in <dir>, its output in $out
  out=$(cd "$2" && KIT_ADAPTER="$1" "$KI" health --no-verify 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ (%s) kit-info health\nexit %s\n%s\n' "$2" "$rc" "$out"; fi
  return 0
}
tg_lines() {  # tg_lines <PASS|WARN|FAIL|any> <text>: the health lines in $out of that level naming kit_test_globs and <text>
  local l
  while IFS= read -r l; do
    [[ "$l" =~ ^(PASS|WARN|FAIL)[[:space:]] ]] || continue
    [[ "$1" == any || "$l" == "$1 "* ]] || continue
    [[ "$l" == *kit_test_globs* && "$l" == *"$2"* ]] && printf '%s\n' "$l"
  done <<<"$out"
  return 0
}
tg_fail() { local f; f=$(tg_lines FAIL "$2"); if [[ -n "$f" ]]; then ok; else bad "$1: a FAIL line names kit_test_globs and $2"; fi; }
tg_nofail() { local f; f=$(tg_lines FAIL "$2"); if [[ -z "$f" ]]; then ok; else out=$f; bad "$1: no FAIL line names kit_test_globs${2:+ and $2}"; fi; }
tg_none() { local f; f=$(tg_lines any ""); if [[ -z "$f" ]]; then ok; else out=$f; bad "$1: no health line names kit_test_globs"; fi; }
tg_calls() { grep '^kit_test_globs ' "$CALLS" 2>/dev/null; return 0; }  # the kit_test_globs lines of the call log

# ---- R17's paths, and the glob sets the property adds ---------------------------------------------------------------
N=220
dirs=("" tests/ test/ src/ src/tests/ checks/ qa/ qa/keep/ docs/ e2e/ formal/ lib/__tests__/ a/b/ fixtures/ src/fixtures/)
names=(foo bar_test test_x app check_a)
exts=(.test.js .spec.ts .py .sh .t .mockspec .md .snap .cfg .check .txt "")
RANDOM=4242
: > "$PATHS"
for (( i = 0; i < N; i++ )); do
  printf '%s%s%s\n' "${dirs[RANDOM % ${#dirs[@]}]}" "${names[RANDOM % ${#names[@]}]}" "${exts[RANDOM % ${#exts[@]}]}" >> "$PATHS"
done
pool=('qa/*' '*.check' 'docs/*.md' 'src/*' '!tests/*' '[!t]*' 'checks/*.t' 'tests/*' '*.txt' 'nothing/here' '*/fixtures/*' '?')
RANDOM=6161
SETS=()
for s in 0 1 2; do
  e=""; k=$(( 2 + RANDOM % 3 ))
  for (( i = 0; i < k; i++ )); do e+="${pool[RANDOM % ${#pool[@]}]}"$'\n'; done
  SETS+=("${e%$'\n'}")
done

# prun <adapter> <dir> <root> <cfgroot> <file>: kit_protected_test <root> <path> <cfgroot> for every path in $PATHS, in
# one sourced child (so one kit_test_globs call for the root), its exit a line in <file>.
prun() {
  ( cd "$2" && KIT_ADAPTER="$1" bash -c 'set -uo pipefail
    . "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
    . "$CORE_LIB/kit-common.sh" || exit 99; . "$CORE_LIB/kit-rules.sh" || exit 99
    kc_trust_prime "$2" || exit 98
    while IFS= read -r -u 3 p; do kit_protected_test "$1" "$p" "$2"; echo "$?"; done 3< "$3"' _ "$3" "$4" "$PATHS" ) > "$5" 2>&1
}
# pcheck <label> <base file> <with file> <globs, one a line>: R17 (nothing protected in <base> is unprotected in <with>)
# and R16 (<with> is <base> plus exactly the paths a glob matches). Sets PADDED to how many paths the globs added.
PADDED=0
pcheck() {
  local m=$1 g p i lost=0 wrong=0 want first=""; local -a P B G gs
  mapfile -t P < "$PATHS"; mapfile -t B < "$2"; mapfile -t G < "$3"
  mapfile -t gs <<<"$4"
  PADDED=0
  if (( ${#B[@]} == N && ${#G[@]} == N )); then ok; else out="base: ${#B[@]} lines, with: ${#G[@]} lines"$'\n'"$(head -n 5 "$3")"; bad "$m: both runs give $N answers"; return 0; fi
  for (( i = 0; i < N; i++ )); do
    p=${P[i]}
    if [[ "${B[i]}" == 0 ]]; then want=0
    else
      want=1
      # shellcheck disable=SC2053  # unquoted on purpose: a glob match, as kit_protected_test does
      for g in "${gs[@]}"; do [[ -n "$g" && "$p" == $g ]] && want=0; done
    fi
    if [[ "${B[i]}" == 0 && "${G[i]}" != 0 ]]; then lost=$((lost + 1)); [[ -n "$first" ]] || first="$p: protected without the globs, ${G[i]} with them"; fi
    if [[ "${G[i]}" != "$want" ]]; then wrong=$((wrong + 1)); [[ -n "$first" ]] || first="$p: ${G[i]} with the globs, wanted $want"; fi
    [[ "${B[i]}" != 0 && "${G[i]}" == 0 ]] && PADDED=$((PADDED + 1))
  done
  out="globs: ${4//$'\n'/ }; lost: $lost, wrong: $wrong; first: $first"
  if (( lost == 0 )); then ok; else bad "$m: R17, no path protected without the globs is unprotected with them"; fi
  if (( wrong == 0 )); then ok; else bad "$m: R16, the globs add exactly the paths they match"; fi
}
# prop <label> <base adapter> <adapter> <dir> <root> <cfgroot> <config file>: R17 over $N seeded paths, through the
# sourced kit_protected_test, under the built-in and kit globs and under a repo PROTECTED_TESTS.
prop() {
  local m=$1 ba=$2 a=$3 d=$4 r=$5 c=$6 cf=$7 regime s g nb added b1="" b2=""
  for regime in built-in PROTECTED_TESTS; do
    if [[ $regime == built-in ]]; then pt_off "$cf"; else pt_on "$cf"; fi
    tglobs
    prun "$ba" "$d" "$r" "$c" "$WORK/p-base"
    nb=$(grep -cx 0 "$WORK/p-base"); out=$(head -n 5 "$WORK/p-base")
    if (( nb > 0 && nb < N )); then ok; else bad "$m $regime: the paths include protected and unprotected ones (protected: $nb of $N)"; fi
    if [[ $regime == built-in ]]; then b1=$(<"$WORK/p-base"); else b2=$(<"$WORK/p-base"); fi
    added=0
    for s in 0 1 2; do
      tglobs; while IFS= read -r g; do printf '%s\t0\t%s\n' "$r" "$g" >> "$TG"; done <<<"${SETS[s]}"
      prun "$a" "$d" "$r" "$c" "$WORK/p-with"
      pcheck "$m $regime, glob set $s" "$WORK/p-base" "$WORK/p-with" "${SETS[s]}"
      added=$((added + PADDED))
    done
    if (( added > 0 )); then ok; else out=""; bad "$m $regime: the glob sets protect some path the globs in force don't"; fi
  done
  if [[ "$b1" != "$b2" ]]; then ok; else out=""; bad "$m: a repo PROTECTED_TESTS changes which paths are protected (the two glob sets differ)"; fi
  pt_off "$cf"; tglobs
}

# ---- The cases, for one mock ---------------------------------------------------------------------------------------
cases() {  # cases <label> <adapter> <base adapter> <kit root> <root 1> <cfg 1> <root 2> <cfg 2> <config file of root 1>
  local m=$1 a=$2 ba=$3 kr=$4 r1=$5 c1=$6 r2=$7 c2=$8 cf=$9 x lg

  # R16: a printed glob protects a file the built-in and kit globs don't, and with a repo PROTECTED_TESTS too.
  pt_off "$cf"; tglobs
  ed "$a" "$r1" qa/check_a.txt; hcode "$m no globs printed: qa/check_a.txt isn't a protected test" 0
  tglobs "$r1" 0 'qa/*.txt'
  ed "$a" "$r1" qa/check_a.txt; blocked "$m exit 0 printing qa/*.txt: qa/check_a.txt is protected"
  ed "$a" "$r1" tests/old.sh; blocked "$m exit 0: a built-in glob still protects tests/old.sh"
  ed "$a" "$r1" src/app.sh; hcode "$m exit 0: a source file stays editable" 0
  pt_on "$cf"; tglobs
  ed "$a" "$r1" tests/old.sh; hcode "$m PROTECTED_TESTS, no globs: it replaces the built-in globs (tests/old.sh is editable)" 0
  ed "$a" "$r1" qa/check_a.txt; hcode "$m PROTECTED_TESTS, no globs: qa/check_a.txt isn't protected" 0
  tglobs "$r1" 0 'qa/*.txt'
  ed "$a" "$r1" qa/check_a.txt; blocked "$m PROTECTED_TESTS, exit 0 printing qa/*.txt: qa/check_a.txt is protected"
  ed "$a" "$r1" checks/a.sh; blocked "$m PROTECTED_TESTS, exit 0: PROTECTED_TESTS still protects checks/a.sh"
  ed "$a" "$r1" src/app.sh; hcode "$m PROTECTED_TESTS, exit 0: a source file stays editable" 0
  pt_off "$cf"

  # R18: exit 3 adds nothing, even when it printed globs.
  tglobs "$r1" 3 'qa/*.txt'
  ed "$a" "$r1" qa/check_a.txt; hcode "$m exit 3 printing qa/*.txt: qa/check_a.txt isn't protected" 0
  src "$a" "$r1" 'kit_protected_test "$1" qa/check_a.txt "$2"; echo "qa=$?"; kit_protected_test "$1" tests/old.sh "$2"; echo "old=$?"' "$r1" "$c1"
  eq "$m exit 3: kit_protected_test adds nothing, and the built-in globs stand" "$out" $'qa=1\nold=0'

  # Blank lines and # lines are skipped, and trailing space is dropped.
  tglobs "$r1" 0 '' "$r1" 0 '#*' "$r1" 0 'qa/*.txt  ' "$r1" 0 'docs/*.md'
  src "$a" "$r1" 'for p in qa/check_a.txt "#notes.md" docs/x.md src/app.sh; do kit_protected_test "$1" "$p" "$2"; printf "%s=%s\n" "$p" "$?"; done' "$r1" "$c1"
  eq "$m lines: blank and # lines skipped, trailing space dropped, every other line added" "$out" $'qa/check_a.txt=0\n#notes.md=1\ndocs/x.md=0\nsrc/app.sh=1'

  # R19: a crash, or an exit other than 0 and 3, protects every file under that root, and only that root.
  for x in 1 2 5 kill; do
    tglobs "$r1" "$x" 'qa/*.txt'
    src "$a" "$r1" 'kit_protected_test "$1" src/app.sh "$2"; echo "app=$?"; kit_protected_test "$1" no/such/new.txt "$2"; echo "new=$?"
      kit_protected_test "$3" src/app.sh "$4"; echo "other=$?"' "$r1" "$c1" "$r2" "$c2"
    eq "$m kit_test_globs $x: every file under the root is protected, new ones too; another root isn't affected" "$out" $'app=0\nnew=0\nother=1'
  done
  # In the test guard, that refuses the edit (exit 2, naming kit-info health), new files included; health FAILs.
  for x in kill 5; do
    tglobs "$r1" "$x" -
    ed "$a" "$r1" src/app.sh; refused "$m kit_test_globs $x: the test guard refuses an edit to a source file"
    ed "$a" "$r1" src/new-t10.sh; refused "$m kit_test_globs $x: and to a new file"
    ed "$a" "$r1" newdir/deep/new.txt; refused "$m kit_test_globs $x: and to a new file in a new directory"
    ed "$a" "$r1" qa/check_a.txt; refused "$m kit_test_globs $x: and to an existing file"
    ed "$a" "$r2" src/app.sh; hcode "$m kit_test_globs $x for one root: an edit under another root passes" 0
    health "$a" "$kr"
    tg_fail "$m kit_test_globs $x: health FAILs for the root" "$r1"
    tg_nofail "$m kit_test_globs $x: health doesn't FAIL for a root whose answer is exit 3" "$r2"
  done
  tglobs "$r1" 0 'qa/*.txt' "$r2" 3 -
  health "$a" "$kr"
  tg_nofail "$m exits 0 and 3: health" ""

  # R16: one call per root per process, and each root gets its own call and its own answer.
  tglobs "$r1" 0 'qa/*.txt' "$r2" 0 'docs/*.md'
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" src "$a" "$r1" 'f() { kit_protected_test "$1" "$3" "$2"; printf "%s %s=%s\n" "$4" "$3" "$?"; }
    for i in 1 2; do for p in qa/check_a.txt docs/x.md src/app.sh; do f "$1" "$2" "$p" one; f "$3" "$4" "$p" two; done; done' "$r1" "$c1" "$r2" "$c2"
  eq "$m two roots: each gets its own answer" "$out" "$(printf '%s\n' 'one qa/check_a.txt=0' 'two qa/check_a.txt=1' \
    'one docs/x.md=1' 'two docs/x.md=0' 'one src/app.sh=1' 'two src/app.sh=1' 'one qa/check_a.txt=0' 'two qa/check_a.txt=1' \
    'one docs/x.md=1' 'two docs/x.md=0' 'one src/app.sh=1' 'two src/app.sh=1')"
  lg=$(tg_calls)
  eq "$m two roots: one process asks once per root, twelve reads later" "$lg" "kit_test_globs $r1"$'\n'"kit_test_globs $r2"
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" ed "$a" "$r1" qa/check_a.txt
  blocked "$m call log: the test guard protects qa/check_a.txt"
  lg=$(tg_calls)
  eq "$m call log: one hook process asks once, for the edited file's root" "$lg" "kit_test_globs $r1"
  rm -f "$CALLS"
  tglobs

  # R17 as a property.
  prop "$m property" "$ba" "$a" "$r1" "$r1" "$c1" "$cf"
}

cases web "$WEBF" "$WEB" "$R1" "$R1" "$R1" "$R2" "$R2" "$R1/.agent/mock.local.conf"
cases workspace "$WS" "$WS" "$W" "$W/src/a" "$W" "$W/src/b" "$W" "$W/.wskit/kit.conf"

# ---- R20: kit_test_globs undefined (the web mock as it is): never called, and the guard reads as 0.3.2 --------------
tglobs '*' kill -
rm -f "$CALLS"
export MOCK_CALL_LOG="$CALLS"
ed "$WEB" "$R1" qa/check_a.txt; hcode "undefined: qa/check_a.txt isn't a protected test" 0
ed "$WEB" "$R1" tests/old.sh; blocked "undefined: the built-in globs protect tests/old.sh"
ed "$WEB" "$R1" src/new-t10.sh; hcode "undefined: a new file passes" 0
ed "$WEB" "$R1" src/app.sh; hcode "undefined: a source file passes" 0
src "$WEB" "$R1" 'for p in qa/check_a.txt tests/old.sh src/app.sh x.mockspec; do kit_protected_test "$1" "$p" "$1"; printf "%s=%s\n" "$p" "$?"; done' "$R1"
eq "undefined: kit_protected_test as 0.3.2 (built-in and kit globs)" "$out" $'qa/check_a.txt=1\ntests/old.sh=0\nsrc/app.sh=1\nx.mockspec=0'
health "$WEB" "$R1"
tg_none "undefined: health"
lg=$(tg_calls)
eq "undefined: kit_test_globs is never called (the call log has no kit_test_globs line)" "$lg" ""
unset MOCK_CALL_LOG

finish
