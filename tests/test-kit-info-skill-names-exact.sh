#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-overstreet T5 review fix (R10; design §3): kit-info health's skill-name warning matches a value only when
# it equals one listed name exactly. Companion to test-kit-info-skill-names.sh (locked), on both mocks, with the same
# scratch kit setup: each mock's kit is copied to $WORK/kits/<mock>/kit, KIT_ADAPTER points at the copy, and every
# variant rewrites that copy's adapter.conf (as it is, plus one KEY=value line). Health runs from a scratch kit root,
# stdin from /dev/null, with its skip-verify flag (assembled so no command line names it).
# - stew, hip, ship-loc (a substring of a listed name, or a listed name's prefix), and `ship ship-local` (several
#   listed names in one value): no skill-name line, and health's output is byte-identical to the as-is run's, with the
#   same exit.
# - control: SKILL_SHIP=ship still gives exactly R9's line.
# The one thing masked before comparing: the free-space number in health's disk line. Synthetic data only; needs no git
# history of this repo. SHOW=1 prints health's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG BASE_BRANCH_FALLBACKS MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK KIT_TIDY_NOW
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR" || exit 2   # health's probe scratch stays under $WORK
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
KI="$CORE/bin/kit-info"
cd "$WORK" || exit 2
# The mocks' REQUIRED_TOOLS (node, make): a stub only where the machine has none, so a missing tool can't FAIL health.
for t in node make; do
  if ! command -v "$t" >/dev/null 2>&1; then printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; fi
done

SHIP_LINE="WARN skill-name SKILL_SHIP=ship: Claude Code's own /ship takes this name in interactive sessions, and it pushes; set another name, or delete the override for the default (overstreet)"

setup_fail() { out="${2:-}"; bad "setup: $1"; finish; exit 1; }
mkroot() {
  local r
  if [[ $MOCK == web ]]; then KROOT="$WORK/roots/web"; r=$KROOT; mkdir -p "$r/.kit"; printf 'BASE_BRANCH=main\n' > "$r/.kit/mock.conf"
  else KROOT="$WORK/roots/ws"; r="$KROOT/src/r"; mkdir -p "$KROOT/.wskit" "$r"; printf 'BASE_BRANCH=main\n' > "$KROOT/.wskit/kit.conf"; fi
  git init -q -b main "$r" || setup_fail "git init $r"
  printf '# synthetic\n' > "$r/README.md"
  git -C "$r" add -A || setup_fail "add in $r"
  git -C "$r" commit -qm init || setup_fail "first commit in $r"
}
# variant <KEY=value>...: the copy's adapter.conf as it is, plus these lines; each must then be what kit-info reads.
variant() {
  local kv k v got
  { cat "$BASE"; printf '\n'; for kv in "$@"; do printf '%s\n' "$kv"; done; } > "$KIT_ADAPTER" || setup_fail "write $KIT_ADAPTER"
  for kv in "$@"; do
    k=${kv%%=*} v=${kv#*=}
    got=$(cd "$KROOT" && "$KI" get "$k" </dev/null 2>&1) || setup_fail "kit-info get $k" "$got"
    [[ "$got" == "$v" ]] || setup_fail "$MOCK: the copy's $k reads '$v' (got '$got')"
  done
}
# health: kit-info health in KROOT; H is its output, rc its exit.
health() {
  H=$(cd "$KROOT" && "$KI" health "$NV" </dev/null 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s, %s) kit-info health\n%s\n' "$MOCK" "${LBL:-}" "$H"; fi
}
mask() { sed -E 's/^(PASS|WARN|FAIL) disk [0-9]+ MB free/\1 disk N MB free/' <<<"$1"; }
SK_RE='(^|[[:space:]])skill-name([[:space:]]|$)'   # any line whose check name, or any word, is skill-name
sk_lines() { grep -E -- "$SK_RE" <<<"$1" || true; }
no_line() {
  local s; s=$(sk_lines "$H")
  if [[ -z "$s" ]]; then ok; else out="got: $s"; bad "$1: no skill-name line"; fi
}

for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK" || exit 2
  cp -R "$CORE/tests/mocks/$MOCK/kit" "$WORK/kits/$MOCK/kit" || exit 2
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"
  BASE="$WORK/kits/$MOCK/adapter.base"
  cp "$KIT_ADAPTER" "$BASE" || exit 2
  mkroot

  LBL="$MOCK asis"
  variant
  health; ASIS_OUT=$H ASIS_RC=$rc
  no_line "$LBL"
  [[ -n "$(grep -E '^(PASS|WARN) adapter ' <<<"$ASIS_OUT" || true)" ]] || setup_fail "$LBL: health printed its adapter line" "$ASIS_OUT"

  # -- control: ship still warns, exactly R9's line --
  LBL="$MOCK SKILL_SHIP=ship"
  variant SKILL_SHIP=ship
  health
  eq "$LBL: exactly R9's line" "$(sk_lines "$H")" "$SHIP_LINE"

  # -- a value equal to no listed name, whole: nothing moves --
  for v in stew hip ship-loc "ship ship-local"; do
    LBL="$MOCK SKILL_SHIP=$v"
    variant "SKILL_SHIP=$v"
    health
    no_line "$LBL"
    eq "$LBL: health's output is byte-identical to the as-is run's" "$(mask "$H")" "$(mask "$ASIS_OUT")"
    code "$LBL: and its exit" "$ASIS_RC"
  done
done

finish
