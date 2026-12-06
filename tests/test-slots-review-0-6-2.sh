#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the package-manager stub's own lines, which must not expand here
# core-0-6-2 T19 review fix round (findings 9, 11, 12, 13). Synthetic data only; everything under the test's WORK.
#   9:  the script-only e2e fallback (D-7) checks the chosen framework's EVIDENCE, not the generic test evidence.
#   11: no framework chosen: no bash "bad array subscript" from the SCRIPT lookup.
#   12: a positive bracket class keeps a range ending or starting at `/` ([/-9] still matches 5; [a/] never matches `/`).
#   13: native mobile needs ios/*.xcodeproj to be a directory.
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
mkdir -p "$WORK/bin" || exit 2

mkkit() {  # mkkit <dir> [adapter lines]: the web mock's kit with its e2e dir emptied, plus a smoke framework
  local d=$1 l; shift
  mkdir -p "$d/kit/e2e" || exit 2
  cp -R "$CORE/tests/mocks/web/kit" "$d/" || exit 2
  rm -f "$d/kit/e2e/"*.conf
  grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' \
    "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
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

# finding 9: the fallback's evidence is the framework's
K="$WORK/k"; mkkit "$K" 'E2E_FRAMEWORK=smoke' 'VERIFY_STACKS=js'
R="$WORK/r1"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"e2e:smoke":"echo \"smoke: 3\""}}' > "$R/package.json"
avr "$K" "$R"
has "9: the framework's evidence (smoke: 3) counts for the script fallback" 'VERIFY e2e: PASS'
R="$WORK/r2"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"e2e:smoke":"echo \"5 passed\""}}' > "$R/package.json"
avr "$K" "$R"
hasnt "9: output without the framework's evidence doesn't pass" 'VERIFY e2e: PASS'
# near-miss: a framework with CMD still uses its EVIDENCE as before
K3="$WORK/k3"; mkkit "$K3" 'E2E_FRAMEWORK=smoke' 'VERIFY_STACKS=js'
printf '%s\n' 'CMD=echo "smoke: 4"' >> "$K3/kit/e2e/smoke.conf"
R="$WORK/r4"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"build":"true"}}' > "$R/package.json"
avr "$K3" "$R"
has "9: a framework with CMD still passes on its EVIDENCE" 'VERIFY e2e: PASS'
K4="$WORK/k4"; mkkit "$K4" 'E2E_FRAMEWORK=smoke' 'VERIFY_STACKS=js'
printf '%s\n' 'CMD=echo "5 passed"' >> "$K4/kit/e2e/smoke.conf"
avr "$K4" "$R"
hasnt "9: a framework with CMD still fails without its EVIDENCE" 'VERIFY e2e: PASS'

# finding 11: no framework chosen
K2="$WORK/k2"; mkkit "$K2" 'VERIFY_STACKS=js'
R="$WORK/r3"; mkrepo "$R"
printf '%s\n' '{"name":"s","private":true,"scripts":{"build":"true"}}' > "$R/package.json"
avr "$K2" "$R"
hasnt "11: no framework chosen: no bash error" 'bad array subscript'

# finding 12: bracket ranges at `/`
lib() { bash -c '. "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/slots.sh"; . "$1/lib/slots/e2e.sh"; . "$1/lib/verify/scan.sh"; . "$1/lib/slots/surface.sh"; shift; "$@"' _ "$CORE" "$@"; }
gm() { lib ksf_glob_match "$@"; }  # gm <path> <glob>: exit 0 on a match
if gm a5 'a[/-9]'; then ok; else out="no match"; bad "12: a5 matches a[/-9] (5 is in the range / to 9)"; fi
if gm a/ 'a[/-9]'; then out="matched"; bad "12: a/ doesn't match a[/-9]"; else ok; fi
if gm a. 'a[+-/]'; then ok; else out="no match"; bad "12: a. matches a[+-/] (. is in the range + to /)"; fi
if gm a/ 'a[+-/]'; then out="matched"; bad "12: a/ doesn't match a[+-/]"; else ok; fi
if gm x/y 'x[a/]y'; then out="matched"; bad "12: x/y still doesn't match x[a/]y"; else ok; fi
if gm xay 'x[a/]y'; then ok; else out="no match"; bad "12: xay matches x[a/]y"; fi
if gm x/y 'x[/]y'; then out="matched"; bad "12: x/y doesn't match x[/]y (an empty class)"; else ok; fi
if gm xby 'x[a-c]y'; then ok; else out="no match"; bad "12: an ordinary range still works"; fi

# finding 13: ios/*.xcodeproj must be a directory
scan() { out=$(bash -c '. "$0/lib/adapter.sh"; . "$0/lib/common.sh"; . "$0/lib/slots.sh"; . "$0/lib/slots/e2e.sh"; . "$0/lib/verify/scan.sh"; . "$0/lib/slots/surface.sh"; declare -gA KSF_HAS=() KSF_COUNT=(); ksf__scan "$1"; echo "mobile=${KSF_HAS[mobile]:-0}"' "$CORE" "$1" 2>&1); }
R="$WORK/app1"; mkdir -p "$R/android/app/src/main" "$R/ios"
printf '<manifest/>\n' > "$R/android/app/src/main/AndroidManifest.xml"
printf 'placeholder\n' > "$R/ios/App.xcodeproj"
scan "$R"
has "13: fixture ran" 'mobile='
hasnt "13: a regular file named App.xcodeproj is not native mobile" 'mobile=1'
R="$WORK/app2"; mkdir -p "$R/android/app/src/main" "$R/ios/App.xcodeproj"
printf '<manifest/>\n' > "$R/android/app/src/main/AndroidManifest.xml"
scan "$R"
has "13: a real App.xcodeproj directory still marks native mobile" 'mobile=1'
finish
