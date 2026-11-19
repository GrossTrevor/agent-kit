#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# capability-slots review F4 (R28, design 6.3): the onboarding brief stays at most 260 words however big the repo is.
# Sixty hurl files, a signal in every package of a wide repo, and tests of every framework at once: the brief is still
# at most 260 words, still passes `kit-status decision add`, and says how many tests there are ("N files for <fw>")
# with only a few example paths, and how many signals it left out ("and N more"). A small repo's brief still lists
# everything (tests/test-slot-brief.sh pins that). Kits are $WORK copies of the web mock's kit/ minus its E2E lines.
# Synthetic data only. SHOW=1 prints each brief.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX KIT_DIR CORE_HOME
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
KI="$CORE/bin/kit-info"
KST="$CORE/bin/kit-status"

K="$WORK/kit"
mkdir -p "$K" || exit 2
cp -R "$CORE/tests/mocks/web/kit" "$K/" || exit 2
grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$K/kit/adapter.conf" || exit 2
A="$K/kit/adapter.conf"

mkrepo() { new_git "$1" >/dev/null 2>&1 || exit 2; mkdir -p "$1/.kit"; : > "$1/.kit/mock.conf"; }
put() { mkdir -p "${1%/*}"; printf '%s\n' "${2:-synthetic}" > "$1"; }
brief_of() { (cd "$1" && KIT_ADAPTER="$A" "$KI" slots brief e2e 2>&1); }
check() {  # check <label> <dir>: the brief in $out, at most 260 words, accepted by kit-status
  local label=$1 n r="$WORK/log-$1"
  out=$(brief_of "$2"); printf '%s\n' "$out" > "$WORK/$label.md"
  if (( SHOW )); then printf '\n%s\n' "$out"; fi
  n=$(wc -w < "$WORK/$label.md")
  if (( n <= 260 )); then ok; else bad "$label: at most 260 words (it has $n)"; fi
  new_git "$r" >/dev/null 2>&1 || exit 2
  mkdir -p "$r/.kit"; : > "$r/.kit/mock.conf"
  out=$(cd "$r" && KIT_ADAPTER="$A" "$KST" decision add repo --file "$WORK/$label.md" --by test 2>&1); rc=$?
  code "$label: kit-status decision add accepts it" 0
  has "$label: it gets a D-id" '^D-[0-9]+ added to'
  out=$(<"$WORK/$label.md")
}

# ---- Sixty hurl files and an HTTP API -----------------------------------------------------------------------------------
R="$WORK/many-hurl"; mkrepo "$R"
put "$R/package.json" '{"name":"synthetic","dependencies":{"express":"1.0.0"}}'
for i in $(seq 1 60); do put "$R/e2e/journey-$i.hurl" "GET http://127.0.0.1/$i"; done
check many-hurl "$R"
has "60 hurl files: the brief counts them" '60 files for hurl'
n=$(grep -c 'journey-[0-9]*\.hurl' <<<"$out")
if (( n >= 1 )); then ok; else bad "60 hurl files: the brief shows an example path"; fi
hasnt "60 hurl files: not a list of every path" 'journey-[0-9]+\.hurl.*journey-[0-9]+\.hurl.*journey-[0-9]+\.hurl.*journey-[0-9]+\.hurl'

# ---- A wide repo: a signal in every package, tests of every framework --------------------------------------------------
R="$WORK/wide"; mkrepo "$R"
for i in 1 2 3 4 5 6 7 8; do
  put "$R/pkg$i/package.json" '{"name":"synthetic","dependencies":{"react-dom":"1.0.0","express":"1.0.0"},"bin":{"x":"x.js"}}'
done
for i in $(seq 1 20); do
  put "$R/e2e/a$i.hurl"; put "$R/e2e/b$i.bats"; put "$R/.maestro/m$i.yaml"
done
put "$R/playwright.config.ts"
check wide "$R"
has "the wide repo: the brief says how many signals it left out" 'and [0-9]+ more'
dl=$(grep -c -- '- Detected:' <<<"$out")
if (( dl <= 5 )); then ok; else out="$dl Detected lines"; bad "the wide repo: at most 5 Detected lines"; fi
has "the wide repo: tests are counted per framework" '20 files for (hurl|bats|maestro)'

# ---- A small repo keeps its short form (the locked brief test pins the detail) -------------------------------------------
R="$WORK/small"; mkrepo "$R"
put "$R/e2e/api/health.hurl"; put "$R/e2e/api/login.hurl"
check small "$R"
has "a small repo still names its test files" 'e2e/api/health\.hurl'
has "and the other one" 'e2e/api/login\.hurl'

finish
