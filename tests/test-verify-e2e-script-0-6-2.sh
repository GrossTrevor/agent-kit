#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the package-manager stub's own lines, which must not expand here
# core-0-6-2 T19 item 4 (D-7): with the js stack module enabled, a script-only e2e framework (SCRIPT, no CMD) and no
# test:e2e, `agent-verify e2e` runs the framework's package script through the js module (agent-verify hands the
# SCRIPT to the module as a private input). test:e2e still comes first; the script comes last. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE E2E_FILTER EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX SKIP AGENT_VERIFY_SKIP REQUIRE_TESTS KIT_DIR CORE_HOME VERIFY_STACKS VERIFY_GRAPHS FORMATTERS \
  SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES
WORK=$(cd "$WORK" && pwd -P)
HOME=$(cd "$HOME" && pwd -P)
export HOME GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
AV="$CORE/bin/agent-verify"
REPOS="$HOME/repos"
mkdir -p "$REPOS" "$WORK/bin" || exit 2

# A kit: the web mock's kit/ without its E2E and stack lines, its e2e dir emptied, plus the given lines.
mkkit() {
  local d=$1 l; shift
  mkdir -p "$d/kit/e2e" || exit 2
  cp -R "$CORE/tests/mocks/web/kit" "$d/" || exit 2
  rm -f "$d/kit/e2e/"*.conf
  grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' \
    "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  printf '%s\n' 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' >> "$d/kit/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
  printf '%s\n' 'LABEL=Smoke' 'SCRIPT=e2e:smoke' 'EVIDENCE=^smoke: [1-9]' 'SURFACES=web-ui' \
    'TESTS=one smoke journey a test' > "$d/kit/e2e/smoke.conf" || exit 2
}
mkrepo() {
  local r=$1
  mkdir -p "$r/.kit" || exit 2
  git -C "$r" init -q -b main || exit 2
  printf 'BASE_BRANCH=main\n' > "$r/.kit/mock.conf"
  git -C "$r" add .kit/mock.conf || exit 2
  git -C "$r" commit -qm init || exit 2
  git -C "$r" checkout -q -b feature || exit 2
}
avr() {
  out=$( (cd "$2" && KIT_ADAPTER="$1/kit/adapter.conf" "$AV" e2e 2>&1 </dev/null) | sed $'s/\033\\[[0-9;]*m//g')
}
ran() { if [[ -f "$1/$2" ]]; then echo yes; else echo no; fi; }

PMLOG="$WORK/pm-calls.log"
printf '%s\n' '#!/usr/bin/env bash' \
  "printf '%s %s\\n' \"\${0##*/}\" \"\$*\" >> $(printf '%q' "$PMLOG")" \
  's=""; case ${1:-} in run | run-script) s=${2:-} ;; install | i | ci | exec | x | dlx | --*) exit 0 ;; *) s=${1:-} ;; esac' \
  '[[ -n "$s" && -f package.json ]] || exit 0' \
  'cmd=$(jq -r --arg k "$s" '"'"'.scripts[$k] // empty'"'"' package.json) || exit 2' \
  '[[ -n "$cmd" ]] || { echo "missing script: $s" >&2; exit 1; }' \
  'exec bash -c "$cmd"' > "$WORK/bin/npm" || exit 2
chmod +x "$WORK/bin/npm" || exit 2
for t in pnpm yarn bun; do cp -p "$WORK/bin/npm" "$WORK/bin/$t" || exit 2; done

K="$WORK/k"; mkkit "$K" 'E2E_FRAMEWORK=smoke' 'VERIFY_STACKS=js'

R="$REPOS/script"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"e2e:smoke":"touch smoke-ran && echo \"smoke: 1 passed\""}}' > "$R/package.json"
avr "$K" "$R"
hasnt "script only: no 'no e2e tests here' warning" 'no e2e tests here'
has "script only: a step ran" 'PASS \([0-9]+ steps?\)'
eq "script only: e2e:smoke ran" "$(ran "$R" smoke-ran)" yes

R="$REPOS/both"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"test:e2e":"touch e2e-ran && echo \"smoke: 1 passed\"","e2e:smoke":"touch smoke-ran && echo \"smoke: 1 passed\""}}' > "$R/package.json"
avr "$K" "$R"
eq "test:e2e present: it runs" "$(ran "$R" e2e-ran)" yes
eq "test:e2e present: the SCRIPT fallback doesn't" "$(ran "$R" smoke-ran)" no

R="$REPOS/neither"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"build":"true"}}' > "$R/package.json"
avr "$K" "$R"
has "no such script: still says no e2e tests here" 'no e2e tests here'
eq "no such script: nothing ran" "$(ran "$R" smoke-ran)" no

finish
