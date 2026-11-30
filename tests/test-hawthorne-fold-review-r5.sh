#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters
# core-hawthorne-fold, fix round 5 (docs/proposals/core-hawthorne-fold-review-s6b-r5.md, R5-1 to R5-3, D-4 A): the fold
# lists every admin dir under <common>/worktrees/, whatever its name and whatever the shell's glob options, and refuses
# a worktrees/ dir it can't list. On scratch copies of both mocks with RUN_FOLD_FIXUPS=on appended, each with a run made
# as tests/test-hawthorne-fold-review-r4.sh makes one; the fold acts in the web mock's one repo, or in the workspace
# mock's src/pkga. Each held case wants the fold refused (exit 3), recorded as refused, and nothing changed, after a
# setup check that the trick is in place and the range's oldest commit (ALPHA) really is held.
# - R5-1 (both mocks): dotdot. A linked worktree `hold`, detached at the base, holds ALPHA in its own refs/worktree ref;
#   its admin dir is renamed `..hold`, and hold's .git file names the new admin dir. The refusal names hold.
# - R5-2 (web): noglob. hold intact; SHELLOPTS=noglob in the fold's environment. The refusal names hold. (In the
#   workspace mock noglob stops the fold before any repo is read; ok-noglob below pins that.)
# - Glob options (both mocks): dotglob and failglob. hold intact; BASHOPTS=dotglob or BASHOPTS=failglob in the fold's
#   environment. A glob option must never make the fold read fewer entries: the refusal names hold.
# - R5-3 (both mocks): unreadable. hold intact; <common>/worktrees is chmod 0311 (searchable, not listable), so git
#   still opens hold by path. Its mode is restored right after the fold. `# SKIP` where 0311 still lists (root).
# - R5-4 (both mocks), a known limit that fails closed (D-4 A leaves it unfixed): orphan, a worktree made with
#   `git worktree add --orphan`, holding nothing, is refused. `# SKIP` on a git without --orphan.
# The other side, which must still fold (exit 0, the ship branch moved, its tree the same as before, recorded as
# folded), on both mocks: two plain intact linked worktrees holding nothing (one inside the repo, one outside), as
# they are (intact), and with SHELLOPTS=noglob (noglob), BASHOPTS=dotglob (dotglob) or BASHOPTS=failglob (failglob)
# in the fold's environment. Except workspace with noglob: there cmd_fold can't list the workspace's repos, so the fold
# stops with exit 2 before any repo, changing and recording nothing (it fails closed; pinned as it is, not R5-2's path).
# Synthetic data only. Scratch branches: trunk, ship/<slug> (web) or feature/<slug> (workspace), orph-<mock>. SHOW=1
# prints each hawthorne call's output, KEEP=1 keeps $WORK.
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
names_hold() {  # names_hold <label>: the last refusal's reason is hold's own refs/worktree/hold (the fold read hold)
  local why; why=$(lastrec '.reason')
  if [[ "$why" == "the range is held by the worktree $WT (refs/worktree/hold"* ]]; then ok
  else out="reason: $why"; bad "$1: the refusal names hold and its refs/worktree/hold (the fold read hold's admin dir)"; fi
}
held_by_hold() {  # held_by_hold <label>: hold's refs/worktree/hold, read through hold itself, holds ALPHA
  eq "$1" "$(git -C "$WT" rev-parse refs/worktree/hold 2>&1)" "$ALPHA"
}
mkhold() {  # mkhold: the linked worktree `hold`, detached at the base, holding ALPHA in its own refs/worktree/hold
  WT="$R/.claude/worktrees/hold"
  git -C "$R" worktree add -q --detach "$WT" "$S0" >/dev/null 2>&1 || bail "worktree add hold in $R"
  git -C "$WT" update-ref refs/worktree/hold "$ALPHA" || bail "update-ref in $WT"
}
listed() {  # listed <label> <count> <line>: `worktree list --porcelain` in $R has <line> exactly <count> times
  local wl n
  wl=$(git -C "$R" worktree list --porcelain 2>&1) || wl="(failed: $wl)"
  n=$(grep -cxF -- "$3" <<<"$wl" || true)
  if [[ "$n" == "$2" ]]; then ok; else out="$n lines, in:"$'\n'"$wl"; bad "$1 ($2 times)"; fi
}
shellopt_on() {  # shellopt_on <label> <VAR=value> <test>: a bash started with that environment has the option on
  if env "$2" bash -c "$3" >/dev/null 2>&1; then ok; else out="env $2 bash -c '$3' failed"; bad "$1"; fi
}
envset() {  # envset <case>: the fold's extra environment for a glob-option case (none for the rest)
  case "$1" in
    noglob)           XENV=(SHELLOPTS=noglob) ;;
    dotglob|failglob) XENV=("BASHOPTS=$1") ;;
    *)                XENV=() ;;
  esac
}
optcheck() {  # optcheck <label> <case>: for a glob-option case, bash really takes the option from that environment
  case "$2" in
    noglob)           shellopt_on "$1: bash started with SHELLOPTS=noglob has noglob on" SHELLOPTS=noglob '[[ -o noglob ]]' ;;
    dotglob|failglob) shellopt_on "$1: bash started with BASHOPTS=$2 has $2 on" "BASHOPTS=$2" "shopt -q $2" ;;
  esac
}
orphan_ok=0  # git worktree add --orphan is there (git 2.42+)
wah=$(git worktree add -h 2>&1 || true)
[[ "$wah" != *--orphan* ]] || orphan_ok=1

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
# R5-1, R5-2, glob options, R5-3: hold holds ALPHA, and the trick hides hold's admin dir from a shell glob;
# R5-4: an orphan worktree holding nothing, refused (a known limit that fails closed)
# =====================================================================================================================
for m in web workspace; do
  for v in dotdot noglob dotglob failglob unreadable orphan; do
    if [[ "$v" == orphan ]] && (( ! orphan_ok )); then echo "# SKIP orphan ($m): this git has no worktree add --orphan"; continue; fi
    [[ "$m:$v" != workspace:noglob ]] || continue  # noglob stops the workspace fold before any repo (see ok-noglob)
    use "$m" "r5-$v"
    five "$R"; ALPHA=$(oldest)
    L="$v ($m)"
    envset "$v"
    WT="" AD="$R/.git/worktrees"
    case "$v" in
      dotdot)       # R5-1: hold's admin dir renamed ..hold, and hold's .git file names it
        mkhold
        mv "$AD/hold" "$AD/..hold" || bail "can't rename hold's admin dir in $R"
        printf 'gitdir: %s\n' "$AD/..hold" > "$WT/.git" || bail "can't write $WT/.git"
        eq "fixture $L: hold's git dir is the admin dir ..hold" "$(git -C "$WT" rev-parse --absolute-git-dir 2>&1)" "$AD/..hold"
        if [[ ! -e "$AD/hold" && -d "$AD/..hold" ]]; then ok; else out=$(ls -a "$AD" 2>&1); bad "fixture $L: the admin dir is ..hold, and no hold is left"; fi
        eq "fixture $L: ..hold's gitdir file still names hold/.git" "$(cat "$AD/..hold/gitdir" 2>&1)" "$WT/.git"
        listed "fixture $L: git still lists hold" 1 "worktree $WT" ;;
      noglob|dotglob|failglob)  # R5-2 and the glob options: hold intact, the option in the fold's environment
        mkhold
        optcheck "fixture $L" "$v"
        listed "fixture $L: git lists hold" 1 "worktree $WT" ;;
      unreadable)   # R5-3: hold intact, worktrees/ searchable but not listable
        mkhold
        chmod 0311 "$AD" || bail "can't chmod $AD"
        if ls -A "$AD" >/dev/null 2>&1; then
          chmod 0755 "$AD"; echo "# SKIP unreadable ($m): $AD at mode 0311 still lists (running as root?)"; continue
        fi
        ok
        eq "fixture $L: hold, opened by path, still reads its HEAD" "$(git -C "$WT" rev-parse HEAD 2>&1)" "$S0" ;;
      orphan)       # R5-4: an orphan worktree, its branch unborn, holding nothing
        WT="$R/.claude/worktrees/orph"
        git -C "$R" worktree add -q --orphan -b "orph-$m" "$WT" >/dev/null 2>&1 || bail "worktree add --orphan in $R"
        eq "fixture $L: orph's HEAD names its branch" "$(git -C "$WT" symbolic-ref -q HEAD 2>&1)" "refs/heads/orph-$m"
        if git -C "$WT" rev-parse --verify -q HEAD >/dev/null 2>&1; then out=""; bad "fixture $L: orph's branch is unborn"; else ok; fi
        eq "fixture $L: orph's own refs/worktree are empty" "$(git -C "$WT" for-each-ref --format='%(refname)' refs/worktree 2>&1)" "" ;;
    esac
    if [[ "$v" != orphan ]]; then
      held_by_hold "fixture $L: hold's own refs/worktree/hold holds the range's oldest commit"
    fi
    before
    hw fold "$SLUG"; XENV=()
    [[ "$v" != unreadable ]] || chmod 0755 "$AD" || bail "can't restore $AD"
    if [[ "$v" == orphan ]]; then
      refused "$L: an orphan worktree, refused though it holds nothing (R5-4, a known limit)"
      eq "$L: orph's branch is still unborn" "$(git -C "$WT" rev-parse --verify -q HEAD 2>&1)" ""
      continue
    fi
    refused "$L: a commit of the range held by a linked worktree"
    case "$v" in dotdot|noglob|dotglob|failglob) names_hold "$L" ;; esac
    held_by_hold "$L: hold's refs/worktree/hold still holds the commit"
  done
done

# =====================================================================================================================
# Still folds: two plain intact linked worktrees holding nothing (in the repo and outside it), as they are and with
# each glob option in the fold's environment
# =====================================================================================================================
for m in web workspace; do
  for v in intact noglob dotglob failglob; do
    use "$m" "ok-$v"
    five "$R"
    L="$v ($m)"
    envset "$v"
    optcheck "fixture $L" "$v"
    WTS=("$R/.claude/worktrees/idle" "$WORK/x/idle2-$m-$v")
    for w in "${WTS[@]}"; do git -C "$R" worktree add -q --detach "$w" "$S0" >/dev/null 2>&1 || bail "worktree add $w"; done
    for w in "${WTS[@]}"; do
      eq "fixture $L: $w's own refs/worktree are empty" "$(git -C "$w" for-each-ref --format='%(refname)' refs/worktree 2>&1)" ""
    done
    PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP") NR=$(nrecs)
    PRETREE=$(git -C "$R" rev-parse "$PRE^{tree}")
    hw fold "$SLUG"; XENV=()
    if [[ "$m:$v" == workspace:noglob ]]; then
      # Not R5-2's code path: under noglob the workspace fold can't list its repos (cmd_fold, before hw_fold_held), so
      # it stops with exit 2 and changes and records nothing. That fails closed; this pins it as it is.
      code "$L: the fold stops before any repo: exit 2" 2
      has "$L: because it can't list the repos" "can't list the repos"
      eq "$L: $SHIP unchanged" "$(git -C "$R" rev-parse "refs/heads/$SHIP")" "$PRE"
      eq "$L: no record" "$(nrecs)" "$NR"
      continue
    fi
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
