#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and Markdown backticks
# core-0-8-1 T2 (K-13, B-107; R5, R6): `hawthorne init --ship <slug>=<branch>` reads plan.md's verify lines from that
# branch first, then <BRANCH_PREFIX><slug>, the working tree and the base (0.8.0's order), and warns on stderr, once per
# spec, about the tasks left with no verify command, naming where plan.md was read from. The exit and stdout don't move.
# On scratch copies of both mocks, under tests/lib.sh's HOME, the core by path, preflight passed before each init.
# Every plan has T1, T2 and T3; each copy's verify is `echo <where>-<id>`, so the run file shows which copy was read.
# The status file is synced from a plan in the tree, which is then taken away: kit-status keeps the tasks.
# Web mock (one repo, base trunk, BRANCH_PREFIX ship/, the stage branch ship/camp-s2-<slug>):
# - R5: plan.md only on the stage branch, --ship names it: every task gets the stage's verify, and the dry run lists
#   them as the overlay's verify rules (fails on 0.8.0: every verify is null);
# - R5: different plans on the stage branch, ship/<slug> and the base: the stage branch wins (fails on 0.8.0);
# - R5: the stage branch has no plan.md: ship/<slug>'s; nor ship/<slug>: the tree's; nor the tree: the base's (pass on
#   0.8.0 and after). Preflight wants a clean tree on the base, so the tree's copy is changed or removed after it: the
#   fingerprint init checks leaves out *.md and docs/ (FINGERPRINT_EXCLUDE's default);
# - R5: --ship names a branch that doesn't exist: ship/<slug>'s (pass before and after);
# - R5: no --ship: ship/<slug>'s even with a stage branch holding another plan; and a plan only on the stage branch
#   gives every task a null verify, as 0.8.0 (pass before and after);
# - R6: --ship, the stage's plan has no verify for T2: exit 0, the run file written with T2's verify null, one stderr
#   line naming the spec, T2 (not T1 or T3) and the stage branch; stdout is exactly 0.8.0's two lines (fails on 0.8.0);
# - R6: no --ship, ship/<slug>'s plan has no verify for T2: the line names ship/<slug> (fails on 0.8.0);
# - R6: every task has a verify: no stderr line names the spec (pass before and after);
# - `hawthorne questions` (hw_plan_verifies with two arguments) lists T2 alone from ship/<slug>, never reading the
#   stage branch (pass before and after).
# Workspace mock (specs at the root, not in git, BRANCH_PREFIX feature/):
# - R5: with or without --ship, the root's plan is read, as 0.8.0 (pass before and after);
# - R6: init of two specs, one whose T2 and T3 have no verify: exactly one stderr line, naming that spec, T2 and T3, not
#   T1; none naming the complete spec; exit 0; stdout is 0.8.0's two lines (fails on 0.8.0).
# Synthetic data only. Scratch branches: trunk, ship/<slug>, ship/camp-s2-<slug>, feature/camp-s2-<slug>. SHOW=1 prints each command's
# output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW HAWTHORNE_NOTIFY
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=ship-plan-demo CLEAN=clean-demo
STAGE="ship/camp-s2-$SLUG" SHIP="ship/$SLUG"
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands --------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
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
init() {  # init <slug...> [flags...]: hawthorne init in $P; stdout in $sout, stderr in $serr, both in $out, exit in $rc
  NOW=$((NOW + 60))
  (cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" init "$@" --budget 1h --delegation-file "$WORK/deleg.md" \
    --heartbeat 0 > "$WORK/init.out" 2> "$WORK/init.err"); rc=$?
  sout=$(cat "$WORK/init.out") serr=$(cat "$WORK/init.err")
  out="stdout:"$'\n'"$sout"$'\n'"stderr:"$'\n'"$serr"
  if (( SHOW )); then printf '\n$ hawthorne init %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
g() { git -C "$P" "$@" >/dev/null 2>&1 || bail "git $* in $P"; }
word() { grep -qE -- "(^|[^A-Za-z0-9-])$1([^0-9A-Za-z]|$)" <<<"$2"; }  # word <id> <text>: the id as a word

plan_md() {  # plan_md <file> <tag> [<ids with no verify>...]: T1-T3, each verify `echo <tag>-<id>` unless named
  local f=$1 tag=$2 t; shift 2
  mkdir -p "$(dirname "$f")"
  { printf '# Plan\n\n## Tasks\n'
    for t in T1 T2 T3; do
      printf '\n### %s: part %s\n- goal: part %s\n' "$t" "$t" "$t"
      [[ " $* " == *" $t "* ]] || printf -- '- verify: `echo %s-%s`\n' "$tag" "$t"
    done
    printf '\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for t in T1 T2 T3; do printf '| %s | S | - | - | part %s |\n' "$t" "$t"; done
  } > "$f"
}
want() { printf 'T1=echo %s-T1,T2=echo %s-T2,T3=echo %s-T3' "$1" "$1" "$1"; }  # want <tag>: every task from that copy
runjson() { printf '%s\n' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"; }
verifies() {  # verifies <slug>: "<id>=<verify or null>,..." from the run file
  jq -r --arg s "$1" '[.tasks[] | select(.slug == $s) | "\(.id)=\(.verify // "null")"] | join(",")' "$(runjson)" 2>&1
}
stdout_as_before() {  # stdout_as_before <label> <tasks>: init's stdout is exactly 0.8.0's two lines
  local id; id=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  eq "$1: stdout is 0.8.0's two lines, unchanged" "$sout" \
    "run $id: $2 tasks, 0 already waiting on a decision"$'\n'"run file: .agent/hawthorne/run-$id.md"
}

# ---- Web mock: the template, synced from a plan in the tree that is then taken away ------------------------------------
PLAN="docs/specs/$SLUG/plan.md"
P="$WORK/tpl-web" A=$KW
new_git "$P" trunk; mkdir -p "$P/.kit" "$P/docs/specs/$SLUG"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
printf '# %s\n\nSomething small.\n' "$SLUG" > "$P/docs/specs/$SLUG/requirements.md"
g add .kit docs; g commit -q -m "kit and spec, no plan"
plan_md "$P/$PLAN" sync
ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
rm -f "$P/$PLAN"
[[ -z "$(git -C "$P" status --porcelain)" ]] || bail "the web template isn't clean: $(git -C "$P" status --porcelain)"

fresh() { CASE=$1; P="$WORK/c/$1"; mkdir -p "$WORK/c"; cp -a "$WORK/tpl-web" "$P" || bail "can't copy the web template"; }
put() {  # put <branch> <tag|none> [<ids with no verify>...]: a branch from trunk holding that plan (none: no plan.md)
  local b=$1 tag=$2; shift 2
  g switch -q -c "$b" trunk
  if [[ "$tag" != none ]]; then plan_md "$P/$PLAN" "$tag" "$@"; g add "$PLAN"; g commit -q -m "plan on $b"; fi
  g switch -q trunk
}
base() { plan_md "$P/$PLAN" base; g add "$PLAN"; g commit -q -m "plan on the base"; }  # after every put: they lack it
ready() {  # preflight passes on a clean tree on trunk
  [[ -z "$(git -C "$P" status --porcelain)" ]] || bail "the tree isn't clean ($CASE): $(git -C "$P" status --porcelain)"
  hw preflight "$SLUG"; [[ "$rc" == 0 ]] || bail "preflight fails ($CASE): $out"
}

# R5: the plan exists only on the stage branch.
fresh stage-only; put "$STAGE" stage; ready
init "$SLUG" --ship "$SLUG=$STAGE"
code "web R5 ($CASE): init exits 0" 0
eq "web R5 ($CASE): every task gets the stage branch's verify command" "$(verifies "$SLUG")" "$(want stage)"
hw dry-run
code "web R5 ($CASE): the dry run exits 0" 0
rules=$(awk -F'\t' -v s="$SLUG" 'index($NF, "verify command of " s "/") == 1 { print $1 }' "$P/.agent/hawthorne/dry-run.tsv" 2>/dev/null | sort | paste -sd,)
eq "web R5 ($CASE): the overlay's verify rules are the stage branch's commands" "$rules" "echo stage-T1,echo stage-T2,echo stage-T3"

# R5: the stage branch first, before ship/<slug> and the base.
fresh all-three; put "$STAGE" stage; put "$SHIP" shipb; base; ready
init "$SLUG" --ship "$SLUG=$STAGE"
code "web R5 ($CASE): init exits 0" 0
eq "web R5 ($CASE): the stage branch wins over ship/<slug> and the base" "$(verifies "$SLUG")" "$(want stage)"

# R5: then ship/<slug>, the tree, the base.
fresh stage-empty; put "$STAGE" none; put "$SHIP" shipb; base; ready
init "$SLUG" --ship "$SLUG=$STAGE"
code "web R5 ($CASE): init exits 0" 0
eq "web R5 ($CASE): a stage branch without plan.md falls through to ship/<slug>" "$(verifies "$SLUG")" "$(want shipb)"

fresh tree; put "$STAGE" none; base; ready; plan_md "$P/$PLAN" tree
init "$SLUG" --ship "$SLUG=$STAGE"
code "web R5 ($CASE): init exits 0" 0
eq "web R5 ($CASE): no plan on the stage branch or ship/<slug>: the working tree's" "$(verifies "$SLUG")" "$(want tree)"

fresh base-only; put "$STAGE" none; base; ready; rm -f "$P/$PLAN"
init "$SLUG" --ship "$SLUG=$STAGE"
code "web R5 ($CASE): init exits 0" 0
eq "web R5 ($CASE): no plan on the stage branch, ship/<slug> or the tree: the base's" "$(verifies "$SLUG")" "$(want base)"

# R5: --ship naming a branch that doesn't exist yet: 0.8.0's order.
fresh ship-missing; put "$SHIP" shipb; base; ready
init "$SLUG" --ship "$SLUG=ship/camp-s9-$SLUG"
code "web R5 ($CASE): init exits 0" 0
eq "web R5 ($CASE): a --ship branch that doesn't exist falls through to ship/<slug>" "$(verifies "$SLUG")" "$(want shipb)"

# R5: no --ship: 0.8.0's order, the stage branch never read.
fresh no-ship; put "$STAGE" stage; put "$SHIP" shipb; base; ready
init "$SLUG"
code "web R5 ($CASE): init exits 0" 0
eq "web R5 ($CASE): without --ship, ship/<slug>'s plan, as 0.8.0" "$(verifies "$SLUG")" "$(want shipb)"

fresh no-ship-stage-only; put "$STAGE" stage; ready
init "$SLUG"
code "web R5 ($CASE): init exits 0" 0
eq "web R5 ($CASE): without --ship, a plan only on the stage branch isn't read, as 0.8.0" "$(verifies "$SLUG")" "T1=null,T2=null,T3=null"

# R6: the warning, with --ship: T2 has no verify on the stage branch; ship/<slug> has every one.
fresh warn-stage; put "$STAGE" stage T2; put "$SHIP" shipb; base; ready
init "$SLUG" --ship "$SLUG=$STAGE"
code "web R6 ($CASE): init still exits 0" 0
if [[ -f "$(runjson)" ]]; then ok; else bad "web R6 ($CASE): the run file is written"; fi
eq "web R6 ($CASE): T2's verify is null, T1's and T3's the stage branch's" "$(verifies "$SLUG")" "T1=echo stage-T1,T2=null,T3=echo stage-T3"
lines=$(grep -F -- "$SLUG" <<<"$serr")
eq "web R6 ($CASE): one stderr line names the spec" "$(grep -c . <<<"$lines")" 1
out="stderr:"$'\n'"$serr"  # what bad prints for the checks below
if word T2 "$lines"; then ok; else bad "web R6 ($CASE): the line names T2"; fi
if word T1 "$lines" || word T3 "$lines"; then bad "web R6 ($CASE): the line names only T2 (T1 and T3 have a verify)"; else ok; fi
if grep -qF -- "$STAGE" <<<"$lines"; then ok; else bad "web R6 ($CASE): the line names where plan.md was read from ($STAGE)"; fi
if grep -qF -- "$SLUG" <<<"$sout"; then bad "web R6 ($CASE): the warning isn't on stdout"; else ok; fi
stdout_as_before "web R6 ($CASE)" 3

# R6 without --ship: T2 has no verify on ship/<slug>; the stage branch has every one (never read).
fresh warn-ship; put "$STAGE" stage; put "$SHIP" shipb T2; base; ready
init "$SLUG"
code "web R6 ($CASE): init still exits 0" 0
eq "web R6 ($CASE): T2's verify is null, from ship/<slug>" "$(verifies "$SLUG")" "T1=echo shipb-T1,T2=null,T3=echo shipb-T3"
lines=$(grep -F -- "$SLUG" <<<"$serr")
eq "web R6 ($CASE): one stderr line names the spec" "$(grep -c . <<<"$lines")" 1
out="stderr:"$'\n'"$serr"  # what bad prints for the checks below
if word T2 "$lines"; then ok; else bad "web R6 ($CASE): the line names T2"; fi
if grep -qE -- "(^|[^A-Za-z0-9/-])ship/$SLUG([^A-Za-z0-9-]|$)" <<<"$lines"; then ok; else bad "web R6 ($CASE): the line names where plan.md was read from ($SHIP)"; fi
stdout_as_before "web R6 ($CASE)" 3
# The same copy: questions reads 0.8.0's order (hw_plan_verifies with two arguments), so T2 alone, from ship/<slug>.
hw questions "$SLUG"
code "web ($CASE): questions exits 0" 0
sec=$(awk -v h="### $SLUG: tasks with no verify command in plan.md" '$0 == h { on = 1; next } on && (/^$/ || /^### /) { exit } on { print }' <<<"$out")
eq "web ($CASE): questions lists T2 alone as having no verify command, as 0.8.0" "$sec" "T2"

# R6: every task has a verify: no warning.
fresh warn-none; put "$STAGE" stage; put "$SHIP" shipb T2; base; ready
init "$SLUG" --ship "$SLUG=$STAGE"
code "web R6 ($CASE): init exits 0" 0
eq "web R6 ($CASE): every verify from the stage branch" "$(verifies "$SLUG")" "$(want stage)"
if grep -qF -- "$SLUG" <<<"$serr"; then bad "web R6 ($CASE): no stderr line names the spec when every task has a verify"; else ok; fi
stdout_as_before "web R6 ($CASE)" 3

# ---- Workspace mock: specs at the root, not in git ---------------------------------------------------------------------
P="$WORK/tpl-ws" A=$KSP
mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
for s in "$SLUG" "$CLEAN"; do
  mkdir -p "$P/specs/$s"; printf '# %s\n\nSomething small.\n' "$s" > "$P/specs/$s/requirements.md"
done
plan_md "$P/specs/$SLUG/plan.md" root T2 T3
plan_md "$P/specs/$CLEAN/plan.md" root
for s in "$SLUG" "$CLEAN"; do ks init "$s"; ks sync "$s"; ks set "$s" phase approved; done
git -C "$P/src/pkga" branch "feature/camp-s2-$CLEAN" trunk || bail "git branch in pkga"
wsfresh() {
  CASE=$1; P="$WORK/c/ws-$1"; mkdir -p "$WORK/c"; cp -a "$WORK/tpl-ws" "$P" || bail "can't copy the workspace template"
  hw preflight "$SLUG" "$CLEAN"; [[ "$rc" == 0 ]] || bail "preflight fails (workspace $CASE): $out"
}

wsfresh ship; init "$CLEAN" --ship "$CLEAN=feature/camp-s2-$CLEAN"
code "workspace R5 ($CASE): init exits 0" 0
eq "workspace R5 ($CASE): with --ship, the root's plan, as 0.8.0" "$(verifies "$CLEAN")" "$(want root)"
if grep -qF -- "$CLEAN" <<<"$serr"; then bad "workspace R6 ($CASE): no stderr line names a spec whose tasks all have a verify"; else ok; fi

wsfresh no-ship; init "$CLEAN"
code "workspace R5 ($CASE): init exits 0" 0
eq "workspace R5 ($CASE): without --ship, the root's plan, as 0.8.0" "$(verifies "$CLEAN")" "$(want root)"

wsfresh warn; init "$SLUG" "$CLEAN" --ship "$SLUG=feature/camp-s2-$SLUG"
code "workspace R6 ($CASE): init still exits 0" 0
if [[ -f "$(runjson)" ]]; then ok; else bad "workspace R6 ($CASE): the run file is written"; fi
eq "workspace R6 ($CASE): T2's and T3's verify are null" "$(verifies "$SLUG")" "T1=echo root-T1,T2=null,T3=null"
lines=$(grep -F -- "$SLUG" <<<"$serr")
eq "workspace R6 ($CASE): one stderr line names the spec with missing verifies" "$(grep -c . <<<"$lines")" 1
out="stderr:"$'\n'"$serr"  # what bad prints for the checks below
if word T2 "$lines" && word T3 "$lines"; then ok; else bad "workspace R6 ($CASE): the line names T2 and T3"; fi
if word T1 "$lines"; then bad "workspace R6 ($CASE): the line doesn't name T1 (it has a verify)"; else ok; fi
if grep -qF -- "$CLEAN" <<<"$serr"; then bad "workspace R6 ($CASE): no stderr line names the spec whose tasks all have a verify"; else ok; fi
stdout_as_before "workspace R6 ($CASE)" 6

finish
