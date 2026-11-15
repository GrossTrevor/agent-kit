#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines are literal text for the driver: nothing may expand
# A failure of kit_changed_source fails the run (core-verify plan.md, "How the plan is built": "kit_changed_source can
# fail ... The driver checks the status, and a failure fails the run at "changed files". It never counts as "nothing
# changed""). Driver runs in scratch git repos under $WORK, with the web mock's kit (its VERIFY_STACKS, VERIFY_GRAPHS
# and FORMATTERS lines dropped) plus the demo module (tests/mocks/workspace/kit/stack-demo.sh, which answers verbs from
# $AV_ROOT/.demo/). kit_changed_source is made to fail by a git stub on PATH that exits 1 for `git status` only (the
# command kc_repo_changed relies on) and passes every other call to the real git. Cases, each with VERIFY_STACKS naming
# the demo module and, for parity, VERIFY_STACKS empty:
#   - exit 1, FAIL — at "changed files", the module's affected and plan steps never run, EXTRA_FAST_CMD never runs, no
#     stamp is written, and the git error stays visible in the output;
#   - the same repo with a working git still passes (the stub is the only difference).
# Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME
MARKS="$WORK/marks"; mkdir -p "$MARKS"
FAIL_LABEL='FAIL — at "changed files"'

REAL_GIT=$(command -v git) || exit 2
GSTUB="$WORK/gstub"; mkdir -p "$GSTUB"
printf '#!/usr/bin/env bash\nfor a in "$@"; do\n  if [[ "$a" == status ]]; then echo "stub-git: status failed (test)" >&2; exit 1; fi\ndone\nexec "%s" "$@"\n' \
  "$REAL_GIT" > "$GSTUB/git"
chmod +x "$GSTUB/git"

mkkit() {  # mkkit <name> <VERIFY_STACKS value>: the web mock's kit without its verify lists, plus the demo module
  local d="$WORK/kits/$1/kit"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$CORE/tests/mocks/workspace/kit/stack-demo.sh" "$d/stack-demo.sh" || return 2
  printf 'VERIFY_STACKS=%s\n' "$2" >> "$d/adapter.conf"
  printf '%s\n' "$d/adapter.conf"
}
mkrepo() {  # mkrepo <name>: a kit-enabled repo with changed source and demo answers that would write markers if run
  local d="$WORK/$1"
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" "$d/.demo" || return 2
  : > "$d/.kit/mock.conf"
  printf '/.demo/\n' > "$d/.gitignore"
  printf 'echo one\n' > "$d/src/app.sh"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf 'echo two\n' > "$d/src/app.sh"
  printf 'demo: one synthetic project' > "$d/.demo/detect"
  printf 'pkgs/a\talpha\n' > "$d/.demo/affected"
  printf 'step\ttest\tdemo unit tests\t.\techo ran >> "%s/plan-%s"; echo "demo: 3 passed"\n' "$MARKS" "$1" > "$d/.demo/plan-fast"
  printf '%s\n' "$d"
}
av_in() {  # av_in <repo> <PATH prefix or empty> <adapter>: the driver in <repo>; output in $out, exit in $rc
  local d=$1 pre=$2 k=$3 raw
  raw=$(cd "$d" && PATH="${pre:+$pre:}$PATH" KIT_ADAPTER=$k "$AV" fast 2>&1 </dev/null); rc=$?
  out=$raw
  if (( SHOW )); then printf '\n$ (%s) agent-verify fast\n%s\n' "$d" "$out"; fi
  return 0
}

for variant in 'demo|@KIT@/kit/stack-demo.sh' 'empty|'; do
  name=${variant%%|*}; stacks=${variant#*|}
  K=$(mkkit "$name" "$stacks") || exit 2
  R=$(mkrepo "r-$name") || exit 2
  printf 'EXTRA_FAST_CMD=echo ran >> "%s/extra-%s"; echo "extra: 1 passed"\n' "$MARKS" "$name" >> "$R/.kit/mock.conf"

  av_in "$R" "$GSTUB" "$K"
  code "VERIFY_STACKS=$name, git status fails: exit 1" 1
  has "VERIFY_STACKS=$name, git status fails: FAIL at changed files" "$FAIL_LABEL"
  hasnt "VERIFY_STACKS=$name, git status fails: not a PASS" 'VERIFY fast: PASS'
  has "VERIFY_STACKS=$name, git status fails: the git error is shown" 'stub-git: status failed'
  if [[ -e "$MARKS/plan-r-$name" ]]; then out="(the module's plan step ran)"; bad "VERIFY_STACKS=$name: no plan step ran"; else ok; fi
  # (with no stacks the failure comes from the untested account, after the fast steps, so only the demo case pins this)
  if [[ "$name" == demo && -e "$MARKS/extra-$name" ]]; then out="(EXTRA_FAST_CMD ran)"; bad "VERIFY_STACKS=$name: EXTRA_FAST_CMD didn't run"; else ok; fi
  if [[ -e "$R/.agent/verify-stamp" ]]; then out="(found the stamp)"; bad "VERIFY_STACKS=$name: no stamp written"; else ok; fi
  hasnt "VERIFY_STACKS=$name: affected never ran (no step line for it)" 'demo unit tests'
done

# Control: the demo case with a working git runs its plan step and passes, so the failures above come from the stub
K=$(mkkit control '@KIT@/kit/stack-demo.sh') || exit 2
R=$(mkrepo r-control) || exit 2
av_in "$R" "" "$K"
code "control (working git): exit 0" 0
has "control (working git): PASS" 'VERIFY fast: PASS'
if [[ -s "$MARKS/plan-r-control" ]]; then ok; else bad "control (working git): the plan step ran"; fi

finish
