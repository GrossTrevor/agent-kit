#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# capability-slots T6 (R27, R29, R31): the surface detector (lib/slots/surface.sh, design §6.1-§6.2) through
# `kit-info slots suggest e2e`, run by path ($CORE/bin/kit-info) in synthetic repos under $WORK. The fixtures come from
# tests/slot-fixtures.sh; the cases that need one more fixture build it here.
#
# The contract this pins:
#   - stdout is exactly one line, `<framework> <confidence> <surfaces>`, and the exit status is 0. <surfaces> is
#     comma-joined in the order mobile, web-ui, http-api, cli, then library, and `-` when there is none. Where the
#     deciding signal is existing tests, only the framework and confidence are pinned (and <surfaces> is one token);
#   - §6.2: one framework's tests → it, high; several → the one with the most matching files, medium; else the first
#     surface of mobile, web-ui, http-api, cli (maestro, playwright, hurl, bats), medium for one surface or web-ui with
#     http-api, low for two that need different frameworks; only a library → `none low library`; nothing → `custom low -`;
#   - files only: the env files (.env, .env.local) are never read, so react-dom in one changes nothing and its marker
#     never appears on stdout or stderr (R27);
#   - the root and up to three levels below it: a signal four levels down isn't seen, nor one under a SCAN_EXCLUDES
#     directory (read from lib/verify/scan.sh), .git or .claude, nor one behind a symlinked directory;
#   - an invalid package.json is no signal and no crash: exit 0, the other signals still count, no jq error;
#   - in the workspace mock, the repos under src/* are read, and the line is the same from the root or a repo (R31);
#   - `kit-info slots suggest` without `e2e` exits 2.
# Kits are $WORK copies of the mocks' kit/ without their E2E lines (sf_kit), so only the core's framework files count.
# Needs no git history. Synthetic data only. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=slot-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/slot-fixtures.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK"
cd "$WORK" || exit 2

KI="$CORE/bin/kit-info"
sf_kit "$WORK/kweb" web || exit 2
A_WEB="$WORK/kweb/kit/adapter.conf"
sf_kit "$WORK/kws" workspace || exit 2
A_WS="$WORK/kws/kit/adapter.conf"
FX="$WORK/fx"; mkdir -p "$FX" || exit 2

sug() {  # sug <dir> [<adapter>]: `kit-info slots suggest e2e` in <dir>; stdout in out, stderr in err, the status in rc
  local d=$1 a=${2:-$A_WEB}
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KI" slots suggest e2e 2>"$WORK/stderr"); rc=$?
  err=$(<"$WORK/stderr")
  if (( SHOW )); then printf '\n$ (%s) kit-info slots suggest e2e\n%s\n%s\n' "$d" "$out" "$err"; fi
  return 0
}
line() {  # line <label> <wanted line>: exit 0 and exactly that line on stdout
  code "$1: exits 0" 0
  eq "$1: the line" "$out" "$2"
}
fc() {  # fc <label> <framework> <confidence>: exit 0 and one line, <framework> <confidence> <one token>
  code "$1: exits 0" 0
  if [[ "$out" =~ ^$2\ $3\ [^[:space:]]+$ ]]; then ok; else bad "$1: the line is '$2 $3 <surfaces>'"; fi
}
nothing_but() {  # nothing_but <dir name>: fixture "nothing" at $FX/<dir name>, for a case to add one signal to
  sf_repo nothing "$FX/$1" || exit 2
}
REACT='{"name":"fixture-ui","version":"0.0.0","dependencies":{"react-dom":"1.0.0"}}'

# ---- Every fixture's line (R27, R29) --------------------------------------------------------------------------------
for n in "${SF_FIXTURES[@]}"; do
  sf_repo "$n" "$FX/$n" || exit 2
  sug "$FX/$n"
  if [[ -n "${SF_EXPECT_SURF[$n]}" ]]; then
    line "$n" "${SF_EXPECT_FW[$n]} ${SF_EXPECT_CONF[$n]} ${SF_EXPECT_SURF[$n]}"
  else
    fc "$n" "${SF_EXPECT_FW[$n]}" "${SF_EXPECT_CONF[$n]}"
  fi
done
# The plan's own examples, by name.
sug "$FX/web-api"; eq "web UI with an API is playwright, medium (playwright covers both)" "$out" 'playwright medium web-ui,http-api'
sug "$FX/library"; eq "only a library is none, low" "$out" 'none low library'
sug "$FX/nothing"; eq "nothing is custom, low, no surfaces" "$out" 'custom low -'
sug "$FX/web-cli"; fc "web UI with a CLI (two frameworks needed)" playwright low

# ---- Existing tests (§6.2 rule 1) ---------------------------------------------------------------------------------
sug "$FX/two-frameworks"; fc "two frameworks: hurl has 3 files, bats 1" hurl medium
sf_repo nothing "$FX/two-rev" || exit 2
for t in a b c; do sf_put "$FX/two-rev/e2e/cli/$t.bats" '@test "runs" {' '  run true' '}'; done
sf_put "$FX/two-rev/e2e/api/one.hurl" 'GET http://127.0.0.1:3000/one' 'HTTP 200'
sug "$FX/two-rev"; fc "two frameworks: bats has 3 files, hurl 1" bats medium
sf_repo nothing "$FX/maestro-tests" || exit 2
sf_put "$FX/maestro-tests/.maestro/login.yaml" 'appId: example.invalid.fixture' '---' '- launchApp'
sug "$FX/maestro-tests"; fc "maestro flows in .maestro/ are existing tests" maestro high
sf_repo nothing "$FX/pw-config" || exit 2
sf_put "$FX/pw-config/playwright.config.ts" 'export default {};'
sug "$FX/pw-config"; fc "a playwright.config.ts is existing playwright tests" playwright high
sf_repo nothing "$FX/pw-dep" || exit 2
sf_put "$FX/pw-dep/package.json" '{"name":"fixture-pw","version":"0.0.0","devDependencies":{"@playwright/test":"1.0.0"}}'
sug "$FX/pw-dep"; fc "@playwright/test in a package.json is existing playwright tests" playwright high

# ---- Files only: the env files are never read (R27) ---------------------------------------------------------------
sf_repo library "$FX/library-env" || exit 2
sf_env "$FX/library-env" || exit 2
[[ -f "$FX/library-env/.env" && -f "$FX/library-env/.env.local" ]] && ok || { out=""; bad "sf_env wrote both env files"; }
sug "$FX/library-env"
line "library with react-dom in its env files" 'none low library'
hasnt "library with env files: the marker never appears on stdout" "$SF_MARKER"
o=$out; out=$err; hasnt "library with env files: the marker never appears on stderr" "$SF_MARKER"; out=$o
sf_repo nothing "$FX/nothing-env" || exit 2
sf_env "$FX/nothing-env" || exit 2
sug "$FX/nothing-env"
line "env files alone are no signal" 'custom low -'
hasnt "nothing with env files: the marker never appears" "$SF_MARKER"

# ---- Bounded: three levels, the exclusions, no symlinked directory ------------------------------------------------
nothing_but d3; sf_put "$FX/d3/a/b/c/package.json" "$REACT"
sug "$FX/d3"; line "a signal three levels down is seen" 'playwright medium web-ui'
nothing_but d4; sf_put "$FX/d4/a/b/c/d/package.json" "$REACT"
sug "$FX/d4"; line "a signal four levels down isn't seen" 'custom low -'
mapfile -t EXCL < <(bash -c '. "$1" >/dev/null 2>&1; printf "%s\n" "${SCAN_EXCLUDES[@]}"' _ "$CORE/lib/verify/scan.sh")
(( ${#EXCL[@]} > 0 )) && ok || { out=""; bad "lib/verify/scan.sh's SCAN_EXCLUDES has entries"; }
i=0
for x in "${EXCL[@]}" .git .claude; do
  i=$((i + 1)); nothing_but "ex-$i"; sf_put "$FX/ex-$i/$x/pkg/package.json" "$REACT"
  sug "$FX/ex-$i"; line "a signal under $x/ isn't seen" 'custom low -'
done
mkdir -p "$WORK/outside" || exit 2
sf_put "$WORK/outside/package.json" "$REACT"
nothing_but link; ln -s "$WORK/outside" "$FX/link/linked" || exit 2
sug "$FX/link"; line "a symlinked directory isn't followed" 'custom low -'

# ---- An invalid package.json is no signal, not a crash --------------------------------------------------------------
nothing_but badjson
sf_put "$FX/badjson/package.json" '{"name":"fixture-bad","dependencies":{"react-dom":"1.0.0"'
sf_put "$FX/badjson/api/pyproject.toml" '[project]' 'name = "fixture-api"' 'dependencies = ["flask>=0.1"]'
sug "$FX/badjson"
line "invalid package.json beside an API: the API still counts, react-dom doesn't" 'hurl medium http-api'
o=$out; out="$out"$'\n'"$err"; hasnt "invalid package.json: no jq error" 'jq:|parse error'; out=$o
nothing_but badjson-only; sf_put "$FX/badjson-only/package.json" '{"dependencies":'
sug "$FX/badjson-only"
code "only an invalid package.json: exits 0" 0
if [[ "$out" == 'custom low -' || "$out" == 'none low library' ]]; then ok
else bad "only an invalid package.json: no web-ui, one line (custom low - or none low library)"; fi

# ---- The workspace mock: the repos under src/* (R31) ----------------------------------------------------------------
WS="$WORK/ws"; sf_workspace "$WS" || exit 2
sug "$WS" "$A_WS"; line "workspace root: both repos are read" "$SF_WS_EXPECT"
sug "$WS/src/api" "$A_WS"; line "workspace, from inside src/api: the same one choice" "$SF_WS_EXPECT"

# ---- Usage --------------------------------------------------------------------------------------------------------
out=$(cd "$FX/web-ui" && KIT_ADAPTER="$A_WEB" "$KI" slots suggest 2>&1); rc=$?
code "slots suggest without e2e is a usage error" 2

finish
