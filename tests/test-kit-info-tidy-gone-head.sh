#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-7-0-tidy D-6 A, fix round 2 (review-s2c.md, "Fix round 2", finding 1): `rm_worktree` on a worktree whose
# directory is missing when the script runs reads the HEAD git still records for it, because the script's prune would
# drop that record. Scratch kits and repos live under $WORK only; the generated script runs only there. Both mocks.
# - moved, then deleted: a detached worktree gets a commit after the listing, then its directory is deleted: the
#   script stops (exit 1) with the STOP line naming both commits, never prunes, and git still records the commit.
# - unsearchable: the same commit, with the worktree still on disk but its parent unsearchable when the script runs:
#   the same STOP, and the worktree is still listed (skipped when running as root, which ignores the mode).
# - deleted, unmoved: a deleted directory whose recorded HEAD is the listed one is "already gone"; the script goes on,
#   prunes and ends Done.
# - deleted and pruned: with the record pruned too, the worktree is "already gone" and the script ends Done.
# Synthetic data only. SHOW=1 prints each command's output.
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG BASE_BRANCH_FALLBACKS KIT_TIDY_SESSIONS_SECS
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR" || exit 2
KI="$CORE/bin/kit-info"
NOW=1790000000 DAY=86400
export KIT_TIDY_NOW=$NOW
export GIT_AUTHOR_NAME=synth GIT_AUTHOR_EMAIL=synth@example.com GIT_COMMITTER_NAME=synth GIT_COMMITTER_EMAIL=synth@example.com
cd "$WORK" || exit 2

setup_fail() { out="${2:-}"; bad "setup: $1"; finish; exit 1; }
at() { printf '@%s +0000' "$(( NOW - $1 * DAY ))"; }
q() { printf '%q' "$1"; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
# mkkit <name>: a scratch kit for $MOCK; KROOT is its root, REPO its one repo (the root itself on web, src/r on the
# workspace), on main with one commit 30 days old.
mkkit() {
  if [[ $MOCK == web ]]; then KROOT="$WORK/web-$1"; REPO=$KROOT
  else KROOT="$WORK/ws-$1"; REPO="$KROOT/src/r"; mkdir -p "$KROOT/.wskit"; printf 'BASE_BRANCH=main\n' > "$KROOT/.wskit/kit.conf"; fi
  mkdir -p "$REPO"; git init -q -b main "$REPO" || setup_fail "git init $REPO"
  printf '# synthetic\n' > "$REPO/README.md"
  if [[ $MOCK == web ]]; then mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=main\n' > "$REPO/.kit/mock.conf"; fi
  git -C "$REPO" add -A || setup_fail "add in $REPO"
  GIT_COMMITTER_DATE=$(at 30) GIT_AUTHOR_DATE=$(at 30) git -C "$REPO" commit -qm init || setup_fail "first commit in $REPO"
  MAIN_SHA=$(git -C "$REPO" rev-parse HEAD) || setup_fail "main's sha"
}
# addwt <name>: branch worktree-<name> at main's tip, checked out at $KROOT-wt-<name>, 10 days idle.
addwt() {
  git -C "$REPO" branch "worktree-$1" main || setup_fail "branch worktree-$1"
  git -C "$REPO" worktree add -q "$KROOT-wt-$1" "worktree-$1" >/dev/null 2>&1 || setup_fail "worktree add $1"
  wtage "$KROOT-wt-$1" 10
}
# adddet <name>: a detached worktree at main's tip, at $KROOT-wt-<name>, 10 days idle.
adddet() {
  git -C "$REPO" worktree add -q --detach "$KROOT-wt-$1" main >/dev/null 2>&1 || setup_fail "worktree add --detach $1"
  wtage "$KROOT-wt-$1" 10
}
# wtage <worktree> <days>: that worktree's own HEAD and index modification times.
wtage() {
  local g; g=$(git -C "$1" rev-parse --absolute-git-dir) || setup_fail "git dir of $1"
  touch -d "@$(( NOW - $2 * DAY ))" "$g/HEAD" "$g/index" || setup_fail "touch in $g"
}
# in_kit <cmd...>: out and rc of a command run from the kit root, stdin from /dev/null.
in_kit() { out=$(cd "$KROOT" && "$@" </dev/null 2>&1); rc=$?; if (( SHOW )); then printf '\n$ %s\n%s\n' "$*" "$out"; fi; return 0; }
# gen <file>: kit-info tidy --no-sessions --script from the kit root into <file>; out is the script.
gen() {
  (cd "$KROOT" && "$KI" tidy --no-sessions --script </dev/null) > "$1" 2>"$1.err"; rc=$?
  out=$(cat "$1")
  if (( SHOW )); then printf '\n$ kit-info tidy --script\n%s\n%s\n' "$out" "$(cat "$1.err")"; fi
}
# run <file>: runs the script from the repo; out is stdout and stderr, rc the exit.
run() { out=$(cd "$REPO" && bash "$1" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ bash %s\n%s\n(exit %s)\n' "$1" "$out" "$rc"; fi; }
# late <worktree>: a commit made in it after the listing; LATE is its sha.
late() {
  git -C "$1" commit -q --allow-empty -m "synthetic late commit" || setup_fail "late commit in $1"
  LATE=$(git -C "$1" rev-parse HEAD) || setup_fail "late sha in $1"
}
wt_listed() { git -C "$REPO" worktree list --porcelain | grep -cxF "worktree $1"; }
# rec_head <path>: the HEAD git records for that worktree, or nothing.
rec_head() { git -C "$REPO" worktree list --porcelain | awk -v w="worktree $1" '$0 == w { f = 1; next } f && /^HEAD / { print $2; exit } /^worktree / { f = 0 }'; }
# addpar <name>: a detached worktree at main's tip, at $WORK/par-$MOCK-<name>/wt (its own parent), 10 days idle.
addpar() {
  mkdir -p "$WORK/par-$MOCK-$1" || setup_fail "parent of $1"
  git -C "$REPO" worktree add -q --detach "$WORK/par-$MOCK-$1/wt" main >/dev/null 2>&1 || setup_fail "worktree add --detach $1"
  wtage "$WORK/par-$MOCK-$1/wt" 10
}

for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK/kit"; cp -R "$CORE/tests/mocks/$MOCK/kit/." "$WORK/kits/$MOCK/kit/" || exit 2
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"

  # ---- moved, then deleted: the recorded HEAD stops the script ----------------------------------------------------
  L="$MOCK moved, then deleted"
  mkkit md; adddet d
  P="$KROOT-wt-d"
  gen "$WORK/$MOCK-md.sh"
  eq "$L: the script prints, exit 0" "$rc" 0
  hasF "$L: the script's line is rm_worktree with the listed HEAD" "rm_worktree $(q "$REPO") $(q "$P") $MAIN_SHA"
  late "$P"
  rm -rf "$P"
  run "$WORK/$MOCK-md.sh"
  eq "$L: the script stops (exit 1)" "$rc" 1
  hasF "$L: the STOP line names the worktree and both commits" "STOP: worktree $P in $REPO moved from $MAIN_SHA to $LATE"
  hasntF "$L: it never says already gone" "already gone"
  hasntF "$L: Done. never prints" "Done."
  eq "$L: git still records the late commit" "$(rec_head "$P")" "$LATE"

  # ---- unsearchable: the worktree is there, its parent can't be searched -------------------------------------------
  L="$MOCK unsearchable"
  if (( EUID == 0 )); then
    echo "# $L: skipped (root ignores the directory mode)"
  else
    mkkit us; addpar us
    P="$WORK/par-$MOCK-us/wt"
    gen "$WORK/$MOCK-us.sh"
    eq "$L: the script prints, exit 0" "$rc" 0
    hasF "$L: the script removes it with rm_worktree" "rm_worktree $(q "$REPO") $(q "$P") $MAIN_SHA"
    late "$P"
    chmod 000 "$WORK/par-$MOCK-us"
    run "$WORK/$MOCK-us.sh"
    chmod 755 "$WORK/par-$MOCK-us"
    eq "$L: the script stops (exit 1)" "$rc" 1
    hasF "$L: the STOP line names both commits" "moved from $MAIN_SHA to $LATE"
    eq "$L: the worktree is still listed" "$(wt_listed "$P")" 1
    eq "$L: its HEAD is still the late commit" "$(git -C "$P" rev-parse HEAD)" "$LATE"
  fi

  # ---- deleted, unmoved: already gone ------------------------------------------------------------------------------
  L="$MOCK deleted, unmoved"
  mkkit du; adddet u
  P="$KROOT-wt-u"
  gen "$WORK/$MOCK-du.sh"
  eq "$L: the script prints, exit 0" "$rc" 0
  rm -rf "$P"
  run "$WORK/$MOCK-du.sh"
  eq "$L: the script goes on (exit 0)" "$rc" 0
  hasF "$L: it says the worktree is already gone" "$P is already gone in $REPO"
  has "$L: it says Done. last" "Done\\.\$"
  eq "$L: the prune dropped its record" "$(wt_listed "$P")" 0

  # ---- deleted and pruned: no record left, already gone ------------------------------------------------------------
  L="$MOCK deleted and pruned"
  mkkit dp; adddet p
  P="$KROOT-wt-p"
  gen "$WORK/$MOCK-dp.sh"
  eq "$L: the script prints, exit 0" "$rc" 0
  rm -rf "$P"; git -C "$REPO" worktree prune || setup_fail "prune in $REPO"
  run "$WORK/$MOCK-dp.sh"
  eq "$L: the script goes on (exit 0)" "$rc" 0
  hasF "$L: it says the worktree is already gone" "$P is already gone in $REPO"
  has "$L: it says Done. last" "Done\\.\$"
done

finish
