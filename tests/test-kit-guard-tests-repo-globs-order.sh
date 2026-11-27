#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-config-trust T10 (R19): a crashing kit_test_globs refuses every edit under the root even where the edit would
# otherwise pass before the protected-test check: with .agent/allow-test-edits present, and on a vendored path
# (VENDORED_PATHS, which would otherwise ask). With the answer exit 3 both stay as in 0.3.2 (allow-test-edits passes the
# edit, a vendored path asks). Both mocks: the workspace mock as it is, and a scratch copy of the web mock's kit/ with
# the workspace mock's kit_config_file and kit_test_globs appended. MOCK_TEST_GLOBS is a file of tab-separated
# "<root> <exit> <glob>" lines (tests/test-kit-guard-tests-repo-globs.sh has the protocol). Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
GT="$CORE/hooks/kit-guard-tests.sh"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG AGENT_SKIP_VERIFY_GATE VERIFY_STAMP AGENT_IMPLEMENTER \
  PROTECTED_TESTS VENDORED_PATHS
TG="$WORK/test-globs"
cd "$WORK" || exit 2

WEBF="$WORK/kits/webf/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
mkdir -p "${WEBF%/*}" || exit 2
cp -R "$CORE/tests/mocks/web/kit/." "${WEBF%/*}/" || exit 2
fns=$(bash -c 'source "$1" >/dev/null 2>&1; declare -f kit_config_file kit_test_globs' _ "$CORE/tests/mocks/workspace/kit/adapter.sh" 2>&1); rc=$?
out=$fns; code "declare -f takes both functions from the workspace mock" 0
printf '\n%s\n' "$fns" >> "${WEBF%/*}/adapter.sh"

R1="$WORK/web1"
new_git "$R1" main; mkdir -p "$R1/.kit" "$R1/.agent" "$R1/vend" "$R1/src"; printf '# t10 web\n' > "$R1/.kit/mock.conf"
printf 'x\n' > "$R1/vend/lib.sh"; printf 'x\n' > "$R1/src/app.sh"
git -C "$R1" add .kit/mock.conf vend/lib.sh src/app.sh; git -C "$R1" commit -qm t10
W="$WORK/ws"; mkdir -p "$W/.wskit"; printf '# t10 ws\n' > "$W/.wskit/kit.conf"
new_git "$W/src/a" main; mkdir -p "$W/src/a/vend" "$W/src/a/src"; printf 'x\n' > "$W/src/a/vend/lib.sh"; printf 'x\n' > "$W/src/a/src/app.sh"
git -C "$W/src/a" add vend/lib.sh src/app.sh; git -C "$W/src/a" commit -qm t10

tglobs() {  # tglobs [<root> <exit> <glob>]...
  : > "$TG"
  while (( $# >= 3 )); do printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$TG"; shift 3; done
}
export MOCK_TEST_GLOBS="$TG"; tglobs
hrc=0
ed() {  # ed <adapter> <root> <rel>: an Edit of <root>/<rel>, from <root>; exit in $hrc, stderr in $out, stdout in $sout
  local p; p=$(jq -n --arg f "$2/$3" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $cwd, tool_input: {file_path: $f, old_string: "x", new_string: "y"}}')
  ( cd "$2" && printf '%s' "$p" | KIT_ADAPTER="$1" "$GT" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ ed %s\nexit %s\n%s\n%s\n' "$3" "$hrc" "$sout" "$out"; fi
  return 0
}
refused() {
  if [[ "$hrc" == 2 ]]; then ok; else bad "$1: exit 2 (got $hrc)"; fi
  has "$1: names kit_test_globs" 'kit_test_globs'; has "$1: names kit-info health" 'kit-info health'
}

cases() {  # cases <label> <adapter> <root> <allow-file dir>
  local m=$1 a=$2 r=$3
  mkdir -p "$r/.agent"
  # exit 3: 0.3.2 behaviour.
  tglobs "$r" 3 -
  : > "$r/.agent/allow-test-edits"
  ed "$a" "$r" src/app.sh; if [[ "$hrc" == 0 ]]; then ok; else bad "$m exit 3, allow-test-edits: passes (got $hrc)"; fi
  rm -f "$r/.agent/allow-test-edits"
  VENDORED_PATHS='vend/' ed "$a" "$r" vend/lib.sh
  out=$sout; has "$m exit 3, vendored: asks as in 0.3.2" '"permissionDecision": *"ask"'
  # a crash: refused despite the override and the vendored ask.
  tglobs "$r" kill -
  : > "$r/.agent/allow-test-edits"
  ed "$a" "$r" src/app.sh; refused "$m crash, allow-test-edits present"
  ed "$a" "$r" src/brand-new.sh; refused "$m crash, allow-test-edits present, new file"
  rm -f "$r/.agent/allow-test-edits"
  VENDORED_PATHS='vend/' ed "$a" "$r" vend/lib.sh; refused "$m crash, vendored path"
  tglobs "$r" 5 -
  : > "$r/.agent/allow-test-edits"
  ed "$a" "$r" src/app.sh; refused "$m exit 5, allow-test-edits present"
  rm -f "$r/.agent/allow-test-edits"
  tglobs
}
cases web "$WEBF" "$R1"
cases workspace "$WS" "$W/src/a"

finish
