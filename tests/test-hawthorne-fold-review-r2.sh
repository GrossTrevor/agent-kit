#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters, hook bodies and shim bodies
# core-hawthorne-fold, review s6 round 2 (docs/specs/core-hawthorne-fold/review-s6-r2.md): a case per finding that
# fails open (G1, G4, G5), each as the review's "Test:" line reads, and the known limits it proposes (G3, G6, G7). On
# scratch copies of both mocks with RUN_FOLD_FIXUPS=on appended, each with a run made as
# tests/test-hawthorne-fold-review-r1.sh makes one (preflight, init, `git switch -c <ship>`, `hawthorne task <slug> T1
# start`); the fold acts in the web mock's one repo, or in the workspace mock's src/pkga.
# - G1: a post-rewrite hook checks out `other` and leaves the run's .lock held, so neither the refusal nor the halt
#   can be written. The fold exits 3, never 2 (or 0); its output holds a line with "halted" and both shas (the ship
#   branch's pre-fold sha and where it is now); `other` doesn't move.
# - G4: a linked worktree inside the checkout (under .claude/worktrees/, where agent worktrees live) has lost its .git
#   file, and its refs/worktree ref holds the range's oldest commit. git then reads that directory as the main
#   checkout. The fold is refused (exit 3), recorded, and changes nothing; the worktree's ref still holds the commit.
# - G5: an mv shim first on PATH fails the run file's rename for the write that holds the folded record. The fold
#   exits 3 with the ship branch back at its pre-fold sha (or a halt line naming both shas); never exit 0 with the
#   branch folded and no record. With no shim, the same fold exits 0 and is recorded as folded.
# - Known limits: release-notes.md's known limits name G3 (nothing else may write the checkout while the fold runs),
#   G6 (a ship name or path holding twelve digits in a row is redacted in the undo step) and G7 (an inline
#   `alias.<x>=rebase`, and `nice`, `ionice`, `stdbuf` and a leading `! `). `# SKIP` without $CORE/docs/specs.
# Synthetic data only. Scratch branches: trunk, other, ship/<slug> (web) or feature/<slug> (workspace), from each
# mock's BRANCH_PREFIX. SHOW=1 prints each hawthorne call's output, KEEP=1 keeps $WORK. G1 waits out the lock (two
# 10 s waits a mock).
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
REAL_MV=$(command -v mv) || bail "no mv on PATH"

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands ---------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/c" "$WORK/tpl" "$WORK/xbin/g5"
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
XPATH=""  # a directory put first on PATH for one hawthorne call (the mv shim)
hw() {  # hw <args...>: hawthorne from $P with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env PATH="${XPATH:+$XPATH:}$PATH" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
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
nfolded() { jq --arg s "$SLUG" '[.specs[] | select(.slug == $s) | (.folds // [])[] | select(.outcome == "folded")] | length' "$J"; }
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
hook() {  # hook <repo> <name> <line>...: an executable sh hook
  if ! printf '%s\n' '#!/bin/sh' "${@:3}" > "$1/.git/hooks/$2" || ! chmod +x "$1/.git/hooks/$2"; then bail "can't write the $2 hook in $1"; fi
}
halt_line() {  # halt_line <output> <sha> <sha>: 0 when one line of the output holds "halted" and both shas (7-char prefixes)
  local l x
  x=$(grep -i 'halted' <<<"$1") || return 1
  while IFS= read -r l; do
    [[ "$l" == *"${2:0:7}"* && "$l" == *"${3:0:7}"* ]] && return 0
  done <<<"$x"
  return 1
}
pick() {  # pick <ERE> <lines>: the lines that match, case-insensitively (nothing when none do)
  local x; x=$(grep -iE -- "$1" <<<"$2") || x=""; printf '%s' "$x"
}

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
# G1: the reset can't run (a hook switched the checkout) and the run lock is held, so the halt can't be written either
# =====================================================================================================================
for m in web workspace; do
  use "$m" g1
  git -C "$R" branch other trunk || bail "can't make other"; OTHER0=$(git -C "$R" rev-parse refs/heads/other)
  five "$R"; PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  LOCK="$(dirname "$J")/.lock"
  hook "$R" post-rewrite '[ "$1" = rebase ] || exit 0' 'git checkout -q other' "printf '99999\\n' > '$LOCK'"
  hw fold "$SLUG"; fo=$out
  held_after=$([[ -e "$LOCK" ]] && echo yes || echo no)
  rm -f "$LOCK"
  eq "fixture G1 ($m): the hook left the run's .lock held" "$held_after" yes
  eq "fixture G1 ($m): the hook switched the checkout to other" "$(git -C "$R" symbolic-ref -q --short HEAD)" other
  now=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  out=$fo; code "G1 ($m): a fold whose reset and halt can't be written exits 3 (never 2 or 0)" 3
  if halt_line "$fo" "$PRE" "$now"; then ok
  else out="$SHIP pre $PRE, now $now"$'\n'"$fo"; bad "G1 ($m): the output has a line holding 'halted' and both shas ($SHIP's pre-fold sha and where it is now)"; fi
  eq "G1 ($m): the fold never moves other" "$(git -C "$R" rev-parse refs/heads/other)" "$OTHER0"
done

# =====================================================================================================================
# G4: a linked worktree inside the checkout whose .git file is gone: git reads its directory as the main checkout
# =====================================================================================================================
for m in web workspace; do
  use "$m" g4
  five "$R"; ALPHA=$(oldest)
  WT="$R/.claude/worktrees/hold"
  git -C "$R" worktree add -q --detach "$WT" "$S0" >/dev/null 2>&1 || bail "worktree add in $R"
  git -C "$WT" update-ref refs/worktree/hold "$ALPHA" || bail "update-ref in $WT"
  rm -f "$WT/.git" || bail "can't remove $WT/.git"
  top=$(git -C "$WT" rev-parse --show-toplevel 2>&1) || top="(failed: $top)"
  eq "fixture G4 ($m): git reads the worktree's directory as the main checkout" "$top" "$R"
  eq "fixture G4 ($m): the worktree's refs/worktree/hold, read through the main repo, holds the range's oldest commit" \
    "$(git -C "$R" rev-parse worktrees/hold/refs/worktree/hold 2>&1)" "$ALPHA"
  before
  hw fold "$SLUG"
  refused "G4 ($m): a commit of the range held by the refs/worktree ref of a worktree whose .git file is gone"
  eq "G4 ($m): the worktree's refs/worktree/hold still holds the commit" "$(git -C "$R" rev-parse worktrees/hold/refs/worktree/hold 2>&1)" "$ALPHA"
done

# =====================================================================================================================
# G5: the run file's rename fails for the write that holds the folded record (an mv shim first on PATH)
# =====================================================================================================================
printf '%s\n' '#!/usr/bin/env bash' 'dest=${*: -1}' \
  'if [[ "$dest" == "$G5_J" ]] && jq -e "[.specs[].folds[]? | select(.outcome == \"folded\")] | length > 0" "$1" >/dev/null 2>&1; then exit 1; fi' \
  "exec '$REAL_MV' \"\$@\"" > "$WORK/xbin/g5/mv" || bail "can't write the mv shim"
chmod +x "$WORK/xbin/g5/mv" || bail "can't make the mv shim executable"
for m in web workspace; do
  use "$m" g5
  five "$R"; PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  export G5_J="$J"
  XPATH="$WORK/xbin/g5" hw fold "$SLUG"; fo=$out
  now=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  code "G5 ($m): a fold whose record's write fails exits 3" 3
  if [[ "$now" == "$PRE" ]]; then ok
  elif halt_line "$fo" "$PRE" "$now"; then ok
  else out="$SHIP pre $PRE, now $now"$'\n'"$fo"; bad "G5 ($m): $SHIP is back at its pre-fold sha, or a halt line names both shas"; fi
  if (( rc == 0 )) && [[ "$now" != "$PRE" && "$(nfolded)" == 0 ]]; then
    out="exit 0, $SHIP at $now (pre $PRE), no folded record"$'\n'"$fo"; bad "G5 ($m): never exit 0 with $SHIP folded and no record"
  else ok; fi

  # The other side: no shim, the same fold exits 0 and is recorded
  use "$m" g5-ok
  five "$R"; PRE=$(git -C "$R" rev-parse "refs/heads/$SHIP"); NR=$(nrecs)
  hw fold "$SLUG"
  code "G5 ($m, no shim): the fold exits 0" 0
  now=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  eq "G5 ($m, no shim): one record more" "$(nrecs)" "$((NR + 1))"
  eq "G5 ($m, no shim): recorded as folded, from the pre-fold sha to where $SHIP is now" \
    "$(lastrec '[.outcome, .repo, .branch, .before, .after] | join(" ")')" "folded $NAME $SHIP $PRE $now"
done
unset G5_J

# =====================================================================================================================
# Known limits: G3, G6 and G7 in release-notes.md
# =====================================================================================================================
if [[ ! -d "$CORE/docs/specs" ]]; then
  echo "# SKIP known limits (G3, G6, G7): no $CORE/docs/specs (a vendored core), so release-notes.md isn't here"
else
  RN="$CORE/docs/specs/core-hawthorne-fold/release-notes.md"
  if [[ -f "$RN" ]]; then ok; else out=""; bad "known limits: $RN exists"; fi
  # The Known limits part, one bullet a line: a "- " line and the indented lines that continue it
  bullets=$(awk '/^Known limits/ {on = 1; next} !on {next} /^- / { if (b != "") print b; b = $0; next }
    /^[ \t]+[^ \t]/ && b != "" { sub(/^[ \t]+/, " "); b = b $0; next } { if (b != "") print b; b = "" } END { if (b != "") print b }' "$RN" 2>/dev/null)
  # G3: nothing else may write the checkout while the fold runs
  g3=$(pick 'nothing else' "$bullets"); g3=$(pick 'checkout' "$g3")
  out=$bullets; eq "G3: a known limit says the fold assumes nothing else writes the checkout while it runs" "$([[ -n "$g3" ]] && echo yes)" yes
  # G6: a ship name or path holding twelve digits in a row is redacted in the undo step
  g6=$(pick 'twelve digits' "$bullets"); g6=$(pick 'undo' "$g6"); g6=$(pick 'branch|ship' "$g6"); g6=$(pick 'path' "$g6")
  out=$bullets; eq "G6: a known limit says a ship branch name or repo path holding twelve digits is redacted in the undo step" "$([[ -n "$g6" ]] && echo yes)" yes
  # G7: the raw-rebase limit names the inline alias and the wrappers the guard doesn't know
  rb=$(pick 'rebase' "$bullets")
  out=$rb; hasF "G7: the raw-rebase known limits name an inline alias (alias.<x>=rebase)" 'alias.'
  out=$rb; has "G7: the raw-rebase known limits name nice" '(^|[^A-Za-z])nice([^A-Za-z]|$)'
  for t in ionice stdbuf; do
    out=$rb; hasF "G7: the raw-rebase known limits name $t" "$t"
  done
  out=$rb; has "G7: the raw-rebase known limits name a leading ! (in backticks)" '`! ?`'
fi

finish
