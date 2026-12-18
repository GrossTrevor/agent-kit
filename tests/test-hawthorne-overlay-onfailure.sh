#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, a child shell's code and markdown
# core-0-9-0-overlay T4 (R19, R20; B-71): a run guard that can't start blocks the call, so the overlay sets
# "onFailure": "block" on its hook object and the lint holds it there.
# - R19: the written overlay's hawthorne-guard.sh hook object has "onFailure": "block", and the key is nowhere else in
#   the overlay (the gate's hook has none). The lead session is started with an overlay that has it.
# - R20: the lint and approve refuse the written overlay with the field removed (as 0.8.3 wrote it), set to "warn",
#   "Block", false or null, moved up to the group, or added to the gate's hook. start and resume refuse each of them too
#   and start no session. The run file's approval hash is recorded again after each edit, as for an overlay that 0.8.3
#   wrote and approved, so the refusal can only be the lint's. Written and approved again, each goes ahead.
#   MIGRATION.md's "0.8.3 to 0.9.0" section says so.
# Green before the change, pinned: the overlay as written passes the lint, the first PreToolUse hook is still the run
# guard, and every edit that adds a key is refused (the lint has always refused keys the writer doesn't write).
# Both mock kits. A stub lead first on PATH ends each run at its first segment. Synthetic data only; no git history
# needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
unset HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW CLAUDE_PROJECT_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE AGENT_ISOLATION
unset GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES RUN_FOLD_FIXUPS
unset GIT_DIR GIT_WORK_TREE
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
GUARD="$CORE/hooks/hawthorne-guard.sh"

# ---- The stub lead: records each session with the settings file it was given, then ends the run at the next safe point
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 ))
prev="" settings=""
for a in "$@"; do [[ "$prev" == --settings ]] && settings=$a; prev=$a; done
[[ -n "$settings" && -f "$settings" ]] && cp "$settings" "$STUB_DIR/call-$n.settings"
printf '%s\n' "$@" > "$STUB_DIR/call-$n.argv"
[[ -d .agent/hawthorne ]] && printf 'stopped\n' > .agent/hawthorne/stop
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '{"sandbox": {"enabled": true}}\n' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# Each wrong overlay, as "name|jq filter over the overlay as written".
VARIANTS=(
  'removed, as 0.8.3 wrote it|del(.hooks.PreToolUse[0].hooks[0].onFailure)'
  'set to "warn"|.hooks.PreToolUse[0].hooks[0].onFailure = "warn"'
  'set to "Block"|.hooks.PreToolUse[0].hooks[0].onFailure = "Block"'
  'set to false|.hooks.PreToolUse[0].hooks[0].onFailure = false'
  'set to null|.hooks.PreToolUse[0].hooks[0].onFailure = null'
  'moved up to the group|del(.hooks.PreToolUse[0].hooks[0].onFailure) | .hooks.PreToolUse[0].onFailure = "block"'
  "also on the gate's hook|.hooks.PermissionRequest[0].hooks[0].onFailure = \"block\""
)
AS_083='del(.hooks.PreToolUse[0].hooks[0].onFailure)'
LINT_SAYS='^REFUSED  the overlay holds more than allow rules'

hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' '; }  # the sessions the stub has seen
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$HWD/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished"; return 1
}
no_session() {  # no_session <label> <sessions before>: nothing is running, and the stub saw no new session
  if [[ -f "$HWD/pid" ]]; then out="pid $(cat "$HWD/pid")"; bad "$1: no run is going"; wait_finished; else ok; fi
  eq "$1: no session was started" "$(calls)" "$2"
}
guard_field() {  # guard_field <overlay>: onFailure of each hook object that runs the run guard, as JSON, one a line
  jq -c --arg g "$GUARD" '[.hooks[][].hooks[] | select(.command == $g)][] | if has("onFailure") then .onFailure else "(absent)" end' "$1" 2>&1
}
record_hash() {  # the run file's approval, recorded again for the overlay as it is now
  local h; h=$(approval_hash)
  jq --arg h "$h" '.approved.sha = $h' "$RJ" > "$WORK/rj.tmp" && cp "$WORK/rj.tmp" "$RJ"
}
approval_hash() {  # the core's own hash of this overlay and run file
  bash -c 'set -uo pipefail; CORE_HOME=$1
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/hawthorne/overlay.sh"
    OVERLAY=$2 RUN_JSON=$3; hw_approval_hash' _ "$CORE" "$OV" "$RJ" 2>&1
}
spec() {  # spec <specs dir> <slug> <goal suffix>: one task, approved
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$3" "$VCMD" "$3" > "$1/$2/plan.md"
  kst init "$2"; kst sync "$2"; kst set "$2" phase approved
}

refuses_edited() {  # refuses_edited <label> start|resume [<run id>]: each wrong overlay, approval hash and all, is refused
  local L=$1 verb=$2 v name before; shift 2
  for v in "${VARIANTS[@]}"; do
    name=${v%%|*}
    # A start that wrongly goes ahead changes the run, so every case begins from the same state.
    rm -rf "$WORK/snap"; cp -a "$HWD" "$WORK/snap"
    jq "${v#*|}" "$GOOD" > "$OV"; record_hash
    eq "fixture: $L ($name): the approval hash is this overlay's" "$(jq -r '.approved.sha' "$RJ")" "$(approval_hash)"
    before=$(calls)
    hw "$verb" "$@"
    code "R20: $L, onFailure $name: $verb refuses" 2
    has "R20: $L, onFailure $name: $verb's refusal is the lint's" "$LINT_SAYS"
    hasnt "R20: $L, onFailure $name: and not the approval hash's" 'changed after it was approved'
    no_session "R20: $L, onFailure $name: $verb" "$before"
    rm -rf "$HWD"; cp -a "$WORK/snap" "$HWD"
  done
}
goes_ahead() {  # goes_ahead <label> start|resume [<run id>]: 0.8.3's approved overlay, written and approved again, runs
  local L=$1 verb=$2 before n; shift 2
  jq "$AS_083" "$GOOD" > "$OV"; record_hash
  hw overlay "$@"; code "$L: hawthorne overlay writes it again" 0
  eq "$L: as it was first written" "$(jq -S . "$OV")" "$(jq -S . "$GOOD")"
  hw approve "$@"; code "$L: and it is approved again" 0
  before=$(calls)
  hw "$verb" "$@"; code "$L: $verb then goes ahead" 0; wait_finished
  n=$(calls); eq "$L: $verb starts one session" "$n" "$((before + 1))"
  [[ -f "$STUB_DIR/call-$n.settings" ]] || printf '{"hooks": {}}\n' > "$STUB_DIR/call-$n.settings"
  eq "R19: $L: the session $verb starts has the run guard blocking on failure" "$(guard_field "$STUB_DIR/call-$n.settings")" '"block"'
}

suite() {  # suite <mock> <slug>, from inside the kit's root
  local m=$1 slug=$2 v name id
  HWD="$ROOT/.agent/hawthorne" OV="$ROOT/.agent/hawthorne/settings.json" GOOD="$WORK/$m-good.json"
  hw preflight "$slug"; code "fixture ($m): preflight" 0
  hw init "$slug" --budget 1h --retries 3 --delegation-file "$WORK/deleg.md"; code "fixture ($m): init" 0
  id=$(basename "$(cat "$HWD/current" 2>/dev/null)" .json); id=${id#run-}; RJ="$HWD/run-$id.json"
  if [[ -s "$RJ" ]]; then ok; else out=$(ls -la "$HWD" 2>&1); bad "fixture ($m): the run file exists"; fi
  hw dry-run; code "fixture ($m): dry run" 0

  # ==== R19: what the writer writes ===================================================================================
  hw overlay; code "$m: the overlay is written" 0
  cp "$OV" "$GOOD"
  eq "R19 ($m): the run guard's hook object blocks on failure" "$(guard_field "$GOOD")" '"block"'
  eq "R19 ($m): and no other object in the overlay has the key" \
    "$(jq -r 'paths | select(.[-1] == "onFailure") | map(tostring) | join(".")' "$GOOD")" hooks.PreToolUse.0.hooks.0.onFailure
  eq "R19 ($m): the gate's hook has none" "$(jq -c '[.hooks.PermissionRequest[].hooks[] | has("onFailure")]' "$GOOD")" '[false]'
  eq "pinned ($m): the first PreToolUse hook is still the run guard" "$(jq -r '.hooks.PreToolUse[0].hooks[0].command' "$GOOD")" "$GUARD"
  hw lint-overlay "$GOOD"; code "pinned ($m): the lint passes the overlay as written" 0; has "pinned ($m): and says so" '^overlay ok: '

  # The nearest neighbour of 0.8.3's overlay: the same file with only the field put back by hand.
  jq "$AS_083 | .hooks.PreToolUse[0].hooks[0].onFailure = \"block\"" "$GOOD" > "$WORK/by-hand.json"
  hw lint-overlay "$WORK/by-hand.json"; code "R20 ($m): the lint passes 0.8.3's overlay once it has the field" 0

  # ==== R20: the lint and approve =====================================================================================
  for v in "${VARIANTS[@]}"; do
    name=${v%%|*}
    jq "${v#*|}" "$GOOD" > "$WORK/wrong.json"
    hw lint-overlay "$WORK/wrong.json"
    code "R20 ($m), onFailure $name: the lint refuses" 2; has "R20 ($m), onFailure $name: the lint says why" "$LINT_SAYS"
    jq '.approved = null' "$RJ" > "$WORK/rj.tmp" && cp "$WORK/rj.tmp" "$RJ"
    cp "$WORK/wrong.json" "$OV"
    hw approve
    code "R20 ($m), onFailure $name: approve refuses" 2; has "R20 ($m), onFailure $name: approve shows the lint's reason" "$LINT_SAYS"
    eq "R20 ($m), onFailure $name: and nothing is approved" "$(jq -r '.approved | tostring' "$RJ")" null
  done

  # ==== R20: start and resume =========================================================================================
  hw overlay; code "$m: the overlay is written again" 0
  hw approve; code "pinned ($m): and approved" 0
  eq "fixture ($m): the hash this test records is the one approve records" "$(approval_hash)" "$(jq -r '.approved.sha' "$RJ")"
  refuses_edited "$m" start
  goes_ahead "$m" start
  refuses_edited "$m" resume "$id"
  goes_ahead "$m" resume "$id"
}

# ==== mocks/web: one repo =============================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
spec docs/specs ofweb ""
git add .kit docs; git commit -qm "spec ofweb"
suite web ofweb

# ==== mocks/workspace: repos under src/, the run's state at the workspace root ========================================
rm -f "$STUB_DIR"/call-*
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
export MOCK_NOW; MOCK_NOW=$(date +%s); echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
spec specs ofws " in pkga"
suite workspace ofws

# ==== R20: MIGRATION.md ===============================================================================================
H='## 0.8.3 to 0.9.0'
eq "R20: MIGRATION.md has one \"$H\" section" "$(grep -cxF -- "$H" "$CORE/MIGRATION.md")" 1
out=$(awk -v h="$H" '$0 == h { on = 1; next } /^## / { on = 0 } on' "$CORE/MIGRATION.md")
has "R20: it speaks of an overlay from 0.8.3" '0\.8\.3'
has "R20: which needs hawthorne overlay" 'hawthorne overlay'
has "R20: and hawthorne approve" 'hawthorne approve'
has "R20: again" '[Aa]gain'

cd "$CORE" || exit 2
finish
