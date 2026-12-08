#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-tidy T2 (tasks.md T1; R1-R6, R14, R17, R18; D-4 A; design §2, §3): kit-info tidy's listing, all with
# --no-sessions, on both mocks (each copied to $WORK/kits/<mock>/kit, KIT_ADAPTER pointing at the copy). The prefix is
# read from `kit-info get BRANCH_PREFIX` (ship/ on web, feature/ on workspace), never written as a literal.
# Each mock gets scratch kits under $WORK (web: one repo each; workspace: src/<repo> under a root holding the marker):
# - full: linked worktrees (under <repo>/.claude/worktrees/wtdir-*) stale and clean, fresh (HEAD old, index new: the
#   newer counts), dirty (four untracked files: the first three names, then ...), locked with a reason, prunable,
#   detached, and on an unmerged non-prefix branch (listed because a linked worktree has it out); branches worktree-*
#   held by the base, by refs/remotes/origin/<base> only, by a <prefix> branch, and unmerged; <prefix>merged held by
#   the base; a stack <prefix>stacklow inside <prefix>stackhigh, which under D-4 A is `kept: unmerged`; a fresh
#   branch held by the base; a user branch (topic-userwork) that must not be listed. Each row's fields and verdict,
#   the summary's counts (b and c exact; w is 5 or 6, since a prunable worktree's age may read `?`), and c equal to
#   the rows that end in `clean up`. In the workspace a second repo (pkg-two) gets its own section, after the first.
# - run from inside the linked worktree wtdir-stale, that row is `kept: this checkout` and its branch is kept.
# - small: the summary in both forms, exactly: --days 7 (default) and 10 give "6 stale: 2 worktrees, 4 branches,
#   0 sessions; 5 to clean up: ...", --days 0 gives "8 stale: 3 worktrees, 5 branches, 0 sessions; 7 to clean up:
#   ...", --days 11 and 3650 give "Nothing stale.".
# - --days -1, x, 3651, a missing value, and an unknown flag exit 2 with a usage line, before any read: also from
#   outside any kit root (no not-inside refusal), and inside one (no listing).
# - outside a kit root tidy refuses as kit-info repos does (exit 2, "not inside a kit-enabled repo or workspace").
# - workspace: a repo whose .git is mode 000 makes tidy exit 1, naming it ("cannot read", "the script leaves it
#   out"), and the other repo still lists. The mode is restored before the test ends (and by an EXIT trap).
# - kit-info --help holds "kit-info tidy [--days <n>] [--no-sessions] [--script]".
# - a recording claude stub first on PATH is never called (every run passes --no-sessions).
# Formatting assumptions (the spec fixes the tokens, not whole lines; the implementer builds to these):
#   1. One line per entry (worktree or branch). It ends with its verdict: `clean up`, or `kept: ` and its reasons
#      (a lone reason as `kept: <reason>` at the very end; several in any order and with any separator after kept:).
#   2. A worktree row holds its directory name (wtdir-*, path absolute or relative), its branch or `(detached)`, the
#      dirty names, the lock reason, and `prunable`. A branch row holds the branch name and no worktree path.
#   3. An age prints as `<n>d` or `<n> day(s)`; a holder by its name (main, origin/main, <prefix>stackhigh).
#   4. Each repo's section starts with a header line naming the repo and its base (main), and holds no wtdir- path.
#   5. The summary line is stdout's last line, in R5's exact words ("<s> sessions" is 0 with --no-sessions).
#   6. An unreadable repo prints design's "cannot read: <why>; the script leaves it out" and its name somewhere.
#   7. A usage error prints a line holding "usage" (any case) and "tidy", on stdout or stderr.
# Clock: KIT_TIDY_NOW (epoch seconds); worktree ages by touch -d @<epoch> on the per-worktree HEAD and index, branch
# ages by GIT_COMMITTER_DATE. Synthetic data only, every tree built under $WORK. Needs no git history of this repo.
# SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG BASE_BRANCH_FALLBACKS
KI="$CORE/bin/kit-info"
NOW=1790000000 DAY=86400
export KIT_TIDY_NOW=$NOW
cd "$WORK" || exit 2

# A recording claude stub: tidy --no-sessions must never call it (and the suite must never reach a real claude).
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\nexit 1\n' "$WORK/claude-calls" > "$WORK/bin/claude"
chmod +x "$WORK/bin/claude"

BAD_GIT=""  # a .git made unreadable; the trap gives its mode back however the test ends
restore_bad() { [[ -z "$BAD_GIT" ]] || chmod 755 "$BAD_GIT" 2>/dev/null; BAD_GIT=""; }
trap restore_bad EXIT

# ---- Helpers --------------------------------------------------------------------------------------------------------
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
setup_fail() { out="${2:-}"; bad "setup: $1"; finish; exit 1; }
at() { printf '@%s +0000' "$(( NOW - $1 * DAY ))"; }  # at <days ago>: a git date
# mkc <repo> <parent> <days ago> <label>: a commit with <parent>'s tree, dated <days ago>; prints its sha.
mkc() {
  GIT_COMMITTER_DATE=$(at "$3") GIT_AUTHOR_DATE=$(at "$3") git -C "$1" commit-tree "$2^{tree}" -p "$2" -m "$4" \
    || setup_fail "commit $4 in $1"
}
# mkrepo <dir> [web]: a repo on main with one commit 30 days old; with web, it commits the web mock's marker too.
mkrepo() {
  mkdir -p "$1"; git init -q -b main "$1" || setup_fail "git init $1"
  printf '# synthetic\n' > "$1/README.md"
  if [[ "${2:-}" == web ]]; then mkdir -p "$1/.kit"; printf 'BASE_BRANCH=main\n' > "$1/.kit/mock.conf"; fi
  git -C "$1" add -A
  GIT_COMMITTER_DATE=$(at 30) GIT_AUTHOR_DATE=$(at 30) git -C "$1" commit -qm init || setup_fail "first commit in $1"
}
br() { git -C "$1" branch -- "$2" "$3" || setup_fail "branch $2 in $1"; }  # br <repo> <name> <sha>
# wtadd <repo> <name> <branch | --detach sha>: a linked worktree at <repo>/.claude/worktrees/wtdir-<name>.
wtadd() {
  local r=$1 n=$2; shift 2
  git -C "$r" worktree add -q "$r/.claude/worktrees/wtdir-$n" "$@" >/dev/null 2>&1 || setup_fail "worktree add $n in $r"
}
# wtage <repo> <name> <HEAD days ago> [<index days ago>]: the per-worktree HEAD's and index's modification times.
wtage() {
  local g; g=$(git -C "$1/.claude/worktrees/wtdir-$2" rev-parse --absolute-git-dir) || setup_fail "git dir of $2"
  [[ -f "$g/HEAD" && -f "$g/index" ]] || setup_fail "no HEAD or index in $g"
  touch -d "@$(( NOW - $3 * DAY ))" "$g/HEAD"; touch -d "@$(( NOW - ${4:-$3} * DAY ))" "$g/index"
}

# build_full <repo> <prefix>: main is init (30d) -> c1 (10d) -> c1b (9d) -> cfresh (1d); every other commit has c1's
# tree, so nothing is dirty but what the test makes dirty.
build_full() {
  local r=$1 p=$2 i0 c1 c1b cf c2 c3 c4 c5 c6 c7 c8 b
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  c1=$(mkc "$r" "$i0" 10 c1); c1b=$(mkc "$r" "$c1" 9 c1b); cf=$(mkc "$r" "$c1b" 1 cfresh)
  git -C "$r" update-ref refs/heads/main "$cf" || setup_fail "main in $r"
  br "$r" worktree-heldbase "$c1"
  br "$r" "${p}merged" "$c1b"
  br "$r" worktree-freshheld "$cf"
  c2=$(mkc "$r" "$c1" 10 remote-only); br "$r" worktree-heldremote "$c2"
  git -C "$r" update-ref refs/remotes/origin/main "$c2" || setup_fail "origin/main in $r"
  c3=$(mkc "$r" "$c1" 10 under-stack); br "$r" worktree-heldpfx "$c3"
  c4=$(mkc "$r" "$c3" 10 stack-low); br "$r" "${p}stacklow" "$c4"
  c5=$(mkc "$r" "$c4" 10 stack-high); br "$r" "${p}stackhigh" "$c5"
  c6=$(mkc "$r" "$c1" 10 unmerged); br "$r" worktree-unmerged "$c6"
  c7=$(mkc "$r" "$c1" 10 in-worktree); br "$r" topic-inwt "$c7"
  c8=$(mkc "$r" "$c1" 10 user-work); br "$r" topic-userwork "$c8"
  for b in wtstale wtfresh wtdirty wtlocked wtprune; do br "$r" "worktree-$b" "$c1"; done
  wtadd "$r" stale worktree-wtstale
  wtadd "$r" fresh worktree-wtfresh
  wtadd "$r" dirty worktree-wtdirty
  wtadd "$r" locked worktree-wtlocked
  wtadd "$r" prunable worktree-wtprune
  wtadd "$r" detached --detach "$c1"
  wtadd "$r" unmerged topic-inwt
  for b in d1 d2 d3 d4; do printf 'synthetic\n' > "$r/.claude/worktrees/wtdir-dirty/$b.txt"; done
  git -C "$r" worktree lock --reason "synthetic lock reason" "$r/.claude/worktrees/wtdir-locked" \
    || setup_fail "worktree lock in $r"
  for b in stale dirty locked prunable detached unmerged; do wtage "$r" "$b" 10; done
  wtage "$r" fresh 10 1
  rm -rf "$r/.claude/worktrees/wtdir-prunable"
  sane_full "$r" "$p"
}
# sane_full <repo> <prefix>: the fixture is what the cases say, checked with git before tidy runs (a setup failure
# otherwise, so a wrong fixture can't pass quietly).
anc() { git -C "$1" merge-base --is-ancestor "$2" "$3"; }  # anc <repo> <a> <b>: a is in b's history
sane_full() {
  local r=$1 p=$2 wl st g b
  for b in worktree-heldbase "${p}merged" worktree-freshheld; do
    anc "$r" "$b" main || setup_fail "$b is in main"
  done
  if anc "$r" worktree-heldremote main || ! anc "$r" worktree-heldremote origin/main; then
    setup_fail "worktree-heldremote only in origin/main"
  fi
  for b in worktree-heldpfx "${p}stacklow" worktree-unmerged topic-inwt topic-userwork "${p}stackhigh"; do
    if anc "$r" "$b" main || anc "$r" "$b" origin/main; then setup_fail "$b in neither main nor origin/main"; fi
  done
  for b in worktree-heldpfx "${p}stacklow"; do
    anc "$r" "$b" "${p}stackhigh" || setup_fail "$b in ${p}stackhigh"
  done
  wl=$(git -C "$r" worktree list --porcelain) || setup_fail "worktree list in $r"
  eq "setup $r: 8 worktrees listed" "$(grep -c '^worktree ' <<<"$wl")" 8
  eq "setup $r: one prunable" "$(grep -c '^prunable' <<<"$wl")" 1
  eq "setup $r: one locked, with its reason" "$(grep -c '^locked synthetic lock reason$' <<<"$wl")" 1
  eq "setup $r: one detached" "$(grep -c '^detached$' <<<"$wl")" 1
  st=$(git -C "$r/.claude/worktrees/wtdir-dirty" status --porcelain --untracked-files=all) || setup_fail "status of wtdir-dirty"
  eq "setup $r: wtdir-dirty holds d1..d4 untracked" "$(tr '\n' ' ' <<<"$st")" "?? d1.txt ?? d2.txt ?? d3.txt ?? d4.txt "
  st=$(git -C "$r/.claude/worktrees/wtdir-stale" status --porcelain --untracked-files=all) || setup_fail "status of wtdir-stale"
  eq "setup $r: wtdir-stale is clean" "$st" ""
  g=$(git -C "$r/.claude/worktrees/wtdir-fresh" rev-parse --absolute-git-dir) || setup_fail "git dir of wtdir-fresh"
  eq "setup $r: wtdir-fresh's HEAD is 10 days old" "$(stat -c %Y "$g/HEAD")" "$(( NOW - 10 * DAY ))"
  eq "setup $r: wtdir-fresh's index is 1 day old" "$(stat -c %Y "$g/index")" "$(( NOW - DAY ))"
  eq "setup $r: worktree-heldbase's tip is 10 days old" "$(git -C "$r" log -1 --format=%ct worktree-heldbase)" "$(( NOW - 10 * DAY ))"
}
# build_small <repo>: worktrees a and e stale (10d) on branches at a 10-day commit in main, b fresh (1d) on main's
# 1-day tip; branch c held and stale with no worktree; branch d unmerged and stale.
build_small() {
  local r=$1 i0 cold cnew cd
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  cold=$(mkc "$r" "$i0" 10 cold); cnew=$(mkc "$r" "$cold" 1 cnew)
  git -C "$r" update-ref refs/heads/main "$cnew" || setup_fail "main in $r"
  br "$r" worktree-a "$cold"; br "$r" worktree-e "$cold"; br "$r" worktree-b "$cnew"; br "$r" worktree-c "$cold"
  cd=$(mkc "$r" "$cold" 10 dd); br "$r" worktree-d "$cd"
  wtadd "$r" a worktree-a; wtadd "$r" e worktree-e; wtadd "$r" b worktree-b
  wtage "$r" a 10; wtage "$r" e 10; wtage "$r" b 1
}
# build_one <repo> <branch>: one stale branch held by the base (main's 10-day tip), no worktree.
build_one() {
  local r=$1 i0 c
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  c=$(mkc "$r" "$i0" 10 one); git -C "$r" update-ref refs/heads/main "$c" || setup_fail "main in $r"
  br "$r" "$2" "$c"
}

# tidy_in <dir> [args...]: kit-info tidy --no-sessions run in <dir>. OUT is stdout, ERR stderr, out both, rc the exit.
tidy_in() {
  local d=$1; shift
  OUT=$(cd "$d" && "$KI" tidy --no-sessions "$@" 2>"$WORK/tidy.err"); rc=$?
  ERR=$(cat "$WORK/tidy.err"); out=$OUT${ERR:+$'\n'$ERR}
  if (( SHOW )); then printf '\n$ (in %s) kit-info tidy --no-sessions %s\n%s\n' "$d" "$*" "$out"; fi
}
# row_of <wt|br> <name>: ROW is the one line of OUT for that worktree (wtdir-<name>) or branch (the line whose first
# field is <name>, with no wtdir- path), trailing blanks dropped. Not exactly one such line is a failure, and ROW is "".
row_of() {
  local lines n
  if [[ $1 == wt ]]; then lines=$(N="wtdir-$2" awk 'index($0, ENVIRON["N"])' <<<"$OUT")
  else lines=$(N="$2" awk '$1 == ENVIRON["N"] && !index($0, "wtdir-")' <<<"$OUT"); fi
  if [[ -z "$lines" ]]; then n=0; else n=$(wc -l <<<"$lines"); n=${n// /}; fi
  ROW=""
  if (( n == 1 )); then ROW=$(sed -E 's/[[:space:]]+$//' <<<"$lines"); return 0; fi
  out="$OUT"; bad "$LBL: one row for $1 $2 (found $n)"; return 1
}
# chk <wt|br> <name> <check>...: each check on that row. +ERE must match, -ERE must not, =text must be in it.
chk() {
  local k=$1 n=$2 c; shift 2
  row_of "$k" "$n" || return 0
  for c in "$@"; do
    case $c in
      +*) if grep -qE -- "${c#+}" <<<"$ROW"; then ok; else out="row: $ROW"; bad "$LBL: $k $n's row matches /${c#+}/"; fi ;;
      -*) if grep -qE -- "${c#-}" <<<"$ROW"; then out="row: $ROW"; bad "$LBL: $k $n's row must not match /${c#-}/"; else ok; fi ;;
      =*) if grep -qF -- "${c#=}" <<<"$ROW"; then ok; else out="row: $ROW"; bad "$LBL: $k $n's row holds '${c#=}'"; fi ;;
    esac
  done
}
tok() { printf '(^|[^A-Za-z0-9/_.-])%s([^A-Za-z0-9/_.-]|$)' "$1"; }  # tok <name>: the name as a whole token
age() { printf '(^|[^0-9A-Za-z])%s ?d(ays?)?([^A-Za-z]|$)' "$1"; }    # age <n>: "<n>d" or "<n> day(s)"
CLEAN='+clean up$' NOTCLEAN='-clean up'
kept_only() { printf '+kept: %s$' "$1"; }
# summary <label>: stdout's last line in R5's second form; sets S_N S_W S_B S_S S_C, or fails and returns 1.
SUMMARY_RE='^([0-9]+) stale: ([0-9]+) worktrees, ([0-9]+) branches, ([0-9]+) sessions; ([0-9]+) to clean up: kit-info tidy --script prints the script\.$'
summary() {
  local last; last=$(tail -n 1 <<<"$OUT")
  if [[ "$last" =~ $SUMMARY_RE ]]; then
    S_N=${BASH_REMATCH[1]} S_W=${BASH_REMATCH[2]} S_B=${BASH_REMATCH[3]} S_S=${BASH_REMATCH[4]} S_C=${BASH_REMATCH[5]}; ok; return 0
  fi
  out="last line: $last"; bad "$1: stdout ends with R5's summary line"; return 1
}
# hdr_line <name>: the number of the first line holding <name> and the token main, with no wtdir- path (0: none).
hdr_line() {
  local l; l=$(N="$1" RE="$(tok main)" awk 'index($0, ENVIRON["N"]) && $0 ~ ENVIRON["RE"] && !index($0, "wtdir-") { print NR; exit }' <<<"$OUT")
  printf '%s' "${l:-0}"
}
# br_line <name>: the number of the branch row's line (0: none).
br_line() {
  local l; l=$(N="$1" awk 'index($0, ENVIRON["N"]) && !index($0, "wtdir-") { print NR; exit }' <<<"$OUT")
  printf '%s' "${l:-0}"
}

# full_rows <label> <prefix>: every row of the full fixture, run from the main checkout.
full_rows() {
  local p=$2 M; LBL=$1; M=$(tok main)
  # Worktrees.
  chk wt stale =worktree-wtstale "+$(age 10)" "+$M" "$CLEAN"
  chk wt fresh =worktree-wtfresh "+$(age 1)" "$(kept_only fresh)"
  chk wt dirty =worktree-wtdirty =d1.txt =d2.txt =d3.txt =... -d4.txt "+$(age 10)" '+kept:.*dirty' "$NOTCLEAN"
  chk wt locked =worktree-wtlocked "=synthetic lock reason" '+kept:.*locked' "$NOTCLEAN"
  chk wt prunable =worktree-wtprune =prunable "$CLEAN"
  chk wt detached '=(detached)' "+$(age 10)" "+$M" "$CLEAN"
  chk wt unmerged =topic-inwt "+$(age 10)" '+kept:.*unmerged' "$NOTCLEAN"
  # Branches: held by the base, by origin/<base>, by a prefix branch (the first by name), and by nothing.
  chk br worktree-heldbase "+$(age 10)" "+$M" "$CLEAN"
  chk br worktree-heldremote "+$(age 10)" "+$(tok origin/main)" "$CLEAN"
  chk br worktree-heldpfx "+$(age 10)" "+$(tok "${p}stackhigh")" "$CLEAN"
  chk br worktree-unmerged "+$(age 10)" "$(kept_only unmerged)"
  chk br "${p}merged" "+$(age 9)" "+$M" "$CLEAN"
  # D-4 A: a prefix branch only another prefix branch holds is unmerged, and kept.
  chk br "${p}stacklow" "+$(age 10)" "$(kept_only unmerged)" "-$(tok "${p}stackhigh")"
  chk br "${p}stackhigh" "+$(age 10)" "$(kept_only unmerged)"
  chk br worktree-freshheld "+$(age 1)" "+$M" "$(kept_only fresh)"
  # Branches checked out in linked worktrees: kept while their worktree is.
  chk br worktree-wtstale "+$(age 10)" "$CLEAN"
  chk br worktree-wtprune "+$(age 10)" "$CLEAN"
  chk br worktree-wtfresh "$(kept_only 'checked out in a kept worktree')"
  chk br worktree-wtdirty "$(kept_only 'checked out in a kept worktree')"
  chk br worktree-wtlocked "$(kept_only 'checked out in a kept worktree')"
  chk br topic-inwt '+kept:.*unmerged' '+kept:.*checked out in a kept worktree' "$NOTCLEAN"
  # Never listed: the user's own branch; never the main checkout (one row a linked worktree, seven in all).
  hasntF "$LBL: the user branch topic-userwork isn't listed" topic-userwork
  local n; n=$(grep -cF 'wtdir-' <<<"$OUT"); eq "$LBL: one row per linked worktree, seven in all" "$n" 7
}

# ---- Per mock -------------------------------------------------------------------------------------------------------
for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK/kit"; cp -R "$CORE/tests/mocks/$MOCK/kit/." "$WORK/kits/$MOCK/kit/"
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"
  PFX=$("$KI" get BRANCH_PREFIX) || PFX=""
  [[ -n "$PFX" ]] || setup_fail "$MOCK: kit-info get BRANCH_PREFIX printed nothing"

  # The kits: full (FULL_RUN is where tidy runs, FULL the repo holding the fixture), small (SMALL_RUN), and in the
  # workspace a second repo next to each fixture.
  if [[ $MOCK == web ]]; then
    FULL="$WORK/web-full"; mkrepo "$FULL" web; FULL_RUN=$FULL; FULL_NAME=web-full
    SMALL="$WORK/web-small"; mkrepo "$SMALL" web; SMALL_RUN=$SMALL
  else
    FULL_RUN="$WORK/ws-full"; mkdir -p "$FULL_RUN/.wskit"; printf 'BASE_BRANCH=main\n' > "$FULL_RUN/.wskit/kit.conf"
    FULL="$FULL_RUN/src/pkg-full"; mkrepo "$FULL"; FULL_NAME=pkg-full
    mkrepo "$FULL_RUN/src/pkg-two"; build_one "$FULL_RUN/src/pkg-two" worktree-two
    SMALL_RUN="$WORK/ws-small"; mkdir -p "$SMALL_RUN/.wskit"; printf 'BASE_BRANCH=main\n' > "$SMALL_RUN/.wskit/kit.conf"
    SMALL="$SMALL_RUN/src/pkg-small"; mkrepo "$SMALL"; mkrepo "$SMALL_RUN/src/pkg-empty"
  fi
  build_full "$FULL" "$PFX"
  build_small "$SMALL"

  # -- The full fixture, from the main checkout (R1-R5, D-4 A) --
  tidy_in "$FULL_RUN"
  code "$MOCK full: tidy exits 0" 0
  full_rows "$MOCK full" "$PFX"
  LBL="$MOCK full"
  H=$(hdr_line "$FULL_NAME"); if (( H > 0 )); then ok; else out=$OUT; bad "$LBL: a header line names $FULL_NAME and its base main"; fi
  if summary "$LBL"; then
    if [[ $MOCK == web ]]; then eq "$LBL: 13 stale branches" "$S_B" 13; eq "$LBL: 9 to clean up" "$S_C" 9
    else eq "$LBL: 14 stale branches (pkg-two's too)" "$S_B" 14; eq "$LBL: 10 to clean up (pkg-two's too)" "$S_C" 10; fi
    if (( S_W == 5 || S_W == 6 )); then ok; else out="w=$S_W"; bad "$LBL: 5 stale worktrees (6 if the prunable one has an age)"; fi
    eq "$LBL: no sessions counted under --no-sessions" "$S_S" 0
    eq "$LBL: <n> is worktrees + branches + sessions" "$S_N" "$(( S_W + S_B + S_S ))"
    n=$(grep -cE 'clean up[[:space:]]*$' <<<"$OUT"); eq "$LBL: <c> counts the rows that end in clean up" "$S_C" "$n"
  fi
  if [[ $MOCK == workspace ]]; then
    # R14: each repo has its own section, in order, with its own rows.
    H1=$(hdr_line pkg-full); H2=$(hdr_line pkg-two); B1=$(br_line worktree-heldbase); B2=$(br_line worktree-two)
    if (( H1 > 0 && H2 > 0 && H1 < B1 && B1 < H2 && H2 < B2 )); then ok
    else out=$OUT; bad "$LBL: pkg-full's header, its rows, pkg-two's header, its row (lines $H1 $B1 $H2 $B2)"; fi
    chk br worktree-two "+$(age 10)" "+$(tok main)" "$CLEAN"
  fi

  # -- Run from inside a linked worktree: that one is this checkout --
  tidy_in "$FULL/.claude/worktrees/wtdir-stale"
  LBL="$MOCK in wtdir-stale"
  code "$LBL: tidy exits 0" 0
  chk wt stale "$(kept_only 'this checkout')"
  chk br worktree-wtstale '+kept:' "$NOTCLEAN"
  chk br worktree-heldbase "$CLEAN"
  chk wt detached "$CLEAN"

  # -- The summary in both forms, and --days (R3, R5) --
  FORM_7="6 stale: 2 worktrees, 4 branches, 0 sessions; 5 to clean up: kit-info tidy --script prints the script."
  FORM_0="8 stale: 3 worktrees, 5 branches, 0 sessions; 7 to clean up: kit-info tidy --script prints the script."
  tidy_in "$SMALL_RUN"
  LBL="$MOCK small"; code "$LBL: tidy exits 0" 0
  eq "$LBL: the summary at the default 7 days" "$(tail -n 1 <<<"$OUT")" "$FORM_7"
  chk wt a "+$(age 10)" "$CLEAN"; chk wt e "$CLEAN"; chk wt b "$(kept_only fresh)"
  chk br worktree-c "$CLEAN"; chk br worktree-d "$(kept_only unmerged)"
  if [[ $MOCK == workspace ]]; then
    H=$(hdr_line pkg-empty); if (( H > 0 )); then ok; else out=$OUT; bad "$LBL: pkg-empty has its own header, with no entries"; fi
  fi
  tidy_in "$SMALL_RUN" --days 10
  code "$MOCK --days 10: exits 0" 0
  eq "$MOCK --days 10: an age of exactly 10 days is stale" "$(tail -n 1 <<<"$OUT")" "$FORM_7"
  tidy_in "$SMALL_RUN" --days 0
  code "$MOCK --days 0: accepted" 0
  eq "$MOCK --days 0: everything is stale" "$(tail -n 1 <<<"$OUT")" "$FORM_0"
  LBL="$MOCK --days 0"; chk wt b "$CLEAN"; chk br worktree-b "$CLEAN"
  tidy_in "$SMALL_RUN" --days 11
  code "$MOCK --days 11: exits 0" 0
  eq "$MOCK --days 11: Nothing stale." "$(tail -n 1 <<<"$OUT")" "Nothing stale."
  tidy_in "$SMALL_RUN" --days 3650
  code "$MOCK --days 3650: accepted" 0
  eq "$MOCK --days 3650: Nothing stale." "$(tail -n 1 <<<"$OUT")" "Nothing stale."
  LBL="$MOCK --days 3650"; chk wt a "$(kept_only fresh)"; chk br worktree-c "$(kept_only fresh)"

  # -- Usage errors exit 2 before any read (R3, R6) --
  mkdir -p "$WORK/plain-$MOCK"
  for args in "--days -1" "--days x" "--days 3651" "--days" "--bogus"; do
    read -ra A <<<"$args"
    tidy_in "$SMALL_RUN" "${A[@]}"
    code "$MOCK tidy $args (in a kit): exit 2" 2
    has "$MOCK tidy $args (in a kit): a usage line" '[Uu][Ss][Aa][Gg][Ee].*tidy'
    hasntF "$MOCK tidy $args (in a kit): no listing" worktree-
    hasnt "$MOCK tidy $args (in a kit): no summary" '^(Nothing stale\.|[0-9]+ stale: )'
    tidy_in "$WORK/plain-$MOCK" "${A[@]}"
    code "$MOCK tidy $args (outside any kit root): exit 2" 2
    has "$MOCK tidy $args (outside any kit root): a usage line" '[Uu][Ss][Aa][Gg][Ee].*tidy'
    hasntF "$MOCK tidy $args (outside any kit root): the usage error comes before the root lookup" "not inside"
  done

  # -- Outside a kit root: refuses as kit-info repos does (R6) --
  NOKIT="$WORK/nokit-$MOCK"; mkrepo "$NOKIT"
  for d in "$WORK/plain-$MOCK" "$NOKIT"; do
    REP=$(cd "$d" && "$KI" repos 2>&1); RRC=$?
    tidy_in "$d"
    code "$MOCK tidy in ${d##*/}: exit 2" 2
    eq "$MOCK kit-info repos in ${d##*/} refuses too (the reference)" "$RRC" 2
    hasF "$MOCK tidy in ${d##*/}: refuses as kit-info repos does" "not inside a kit-enabled repo or workspace"
    if grep -qF "not inside a kit-enabled repo or workspace" <<<"$REP"; then ok; else out=$REP; bad "$MOCK kit-info repos' refusal holds the same words"; fi
  done
done

# ---- Workspace: a repo whose .git can't be read (R6) ----------------------------------------------------------------
export KIT_ADAPTER="$WORK/kits/workspace/kit/adapter.conf"
WSB="$WORK/ws-bad"; mkdir -p "$WSB/.wskit"; printf 'BASE_BRANCH=main\n' > "$WSB/.wskit/kit.conf"
mkrepo "$WSB/src/pkg-bad"; build_one "$WSB/src/pkg-bad" worktree-inbad
mkrepo "$WSB/src/pkg-ok"; build_one "$WSB/src/pkg-ok" worktree-ok
BAD_GIT="$WSB/src/pkg-bad/.git"
chmod 000 "$BAD_GIT"
if [[ -r "$BAD_GIT" ]]; then
  echo "# SKIP unreadable repo: chmod 000 leaves $BAD_GIT readable here (root?)"
else
  tidy_in "$WSB"
  LBL="workspace unreadable repo"
  code "$LBL: tidy exits 1" 1
  hasF "$LBL: names the repo" pkg-bad
  hasF "$LBL: says it can't read it" "cannot read"
  hasF "$LBL: says the script leaves it out" "the script leaves it out"
  hasntF "$LBL: lists nothing from it" worktree-inbad
  H=$(hdr_line pkg-ok); if (( H > 0 )); then ok; else bad "$LBL: the other repo still has its section"; fi
  chk br worktree-ok "+$(age 10)" "+$(tok main)" "$CLEAN"
fi
restore_bad

# ---- kit-info --help (R17) -------------------------------------------------------------------------------------------
run "$KI" --help
code "kit-info --help exits 0" 0
hasF "kit-info --help lists tidy with its three flags" "kit-info tidy [--days <n>] [--no-sessions] [--script]"

# ---- --no-sessions never reaches claude -----------------------------------------------------------------------------
if [[ -s "$WORK/claude-calls" ]]; then out=$(cat "$WORK/claude-calls"); bad "claude was called under --no-sessions"; else ok; fi

finish
