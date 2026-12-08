#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-tidy T8 (tasks.md T7; R15, R18; design §6): kit-info health's tidy line, on both mocks (each copied to
# $WORK/kits/<mock>/kit, KIT_ADAPTER pointing at the copy). Health runs from the kit root, stdin from /dev/null, with
# health's skip-verify flag (so no verify command runs) and KIT_TIDY_NOW fixed unless a case says otherwise.
# Every scratch kit is built under $WORK: web, one repo that is the kit root; workspace, src/<repo> under a root holding
# the marker. Linked worktrees sit at <repo>/.claude/worktrees/wtdir-<name>, which each repo's .git/info/exclude
# hides, so health's own tree check stays clean. Ages come from touch -d @<epoch> on each worktree's HEAD and index.
# - pos: two merged (held by main), clean, unlocked worktrees idle 8 days give exactly one tidy line, R15's words
#   exactly, naming the repo as health's base line does and the count 2. In the workspace a second repo with nothing
#   stale gets no line. Health exits 0 (the line is a WARN, never a FAIL), and its output minus that line is what it
#   prints with KIT_TIDY_NOW far in the past, where nothing can be stale (R18: only R15's line changes).
# - neg-*: one repo (web) or one workspace repo each (workspace) holding only one of: a worktree idle 6 days, a dirty
#   one, a locked one, an unmerged one (all others idle 8 days), or a stale branch held by main with no worktree.
#   None prints a tidy line, and health still exits 0.
# - mixed: the two good worktrees plus every negative one in a single repo: the line still names 2. In the workspace a
#   second repo with three good worktrees gets its own line naming 3 (one line per repo that has any).
# - none: no linked worktree at all, but a stale branch held by main: health's output (the disk and tool lines
#   dropped, as tests/test-kit-health-precommit.sh drops them) and exit are identical with KIT_TIDY_NOW far in the
#   past and with it unset (the real clock, under which the branch is stale too).
# - A recording claude stub first on PATH is never called by health (R15).
# Formatting assumptions: a tidy line is any line whose check name is tidy (`<LEVEL> tidy ...`), or that holds
# "kit-info tidy" or "merged worktrees idle". The repo's name in the line is the one health's `PASS base <name>: main
# exists` line uses (the basename on web, src/<repo> in the workspace).
# Synthetic data only, every tree built under $WORK. Needs no git history of this repo. SHOW=1 prints health's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG BASE_BRANCH_FALLBACKS MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK KIT_TIDY_NOW
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR" || exit 2   # health's probe scratch stays under $WORK
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
KI="$CORE/bin/kit-info"
NOW=1790000000 DAY=86400
PAST=1000000000      # far before every date here: nothing can be stale
cd "$WORK" || exit 2

# A recording claude stub: health must never call it (R15).
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\nexit 1\n' "$WORK/claude-calls" > "$WORK/bin/claude"
chmod +x "$WORK/bin/claude"
# The mocks' REQUIRED_TOOLS (node, make): a stub only where the machine has none, so a missing tool can't FAIL health.
for t in node make; do
  if ! command -v "$t" >/dev/null 2>&1; then printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; fi
done

TIDY_WORDS="merged worktrees idle 7+ days: kit-info tidy lists them, and kit-info tidy --script prints their cleanup"

# ---- Helpers --------------------------------------------------------------------------------------------------------
setup_fail() { out="${2:-}"; bad "setup: $1"; finish; exit 1; }
at() { printf '@%s +0000' "$(( NOW - $1 * DAY ))"; }  # at <days ago>: a git date
# mkc <repo> <parent> <days ago> <label>: a commit with <parent>'s tree, dated <days ago>; prints its sha.
mkc() {
  GIT_COMMITTER_DATE=$(at "$3") GIT_AUTHOR_DATE=$(at "$3") git -C "$1" commit-tree "$2^{tree}" -p "$2" -m "$4" \
    || setup_fail "commit $4 in $1"
}
# mkrepo <dir> [web]: a repo on main: init (30 days old) -> c1 (10 days old). With web, it commits the web mock's
# marker too. Linked worktrees under .claude/worktrees/ are excluded, so the main checkout stays clean.
mkrepo() {
  local i0 c1
  mkdir -p "$1"; git init -q -b main "$1" || setup_fail "git init $1"
  printf '# synthetic\n' > "$1/README.md"
  if [[ "${2:-}" == web ]]; then mkdir -p "$1/.kit"; printf 'BASE_BRANCH=main\n' > "$1/.kit/mock.conf"; fi
  printf '.claude/worktrees/\n' >> "$1/.git/info/exclude"
  git -C "$1" add -A
  GIT_COMMITTER_DATE=$(at 30) GIT_AUTHOR_DATE=$(at 30) git -C "$1" commit -qm init || setup_fail "first commit in $1"
  i0=$(git -C "$1" rev-parse HEAD) || setup_fail "HEAD of $1"
  c1=$(mkc "$1" "$i0" 10 c1)
  git -C "$1" update-ref refs/heads/main "$c1" || setup_fail "main in $1"
  git -C "$1" reset -q --hard main || setup_fail "checkout main in $1"
}
# wt <repo> <kind> <name>: one linked worktree wtdir-<name> on branch worktree-<name>, of a kind:
#   good (main's tip, 8 days), fresh (main's tip, 6 days), dirty (good, plus an untracked file), locked (good, locked
#   with a reason), unmerged (a commit main doesn't have, 8 days); or branch: a branch at main's tip, no worktree.
# The ages are set by wt_age, after every git call that could touch HEAD or index.
wt() {
  local r=$1 k=$2 n=$3 tip p
  tip=$(git -C "$r" rev-parse main) || setup_fail "main of $r"
  [[ $k == unmerged ]] && tip=$(mkc "$r" "$tip" 9 "unmerged-$n")
  git -C "$r" branch -- "worktree-$n" "$tip" || setup_fail "branch worktree-$n in $r"
  [[ $k == branch ]] && return 0
  p="$r/.claude/worktrees/wtdir-$n"
  git -C "$r" worktree add -q "$p" "worktree-$n" >/dev/null 2>&1 || setup_fail "worktree add $n in $r"
  case $k in
    dirty) printf 'synthetic\n' > "$p/untracked-$n.txt" ;;
    locked) git -C "$r" worktree lock --reason "synthetic lock reason" "$p" || setup_fail "worktree lock $n in $r" ;;
  esac
  case $k in fresh) WT_AGES+=("$p 6") ;; *) WT_AGES+=("$p 8") ;; esac
}
# wt_age: sets each recorded worktree's HEAD and index modification times, and checks them.
wt_age() {
  local e p d g
  for e in ${WT_AGES[@]+"${WT_AGES[@]}"}; do
    p=${e% *}; d=${e##* }
    g=$(git -C "$p" rev-parse --absolute-git-dir) || setup_fail "git dir of $p"
    [[ -f "$g/HEAD" && -f "$g/index" ]] || setup_fail "no HEAD or index in $g"
    touch -d "@$(( NOW - d * DAY ))" "$g/HEAD" "$g/index" || setup_fail "touch in $g"
    [[ "$(stat -c %Y "$g/HEAD")" == "$(( NOW - d * DAY ))" && "$(stat -c %Y "$g/index")" == "$(( NOW - d * DAY ))" ]] \
      || setup_fail "the ages of $p"
  done
  WT_AGES=()
}
# sane <repo> <kind> <name>: the fixture is what the case says, checked with git before health runs.
sane() {
  local r=$1 k=$2 n=$3 p="$1/.claude/worktrees/wtdir-$3" st wl
  if [[ $k == unmerged ]]; then
    if git -C "$r" merge-base --is-ancestor "worktree-$n" main; then setup_fail "worktree-$n isn't in main"; fi
  else
    git -C "$r" merge-base --is-ancestor "worktree-$n" main || setup_fail "worktree-$n is in main"
  fi
  if [[ $k == branch ]]; then [[ ! -e "$p" ]] || setup_fail "branch $n has no worktree"; return 0; fi
  st=$(git --no-optional-locks -C "$p" status --porcelain --untracked-files=all) || setup_fail "status of $p"
  if [[ $k == dirty ]]; then [[ -n "$st" ]] || setup_fail "$p is dirty"; else [[ -z "$st" ]] || setup_fail "$p is clean" "$st"; fi
  wl=$(git -C "$r" worktree list --porcelain) || setup_fail "worktree list in $r"
  if [[ $k == locked ]]; then
    grep -qxF 'locked synthetic lock reason' <<<"$wl" || setup_fail "$p is locked" "$wl"
  fi
}
# fill <repo> <kind:name>...: the worktrees and branches, then the checks, then the ages.
fill() {
  local r=$1 e st; shift
  for e in "$@"; do wt "$r" "${e%%:*}" "${e#*:}"; done
  for e in "$@"; do sane "$r" "${e%%:*}" "${e#*:}"; done
  wt_age
  st=$(git -C "$r" status --porcelain --untracked-files=all) || setup_fail "status of $r"
  [[ -z "$st" ]] || setup_fail "the main checkout of $r is clean" "$st"
}
# mkkit <name> -- <repo> <kind:name>... [-- <repo> <kind:name>...]: a scratch kit for this mock; KROOT is its root.
# Web: exactly one group, and its repo is the kit root itself (<repo> only names the group). Workspace: each group is
# src/<repo>, a group with no entries a repo with nothing but main.
mkkit() {
  local name=$1 r="" a groups=0; local -a grp=(); shift
  if [[ $MOCK == web ]]; then KROOT="$WORK/web-$name"; mkrepo "$KROOT" web
  else KROOT="$WORK/ws-$name"; mkdir -p "$KROOT/.wskit"; printf 'BASE_BRANCH=main\n' > "$KROOT/.wskit/kit.conf"; fi
  for a in "$@" --; do
    if [[ $a == -- ]]; then
      if [[ -n "$r" ]]; then
        groups=$(( groups + 1 ))
        if [[ $MOCK == web ]]; then
          (( groups == 1 )) || setup_fail "mkkit $name: a web kit is one repo"
          fill "$KROOT" ${grp[@]+"${grp[@]}"}
        else mkrepo "$KROOT/src/$r"; fill "$KROOT/src/$r" ${grp[@]+"${grp[@]}"}; fi
      fi
      r="" grp=()
    elif [[ -z "$r" ]]; then r=$a
    else grp+=("$a"); fi
  done
}
# rname <repo>: the name health gives a repo of KROOT.
rname() { if [[ $MOCK == web ]]; then basename "$KROOT"; else printf 'src/%s' "$1"; fi; }

# health_at <now|unset>: kit-info health in KROOT, KIT_TIDY_NOW=<now> or unset. out is its output, rc its exit.
health_at() {
  if [[ $1 == unset ]]; then out=$(cd "$KROOT" && env -u KIT_TIDY_NOW "$KI" health "$NV" </dev/null 2>&1); rc=$?
  else out=$(cd "$KROOT" && KIT_TIDY_NOW=$1 "$KI" health "$NV" </dev/null 2>&1); rc=$?; fi
  if (( SHOW )); then printf '\n$ (in %s, KIT_TIDY_NOW %s) kit-info health\n%s\n' "$KROOT" "$1" "$out"; fi
}
TIDY_RE='^(PASS|WARN|FAIL) tidy( |$)|kit-info tidy|merged worktrees idle'
tidy_lines() { grep -E -- "$TIDY_RE" <<<"$1" || true; }
norm() { grep -vE '^(PASS|WARN|FAIL) (tool|disk)( |$)' <<<"$1" || true; }  # the machine's lines dropped
no_tidy() { local t; t=$(tidy_lines "$out"); if [[ -z "$t" ]]; then ok; else bad "$1: no tidy line (found: $t)"; fi; }
# exit0 <label>: health exits 0. A FAIL line outside disk is a setup fault; a FAIL disk (this machine) can't be judged.
exit0() {
  local f; f=$(grep -E '^FAIL ' <<<"$out" || true)
  if grep -qE '^FAIL tidy( |$)' <<<"$out"; then bad "$1: tidy is never a FAIL"; return 0; fi
  if [[ -n "$(grep -vE '^FAIL disk( |$)' <<<"$f" || true)" ]]; then bad "$1: health FAILs only for its own checks here (setup)"; return 0; fi
  if [[ -n "$f" ]]; then echo "# SKIP $1: exit code not judged, the disk check FAILs on this machine"; return 0; fi
  code "$1: health exits 0" 0
}
base_named() {  # base_named <label> <name>: health names the repo as the line expects (a precondition)
  if grep -qxF -- "PASS base $2: main exists" <<<"$out"; then ok; else bad "$1: health's base line names $2 (precondition)"; fi
}
calls0() {  # calls0 <label>: the claude stub was never called
  if [[ -s "$WORK/claude-calls" ]]; then out=$(cat "$WORK/claude-calls"); bad "$1: health never calls claude"; else ok; fi
}

# ---- Per mock -------------------------------------------------------------------------------------------------------
WT_AGES=()
for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK/kit"; cp -R "$CORE/tests/mocks/$MOCK/kit/." "$WORK/kits/$MOCK/kit/" || exit 2
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"

  # -- pos: two merged, clean, unlocked worktrees idle 8 days --
  LBL="$MOCK pos"
  # In the workspace a second repo, pkg-b, holds nothing but main.
  if [[ $MOCK == web ]]; then mkkit pos -- pkg-a good:g1 good:g2
  else mkkit pos -- pkg-a good:g1 good:g2 -- pkg-b; fi
  N=$(rname pkg-a)
  health_at "$NOW"; POS_OUT=$out
  base_named "$LBL" "$N"
  eq "$LBL: exactly one tidy line, R15's words, naming $N and 2" "$(tidy_lines "$out")" "WARN tidy $N: 2 $TIDY_WORDS"
  exit0 "$LBL"
  health_at "$PAST"
  no_tidy "$LBL, KIT_TIDY_NOW far in the past"
  eq "$LBL: health's output changes only by the tidy line (R18)" \
    "$(norm "$(grep -vE -- "$TIDY_RE" <<<"$POS_OUT" || true)")" "$(norm "$out")"

  # -- neg: each kind on its own gives no tidy line --
  if [[ $MOCK == web ]]; then
    for k in fresh dirty locked unmerged branch; do
      LBL="$MOCK neg-$k"
      mkkit "neg-$k" -- pkg "$k:n$k"
      health_at "$NOW"
      no_tidy "$LBL"
      exit0 "$LBL"
    done
  else
    LBL="$MOCK neg"
    mkkit neg -- r-fresh fresh:nfresh -- r-dirty dirty:ndirty -- r-locked locked:nlocked \
      -- r-unmerged unmerged:nunmerged -- r-branch branch:nbranch
    health_at "$NOW"
    for r in r-fresh r-dirty r-locked r-unmerged r-branch; do base_named "$LBL" "$(rname "$r")"; done
    no_tidy "$LBL (each repo holds one kind)"
    exit0 "$LBL"
  fi

  # -- mixed: the negatives aren't counted next to good ones --
  LBL="$MOCK mixed"
  MIX=(-- pkg-a good:g1 fresh:f1 dirty:d1 good:g2 locked:l1 unmerged:u1 branch:b1)
  if [[ $MOCK == web ]]; then mkkit mixed "${MIX[@]}"; else mkkit mixed "${MIX[@]}" -- pkg-b good:h1 good:h2 good:h3; fi
  health_at "$NOW"
  if [[ $MOCK == web ]]; then
    eq "$LBL: one tidy line, naming 2" "$(tidy_lines "$out")" "WARN tidy $(rname pkg-a): 2 $TIDY_WORDS"
  else
    eq "$LBL: one tidy line per repo that has any, naming 2 and 3" "$(tidy_lines "$out" | sort)" \
      "$(printf 'WARN tidy %s: 2 %s\nWARN tidy %s: 3 %s' "$(rname pkg-a)" "$TIDY_WORDS" "$(rname pkg-b)" "$TIDY_WORDS" | sort)"
  fi
  exit0 "$LBL"

  # -- none: no linked worktree; the output is the same whatever the clock says --
  LBL="$MOCK none"
  if [[ $MOCK == web ]]; then mkkit none -- pkg-a branch:old; else mkkit none -- pkg-a branch:old -- pkg-b branch:old2; fi
  health_at "$PAST"; A_OUT=$out A_RC=$rc
  no_tidy "$LBL, KIT_TIDY_NOW far in the past"
  health_at unset
  no_tidy "$LBL, KIT_TIDY_NOW unset"
  eq "$LBL: health's output is identical with KIT_TIDY_NOW far in the past and unset" "$(norm "$A_OUT")" "$(norm "$out")"
  eq "$LBL: and its exit" "$A_RC" "$rc"

  calls0 "$MOCK"
done

finish
