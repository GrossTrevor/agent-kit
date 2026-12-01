#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq
# core-0-6-1 T6 (tasks.md T5; R21; design §8 FB-3; D-3 A): `hawthorne init` refuses a spec with a task that is done,
# whose recorded branch exists and isn't an ancestor of the run's start point for that spec (the existing ship branch,
# else --from, else the base). It refuses before writing anything, naming the spec, the task and the branch, and offers
# both fixes (merge it, or --from). A done task with no recorded branch, or a branch that's gone, counts as merged.
# On scratch copies of both mocks, under tests/lib.sh's HOME, the core by path. The spec has three tasks: T1 done with
# its branch task/T1 recorded (`kit-status set ... done --branch`), T2 depending on T1, and T3 done with no branch
# recorded (merged, as in 0.6.0, in every case). In the workspace mock task/T1 is in src/pkga. Preflight passes on the
# base before each init; branches are made without changing the base's tree.
# - task/T1 not in the base, no ship branch, no --from: exit 2; the message names the spec, T1, task/T1, a merge and
#   --from; no run file is written and `current` isn't made.
# - --from <slug>=<a branch holding task/T1>: init passes, with T1 and T3 done and dropped, T2 pending with no deps.
# - task/T1 merged into the base: passes.
# - task/T1 deleted: passes.
# - the spec's existing ship branch holds task/T1: passes.
# - the existing ship branch doesn't hold task/T1, and --from names one that does: the start is the ship branch, so
#   init refuses.
# Synthetic data only. Scratch branches: trunk, task/T1, stage-one, and ship/<slug> (web) or feature/<slug>
# (workspace). SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=unmerged-demo
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands --------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (3 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
KW="$CORE/tests/mocks/web/kit/adapter.conf" KSP="$CORE/tests/mocks/workspace/kit/adapter.conf"

NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
g() { git -C "$R" "$@" >/dev/null 2>&1 || bail "git $* in $R"; }  # git in the repo that holds task/T1
spec_files() {  # spec_files <specs dir>
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part\n- verify: `true`\n### T2\n- goal: the second part\n- verify: `true`\n### T3\n- goal: the third part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n| T2 | S | T1 | - | the second part |\n| T3 | S | - | - | the third part |\n' > "$1/$SLUG/plan.md"
}
mark_done() {  # T1 done on task/T1 (recorded), T3 done with no branch
  g switch -q -c task/T1; printf 'T1\n' > "$R/src-T1.txt"; g add src-T1.txt; g commit -q -m "feat(T1): the work"; g switch -q trunk
  ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  ks set "$SLUG" task T1 start; ks set "$SLUG" task T1 "done" --branch task/T1
  ks set "$SLUG" task T3 start; ks set "$SLUG" task T3 "done"
  local j; j=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$SLUG" --json 2>/dev/null) || bail "kit-status $SLUG --json in $P"
  [[ "$(jq -r '[.tasks[] | select(.id == "T1") | .eff, .branch] | join(" ")' <<<"$j")" == "done task/T1" ]] \
    || bail "T1 should be done on task/T1: $(jq -c '.tasks' <<<"$j")"
  [[ "$(jq -r '[.tasks[] | select(.id == "T3") | .eff, (.branch // "none")] | join(" ")' <<<"$j")" == "done none" ]] \
    || bail "T3 should be done with no branch: $(jq -c '.tasks' <<<"$j")"
}
holding() {  # holding <branch>: a branch from trunk with task/T1 merged in, made without leaving trunk for long
  g switch -q -c "$1" trunk; g merge -q --no-ff --no-edit task/T1; g switch -q trunk
}
plain() { g branch "$1" trunk; }  # plain <branch>: a branch at trunk, without task/T1
preflight() {
  hw preflight "$SLUG"; code "fixture ($M, $CASE): preflight passes on the base" 0
}

tpl() {  # tpl <mock>: sets P, A, R, SHIP, M; the spec approved, T1 and T3 done, on trunk, clean
  M=$1
  if [[ "$M" == web ]]; then
    P="$WORK/tpl/web" A=$KW R=$P SHIP="ship/$SLUG"
    new_git "$P" trunk; mkdir -p "$P/.kit"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    spec_files "$P/docs/specs"
    g add .kit docs; g commit -q -m "kit and spec"
  else
    P="$WORK/tpl/ws" A=$KSP R="$P/src/pkga" SHIP="feature/$SLUG"
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
    spec_files "$P/specs"
  fi
  mark_done
}
use() {  # use <template> <case>: a fresh copy; sets P, R and CASE
  CASE=$2; local rel=${R#"$1"}
  P="$WORK/c/$M-$2"; mkdir -p "$WORK/c"; cp -a "$1" "$P" || bail "can't copy $1"
  R="$P$rel"
}
no_run() {  # no_run <label>: init wrote no run file and no current
  local f; f=$(find "$P/.agent/hawthorne" -maxdepth 1 \( -name 'run-*' -o -name current \) -print 2>/dev/null)
  eq "$1: no run file or current written" "$f" ""
}
passes() {  # passes <label> [init flags...]: init exits 0, and the run has T2 alone, pending, with no deps left
  local L=$1 J; shift
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" "$@"
  code "$L: init passes" 0
  J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"
  eq "$L: the run has T2 alone (T1 and T3 are done)" "$(jq -c '[.tasks[] | [.id, .status, .deps]]' "$J" 2>&1)" '[["T2","pending",[]]]'
}
refuses() {  # refuses <label> [init flags...]: exit 2, the message names everything, nothing written
  local L=$1; shift
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" "$@"
  code "$L: init refuses (exit 2)" 2
  hasF "$L: the message names the spec" "$SLUG"
  has "$L: the message names the task" '(^|[^A-Za-z0-9])T1([^0-9]|$)'
  hasF "$L: the message names the branch" "task/T1"
  has "$L: the message offers merging it" '[Mm]erge'
  hasF "$L: the message offers --from" "--from"
  no_run "$L"
}

for m in web ws; do
  tpl "$m"; T=$P TR=$R

  P=$T R=$TR; use "$T" unmerged; preflight
  refuses "R21 ($M): a done T1 whose task/T1 isn't in the base"

  P=$T R=$TR; use "$T" from; holding stage-one; preflight
  passes "R21 ($M): --from a branch that holds task/T1" --from "$SLUG=stage-one"
  eq "R21 ($M): with --from, the run records it as before" "$(jq -r '.specs[0].from' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current").json" 2>&1)" stage-one

  P=$T R=$TR; use "$T" merged; g merge -q --no-ff --no-edit task/T1; preflight
  passes "R21 ($M): task/T1 merged into the base"

  P=$T R=$TR; use "$T" deleted; g branch -D task/T1; preflight
  passes "R21 ($M): task/T1 deleted (a branch that's gone counts as merged)"

  P=$T R=$TR; use "$T" ship; holding "$SHIP"; preflight
  passes "R21 ($M): the existing ship branch $SHIP holds task/T1"

  P=$T R=$TR; use "$T" ship-without; plain "$SHIP"; holding stage-one; preflight
  refuses "R21 ($M): the existing ship branch lacks task/T1 (it, not --from, is the start)" --from "$SLUG=stage-one"
done

finish
