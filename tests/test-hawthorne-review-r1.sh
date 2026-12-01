#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and the stub's own code
# core-0-6-1 T6, review round 1 (ship/core-0-6-1), findings 3, 7 and 9 (R20, R21; design §8 FB-2, FB-3).
# On scratch workspaces built like tests/mocks/workspace's (and both mocks for the skill), under tests/lib.sh's HOME,
# the core by path.
# - Finding 3 (R21): in a workspace, a done task's recorded branch is checked in every repo that has it, each against
#   that repo's start. task/T1 merged into src/pkga's base but not src/pkgb's (and the other way round): `hawthorne
#   init` exits 2, naming the spec, T1, task/T1 and the repo that lacks it, and writes no run file and no `current`.
#   Twin: task/T1 merged in both repos that have it: init passes, with T2 alone in the run.
# - Finding 7 (R20): `hawthorne next`'s `start` in a workspace whose repos are `src/my app` and `src/pkgb` decodes
#   base_sha's "<repo> <sha>" lines on the last space only: {"src/my app": <sha>, "src/pkgb": <sha>}, each the repo's
#   base commit when the run started. The run is started for real (HAWTHORNE_BACKEND=nohup) with a stub lead that runs
#   `hawthorne next` once and stops the run.
# - Finding 9: the Hawthorne skill, rendered on both mocks with their own isolation, says step 1's start parenthetical
#   and then ", never `git switch -c <ship>` from the base by name" with nothing between (a line break, read as one
#   space, is allowed before the comma), and holds no "(a stacked campaign stage)" fragment once step 1's lines are
#   joined.
# Synthetic data only. Scratch branches: trunk, task/T1. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
cleanup() { local f; for f in "$WORK"/c/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export TZ=UTC HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW HAWTHORNE_NOTIFY
export HW_BIN="$CORE/bin/hawthorne"
KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
KW="$CORE/tests/mocks/web/kit/adapter.conf" KSP="$CORE/tests/mocks/workspace/kit/adapter.conf"
bail() { echo "Bail out! $*"; exit 2; }

# ---- The stub lead (preflight asks it for --help), and the kit's verify command -------------------------------------
mkdir -p "$HOME/.claude"
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
# The test's lead: in its first segment, hawthorne next into $STUB_DIR/next.json, then stop the run.
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
last=${*: -1}
if [[ "$last" == "/hawthorne "* && -d .agent/hawthorne && ! -f "$STUB_DIR/next.json" ]]; then
  "$HW_BIN" next > "$STUB_DIR/next.json" 2> "$STUB_DIR/next.err"
fi
[[ "$last" == "/hawthorne "* && -d .agent/hawthorne ]] && printf 'stopped\n' > .agent/hawthorne/stop
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n## Stop conditions\nThe usual.\n' > "$WORK/deleg.md"

hw() {  # hw <args...>: hawthorne in $P with the workspace mock and this case's STUB_DIR; output in $out, exit in $rc
  out=$(cd "$P" && env KIT_ADAPTER="$KSP" STUB_DIR="$SD" "$HW_BIN" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$KSP" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
g() { git -C "$1" "${@:2}" >/dev/null 2>&1 || bail "git ${*:2} in $1"; }  # g <repo> <git args...>
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$P/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$P"/.agent/hawthorne/supervise-*.log 2>/dev/null); bad "the run in $P never finished"; return 1
}
workspace() {  # workspace <case> <repo>... : P, SD; a scratch workspace with these repos (paths under P), on trunk
  local r; P="$WORK/c/$1"; SD="$WORK/stub/$1"; shift
  mkdir -p "$SD" "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
  for r in "$@"; do new_git "$P/$r" trunk; printf '.claude/worktrees/\n' > "$P/$r/.git/info/exclude"; done
  if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
}
no_run() {  # no_run <label>: init wrote no run file and no current
  local f; f=$(find "$P/.agent/hawthorne" -maxdepth 1 \( -name 'run-*' -o -name current \) -print 2>/dev/null)
  eq "$1: no run file or current written" "$f" ""
}

# ---- Finding 3 (R21): a done task's branch, merged in one repo but not in another ---------------------------------
SLUG=unmerged-ws
spec3() {  # T1 done on task/T1 (recorded), T2 depending on T1, T3 done with no branch
  mkdir -p "$P/specs/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$P/specs/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part\n- verify: `true`\n### T2\n- goal: the second part\n- verify: `true`\n### T3\n- goal: the third part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n| T2 | S | T1 | - | the second part |\n| T3 | S | - | - | the third part |\n' > "$P/specs/$SLUG/plan.md"
  ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  ks set "$SLUG" task T1 start; ks set "$SLUG" task T1 "done" --branch task/T1
  ks set "$SLUG" task T3 start; ks set "$SLUG" task T3 "done"
}
t1_in() {  # t1_in <repo> <merged|unmerged>: task/T1 with its own commit in <repo>, merged into trunk or not
  local R="$P/$1"
  g "$R" switch -q -c task/T1
  printf 'T1 in %s\n' "$1" > "$R/T1.txt"
  g "$R" add T1.txt
  g "$R" commit -q -m "feat(T1): the work in $1"
  g "$R" switch -q trunk
  [[ "$2" == unmerged ]] || g "$R" merge -q --no-ff --no-edit task/T1
  if git -C "$R" merge-base --is-ancestor task/T1 trunk; then
    [[ "$2" == merged ]] || bail "task/T1 shouldn't be in $1's trunk"
  else
    [[ "$2" == unmerged ]] || bail "task/T1 should be in $1's trunk"
  fi
}
init3() {  # init3 <case>: preflight, then init with the budget and delegation
  hw preflight "$SLUG"; code "fixture (F3 $1): preflight passes on the base" 0
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
}
refuses3() {  # refuses3 <label> <the repo that lacks it>
  local L=$1
  code "$L: init refuses (exit 2)" 2
  hasF "$L: the message names the spec" "$SLUG"
  has "$L: the message names the task" '(^|[^A-Za-z0-9])T1([^0-9]|$)'
  hasF "$L: the message names the branch" "task/T1"
  hasF "$L: the message names the repo that lacks it ($2)" "$2"
  no_run "$L"
}

workspace f3-pkgb-unmerged src/pkga src/pkgb; spec3
t1_in src/pkga merged; t1_in src/pkgb unmerged
init3 pkgb-unmerged
refuses3 "R21 F3 (ws): task/T1 merged in src/pkga, not in src/pkgb" src/pkgb

workspace f3-pkga-unmerged src/pkga src/pkgb; spec3
t1_in src/pkga unmerged; t1_in src/pkgb merged
init3 pkga-unmerged
refuses3 "R21 F3 (ws): task/T1 merged in src/pkgb, not in src/pkga" src/pkga

workspace f3-both-merged src/pkga src/pkgb; spec3
t1_in src/pkga merged; t1_in src/pkgb merged
init3 both-merged
code "R21 F3 twin (ws): task/T1 merged in every repo that has it: init passes" 0
J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"
eq "R21 F3 twin (ws): the run has T2 alone (T1 and T3 are done)" "$(jq -c '[.tasks[] | [.id, .status, .deps]]' "$J" 2>&1)" '[["T2","pending",[]]]'

# ---- Finding 7 (R20): next.start in a workspace whose repo path holds a space -----------------------------------
SLUG=space-demo
workspace f7-space "src/my app" src/pkgb
mkdir -p "$P/specs/$SLUG"
printf '# %s\n\nSomething small.\n' "$SLUG" > "$P/specs/$SLUG/requirements.md"
printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n' > "$P/specs/$SLUG/plan.md"
ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
want=$(jq -S -c -n --arg a "$(git -C "$P/src/my app" rev-parse refs/heads/trunk)" --arg b "$(git -C "$P/src/pkgb" rev-parse refs/heads/trunk)" \
  '{"src/my app": $a, "src/pkgb": $b}') || bail "can't read the bases"
for step in preflight init dry-run overlay approve start; do
  case $step in
    preflight) hw preflight "$SLUG" ;;
    init) hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" ;;
    *) hw "$step" ;;
  esac
  code "fixture (F7): $step in a workspace with src/my app" 0
done
if wait_finished; then
  if [[ -s "$SD/next.json" ]]; then ok; else out="stub: $(cat "$SD"/*.err 2>/dev/null)"; bad "fixture (F7): the lead ran hawthorne next"; fi
  eq "fixture (F7): next is a task" "$(jq -r .action "$SD/next.json" 2>&1)" task
  eq "R20 F7 (ws): next.start splits each base_sha line on its last space ({\"src/my app\": sha})" \
    "$(jq -S -c '.start' "$SD/next.json" 2>&1)" "$want"
fi

# ---- Finding 9: the skill's step 1 reads whole ------------------------------------------------------------------
mkdir -p "$WORK/render"
for v in "web:$KW" "workspace:$KSP"; do
  name=${v%%:*} a=${v#*:}
  out=$(cd "$WORK/render" && KIT_ADAPTER="$a" "$KI" render "$CORE/skills/hawthorne/SKILL.md" 2>&1); rc=$?
  code "F9 skill ($name): kit-info render exits 0" 0
  # Step 1 of the `task` action: from "1. `git switch <ship>`" to the line before "2.", joined with single spaces.
  out=$(awk '/^1\. `git switch <ship>`/ { on = 1 } on && /^2\. / { exit } on { sub(/^[ \t]+/, ""); printf "%s ", $0 }' <<<"$out")
  [[ -n "$out" ]] || { out="(empty)"; bad "fixture F9 ($name): step 1 of the task action was found"; continue; }
  hasnt "F9 skill ($name): no dangling \"(a stacked campaign stage)\" fragment" '\(a stacked campaign stage\)'
  has "F9 skill ($name): the start parenthetical runs straight into \", never ... from the base by name\"" \
    'git switch -c <ship> <start>` \(`start` is in `next`.s JSON: [^()]*\) ?, never `git switch -c <ship>` from the base by name'
done

finish
