#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the package-manager stub's own lines, which must not expand here
# Review round 2 repro (T19 fix 2fe4d4c, lib/verify/e2e.sh:90-93; source: codex, confirmed): the fix sets the
# framework's EVIDENCE whenever the chosen framework declares SCRIPT, not when its fallback script is what ran.
# lib/stacks/js.sh js_e2e_plan runs the project's own `test:e2e` first and the framework's SCRIPT only when no test:e2e
# exists. So a repo with its own test:e2e (printing "5 passed", the generic evidence) and a kit whose chosen framework
# is script-only with EVIDENCE=^smoke: [1-9] now FAILS "printed no test results"; f362f94 passed it (generic evidence,
# as for a CMD framework's repo with its own test:e2e). Control: the fallback itself (no test:e2e) still uses the
# framework's evidence (first round's finding 9), so `5 passed` fails there.
# Synthetic data only; everything under the test's own WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE E2E_FILTER EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX SKIP AGENT_VERIFY_SKIP REQUIRE_TESTS KIT_DIR CORE_HOME VERIFY_STACKS VERIFY_GRAPHS FORMATTERS \
  SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES
WORK=$(cd "$WORK" && pwd -P); HOME=$(cd "$HOME" && pwd -P)
export HOME GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
AV="$CORE/bin/agent-verify"
mkkit() {
  local d=$1 l; shift
  mkdir -p "$d/kit/e2e"; cp -R "$CORE/tests/mocks/web/kit" "$d/"; rm -f "$d/kit/e2e/"*.conf
  grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' \
    "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/kit/adapter.conf"
  printf '%s\n' 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' >> "$d/kit/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
  printf '%s\n' 'LABEL=Smoke' 'SCRIPT=e2e:smoke' 'EVIDENCE=^smoke: [1-9]' 'SURFACES=web-ui' \
    'TESTS=one smoke journey a test' > "$d/kit/e2e/smoke.conf"
}
mkrepo() {
  mkdir -p "$1/.kit"; git -C "$1" init -q -b main; printf 'BASE_BRANCH=main\n' > "$1/.kit/mock.conf"
  git -C "$1" add .kit/mock.conf; git -C "$1" commit -qm init; git -C "$1" checkout -q -b feature
}
avr() { out=$( (cd "$2" && KIT_ADAPTER="$1/kit/adapter.conf" "$AV" e2e 2>&1 </dev/null) | sed $'s/\033\\[[0-9;]*m//g'); }
printf '%s\n' '#!/usr/bin/env bash' 's=""; case ${1:-} in run) s=${2:-} ;; *) exit 0 ;; esac' \
  'cmd=$(jq -r --arg k "$s" '"'"'.scripts[$k] // empty'"'"' package.json) || exit 2' \
  '[[ -n "$cmd" ]] || exit 1' 'exec bash -c "$cmd"' > "$WORK/bin/npm"
chmod +x "$WORK/bin/npm"

K="$WORK/k"; mkkit "$K" 'E2E_FRAMEWORK=smoke' 'VERIFY_STACKS=js'
R="$WORK/r1"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"e2e:smoke":"echo \"smoke: 3\""}}' > "$R/package.json"
avr "$K" "$R"
has "control: the fallback (no test:e2e) passes on the framework's evidence" 'VERIFY e2e: PASS'
R="$WORK/r2"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"test:e2e":"echo \"5 passed\"","e2e:smoke":"echo \"smoke: 3\""}}' > "$R/package.json"
avr "$K" "$R"
has "fixture: the project's own test:e2e is what ran (not the fallback)" 'e2e \(root\)'
hasnt "fixture: the fallback didn't run" 'e2e \(root\): e2e:smoke'
has "the project's own test:e2e printing '5 passed' passes, as on f362f94" 'VERIFY e2e: PASS'
R="$WORK/r3"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"e2e:smoke":"echo \"5 passed\""}}' > "$R/package.json"
avr "$K" "$R"
has "the fallback's output is checked against the framework's evidence: '5 passed' fails" 'FAIL|no test results'
hasnt "the fallback with generic-only output doesn't pass" 'VERIFY e2e: PASS'
finish
