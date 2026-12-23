#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and step commands: nothing may expand here
# Review r3 of core-0-9-0-gate, H1: a repo the WORKSPACE_REPOS glob matches, whose path holds a newline, fails the repo
# list, so it is never read as another repo and left unchecked. The other repos stay listed, and a directory that isn't a
# repo changes nothing, whatever its name. Runs on scratch copies of the workspace mock.
# SHOW=1 prints each command's output. Synthetic data only, under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC LC_ALL=C TMPDIR="$WORK/tmp" GIT_CEILING_DIRECTORIES="$WORK"; mkdir -p "$TMPDIR"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX DIFF_CMD RISK_PATHS VENDORED_PATHS SCAN_RULE_PACKS AV_ROOT AV_MAIN AV_MODE AV_ALL \
  AV_CHANGED AV_TARGETS AV_STATE AV_KIT_MODE KIT_DIR CORE_HOME AV_ATTENTION_HOOKS CI FORCE_COLOR NO_COLOR LC_CTYPE LANG \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL HAWTHORNE_RUN CLAUDE_PROJECT_DIR WORKSPACE_REPOS BASH_ENV
cd "$WORK" || exit 2
bail() { echo "test-gate-review-r3-0-9-0: $*" >&2; exit 2; }
for t in node make; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; done
chmod +x "$WORK"/bin/*

A="$WORK/kit/adapter.conf"
{ mkdir -p "$WORK/kit" && cp -R "$CORE/tests/mocks/workspace/kit/." "$WORK/kit/"; } || bail "can't copy the mock kit"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP|VERIFY_STAMP_TRUSTED|FINGERPRINT_EXCLUDE)=' \
  "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$A" || bail "can't write the adapter"
printf '%s\n' VERIFY_STAMP=.agent/verify-stamp 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' >> "$A"

# A repo's one step fails once it holds broken.ts.
STEP='if [ -e broken.ts ]; then printf "# tests 1\n# pass 0\n# fail 1\n"; exit 1; fi; printf "# tests 1\n# pass 1\n# fail 0\n"'
TOP=""
ws() {  # ws <name> [<repo directory name>...]: TOP, a workspace with those repos under src/
  local r d; TOP="$WORK/trees/$1"; shift
  mkdir -p "$TOP/.wskit" "$TOP/src"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf" || bail "$TOP"
  for r in "$@"; do
    d="$TOP/src/$r"; new_git "$d"
    { mkdir "$d/.demo" && : > "$d/.demo/detect" && printf 'step\ttest\tunit tests\t.\t%s\n' "$STEP" > "$d/.demo/plan-fast" &&
      git -C "$d" add -A && git -C "$d" commit -qm plan; } || bail "can't commit the plan in $d"
  done
}
lib() {  # lib <code>: with the libraries loaded as a hook loads them; stdout in $out, exit in $rc
  out=$(env KIT_ADAPTER="$A" TOP="$TOP" bash -c 'set -uo pipefail
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
    eval "$2"' _ "$CORE" "$1" 2>"$WORK/e" </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ %s: exit %s\n%s\n%s\n' "$1" "$rc" "$out" "$(<"$WORK/e")"; fi
  (( rc != 99 )) || bail "can't load the libraries"
}
av() {  # av <mode> [<flag>...]: agent-verify at $TOP, with no earlier stamp; both streams in $out, the exit in $rc
  rm -rf "$TOP/.agent"
  out=$(cd "$TOP" && env KIT_ADAPTER="$A" "$CORE/bin/agent-verify" "$@" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ agent-verify %s in %s: exit %s\n%s\n' "$*" "$TOP" "$rc" "$out"; fi
}
stamped() { if [[ -e "$TOP/.agent/verify-stamp" ]]; then echo stamp; else echo none; fi; }
gate() {  # gate: the Stop hook at $TOP; stderr in $out, exit in $rc
  local p; p=$(jq -n --arg cwd "$TOP" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}') || bail "jq"
  out=$(cd "$TOP" && env KIT_ADAPTER="$A" "$CORE/hooks/kit-require-verify.sh" 2>&1 >/dev/null <<<"$p"); rc=$?
}
PASSED='VERIFY fast: PASS'

usual() {  # usual <label> <clean repo>...: a change in src/app blocks until it is verified
  local t=$1 r want=""; shift
  for r in "$@"; do want+="${want:+$'\n'}$TOP/src/$r"; done
  lib 'kc_repos "$TOP"'; code "$t: listed" 0; eq "$t: the repos" "$out" "$want"
  echo change > "$TOP/src/app/new.ts"
  lib 'kit_fingerprint "$TOP"'; code "$t: fingerprint" 0
  lib 'kit_changed_source "$TOP"'; code "$t: changed source" 0; eq "$t: the file" "$out" "src/app/new.ts"
  gate; code "$t: the unverified change blocks" 2
  for r in "fast" "fast --all"; do
    # shellcheck disable=SC2086
    av $r; code "$t: $r passes" 0; has "$t: $r says so" "$PASSED"; eq "$t: $r stamps" "$(stamped)" stamp
    gate; code "$t: the gate accepts $r" 0
  done
}

refused() {  # refused <label> <newline repo> <clean repo>...: that repo fails its tests, and nothing may pass
  local t=$1 bad=$2 r want=""; shift 2
  for r in "$@"; do want+="${want:+$'\n'}$TOP/src/$r"; done
  echo change > "$TOP/src/$bad/broken.ts" || bail "can't write broken.ts"
  lib 'kc_repos "$TOP"'; code "$t: the list fails" 1; eq "$t: the others are listed" "$out" "$want"
  lib 'kit_fingerprint "$TOP"'; code "$t: fingerprint refuses" 1; eq "$t: no fingerprint" "$out" ""
  lib 'kit_changed_source "$TOP"'; code "$t: changed source refuses" 1; eq "$t: no list" "$out" ""
  gate; code "$t: the gate blocks" 2
  for r in "fast" "fast --all"; do
    # shellcheck disable=SC2086
    av $r
    if (( rc != 0 )); then ok; else bad "$t: $r must fail"; fi
    hasnt "$t: $r doesn't pass" "$PASSED"
    eq "$t: $r writes no stamp" "$(stamped)" none
    gate; code "$t: the gate still blocks after $r" 2
  done
}

ws control app zed
usual "without a newline repo" app zed

END=$'app\n' MID=$'app\nold'
if ! (mkdir "$WORK/$END" "$WORK/$MID") 2>/dev/null; then
  echo "# this file system refuses a newline in a name: the newline cases are NOT RUN"
  finish; exit
fi

ws end app "$END";          refused "newline at the end" "$END" app
ws end-more app "$END" zed; refused "newline at the end, a repo sorting after it" "$END" app zed
ws mid app "$MID" zed;      refused "newline in the middle" "$MID" app zed

ws plain app zed
mkdir "$TOP/src/$END" "$TOP/src/$MID" || bail "can't make the plain directories"
usual "plain directories with a newline" app zed

finish
