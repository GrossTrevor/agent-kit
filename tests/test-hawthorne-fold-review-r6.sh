#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and the deleter's own lines
# core-hawthorne-fold, fix round 6 (docs/proposals/core-hawthorne-fold-review-s6b-r6.md, R6-1 and R6-2, D-5 A): the
# fold's two listings (hw_fold_held's find of <common>/worktrees, hw_repo_dirty's git status -z) read nothing another
# process can unlink, so a concurrent process that deletes every tmp.* file in the fold's TMPDIR makes the fold refuse,
# never read "nothing holds" or "clean". On scratch copies of both mocks with RUN_FOLD_FIXUPS=on appended, each with a
# run made as tests/test-hawthorne-fold-review-r5.sh makes one; the fold acts in the web mock's one repo, or in the
# workspace mock's src/pkga. The deleter loops `rm -f "$dir"/tmp.*` while the fold runs with TMPDIR=<dir>; a setup
# check proves it is live before each fold. A race is probabilistic, so each race case runs RACE_N times (default 4)
# on each mock; against the round 5 code, race folds and racedirty loses the edit on most of them.
# - race (R6-1): a linked worktree `hold`, detached at the base, holds the range's oldest commit (ALPHA) in its own
#   refs/worktree/hold; clean tree; the deleter runs. Want: exit 3, refused at check 8 (held, or can't list), so no
#   rebase ran: the ship branch, its reflog and the tree are unchanged, and hold still holds ALPHA.
# - racedirty (R6-2): hold holds nothing; a.txt has an uncommitted line; the deleter runs. Want: exit 3, refused at
#   check 6 (not clean, or can't read), the ship branch and its reflog unchanged, and the uncommitted line still in a.txt.
# - intact under the deleter: hold holds nothing, clean tree, the deleter runs. Want: exit 0, the ship branch moved, its
#   tree the same as before, recorded as folded.
# - intact: the same without the deleter, as a baseline.
# Synthetic data only. Scratch branches: trunk, ship/<slug> (web) or feature/<slug> (workspace). SHOW=1 prints each
# hawthorne call's output, KEEP=1 keeps $WORK, RACE_N sets the iterations of each race case.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MORNING_ACTIONS_TEMPLATE REVIEW_UNIT MOCK_CALL_LOG USER_LABEL
unset CHECK_WORKSPACE_REPOS KIT_STATUS_NOW RUN_FOLD_FIXUPS BRANCH_PREFIX GIT_SEQUENCE_EDITOR GIT_EDITOR
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
unset GIT_NAMESPACE GIT_REPLACE_REF_BASE GIT_GRAFT_FILE GIT_SHALLOW_FILE GIT_NO_REPLACE_OBJECTS GIT_CEILING_DIRECTORIES
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=fold-demo
RACE_N=${RACE_N:-4}
[[ "$RACE_N" =~ ^[1-9][0-9]?$ ]] || { echo "Bail out! RACE_N must be 1-99"; exit 2; }

# ---- The deleter: always stopped and waited for, also when a step bails ---------------------------------------------
DPID=""
stop_deleter() {  # touch the stop file and wait; kill it if it doesn't stop
  [[ -n "$DPID" ]] || return 0
  touch "$WORK/racestop" 2>/dev/null || kill "$DPID" 2>/dev/null
  wait "$DPID" 2>/dev/null
  DPID=""
}
trap 'if [[ -n "$DPID" ]]; then kill "$DPID" 2>/dev/null; wait "$DPID" 2>/dev/null; fi' EXIT
bail() { stop_deleter; echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands ---------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/c" "$WORK/tpl" "$WORK/race"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (3 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
# deleter.sh <dir> <stop file> <test pid>: delete every tmp.* file in <dir> until the stop file exists or the test is gone
printf '%s\n' '#!/usr/bin/env bash' 'shopt -s nullglob' \
  'while [[ ! -e "$2" ]] && kill -0 "$3" 2>/dev/null; do for f in "$1"/tmp.*; do rm -f -- "$f"; done; done' > "$WORK/deleter.sh"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

start_deleter() {  # start_deleter <dir>: the deleter on <dir>, then prove it is live (a tmp.* probe disappears)
  local d=$1 i
  mkdir -p "$d" || bail "can't make $d"
  rm -f "$WORK/racestop"
  bash "$WORK/deleter.sh" "$d" "$WORK/racestop" "$$" 2>/dev/null & DPID=$!
  : > "$d/tmp.probe" || bail "can't write $d/tmp.probe"
  for (( i = 0; i < 200; i++ )); do [[ -e "$d/tmp.probe" ]] || break; sleep 0.05; done
  if [[ ! -e "$d/tmp.probe" ]]; then ok; else out=""; bad "fixture $L: the deleter removes tmp.* files in $d"; fi
}

mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || bail "can't copy the $m mock"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
KW=$(mkkit web-on web RUN_FOLD_FIXUPS=on) || exit 2
KWS=$(mkkit ws-on workspace RUN_FOLD_FIXUPS=on) || exit 2

NOW=1893456000
declare -a XENV=()  # extra environment for one hawthorne call
hw() {  # hw <args...>: hawthorne from $P with $A (and $XENV), stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env "${XENV[@]}" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s hawthorne %s  (in %s)\n%s\nexit %s\n' "${XENV[*]}" "$*" "$P" "$out" "$rc"; fi
  return 0
}
approve() {  # init, sync and approve the spec in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1) || bail "kit-status init/sync/set $SLUG in $P"
}
spec_files() {  # spec_files <specs dir>: requirements and a two-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: the first part\n- `verify`: `true`\n### T2\n- `goal`: the second part\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n| T2 | S | - | - | the second part |\n' > "$1/$SLUG/plan.md"
}
runfile() { printf '%s\n' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"; }
cmt() {  # cmt <repo> <file> <line> <subject>: append a line to a file and commit it
  printf '%s\n' "$3" >> "$1/$2"
  if ! git -C "$1" add -- "$2" || ! git -C "$1" commit -q -m "$4"; then bail "can't commit in $1"; fi
}
five() {  # five <repo>: three commits, then a fixup! of the first and one of the second
  cmt "$1" a.txt alpha-1 "add alpha"; cmt "$1" b.txt beta-1 "add beta"; cmt "$1" c.txt gamma-1 "add gamma"
  cmt "$1" a.txt alpha-2 "fixup! add alpha"; cmt "$1" b.txt beta-2 "fixup! add beta"
}
nrecs() { jq --arg s "$SLUG" '[.specs[] | select(.slug == $s) | (.folds // [])[]] | length' "$J"; }
lastrec() { jq -r --arg s "$SLUG" '[.specs[] | select(.slug == $s) | (.folds // [])[]] | last | '"$1" "$J"; }
first() { printf '%s\n' "${1%%$'\n'*}"; }  # the first line of a captured output
oldest() { local l; l=$(git -C "$R" rev-list --reverse "$S0..refs/heads/$SHIP") || bail "rev-list in $R"; first "$l"; }
reflog() { git -C "$R" reflog show --format='%H %gs' "refs/heads/$SHIP" 2>&1; }
status() { git -C "$R" status --porcelain=v1 --untracked-files=all 2>&1; }
mkhold() {  # mkhold <holds|none>: the linked worktree `hold`, detached at the base; holds ALPHA in refs/worktree/hold
  WT="$R/.claude/worktrees/hold"
  git -C "$R" worktree add -q --detach "$WT" "$S0" >/dev/null 2>&1 || bail "worktree add hold in $R"
  if [[ "$1" == holds ]]; then
    git -C "$WT" update-ref refs/worktree/hold "$ALPHA" || bail "update-ref in $WT"
    eq "fixture $L: hold's own refs/worktree/hold holds the range's oldest commit" "$(git -C "$WT" rev-parse refs/worktree/hold 2>&1)" "$ALPHA"
  else
    eq "fixture $L: hold's own refs/worktree are empty" "$(git -C "$WT" for-each-ref --format='%(refname)' refs/worktree 2>&1)" ""
  fi
}

# =====================================================================================================================
# Templates, made once and copied for each case
# =====================================================================================================================
# The web mock: one repo on trunk with the spec approved and committed, preflight passed, then the run, the ship
# branch and T1 started (WSHIPT).
P="$WORK/tpl/web-pre" A=$KW
new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
git -C "$P" add -A; git -C "$P" commit -qm kit
spec_files "$P/docs/specs"; approve
git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
hw preflight "$SLUG"; (( rc == 0 )) || bail "preflight (web): $out"
P="$WORK/tpl/web-ship"; cp -a "$WORK/tpl/web-pre" "$P"
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; (( rc == 0 )) || bail "init (web): $out"
git -C "$P" switch -q -c "ship/$SLUG" || bail "can't make ship/$SLUG"
hw task "$SLUG" T1 start; (( rc == 0 )) || bail "T1 start (web): $out"
WSHIPT=$P

# The workspace mock: three repos under src/, specs at a root outside any repo, preflight passed, the run, and
# src/pkga on feature/<slug> when T1 starts (src/pkgb and src/pkgc stay on trunk).
P="$WORK/tpl/ws-pre" A=$KWS
mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
for r in pkga pkgb pkgc; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
spec_files "$P/specs"; approve
hw preflight "$SLUG"; (( rc == 0 )) || bail "preflight (workspace): $out"
P="$WORK/tpl/ws-ship"; cp -a "$WORK/tpl/ws-pre" "$P"
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; (( rc == 0 )) || bail "init (workspace): $out"
git -C "$P/src/pkga" switch -q -c "feature/$SLUG" || bail "can't make feature/$SLUG"
hw task "$SLUG" T1 start; (( rc == 0 )) || bail "T1 start (workspace): $out"
SSHIPT=$P

use() {  # use <mock> <case>: a fresh copy of the mock's template; sets P, A, J, SHIP, R (the repo), NAME (its key), S0
  P="$WORK/c/$2-$1"
  if [[ "$1" == web ]]; then
    cp -a "$WSHIPT" "$P" || bail "can't copy $WSHIPT"
    A=$KW SHIP="ship/$SLUG" R=$P NAME=.
  else
    cp -a "$SSHIPT" "$P" || bail "can't copy $SSHIPT"
    A=$KWS SHIP="feature/$SLUG" R="$P/src/pkga" NAME=src/pkga
  fi
  J=$(runfile); S0=$(git -C "$R" rev-parse refs/heads/trunk)
  [[ "$(jq -r --arg s "$SLUG" --arg n "$NAME" '.specs[] | select(.slug == $s) | .starts[$n].sha // ""' "$J")" == "$S0" ]] \
    || bail "the template's start for $NAME isn't trunk ($J)"
}

# =====================================================================================================================
# The cases, on both mocks: race and racedirty RACE_N times each, then intact under the deleter, then intact
# =====================================================================================================================
for m in web workspace; do
  cases=()
  for (( k = 1; k <= RACE_N; k++ )); do cases+=("race:$k" "racedirty:$k"); done
  cases+=("intactdel:1" "intact:1")
  for c in "${cases[@]}"; do
    v=${c%%:*} k=${c#*:}
    use "$m" "$v-$k"
    L="$v ($m, $k)"
    five "$R"; ALPHA=$(oldest)
    XENV=()
    case "$v" in
      race) mkhold holds ;;
      racedirty|intactdel|intact) mkhold none ;;
    esac
    if [[ "$v" == racedirty ]]; then
      printf 'uncommitted\n' >> "$R/a.txt" || bail "can't edit $R/a.txt"
      eq "fixture $L: a.txt has an uncommitted change" "$(status)" " M a.txt"
    else
      eq "fixture $L: the tree is clean" "$(status)" ""
    fi
    PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP") NR=$(nrecs)
    PRETREE=$(git -C "$R" rev-parse "$PRE^{tree}") PRELOG=$(reflog)
    TD="$WORK/race/$m-$v-$k"
    if [[ "$v" != intact ]]; then start_deleter "$TD"; XENV=(TMPDIR="$TD"); fi
    hw fold "$SLUG"
    stop_deleter; XENV=()
    now=$(git -C "$R" rev-parse "refs/heads/$SHIP")
    case "$v" in
      race)
        code "$L: a commit of the range held by hold, with tmp.* files deleted under the fold: exit 3" 3
        eq "$L: $SHIP unchanged" "$now" "$PRE"
        eq "$L: no rebase ran ($SHIP's reflog unchanged)" "$(reflog)" "$PRELOG"
        eq "$L: the tree is still clean" "$(status)" ""
        eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
        eq "$L: recorded as refused, for $NAME and $SHIP" "$(lastrec '[.outcome, .repo, .branch] | join(" ")')" "refused $NAME $SHIP"
        why=$(lastrec '.reason')
        if [[ "$why" == "the range is held by "* || "$why" == "can't list the refs and worktrees that might hold the range" ]]; then ok
        else out="reason: $why"; bad "$L: refused at check 8 (held, or can't list), never read as nothing holds"; fi
        eq "$L: hold's refs/worktree/hold still holds the commit" "$(git -C "$WT" rev-parse refs/worktree/hold 2>&1)" "$ALPHA" ;;
      racedirty)
        code "$L: an uncommitted change, with tmp.* files deleted under the fold: exit 3" 3
        eq "$L: $SHIP unchanged" "$now" "$PRE"
        eq "$L: no rebase ran ($SHIP's reflog unchanged)" "$(reflog)" "$PRELOG"
        eq "$L: the uncommitted line is still in a.txt" "$(grep -cx uncommitted "$R/a.txt" 2>&1)" 1
        eq "$L: a.txt is still changed and uncommitted" "$(status)" " M a.txt"
        eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
        eq "$L: recorded as refused, for $NAME and $SHIP" "$(lastrec '[.outcome, .repo, .branch] | join(" ")')" "refused $NAME $SHIP"
        why=$(lastrec '.reason')
        if [[ "$why" == "the tree isn't clean: "* || "$why" == "can't read the tree's state" ]]; then ok
        else out="reason: $why"; bad "$L: refused at check 6 (not clean, or can't read), never read as clean"; fi ;;
      intactdel|intact)
        code "$L: an intact worktree holding nothing, clean tree: the fold folds: exit 0" 0
        if [[ "$now" != "$PRE" ]]; then ok; else out="$SHIP still at $PRE"$'\n'"$out"; bad "$L: $SHIP moved"; fi
        eq "$L: $SHIP's tree is the same as before" "$(git -C "$R" rev-parse "$now^{tree}")" "$PRETREE"
        eq "$L: no fixup! left" "$(git -C "$R" log --format=%s "$S0..refs/heads/$SHIP" | grep -c '^fixup!')" 0
        eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
        eq "$L: recorded as folded, from the pre-fold sha to where $SHIP is now" \
          "$(lastrec '[.outcome, .repo, .branch, .before, .after] | join(" ")')" "folded $NAME $SHIP $PRE $now"
        eq "$L: hold is still detached at the base" "$(git -C "$WT" rev-parse HEAD 2>&1)" "$S0" ;;
    esac
  done
done

finish
