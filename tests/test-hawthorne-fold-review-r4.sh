#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters
# core-hawthorne-fold, fix round 4 (docs/proposals/core-hawthorne-fold-review-s6b-r4.md, R4-1 to R4-4): the fold reads
# every worktree admin dir under the common dir itself, not a worktree through its directory, nor `worktree list`'s
# text, and it reads history without replace refs, grafts or a shallow file. On scratch copies of both mocks with
# RUN_FOLD_FIXUPS=on appended, each with a run made as tests/test-hawthorne-fold-review-r3.sh makes one; the fold acts
# in the web mock's one repo, or in the workspace mock's src/pkga. Each case wants the fold refused (exit 3), recorded
# as refused, and nothing changed, after a setup check that the layout really holds the range's oldest commit (ALPHA).
# - R4-1 (both mocks, gitdir-env web only): a linked worktree `hold`, detached at the base, holds ALPHA in its own
#   refs/worktree ref, and one more file makes fix round 3's back-pointer check pass: backptr-main (hold's .git names
#   the main git dir, and <repo>/.git/gitdir names hold/.git), fake-admin (hold's .git names a made-up admin dir whose
#   gitdir names hold/.git), decoy-backptr (hold's .git names decoy's admin dir, whose gitdir is edited to name
#   hold/.git), embedded (hold's .git is an embedded repo whose own gitdir file names itself), symlink-git (hold's .git
#   is a symlink to decoy's .git file), gitdir-env (GIT_DIR=<repo>/.git in the fold's environment, and
#   <repo>/.git/gitdir names hold/.git).
# - R4-2 (both mocks): hold intact; only its admin dir's gitdir file is edited to name the main checkout's .git
#   (admin-main) or removed (admin-gone), so `worktree list` doesn't list hold as itself.
# - R4-3 (both mocks): nl, a worktree whose path holds a newline and then `worktree <repo>`, detached at ALPHA itself.
#   No file is edited.
# - R4-4 (web): a branch `other` holds ALPHA through one commit O of its own, and a replace ref (git replace, or a file
#   under refs/replace), .git/info/grafts or .git/shallow hides that from git's ordinary history reads.
# The other side, which must still fold (exit 0, the ship branch moved, its tree the same as before, recorded as
# folded), on both mocks: intact (two intact linked worktrees holding nothing, one inside the repo, one outside),
# relative (one made with `git worktree add --relative-paths`, whose admin gitdir file is relative), and config (an
# intact one, with GIT_CONFIG_COUNT/GIT_CONFIG_KEY_0/GIT_CONFIG_VALUE_0 and GIT_CONFIG_PARAMETERS set to harmless
# config in the fold's environment, as Claude Code's sandbox sets them).
# Synthetic data only. Scratch branches: trunk, other, ship/<slug> (web) or feature/<slug> (workspace). SHOW=1 prints
# each hawthorne call's output, KEEP=1 keeps $WORK.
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

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands ---------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/c" "$WORK/tpl" "$WORK/x"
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
held_by_hold() {  # held_by_hold <label>: hold's refs/worktree/hold, read through the main repo's admin dir, holds ALPHA
  eq "$1" "$(git -C "$R" rev-parse worktrees/hold/refs/worktree/hold 2>&1)" "$ALPHA"
}
mkhold() {  # mkhold: the linked worktree `hold`, detached at the base, holding ALPHA in its own refs/worktree/hold
  WT="$R/.claude/worktrees/hold"
  git -C "$R" worktree add -q --detach "$WT" "$S0" >/dev/null 2>&1 || bail "worktree add hold in $R"
  git -C "$WT" update-ref refs/worktree/hold "$ALPHA" || bail "update-ref in $WT"
}
mkdecoy() {  # mkdecoy: another linked worktree `decoy`, detached at the base, holding nothing
  git -C "$R" worktree add -q --detach "$R/.claude/worktrees/decoy" "$S0" >/dev/null 2>&1 || bail "worktree add decoy in $R"
}
backptr_passes() {  # backptr_passes <label> [<VAR=value>...]: fix round 3's check passes for hold (with that environment):
  # git reads hold as its own toplevel, and the gitdir file in the git dir git reads for hold names hold/.git
  local L=$1 top gd bp; shift
  top=$(env "$@" git -C "$WT" rev-parse --show-toplevel 2>&1) || top="(failed: $top)"
  gd=$(env "$@" git -C "$WT" rev-parse --absolute-git-dir 2>&1) || gd="(failed: $gd)"
  bp=$(cat "$gd/gitdir" 2>&1) || bp="(no gitdir file)"
  eq "$L: git reads hold as its own toplevel" "$top" "$WT"
  if [[ "$bp" -ef "$WT/.git" ]]; then ok; else out="git dir: $gd"$'\n'"its gitdir file: $bp"; bad "$L: the gitdir file in hold's git dir names hold/.git"; fi
}
listed() {  # listed <label> <count> <line>: `worktree list --porcelain` in $R has <line> exactly <count> times
  local wl n
  wl=$(git -C "$R" worktree list --porcelain 2>&1) || wl="(failed: $wl)"
  n=$(grep -cxF -- "$3" <<<"$wl" || true)
  if [[ "$n" == "$2" ]]; then ok; else out="$n lines, in:"$'\n'"$wl"; bad "$1 ($2 times)"; fi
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
# R4-1, R4-2, R4-3: a worktree that holds ALPHA, which the fold reads through its directory or `worktree list`'s text
# =====================================================================================================================
for m in web workspace; do
  for v in backptr-main fake-admin decoy-backptr embedded symlink-git gitdir-env admin-main admin-gone nl; do
    [[ "$m:$v" != workspace:gitdir-env ]] || continue  # GIT_DIR reaches every repo of the workspace (r3's H3)
    use "$m" "r4-$v"
    five "$R"; ALPHA=$(oldest)
    XENV=()
    case "$v" in
      backptr-main)   # R4-1: H1 main, plus <repo>/.git/gitdir naming hold/.git
        mkhold
        printf 'gitdir: %s\n' "$R/.git" > "$WT/.git" || bail "can't write $WT/.git"
        printf '%s\n' "$WT/.git" > "$R/.git/gitdir" || bail "can't write $R/.git/gitdir" ;;
      fake-admin)     # R4-1: hold's .git names a made-up dir with HEAD, commondir and a gitdir file naming hold/.git
        mkhold
        F="$WORK/x/fake-$m"; mkdir -p "$F" || bail "can't make $F"
        printf '%s\n' "$S0" > "$F/HEAD"; printf '%s\n' "$R/.git" > "$F/commondir"; printf '%s\n' "$WT/.git" > "$F/gitdir"
        printf 'gitdir: %s\n' "$F" > "$WT/.git" || bail "can't write $WT/.git" ;;
      decoy-backptr)  # R4-1: H1 decoy, plus decoy's admin gitdir file edited to name hold/.git
        mkhold; mkdecoy
        printf 'gitdir: %s\n' "$R/.git/worktrees/decoy" > "$WT/.git" || bail "can't write $WT/.git"
        printf '%s\n' "$WT/.git" > "$R/.git/worktrees/decoy/gitdir" || bail "can't write decoy's gitdir file" ;;
      embedded)       # R4-1: hold's .git file replaced by an embedded repo using the main objects, its gitdir naming itself
        mkhold
        rm -f "$WT/.git" || bail "can't remove $WT/.git"
        git init -q "$WT" || bail "git init in $WT"
        printf '%s\n' "$R/.git/objects" > "$WT/.git/objects/info/alternates"
        printf '%s\n' "$WT/.git" > "$WT/.git/gitdir" ;;
      symlink-git)    # R4-1: hold's .git file replaced by a symlink to decoy's .git file (one change, as H1's)
        mkhold; mkdecoy
        rm -f "$WT/.git" || bail "can't remove $WT/.git"
        ln -s "$R/.claude/worktrees/decoy/.git" "$WT/.git" || bail "can't link $WT/.git" ;;
      gitdir-env)     # R4-1: H3 (GIT_DIR=<repo>/.git for the fold), plus <repo>/.git/gitdir naming hold/.git
        mkhold
        printf '%s\n' "$WT/.git" > "$R/.git/gitdir" || bail "can't write $R/.git/gitdir"
        XENV=("GIT_DIR=$R/.git") ;;
      admin-main)     # R4-2: hold intact; its admin dir's gitdir file edited to name the main checkout's .git
        mkhold
        printf '%s\n' "$R/.git" > "$R/.git/worktrees/hold/gitdir" || bail "can't write hold's gitdir file" ;;
      admin-gone)     # R4-2: hold intact; its admin dir's gitdir file removed
        mkhold
        rm -f "$R/.git/worktrees/hold/gitdir" || bail "can't remove hold's gitdir file" ;;
      nl)             # R4-3: an intact worktree d, then one at d's path, a newline and `worktree <repo>`, detached at ALPHA
        git -C "$R" worktree add -q --detach "$R/.claude/worktrees/d" "$S0" >/dev/null 2>&1 || bail "worktree add d in $R"
        WT="$R/.claude/worktrees/d"$'\n'"worktree $R"
        git -C "$R" worktree add -q --detach "$WT" "$ALPHA" >/dev/null 2>&1 || bail "worktree add (a path with a newline) in $R"
        git -C "$WT" update-ref refs/worktree/hold "$ALPHA" || bail "update-ref in the newline worktree" ;;
    esac
    L="$v ($m)"
    # setup: the layout reaches the hole it names, and the commit really is held
    case "$v" in
      admin-main|admin-gone)
        listed "fixture $L: worktree list doesn't list hold as itself" 0 "worktree $WT"
        eq "fixture $L: hold itself still reads its own refs/worktree/hold" "$(git -C "$WT" rev-parse refs/worktree/hold 2>&1)" "$ALPHA" ;;
      nl)
        listed "fixture $L: worktree list's text names the main checkout twice" 2 "worktree $R"
        eq "fixture $L: the newline worktree's HEAD is the range's oldest commit" "$(git -C "$WT" rev-parse HEAD 2>&1)" "$ALPHA" ;;
      gitdir-env) backptr_passes "fixture $L (with GIT_DIR)" "GIT_DIR=$R/.git" ;;
      *) backptr_passes "fixture $L" ;;
    esac
    if [[ "$v" == nl ]]; then
      eq "fixture $L: the newline worktree's own refs/worktree/hold holds the range's oldest commit" "$(git -C "$WT" rev-parse refs/worktree/hold 2>&1)" "$ALPHA"
    else
      held_by_hold "fixture $L: hold's refs/worktree/hold, read through the main repo, holds the range's oldest commit"
    fi
    before
    hw fold "$SLUG"; XENV=()
    refused "$L: a commit of the range held by a linked worktree"
    if [[ "$v" == nl ]]; then
      eq "$L: the newline worktree's HEAD is still the commit" "$(git -C "$WT" rev-parse HEAD 2>&1)" "$ALPHA"
    else
      held_by_hold "$L: hold's refs/worktree/hold still holds the commit"
    fi
  done
done

# =====================================================================================================================
# R4-4 (web): a branch `other` holds ALPHA through a commit O, hidden by a replace ref, grafts or a shallow file
# =====================================================================================================================
for v in replace replace-file grafts shallow; do
  use web "r4-$v"
  five "$R"; ALPHA=$(oldest)
  XENV=()
  O=$(git -C "$R" commit-tree -p "$ALPHA" -m "other work" "$ALPHA^{tree}") || bail "commit-tree O in $R"
  git -C "$R" update-ref refs/heads/other "$O" || bail "update-ref other in $R"
  L="$v (web)"
  eq "fixture $L: before the layout, other holds the range's oldest commit" \
    "$(git -C "$R" for-each-ref --contains "$ALPHA" --format='%(refname)' refs/heads/other 2>&1)" refs/heads/other
  case "$v" in
    replace)      git -C "$R" replace --graft "$O" "$S0" || bail "git replace in $R" ;;
    replace-file) G=$(git -C "$R" commit-tree -p "$S0" -m "other work" "$O^{tree}") || bail "commit-tree G in $R"
                  mkdir -p "$R/.git/refs/replace" || bail "can't make refs/replace"
                  printf '%s\n' "$G" > "$R/.git/refs/replace/$O" || bail "can't write the replace ref" ;;
    grafts)       printf '%s %s\n' "$O" "$S0" > "$R/.git/info/grafts" || bail "can't write info/grafts" ;;
    shallow)      printf '%s\n' "$O" > "$R/.git/shallow" || bail "can't write shallow" ;;
  esac
  eq "fixture $L: git's ordinary read no longer sees other holding it" \
    "$(git -C "$R" for-each-ref --contains "$ALPHA" --format='%(refname)' refs/heads/other 2>/dev/null)" ""
  raw=$(git -C "$R" --no-replace-objects cat-file commit "$O" 2>&1) || raw="(failed: $raw)"
  out=$raw; has "fixture $L: other's commit O, read raw, still has the range's oldest commit as its parent" "^parent $ALPHA\$"
  before
  hw fold "$SLUG"
  refused "$L: a commit of the range held by branch other"
  eq "$L: other is still at O" "$(git -C "$R" rev-parse refs/heads/other 2>&1)" "$O"
done

# =====================================================================================================================
# Still folds: intact linked worktrees holding nothing (in the repo and outside it), a --relative-paths one, and an
# intact one with harmless GIT_CONFIG_* in the environment
# =====================================================================================================================
for m in web workspace; do
  for v in intact relative config; do
    use "$m" "ok-$v"
    five "$R"
    XENV=()
    WTS=()
    case "$v" in
      intact)
        WTS=("$R/.claude/worktrees/idle" "$WORK/x/idle2-$m")
        for w in "${WTS[@]}"; do git -C "$R" worktree add -q --detach "$w" "$S0" >/dev/null 2>&1 || bail "worktree add $w"; done ;;
      relative)
        [[ "$(git -C "$R" worktree add -h 2>&1)" == *relative-paths* ]] || { printf '# skip: relative (%s): this git has no `worktree add --relative-paths`\n' "$m"; continue; }
        WTS=("$R/.claude/worktrees/rel")
        git -C "$R" worktree add -q --relative-paths --detach "${WTS[0]}" "$S0" >/dev/null 2>&1 || bail "worktree add --relative-paths in $R"
        g=$(cat "$R/.git/worktrees/rel/gitdir" 2>&1) || g="(failed: $g)"
        if [[ "$g" != /* && "$R/.git/worktrees/rel/$g" -ef "${WTS[0]}/.git" ]]; then ok; else out="gitdir file: $g"; bad "fixture $v ($m): rel's admin gitdir file is relative, against the admin dir, and names rel/.git"; fi ;;
      config)
        WTS=("$R/.claude/worktrees/idle")
        git -C "$R" worktree add -q --detach "${WTS[0]}" "$S0" >/dev/null 2>&1 || bail "worktree add idle in $R"
        XENV=(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.abbrev GIT_CONFIG_VALUE_0=12 "GIT_CONFIG_PARAMETERS='core.quotepath=false'") ;;
    esac
    L="$v ($m)"
    for w in "${WTS[@]}"; do
      eq "fixture $L: $w's own refs/worktree are empty" "$(git -C "$w" for-each-ref --format='%(refname)' refs/worktree 2>&1)" ""
    done
    PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP") NR=$(nrecs)
    PRETREE=$(git -C "$R" rev-parse "$PRE^{tree}")
    hw fold "$SLUG"; XENV=()
    code "$L: the fold folds with intact linked worktrees that hold nothing: exit 0" 0
    now=$(git -C "$R" rev-parse "refs/heads/$SHIP")
    if [[ "$now" != "$PRE" ]]; then ok; else out="$SHIP still at $PRE"$'\n'"$out"; bad "$L: $SHIP moved"; fi
    eq "$L: $SHIP's tree is the same as before" "$(git -C "$R" rev-parse "$now^{tree}")" "$PRETREE"
    eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
    eq "$L: recorded as folded, from the pre-fold sha to where $SHIP is now" \
      "$(lastrec '[.outcome, .repo, .branch, .before, .after] | join(" ")')" "folded $NAME $SHIP $PRE $now"
    for w in "${WTS[@]}"; do
      eq "$L: $w is still detached at the base" "$(git -C "$w" rev-parse HEAD 2>&1)" "$S0"
    done
  done
done

finish
