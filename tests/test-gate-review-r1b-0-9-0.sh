#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and injected code: nothing may expand here
# Review r1b of core-0-9-0-gate: a `while read` loop fed by a here-string that bash can't create (full disk, no file
# descriptor) runs zero times with status 1, so its list reads as empty. Each loop over a list of repos or of changed
# files must fail instead. The fault is real: the file size is capped and XFSZ ignored, and bash needs a temp file only
# for a here-string over the pipe buffer (64 KB), so only the loop holding the long list fails. Each case runs beside
# the same list with no fault.
#   - kc_repos, both loops; kit_changed_source, both loops; the real Stop hook.
#   - agent-verify fast (av_ws_each, av_ws_root_plan, untested_account) and diff (diff_collect). There the cap is set by
#     a DEBUG hook on the command before the loop and lifted by the next, so agent-verify's own files are written.
# Not covered, having no loop: kit_changed_source in repo mode and in a workspace worktree.
# SHOW=1 prints each command's output. Synthetic data only, under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC LC_ALL=C TMPDIR="$WORK/tmp" GIT_CEILING_DIRECTORIES="$WORK"; mkdir -p "$TMPDIR"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX DIFF_CMD RISK_PATHS VENDORED_PATHS SCAN_RULE_PACKS AV_ROOT AV_MAIN AV_MODE AV_ALL \
  AV_CHANGED AV_TARGETS AV_STATE AV_KIT_MODE KIT_DIR CORE_HOME AV_ATTENTION_HOOKS CI FORCE_COLOR NO_COLOR LC_CTYPE LANG \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL HAWTHORNE_RUN WORKSPACE_REPOS PAD_IN BASH_ENV
cd "$WORK" || exit 2
bail() { echo "test-gate-review-r1b-0-9-0: $*" >&2; exit 2; }
for t in node make; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; done
chmod +x "$WORK"/bin/*

# ---- Kits and trees -------------------------------------------------------------------------------------------------------
A=""
kit() {  # kit <web|workspace> <name> [<adapter line>...]: A, the adapter of a copy of that mock's kit, with a stamp
  local d="$WORK/kits/$1-$2/kit" m=$1; shift 2
  A="$d/adapter.conf"
  { mkdir -p "$d" && cp -R "$CORE/tests/mocks/$m/kit/." "$d/"; } || bail "can't copy the $m kit"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP|VERIFY_STAMP_TRUSTED|FINGERPRINT_EXCLUDE)=' \
    "$CORE/tests/mocks/$m/kit/adapter.conf" > "$A" || bail "can't write the $m adapter"
  printf '%s\n' VERIFY_STAMP=.agent/verify-stamp "$@" >> "$A"
}
TOP=""
ws() {  # ws <name> [<repo directory name>...]: TOP, a workspace with those repos under src/
  local r; TOP="$WORK/trees/$1"; shift
  mkdir -p "$TOP/.wskit" "$TOP/src"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf" || bail "$TOP"
  for r in "$@"; do new_git "$TOP/src/$r"; done
}
web() { TOP="$WORK/trees/$1"; new_git "$TOP"; mkdir -p "$TOP/.kit"; printf 'BASE_BRANCH=main\n' > "$TOP/.kit/mock.conf" || bail "$TOP"; }
many() {  # many <dir>: 500 new files whose names alone pass 64 KB
  local i pad; pad=$(printf 'n%.0s' {1..150})
  for i in {1000..1499}; do echo x > "$1/$pad-$i.ts" || bail "can't write under $1"; done
}

# ---- Running the code under test ------------------------------------------------------------------------------------------
cat > "$WORK/call.sh" <<'EOF'
set -uo pipefail
. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
eval "$INJ" || exit 97
if [[ "$CAP" == 1 ]]; then trap '' XFSZ; ulimit -Sf 1 || exit 98; fi
eval "$2"
EOF
INJ="" CAP=0
lib() {  # lib <code>: with the libraries loaded as a hook loads them; stdout in $out, stderr in $err, exit in $rc
  env KIT_ADAPTER="$A" INJ="$INJ" CAP="$CAP" TOP="$TOP" bash "$WORK/call.sh" "$CORE" "$1" >"$WORK/o" 2>"$WORK/e" </dev/null; rc=$?
  out=$(<"$WORK/o"); err=$(<"$WORK/e")
  if (( SHOW )); then printf '\n$ %s (cap %s): exit %s, %s bytes\n%s\n' "$1" "$CAP" "$rc" "${#out}" "${err:0:600}"; fi
  (( rc < 97 || rc > 99 )) || bail "call.sh couldn't run $1 (exit $rc)"
}
faulted() { if [[ "$2" == *"cannot create temp file"* ]]; then ok; else bad "$1: the fault never happened"; fi; }
gate() {  # gate <cap 0|1>: the Stop hook at $TOP; stderr in $out, exit in $rc
  local p; p=$(jq -n --arg cwd "$TOP" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}') || bail "jq"
  out=$(cd "$TOP" && { [[ $1 == 0 ]] || { trap '' XFSZ; ulimit -Sf 1; }; } \
    && KIT_ADAPTER="$A" "$CORE/hooks/kit-require-verify.sh" 2>&1 >/dev/null <<<"$p"); rc=$?
  if (( SHOW )); then printf '\n$ Stop in %s (cap %s): exit %s\n%s\n' "$TOP" "$1" "$rc" "${out:0:600}"; fi
}

# ---- kc_repos -------------------------------------------------------------------------------------------------------------
kit workspace list
printf '\nkit_list_repos() { local i; printf "%%s\\n" src/a; for i in {1..4000}; do printf "nowhere/%%030d\\n" "$i"; done; printf "%%s\\n" src/b; }\n' \
  >> "${A%/*}/adapter.sh"
ws list a b
CAP=0; lib 'kc_repos "$TOP"'; code "kc_repos, kit list, no fault" 0; eq "kc_repos, kit list: both" "$out" "$TOP/src/a"$'\n'"$TOP/src/b"
CAP=1; lib 'kc_repos "$TOP"'; code "kc_repos, kit list, loop can't start" 1; eq "kc_repos, kit list: nothing" "$out" ""
faulted "kc_repos, kit list" "$err"
kit workspace globs
ws globs a b
INJ='eval "real_ka_val() $(declare -f ka_val | tail -n +2)"
ka_val() { [[ "$2" == WORKSPACE_REPOS ]] || { real_ka_val "$@"; return; }; local i v="src/*"; for i in {1..4000}; do v+=$'\''\n'\''"nowhere/a-long-enough-pattern-$i"; done; printf -v "$1" %s "$v"; }'
CAP=0; lib 'kc_repos "$TOP"'; code "kc_repos, globs, no fault" 0; eq "kc_repos, globs: both" "$out" "$TOP/src/a"$'\n'"$TOP/src/b"
CAP=1; lib 'kc_repos "$TOP"'; code "kc_repos, globs, loop can't start" 1; eq "kc_repos, globs: nothing" "$out" ""
faulted "kc_repos, globs" "$err"
INJ=""

# ---- kit_changed_source and the Stop hook ---------------------------------------------------------------------------------
kit workspace gate
ws inner a; many "$TOP/src/a"
CAP=0; lib 'kit_changed_source "$TOP"'; code "changed source, no fault" 0
eq "changed source: every file" "$(grep -c '^src/a/n' <<<"$out")" 500
CAP=1; lib 'kit_changed_source "$TOP"'; code "changed source, inner loop can't start" 1; eq "inner: nothing" "$out" ""
faulted "inner loop" "$err"
gate 0; code "the gate, no fault, blocks" 2; has "the gate names a file" 'src/a/n'
gate 1; code "the gate blocks when the inner loop can't start" 2; has "the gate says why" "couldn't list the changed source"
faulted "the gate" "$out"

ws outer a; echo x > "$TOP/src/a/new.ts"
# blank lines lengthen the list without adding a repo
INJ='kc_repos() { local i; for i in {1..70000}; do echo; done; echo "$1/src/a"; }'
CAP=0; lib 'kit_changed_source "$TOP"'; code "changed source, long repo list, no fault" 0; eq "outer: the file" "$out" "src/a/new.ts"
CAP=1; lib 'kit_changed_source "$TOP"'; code "changed source, outer loop can't start" 1; eq "outer: nothing" "$out" ""
faulted "outer loop" "$err"
INJ="" CAP=0

kit web gate
web gate-web; many "$TOP"
gate 0; code "web: the gate, no fault, blocks" 2
gate 1; code "web (no loop to fail): the gate still blocks" 2

# ---- agent-verify ---------------------------------------------------------------------------------------------------------
# The hook caps the file size before the command matching FAULT_ARM in function FAULT_FN, and lifts the cap at the loop's
# first read, or at whatever runs next when the loop never starts.
cat > "$WORK/fault.sh" <<'EOF'
if [[ -n "${FAULT_FN:-}" ]]; then
  trap '' XFSZ
  set -T
  FAULT_WAS=$(ulimit -Sf)
  trap 'if [[ "${FUNCNAME[0]-}" == "$FAULT_FN" && "$BASH_COMMAND" == $FAULT_ARM ]]; then ulimit -Sf 1
        elif [[ "$BASH_COMMAND" == @(*"read -r "*|fail_now\ *|kit_scope\ *|ka_val\ stacks\ *|"(( any ))"*|extra_fast*) ]]; then ulimit -Sf "$FAULT_WAS"; fi' DEBUG
fi
EOF
PAD="$WORK/core-pad"  # PAD_IN=<function> puts blank lines ahead of the repo list that function asks for
{ mkdir -p "$PAD" && cp -R "$CORE/lib" "$CORE/hooks" "$CORE/bin" "$PAD/"; } || bail "can't copy the core"
[[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$PAD/"
cat >> "$PAD/lib/common.sh" <<'EOF'

eval "kc_repos_real() $(declare -f kc_repos | tail -n +2)"
kc_repos() {
  local i
  if [[ -n "${PAD_IN:-}" && "${FUNCNAME[1]:-}" == "$PAD_IN" ]]; then for i in {1..70000}; do echo; done; fi
  kc_repos_real "$@"
}
EOF
C=$CORE
av() {  # av <mode> [<env assignment>...]: agent-verify at $TOP; both streams in $out, the exit in $rc
  local m=$1; shift
  rm -rf "$TOP/.agent"
  out=$(cd "$TOP" && env KIT_ADAPTER="$A" "$@" "$C/bin/agent-verify" "$m" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ agent-verify %s %s in %s: exit %s\n%s\n' "$m" "$*" "$TOP" "$rc" "${out:0:2000}"; fi
}
stamped() { if [[ -e "$TOP/.agent/verify-stamp" ]]; then echo stamp; else echo none; fi; }
both() {  # both <label> <mode> <function> <arm pattern> [<env>...]: the same run without the fault, then with it
  local l=$1 m=$2 fn=$3 arm=$4; shift 4
  av "$m" "$@"; code "$l, no fault" 0
  [[ $m == diff ]] || eq "$l, no fault: stamped" "$(stamped)" stamp
  av "$m" "$@" BASH_ENV="$WORK/fault.sh" FAULT_FN="$fn" FAULT_ARM="$arm"
  code "$l, loop can't start" 1; has "$l says why" 'FAIL.*changed files'; faulted "$l" "$out"
  eq "$l: no stamp" "$(stamped)" none
}

kit workspace stacks 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh'
ws stacks a b; echo change > "$TOP/src/b/new.ts"
C=$PAD
both "av_ws_each" fast av_ws_each 'av_repos=*' PAD_IN=av_ws_each
both "av_ws_root_plan" fast av_ws_root_plan 'av_repos=*' PAD_IN=av_ws_root_plan
C=$CORE

kit web untested; web untested-web; many "$TOP"
both "untested_account, web" fast untested_account 'warn *'
kit workspace untested; ws untested a; many "$TOP/src/a"
both "untested_account, workspace" fast untested_account 'warn *'

kit web diff; web diff-web; many "$TOP"
both "diff_collect, web" diff diff_collect 'files=*printf*'
kit workspace diff; ws diff a; many "$TOP/src/a"
both "diff_collect, workspace" diff diff_collect 'files=*printf*'

finish
