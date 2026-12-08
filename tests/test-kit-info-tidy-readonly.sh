#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-tidy T6 (tasks.md T5; R13 [PROPERTY], R8's "write no file", R14; design §2): no form of kit-info tidy
# changes anything, on both mocks (each copied to $WORK/kits/<mock>/kit, KIT_ADAPTER pointing at the copy; the prefix
# from `kit-info get BRANCH_PREFIX`).
# - A seeded generator (TIDY_SEED, printed on failure) makes at least 20 repos per mock: web, 20 kits of one repo;
#   workspace, 4 workspaces of 5 repos (one tidy call covers five). Each repo: main over commits 1 to 20 days old,
#   origin/main beyond it, a stack of <prefix> branches, branches worktree-*, <prefix>*, topic-*, and 2 to 4 linked
#   worktrees, fresh or stale (touch -d @<epoch> on their HEAD and index), clean or dirty, locked or not, prunable,
#   detached, some named with spaces and quotes. Every third kit runs tidy from inside a linked worktree.
# - Per kit, four runs: `tidy`, `tidy --script`, `tidy --days 0` and `tidy --no-sessions`. Before the first and after
#   each, a snapshot of every repo: each ref and its target, HEAD, `git worktree list --porcelain`, `git config --list
#   --show-origin`, every path in the checkout and its linked worktrees with its type, size and modification time and
#   each file's sha256, `find .git -printf '%P %T@\n'` and each .git file's sha256 (so every HEAD and index, content
#   and time). In a workspace, the root's own files too. Each snapshot must equal the one before. Each run exits 0.
# - A stub claude (written here into $WORK/bin, never tests/stub-claude.sh) lists one stale and one fresh session; it
#   is called by every run but --no-sessions (so the session path ran), and records its calls outside every repo.
# - One run a kit, in turn (so each of the four forms is watched on several kits), goes through a recording git first
#   on PATH: every git call has optional locks off (GIT_OPTIONAL_LOCKS=0 in its environment, or
#   --no-optional-locks), and is a read-only command: rev-parse, rev-list, for-each-ref, merge-base, status, log, show,
#   show-ref, cat-file, ls-files, ls-tree, describe, name-rev, diff*, check-ref-format, check-ignore, var, version,
#   count-objects, `worktree list`, `config` reading (--get*, --list, get, list), `symbolic-ref` reading (one name, no
#   -d), `branch` listing (no write flag; no name unless --list). The recording saw a `worktree list` (so tidy's git
#   calls went through it).
# Clock: KIT_TIDY_NOW (epoch seconds). Synthetic data only, every tree under $WORK. Needs no git history of this repo.
# SHOW=1 prints each command's output; TIDY_SEED=<n> reruns the generator with another seed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG BASE_BRANCH_FALLBACKS KIT_TIDY_SESSIONS_SECS GIT_OPTIONAL_LOCKS
KI="$CORE/bin/kit-info"
NOW=1790000000 DAY=86400 HOUR=3600
export KIT_TIDY_NOW=$NOW
SEED=${TIDY_SEED:-4242}
[[ "$SEED" =~ ^[0-9]+$ ]] || { echo "TIDY_SEED must be a whole number"; exit 2; }
cd "$WORK" || exit 2

# ---- Helpers --------------------------------------------------------------------------------------------------------
seed_note() { if (( fail )); then echo "# generator seed $SEED (TIDY_SEED=$SEED bash tests/test-kit-info-tidy-readonly.sh reruns it)"; fi; }
setup_fail() { out="${2:-}"; bad "setup: $1"; seed_note; finish; exit 1; }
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
mkws() { mkdir -p "$1/.wskit"; printf 'BASE_BRANCH=main\n' > "$1/.wskit/kit.conf"; }
refs() { git -C "$1" update-ref --stdin <<<"$2" || setup_fail "refs in $1" "$2"; }
wtaddb() { git -C "$1" worktree add -q "$2" "$3" >/dev/null 2>&1; [[ -f "$2/.git" ]] || setup_fail "worktree add $2 ($3) in $1"; }
wtaddd() { git -C "$1" worktree add -q --detach "$2" "$3" >/dev/null 2>&1; [[ -f "$2/.git" ]] || setup_fail "worktree add --detach $2 in $1"; }
# wtage <path> <HEAD days ago> <index days ago>: the per-worktree HEAD's and index's modification times.
wtage() {
  local gl gd
  IFS= read -r gl < "$1/.git" || setup_fail "the .git file of $1"
  gd=${gl#gitdir: }
  [[ -f "$gd/HEAD" && -f "$gd/index" ]] || setup_fail "no HEAD or index in $gd"
  touch -d "@$(( NOW - $2 * DAY ))" "$gd/HEAD"; touch -d "@$(( NOW - $3 * DAY ))" "$gd/index"
}
RNG=$SEED
rnd() { RNG=$(( (RNG * 1103515245 + 12345) % 2147483648 )); RN=$(( (RNG / 65536) % $1 )); }  # RN in 0..<n>-1
AGES=(20 10 5 1) KINDS=(M R S U)
G=0

# The claude stub: one stale (12 days) and one fresh (2 days) session; each call recorded in $WORK/claude-calls.
iso() { date -u -d "@$1" '+%Y-%m-%dT%H:%M:%SZ'; }
write_stub() {
  local s f
  cat > "$WORK/bin/claude" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> '$WORK/claude-calls'
cat '$WORK/stub.json'
EOF
  chmod +x "$WORK/bin/claude" || setup_fail "chmod the claude stub"
  s=$(iso "$(( NOW - 12 * DAY - HOUR ))") || setup_fail "the stale session's date"
  f=$(iso "$(( NOW - 2 * DAY - HOUR ))") || setup_fail "the fresh session's date"
  printf '[{"id":"synth-stale-1","name":"old-job","kind":"background","state":"failed","startedAt":"%s"},{"id":"synth-fresh-1","name":"new-job","kind":"background","state":"running","startedAt":"%s"}]\n' \
    "$s" "$f" > "$WORK/stub.json"
}
write_stub

# The recording git, first on PATH only for the watched run: one line a call, GIT_OPTIONAL_LOCKS's value (or unset),
# a tab, then each argument followed by \037.
REALGIT=$(type -P git) || setup_fail "no git on PATH"
mkdir -p "$WORK/gitwrap"
cat > "$WORK/gitwrap/git" <<EOF
#!/bin/sh
{ printf '%s\t' "\${GIT_OPTIONAL_LOCKS-unset}"; for a in "\$@"; do printf '%s\037' "\$a"; done; printf '\n'; } >> '$WORK/git-calls'
exec '$REALGIT' "\$@"
EOF
chmod +x "$WORK/gitwrap/git" || setup_fail "chmod the recording git"
# git_audit: each recorded call that doesn't have optional locks off, or isn't a read-only command, one a line.
git_audit() {
  awk -F'\t' '
    function show(   k, s) { s = "git"; for (k = 1; k < n; k++) s = s " " a[k]; return s }
    {
      n = split($2, a, "\037"); nol = ($1 == "0"); i = 1
      while (i < n) {
        x = a[i]
        if (x == "--no-optional-locks") { nol = 1; i++; continue }
        if (x == "-C" || x == "-c" || x == "--git-dir" || x == "--work-tree" || x == "--namespace") { i += 2; continue }
        if (x == "--version") break
        if (x ~ /^-/) { i++; continue }
        break
      }
      sub_ = (i < n) ? a[i] : ""
      pos = 0; listing = 0; wflag = 0
      for (j = i + 1; j < n; j++) {
        y = a[j]
        if (y !~ /^-/) pos++
        if (y ~ /^(--list|-l|--show-current|--contains|--no-contains|--merged|--no-merged|--points-at)$/) listing = 1
        if (y ~ /^(-d|-D|--delete|-m|-M|--move|-c|-C|--copy|-f|--force|-u|--set-upstream-to.*|--unset-upstream|--edit-description|-t|--track.*|--no-track)$/) wflag = 1
      }
      ok = 0
      if (sub_ ~ /^(rev-parse|rev-list|for-each-ref|merge-base|status|log|show|show-ref|cat-file|ls-files|ls-tree|describe|name-rev|diff|diff-files|diff-index|diff-tree|check-ref-format|check-ignore|var|version|--version|count-objects)$/) ok = 1
      else if (sub_ == "worktree") ok = (a[i + 1] == "list")
      else if (sub_ == "config") {
        rd = 0; wr = 0
        for (j = i + 1; j < n; j++) {
          if (a[j] ~ /^(--get|--get-all|--get-regexp|--get-urlmatch|--list|-l|get|list)$/) rd = 1
          if (a[j] ~ /^(--add|--unset|--unset-all|--replace-all|--rename-section|--remove-section|-e|--edit|set|unset|rename-section|remove-section|edit)$/) wr = 1
        }
        ok = rd && !wr
      }
      else if (sub_ == "symbolic-ref") ok = (pos <= 1 && !wflag)
      else if (sub_ == "branch") ok = (!wflag && (pos == 0 || listing))
      if (!nol) print "optional locks on: " show()
      if (!ok) print "not a read-only command: " show()
    }' "$WORK/git-calls"
}

# gen_repo <repo> <prefix> <web|""> <tag>: one generated repo. CAND gets its non-prunable linked worktrees.
gen_repo() {
  local r=$1 p=$2 web=$3 i0="" prev="" a k n nm d path ups="" tk ta ts="" ha ia
  declare -A tip=()
  mkrepo "$r" "$web"
  i0=$(git -C "$r" rev-parse HEAD) || setup_fail "HEAD of $r"
  prev=$i0; for a in 20 10 5 1; do mkc prev "$r" "$prev" "$a" "m$a"; tip[M$a]=$prev; done
  prev=${tip[M1]}; for a in 20 10 1; do mkc prev "$r" "$prev" "$a" "r$a"; tip[R$a]=$prev; done
  prev=${tip[M10]}; for a in 20 10 1; do mkc prev "$r" "$prev" "$a" "s$a"; tip[S$a]=$prev; done
  tip[R5]=${tip[R10]} tip[S5]=${tip[S10]}
  G=$(( G + 1 ))
  ups="update refs/heads/main ${tip[M1]}
create refs/remotes/origin/main ${tip[R1]}
create refs/heads/${p}stack$G ${tip[S1]}
create refs/heads/${p}low$G ${tip[S10]}
create refs/heads/topic-user$G ${tip[S5]}"
  # pick: tk/ta/ts for a new entry (a U tip is a commit of its own).
  pick() {
    rnd 4; tk=${KINDS[RN]}; rnd 4; ta=${AGES[RN]}
    if [[ $tk == U ]]; then mkc ts "$r" "${tip[M10]}" "$ta" "u$G"; else ts=${tip[$tk$ta]}; fi
  }
  rnd 2; n=$(( 2 + RN ))
  for (( k = 0; k < n; k++ )); do
    G=$(( G + 1 )); pick
    rnd 3; case $RN in 0) nm="worktree-b$G" ;; 1) nm="${p}b$G" ;; *) nm="worktree-o'k-b$G" ;; esac
    ups+=$'\n'"create refs/heads/$nm $ts"
  done
  local -a wp=() wb=() ws=()
  rnd 3; n=$(( 2 + RN ))
  for (( k = 0; k < n; k++ )); do
    G=$(( G + 1 )); pick
    d="wtd${G}x"; rnd 4; (( RN == 0 )) && d="wtd${G}x it's \"q\""
    rnd 5; case $RN in 0) nm="" ;; 1) nm="${p}w$G" ;; 2) nm="topic-w$G" ;; *) nm="worktree-k$G" ;; esac
    [[ -n $nm ]] && ups+=$'\n'"create refs/heads/$nm $ts"
    wp+=("$r/.claude/worktrees/$d"); wb+=("$nm"); ws+=("$ts")
  done
  refs "$r" "$ups"
  for (( k = 0; k < ${#wp[@]}; k++ )); do
    path=${wp[k]}
    if [[ -n ${wb[k]} ]]; then wtaddb "$r" "$path" "${wb[k]}"; else wtaddd "$r" "$path" "${ws[k]}"; fi
    rnd 4; ha=${AGES[RN]}; rnd 3; if (( RN == 0 )); then ia=1; else ia=$ha; fi
    rnd 10
    case $RN in
      0) printf 'synthetic\n' > "$path/scratch $G.txt" ;;
      1) git -C "$r" worktree lock --reason "synthetic lock $G" "$path" || setup_fail "lock $path" ;;
    esac
    wtage "$path" "$ha" "$ia"
    if (( RN == 2 )); then rm -rf -- "$path"; else CAND+=("$path"); fi
  done
}

# snap <repo>: every fact R13 names, one a line.
snap() {
  local r=$1 x
  x=$(git --no-optional-locks -C "$r" for-each-ref --format='%(refname) %(objectname) %(symref)') || { echo "for-each-ref failed in $r"; return 0; }
  printf 'refs\n%s\n' "$x"
  printf 'HEAD %s\n' "$(cat "$r/.git/HEAD")"
  x=$(git --no-optional-locks -C "$r" worktree list --porcelain) || { echo "worktree list failed in $r"; return 0; }
  printf 'worktrees\n%s\n' "$x"
  x=$(git --no-optional-locks -C "$r" config --list --show-origin) || { echo "config --list failed in $r"; return 0; }
  printf 'config\n%s\n' "$x"
  echo files
  find "$r" -mindepth 1 -path "$r/.git" -prune -o -printf '%P %y %s %T@\n' | LC_ALL=C sort
  find "$r" -path "$r/.git" -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum
  echo git-dir
  find "$r/.git" -printf '%P %T@\n' | LC_ALL=C sort
  find "$r/.git" -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum
}
# snap_kit <file>: snap of each repo of the kit (KREPOS), and in a workspace the root's own files (KWS).
snap_kit() {
  local r
  {
    for r in "${KREPOS[@]}"; do echo "== $r"; snap "$r"; done
    if [[ -n $KWS ]]; then echo "== $KWS"; find "$KWS" -mindepth 1 -path "$KWS/src/*" -prune -o -printf '%P %y %s %T@\n' | LC_ALL=C sort; fi
  } > "$1"
}
# check_kit <label> <run dir> <watched run 0-3>: the four runs, each followed by a snapshot equal to the one before.
NWATCH=0
check_kit() {
  local lbl=$1 run=$2 watch=$3 k f calls
  local -a forms=("" "--script" "--days 0" "--no-sessions") A=()
  snap_kit "$WORK/snap-0"
  [[ -s "$WORK/snap-0" ]] || setup_fail "$lbl: the first snapshot is empty"
  for (( k = 0; k < 4; k++ )); do
    f=${forms[k]}; read -ra A <<<"$f"
    : > "$WORK/claude-calls"; : > "$WORK/git-calls"
    if (( k == watch )); then
      out=$(cd "$run" && PATH="$WORK/gitwrap:$PATH" "$KI" tidy ${A[@]+"${A[@]}"} 2>&1); rc=$?
    else
      out=$(cd "$run" && "$KI" tidy ${A[@]+"${A[@]}"} 2>&1); rc=$?
    fi
    if (( SHOW )); then printf '\n$ (in %s) kit-info tidy %s\n%s\n' "$run" "$f" "$out"; fi
    code "$lbl: tidy ${f:-(no flags)} exits 0" 0
    snap_kit "$WORK/snap-1"
    if cmp -s "$WORK/snap-0" "$WORK/snap-1"; then ok
    else
      out=$(diff "$WORK/snap-0" "$WORK/snap-1" | head -n 20)
      bad "$lbl: R13: tidy ${f:-(no flags)} changes nothing (refs, worktree list, config, files, .git)"
      mv "$WORK/snap-1" "$WORK/snap-0"
    fi
    calls=$(wc -l < "$WORK/claude-calls"); calls=${calls// /}
    if [[ $f == --no-sessions ]]; then eq "$lbl: tidy --no-sessions doesn't call claude" "$calls" 0
    else
      if (( calls > 0 )); then ok; else bad "$lbl: tidy ${f:-(no flags)} asks claude for the sessions"; fi
    fi
    if (( k == watch )); then
      NWATCH=$(( NWATCH + 1 ))
      out=$(cat "$WORK/git-calls")
      if grep -qF $'worktree\037list\037' <<<"$out"; then ok; else bad "$lbl: tidy ${f:-(no flags)}'s git calls were recorded (a worktree list among them)"; fi
      out=$(git_audit)
      eq "$lbl: R13: every git call of tidy ${f:-(no flags)} is read-only, with optional locks off" "$out" ""
    fi
  done
}

for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK/kit"; cp -R "$CORE/tests/mocks/$MOCK/kit/." "$WORK/kits/$MOCK/kit/"
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"
  PFX=$("$KI" get BRANCH_PREFIX) || PFX=""
  [[ -n "$PFX" ]] || setup_fail "$MOCK: kit-info get BRANCH_PREFIX printed nothing"
  NREPO=0
  if [[ $MOCK == web ]]; then NKIT=20; else NKIT=4; fi
  for (( K = 1; K <= NKIT; K++ )); do
    CAND=() KREPOS=() KWS=""
    if [[ $MOCK == web ]]; then
      D="$WORK/ro-web-$K"; (( K % 5 == 0 )) && D="$WORK/ro web $K \"q\" it's"
      gen_repo "$D" "$PFX" web; KREPOS=("$D"); RUN=$D
    else
      D="$WORK/ro-ws-$K"; mkws "$D"; KWS=$D; RUN=$D
      for (( J = 1; J <= 5; J++ )); do
        NM="pkg-$J"; (( J == 4 )) && NM="pkg $J \"q\" it's"
        gen_repo "$D/src/$NM" "$PFX" ""; KREPOS+=("$D/src/$NM")
      done
    fi
    NREPO=$(( NREPO + ${#KREPOS[@]} ))
    if (( K % 3 == 0 && ${#CAND[@]} )); then rnd "${#CAND[@]}"; RUN=${CAND[RN]}; fi
    check_kit "$MOCK kit $K (seed $SEED${RUN:+, in ${RUN#"$WORK"/}})" "$RUN" "$(( (K - 1) % 4 ))"
  done
  if (( NREPO >= 20 )); then ok; else out="repos: $NREPO"; bad "$MOCK: R13 covers at least 20 generated repos"; fi
done
if (( NWATCH >= 8 )); then ok; else out="watched runs: $NWATCH"; bad "the recording git watched a run of every kit"; fi

seed_note
finish
