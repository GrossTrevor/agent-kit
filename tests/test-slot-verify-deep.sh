#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# capability-slots review F5: `agent-verify e2e` finds a filled framework's e2e files at any depth outside the excludes.
# FILES=e2e/**/*.mock with a match 3, 5 and 7 levels down runs the framework's
# command and prints no "no e2e tests here" warning. A match only under node_modules or another SCAN_EXCLUDES directory
# (or .git, .claude) still warns and runs nothing. The surface detector's three-level bound is not touched here.
# Synthetic data only. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX REQUIRE_TESTS KIT_DIR CORE_HOME VERIFY_STACKS
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
AV="$CORE/bin/agent-verify"

K="$WORK/kit"
mkdir -p "$K/kit" "$WORK/bin" || exit 2
cp -R "$CORE/tests/mocks/web/kit/." "$K/kit/" || exit 2
grep -vE '^(E2E_FRAMEWORK|VERIFY_STACKS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$K/kit/adapter.conf" || exit 2
A="$K/kit/adapter.conf"
printf '#!/usr/bin/env bash\necho "mockwright: 1 passed"\n' > "$WORK/bin/mockwright"; chmod +x "$WORK/bin/mockwright"
export PATH="$WORK/bin:$PATH"

mkrepo() {  # mkrepo <dir>
  local r=$1
  mkdir -p "$r/.kit"; git -C "$r" init -q -b main
  git -C "$r" config user.email t@example.invalid; git -C "$r" config user.name t
  printf 'BASE_BRANCH=main\nE2E_FRAMEWORK=mockwright\n' > "$r/.kit/mock.conf"
  printf '{"name":"synthetic"}\n' > "$r/package.json"
  git -C "$r" add -A; git -C "$r" commit -qm init
}
put() { mkdir -p "${1%/*}"; printf 'synthetic journey\n' > "$1"; }
avr() { (cd "$1" && KIT_ADAPTER="$A" "$AV" e2e 2>&1 </dev/null) | sed $'s/\033\\[[0-9;]*m//g'; }

n=0
for p in e2e/a/login.mock e2e/a/b/c/login.mock e2e/a/b/c/d/e/login.mock e2e/auth/x/y/z/w/v/login.mock; do
  n=$((n + 1)); R="$WORK/deep$n"; mkrepo "$R"
  put "$R/$p"
  out=$(avr "$R")
  hasnt "$p: no 'no e2e tests here' warning" 'no e2e tests here'
  hasnt "$p: not 'nothing to check'" 'nothing to check'
  has "$p: the framework's command ran" 'PASS \([0-9]+ steps?\)'
done

# matches only under the excludes still warn and run nothing
R="$WORK/excl"; mkrepo "$R"
for d in node_modules dist coverage test-results .git .claude; do put "$R/$d/x/e2e/a/b/c/login.mock"; done
put "$R/node_modules/e2e/login.mock"
out=$(avr "$R")
has "only excluded matches: the warning says there are no e2e tests here" 'no e2e tests here'
has "only excluded matches: nothing to check" 'nothing to check'
hasnt "only excluded matches: nothing ran" 'mockwright: 1 passed|PASS \([0-9]+ steps?\)'

# a symlinked directory is not followed
R="$WORK/sym"; mkrepo "$R"; put "$WORK/outside/e2e/a/b/c/login.mock"
ln -s "$WORK/outside" "$R/linked"
out=$(avr "$R")
has "a match only through a symlinked dir: still no e2e tests here" 'no e2e tests here'

# the stamp stays untouched
R="$WORK/stamp"; mkrepo "$R"; put "$R/e2e/a/b/c/d/e/login.mock"
S=$(find "$R" -name 'verify-stamp*' 2>/dev/null | sort | tr '\n' ' ')
out=$(avr "$R")
S2=$(find "$R" -name 'verify-stamp*' 2>/dev/null | sort | tr '\n' ' ')
eq "the verify stamp is untouched by a deep e2e run" "$S2" "$S"
finish
