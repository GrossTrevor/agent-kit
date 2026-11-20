#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# capability-slots review R3 (R28, design 6.3): the "a library" line of the onboarding brief names the manifest count
# and at most three paths, then "and N more", so the brief stays at most 260 words however many package.json files a
# monorepo holds. Eighty plain packages: at most 260 words, still accepted by `kit-status decision add`, and the line
# counts them. Two manifests: the line still lists both (tests/test-slot-brief.sh pins the small case).
# Kits are $WORK copies of the web mock's kit/ minus its E2E lines. Synthetic data only. SHOW=1 prints each brief.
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

R="$WORK/many"; mkrepo "$R"
for i in $(seq 1 80); do put "$R/packages/p$i/package.json" "{\"name\":\"synthetic-p$i\",\"dependencies\":{\"left-pad\":\"1.0.0\"}}"; done
out=$(brief_of "$R"); printf '%s\n' "$out" > "$WORK/many.md"
if (( SHOW )); then printf '\n%s\n' "$out"; fi
n=$(wc -w < "$WORK/many.md")
if (( n <= 260 )); then ok; else bad "80 manifests: at most 260 words (it has $n)"; fi
has "80 manifests: the line says it is a library" 'Detected: a library \('
has "80 manifests: it counts them" '80 manifests'
has "80 manifests: it says how many it left out" 'and 77 more'
c=$(grep -o 'packages/p[0-9]*/package\.json' <<<"$out" | wc -l)
if (( c <= 3 && c >= 1 )); then ok; else out="paths shown: $c"; bad "80 manifests: one to three example paths"; fi
r="$WORK/log-many"; new_git "$r" >/dev/null 2>&1 || exit 2; mkdir -p "$r/.kit"; : > "$r/.kit/mock.conf"
run bash -c 'cd "$1" && KIT_ADAPTER="$2" "$3" decision add repo --file "$4" --by test' _ "$r" "$A" "$KST" "$WORK/many.md"
code "80 manifests: kit-status decision add accepts it" 0
has "80 manifests: it gets a D-id" '^D-[0-9]+ added to'

# the suggestion is unchanged by the shorter line
out=$(cd "$R" && KIT_ADAPTER="$A" "$KI" slots suggest e2e 2>&1)
eq "80 manifests: suggest still says none low library" "$out" "none low library"

# a few manifests are all listed, as before
R="$WORK/few"; mkrepo "$R"
put "$R/packages/a/package.json" '{"name":"synthetic-a"}'; put "$R/packages/b/package.json" '{"name":"synthetic-b"}'
out=$(brief_of "$R")
has "two manifests: both are listed" 'a library \(.*packages/a/package\.json.*packages/b/package\.json.*no other signal\)'
hasnt "two manifests: no 'and N more'" 'manifests|and [0-9]+ more'
finish
