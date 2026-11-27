#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, jq filters and the git shim's lines
# core-config-trust T8 (R12-R15, R27, R28): base_branch tries BASE_BRANCH_FALLBACKS, and kit-info health WARNs on a
# bad entry. Signatures later code calls:
#   base_branch <repo> [<cfgroot>]  (lib/common.sh): BASE_BRANCH (repo config), else origin/HEAD, else the first
#     BASE_BRANCH_FALLBACKS entry that is a valid branch name (git check-ref-format --branch, decided in bash with no
#     fork) and exists as a local branch (refs/heads/<entry>), tried in order with one `git rev-parse` each, else
#     main. An empty value counts as the default, `main master`; a value whose entries are all invalid or missing
#     gives main. check-ref-format accepts @, which rev-parse resolves to HEAD: it's tried, and isn't a branch.
#   kit-info health: a WARN line naming each BASE_BRANCH_FALLBACKS entry `git check-ref-format --branch` rejects.
# In scratch repos with no origin/HEAD, on the web mock (BASE_BRANCH_FALLBACKS=main mainline master) and on a scratch
# copy of the workspace mock with that line appended (plan.md T8: mainline, not tasks.md's trunk):
# - only mainline exists: found under main mainline master, and main comes back under the default; main and mainline
#   both exist: main wins; mainline and master both exist: mainline under the list, master under the default;
# - BASE_BRANCH and origin/HEAD still win over the list;
# - an entry check-ref-format rejects is skipped (a resolvable one such as mainline~1 too), and health WARNs naming
#   it; with the mock's valid list, no WARN names mainline;
# - BASE_BRANCH_FALLBACKS= counts as the default;
# - the test guard and the Stop gate use the fallback: a test committed on mainline is blocked as existing on
#   mainline, not HEAD, and the gate sees committed changes against mainline;
# - R15: base_branch's body reads the key with ka_val and adds no $( to 0.3.2's two (cfg_get, symbolic-ref); a
#   logging git shim first on PATH shows symbolic-ref, then one rev-parse per entry tried and none for a skipped one;
# - a property over generated lists (fixed seed), on both mocks: base_branch returns what the oracle (check-ref-format
#   and refs/heads/<entry>, computed here) says, and git ran exactly the rev-parses of the valid entries up to the
#   hit. The repo holds a file named mainline, so an entry like m* that a shell glob expands gives the wrong answer.
# Synthetic data only; every tree is built under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
GUARD="$CORE/hooks/kit-guard-tests.sh"
GATE="$CORE/hooks/kit-require-verify.sh"
# cfg_get lets an environment variable of a config key's name win: keep the caller's out of it.
unset BASE_BRANCH_FALLBACKS PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER AGENT_SKIP_VERIFY_GATE VERIFY_STAMP
cd "$WORK" || exit 2
REALGIT=$(command -v git) || exit 2

# ---- Helpers --------------------------------------------------------------------------------------------------------
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
# kitcopy <name> <mock> [<line>...]: $WORK/kits/<name>/kit, a copy of tests/mocks/<mock>/kit without its own
# BASE_BRANCH_FALLBACKS line, then each <line> appended.
kitcopy() {
  local d="$WORK/kits/$1/kit" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit/." "$d/"
  grep -v '^BASE_BRANCH_FALLBACKS=' "$CORE/tests/mocks/$m/kit/adapter.conf" >"$d/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >>"$d/adapter.conf"
}
ka() { printf '%s\n' "$WORK/kits/$1/kit/adapter.conf"; }
# mkrepo <dir> <first branch> [<branch>...]: two commits on the first branch, each other branch made from it, and the
# web mock's two config files with no BASE_BRANCH (both there, so config_files never asks git for the main checkout).
mkrepo() {
  local d=$1 b; new_git "$d" "$2"
  mkdir -p "$d/.kit" "$d/.agent"; printf '# synthetic\n' >"$d/.kit/mock.conf"; printf '# synthetic\n' >"$d/.agent/mock.local.conf"
  commit "$d" config
  for b in "${@:3}"; do git -C "$d" branch "$b"; done
}
# bb <adapter> <repo> [<cfgroot>]: base_branch from the sourced libraries, run in <repo>; the answer in $out.
bb() {
  out=$(cd "$2" && KIT_ADAPTER="$1" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && base_branch "${@:2}"' _ "$CORE" "${@:2}" 2>"$WORK/bb.err"); rc=$?
  [[ -s "$WORK/bb.err" ]] && out+=$'\n'"stderr: $(<"$WORK/bb.err")"
  return 0
}
# The logging git: every call's arguments, one line each, to $SHIM_LOG, then the real git.
SHIM="$WORK/shim"; mkdir -p "$SHIM"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$SHIM_LOG"\nexec %q "$@"\n' "$REALGIT" >"$SHIM/git"; chmod +x "$SHIM/git"
# bbshim <adapter> <repo> [<cfgroot>]: bb with the logging git first on PATH, the log cleared after the libraries load;
# the answer in $out, then tried_of on the log.
bbshim() {
  : >"$WORK/git.log"
  out=$(cd "$2" && PATH="$SHIM:$PATH" SHIM_LOG="$WORK/git.log" KIT_ADAPTER="$1" bash -c \
    '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && : >"$SHIM_LOG" && base_branch "${@:2}"' _ "$CORE" "${@:2}" 2>"$WORK/bb.err"); rc=$?
  tried_of "$(<"$WORK/git.log")"
}
# tried_of <log>: $tried, the last word of each rev-parse line (refs/heads/ dropped), space-separated, in order;
# $ngit, the number of git calls.
tried=""; ngit=0
tried_of() {
  local l w; tried="" ngit=0
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    ngit=$((ngit + 1))
    [[ " $l " == *" rev-parse "* ]] || continue
    w=${l##* }; w=${w#refs/heads/}; tried+="${tried:+ }$w"
  done <<<"$1"
}
# hook <adapter> <script> <dir> <stdin>: run a kit hook from <dir> as Claude Code does; exit in $hrc, stderr in $out.
hrc=0
hook() {
  ( cd "$3" && printf '%s' "$4" | env KIT_ADAPTER="$1" "$2" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err")
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n' "${2##*/}" "$4" "$hrc" "$out"; fi
  return 0
}
edit_payload() {  # edit_payload <file> <cwd>
  jq -n --arg f "$1" --arg cwd "$2" '{session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
    hook_event_name: "PreToolUse", tool_name: "Edit", tool_input: {file_path: $f, old_string: "a", new_string: "b", replace_all: false}}'
}
stop_payload() {  # stop_payload <cwd>
  jq -n --arg cwd "$1" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, session_id: "test", last_assistant_message: "x"}'
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntf() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not contain: $2)"; else ok; fi; }
# health <adapter> <dir>: kit-info health --no-verify from <dir>; its WARN lines in $warns, all of it in $out.
warns=""
health() {
  out=$(cd "$2" && KIT_ADAPTER="$1" "$CORE/bin/kit-info" health --no-verify 2>&1); rc=$?
  warns=$(grep '^WARN ' <<<"$out")
  return 0
}
warns_naming() {  # warns_naming <label> <text>: some WARN line holds <text>
  if grep -qF -- "$2" <<<"$warns"; then ok; else out=$warns; bad "$1 (no WARN line names: $2)"; fi
}
no_warn_naming() {
  if grep -qF -- "$2" <<<"$warns"; then out=$warns; bad "$1 (a WARN line names: $2)"; else ok; fi
}

# ---- R15: the body ---------------------------------------------------------------------------------------------------
body=$(KIT_ADAPTER="$WEB_A" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && declare -f base_branch' _ "$CORE") || exit 2
out=$body
if [[ "$body" =~ ka_val[[:space:]]+[A-Za-z_][A-Za-z0-9_]*[[:space:]]+BASE_BRANCH_FALLBACKS ]]; then ok
else bad "R15: base_branch reads BASE_BRANCH_FALLBACKS with ka_val"; fi
hasntf "R15: base_branch never calls ka_get" "ka_get"
stripped=${body//'$('/}; nsub=$(( (${#body} - ${#stripped}) / 2 ))
if (( nsub <= 2 )); then ok; else bad "R15: base_branch adds no \$( to 0.3.2's two (cfg_get, symbolic-ref): it has $nsub"; fi
hasntf "R15: and no backquotes" '`'

# ==== The web mock: one repo =========================================================================================
kitcopy web-default web
kitcopy web-bad web 'BASE_BRANCH_FALLBACKS=mainline~1 bad..x -lead mainline'
kitcopy web-at web 'BASE_BRANCH_FALLBACKS=@ mainline'
kitcopy web-allbad web 'BASE_BRANCH_FALLBACKS=bad..x'
kitcopy web-empty web 'BASE_BRANCH_FALLBACKS='
WEB_DEF=$(ka web-default) WEB_BAD=$(ka web-bad) WEB_ALLBAD=$(ka web-allbad) WEB_EMPTY=$(ka web-empty)
out=$(grep -c '^BASE_BRANCH_FALLBACKS=main mainline master$' "$WEB_A"); eq "the web mock sets main mainline master" "$out" 1

ML="$WORK/web/mainline" BOTH="$WORK/web/both" MM="$WORK/web/mm" OR="$WORK/web/origin"
mkrepo "$ML" mainline
mkrepo "$BOTH" main mainline
mkrepo "$MM" mainline master
mkrepo "$OR" mainline

bb "$WEB_A" "$ML"; eq "web R13: only mainline: found under main mainline master" "$out" mainline
bb "$WEB_DEF" "$ML"; eq "web R13: only mainline: main under the default" "$out" main
bb "$WEB_A" "$BOTH"; eq "web R13: main and mainline: main wins" "$out" main
bb "$WEB_A" "$MM"; eq "web R13: mainline and master: mainline, in the list's order" "$out" mainline
bb "$WEB_DEF" "$MM"; eq "web R13: mainline and master: master under the default" "$out" master

printf 'BASE_BRANCH=release\n' >"$OR/.agent/mock.local.conf"
bb "$WEB_A" "$OR"; eq "web: BASE_BRANCH wins over the list" "$out" release
printf '# synthetic\n' >"$OR/.agent/mock.local.conf"
git -C "$OR" update-ref refs/remotes/origin/devel HEAD
git -C "$OR" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/devel
bb "$WEB_A" "$OR"; eq "web: origin/HEAD wins over the list" "$out" devel
printf 'BASE_BRANCH=release\n' >"$OR/.agent/mock.local.conf"
bb "$WEB_A" "$OR"; eq "web: BASE_BRANCH still wins over origin/HEAD" "$out" release
printf '# synthetic\n' >"$OR/.agent/mock.local.conf"

bb "$WEB_BAD" "$ML"; eq "web R14: invalid entries (mainline~1 bad..x -lead) are skipped" "$out" mainline
bb "$(ka web-at)" "$ML"; eq "web R13: @ is a valid branch name but no local branch (rev-parse would say HEAD): mainline" "$out" mainline
bb "$WEB_ALLBAD" "$MM"; eq "web R13/R14: a list of only invalid entries isn't the default: main" "$out" main
bb "$WEB_EMPTY" "$MM"; eq "web R14: BASE_BRANCH_FALLBACKS= counts as the default (master found)" "$out" master
bb "$WEB_EMPTY" "$ML"; eq "web R14: BASE_BRANCH_FALLBACKS= counts as the default (mainline isn't in it)" "$out" main

health "$WEB_BAD" "$ML"
warns_naming "web R14: health WARNs naming bad..x" "bad..x"
warns_naming "web R14: health WARNs naming mainline~1" "mainline~1"
warns_naming "web R14: health WARNs naming -lead" "-lead"
health "$WEB_A" "$ML"
no_warn_naming "web R14: with the mock's valid list, no WARN names mainline" "mainline"

bbshim "$WEB_A" "$ML"
eq "web R15 shim: the base" "$out" mainline
eq "web R15 shim: one rev-parse per entry tried, in order" "$tried" "main mainline"
eq "web R15 shim: symbolic-ref plus those, no other git" "$ngit" 3
bbshim "$WEB_BAD" "$ML"
eq "web R15 shim: skipped entries get no rev-parse" "$tried" mainline
eq "web R15 shim: two git calls in all" "$ngit" 2
bbshim "$WEB_DEF" "$ML"
eq "web R15 shim: none found: main" "$out" main
eq "web R15 shim: the default's entries tried" "$tried" "main master"

# The hooks, on a repo whose only base candidate is mainline.
G="$WORK/web/guard"
mkrepo "$G" mainline
mkdir -p "$G/tests" "$G/src"; printf 'a c base test\n' >"$G/tests/t.sh"; printf 'export const a = 1;\n' >"$G/src/app.js"
commit "$G" "tests on mainline"
git -C "$G" checkout -q -b ship/x
printf 'a c new test\n' >"$G/tests/b.sh"; printf 'export const a = 2;\n' >"$G/src/app.js"
commit "$G" "branch work"
hook "$WEB_A" "$GUARD" "$G" "$(edit_payload "$G/tests/t.sh" "$G")"
hcode "web guard: a test committed on mainline blocks" 2
hasf "web guard: it's an existing test on mainline" "Blocked: tests/t.sh is an existing test on mainline."
hasntf "web guard: not HEAD" "on HEAD"
hook "$WEB_A" "$GUARD" "$G" "$(edit_payload "$G/tests/b.sh" "$G")"
hcode "web guard: a test committed only on the branch is allowed" 0
hook "$WEB_A" "$GATE" "$G" "$(stop_payload "$G")"
hcode "web gate: committed changes against mainline, no stamp, block" 2
hasf "web gate: names the committed source" "  - src/app.js"
hasf "web gate: and the committed test" "  - tests/b.sh"
git -C "$G" checkout -q mainline
hook "$WEB_A" "$GATE" "$G" "$(stop_payload "$G")"
hcode "web gate: on mainline itself, unchanged, passes" 0
git -C "$G" checkout -q ship/x

# ==== The workspace mock: a scratch copy with the key appended; config at the workspace root ========================
kitcopy ws-fb workspace 'BASE_BRANCH_FALLBACKS=main mainline master'
kitcopy ws-fb-stamp workspace 'BASE_BRANCH_FALLBACKS=main mainline master' 'VERIFY_STAMP=.agent/ws-stamp'
kitcopy ws-bad workspace 'BASE_BRANCH_FALLBACKS=mainline~1 bad..x mainline'
kitcopy ws-empty workspace 'BASE_BRANCH_FALLBACKS='
WS_FB=$(ka ws-fb) WS_STAMP=$(ka ws-fb-stamp) WS_BAD=$(ka ws-bad) WS_EMPTY=$(ka ws-empty)
out=$(grep -c '^BASE_BRANCH_FALLBACKS=' "$WS_A"); eq "the workspace mock itself doesn't set the key" "$out" 0

W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf '# synthetic\n' >"$W/.wskit/kit.conf"
new_git "$W/src/a" mainline; printf 'a\n' >"$W/src/a/x.txt"; commit "$W/src/a" second
new_git "$W/src/b" main; git -C "$W/src/b" branch mainline
new_git "$W/src/c" mainline; git -C "$W/src/c" branch master
new_git "$W/src/d" mainline

bb "$WS_FB" "$W/src/a" "$W"; eq "ws R13: only mainline: found under main mainline master" "$out" mainline
bb "$WS_A" "$W/src/a" "$W"; eq "ws R13: only mainline: main under the default (the mock as it stands)" "$out" main
bb "$WS_FB" "$W/src/b" "$W"; eq "ws R13: main and mainline: main wins" "$out" main
bb "$WS_FB" "$W/src/c" "$W"; eq "ws R13: mainline and master: mainline, in the list's order" "$out" mainline
bb "$WS_A" "$W/src/c" "$W"; eq "ws R13: mainline and master: master under the default" "$out" master

printf 'BASE_BRANCH=release\n' >"$W/.wskit/kit.conf"
bb "$WS_FB" "$W/src/a" "$W"; eq "ws: BASE_BRANCH at the workspace root wins over the list" "$out" release
printf '# synthetic\n' >"$W/.wskit/kit.conf"
git -C "$W/src/d" update-ref refs/remotes/origin/devel HEAD
git -C "$W/src/d" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/devel
bb "$WS_FB" "$W/src/d" "$W"; eq "ws: origin/HEAD wins over the list" "$out" devel

bb "$WS_BAD" "$W/src/a" "$W"; eq "ws R14: invalid entries (mainline~1 bad..x) are skipped" "$out" mainline
bb "$WS_EMPTY" "$W/src/c" "$W"; eq "ws R14: BASE_BRANCH_FALLBACKS= counts as the default (master found)" "$out" master
bb "$WS_EMPTY" "$W/src/a" "$W"; eq "ws R14: BASE_BRANCH_FALLBACKS= counts as the default (mainline isn't in it)" "$out" main

health "$WS_BAD" "$W"
warns_naming "ws R14: health WARNs naming bad..x" "bad..x"
warns_naming "ws R14: health WARNs naming mainline~1" "mainline~1"
health "$WS_FB" "$W"
no_warn_naming "ws R14: with a valid list, no WARN names mainline" "mainline"

bbshim "$WS_FB" "$W/src/a" "$W"
eq "ws R15 shim: the base" "$out" mainline
eq "ws R15 shim: one rev-parse per entry tried, in order" "$tried" "main mainline"
eq "ws R15 shim: symbolic-ref plus those, no other git" "$ngit" 3
bbshim "$WS_BAD" "$W/src/a" "$W"
eq "ws R15 shim: skipped entries get no rev-parse" "$tried" mainline

# The hooks: src/a's only base candidate is mainline; the other repos sit clean on their bases.
A="$W/src/a"
mkdir -p "$A/tests" "$A/src"; printf 'a c base test\n' >"$A/tests/t.sh"; printf 'export const a = 1;\n' >"$A/src/app.js"
commit "$A" "tests on mainline"
git -C "$A" checkout -q -b feature/x
printf 'a c new test\n' >"$A/tests/b.sh"; printf 'export const a = 2;\n' >"$A/src/app.js"
commit "$A" "branch work"
hook "$WS_FB" "$GUARD" "$W" "$(edit_payload "$A/tests/t.sh" "$W")"
hcode "ws guard: a test committed on mainline blocks" 2
hasf "ws guard: it's an existing test on mainline" "Blocked: tests/t.sh is an existing test on mainline."
hasntf "ws guard: not HEAD" "on HEAD"
hook "$WS_FB" "$GUARD" "$W" "$(edit_payload "$A/tests/b.sh" "$W")"
hcode "ws guard: a test committed only on the branch is allowed" 0
hook "$WS_STAMP" "$GATE" "$W" "$(stop_payload "$W")"
hcode "ws gate: committed changes against mainline, no stamp, block" 2
hasf "ws gate: names the committed source, prefixed with its repo" "  - src/a/src/app.js"
git -C "$A" checkout -q mainline
hook "$WS_STAMP" "$GATE" "$W" "$(stop_payload "$W")"
hcode "ws gate: every repo on its base, unchanged, passes" 0
git -C "$A" checkout -q feature/x

# ==== Property: generated lists, on both mocks ======================================================================
# Pool: valid and present, valid and missing, invalid but resolvable by rev-parse, and invalid.
POOL=(mainline rel/one dev-x main master nope gone/away
      'mainline~1' 'mainline^' @ 'mainline@{0}' 'rel/one^{commit}'
      bad..x -lead a:b 'q?' 'm*' '*' x.lock /lead trail/ end. .hid rel/.hid a//b 'br[x' 'back\slash' rel/one.lock/z)
P="$WORK/prop/web" WP="$WORK/prop/ws"
mkrepo "$P" mainline rel/one dev-x
printf 'a file named like the branch\n' >"$P/mainline"; commit "$P" "a file named mainline"
mkdir -p "$WP/.wskit"; printf '# synthetic\n' >"$WP/.wskit/kit.conf"
new_git "$WP/src/p" mainline; printf 'a file named like the branch\n' >"$WP/src/p/mainline"; commit "$WP/src/p" second
git -C "$WP/src/p" branch rel/one; git -C "$WP/src/p" branch dev-x
declare -A VALID=() EXISTS=()
for e in "${POOL[@]}"; do
  if git check-ref-format --branch "$e" >/dev/null 2>&1; then VALID[$e]=1; else VALID[$e]=0; fi
  if git -C "$P" show-ref --verify -q "refs/heads/$e" 2>/dev/null; then EXISTS[$e]=1; else EXISTS[$e]=0; fi
done
eq "oracle: mainline is a valid branch name" "${VALID[mainline]}" 1
eq "oracle: bad..x isn't" "${VALID[bad..x]}" 0
eq "oracle: mainline~1 isn't" "${VALID[mainline~1]}" 0
eq "oracle: rel/one exists" "${EXISTS[rel/one]}" 1
out=$(git -C "$P" rev-parse --verify -q 'mainline~1'); rc=$?; code "oracle: mainline~1 resolves, so skipping it shows" 0

N=60 RANDOM=8
EXP_B=() EXP_T=()
: >"$WORK/prop.lists"
for (( i = 0; i < N; i++ )); do
  list=() n=$((RANDOM % 6)) ; declare -A used=()
  while (( ${#list[@]} < n )); do
    j=$((RANDOM % ${#POOL[@]})); [[ -n "${used[$j]:-}" ]] && continue
    used[$j]=1; list+=("${POOL[j]}")
  done
  unset used
  printf '%s\n' "${list[*]}" >>"$WORK/prop.lists"
  (( n > 0 )) || list=(main master)
  eb=main et=""
  for e in "${list[@]}"; do
    (( VALID[$e] )) || continue
    et+="${et:+ }$e"
    if (( EXISTS[$e] )); then eb=$e; break; fi
  done
  EXP_B+=("$eb"); EXP_T+=("$et")
done

# The child: one bash that sources the libraries, then for each list rewrites its adapter and reloads it (ka_load),
# clears the git log and asks base_branch. One line out per list: the base, a tab, the git log joined with |.
prop_child='
  . "$1/lib/adapter.sh" && . "$1/lib/common.sh" || exit 2
  base=$(<"$2"); repo=$3; cfg=$4
  while IFS= read -r l; do
    printf "%s\n%s\n" "$base" "BASE_BRANCH_FALLBACKS=$l" >"$KIT_ADAPTER"
    ka_load
    : >"$SHIM_LOG"
    b=$(base_branch "$repo" "$cfg")
    printf "%s\t%s\n" "$b" "$(tr "\n" "|" <"$SHIM_LOG")"
  done <"$5"
'
prop() {  # prop <tag> <mock> <repo> <cfgroot>
  local tag=$1 a d bad=0 i=0 gb glog prc lines
  kitcopy "prop-$tag" "$2"; a=$(ka "prop-$tag"); d=${a%/adapter.conf}
  cp "$a" "$d/base.conf"
  (cd "$3" && PATH="$SHIM:$PATH" SHIM_LOG="$WORK/prop-$tag.log" KIT_ADAPTER="$a" \
    bash -c "$prop_child" _ "$CORE" "$d/base.conf" "$3" "$4" "$WORK/prop.lists" >"$WORK/prop-$tag.out" 2>"$WORK/prop-$tag.err"); prc=$?
  out=$(<"$WORK/prop-$tag.err"); code_rc=$prc
  if (( code_rc == 0 )); then ok; else bad "$tag property: the child ran (exit $code_rc)"; fi
  lines=$(wc -l <"$WORK/prop-$tag.out"); eq "$tag property: one answer per list" "$lines" "$N"
  while IFS=$'\t' read -r gb glog; do
    tried_of "${glog//|/$'\n'}"
    if [[ "$gb" != "${EXP_B[i]}" || "$tried" != "${EXP_T[i]}" || "$ngit" != $(( 1 + $(wc -w <<<"${EXP_T[i]}") )) ]]; then
      (( bad++ == 0 )) && out="list: $(sed -n "$((i + 1))p" "$WORK/prop.lists")"$'\n'"got: $gb, tried '$tried', $ngit git calls"$'\n'"wanted: ${EXP_B[i]}, tried '${EXP_T[i]}'"
    fi
    i=$((i + 1))
  done <"$WORK/prop-$tag.out"
  if (( bad == 0 )); then ok; else bad "$tag property R13-R15: base_branch matches the oracle and tries only valid entries ($bad of $N differ)"; fi
}
code_rc=0
prop web web "$P" "$P"
prop ws workspace "$WP/src/p" "$WP"

finish
