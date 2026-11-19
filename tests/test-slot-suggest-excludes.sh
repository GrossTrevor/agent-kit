#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# capability-slots review F3: a framework's FILES globs are matched against the paths the bounded, pruned walk yields,
# not expanded over the whole tree. A kit framework with FILES=**/*.spec.ts and a spec file deep in node_modules (and in
# another SCAN_EXCLUDES directory, .git or .claude, or four levels down) changes nothing: not `kit-info slots suggest e2e`,
# not `slots brief e2e`, not agent-verify e2e's R17 warning ("chosen but no e2e tests here"). A spec file within bounds
# still counts in all three, and so do the core's own globs (e2e/**/*.hurl, dir/*.yaml, playwright.config.*).
# Kits are $WORK copies of the web mock's kit/ minus its E2E lines. Synthetic data only. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX SKIP AGENT_VERIFY_SKIP REQUIRE_TESTS KIT_DIR CORE_HOME VERIFY_STACKS
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
KI="$CORE/bin/kit-info"
AV="$CORE/bin/agent-verify"

K="$WORK/kit"
mkdir -p "$K/kit/e2e" || exit 2
cp -R "$CORE/tests/mocks/web/kit/." "$K/kit/" || exit 2
grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' \
  "$CORE/tests/mocks/web/kit/adapter.conf" > "$K/kit/adapter.conf" || exit 2
printf '%s\n' 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' >> "$K/kit/adapter.conf"
rm -f "$K/kit/e2e/"*.conf
cat > "$K/kit/e2e/kitpw.conf" <<'C'
LABEL=Kit playwright
TOOL=sh
CMD=echo 3 passed
FILES=**/*.spec.ts
EVIDENCE=[0-9]+ passed
SURFACES=web-ui http-api
TESTS=kit playwright tests (*.spec.ts)
C
A="$K/kit/adapter.conf"

mkrepo() {  # mkrepo <dir> [<config line>...]
  local r=$1 l; shift
  mkdir -p "$r/.kit"; git -C "$r" init -q -b main
  git -C "$r" config user.email t@example.invalid; git -C "$r" config user.name t
  : > "$r/.kit/mock.conf"; for l in "$@"; do printf '%s\n' "$l" >> "$r/.kit/mock.conf"; done
  printf '{"name":"synthetic","dependencies":{"react-dom":"1.0.0"}}\n' > "$r/package.json"
  git -C "$r" add -A; git -C "$r" commit -qm init; git -C "$r" checkout -q -b feature
}
put() { mkdir -p "${1%/*}"; printf 'synthetic\n' > "$1"; }
sug() { (cd "$1" && KIT_ADAPTER="$A" "$KI" slots suggest e2e 2>&1); }
brf() { (cd "$1" && KIT_ADAPTER="$A" "$KI" slots brief e2e 2>&1); }
avr() { (cd "$1" && KIT_ADAPTER="$A" "$AV" e2e 2>&1 </dev/null) | sed $'s/\033\\[[0-9;]*m//g'; }

# ---- Files outside the walk change nothing ------------------------------------------------------------------------------
R="$WORK/r1"; mkrepo "$R"
s0=$(sug "$R"); b0=$(brf "$R")
eq "no spec files: suggest is the surface's own pick, medium" "$s0" "playwright medium web-ui"
for p in node_modules/dep/a/b/c/d/deep.spec.ts node_modules/dep/x.spec.ts dist/out/a.spec.ts coverage/a/b/c.spec.ts \
  .git/hooks/h.spec.ts .claude/x/h.spec.ts test-results/t.spec.ts; do put "$R/$p"; done
put "$R/a/b/c/d/e/too-deep.spec.ts"
s1=$(sug "$R"); b1=$(brf "$R")
eq "spec files under SCAN_EXCLUDES, .git, .claude and past the depth bound: suggest is unchanged" "$s1" "$s0"
eq "the same files: the brief is unchanged" "$b1" "$b0"
out=$b1; hasnt "the brief names no excluded path" '(node_modules|dist/|coverage|test-results|\.git/|\.claude|too-deep)'

R="$WORK/r2"; mkrepo "$R" 'E2E_FRAMEWORK=kitpw'
put "$R/node_modules/dep/a/b/c/d/deep.spec.ts"; put "$R/dist/x/a.spec.ts"; put "$R/.claude/x/h.spec.ts"
out=$(avr "$R")
has "R17: only excluded spec files: the warning says there are no e2e tests here" 'kitpw chosen but no e2e tests here|[Kk]it playwright chosen but no e2e tests here'
hasnt "R17: and nothing ran" 'e2e: echo 3 passed'

# ---- A file within bounds still counts ----------------------------------------------------------------------------------
R="$WORK/r3"; mkrepo "$R"
put "$R/src/login.spec.ts"
out=$(sug "$R"); eq "a spec file in src/: suggest is the kit framework, high" "$out" "kitpw high web-ui"
out=$(brf "$R"); has "the brief lists src/login.spec.ts" 'src/login\.spec\.ts'
put "$R/a/b/c.spec.ts"
out=$(sug "$R"); eq "specs at the root's third level count too (no change in the answer)" "$out" "kitpw high web-ui"
R="$WORK/r4"; mkrepo "$R" 'E2E_FRAMEWORK=kitpw'; put "$R/src/login.spec.ts"
out=$(avr "$R")
hasnt "R17: a spec file in src/: no 'no e2e tests here' warning" 'no e2e tests here'
has "R17: and the framework's command ran" 'e2e: echo 3 passed'
code "R17: exit 0" 0

# ---- The core's own globs behave as they did ----------------------------------------------------------------------------
K2="$WORK/kit2"; mkdir -p "$K2/kit"; cp -R "$CORE/tests/mocks/web/kit/." "$K2/kit/"
grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$K2/kit/adapter.conf"
A2="$K2/kit/adapter.conf"
sug2() { (cd "$1" && KIT_ADAPTER="$A2" "$KI" slots suggest e2e 2>&1); }
R="$WORK/c1"; mkrepo "$R"; rm -f "$R/package.json"; git -C "$R" add -A; git -C "$R" commit -qm rm
put "$R/e2e/api/h.hurl"; out=$(sug2 "$R"); eq "e2e/**/*.hurl matches e2e/api/h.hurl" "$out" "hurl high -"
R="$WORK/c2"; mkrepo "$R"; rm -f "$R/package.json"; put "$R/e2e/h.hurl"
out=$(sug2 "$R"); eq "e2e/**/*.hurl matches e2e/h.hurl (no directory between)" "$out" "hurl high -"
R="$WORK/c3"; mkrepo "$R"; rm -f "$R/package.json"; put "$R/e2e/h.bats"; put "$R/e2e/x/y.bats"
out=$(sug2 "$R"); eq "e2e/**/*.bats matches both depths" "$out" "bats high -"
R="$WORK/c4"; mkrepo "$R"; rm -f "$R/package.json"; put "$R/.maestro/login.yaml"
out=$(sug2 "$R"); eq ".maestro/*.yaml matches" "$out" "maestro high -"
R="$WORK/c5"; mkrepo "$R"; rm -f "$R/package.json"; put "$R/.maestro/sub/login.yaml"
out=$(sug2 "$R"); eq ".maestro/*.yaml does not match a nested file" "$out" "custom low -"
R="$WORK/c6"; mkrepo "$R"; rm -f "$R/package.json"; put "$R/playwright.config.ts"
out=$(sug2 "$R"); eq "playwright.config.* matches" "$out" "playwright high -"
R="$WORK/c7"; mkrepo "$R"; rm -f "$R/package.json"; put "$R/other/e2e/h.hurl"
out=$(sug2 "$R"); eq "e2e/**/*.hurl is anchored at the root" "$out" "custom low -"

finish
