#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-7-0-tidy D-6 A (review-s2c.md finding 2): `kit-info tidy --script` removes a worktree with
# `rm_worktree <repo> <path> <sha>`, which removes it only while its HEAD is still the commit the listing saw. Scratch
# kits and repos live under $WORK only; the generated script runs only there. Both mocks per case. No git history of
# this repo is needed. A fixed clock (KIT_TIDY_NOW) and `touch -d @<epoch>` give the ages.
# - detached: a stale, held, clean detached worktree is listed `clean up`; the script's line for it is
#   `rm_worktree <repo> <path> <HEAD sha>` with the function defined. A commit made in it after the listing stops the
#   script (exit 1) with a STOP line naming the worktree and both commits; the worktree, its new commit and the branch
#   listed after it stay, and Done. never prints.
# - branch: the same for a worktree on a branch: a commit after the listing stops the script at its rm_worktree; the
#   worktree and its branch stay.
# - unchanged: with no commit after the listing, the script removes the worktree, deletes its branch and ends Done.
# - gone: a worktree directory deleted after the listing is "already gone": the script goes on, prunes, ends Done.
# - none: a script that removes no worktree neither defines rm_worktree nor says `worktree remove`.
# Synthetic data only. SHOW=1 prints each command's output.
set -uo pipefail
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

for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK/kit"; cp -R "$CORE/tests/mocks/$MOCK/kit/." "$WORK/kits/$MOCK/kit/" || exit 2
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"

  # ---- detached: a commit after the listing stops the script ------------------------------------------------------
  L="$MOCK detached"
  mkkit det; adddet d; addwt z
  P="$KROOT-wt-d"
  in_kit "$KI" tidy --no-sessions
  has "$L: the detached worktree lists clean up" "wt-d .*clean up"
  gen "$WORK/$MOCK-det.sh"
  eq "$L: the script prints, exit 0" "$rc" 0
  hasF "$L: the script's line is rm_worktree with the listed HEAD" "rm_worktree $(q "$REPO") $(q "$P") $MAIN_SHA"
  has "$L: rm_worktree is defined" "^rm_worktree\\(\\) \\{"
  hasntF "$L: no bare worktree remove line" "git -C $(q "$REPO") worktree remove"
  late "$P"
  run "$WORK/$MOCK-det.sh"
  eq "$L: the script stops (exit 1)" "$rc" 1
  hasF "$L: the STOP line names the worktree and both commits" "STOP: worktree $P in $REPO moved from $MAIN_SHA to $LATE"
  hasntF "$L: Done. never prints" "Done."
  [[ -d "$P" ]] && ok || { out=""; bad "$L: the worktree stays"; }
  eq "$L: the worktree is still listed" "$(wt_listed "$P")" 1
  eq "$L: its new commit is still its HEAD" "$(git -C "$P" rev-parse HEAD)" "$LATE"
  git -C "$REPO" rev-parse --verify -q refs/heads/worktree-z >/dev/null && ok || { out=""; bad "$L: the branch listed after it stays"; }

  # ---- branch: a commit after the listing stops the script at its rm_worktree --------------------------------------
  L="$MOCK branch"
  mkkit br; addwt b
  P="$KROOT-wt-b"
  gen "$WORK/$MOCK-br.sh"
  eq "$L: the script prints, exit 0" "$rc" 0
  hasF "$L: the script's line is rm_worktree with the listed HEAD" "rm_worktree $(q "$REPO") $(q "$P") $MAIN_SHA"
  late "$P"
  run "$WORK/$MOCK-br.sh"
  eq "$L: the script stops (exit 1)" "$rc" 1
  hasF "$L: the STOP line names the worktree and both commits" "STOP: worktree $P in $REPO moved from $MAIN_SHA to $LATE"
  [[ -d "$P" ]] && ok || { out=""; bad "$L: the worktree stays"; }
  eq "$L: its branch keeps the new commit" "$(git -C "$REPO" rev-parse --verify -q refs/heads/worktree-b)" "$LATE"

  # ---- unchanged: the script removes the worktree and deletes its branch -------------------------------------------
  L="$MOCK unchanged"
  mkkit un; addwt u; adddet v
  gen "$WORK/$MOCK-un.sh"
  eq "$L: the script prints, exit 0" "$rc" 0
  run "$WORK/$MOCK-un.sh"
  eq "$L: the script runs to the end (exit 0)" "$rc" 0
  has "$L: it says Done. last" "Done\\.\$"
  [[ -e "$KROOT-wt-u" || -e "$KROOT-wt-v" ]] && { out=""; bad "$L: both worktrees are removed"; } || ok
  eq "$L: worktree-u is deleted" "$(git -C "$REPO" branch --list worktree-u)" ""
  eq "$L: only the main checkout is listed" "$(git -C "$REPO" worktree list --porcelain | grep -c '^worktree ')" 1

  # ---- gone: a worktree directory deleted after the listing ---------------------------------------------------------
  L="$MOCK gone"
  mkkit gn; adddet g
  P="$KROOT-wt-g"
  gen "$WORK/$MOCK-gn.sh"
  eq "$L: the script prints, exit 0" "$rc" 0
  rm -rf "$P"
  run "$WORK/$MOCK-gn.sh"
  eq "$L: the script goes on (exit 0)" "$rc" 0
  hasF "$L: it says the worktree is already gone" "$P is already gone in $REPO"
  has "$L: it says Done. last" "Done\\.\$"
  eq "$L: the prune dropped its record" "$(wt_listed "$P")" 0

  # ---- none: no worktree to remove, so no rm_worktree --------------------------------------------------------------
  L="$MOCK none"
  mkkit no
  git -C "$REPO" branch worktree-old main || setup_fail "branch worktree-old"
  gen "$WORK/$MOCK-no.sh"
  eq "$L: the script prints, exit 0" "$rc" 0
  hasF "$L: it deletes the stale branch" "del_branch $(q "$REPO") worktree-old $MAIN_SHA"
  hasntF "$L: rm_worktree isn't defined" "rm_worktree"
  hasntF "$L: it never says worktree remove" "worktree remove"
done

finish
