#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters
# core-hawthorne-fold, fix round 3 (plan.md T10; docs/proposals/core-hawthorne-fold-review-s6-r2.md, H1 and H3): the
# fold reads only a worktree's own refs. A linked worktree counts as holding the range unless git's own dir for it is
# an admin dir whose gitdir file points back at <path>/.git. On scratch copies of both mocks with RUN_FOLD_FIXUPS=on
# appended, each with a run made as tests/test-hawthorne-fold-review-r2.sh makes one; the fold acts in the web mock's
# one repo, or in the workspace mock's src/pkga. In each case a linked worktree `hold`, under .claude/worktrees/ in
# that repo, detached at the base, holds the range's oldest commit in its own refs/worktree ref.
# - H1 decoy: hold's .git file is rewritten to point at another linked worktree's admin dir (`decoy`). git reads hold
#   as its own toplevel, but its refs/worktree as decoy's. The fold is refused (exit 3), recorded, changes nothing.
# - H1 main: the same, with hold's .git file pointing at the main repo's git dir.
# - H1 gone (control, fix round 2's G4): hold's .git file removed. Refused.
# - H3 gitdir: hold intact, the fold run with GIT_DIR=<repo>/.git in its environment, so `git -C hold` reads the
#   main repo's per-worktree refs while --show-toplevel still prints hold. Refused. In the workspace GIT_DIR reaches
#   every repo's git (src/pkgb and src/pkgc are read as src/pkga too), so each new record must be a refusal, one of
#   them for src/pkga, and src/pkga unchanged.
# - H3 control: the same worktree, no GIT_DIR. Refused.
# - Intact: a linked worktree detached at the base holding nothing in its own refs. The fold still folds: exit 0,
#   the ship branch moved, its tree the same as before, recorded as folded.
# Synthetic data only. Scratch branches: trunk, ship/<slug> (web) or feature/<slug> (workspace). SHOW=1 prints each
# hawthorne call's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MORNING_ACTIONS_TEMPLATE REVIEW_UNIT MOCK_CALL_LOG USER_LABEL
unset CHECK_WORKSPACE_REPOS KIT_STATUS_NOW RUN_FOLD_FIXUPS BRANCH_PREFIX GIT_SEQUENCE_EDITOR GIT_EDITOR
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=fold-demo
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands ---------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/c" "$WORK/tpl"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (3 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || bail "can't copy the $m mock"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
KW=$(mkkit web-on web RUN_FOLD_FIXUPS=on)
KWS=$(mkkit ws-on workspace RUN_FOLD_FIXUPS=on)

NOW=1893456000
XGD=""  # GIT_DIR for one hawthorne call (H3)
hw() {  # hw <args...>: hawthorne from $P with $A, stdout and stderr in $out, the exit in $rc
  local -a e=()
  NOW=$((NOW + 60))
  [[ -z "$XGD" ]] || e=("GIT_DIR=$XGD")
  out=$(cd "$P" && env "${e[@]}" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s hawthorne %s  (in %s)\n%s\nexit %s\n' "${e[*]}" "$*" "$P" "$out" "$rc"; fi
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
snap() {  # snap <repo> <ship>: what "nothing changed" compares
  local r=$1 b=$2
  printf 'sha %s\n' "$(git -C "$r" rev-parse --verify -q "refs/heads/$b")"
  printf 'tree %s\n' "$(git -C "$r" rev-parse --verify -q "refs/heads/$b^{tree}")"
  printf 'head %s %s\n' "$(git -C "$r" symbolic-ref -q --short HEAD || echo DETACHED)" "$(git -C "$r" rev-parse --verify -q HEAD)"
  printf 'reflog\n%s\n' "$(git -C "$r" reflog show --format='%H %gs' "refs/heads/$b" 2>&1)"
  printf 'refs\n%s\n' "$(git -C "$r" for-each-ref --format='%(refname) %(objectname)')"
  printf 'index\n%s\n' "$(git -C "$r" ls-files -s 2>&1)"
  printf 'status\n%s\n' "$(git -C "$r" status --porcelain=v1 --untracked-files=all)"
}
nrecs() { jq --arg s "$SLUG" '[.specs[] | select(.slug == $s) | (.folds // [])[]] | length' "$J"; }
lastrec() { jq -r --arg s "$SLUG" '[.specs[] | select(.slug == $s) | (.folds // [])[]] | last | '"$1" "$J"; }
first() { printf '%s\n' "${1%%$'\n'*}"; }  # the first line of a captured output
oldest() { local l; l=$(git -C "$R" rev-list --reverse "$S0..refs/heads/$SHIP") || bail "rev-list in $R"; first "$l"; }
SNAP="" NR=0
before() { SNAP=$(snap "$R" "$SHIP"); NR=$(nrecs); }
refused() {  # refused <label>: the last fold exited 3, recorded a refusal for $NAME, and changed nothing in $R
  local L=$1 o=$out
  code "$L: exit 3" 3
  eq "$L: nothing changed" "$(snap "$R" "$SHIP")" "$SNAP"
  eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
  eq "$L: recorded as refused, for $NAME and $SHIP" "$(lastrec '[.outcome, .repo, .branch] | join(" ")')" "refused $NAME $SHIP"
  out=$o
}
newrecs() { jq -r --arg s "$SLUG" --argjson n "$NR" '[.specs[] | select(.slug == $s) | (.folds // [])[]] | .[$n:][] | [.outcome, .repo, .branch] | join(" ")' "$J"; }
refused_ws() {  # refused_ws <label>: like refused, when GIT_DIR reached every repo of the workspace: each new record
  # is a refusal, one of them for $NAME (the other repos are read as $NAME's, so they are refused too)
  local L=$1 o=$out n
  code "$L: exit 3" 3
  eq "$L: nothing changed" "$(snap "$R" "$SHIP")" "$SNAP"
  n=$(newrecs)
  eq "$L: no new record but a refusal" "$(grep -v '^refused ' <<<"$n" || true)" ""
  out=$n; has "$L: a refusal recorded for $NAME and $SHIP" "^refused $NAME $SHIP\$"
  out=$o
}
held_by_hold() {  # held_by_hold <label>: hold's refs/worktree/hold, read through the main repo, still holds the commit
  eq "$1" "$(git -C "$R" rev-parse worktrees/hold/refs/worktree/hold 2>&1)" "$ALPHA"
}
hold() {  # hold: the five commits, and the linked worktree `hold` detached at the base holding the oldest in its own ref
  five "$R"; ALPHA=$(oldest)
  WT="$R/.claude/worktrees/hold"
  git -C "$R" worktree add -q --detach "$WT" "$S0" >/dev/null 2>&1 || bail "worktree add hold in $R"
  git -C "$WT" update-ref refs/worktree/hold "$ALPHA" || bail "update-ref in $WT"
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
# H1: hold's .git file points at another worktree's admin dir (decoy) or the main git dir (main), or is gone (control)
# =====================================================================================================================
for m in web workspace; do
  for v in decoy main gone; do
    use "$m" "h1-$v"
    hold
    case "$v" in
      decoy) git -C "$R" worktree add -q --detach "$R/.claude/worktrees/decoy" "$S0" >/dev/null 2>&1 || bail "worktree add decoy in $R"
             printf 'gitdir: %s\n' "$R/.git/worktrees/decoy" > "$WT/.git" || bail "can't write $WT/.git" ;;
      main)  printf 'gitdir: %s\n' "$R/.git" > "$WT/.git" || bail "can't write $WT/.git" ;;
      gone)  rm -f "$WT/.git" || bail "can't remove $WT/.git" ;;
    esac
    top=$(git -C "$WT" rev-parse --show-toplevel 2>&1) || top="(failed: $top)"
    own=$(git -C "$WT" for-each-ref --format='%(refname)' refs/worktree 2>&1) || own="(failed: $own)"
    if [[ "$v" == gone ]]; then
      eq "fixture H1 gone ($m): git reads hold's directory as the main checkout" "$top" "$R"
    else
      eq "fixture H1 $v ($m): git reads hold as its own toplevel (fix round 2's check passes)" "$top" "$WT"
      eq "fixture H1 $v ($m): hold's refs/worktree, read from hold, are some other worktree's (none)" "$own" ""
    fi
    held_by_hold "fixture H1 $v ($m): hold's refs/worktree/hold, read through the main repo, holds the range's oldest commit"
    before
    hw fold "$SLUG"
    refused "H1 $v ($m): a commit of the range held by hold's own refs/worktree ref"
    held_by_hold "H1 $v ($m): hold's refs/worktree/hold still holds the commit"
  done
done

# =====================================================================================================================
# H3: hold intact, the fold run with GIT_DIR=<repo>/.git in its environment (and the control, without it)
# =====================================================================================================================
for m in web workspace; do
  for v in gitdir control; do
    use "$m" "h3-$v"
    hold
    top=$(env GIT_DIR="$R/.git" git -C "$WT" rev-parse --show-toplevel 2>&1) || top="(failed: $top)"
    own=$(env GIT_DIR="$R/.git" git -C "$WT" for-each-ref --format='%(refname)' refs/worktree 2>&1) || own="(failed: $own)"
    eq "fixture H3 ($m): with GIT_DIR set, git reads hold as its toplevel" "$top" "$WT"
    eq "fixture H3 ($m): with GIT_DIR set, hold's refs/worktree read from hold are the main checkout's (none)" "$own" ""
    eq "fixture H3 ($m): hold's own refs/worktree/hold holds the range's oldest commit" "$(git -C "$WT" rev-parse refs/worktree/hold 2>&1)" "$ALPHA"
    before
    if [[ "$v" == gitdir ]]; then XGD="$R/.git"; fi
    hw fold "$SLUG"; XGD=""
    if [[ "$v" == gitdir && "$m" == workspace ]]; then
      refused_ws "H3 $v ($m): a commit of the range held by an intact worktree's own refs/worktree ref"
    else
      refused "H3 $v ($m): a commit of the range held by an intact worktree's own refs/worktree ref"
    fi
    eq "H3 $v ($m): hold's refs/worktree/hold still holds the commit" "$(git -C "$WT" rev-parse refs/worktree/hold 2>&1)" "$ALPHA"
  done
done

# =====================================================================================================================
# Intact: a linked worktree detached at the base, holding nothing in its own refs: the fold still folds
# =====================================================================================================================
for m in web workspace; do
  use "$m" intact
  five "$R"
  WT="$R/.claude/worktrees/idle"
  git -C "$R" worktree add -q --detach "$WT" "$S0" >/dev/null 2>&1 || bail "worktree add idle in $R"
  eq "fixture intact ($m): the worktree's own refs/worktree are empty" "$(git -C "$WT" for-each-ref --format='%(refname)' refs/worktree 2>&1)" ""
  PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP") NR=$(nrecs)
  PRETREE=$(git -C "$R" rev-parse "$PRE^{tree}")
  hw fold "$SLUG"
  code "intact ($m): the fold folds with an intact linked worktree that holds nothing: exit 0" 0
  now=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  if [[ "$now" != "$PRE" ]]; then ok; else out="$SHIP still at $PRE"$'\n'"$out"; bad "intact ($m): $SHIP moved"; fi
  eq "intact ($m): $SHIP's tree is the same as before" "$(git -C "$R" rev-parse "$now^{tree}")" "$PRETREE"
  eq "intact ($m): one record more" "$(nrecs)" "$((NR + 1))"
  eq "intact ($m): recorded as folded, from the pre-fold sha to where $SHIP is now" \
    "$(lastrec '[.outcome, .repo, .branch, .before, .after] | join(" ")')" "folded $NAME $SHIP $PRE $now"
  eq "intact ($m): the worktree is still detached at the base" "$(git -C "$WT" rev-parse HEAD 2>&1)" "$S0"
done

finish
