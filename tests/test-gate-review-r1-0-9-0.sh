#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, injected functions and repo names: nothing may expand here
# Review r1 of core-0-9-0-gate, F1 to F9: a failed or cut-short repo list is never an empty one, and names are read and
# printed as they are. Each case runs on scratch copies of the mock kits, beside its nearest passing neighbour.
#   - F1: kit_changed_source fails, printing nothing, on a failed, killed or half-read workspace; so does the Stop hook.
#   - F2, F8: a repo's name is never a sed script in agent-verify diff, and reaches the screen and the report escaped.
#   - F3: a failed or killed list in agent-verify's own repo loop, or in the root plan's, is a FAIL with no stamp.
#   - F4, F6, F7: names are read under LC_ALL=C (kit_list_repos, the workspace's changed source, the untested record).
#   - F5: a deleted test's name stays escaped under bash's xpg_echo.
#   - F9: a killed or failed (cd && pwd) makes kc_repos fail.
# SHOW=1 prints each command's output. Synthetic data only, under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC TMPDIR="$WORK/tmp" GIT_CEILING_DIRECTORIES="$WORK"; mkdir -p "$TMPDIR"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX DIFF_CMD RISK_PATHS VENDORED_PATHS SCAN_RULE_PACKS AV_ROOT AV_MAIN AV_MODE AV_ALL \
  AV_CHANGED AV_TARGETS AV_STATE AV_KIT_MODE KIT_DIR CORE_HOME AV_ATTENTION_HOOKS CI FORCE_COLOR NO_COLOR LC_CTYPE LANG \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL HAWTHORNE_RUN WORKSPACE_REPOS CUT_IN CUT_HOW BASHOPTS BASH_ENV
cd "$WORK" || exit 2
bail() { echo "test-gate-review-r1-0-9-0: $*" >&2; exit 2; }

locales=$(locale -a 2>/dev/null || true)
UTF=$(grep -iE -m1 '^en_US\.utf-?8$' <<<"$locales" || grep -iE -m1 '^C\.utf-?8$' <<<"$locales" || true)
export LC_ALL=C
LOC=C
[[ -n "$UTF" ]] || echo "# no UTF-8 locale here: the UTF-8 cases are NOT RUN"
ODD=$'d\xe9\x01\x01'  # a UTF-8 locale's read drops one of these bytes (B-145)
RAW=1
if ! (mkdir "$WORK/$ODD") 2>/dev/null; then echo "# this file system refuses a name that isn't UTF-8: those cases are NOT RUN"; RAW=""; fi
ESC=$'\x1b'
RED="$ESC\\[31m"  # the bytes in the odd names; agent-verify's own colours are other sequences
for t in node make; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; done
chmod +x "$WORK"/bin/*

# ---- Kits, trees and a copy of the core with a fault to inject ------------------------------------------------------------
A=""
kit() {  # kit <web|workspace> <name> [<adapter line>...]: A, the adapter of a copy of that mock's kit, with a stamp
  local d="$WORK/kits/$1-$2/kit" m=$1; shift 2
  A="$d/adapter.conf"
  [[ -d "$d" ]] || { mkdir -p "$d" && cp -R "$CORE/tests/mocks/$m/kit/." "$d/"; } || bail "can't copy the $m kit"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP|VERIFY_STAMP_TRUSTED|FINGERPRINT_EXCLUDE)=' \
    "$CORE/tests/mocks/$m/kit/adapter.conf" > "$A" || bail "can't write the $m adapter"
  printf '%s\n' VERIFY_STAMP=.agent/verify-stamp "$@" >> "$A"
}
CUT="$WORK/core-cut"  # CUT_IN=<function> cuts the list that function asks for; unset, it is the core as it is
{ mkdir -p "$CUT" && cp -R "$CORE/lib" "$CORE/hooks" "$CORE/bin" "$CUT/"; } || bail "can't copy the core"
[[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$CUT/"
cat >> "$CUT/lib/common.sh" <<'EOF'

eval "kc_repos_real() $(declare -f kc_repos | tail -n +2)"
kc_repos() {
  if [[ -n "${CUT_IN:-}" && "${FUNCNAME[1]:-}" == "$CUT_IN" ]]; then
    [[ "${CUT_HOW:-killed}" != failed ]] || return 1
    echo "$1/src/a"; kill -KILL "$BASHPID"
  fi
  kc_repos_real "$@"
}
EOF
TOP=""
repo() {  # repo <dir>: a repo on main with one commit
  new_git "$1"
}
ws() {  # ws <name> [<repo directory name>...]: TOP, a workspace with those repos under src/
  local r; TOP="$WORK/trees/$1"; shift
  mkdir -p "$TOP/.wskit" "$TOP/src"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf" || bail "$TOP"
  for r in "$@"; do repo "$TOP/src/$r"; done
}
web() { TOP="$WORK/trees/$1"; repo "$TOP"; mkdir -p "$TOP/.kit"; printf 'BASE_BRANCH=main\n' > "$TOP/.kit/mock.conf" || bail "$TOP"; }

# ---- Running the code under test ------------------------------------------------------------------------------------------
cat > "$WORK/call.sh" <<'EOF'
set -uo pipefail
. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
eval "$INJ" || exit 97
eval "$2"
EOF
C=$CORE INJ=""
lib() {  # lib <code>: with the libraries loaded as a hook loads them; stdout in $out, exit in $rc
  env LC_ALL="$LOC" KIT_ADAPTER="$A" INJ="$INJ" TOP="$TOP" bash "$WORK/call.sh" "$C" "$1" >"$WORK/o" 2>"$WORK/e" </dev/null; rc=$?
  out=$(<"$WORK/o")
  if (( SHOW )); then printf '\n$ %s (%s): exit %s\n%s\n%s\n' "$1" "$LOC" "$rc" "$out" "$(<"$WORK/e")"; fi
  (( rc != 97 && rc != 99 )) || bail "call.sh couldn't run $1 (exit $rc)"
}
gate() {  # gate [<env assignment>...]: the Stop hook at $TOP; stderr in $out, exit in $rc
  local p; p=$(jq -n --arg cwd "$TOP" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}') || bail "jq"
  out=$(cd "$TOP" && env LC_ALL="$LOC" KIT_ADAPTER="$A" "$@" "$C/hooks/kit-require-verify.sh" 2>&1 >/dev/null <<<"$p"); rc=$?
  if (( SHOW )); then printf '\n$ Stop in %s %s: exit %s\n%s\n' "$TOP" "$*" "$rc" "$out"; fi
}
av() {  # av <mode> [<env assignment>...]: agent-verify at $TOP; both streams in $out, the exit in $rc
  local m=$1; shift
  rm -rf "$TOP/.agent"
  out=$(cd "$TOP" && env LC_ALL="$LOC" KIT_ADAPTER="$A" "$@" "$C/bin/agent-verify" "$m" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ agent-verify %s %s in %s: exit %s\n%s\n' "$m" "$*" "$TOP" "$rc" "$out"; fi
}
stamped() { if [[ -e "$TOP/.agent/verify-stamp" ]]; then echo stamp; else echo none; fi; }

# ---- F1: a failed list is never an empty one -------------------------------------------------------------------------------
kit workspace gate
ws f1 a b; echo change > "$TOP/src/b/new.ts"
lib 'kit_changed_source "$TOP"'; code "F1 control: listed" 0; eq "F1 control: the bytes" "$out" "src/b/new.ts"
gate; code "F1 control: the gate blocks" 2; has "F1 control: names the file" 'src/b/new\.ts'
gate SHELLOPTS=noglob; code "F1: the gate under noglob" 2; has "F1: noglob says why" "couldn't list the changed source"
C=$CUT
gate; code "F1 control: the copy with no fault" 2; has "F1 control: the copy names the file" 'src/b/new\.ts'
gate CUT_IN=kit_changed_source; code "F1: the gate with its list killed" 2; has "F1: killed says why" "couldn't list the changed source"
gate CUT_IN=kit_changed_source CUT_HOW=failed; code "F1: the gate with its list failed" 2
C=$CORE
INJ='kc_repos() { echo "$1/src/a"; kill -KILL "$BASHPID"; }'
lib 'kit_changed_source "$TOP"'; code "F1: killed list, status" 1; eq "F1: killed list prints nothing" "$out" ""
INJ='kc_repos() { return 1; }'
lib 'kit_changed_source "$TOP"'; code "F1: failed list, status" 1
echo change > "$TOP/src/a/new.ts"
INJ='eval "real() $(declare -f kc_repo_changed | tail -n +2)"; kc_repo_changed() { [[ "$1" != */b ]] || return 1; real "$@"; }'
lib 'kit_changed_source "$TOP"'; code "F1: a later repo fails, status" 1; eq "F1: a later repo fails, nothing printed" "$out" ""
INJ=""
lib 'kit_changed_source "$TOP"'; code "F1 control: two repos" 0
eq "F1 control: order and bytes" "$out" $'src/a/new.ts\nsrc/b/new.ts'
ws f1-empty
lib 'kit_changed_source "$TOP"'; code "F1: an empty workspace lists" 0; eq "F1: an empty workspace, nothing" "$out" ""
gate; code "F1: an empty workspace passes the gate" 0
kit web gate
web f1-web; echo change > "$TOP/new.ts"
gate; code "F1 web control: the gate blocks" 2
gate SHELLOPTS=noglob; code "F1 web: noglob still blocks" 2; has "F1 web: names the file" 'new\.ts'

# ---- F3: agent-verify's repo loop and the root plan ------------------------------------------------------------------------
kit workspace stacks 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh'
ws f3 a b; echo change > "$TOP/src/b/new.ts"
C=$CUT
av fast; code "F3 control: fast passes" 0; eq "F3 control: stamped" "$(stamped)" stamp
for in in av_ws_each av_ws_root_plan; do
  for how in killed failed; do
    av fast CUT_IN=$in CUT_HOW=$how; code "F3: $in's list $how" 1
    has "F3: $in $how says why" 'FAIL.*changed files'; eq "F3: $in $how, no stamp" "$(stamped)" none
  done
done
av diff CUT_IN=av_ws_each; code "F3: diff with a killed list" 1; has "F3: diff says why" 'FAIL.*changed files'
ws f3-empty
av fast; code "F3: an empty workspace" 1; has "F3: an empty workspace fails as before" 'FAIL.*record untested items'
hasnt "F3: an empty workspace's list isn't the failure" 'changed files'
C=$CORE

# ---- F2, F8: a repo's name in the diff's summary and report ----------------------------------------------------------------
kit workspace diff
n=0
for name in 'x;touch PWNED #|e;#' 'a|;d;#' "c${ESC}[31md" 'two  words&\1'; do
  n=$((n + 1)); ws "f2-$n" plain "$name"
  for r in plain "$name"; do mkdir -p "$TOP/src/$r/migrations"; echo x > "$TOP/src/$r/migrations/m.ts"; done
  shown=${name//$ESC/\\x1b}
  av diff; code "F2 $n: diff runs" 0; hasnt "F8 $n: no escape byte of the name on screen" "$RED"
  screen=$out
  eq "F2 $n: nothing was run" "$(find "$TOP" -name 'PWNED*')" ""
  eq "F2 $n: the repo's risk line" "$(grep -cFx -- "src/$shown: - database migrations: migrations/m.ts" <<<"$screen")" 1
  eq "F2 $n: its neighbour's" "$(grep -cFx -- "src/plain: - database migrations: migrations/m.ts" <<<"$screen")" 1
  eq "F8 $n: the heading" "$(grep -cFx -- "## src/$shown (main)" "$TOP/.agent/change-report.md")" 1
  eq "F8 $n: no escape byte in the report" "$(grep -c "$ESC" "$TOP/.agent/change-report.md")" 0
done

# ---- F4: kit_list_repos' names ---------------------------------------------------------------------------------------------
kit workspace list
printf '\nkit_list_repos() { printf "%%s" "${LC_ALL:-}" > "$WORK_SEEN"; printf "%%s\\n" src/*; }\n' >> "${A%/*}/adapter.sh"
export WORK_SEEN="$WORK/seen"
if [[ -n "$RAW" && -n "$UTF" ]]; then
  ws f4 a "${ODD}x"; echo change > "$TOP/src/${ODD}x/new.ts"
  for LOC in C "$UTF"; do
    lib 'kc_repos "$TOP"'; code "F4 $LOC: listed" 0
    eq "F4 $LOC: both repos, exact" "$out" "$TOP/src/a"$'\n'"$TOP/src/${ODD}x"
    eq "F4 $LOC: the kit's function keeps the locale" "$(<"$WORK_SEEN")" "$LOC"
    lib 'kc_repos "$TOP" >/dev/null; echo "$LC_ALL"'; eq "F4 $LOC: the caller's locale" "$out" "$LOC"
    lib 'x=$(kit_fingerprint "$TOP"); echo edit >> "$TOP"/src/d*/new.ts; [[ "$x" != "$(kit_fingerprint "$TOP")" ]]'
    code "F4 $LOC: an edit moves the fingerprint" 0
    gate; code "F4 $LOC: the gate blocks" 2; has "F4 $LOC: names the change" 'new\.ts'
  done
  LOC=C
fi

# ---- F6: the workspace's changed source ------------------------------------------------------------------------------------
kit workspace loop
if [[ -n "$RAW" && -n "$UTF" ]]; then
  ws f6-file a; echo x > "$TOP/src/a/$ODD.ts"
  ws f6-repo a "${ODD}x"; echo x > "$TOP/src/${ODD}x/new.ts"
  for LOC in C "$UTF"; do
    TOP="$WORK/trees/f6-file"
    lib 'kit_changed_source "$TOP"'; code "F6 $LOC: file listed" 0; eq "F6 $LOC: the file's bytes" "$out" "src/a/$ODD.ts"
    lib 'kit_changed_source "$TOP" >/dev/null; echo "$LC_ALL"'; eq "F6 $LOC: the caller's locale" "$out" "$LOC"
    TOP="$WORK/trees/f6-repo"
    lib 'kit_changed_source "$TOP"'; code "F6 $LOC: repo listed" 0; eq "F6 $LOC: the repo's bytes" "$out" "src/${ODD}x/new.ts"
    gate; code "F6 $LOC: the gate blocks" 2; has "F6 $LOC: on the change, not a failed list" 'new\.ts'
  done
  LOC=C
fi

# ---- F7: the untested record -----------------------------------------------------------------------------------------------
if [[ -n "$RAW" && -n "$UTF" ]]; then
  kit workspace record; ws f7-ws a; echo x > "$TOP/src/a/$ODD.ts"
  wsA=$A wsTOP=$TOP
  kit web record; web f7-web; echo x > "$TOP/$ODD.ts"
  webA=$A webTOP=$TOP
  for LOC in C "$UTF"; do
    for m in ws web; do
      if [[ $m == ws ]]; then A=$wsA TOP=$wsTOP want="file src/a/$ODD.ts"; else A=$webA TOP=$webTOP want="file $ODD.ts"; fi
      av fast; code "F7 $m $LOC: fast" 0
      eq "F7 $m $LOC: the name is recorded as it is" "$(grep -cFx -- "$want" "$TOP/.agent/verify/untested.txt")" 1
    done
  done
  LOC=C
fi

# ---- F5: a deleted test's name under xpg_echo ------------------------------------------------------------------------------
gone="x${ESC}[31m"
kit workspace deleted; ws f5-ws a
mkdir -p "$TOP/src/a/pkg/checks"; echo x > "$TOP/src/a/pkg/checks/$gone.t"
{ git -C "$TOP/src/a" add -A && git -C "$TOP/src/a" commit -qm t && rm "$TOP/src/a/pkg/checks/$gone.t"; } || bail "f5-ws"
wsA=$A wsTOP=$TOP
kit web deleted; web f5-web
echo x > "$TOP/$gone.mockspec"
{ git -C "$TOP" add -A && git -C "$TOP" commit -qm t && rm "$TOP/$gone.mockspec"; } || bail "f5-web"
webA=$A webTOP=$TOP
for m in ws web; do
  if [[ $m == ws ]]; then A=$wsA TOP=$wsTOP want='pkg/checks/x\x1b[31m.t'; else A=$webA TOP=$webTOP want='x\x1b[31m.mockspec'; fi
  for e in PLAIN=1 BASHOPTS=xpg_echo; do
    av diff "$e"; code "F5 $m $e: diff" 0
    hasnt "F5 $m $e: no escape byte of the name on screen" "$RED"
    has "F5 $m $e: the deleted test is listed" 'test files deleted:'
    eq "F5 $m $e: no escape byte in the report" "$(grep -c "$ESC" "$TOP/.agent/change-report.md")" 0
    eq "F5 $m $e: the report's line" "$(grep -A1 -E '^#+ Test files deleted' "$TOP/.agent/change-report.md" | tail -n 1)" "- \`$want\`"
  done
done

# ---- F9: the (cd && pwd) subshell ------------------------------------------------------------------------------------------
kit workspace pwd; globsA=$A
kit workspace pwd-list; printf '\nkit_list_repos() { printf "%%s\\n" src/*; }\n' >> "${A%/*}/adapter.sh"; listA=$A
ws f9 a b; mkdir -p "$TOP/src/z-plain"
for how in globs list; do
  if [[ $how == globs ]]; then A=$globsA; else A=$listA; fi
  INJ=""
  lib 'kc_repos "$TOP"'; code "F9 $how control: a plain directory last" 0
  eq "F9 $how control: the repos" "$out" "$TOP/src/a"$'\n'"$TOP/src/b"
  for fault in 'kill -KILL "$BASHPID"' 'return 1'; do
    INJ="pwd() { [[ \"\$PWD\" != */src/a ]] || $fault; builtin pwd; }"
    lib 'kc_repos "$TOP"'; code "F9 $how: $fault, status" 1
    lib 'kit_fingerprint "$TOP"'; code "F9 $how: $fault, no fingerprint" 1; eq "F9 $how: $fault, nothing printed" "$out" ""
  done
done
INJ=""

finish
