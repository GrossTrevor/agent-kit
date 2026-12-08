#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-tidy T6 (tasks.md T5; R8-R12, R14; D-4 A; design §4): kit-info tidy --script, on both mocks (each copied
# to $WORK/kits/<mock>/kit, KIT_ADAPTER pointing at the copy; the prefix from `kit-info get BRANCH_PREFIX`). Every
# generated script gets `bash -n`. Scripts run only on scratch repos under $WORK, and only once every command line in
# them is one the test expects (so a wrong script can't reach anything else).
# - Shape, one fixed kit (web: one repo; workspace: pkg-fixed and pkg-empty): line 1 `#!/usr/bin/env bash`, line 2
#   `set -euo pipefail`, then a header comment naming `kit-info tidy --script`, the date of KIT_TIDY_NOW (YYYY-MM-DD,
#   UTC or local) and `--days 7`, and a header line saying what success looks like ("Done."); no function but
#   del_branch and rm_worktree (D-6 A), each defined when a command line uses it;
#   an `echo` line right before every command; the commands, exactly, in R8's order: `rm_worktree <repo> <path>
#   <HEAD sha>` (the stale clean held one), `git -C <repo> worktree prune` (a prunable one), then `del_branch <repo>
#   <branch> <full sha>` for the four stale held branches (any order); the stale session as R10's exact comment and
#   never as a command; nothing for the fresh session, the fresh worktree or the unmerged branch; no --force; the last
#   line echoes Done. Run in place, it exits 0, prints Done. last, and does just that; re-listing finds nothing to
#   clean up. Then the nothing-to-clean form (R10): only an `echo` as a command, once with the stale session's
#   comment, once (--days 3650) without; each runs, exits 0 and changes no ref.
# - R9: a branch moved after the listing stops the script at its del_branch with exit 1, naming the branch and both
#   commits; the branch before it is deleted, it and the one after it are kept, and Done. never prints. A branch
#   deleted after the listing is "already gone": the script goes on and ends with Done.
# - A worktree made dirty after the listing stops the script at its `rm_worktree` (non-zero exit): it, its new
#   file, the other worktree and every branch stay.
# - Paths with spaces and quotes: a repo (web) or workspace repo whose directory holds spaces and both quotes, a
#   worktree directory and branch names holding quotes: each named with printf %q, and the script runs.
# - R11 [PROPERTY]: kits made by a seeded generator (TIDY_SEED, printed on failure): web kits of one repo each and
#   workspaces of five repos, at least 20 repos and 200 entries in all. Each repo: main (1 day) over commits 5, 10
#   and 20 days old, origin/main beyond it, a stack (<prefix>stackN holding <prefix>lowN, which D-4 A forbids);
#   branches worktree-*, <prefix>*, topic-* at tips in main, in origin/main only, in the stack only, or in nothing;
#   linked worktrees fresh or stale, clean or dirty, locked or not, prunable, detached, some named with spaces and
#   quotes; tidy run from the main checkout or from a linked worktree; --days 3, 7 or 15. The test computes from its
#   own facts which entries R8 allows (R2 with D-4 A), and every command line of the script must be exactly one of
#   them (R8's form, printf %q), in remove, prune, delete order per repo, none twice, each right after an echo.
# - R12 [PROPERTY]: the same kits. The listing's verdicts (worktree rows by their unique wtd<N>x token, branch rows by
#   their first field) say what goes; the script, run in place, removes exactly the worktrees and branches listed
#   `clean up` (a prunable one by the prune), exits 0 with Done. last, and leaves every other ref, worktree list
#   entry, worktree file (content and modification time) and per-worktree HEAD and index as they were. Re-listing
#   then finds nothing to clean up.
# Formatting assumptions (the implementer builds to these): design §4's script; each command one line, exactly
# `rm_worktree <repo> <path> <sha>`, `git -C <repo> worktree prune` or `del_branch <repo> <branch> <sha>`, every
# word `printf %q`'d, <repo> and <path> absolute as git lists them, <sha> the full 40-hex commit (for rm_worktree, the
# worktree's HEAD when listed: D-6 A); the listing as T2
# prints it (one row an entry, ending `clean up` or `kept: ...`; a branch row's first field is the %q'd name).
# Clock: KIT_TIDY_NOW (epoch seconds). Synthetic data only, every tree under $WORK. Needs no git history of this repo.
# SHOW=1 prints each command's output; TIDY_SEED=<n> reruns the generator with another seed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG BASE_BRANCH_FALLBACKS KIT_TIDY_SESSIONS_SECS
KI="$CORE/bin/kit-info"
NOW=1790000000 DAY=86400 HOUR=3600
export KIT_TIDY_NOW=$NOW
SEED=${TIDY_SEED:-4242}
[[ "$SEED" =~ ^[0-9]+$ ]] || { echo "TIDY_SEED must be a whole number"; exit 2; }
cd "$WORK" || exit 2
mkdir -p "$WORK/scripts"

# ---- Helpers --------------------------------------------------------------------------------------------------------
seed_note() { if (( fail )); then echo "# generator seed $SEED (TIDY_SEED=$SEED bash tests/test-kit-info-tidy-script.sh reruns it)"; fi; }
setup_fail() { out="${2:-}"; bad "setup: $1"; seed_note; finish; exit 1; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
q() { printf '%q' "$1"; }
at() { printf '@%s +0000' "$(( NOW - $1 * DAY ))"; }  # at <days ago>: a git date
# mkc <var> <repo> <parent> <days ago> <label>: <var> = a new commit with <parent>'s tree, dated <days ago>.
mkc() {
  local s
  s=$(GIT_COMMITTER_DATE=$(at "$4") GIT_AUTHOR_DATE=$(at "$4") git -C "$2" commit-tree "$3^{tree}" -p "$3" -m "$5") \
    || setup_fail "commit $5 in $2"
  printf -v "$1" '%s' "$s"
}
# mkrepo <dir> [web]: a repo on main with one commit 30 days old; with web, it commits the web mock's marker too.
mkrepo() {
  mkdir -p "$1"; git init -q -b main "$1" || setup_fail "git init $1"
  printf '# synthetic\n' > "$1/README.md"
  if [[ "${2:-}" == web ]]; then mkdir -p "$1/.kit"; printf 'BASE_BRANCH=main\n' > "$1/.kit/mock.conf"; fi
  git -C "$1" add -A
  GIT_COMMITTER_DATE=$(at 30) GIT_AUTHOR_DATE=$(at 30) git -C "$1" commit -qm init || setup_fail "first commit in $1"
}
# mkws <root>: a workspace root (the workspace mock's marker, base main).
mkws() { mkdir -p "$1/.wskit"; printf 'BASE_BRANCH=main\n' > "$1/.wskit/kit.conf"; }
# refs <repo> <lines>: update-ref --stdin with <lines> (create/update refs/... <sha>).
refs() { git -C "$1" update-ref --stdin <<<"$2" || setup_fail "refs in $1" "$2"; }
# wtaddb <repo> <path> <branch>, wtaddd <repo> <path> <sha>: a linked worktree on a branch, or detached.
wtaddb() { git -C "$1" worktree add -q "$2" "$3" >/dev/null 2>&1; [[ -f "$2/.git" ]] || setup_fail "worktree add $2 ($3) in $1"; }
wtaddd() { git -C "$1" worktree add -q --detach "$2" "$3" >/dev/null 2>&1; [[ -f "$2/.git" ]] || setup_fail "worktree add --detach $2 in $1"; }
# wtage <path> <HEAD days ago> [<index days ago>]: the per-worktree HEAD's and index's modification times.
wtage() {
  local gl gd
  IFS= read -r gl < "$1/.git" || setup_fail "the .git file of $1"
  gd=${gl#gitdir: }
  [[ -f "$gd/HEAD" && -f "$gd/index" ]] || setup_fail "no HEAD or index in $gd"
  touch -d "@$(( NOW - $2 * DAY ))" "$gd/HEAD"; touch -d "@$(( NOW - ${3:-$2} * DAY ))" "$gd/index"
}
sha_of() { git -C "$1" rev-parse --verify -q "refs/heads/$2"; }  # sha_of <repo> <branch>; fails when it's gone

# The claude stub (written here, never tests/stub-claude.sh): one stale session (12 days, failed) and one fresh one
# (2 days, running) in mode ok, an empty list otherwise. Calls are recorded outside every repo.
iso() { date -u -d "@$1" '+%Y-%m-%dT%H:%M:%SZ'; }
write_stub() {
  cat > "$WORK/bin/claude" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> '$WORK/claude-calls'
if [ "\$(cat '$WORK/stub.mode' 2>/dev/null)" = ok ]; then cat '$WORK/stub.json'; else printf '[]\n'; fi
EOF
  chmod +x "$WORK/bin/claude" || setup_fail "chmod the claude stub"
  local s f
  s=$(iso "$(( NOW - 12 * DAY - HOUR ))") || setup_fail "the stale session's date"
  f=$(iso "$(( NOW - 2 * DAY - HOUR ))") || setup_fail "the fresh session's date"
  printf '[{"id":"synth-stale-1","name":"old-job","kind":"background","state":"failed","startedAt":"%s"},{"id":"synth-fresh-1","name":"new-job","kind":"background","state":"running","startedAt":"%s"}]\n' \
    "$s" "$f" > "$WORK/stub.json"
  echo ok > "$WORK/stub.mode"
}
write_stub

# lst <dir> [args...]: the listing (kit-info tidy --no-sessions) run in <dir>. OUT is stdout, rc the exit.
lst() {
  local d=$1; shift
  OUT=$(cd "$d" && "$KI" tidy --no-sessions "$@" 2>"$WORK/lst.err"); rc=$?
  out=$OUT$'\n'$(cat "$WORK/lst.err")
  if (( SHOW )); then printf '\n$ (in %s) kit-info tidy --no-sessions %s\n%s\n' "$d" "$*" "$out"; fi
}
# gen <dir> [args...]: kit-info tidy --script [args...] run in <dir>. SCRIPT is stdout, SERR stderr, rc the exit,
# SFILE a copy on disk. bash -n on it is a case of its own: every generated script gets it.
NGEN=0
gen() {
  local d=$1; shift
  NGEN=$(( NGEN + 1 )); SFILE="$WORK/scripts/s$NGEN.sh"
  SCRIPT=$(cd "$d" && "$KI" tidy --script "$@" 2>"$WORK/gen.err"); rc=$?
  SERR=$(cat "$WORK/gen.err")
  printf '%s\n' "$SCRIPT" > "$SFILE"
  if (( SHOW )); then printf '\n$ (in %s) kit-info tidy --script %s\n%s\n%s\n' "$d" "$*" "$SCRIPT" "$SERR"; fi
  if bash -n "$SFILE" 2>"$WORK/bashn.err"; then ok; else out="$(cat "$WORK/bashn.err")"$'\n'"$SCRIPT"; bad "$LBL: bash -n accepts the script"; fi
  split_script
}
# split_script: SCRIPT's lines sorted out. S_CMD: the command lines (outside any function; not the shebang, the set
# line, a comment, a blank or an echo), S_PREV the line right before each. S_FN: each function defined. S_HDR: the
# comment lines right after the set line. S_CMT: every later comment line. S_NECHO: the echo lines. S_LAST: the last
# non-blank line.
split_script() {
  local -a L=(); local i line infn=0 hdr=0
  S_CMD=() S_PREV=() S_FN=() S_HDR=() S_CMT=() S_NECHO=0 S_LAST=""
  mapfile -t L <<<"$SCRIPT"
  for (( i = 0; i < ${#L[@]}; i++ )); do
    line=${L[i]}
    [[ -n "${line//[[:space:]]/}" ]] && S_LAST=$line
    if (( infn )); then [[ $line == '}'* ]] && infn=0; continue; fi
    (( i == 0 )) && continue
    if [[ $line == 'set -euo pipefail' ]]; then hdr=1; continue; fi
    if [[ $line =~ ^(function[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*(\(\))?[[:space:]]*\{ ]]; then
      S_FN+=("${BASH_REMATCH[2]}"); hdr=0
      [[ $line =~ \}[[:space:]]*$ ]] || infn=1
      continue
    fi
    if [[ $line =~ ^[[:space:]]*# ]]; then if (( hdr )); then S_HDR+=("$line"); else S_CMT+=("$line"); fi; continue; fi
    hdr=0
    [[ -z "${line//[[:space:]]/}" ]] && continue
    if [[ $line == 'echo '* ]]; then S_NECHO=$(( S_NECHO + 1 )); continue; fi
    S_CMD+=("$line"); S_PREV+=("${L[i-1]}")
  done
}
# fmt_check: R8's frame for any script that cleans something: shebang, set line, a header, no function but del_branch
# and rm_worktree (D-6 A), each one a command line uses defined, an echo right before each command, and Done. echoed
# last.
fmt_check() {
  local i f fnok=1 cmds
  eq "$LBL: line 1 is the shebang" "$(head -n 1 <<<"$SCRIPT")" '#!/usr/bin/env bash'
  eq "$LBL: line 2 is set -euo pipefail" "$(sed -n 2p <<<"$SCRIPT")" 'set -euo pipefail'
  if (( ${#S_HDR[@]} > 0 )); then ok; else out=$SCRIPT; bad "$LBL: a header comment follows the set line"; fi
  for f in ${S_FN[@]+"${S_FN[@]}"}; do [[ $f == del_branch || $f == rm_worktree ]] || fnok=0; done
  if (( fnok )); then ok; else out="functions: ${S_FN[*]}"; bad "$LBL: del_branch and rm_worktree are the script's only functions"; fi
  cmds=$'\n'"$(printf '%s\n' ${S_CMD[@]+"${S_CMD[@]}"})"
  for f in del_branch rm_worktree; do
    if [[ $cmds == *$'\n'"$f "* ]]; then
      if [[ " ${S_FN[*]:-} " == *" $f "* ]]; then ok; else out="functions: ${S_FN[*]:-}"; bad "$LBL: $f is defined"; fi
    fi
  done
  for (( i = 0; i < ${#S_CMD[@]}; i++ )); do
    if [[ ${S_PREV[i]} == 'echo '* ]]; then ok; else out="before: ${S_PREV[i]}"$'\n'"command: ${S_CMD[i]}"; bad "$LBL: an echo right before each command"; fi
  done
  if [[ $S_LAST =~ ^echo[[:space:]]+[\"\']?Done\.[\"\']?$ ]]; then ok; else out="last: $S_LAST"; bad "$LBL: the script ends by echoing Done."; fi
}
# empty_form <label> [<comment that must be there>]: R10's nothing-to-clean script: shebang, set line, its only
# command an echo (comments and del_branch's definition aside).
empty_form() {
  local n
  eq "$1: line 1 is the shebang" "$(head -n 1 <<<"$SCRIPT")" '#!/usr/bin/env bash'
  eq "$1: line 2 is set -euo pipefail" "$(sed -n 2p <<<"$SCRIPT")" 'set -euo pipefail'
  eq "$1: no command but an echo" "${#S_CMD[@]}" 0
  eq "$1: exactly one echo" "$S_NECHO" 1
  if [[ -n "${2:-}" ]]; then
    n=$(grep -cxF -- "$2" <<<"$SCRIPT"); eq "$1: the stale session's comment is there" "$n" 1
  else
    out=$SCRIPT; hasnt "$1: no session comment" '^# stale session'
  fi
}
# run_script <file>: runs it from $WORK. SOUT stdout, SERRR stderr, rc the exit.
run_script() {
  SOUT=$(cd "$WORK" && bash "$1" 2>"$WORK/run.err"); rc=$?
  SERRR=$(cat "$WORK/run.err")
  if (( SHOW )); then printf '\n$ bash %s\n%s\n%s\n(exit %s)\n' "$1" "$SOUT" "$SERRR" "$rc"; fi
}
# only_lines <label> <expected lines...>: every command line of SCRIPT is one of <expected> (so it may run).
only_lines() {
  local lbl=$1 c e hit; shift
  SAFE=1
  for c in ${S_CMD[@]+"${S_CMD[@]}"}; do
    hit=0; for e in "$@"; do [[ "$c" == "$e" ]] && { hit=1; break; }; done
    if (( ! hit )); then SAFE=0; out="line: $c"; bad "$lbl: a command line the test doesn't expect (the script isn't run)"; fi
  done
}
# remove_line <repo> <path>: the worktree's HEAD is read now, so call it after the listing and before the script runs.
remove_line() { printf 'rm_worktree %s %s %s' "$(q "$1")" "$(q "$2")" "$(git -C "$2" rev-parse --verify -q HEAD)"; }
prune_line() { printf 'git -C %s worktree prune' "$(q "$1")"; }
del_line() { printf 'del_branch %s %s %s' "$(q "$1")" "$(q "$2")" "$3"; }
refs_of() { git --no-optional-locks -C "$1" for-each-ref --format='%(refname) %(objectname)'; }

# ---- Fixed kits -----------------------------------------------------------------------------------------------------
# build_fixed <repo> <prefix>: main is init (30d) -> c10 (10d) -> c1 (1d). Worktrees wtdir-gone (stale, clean, held:
# removed), wtdir-prune (directory gone: pruned) and wtdir-fresh (HEAD 10d, index 1d: kept); branches worktree-gone,
# worktree-pruned, worktree-old and <prefix>done at c10 (stale, held: deleted), worktree-fresh (checked out in a kept
# worktree) and worktree-unm (stale, unmerged: kept). FX_C10 is c10's sha.
build_fixed() {
  local r=$1 p=$2 i0="" c10="" c1="" u=""
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  mkc c10 "$r" "$i0" 10 c10; mkc c1 "$r" "$c10" 1 c1; mkc u "$r" "$c10" 10 unmerged
  refs "$r" "update refs/heads/main $c1
create refs/heads/worktree-gone $c10
create refs/heads/worktree-pruned $c10
create refs/heads/worktree-fresh $c10
create refs/heads/worktree-old $c10
create refs/heads/${p}done $c10
create refs/heads/worktree-unm $u"
  wtaddb "$r" "$r/.claude/worktrees/wtdir-gone" worktree-gone
  wtaddb "$r" "$r/.claude/worktrees/wtdir-prune" worktree-pruned
  wtaddb "$r" "$r/.claude/worktrees/wtdir-fresh" worktree-fresh
  wtage "$r/.claude/worktrees/wtdir-gone" 10
  wtage "$r/.claude/worktrees/wtdir-prune" 10
  wtage "$r/.claude/worktrees/wtdir-fresh" 10 1
  rm -rf -- "$r/.claude/worktrees/wtdir-prune"
  FX_C10=$c10
}
# build_three <repo>: main is init -> a (10d) -> b (10d) -> c (10d) -> d (1d); worktree-m1 at a, worktree-m2 at b,
# worktree-m3 at c, all stale and held. M_D is d's sha.
build_three() {
  local r=$1 i0="" a="" b="" c="" d=""
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  mkc a "$r" "$i0" 10 a; mkc b "$r" "$a" 10 b; mkc c "$r" "$b" 10 c; mkc d "$r" "$c" 1 d
  refs "$r" "update refs/heads/main $d
create refs/heads/worktree-m1 $a
create refs/heads/worktree-m2 $b
create refs/heads/worktree-m3 $c"
  M_D=$d
}
# build_two_wt <repo>: two stale, clean, held worktrees wtdir-d1 and wtdir-d2 (branches worktree-d1, worktree-d2) and
# a stale held branch worktree-dx, all at c10.
build_two_wt() {
  local r=$1 i0="" c10="" c1=""
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  mkc c10 "$r" "$i0" 10 c10; mkc c1 "$r" "$c10" 1 c1
  refs "$r" "update refs/heads/main $c1
create refs/heads/worktree-d1 $c10
create refs/heads/worktree-d2 $c10
create refs/heads/worktree-dx $c10"
  wtaddb "$r" "$r/.claude/worktrees/wtdir-d1" worktree-d1
  wtaddb "$r" "$r/.claude/worktrees/wtdir-d2" worktree-d2
  wtage "$r/.claude/worktrees/wtdir-d1" 10; wtage "$r/.claude/worktrees/wtdir-d2" 10
  D_C10=$c10
}
# build_odd <repo>: a worktree whose directory holds spaces and both quotes, on worktree-it's"q", and a branch
# worktree-o'k, all stale and held.
ODD_WT="wt \"a\" b's"
build_odd() {
  local r=$1 i0="" c10="" c1=""
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  mkc c10 "$r" "$i0" 10 c10; mkc c1 "$r" "$c10" 1 c1
  refs "$r" "update refs/heads/main $c1
create refs/heads/worktree-it's\"q\" $c10
create refs/heads/worktree-o'k $c10"
  wtaddb "$r" "$r/.claude/worktrees/$ODD_WT" "worktree-it's\"q\""
  wtage "$r/.claude/worktrees/$ODD_WT" 10
  O_C10=$c10
}
# newkit <mock> <dir> <repo name>...: KRUN is where tidy runs, KREPOS the repos (web: the kit is its one repo).
newkit() {
  local m=$1 d=$2 n; shift 2
  KREPOS=() KRUN=$d
  if [[ $m == web ]]; then mkrepo "$d" web; KREPOS=("$d"); return 0; fi
  mkws "$d"
  for n in "$@"; do mkrepo "$d/src/$n"; KREPOS+=("$d/src/$n"); done
}

for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK/kit"; cp -R "$CORE/tests/mocks/$MOCK/kit/." "$WORK/kits/$MOCK/kit/"
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"
  PFX=$("$KI" get BRANCH_PREFIX) || PFX=""
  [[ -n "$PFX" ]] || setup_fail "$MOCK: kit-info get BRANCH_PREFIX printed nothing"

  # -- The exact shape, one fixed kit (R8, R10, R14) --
  newkit "$MOCK" "$WORK/$MOCK-fixed" pkg-fixed pkg-empty
  R=${KREPOS[0]}; build_fixed "$R" "$PFX"
  LBL="$MOCK shape"
  : > "$WORK/claude-calls"
  gen "$KRUN"
  code "$LBL: tidy --script exits 0" 0
  fmt_check
  if [[ "${S_HDR[0]:-}" == *'kit-info tidy --script'* ]]; then ok; else out="${S_HDR[0]:-}"; bad "$LBL: the header's first line names kit-info tidy --script"; fi
  DU=$(date -u -d "@$NOW" +%F) DL=$(date -d "@$NOW" +%F)
  if [[ "${S_HDR[0]:-}" == *"$DU"* || "${S_HDR[0]:-}" == *"$DL"* ]]; then ok; else out="${S_HDR[0]:-}"; bad "$LBL: the header has KIT_TIDY_NOW's date ($DU)"; fi
  if [[ "${S_HDR[0]:-}" == *'--days 7'* ]]; then ok; else out="${S_HDR[0]:-}"; bad "$LBL: the header names --days 7"; fi
  out=$(printf '%s\n' ${S_HDR[@]+"${S_HDR[@]}"}); hasF "$LBL: the header says success ends with Done." "Done."
  WANT_RM=$(remove_line "$R" "$R/.claude/worktrees/wtdir-gone")
  WANT_PR=$(prune_line "$R")
  WANT_DEL=$(for b in "${PFX}done" worktree-gone worktree-old worktree-pruned; do del_line "$R" "$b" "$FX_C10"; echo; done | sort)
  eq "$LBL: one remove, the prune and four deletes, six in all" "${#S_CMD[@]}" 6
  eq "$LBL: step 1 removes wtdir-gone" "${S_CMD[0]:-}" "$WANT_RM"
  eq "$LBL: step 2 prunes" "${S_CMD[1]:-}" "$WANT_PR"
  eq "$LBL: step 3 deletes the four stale held branches" "$(printf '%s\n' "${S_CMD[@]:2}" | sort)" "$WANT_DEL"
  eq "$LBL: R10's comment for the stale session" \
    "$(grep -cxF '# stale session synth-stale-1 (failed, 12 days): claude rm synth-stale-1' <<<"$SCRIPT")" 1
  out=$SCRIPT
  hasntF "$LBL: nothing about the fresh session" synth-fresh-1
  hasntF "$LBL: never --force" --force
  hasntF "$LBL: the fresh worktree isn't named" wtdir-fresh
  hasntF "$LBL: the unmerged branch isn't named" worktree-unm
  out=$(printf '%s\n' ${S_CMD[@]+"${S_CMD[@]}"}); hasnt "$LBL: no command line runs claude" '(^|[;&|[:space:]])claude([[:space:]]|$)'
  hasntF "$LBL: the main checkout is never removed" "rm_worktree $(q "$R") $(q "$R") "
  [[ $MOCK == workspace ]] && hasntF "$LBL: pkg-empty has nothing to clean" pkg-empty
  if [[ -s "$WORK/claude-calls" ]]; then ok; else bad "$LBL: --script asked claude for the sessions"; fi
  only_lines "$LBL" "$WANT_RM" "$WANT_PR" "$(del_line "$R" "${PFX}done" "$FX_C10")" "$(del_line "$R" worktree-gone "$FX_C10")" \
    "$(del_line "$R" worktree-old "$FX_C10")" "$(del_line "$R" worktree-pruned "$FX_C10")"
  if (( SAFE && ${#S_CMD[@]} == 6 )); then
    run_script "$SFILE"
    code "$LBL: the script runs and exits 0" 0
    eq "$LBL: it prints Done. last" "$(tail -n 1 <<<"$SOUT")" "Done."
    if [[ -d "$R/.claude/worktrees/wtdir-gone" ]]; then bad "$LBL: wtdir-gone is removed"; else ok; fi
    if [[ -d "$R/.claude/worktrees/wtdir-fresh" ]]; then ok; else bad "$LBL: wtdir-fresh stays"; fi
    WL=$(git -C "$R" worktree list --porcelain) || WL=""
    out=$WL; hasntF "$LBL: the prunable worktree is pruned" wtdir-prune; hasF "$LBL: wtdir-fresh still listed" wtdir-fresh
    for b in "${PFX}done" worktree-gone worktree-old worktree-pruned; do
      if sha_of "$R" "$b" >/dev/null; then bad "$LBL: $b is deleted"; else ok; fi
    done
    for b in main worktree-fresh worktree-unm; do
      if sha_of "$R" "$b" >/dev/null; then ok; else bad "$LBL: $b stays"; fi
    done
    lst "$KRUN"
    out=$OUT
    has "$LBL: re-listing finds nothing to clean up" '(^Nothing stale\.$|; 0 to clean up: )'
    for b in wtdir-gone wtdir-prune worktree-old worktree-gone worktree-pruned "${PFX}done"; do hasntF "$LBL: re-listing doesn't name $b" "$b"; done
  else
    bad "$LBL: the script wasn't run (it isn't the expected script)"
  fi

  # -- Nothing to clean (R10): with a stale session, then with nothing stale at all --
  R0=$(refs_of "$R")
  LBL="$MOCK nothing to clean, a stale session"
  gen "$KRUN"
  code "$LBL: exits 0" 0
  empty_form "$LBL" '# stale session synth-stale-1 (failed, 12 days): claude rm synth-stale-1'
  if (( ${#S_CMD[@]} == 0 )); then
    run_script "$SFILE"; code "$LBL: the script exits 0" 0
    eq "$LBL: it prints one line" "$(grep -c . <<<"$SOUT")" 1
  fi
  LBL="$MOCK nothing to clean, --days 3650"
  gen "$KRUN" --days 3650
  code "$LBL: exits 0" 0
  empty_form "$LBL"
  if (( ${#S_CMD[@]} == 0 )); then
    run_script "$SFILE"; code "$LBL: the script exits 0" 0
    eq "$LBL: it prints one line" "$(grep -c . <<<"$SOUT")" 1
  fi
  eq "$MOCK nothing to clean: no ref changed" "$(refs_of "$R")" "$R0"

  # -- R9: a branch moved after the listing stops the script at its del_branch --
  newkit "$MOCK" "$WORK/$MOCK-moved" pkg-moved
  R=${KREPOS[0]}; build_three "$R"
  LBL="$MOCK moved branch"
  gen "$KRUN" --no-sessions
  code "$LBL: exits 0" 0
  declare -A SH=()
  for b in worktree-m1 worktree-m2 worktree-m3; do SH[$b]=$(sha_of "$R" "$b"); done
  only_lines "$LBL" "$(del_line "$R" worktree-m1 "${SH[worktree-m1]}")" "$(del_line "$R" worktree-m2 "${SH[worktree-m2]}")" \
    "$(del_line "$R" worktree-m3 "${SH[worktree-m3]}")"
  eq "$LBL: three del_branch lines" "${#S_CMD[@]}" 3
  if (( SAFE && ${#S_CMD[@]} == 3 )); then
    ORD=()
    for c in "${S_CMD[@]}"; do for b in worktree-m1 worktree-m2 worktree-m3; do [[ $c == "del_branch $(q "$R") $b "* ]] && ORD+=("$b"); done; done
    B1=${ORD[0]} B2=${ORD[1]} B3=${ORD[2]}
    git -C "$R" update-ref "refs/heads/$B2" "$M_D" || setup_fail "move $B2"
    run_script "$SFILE"
    code "$LBL: the script stops with exit 1" 1
    out=$SOUT$'\n'$SERRR
    hasF "$LBL: the message names the branch" "$B2"
    hasF "$LBL: the message names the commit tidy saw" "${SH[$B2]}"
    hasF "$LBL: the message names the commit it's at now" "$M_D"
    hasntF "$LBL: Done. never prints" "Done."
    if sha_of "$R" "$B1" >/dev/null; then bad "$LBL: $B1, before it, is deleted"; else ok; fi
    eq "$LBL: $B2 is still where it was moved" "$(sha_of "$R" "$B2")" "$M_D"
    eq "$LBL: $B3, after it, is untouched" "$(sha_of "$R" "$B3")" "${SH[$B3]}"
  else
    bad "$LBL: the script wasn't run (it isn't the expected script)"
  fi
  # A branch deleted after the listing is already gone: the script goes on (design §4).
  newkit "$MOCK" "$WORK/$MOCK-gone" pkg-gone
  R=${KREPOS[0]}; build_three "$R"
  LBL="$MOCK branch already gone"
  gen "$KRUN" --no-sessions
  for b in worktree-m1 worktree-m2 worktree-m3; do SH[$b]=$(sha_of "$R" "$b"); done
  only_lines "$LBL" "$(del_line "$R" worktree-m1 "${SH[worktree-m1]}")" "$(del_line "$R" worktree-m2 "${SH[worktree-m2]}")" \
    "$(del_line "$R" worktree-m3 "${SH[worktree-m3]}")"
  if (( SAFE && ${#S_CMD[@]} == 3 )); then
    git -C "$R" branch -q -D worktree-m2 || setup_fail "delete worktree-m2"
    run_script "$SFILE"
    code "$LBL: the script exits 0" 0
    eq "$LBL: it prints Done. last" "$(tail -n 1 <<<"$SOUT")" "Done."
    for b in worktree-m1 worktree-m3; do if sha_of "$R" "$b" >/dev/null; then bad "$LBL: $b is deleted"; else ok; fi; done
  else
    bad "$LBL: the script wasn't run (it isn't the expected script)"
  fi
  unset SH

  # -- A worktree made dirty after the listing stops the script at its worktree remove --
  newkit "$MOCK" "$WORK/$MOCK-dirty" pkg-dirty
  R=${KREPOS[0]}; build_two_wt "$R"
  LBL="$MOCK dirty after listing"
  gen "$KRUN" --no-sessions
  code "$LBL: exits 0" 0
  P1="$R/.claude/worktrees/wtdir-d1" P2="$R/.claude/worktrees/wtdir-d2"
  only_lines "$LBL" "$(remove_line "$R" "$P1")" "$(remove_line "$R" "$P2")" "$(prune_line "$R")" \
    "$(del_line "$R" worktree-d1 "$D_C10")" "$(del_line "$R" worktree-d2 "$D_C10")" "$(del_line "$R" worktree-dx "$D_C10")"
  C0=${S_CMD[0]:-} C1=${S_CMD[1]:-}
  eq "$LBL: two removes come first" "${C0%% *} ${C1%% *}" "rm_worktree rm_worktree"
  if (( SAFE && ${#S_CMD[@]} >= 2 )); then
    FIRST=$P1 OTHER=$P2
    [[ $C0 == "$(remove_line "$R" "$P2")" ]] && FIRST=$P2 OTHER=$P1
    printf 'synthetic late edit\n' > "$FIRST/late.txt"
    run_script "$SFILE"
    if (( rc != 0 )); then ok; else bad "$LBL: the script stops (non-zero exit)"; fi
    out=$SOUT; hasntF "$LBL: Done. never prints" "Done."
    if [[ -f "$FIRST/late.txt" ]]; then ok; else bad "$LBL: the dirty worktree and its new file stay"; fi
    if [[ -f "$OTHER/.git" ]]; then ok; else bad "$LBL: the worktree after it stays"; fi
    WL=$(git -C "$R" worktree list --porcelain) || WL=""
    eq "$LBL: both worktrees still listed" "$(grep -c '^worktree .*wtdir-d[12]$' <<<"$WL")" 2
    for b in worktree-d1 worktree-d2 worktree-dx; do if sha_of "$R" "$b" >/dev/null; then ok; else bad "$LBL: $b stays"; fi; done
  else
    bad "$LBL: the script wasn't run (it isn't the expected script)"
  fi

  # -- Paths with spaces and quotes (R8's printf %q) --
  if [[ $MOCK == web ]]; then newkit web "$WORK/web odd \"q\" it's"; else newkit workspace "$WORK/ws-odd" "pkg odd \"q\" it's"; fi
  R=${KREPOS[0]}; build_odd "$R"
  LBL="$MOCK odd paths"
  gen "$KRUN" --no-sessions
  code "$LBL: exits 0" 0
  fmt_check
  WANT_RM=$(remove_line "$R" "$R/.claude/worktrees/$ODD_WT")
  WANT_D1=$(del_line "$R" "worktree-it's\"q\"" "$O_C10") WANT_D2=$(del_line "$R" "worktree-o'k" "$O_C10")
  eq "$LBL: remove, prune, two deletes" "${#S_CMD[@]}" 4
  eq "$LBL: the remove line, %q'd" "${S_CMD[0]:-}" "$WANT_RM"
  eq "$LBL: the prune line, %q'd" "${S_CMD[1]:-}" "$(prune_line "$R")"
  eq "$LBL: the two delete lines, %q'd" "$(printf '%s\n' "${S_CMD[@]:2}" | sort)" "$(printf '%s\n' "$WANT_D1" "$WANT_D2" | sort)"
  only_lines "$LBL" "$WANT_RM" "$(prune_line "$R")" "$WANT_D1" "$WANT_D2"
  if (( SAFE && ${#S_CMD[@]} == 4 )); then
    run_script "$SFILE"
    code "$LBL: the script exits 0" 0
    eq "$LBL: it prints Done. last" "$(tail -n 1 <<<"$SOUT")" "Done."
    if [[ -e "$R/.claude/worktrees/$ODD_WT" ]]; then bad "$LBL: the odd worktree is removed"; else ok; fi
    for b in "worktree-it's\"q\"" "worktree-o'k"; do if sha_of "$R" "$b" >/dev/null; then bad "$LBL: $b is deleted"; else ok; fi; done
    if sha_of "$R" main >/dev/null; then ok; else bad "$LBL: main stays"; fi
  else
    bad "$LBL: the script wasn't run (it isn't the expected script)"
  fi
done

# ---- R11 and R12: the generated kits ----------------------------------------------------------------------------------
RNG=$SEED
rnd() { RNG=$(( (RNG * 1103515245 + 12345) % 2147483648 )); RN=$(( (RNG / 65536) % $1 )); }  # RN in 0..<n>-1
AGES=(20 10 5 1) KINDS=(M R S U) DAYSET=(7 3 15 7)
G=0
N_REPOS=0 N_ENTRIES=0 N_FORBID=0 N_D4=0 N_CMDS=0 N_RUN=0
declare -A COV=()
# held <kind> <prefix branch 0|1>: R2 under D-4 A, from the generator's own facts. M: in main; R: in origin/main only;
# S: in the stack only (held by <prefix>stackN, a prefix branch, so not for a prefix branch); U: in nothing.
held() { case $1 in M|R) return 0 ;; S) (( ! $2 )) ;; *) return 1 ;; esac; }

# The kit's facts, reset by kit_reset. Branches: BR_R repo, BR_N name, BR_SHA, BR_K kind, BR_A age, BR_PFX, BR_LISTED,
# BR_WT (its worktree's index or -1). Worktrees: WT_R, WT_P path, WT_TOK, WT_BI branch index or -1, WT_K, WT_HA/WT_IA
# (HEAD/index ages), WT_DIRTY, WT_LOCK, WT_PRUN, WT_HERE.
kit_reset() {
  BR_R=() BR_N=() BR_SHA=() BR_K=() BR_A=() BR_PFX=() BR_LISTED=() BR_WT=()
  WT_R=() WT_P=() WT_TOK=() WT_BI=() WT_K=() WT_HA=() WT_IA=() WT_DIRTY=() WT_LOCK=() WT_PRUN=() WT_HERE=()
  KIT_REPOS=() HERE_DIR=""
}
# addbr <repo> <name> <kind> <age> <sha> <prefix 0|1> <listed 0|1>: a branch's facts (its ref is made later).
addbr() {
  BR_R+=("$1"); BR_N+=("$2"); BR_K+=("$3"); BR_A+=("$4"); BR_SHA+=("$5"); BR_PFX+=("$6"); BR_LISTED+=("$7"); BR_WT+=(-1)
}
# tip <repo>: TK, TA and TS (kind, age, sha) for a new entry; a U tip is a commit of its own, so nothing holds it.
tip() {
  rnd 4; TK=${KINDS[RN]}; rnd 4; TA=${AGES[RN]}
  if [[ $TK == U ]]; then mkc TS "$1" "${TIP[M10]}" "$TA" "u$G"; else TS=${TIP[$TK$TA]}; fi
}
# gen_repo <repo> <prefix> <web|""> <want here 0|1>: one generated repo, its facts appended to the kit's.
gen_repo() {
  local r=$1 p=$2 web=$3 want_here=$4 i0 prev="" a i n k nm d path ups="" pfx listed bi
  local -a cand=() pref=()
  mkrepo "$r" "$web"
  KIT_REPOS+=("$r"); N_REPOS=$(( N_REPOS + 1 ))
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  declare -gA TIP=()
  prev=$i0; for a in 20 10 5 1; do mkc prev "$r" "$prev" "$a" "m$a"; TIP[M$a]=$prev; done
  prev=${TIP[M1]}; for a in 20 10 5 1; do mkc prev "$r" "$prev" "$a" "r$a"; TIP[R$a]=$prev; done
  prev=${TIP[M10]}; for a in 20 10 5 1; do mkc prev "$r" "$prev" "$a" "s$a"; TIP[S$a]=$prev; done
  ups="update refs/heads/main ${TIP[M1]}"$'\n'"create refs/remotes/origin/main ${TIP[R1]}"$'\n'
  G=$(( G + 1 ))
  addbr "$r" "${p}stack$G" S 1 "${TIP[S1]}" 1 1
  addbr "$r" "${p}low$G" S 10 "${TIP[S10]}" 1 1
  # Branches with no worktree.
  rnd 3; n=$(( 4 + RN ))
  for (( k = 0; k < n; k++ )); do
    G=$(( G + 1 )); tip "$r"
    rnd 10
    if (( RN < 5 )); then nm="worktree-b$G"; pfx=0 listed=1
      rnd 5; (( RN == 0 )) && nm="worktree-o'k-b$G"
    elif (( RN < 8 )); then nm="${p}b$G"; pfx=1 listed=1
    else nm="topic-b$G"; pfx=0 listed=0; fi
    addbr "$r" "$nm" "$TK" "$TA" "$TS" "$pfx" "$listed"
  done
  # Worktrees: the branch facts first (refs before worktree add), then the worktrees.
  rnd 3; n=$(( 3 + RN ))
  local -a wstart=(); local w0=${#WT_P[@]}
  for (( k = 0; k < n; k++ )); do
    G=$(( G + 1 )); tip "$r"
    d="wtd${G}x"; rnd 4; (( RN == 0 )) && d="wtd${G}x it's \"q\""
    path="$r/.claude/worktrees/$d"
    rnd 20
    if (( RN < 10 )); then nm="worktree-k$G"; pfx=0; rnd 4; (( RN == 0 )) && nm="worktree-say\"hi\"-k$G"
    elif (( RN < 13 )); then nm="${p}w$G"; pfx=1
    elif (( RN < 15 )); then nm="topic-w$G"; pfx=0
    else nm=""; pfx=0; fi
    bi=-1
    if [[ -n $nm ]]; then addbr "$r" "$nm" "$TK" "$TA" "$TS" "$pfx" 1; bi=$(( ${#BR_N[@]} - 1 )); BR_WT[bi]=${#WT_P[@]}; fi
    WT_R+=("$r"); WT_P+=("$path"); WT_TOK+=("wtd${G}x"); WT_BI+=("$bi"); WT_K+=("$TK")
    wstart+=("$TS")
    rnd 4; WT_HA+=("${AGES[RN]}"); rnd 5; if (( RN == 0 )); then WT_IA+=(1); else WT_IA+=("${WT_HA[-1]}"); fi
    rnd 100; if (( RN < 12 )); then WT_PRUN+=(1); else WT_PRUN+=(0); fi
    rnd 100; if (( ! WT_PRUN[-1] && RN < 20 )); then WT_DIRTY+=(1); else WT_DIRTY+=(0); fi
    rnd 100; if (( ! WT_PRUN[-1] && RN < 15 )); then WT_LOCK+=(1); else WT_LOCK+=(0); fi
    WT_HERE+=(0)
  done
  for (( i = 0; i < ${#BR_N[@]}; i++ )); do
    [[ ${BR_R[i]} == "$r" ]] && ups+="create refs/heads/${BR_N[i]} ${BR_SHA[i]}"$'\n'
  done
  refs "$r" "${ups%$'\n'}"
  for (( i = w0; i < ${#WT_P[@]}; i++ )); do
    if (( WT_BI[i] >= 0 )); then wtaddb "$r" "${WT_P[i]}" "${BR_N[WT_BI[i]]}"
    else wtaddd "$r" "${WT_P[i]}" "${wstart[i - w0]}"; fi
    (( WT_DIRTY[i] )) && printf 'synthetic\n' > "${WT_P[i]}/scratch ${WT_TOK[i]}.txt"
    if (( WT_LOCK[i] )); then git -C "$r" worktree lock --reason "synthetic lock ${WT_TOK[i]}" "${WT_P[i]}" || setup_fail "lock ${WT_P[i]}"; fi
    wtage "${WT_P[i]}" "${WT_HA[i]}" "${WT_IA[i]}"
    (( WT_PRUN[i] )) && rm -rf -- "${WT_P[i]}"
    (( WT_PRUN[i] )) || cand+=("$i")
  done
  # The checkout tidy runs in: sometimes a linked worktree, preferably one R8 would otherwise remove.
  if (( want_here && ${#cand[@]} )); then
    for i in "${cand[@]}"; do
      bi=${WT_BI[i]}; pfx=0; (( bi >= 0 )) && pfx=${BR_PFX[bi]}
      if (( WT_HA[i] >= 20 && WT_IA[i] >= 20 && ! WT_DIRTY[i] && ! WT_LOCK[i] )) && held "${WT_K[i]}" "$pfx"; then pref+=("$i"); fi
    done
    (( ${#pref[@]} )) && cand=("${pref[@]}")
    rnd "${#cand[@]}"; i=${cand[RN]}
    WT_HERE[i]=1; HERE_DIR=${WT_P[i]}
  fi
}
# model <days>: from the kit's facts, AL maps each command line R8 allows to "<step> <repo>", and FB lists every
# entry it doesn't (its repo, its name as the script would print it, and why), for the messages.
model() {
  local days=$1 i j r pfx st
  declare -gA AL=() KEPT=() PR=()
  FB=()
  for (( i = 0; i < ${#WT_P[@]}; i++ )); do
    r=${WT_R[i]}; j=${WT_BI[i]}; pfx=0; (( j >= 0 )) && pfx=${BR_PFX[j]}
    st=0; (( WT_HA[i] >= days && WT_IA[i] >= days )) && st=1
    if (( WT_PRUN[i] )); then PR[$r]=1; COV[prunable]=1
    elif (( st && ! WT_DIRTY[i] && ! WT_LOCK[i] && ! WT_HERE[i] )) && held "${WT_K[i]}" "$pfx"; then
      PR[$r]=1; AL["$(remove_line "$r" "${WT_P[i]}")"]="1 $r"; COV[removable]=1
    else
      KEPT[$i]=1
      FB+=("$r"$'\t'"$(q "${WT_P[i]}")"$'\t'"worktree (stale $st, dirty ${WT_DIRTY[i]}, locked ${WT_LOCK[i]}, this checkout ${WT_HERE[i]}, kind ${WT_K[i]})")
    fi
    (( WT_DIRTY[i] )) && COV[dirty]=1; (( WT_LOCK[i] )) && COV[locked]=1; (( WT_HERE[i] )) && COV[here]=1
    (( j < 0 )) && COV[detached]=1; (( st )) || COV[fresh]=1
  done
  for r in "${!PR[@]}"; do AL["$(prune_line "$r")"]="2 $r"; done
  for (( j = 0; j < ${#BR_N[@]}; j++ )); do
    r=${BR_R[j]}
    (( BR_LISTED[j] )) && N_ENTRIES=$(( N_ENTRIES + 1 ))
    COV[br${BR_K[j]}]=1
    st=0; (( BR_A[j] >= days )) && st=1
    if (( BR_LISTED[j] && st )) && held "${BR_K[j]}" "${BR_PFX[j]}" && ! { (( BR_WT[j] >= 0 )) && [[ -n "${KEPT[${BR_WT[j]}]:-}" ]]; }; then
      AL["$(del_line "$r" "${BR_N[j]}" "${BR_SHA[j]}")"]="3 $r"; COV[deletable]=1
    else
      FB+=("$r"$'\t'"$(q "${BR_N[j]}")"$'\t'"branch (listed ${BR_LISTED[j]}, stale $st, kind ${BR_K[j]}, prefix ${BR_PFX[j]})")
      if (( BR_PFX[j] && st )) && [[ ${BR_K[j]} == S ]]; then N_D4=$(( N_D4 + 1 )); fi
    fi
  done
  for r in "${KIT_REPOS[@]}"; do
    FB+=("$r"$'\t'"main"$'\t'"the base branch" "$r"$'\t'"remove $(q "$r")"$'\t'"the main checkout")
  done
  N_ENTRIES=$(( N_ENTRIES + ${#WT_P[@]} ))
  N_FORBID=$(( N_FORBID + ${#FB[@]} ))
}
# r11 <label>: every command line of SCRIPT is one AL allows, after an echo, in remove/prune/delete order per repo,
# none twice. SAFE=0 when any isn't (then the script isn't run).
r11() {
  local lbl=$1 i c v st rp f hits
  local -A last=() seen=()
  SAFE=1
  for (( i = 0; i < ${#S_CMD[@]}; i++ )); do
    c=${S_CMD[i]}; N_CMDS=$(( N_CMDS + 1 ))
    if [[ -n "${AL[$c]+x}" ]]; then
      ok; v=${AL[$c]}; st=${v%% *}; rp=${v#* }
      if (( st >= ${last[$rp]:-0} )); then ok; else out="line: $c"; bad "$lbl: R8's order per repo: remove, then prune, then delete"; fi
      last[$rp]=$st
      if [[ -z "${seen[$c]:-}" ]]; then ok; else out="line: $c"; bad "$lbl: no command line twice"; fi
      seen[$c]=1
    else
      SAFE=0; hits=""
      for f in "${FB[@]}"; do
        IFS=$'\t' read -r rp v st <<<"$f"
        [[ ( "$c" == *" $v" || "$c" == *" $v "* ) && "$c" == *"$(q "$rp")"* ]] && hits+="  names ${v} in ${rp##*/}: ${st}"$'\n'
      done
      out="line: $c"$'\n'"${hits:-  (an entry the generator didn't make, or not R8's form)}"
      bad "$lbl: R11: every command line names only entries R8 allows"
    fi
  done
}
# snap <repo> <file>: the repo's facts, one a line, each led by its key and a tab. B:<branch> for a local branch, W:<path>
# for a linked worktree (its list entry, its per-worktree HEAD and index, its files), O: for everything else (other
# refs, the main checkout's list entry, HEAD, index and files outside .claude/worktrees).
snap() {
  local r=$1 refs wl x ref sha blk="" p="" first=1 gl gd w
  local -a wts=()
  refs=$(refs_of "$r") || return 1
  wl=$(git --no-optional-locks -C "$r" worktree list --porcelain -z | tr '\0' '\n') || return 1
  {
    while IFS=' ' read -r ref sha; do
      [[ -n $ref ]] || continue
      if [[ $ref == refs/heads/* ]]; then printf 'B:%s\t%s\n' "${ref#refs/heads/}" "$sha"; else printf 'O:\t%s %s\n' "$ref" "$sha"; fi
    done <<<"$refs"
    printf 'O:\tHEAD %s\n' "$(cat "$r/.git/HEAD")"
    printf 'O:\tindex %s %s\n' "$(stat -c %Y "$r/.git/index")" "$(sha256sum < "$r/.git/index")"
    while IFS= read -r x; do
      if [[ -z $x ]]; then
        if [[ -n $p ]]; then
          if (( first )); then printf 'O:\twt %s\n' "$blk"; else printf 'W:%s\twt %s\n' "$p" "$blk"; wts+=("$p"); fi
          first=0
        fi
        blk="" p=""; continue
      fi
      [[ $x == 'worktree '* ]] && p=${x#worktree }
      blk+="$x|"
    done <<<"$wl"$'\n'
    find "$r" -mindepth 1 \( -path "$r/.git" -o -path "$r/.claude/worktrees" \) -prune -o -printf 'O:\tf %P %y %T@\n'
    for w in ${wts[@]+"${wts[@]}"}; do
      [[ -d "$w" ]] || continue
      find "$w" -mindepth 1 -printf "W:$w\tf %P %y %T@\n" 2>/dev/null
      find "$w" -type f -print0 | xargs -0 -r sha256sum | sed "s|^|W:$w\th |"
      IFS= read -r gl < "$w/.git"; gd=${gl#gitdir: }
      for x in HEAD index; do printf 'W:%s\tg %s %s %s\n' "$w" "$x" "$(stat -c %Y "$gd/$x")" "$(sha256sum < "$gd/$x")"; done
    done
  } > "$2"
}
# verdicts: from the listing OUT, LV_WT[i] and LV_BR[j] are 1 for the entries listed `clean up`.
verdicts() {
  local i j lines n
  LV_WT=() LV_BR=()
  for (( i = 0; i < ${#WT_P[@]}; i++ )); do
    lines=$(N="${WT_TOK[i]}" awk 'index($0, ENVIRON["N"])' <<<"$OUT")
    n=0; [[ -n $lines ]] && n=$(wc -l <<<"$lines")
    if (( n == 1 )); then ok; else out=$OUT; bad "$LBL: one listing row for ${WT_TOK[i]} (found $n)"; fi
    LV_WT[i]=0; [[ $(sed -E 's/[[:space:]]+$//' <<<"$lines") == *'clean up' ]] && LV_WT[i]=1
  done
  for (( j = 0; j < ${#BR_N[@]}; j++ )); do
    LV_BR[j]=0
    (( BR_LISTED[j] )) || continue
    lines=$(N="$(q "${BR_N[j]}")" awk '$1 == ENVIRON["N"]' <<<"$OUT")
    n=0; [[ -n $lines ]] && n=$(wc -l <<<"$lines")
    if (( n == 1 )); then ok; else out=$OUT; bad "$LBL: one listing row for branch ${BR_N[j]} (found $n)"; fi
    [[ $(sed -E 's/[[:space:]]+$//' <<<"$lines") == *'clean up' ]] && LV_BR[j]=1
  done
}
# prop_kit <label> <run dir> <days>: R11 and R12 for the kit just generated.
prop_kit() {
  local lbl=$1 run=$2 days=$3 r i j k n=0 gone
  LBL=$lbl
  model "$days"
  lst "$run" --days "$days"
  code "$lbl: the listing exits 0" 0
  verdicts
  gen "$run" --no-sessions --days "$days"
  code "$lbl: tidy --script exits 0" 0
  if (( ${#S_CMD[@]} )); then fmt_check; else empty_form "$lbl: nothing to clean"; fi
  r11 "$lbl"
  # R12: run it in place, and compare.
  for (( k = 0; k < ${#KIT_REPOS[@]}; k++ )); do snap "${KIT_REPOS[k]}" "$WORK/snap-before-$k" || setup_fail "snapshot of ${KIT_REPOS[k]}"; done
  if (( ! SAFE )); then bad "$lbl: R12: the script wasn't run (R11 failed)"; return 0; fi
  N_RUN=$(( N_RUN + 1 ))
  run_script "$SFILE"
  code "$lbl: R12: the script exits 0" 0
  if (( ${#S_CMD[@]} )); then eq "$lbl: R12: it prints Done. last" "$(tail -n 1 <<<"$SOUT")" "Done."; fi
  for (( k = 0; k < ${#KIT_REPOS[@]}; k++ )); do
    r=${KIT_REPOS[k]}
    gone=""
    for (( i = 0; i < ${#WT_P[@]}; i++ )); do [[ ${WT_R[i]} == "$r" ]] && (( LV_WT[i] )) && gone+="W:${WT_P[i]}"$'\n'; done
    for (( j = 0; j < ${#BR_N[@]}; j++ )); do [[ ${BR_R[j]} == "$r" ]] && (( LV_BR[j] )) && gone+="B:${BR_N[j]}"$'\n'; done
    printf '%s' "$gone" > "$WORK/gone-$k"
    awk -F'\t' 'FILENAME == ARGV[1] { if ($0 != "") g[$0] = 1; next } !($1 in g)' "$WORK/gone-$k" "$WORK/snap-before-$k" \
      | sort > "$WORK/snap-want-$k" || setup_fail "the expected snapshot of $r"
    snap "$r" "$WORK/snap-after-$k" || setup_fail "snapshot of $r after the script"
    sort -o "$WORK/snap-after-$k" "$WORK/snap-after-$k"
    if diff "$WORK/snap-want-$k" "$WORK/snap-after-$k" > "$WORK/snap-diff" 2>&1; then ok
    else out="< what the listing's verdicts leave, > what the script left"$'\n'"$(head -n 20 "$WORK/snap-diff")"; bad "$lbl: R12: exactly the clean up entries go in ${r##*/}, and nothing else changes"; fi
  done
  lst "$run" --days "$days"
  n=$(grep -cE 'clean up[[:space:]]*$' <<<"$OUT"); n=${n:-0}
  eq "$lbl: R12: re-listing finds nothing to clean up" "$n" 0
}

PROP_WEB=${TIDY_PROP_WEB:-10} PROP_WS=${TIDY_PROP_WS:-2}
for MOCK in web workspace; do
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"
  PFX=$("$KI" get BRANCH_PREFIX) || PFX=""
  if [[ $MOCK == web ]]; then
    for (( K = 1; K <= PROP_WEB; K++ )); do
      kit_reset
      D="$WORK/gen-web-$K"; (( K % 4 == 0 )) && D="$WORK/gen web $K \"q\" it's"
      rnd 3; gen_repo "$D" "$PFX" web "$(( RN == 0 ))"
      rnd 4; DAYS=${DAYSET[RN]}
      prop_kit "web kit $K (seed $SEED, --days $DAYS${HERE_DIR:+, run in a linked worktree})" "${HERE_DIR:-$D}" "$DAYS"
    done
  else
    for (( K = 1; K <= PROP_WS; K++ )); do
      kit_reset
      D="$WORK/gen-ws-$K"; mkws "$D"
      for (( J = 1; J <= 5; J++ )); do
        NM="pkg-$J"; (( J == 3 )) && NM="pkg $J \"q\" it's"
        WANT=0; (( K % 2 == 1 && J == 2 )) && WANT=1
        gen_repo "$D/src/$NM" "$PFX" "" "$WANT"
      done
      rnd 4; DAYS=${DAYSET[RN]}
      prop_kit "workspace $K (seed $SEED, --days $DAYS${HERE_DIR:+, run in a linked worktree})" "${HERE_DIR:-$D}" "$DAYS"
    done
  fi
done

# The generator covered what R11 names, and the property's size bound.
LBL="R11/R12 generator (seed $SEED)"
if (( N_REPOS >= 20 )); then ok; else out="repos: $N_REPOS"; bad "$LBL: at least 20 generated repos"; fi
if (( N_ENTRIES >= 200 )); then ok; else out="entries: $N_ENTRIES"; bad "$LBL: at least 200 generated entries"; fi
if (( N_D4 > 0 )); then ok; else bad "$LBL: D-4 A's case (a stale prefix branch only a prefix branch holds) is in the forbidden set"; fi
for c in removable prunable dirty locked here detached fresh deletable brM brR brS brU; do
  if [[ -n "${COV[$c]:-}" ]]; then ok; else bad "$LBL: the generated kits hold a $c entry"; fi
done
if (( SHOW )); then echo "# R11/R12: $N_REPOS repos, $N_ENTRIES entries, $N_FORBID forbidden ($N_D4 by D-4 A), $N_CMDS command lines, $N_RUN scripts run"; fi

seed_note
finish
