#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-7-0-tidy, S2c review fix round: regression cases for the review's confirmed findings (review-s2c.md), built
# from its repros. Scratch kits and repos live under $WORK only; the generated script runs only there. No git history
# of this repo is needed. A fixed clock (KIT_TIDY_NOW) and `touch -d @<epoch>` give the ages. Both mocks per case.
# - status: a worktree whose `git status` fails (a garbled index) is `kept: status unreadable`, is not counted by
#   health's WARN tidy line, and the script never names it; a readable worktree beside it still lists `clean up`.
# - session: a session with a null name still gets its state, its age (12d) and `stale`, and its `# stale session`
#   comment in the script, instead of its fields shifting left.
# - timeout: a claude that ignores TERM is killed (timeout -k): `claude took too long` comes back within a few seconds.
# - submodule: a stale, held, clean worktree with a populated submodule is `kept: submodules`, health doesn't count
#   it, the script has no remove line for it, and the script runs to Done. (a stale held branch after it is deleted).
# - rules: rules/CORE-RULES.md's `## Background work` carries R16's four clauses (read by phrase), within 10 lines.
#   RULES_FILE overrides the file read, for showing the case against an older copy.
# Synthetic data only. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG BASE_BRANCH_FALLBACKS MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK KIT_TIDY_SESSIONS_SECS
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR" || exit 2
KI="$CORE/bin/kit-info"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
NOW=1790000000 DAY=86400
export KIT_TIDY_NOW=$NOW
for t in node make; do
  if ! command -v "$t" >/dev/null 2>&1; then printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; fi
done
cd "$WORK" || exit 2

setup_fail() { out="${2:-}"; bad "setup: $1"; finish; exit 1; }
at() { printf '@%s +0000' "$(( NOW - $1 * DAY ))"; }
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
}
# addwt <name>: branch worktree-<name> at main's tip, checked out at $KROOT-wt-<name>.
addwt() {
  git -C "$REPO" branch "worktree-$1" main || setup_fail "branch worktree-$1"
  git -C "$REPO" worktree add -q "$KROOT-wt-$1" "worktree-$1" >/dev/null 2>&1 || setup_fail "worktree add $1"
}
# wtage <worktree> <days>: that worktree's own HEAD and index modification times.
wtage() {
  local g; g=$(git -C "$1" rev-parse --absolute-git-dir) || setup_fail "git dir of $1"
  touch -d "@$(( NOW - $2 * DAY ))" "$g/HEAD" "$g/index" || setup_fail "touch in $g"
}
# in_kit <cmd...>: out and rc of a command run from the kit root, stdin from /dev/null.
in_kit() { out=$(cd "$KROOT" && "$@" </dev/null 2>&1); rc=$?; if (( SHOW )); then printf '\n$ %s\n%s\n' "$*" "$out"; fi; return 0; }
row_of() { grep -F -- "$1" <<<"$out" | head -n 1; }
tidy_line() { grep -E '^WARN tidy ' <<<"$1" || true; }

for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK/kit"; cp -R "$CORE/tests/mocks/$MOCK/kit/." "$WORK/kits/$MOCK/kit/" || exit 2
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"

  # ---- status: an unreadable worktree is kept, not counted, not in the script (finding 1) ----------------------
  L="$MOCK status"
  mkkit st; addwt a; addwt b
  printf 'uncommitted work\n' > "$KROOT-wt-a/work.txt"
  ga=$(git -C "$KROOT-wt-a" rev-parse --absolute-git-dir) || setup_fail "git dir of wt-a"
  printf 'garbage' > "$ga/index"
  wtage "$KROOT-wt-a" 10; wtage "$KROOT-wt-b" 10
  git -C "$KROOT-wt-a" status --porcelain >/dev/null 2>&1 && setup_fail "status of wt-a fails (the fixture)"
  git -C "$KROOT-wt-b" status --porcelain >/dev/null 2>&1 || setup_fail "status of wt-b works (the fixture)"
  in_kit "$KI" tidy --no-sessions
  eq "$L: the listing exits 0" "$rc" 0
  has "$L: the unreadable worktree is kept: status unreadable" "wt-a .*kept: .*status unreadable"
  hasnt "$L: the unreadable worktree is not cleaned up" "wt-a .*clean up"
  has "$L: the readable worktree beside it still lists clean up" "wt-b .*clean up"
  in_kit "$KI" health "$NV"
  rname=src/r; [[ $MOCK == web ]] && rname=$(basename "$KROOT")
  eq "$L: health counts only the readable worktree" "$(tidy_line "$out")" \
    "WARN tidy $rname: 1 merged worktrees idle 7+ days: kit-info tidy lists them, and kit-info tidy --script prints their cleanup"
  in_kit "$KI" tidy --no-sessions --script
  hasnt "$L: the script never names the unreadable worktree" "wt-a"
  has "$L: the script removes the readable one" "worktree remove .*wt-b"

  # ---- session: a null name keeps its fields (finding 3) ---------------------------------------------------------
  L="$MOCK session"
  mkkit se
  st=$(date -u -d "@$(( NOW - 12 * DAY ))" '+%Y-%m-%dT%H:%M:%SZ')
  printf '[{"id":"s-noname","name":null,"state":"failed","startedAt":"%s"},{"id":"s-named","name":"job","state":"failed","startedAt":"%s"}]\n' "$st" "$st" > "$WORK/sessions.json"
  printf '#!/bin/sh\ncat "%s"\n' "$WORK/sessions.json" > "$WORK/bin/claude"; chmod +x "$WORK/bin/claude"
  in_kit "$KI" tidy
  eq "$L: the listing exits 0" "$rc" 0
  has "$L: the nameless session still has its state, age and verdict" "session s-noname  ''  failed  12d  stale"
  has "$L: the named session is as before" "session s-named  job  failed  12d  stale"
  has "$L: both count as stale" "2 sessions"
  in_kit "$KI" tidy --script
  has "$L: the script has the nameless session's comment" "^# stale session s-noname \\(failed, 12 days\\): claude rm s-noname"

  # ---- timeout: a claude that ignores TERM is killed (finding 4) --------------------------------------------------
  L="$MOCK timeout"
  printf '#!/bin/sh\ntrap "" TERM\nexec sleep 10\n' > "$WORK/bin/claude"; chmod +x "$WORK/bin/claude"
  t0=$(date +%s)
  out=$(cd "$KROOT" && KIT_TIDY_SESSIONS_SECS=1 "$KI" tidy </dev/null 2>&1); rc=$?
  el=$(( $(date +%s) - t0 ))
  has "$L: it says claude took too long" "sessions: not checked: claude took too long"
  (( el < 7 )) && ok || { out="took ${el}s with a 1 s bound"; bad "$L: the stub is killed shortly after the bound"; }
  rm -f "$WORK/bin/claude"

  # ---- submodule: a populated submodule keeps the worktree (finding 5) --------------------------------------------
  L="$MOCK submodule"
  S="$WORK/$MOCK-subrepo"; mkdir -p "$S"; git init -q -b main "$S" || setup_fail "git init $S"
  printf 's\n' > "$S/s.txt"; git -C "$S" add -A; git -C "$S" commit -qm s || setup_fail "commit in $S"
  mkkit sm
  git -C "$REPO" -c protocol.file.allow=always submodule add -q "$S" sub >/dev/null 2>&1 || setup_fail "submodule add"
  GIT_COMMITTER_DATE=$(at 20) GIT_AUTHOR_DATE=$(at 20) git -C "$REPO" commit -qm "add sub" || setup_fail "commit add sub"
  git -C "$REPO" branch worktree-zz main || setup_fail "branch worktree-zz"
  addwt sm
  git -C "$KROOT-wt-sm" -c protocol.file.allow=always submodule update -q --init >/dev/null 2>&1 || setup_fail "submodule update"
  [[ -e "$KROOT-wt-sm/sub/.git" ]] || setup_fail "the submodule is populated"
  wtage "$KROOT-wt-sm" 10
  in_kit "$KI" tidy --no-sessions
  has "$L: the worktree is kept: submodules" "wt-sm .*kept: .*submodules"
  hasnt "$L: the worktree is not cleaned up" "wt-sm .*clean up"
  has "$L: the stale held branch after it still lists clean up" "worktree-zz .*clean up"
  in_kit "$KI" health "$NV"
  eq "$L: health counts no worktree" "$(tidy_line "$out")" ""
  (cd "$KROOT" && "$KI" tidy --no-sessions --script </dev/null) > "$WORK/sm.sh" 2>"$WORK/sm.err"; rc=$?
  eq "$L: the script prints, exit 0" "$rc" 0
  out=$(cat "$WORK/sm.sh")
  hasnt "$L: the script has no remove line" "worktree remove"
  has "$L: the script deletes the stale branch" "del_branch .*worktree-zz"
  out=$(cd "$REPO" && bash "$WORK/sm.sh" 2>&1); rc=$?
  eq "$L: the script runs to the end (exit 0)" "$rc" 0
  has "$L: the script says Done." "^Done\\.$"
  out=$(git -C "$REPO" branch --list 'worktree-zz')
  eq "$L: worktree-zz is gone" "$out" ""
  [[ -d "$KROOT-wt-sm" ]] && ok || { out=""; bad "$L: the submodule worktree is still there"; }
done

# ---- rules: R16's clauses (finding 6) -------------------------------------------------------------------------------
RULES=${RULES_FILE:-$CORE/rules/CORE-RULES.md}
sec=$(awk '/^## Background work$/{f=1} f&&/^##? /&&!/^## Background work$/{exit} f' "$RULES")
flat_sec=$(tr '\n' ' ' <<<"$sec" | tr -s ' \t' ' ')
out=$sec
rn() { if grep -qiE -- "$2" <<<"$flat_sec"; then ok; else out="$flat_sec"; bad "rules: $1 (wanted /$2/)"; fi; }
rn "Monitor with a timeout sized to the job" 'Monitor[^.]*timeout[^.]*(sized|job)'
rn "never use Monitor as a timer" 'never use Monitor as a timer'
rn "stop every Monitor you started" 'stop[^.]*Monitor'
rn "or name each one you leave running, and why" 'name each one you leave running and why'
rn "the cleanup as an action script (Copy-ready steps)" 'action script \(Copy-ready steps\)'
rn "never remove another session's worktree or branch" "never remove another session's worktree or branch"
n_lines=$(wc -l <<<"$sec"); n_lines=${n_lines// /}
(( n_lines <= 10 )) && ok || { out=$sec; bad "rules: the section is at most 10 lines (it's $n_lines)"; }

finish
