#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters, hook bodies and a branch name that holds $USER
# core-hawthorne-fold, review s6 round 1 (docs/specs/core-hawthorne-fold/review-s6-r1.md): a case per finding, F1-F9,
# each as the review's "Test:" line reads. On scratch copies of both mocks with RUN_FOLD_FIXUPS=on appended, each with
# a run made as tests/test-hawthorne-fold.sh makes one (preflight, init, `git switch -c <ship>`, `hawthorne task <slug>
# T1 start`); the fold acts in the web mock's one repo, or in the workspace mock's src/pkga.
# - F1: a post-rewrite hook switches the checkout to `bystander` once the rebase is done. The fold exits 3; bystander
#   doesn't move; the ship branch is at its pre-fold sha, or the run halted naming both branches. When the last record's
#   after isn't its before, the morning report doesn't say the fixups are still on the branch.
# - F2: a commit of the range held by a linked worktree's refs/worktree/hold, or by a bisect in it (refs/bisect/*), and
#   a linked worktree whose directory is gone (prunable): refused (exit 3), recorded, nothing changed.
# - F3: a pre-rebase hook tags the range's oldest commit: exit 3, the branch back at its pre-fold sha with its tree,
#   HEAD on it, no rebase in progress, the refusal recorded.
# - F4: with the run's .lock held, the fold exits non-zero and changes nothing. A run file that can't be written once
#   the rebase is done (a post-rewrite hook makes its schema 0): non-zero, the branch at its pre-fold sha.
# - F5: the undo step only for each repo's newest fold, and only while the branch is at that record's after sha;
#   otherwise a line that says the branch has moved, and no step. Each printed step, run alone, leaves the tree as it
#   was (and keeps a commit made after the fold). Two folds: one step, to the second fold's before sha.
# - F6: with `--ship fold-demo=ship/review$USER` (web), the pasted step, run with USER=reviewer, puts that branch back
#   and makes no other.
# - F7: `fixup!  add alpha` (two spaces) with `add alpha` twice and ` add alpha` once in the range: refused, nothing
#   changed (check 9 aimed at ` add alpha` would pass it, and git would fold it into the first `add alpha`). With
#   `add alpha` once and ` add alpha` once: refused with nothing changed, or folded into `add alpha` as git aims it.
# - F8: release-notes.md's known limits name `git -P`, `git -p`, `--git-dir`, `--work-tree` and `"git"`. `# SKIP`
#   without $CORE/docs/specs.
# - F9: a staged submodule change, and an unstaged one, are a dirty tree: refused (exit 3), nothing changed, the staged
#   gitlink still staged. An untracked nested repo (`?? nested/`) isn't: the fold goes ahead.
# Synthetic data only. Scratch branches: trunk, bystander, ship/<slug> (web) or feature/<slug> (workspace), from each
# mock's BRANCH_PREFIX. SHOW=1 prints each hawthorne call's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MORNING_ACTIONS_TEMPLATE REVIEW_UNIT MOCK_CALL_LOG USER_LABEL
unset CHECK_WORKSPACE_REPOS KIT_STATUS_NOW RUN_FOLD_FIXUPS BRANCH_PREFIX GIT_SEQUENCE_EDITOR GIT_EDITOR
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

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || bail "can't copy the $m mock"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
KW=$(mkkit web-on web RUN_FOLD_FIXUPS=on)
KWS=$(mkkit ws-on workspace RUN_FOLD_FIXUPS=on)

NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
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
nlines() { local x; x=$(grep -c . <<<"$1") || true; echo "${x:-0}"; }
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
hook() {  # hook <repo> <name> <line>...: an executable sh hook
  if ! printf '%s\n' '#!/bin/sh' "${@:3}" > "$1/.git/hooks/$2" || ! chmod +x "$1/.git/hooks/$2"; then bail "can't write the $2 hook in $1"; fi
}
t1done() {
  hw task "$SLUG" T1 "done" --branch "$SHIP" --verify-line "$VL"
  (( rc == 0 )) || bail "T1 done in $P: $out"
}
# The morning report's parts, as tests/test-hawthorne-fold-report.sh reads them
msec() { awk '/^## Morning actions$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$1"; }
specsec() { awk -v h="### $2" '$0 == h {on = 1; print; next} on && /^### / {exit} on' <<<"$1"; }
prose() {  # prose <text>: the lines outside fences that aren't step headers
  awk 'BEGIN { bt = sprintf("%c%c%c", 96, 96, 96) } index($0, bt) == 1 { f = !f; next } !f && !/^\*\*Step / { print }' <<<"$1"
}
SEC=""
spec_report() {  # hawthorne report; the spec's part of Morning actions in $SEC
  hw report; (( rc == 0 )) || bail "hawthorne report in $P: $out"
  SEC=$(specsec "$(msec "$out")" "$SLUG")
  [[ -n "$SEC" ]] || bail "the report has no ### $SLUG section in $P: $out"
}
undo_lines() { local x; x=$(grep -E '^git -C .* branch -f ' <<<"$1") || x=""; printf '%s' "$x"; }

# =====================================================================================================================
# Templates, made once and copied for each case
# =====================================================================================================================
# The web mock: one repo on trunk with the spec approved and committed, preflight passed (WPRE), then the run, the ship
# branch and T1 started (WSHIPT).
P="$WORK/tpl/web-pre" A=$KW
new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
git -C "$P" add -A; git -C "$P" commit -qm kit
spec_files "$P/docs/specs"; approve
git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
hw preflight "$SLUG"; (( rc == 0 )) || bail "preflight (web): $out"
WPRE=$P
P="$WORK/tpl/web-ship"; cp -a "$WPRE" "$P"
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

use() {  # use <mock> <case>: a fresh copy of the mock's template; sets P, A, J, SHIP, R (the repo), NAME (its key), VL, S0
  P="$WORK/c/$2-$1"
  if [[ "$1" == web ]]; then
    cp -a "$WSHIPT" "$P" || bail "can't copy $WSHIPT"
    A=$KW SHIP="ship/$SLUG" R=$P NAME=. VL='VERIFY fast: PASS (1 steps)'
  else
    cp -a "$SSHIPT" "$P" || bail "can't copy $SSHIPT"
    A=$KWS SHIP="feature/$SLUG" R="$P/src/pkga" NAME=src/pkga VL='ws-verify quick: OK (3 repos)'
  fi
  J=$(runfile); S0=$(git -C "$R" rev-parse refs/heads/trunk)
  [[ "$(jq -r --arg s "$SLUG" --arg n "$NAME" '.specs[] | select(.slug == $s) | .starts[$n].sha // ""' "$J")" == "$S0" ]] \
    || bail "the template's start for $NAME isn't trunk ($J)"
}

# =====================================================================================================================
# F1: a hook switches the checkout mid-fold; the reset must never move another branch
# =====================================================================================================================
for m in web workspace; do
  use "$m" f1
  git -C "$R" branch bystander trunk || bail "can't make bystander"; BY0=$(git -C "$R" rev-parse refs/heads/bystander)
  five "$R"; PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  hook "$R" post-rewrite '[ "$1" = rebase ] || exit 0' 'git checkout -q bystander'
  hw fold "$SLUG"; fo=$out
  code "F1 ($m): a fold whose checkout a hook switched fails" 3
  eq "F1 ($m): the fold never moves another branch: bystander stays at trunk" "$(git -C "$R" rev-parse refs/heads/bystander)" "$BY0"
  now=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  sr=$(jq -r '.stop_reason // ""' "$J") sd=$(jq -r '.stop_detail // ""' "$J")
  if [[ "$now" == "$PRE" ]]; then ok
  elif [[ -n "$sr" ]] && grep -qF -- "$SHIP" <<<"$sd" && grep -qF -- bystander <<<"$sd"; then ok
  else
    out="$SHIP at $now (pre $PRE); stop_reason '$sr'; stop_detail '$sd'"$'\n'"$fo"
    bad "F1 ($m): $SHIP is back at its pre-fold sha, or the run halted naming both $SHIP and bystander"
  fi
  # What the morning report says about it
  rb=$(lastrec '.before // ""') ra=$(lastrec '.after // ""')
  git -C "$R" switch -q "$SHIP" || bail "can't switch back to $SHIP"
  t1done; spec_report
  if [[ -n "$ra" && "$ra" != "$rb" ]]; then
    out=$SEC; hasnt "F1 ($m): the record's after isn't its before, so the report doesn't say the fixups are still on $SHIP" 'still on'
  else ok; fi
done

# =====================================================================================================================
# F2: a linked worktree's own refs (refs/worktree/*, refs/bisect/*), and a linked worktree whose path is gone
# =====================================================================================================================
for m in web workspace; do
  for v in worktree-ref bisect prunable; do
    use "$m" "f2-$v"
    five "$R"; ALPHA=$(oldest)
    WT="$WORK/c/f2-$v-$m-wt"
    git -C "$R" worktree add -q --detach "$WT" "$S0" >/dev/null 2>&1 || bail "worktree add in $R"
    case "$v" in
      worktree-ref) git -C "$WT" update-ref refs/worktree/hold "$ALPHA" || bail "update-ref in $WT"; held=refs/worktree/hold ;;
      bisect) git -C "$WT" bisect start --no-checkout "$ALPHA" "$S0" >/dev/null 2>&1 || bail "bisect start in $WT"; held=refs/bisect/bad ;;
      prunable) rm -rf "$WT"; held="" ;;
    esac
    before
    hw fold "$SLUG"
    refused "F2 ($m, $v): a commit of the range held by a linked worktree's $(if [[ -n "$held" ]]; then echo "$held"; else echo "missing path"; fi)"
    if [[ -n "$held" ]]; then
      eq "F2 ($m, $v): the linked worktree's $held still holds the commit" "$(git -C "$WT" rev-parse "$held")" "$ALPHA"
    fi
  done
done

# =====================================================================================================================
# F3: a ref made during the fold (a pre-rebase hook tags the range's oldest commit)
# =====================================================================================================================
for m in web workspace; do
  use "$m" f3
  five "$R"; ALPHA=$(oldest); PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP"); TREE=$(git -C "$R" rev-parse "$PRE^{tree}")
  hook "$R" pre-rebase "git tag hold $ALPHA"
  NR=$(nrecs)
  hw fold "$SLUG"
  code "F3 ($m): a ref made during the fold holds a rewritten commit: exit 3" 3
  eq "F3 ($m): $SHIP is reset to its pre-fold sha" "$(git -C "$R" rev-parse "refs/heads/$SHIP")" "$PRE"
  eq "F3 ($m): with its tree" "$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")" "$TREE"
  eq "F3 ($m): HEAD is still $SHIP" "$(git -C "$R" symbolic-ref -q HEAD)" "refs/heads/$SHIP"
  rm_=$(git -C "$R" rev-parse --path-format=absolute --git-path rebase-merge)
  eq "F3 ($m): no rebase in progress" "$([[ -e "$rm_" ]] && echo yes || echo no)" no
  eq "F3 ($m): one record more" "$(nrecs)" "$((NR + 1))"
  eq "F3 ($m): the refusal is recorded" "$(lastrec '[.outcome, .repo] | join(" ")')" "refused $NAME"
done

# =====================================================================================================================
# F4: the run file can't be written: the lock is held from the start, or the write fails once the rebase is done
# =====================================================================================================================
for m in web workspace; do
  use "$m" f4-lock
  five "$R"; before
  printf '99999\n' > "$P/.agent/hawthorne/.lock"
  hw fold "$SLUG"; fo=$out
  rm -f "$P/.agent/hawthorne/.lock"
  if (( rc != 0 )); then ok; else out=$fo; bad "F4 ($m): with the run's .lock held, the fold exits non-zero"; fi
  out=$fo; eq "F4 ($m): with the run's .lock held, the fold changes nothing ($SHIP stays at its pre-fold sha)" "$(snap "$R" "$SHIP")" "$SNAP"

  use "$m" f4-write
  five "$R"; PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP"); TREE=$(git -C "$R" rev-parse "$PRE^{tree}")
  hook "$R" post-rewrite '[ "$1" = rebase ] || exit 0' "jq '.schema = 0' '$J' > '$J.hook' && mv '$J.hook' '$J'"
  hw fold "$SLUG"; fo=$out
  if (( rc != 0 )); then ok; else out=$fo; bad "F4 ($m): a fold whose record can't be written exits non-zero"; fi
  out=$fo; eq "F4 ($m): ... and leaves $SHIP at its pre-fold sha, never folded with no record" "$(git -C "$R" rev-parse "refs/heads/$SHIP")" "$PRE"
  eq "F4 ($m): ... with its tree" "$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")" "$TREE"
done

# =====================================================================================================================
# F5: the undo step only for each repo's newest fold, and only while the branch is at that fold's after sha
# =====================================================================================================================
for m in web workspace; do
  # A commit on the ship branch after the fold (in the workspace, src/pkgb folds too and stays at its after sha)
  use "$m" f5
  B="$P/src/pkgb"
  if [[ "$m" == workspace ]]; then git -C "$B" switch -q -c "$SHIP" || bail "can't make $SHIP in $B"; five "$B"; BPRE=$(git -C "$B" rev-parse HEAD); fi
  five "$R"
  hw fold "$SLUG"; (( rc == 0 )) || bail "F5 ($m) fold: $out"
  cmt "$R" r.txt "the review file" "add the round 2 review"
  LATER=$(git -C "$R" rev-parse HEAD) TREE=$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")
  [[ "$m" == web ]] || BTREE=$(git -C "$B" rev-parse "refs/heads/$SHIP^{tree}")
  t1done; spec_report
  steps=$(undo_lines "$SEC")
  mine=$(grep -F -- "git -C $R branch -f " <<<"$steps") || mine=""
  out=$SEC; eq "F5 ($m): no undo step for $NAME, whose $SHIP has moved since the fold" "$(nlines "$mine")" 0
  pl=$(prose "$SEC"); out=$pl
  has "F5 ($m): a line says $SHIP has moved since the fold" '[Mm]oved'
  if [[ "$m" == workspace ]]; then
    theirs=$(grep -F -- "git -C $B branch -f " <<<"$steps") || theirs=""
    out=$SEC; eq "F5 ($m): one undo step, for src/pkgb, still at its fold's after sha" "$(nlines "$steps") $(nlines "$theirs")" "1 1"
  fi
  # Each printed step, run alone, with the ship branches not checked out
  git -C "$R" switch -q trunk || bail "switch in $R"
  [[ "$m" == web ]] || { git -C "$B" switch -q trunk || bail "switch in $B"; BTIP=$(git -C "$B" rev-parse "refs/heads/$SHIP"); }
  while IFS= read -r s; do
    [[ -n "$s" ]] || continue
    out=$(bash -c "$s" 2>&1); rc=$?; code "F5 ($m): the step runs: $s" 0
    eq "F5 ($m): run alone, it leaves $NAME's tree as it was: $s" "$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")" "$TREE"
    eq "F5 ($m): run alone, it keeps the commit made after the fold: $s" \
      "$(git -C "$R" merge-base --is-ancestor "$LATER" "refs/heads/$SHIP" && echo kept || echo dropped)" kept
    if [[ "$m" == workspace ]]; then
      eq "F5 ($m): run alone, it leaves src/pkgb's tree as it was: $s" "$(git -C "$B" rev-parse "refs/heads/$SHIP^{tree}")" "$BTREE"
      [[ "$s" != *"$B "* ]] || eq "F5 ($m): src/pkgb's step puts it back at its pre-fold sha" "$(git -C "$B" rev-parse "refs/heads/$SHIP")" "$BPRE"
      git -C "$B" branch -f "$SHIP" "$BTIP"
    fi
    git -C "$R" branch -f "$SHIP" "$LATER"
  done <<<"$steps"

  # Two folds (after fix round 1, then after fix round 2): one step, the second's
  use "$m" f5b
  five "$R"
  hw fold "$SLUG"; (( rc == 0 )) || bail "F5b ($m) fold 1: $out"
  cmt "$R" c.txt gamma-2 "fixup! add gamma"
  PRE2=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  hw fold "$SLUG"; (( rc == 0 )) || bail "F5b ($m) fold 2: $out"
  TIP=$(git -C "$R" rev-parse "refs/heads/$SHIP") TREE=$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")
  t1done; spec_report
  steps=$(undo_lines "$SEC")
  out=$SEC; eq "F5b ($m): two folds, one undo step (the newest fold's)" "$(nlines "$steps")" 1
  git -C "$R" switch -q trunk || bail "switch in $R"
  while IFS= read -r s; do
    [[ -n "$s" ]] || continue
    out=$(bash -c "$s" 2>&1); rc=$?; code "F5b ($m): the step runs: $s" 0
    eq "F5b ($m): run alone, it leaves the tree as it was: $s" "$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")" "$TREE"
    eq "F5b ($m): run alone, it puts $SHIP back where the second fold started: $s" "$(git -C "$R" rev-parse "refs/heads/$SHIP")" "$PRE2"
    git -C "$R" branch -f "$SHIP" "$TIP"
  done <<<"$steps"
done

# =====================================================================================================================
# F6: a ship branch name holding $USER, pasted into bash
# =====================================================================================================================
P="$WORK/c/f6-web"; cp -a "$WPRE" "$P" || bail "can't copy $WPRE"
A=$KW SHIP='ship/review$USER' R=$P NAME=. VL='VERIFY fast: PASS (1 steps)'
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" --ship "$SLUG=$SHIP"; (( rc == 0 )) || bail "F6 init: $out"
J=$(runfile)
git -C "$P" switch -q -c "$SHIP" || bail "can't make $SHIP"
hw task "$SLUG" T1 start; (( rc == 0 )) || bail "F6 T1 start: $out"
five "$P"; PRE=$(git -C "$P" rev-parse "refs/heads/$SHIP")
hw fold "$SLUG"; (( rc == 0 )) || bail "F6 fold: $out"
t1done; spec_report
steps=$(undo_lines "$SEC")
out=$SEC; eq "F6: one undo step" "$(nlines "$steps")" 1
git -C "$P" switch -q trunk || bail "switch in $P"
s=$(first "$steps")
out=$(env USER=reviewer bash -c "$s" 2>&1); rc=$?
code "F6: the pasted step runs: $s" 0
eq "F6: the pasted step puts $SHIP back at the before sha" "$(git -C "$P" rev-parse "refs/heads/$SHIP")" "$PRE"
eq "F6: the pasted step makes no other branch" "$(git -C "$P" rev-parse --verify -q refs/heads/ship/reviewreviewer || echo none)" none

# =====================================================================================================================
# F7: `fixup!  x` (two spaces): git aims it at x
# =====================================================================================================================
use web f7-twice
cmt "$R" a.txt alpha-1 "add alpha"; cmt "$R" d.txt delta-1 " add alpha"; cmt "$R" g.txt gee-1 "add alpha"
cmt "$R" e.txt eps-1 "fixup!  add alpha"
before
hw fold "$SLUG"
refused "F7: 'fixup!  add alpha' with 'add alpha' twice and ' add alpha' once"

use web f7-once
cmt "$R" a.txt alpha-1 "add alpha"; cmt "$R" d.txt delta-1 " add alpha"; cmt "$R" e.txt eps-1 "fixup!  add alpha"
before; TREE=$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")
hw fold "$SLUG"; fo=$out
if (( rc == 3 )); then
  refused "F7: 'fixup!  add alpha' with 'add alpha' and ' add alpha' once each, refused"
elif (( rc == 0 )); then
  ok
  eq "F7: folded, tree-identical" "$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")" "$TREE"
  lg=$(git -C "$R" log --format='%H%x09%s' "$S0..refs/heads/$SHIP")
  eq "F7: folded, the subjects left are 'add alpha' and ' add alpha'" "$(cut -f2 <<<"$lg" | sort | tr '\n' '|')" " add alpha|add alpha|"
  tgt=$(awk -F'\t' '$2 == "add alpha" {print $1}' <<<"$lg") sp=$(awk -F'\t' '$2 == " add alpha" {print $1}' <<<"$lg")
  out=$(git -C "$R" show --name-only --format= "$tgt" 2>&1)
  has "F7: folded into 'add alpha', where git aims it" '^e\.txt$'
  out=$(git -C "$R" show --name-only --format= "$sp" 2>&1)
  hasnt "F7: not into ' add alpha'" '^e\.txt$'
else
  out=$fo; bad "F7: 'fixup!  add alpha' is refused (exit 3) or folded (exit 0), got exit $rc"
fi

# =====================================================================================================================
# F8: the known limits name the other raw-rebase spellings
# =====================================================================================================================
if [[ ! -d "$CORE/docs/specs" ]]; then
  echo "# SKIP F8: no $CORE/docs/specs (a vendored core), so release-notes.md isn't here"
else
  RN="$CORE/docs/specs/core-hawthorne-fold/release-notes.md"
  if [[ -f "$RN" ]]; then ok; else out=""; bad "F8: $RN exists"; fi
  # The Known limits part, one bullet a line: a "- " line and the indented lines that continue it
  bullets=$(awk '/^Known limits/ {on = 1; next} !on {next} /^- / { if (b != "") print b; b = $0; next }
    /^[ \t]+[^ \t]/ && b != "" { sub(/^[ \t]+/, " "); b = b $0; next } { if (b != "") print b; b = "" } END { if (b != "") print b }' "$RN" 2>/dev/null)
  rb=$(grep -i 'rebase' <<<"$bullets") || rb=""
  out=$bullets; eq "F8: release-notes.md has a known limit on the raw-rebase refusal" "$([[ -n "$rb" ]] && echo yes)" yes
  for t in 'git -P' 'git -p' '--git-dir' '--work-tree' '"git"'; do
    out=$rb; hasF "F8: the raw-rebase known limits name $t" "$t"
  done
fi

# =====================================================================================================================
# F9: a tracked change to a submodule is a dirty tree; only an untracked directory is skipped
# =====================================================================================================================
SUBSRC="$WORK/subsrc"; new_git "$SUBSRC" trunk
for m in web workspace; do
  for v in staged unstaged; do
    use "$m" "f9-$v"
    git -C "$R" -c protocol.file.allow=always submodule add -q "$SUBSRC" sub >/dev/null 2>&1 || bail "submodule add in $R"
    git -C "$R" commit -q -m "add the sub module" || bail "commit the sub module in $R"
    five "$R"
    git -C "$R/sub" commit -q --allow-empty -m "sub moves on" || bail "commit in $R/sub"
    NEWSUB=$(git -C "$R/sub" rev-parse HEAD)
    if [[ "$v" == staged ]]; then git -C "$R" add sub || bail "stage sub in $R"; fi
    before
    hw fold "$SLUG"
    refused "F9 ($m): a $v submodule change is a dirty tree"
    if [[ "$v" == staged ]]; then
      ix=$(git -C "$R" ls-files -s sub); ix=${ix#* }; ix=${ix%% *}
      eq "F9 ($m): the staged submodule change is still staged" "$ix" "$NEWSUB"
    fi
  done
  use "$m" f9-untracked
  five "$R"; new_git "$R/nested" trunk
  st_=$(git -C "$R" status --porcelain --untracked-files=all)
  eq "fixture F9 ($m): the nested repo is an untracked directory" "$st_" '?? nested/'
  TREE=$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")
  hw fold "$SLUG"
  code "F9 ($m): an untracked directory isn't a dirty tree: the fold goes ahead" 0
  eq "F9 ($m): folded, tree-identical" "$(git -C "$R" rev-parse "refs/heads/$SHIP^{tree}")" "$TREE"
done

finish
