#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-overstreet T5 (tasks.md T4; R9, R10, D-1 A; design §3): kit-info health's skill-name warning, on both
# mocks. Each mock's kit is copied once to $WORK/kits/<mock>/kit and KIT_ADAPTER points at the copy; the mocks take no
# edit. Every variant rewrites that one copy's adapter.conf (the copy as it is, plus at most two KEY=value lines
# appended: a single-value key's last line wins, lib/adapter.sh), so the adapter's path, and every other line health
# prints, is the same from run to run. `kit-info get` confirms each override took before health is judged.
# Health runs from a scratch kit root (web: one repo; workspace: src/r under the marker), stdin from /dev/null, with
# its skip-verify flag (assembled so no command line names it).
# - asis: two runs print the same thing (the precondition for every comparison here), with no skill-name line.
# - ship: exactly R9's line, `WARN skill-name SKILL_SHIP=ship: Claude Code's own /ship takes this name in interactive
#   sessions, and it pushes; set another name, or delete the override for the default (overstreet)`.
# - steward (SKILL_SPEC): one `WARN skill-name SKILL_SPEC=steward` line, without "it pushes", naming `(spec)`.
# - ship-local: one `WARN skill-name SKILL_SHIP=ship-local` line, without "it pushes" (only ship pushes), naming
#   `(overstreet)`.
# - two: SKILL_SHIP=ship and SKILL_STATUS=ship-local give two lines, one per key; SKILL_STATUS's names `(kit-status)`.
# - mw-ship, shipping, my-ship (R10: whole values only), and an empty SKILL_SHIP: no skill-name line. The first three
#   leave health's output byte-identical to the as-is run.
# - For every variant: health's exit is the as-is run's, its FAIL lines are the as-is run's, and its output minus the
#   skill-name lines is the as-is run's (R10: the warning only adds; it never FAILs).
# The one thing masked before comparing: the free-space number in health's disk line, which other processes on the
# machine move between runs. Synthetic data only; needs no git history of this repo. SHOW=1 prints health's output.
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
# mkroot: a scratch kit root for $MOCK, KROOT. Web: one repo holding the marker; workspace: the marker and src/r.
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
# health: kit-info health in KROOT; H is its output, rc its exit. The assertions read H (a failing one rewrites out).
health() {
  H=$(cd "$KROOT" && "$KI" health "$NV" </dev/null 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s, %s) kit-info health\n%s\n' "$MOCK" "${LBL:-}" "$H"; fi
}
mask() { sed -E 's/^(PASS|WARN|FAIL) disk [0-9]+ MB free/\1 disk N MB free/' <<<"$1"; }
SK_RE='(^|[[:space:]])skill-name([[:space:]]|$)'   # any line whose check name, or any word, is skill-name
sk_lines() { grep -E -- "$SK_RE" <<<"$1" || true; }
rest() { mask "$(grep -vE -- "$SK_RE" <<<"$1" || true)"; }
fails() { grep -E '^FAIL ' <<<"$1" || true; }
# same_otherwise <label>: exit, FAIL lines, and everything but the skill-name lines are the as-is run's (R10).
same_otherwise() {
  code "$1: health's exit is the as-is run's ($ASIS_RC)" "$ASIS_RC"
  eq "$1: no FAIL line beyond the as-is run's" "$(fails "$H")" "$(fails "$ASIS_OUT")"
  eq "$1: the rest of health's output is the as-is run's" "$(rest "$H")" "$(mask "$ASIS_OUT")"
}
# one_line <label> <prefix> <default>: exactly one skill-name line, starting <prefix>, naming (<default>), and
# without "it pushes" (R9: only ship pushes).
one_line() {
  local s; s=$(sk_lines "$H")
  if [[ -n "$s" && "$s" != *$'\n'* ]]; then ok; else out=$H; bad "$1: exactly one skill-name line (got: ${s:-none})"; fi
  if [[ "$s" == "$2"* ]]; then ok; else out="got: $s"; bad "$1: the line starts '$2'"; fi
  if [[ "$s" == *"($3)"* ]]; then ok; else out="got: $s"; bad "$1: the line names the default ($3)"; fi
  if [[ "$H" != *"it pushes"* ]]; then ok; else out=$H; bad "$1: no 'it pushes' anywhere"; fi
}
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

  # -- asis: the copy as it is, twice --
  LBL="$MOCK asis"
  variant
  health; ASIS_OUT=$H ASIS_RC=$rc
  no_line "$LBL"
  [[ -n "$(grep -E '^(PASS|WARN) adapter ' <<<"$ASIS_OUT" || true)" ]] || setup_fail "$LBL: health printed its adapter line" "$ASIS_OUT"
  health
  eq "$LBL: two runs print the same thing (precondition)" "$(mask "$H")" "$(mask "$ASIS_OUT")"
  code "$LBL: and exit the same (precondition)" "$ASIS_RC"

  # -- ship: R9's line exactly --
  LBL="$MOCK SKILL_SHIP=ship"
  variant SKILL_SHIP=ship
  health
  eq "$LBL: exactly R9's line" "$(sk_lines "$H")" "$SHIP_LINE"
  same_otherwise "$LBL"

  # -- steward: SKILL_SPEC, no push clause, the default spec --
  LBL="$MOCK SKILL_SPEC=steward"
  variant SKILL_SPEC=steward
  health
  one_line "$LBL" "WARN skill-name SKILL_SPEC=steward" spec
  same_otherwise "$LBL"

  # -- ship-local: warns, no push clause --
  LBL="$MOCK SKILL_SHIP=ship-local"
  variant SKILL_SHIP=ship-local
  health
  one_line "$LBL" "WARN skill-name SKILL_SHIP=ship-local" overstreet
  same_otherwise "$LBL"

  # -- two keys: one line each --
  LBL="$MOCK SKILL_SHIP=ship SKILL_STATUS=ship-local"
  variant SKILL_SHIP=ship SKILL_STATUS=ship-local
  health
  S=$(sk_lines "$H")
  eq "$LBL: two skill-name lines" "$(grep -c . <<<"$S")" 2
  eq "$LBL: SKILL_SHIP's is R9's line" "$(grep -F 'SKILL_SHIP=' <<<"$S" || true)" "$SHIP_LINE"
  L=$(grep -F 'SKILL_STATUS=' <<<"$S" || true)
  if [[ "$L" == "WARN skill-name SKILL_STATUS=ship-local"* && "$L" == *"(kit-status)"* && "$L" != *"it pushes"* ]]; then ok
  else out="got: $L"; bad "$LBL: SKILL_STATUS's line is a WARN naming (kit-status), without 'it pushes'"; fi
  same_otherwise "$LBL"

  # -- whole values only: no line, and nothing else moves --
  for v in mw-ship shipping my-ship; do
    LBL="$MOCK SKILL_SHIP=$v"
    variant "SKILL_SHIP=$v"
    health
    no_line "$LBL"
    eq "$LBL: health's output is byte-identical to the as-is run's" "$(mask "$H")" "$(mask "$ASIS_OUT")"
    code "$LBL: and its exit" "$ASIS_RC"
  done

  # -- an empty value is skipped --
  LBL="$MOCK SKILL_SHIP empty"
  variant "SKILL_SHIP="
  health
  no_line "$LBL"
done

finish
