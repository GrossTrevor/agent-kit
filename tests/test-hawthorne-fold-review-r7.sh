#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the stubs' own lines and a plan's backticks
# core-hawthorne-fold, S6c round 7 (docs/proposals/core-hawthorne-fold-review-s6c-r7.md, R7-2): nothing tested the two
# exit-sentinel checks of fix round 6 (the `find-exit=0` check in hw_fold_held and the `status-exit=0` check in
# hw_repo_dirty). If a listing's producer fails, the fold must refuse, never read "nothing holds" or "clean". On scratch
# copies of both mocks with RUN_FOLD_FIXUPS=on appended, each with a run made as tests/test-hawthorne-fold-review-r6.sh
# makes one; the fold acts in the web mock's one repo, or in the workspace mock's src/pkga.
# - failfind: a linked worktree `hold` holds the range's oldest commit (ALPHA) in its own refs/worktree/hold, and a `find`
#   first on PATH prints nothing and exits 1. Want: exit 3, the ship branch unchanged, hold still holding ALPHA.
# - failstatus: a.txt has an uncommitted line, and a `git` first on PATH exits 128 on `status` with no output and runs the
#   real git otherwise. Want: exit 3, the ship branch unchanged, the line still in a.txt.
# - intact: the same range and tree with the real tools. Want: exit 0, the ship branch moved, recorded as folded.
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
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
unset GIT_NAMESPACE GIT_REPLACE_REF_BASE GIT_GRAFT_FILE GIT_SHALLOW_FILE GIT_NO_REPLACE_OBJECTS GIT_CEILING_DIRECTORIES
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=fold-demo
bail() { echo "Bail out! $*"; exit 2; }
REALGIT=$(command -v git) || bail "no git on PATH"

# ---- Stubs: claude (preflight asks it for --help), the kits' verify commands, and the two failing producers ----------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/c" "$WORK/tpl" "$WORK/failfind" "$WORK/failgit"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (3 repos)"' > "$WORK/bin/ws-verify"
# a find that prints nothing and exits 1
printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$WORK/failfind/find"
# a git that exits 128 on `status` with no output, and is the real git otherwise
printf '%s\n' '#!/usr/bin/env bash' 'for a in "$@"; do [[ "$a" == status ]] && exit 128; done' "exec $REALGIT \"\$@\"" > "$WORK/failgit/git"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify" "$WORK/failfind/find" "$WORK/failgit/git"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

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
oldest() { local l; l=$(git -C "$R" rev-list --reverse "$S0..refs/heads/$SHIP") || bail "rev-list in $R"; printf '%s\n' "${l%%$'\n'*}"; }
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
# The cases, on both mocks
# =====================================================================================================================
for m in web workspace; do
  for v in failfind failstatus intact; do
    use "$m" "$v"
    L="$v ($m)"
    five "$R"; ALPHA=$(oldest)
    XENV=()
    case "$v" in
      failfind) mkhold holds; XENV=(PATH="$WORK/failfind:$PATH") ;;
      failstatus) mkhold none; printf 'uncommitted\n' >> "$R/a.txt" || bail "can't edit $R/a.txt"
        eq "fixture $L: a.txt has an uncommitted change" "$(status)" " M a.txt"
        XENV=(PATH="$WORK/failgit:$PATH") ;;
      intact) mkhold none; eq "fixture $L: the tree is clean" "$(status)" "" ;;
    esac
    PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP") NR=$(nrecs)
    PRETREE=$(git -C "$R" rev-parse "$PRE^{tree}") PRELOG=$(reflog)
    hw fold "$SLUG"
    XENV=()
    now=$(git -C "$R" rev-parse "refs/heads/$SHIP")
    case "$v" in
      failfind)
        code "$L: the find that lists the worktrees fails: exit 3" 3
        eq "$L: $SHIP unchanged" "$now" "$PRE"
        eq "$L: no rebase ran ($SHIP's reflog unchanged)" "$(reflog)" "$PRELOG"
        eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
        eq "$L: recorded as refused, for $NAME and $SHIP" "$(lastrec '[.outcome, .repo, .branch] | join(" ")')" "refused $NAME $SHIP"
        eq "$L: refused because it can't list the refs and worktrees" "$(lastrec '.reason')" \
          "can't list the refs and worktrees that might hold the range"
        eq "$L: hold's refs/worktree/hold still holds the commit" "$(git -C "$WT" rev-parse refs/worktree/hold 2>&1)" "$ALPHA" ;;
      failstatus)
        code "$L: the git status that reads the tree fails: exit 3" 3
        eq "$L: $SHIP unchanged" "$now" "$PRE"
        eq "$L: no rebase ran ($SHIP's reflog unchanged)" "$(reflog)" "$PRELOG"
        eq "$L: the uncommitted line is still in a.txt" "$(grep -cx uncommitted "$R/a.txt" 2>&1)" 1
        eq "$L: a.txt is still changed and uncommitted" "$(status)" " M a.txt"
        eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
        eq "$L: recorded as refused, for $NAME and $SHIP" "$(lastrec '[.outcome, .repo, .branch] | join(" ")')" "refused $NAME $SHIP"
        eq "$L: refused because it can't read the tree's state" "$(lastrec '.reason')" "can't read the tree's state" ;;
      intact)
        code "$L: the real tools, nothing holds, clean tree: the fold folds: exit 0" 0
        if [[ "$now" != "$PRE" ]]; then ok; else out="$SHIP still at $PRE"$'\n'"$out"; bad "$L: $SHIP moved"; fi
        eq "$L: $SHIP's tree is the same as before" "$(git -C "$R" rev-parse "$now^{tree}")" "$PRETREE"
        eq "$L: no fixup! left" "$(git -C "$R" log --format=%s "$S0..refs/heads/$SHIP" | grep -c '^fixup!')" 0
        eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
        eq "$L: recorded as folded, from the pre-fold sha to where $SHIP is now" \
          "$(lastrec '[.outcome, .repo, .branch, .before, .after] | join(" ")')" "folded $NAME $SHIP $PRE $now" ;;
    esac
  done
done

finish
