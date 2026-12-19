#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, a child shell's code, jq and markdown
# core-0-9-0-approve T1 (C-32; R6, R8, R11, D-2 A): resume --budget checks the approved copy BEFORE it adds time or
# rewrites the record, so a forged approval can't get through by asking for more budget.
# - (a) the run file's scope forged with a recomputed .approved.sha: resume --budget refuses (exit 2), starts no session,
#   leaves .budget_seconds and the record's bytes as they were.
# - (b) a copy or record that was damaged: likewise refused with --budget.
# - (c) the neighbours that pass: --budget on an intact run goes ahead and the record has the new hash; --new-overlay
#   with --budget on a legitimately re-approved, changed overlay goes ahead.
# The run file goes back to its pre-forgery bytes after (a), and the copy and record come back after (b), so (c) starts
# from an intact run.
# Both mock kits. A stub lead first on PATH records each session and ends the run. Synthetic data only; no git history
# needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.5 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
export XDG_STATE_HOME="$WORK/xdg-state"
umask 022
mkdir -p "$STUB_DIR" "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NOW=$(date +%s)

# ---- The stub lead: records each session's settings file, then ends the run at the next safe point
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 ))
prev="" settings=""
for a in "$@"; do [[ "$prev" == --settings ]] && settings=$a; prev=$a; done
[[ -n "$settings" && -f "$settings" ]] && cat "$settings" > "$STUB_DIR/call-$n.settings"
printf '%s\n' "$@" > "$STUB_DIR/call-$n.argv"
[[ -d .agent/hawthorne ]] && printf 'stopped\n' > .agent/hawthorne/stop
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
SETTINGS='{"sandbox": {"enabled": true}}'
printf '%s\n' "$SETTINGS" > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
hw_split() {  # hw_split <args>: $out is stdout alone; on a failure stderr follows it
  out=$("$HW" "$@" 2>"$WORK/err"); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s\n%s\n' "$*" "$out"; cat "$WORK/err"; fi
  (( rc == 0 )) || out+=$'\n'"stderr: $(cat "$WORK/err")"
  return 0
}
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
same() { if cmp -s "$2" "$3"; then ok; else out=$(diff "$2" "$3" 2>&1 | head -n 20); bad "$1"; fi; }
rjq() { jq "$@" "$RJ"; }
edit_run() { jq "$1" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }        # edit_run <jq filter>
approval_hash() {  # approval_hash <overlay> <run file>: the core's own hash of the two
  bash -c 'set -uo pipefail; CORE_HOME=$1
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/hawthorne/overlay.sh"
    OVERLAY=$2 RUN_JSON=$3; hw_approval_hash' _ "$CORE" "$1" "$2" 2>&1
}
approve_at() {  # approve_at <label> <seconds ago>: approves $ID at a time of its own
  run env HAWTHORNE_NOW=$((NOW - $2)) "$HW" approve "$ID"; code "$1: approve" 0
}
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' '; }
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$HWD/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished"; return 1
}
snap() { rm -rf "$WORK/snap"; cp -a "$HWD" "$WORK/snap"; before=$(calls); }
refused() {  # refused <label>: after hw, which must have refused: exit 2, nothing running, no session
  local why=$out
  code "$1: refuses" 2
  if [[ -f "$HWD/pid" ]]; then out="pid $(cat "$HWD/pid")"; bad "$1: no run is going"; wait_finished; else ok; fi
  eq "$1: no session was started" "$(calls)" "$before"
  rm -rf "$HWD"; cp -a "$WORK/snap" "$HWD"
  out=$why
}
keep_copy() { cp "$COPY" "$WORK/kept.settings" 2>/dev/null; cp "$REC" "$WORK/kept.record" 2>/dev/null; return 0; }
find_copy() {  # find_copy <label>: sets DIR, COPY and REC to this run's directory, the only one there
  local d; local -a hits=()
  while IFS= read -r d; do [[ -z "$d" ]] || hits+=("$d"); done < <(find "$APPROVED" -mindepth 2 -maxdepth 2 -name "$ID" 2>/dev/null)
  if (( ${#hits[@]} == 1 )); then ok; else out=$(find "$APPROVED" 2>&1); bad "$1: one directory approved/<16 hex>/<run>"; fi
  DIR=${hits[0]:-"$WORK/no-copy/none"}; COPY="$DIR/settings.json" REC="$DIR/record.json"
}
went_ahead() {  # went_ahead <label>: after hw_split resume, which must have run one session on the live overlay
  local n L=$1 said=$out
  code "$L: goes ahead" 0; wait_finished
  n=$(calls); eq "$L: one session" "$n" "$((before + 1))"
  [[ -f "$STUB_DIR/call-$n.settings" ]] || : > "$STUB_DIR/call-$n.settings"
  same "$L: the session's settings are the overlay's bytes" "$STUB_DIR/call-$n.settings" "$OV"
  out=$said
}

spec() {  # spec <specs dir> <slug> <goal suffix>: one task, approved
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$3" "$VCMD" "$3" > "$1/$2/plan.md"
  kst init "$2"; kst sync "$2"; kst set "$2" phase approved
}
make_web() {  # make_web <root>: one repo with an approved spec
  ROOT=$1; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit .claude; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
  printf '.agent/\n.claude/\n' > .git/info/exclude
  spec docs/specs acspec ""
  git add .kit docs; git commit -qm "spec acspec"
}
make_workspace() {  # make_workspace <root>: two repos under src/, the run's state at the workspace root
  local p; ROOT=$1; mkdir -p "$ROOT/.wskit" "$ROOT/.claude" "$ROOT/src"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs acspec " in pkga"
}
prep() {  # prep <label>: a run in $ROOT whose id comes from $NOW, with its overlay written
  printf '%s\n' "$SETTINGS" > "$ROOT/.claude/settings.local.json"
  HWD="$ROOT/.agent/hawthorne" OV="$ROOT/.agent/hawthorne/settings.json"
  hw preflight acspec; code "fixture ($1): preflight" 0
  run env HAWTHORNE_NOW="$NOW" "$HW" init acspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "fixture ($1): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  if [[ -n "$ID" && -s "$RJ" ]]; then ok; else out=$(ls -la "$HWD" 2>&1); bad "fixture ($1): the run file exists"; fi
  hw dry-run; code "fixture ($1): dry run" 0
  hw overlay; code "fixture ($1): the overlay is written" 0
}

suite() {  # suite <mock> <make function>
  local m=$1 make=$2 before old_budget old_sha forged bad_file
  KIT=$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER"); APPROVED="$HOME/.local/state/$KIT/hawthorne/approved"
  "$make" "$WORK/$m-a"; prep "$m"
  approve_at "fixture ($m)" 3600
  snap; hw_split start; code "fixture ($m): start" 0; wait_finished
  find_copy "fixture ($m)"; keep_copy

  # ==== (a) the run file's scope forged, its approval hash recomputed =================================================
  old_budget=$(rjq .budget_seconds)
  cp "$RJ" "$WORK/pre-forgery.run.json"
  edit_run '.retries = 9'
  forged=$(approval_hash "$OV" "$RJ"); edit_run ".approved.sha = \"$forged\""
  snap; hw resume "$ID"; refused "(a) ($m), resume, the run's scope forged"
  hw resume "$ID" --budget 1h
  eq "(a) ($m): a refused resume --budget adds no time" "$(rjq .budget_seconds)" "$old_budget"
  eq "(a) ($m): nor does it change the approval hash" "$(rjq -r .approved.sha)" "$forged"
  same "(a) ($m): and the record's bytes are as they were" "$REC" "$WORK/kept.record"
  same "(a) ($m): and so is the copy" "$COPY" "$WORK/kept.settings"
  has "(a) ($m): it says the record isn't the run's approval" "isn't the run file's approval hash"
  refused "(a) ($m), resume --budget, the run's scope forged"
  # Undo the forgery: (c) must start from the run as it was, .retries and .approved.sha included.
  cat "$WORK/pre-forgery.run.json" > "$RJ"; cat "$WORK/kept.settings" > "$COPY"; cat "$WORK/kept.record" > "$REC"

  # ==== (b) a copy or record that was damaged =========================================================================
  for bad_file in settings.json record.json; do
    if [[ "$bad_file" == record.json ]]; then printf '{' > "$REC"; else echo >> "$COPY"; fi
    cp "$REC" "$WORK/damaged.record"; cp "$COPY" "$WORK/damaged.settings"
    old_budget=$(rjq .budget_seconds); snap
    hw resume "$ID" --budget 1h
    eq "(b) ($m), $bad_file damaged: a refused resume --budget adds no time" "$(rjq .budget_seconds)" "$old_budget"
    same "(b) ($m), $bad_file damaged: the record is left as it was" "$REC" "$WORK/damaged.record"
    same "(b) ($m), $bad_file damaged: and so is the copy" "$COPY" "$WORK/damaged.settings"
    refused "(b) ($m), resume --budget, $bad_file damaged"
    cat "$WORK/kept.settings" > "$COPY"; cat "$WORK/kept.record" > "$REC"
  done

  # ==== (c) the neighbours that pass ==================================================================================
  old_budget=$(rjq .budget_seconds); old_sha=$(rjq -r .approved.sha); snap
  hw_split resume "$ID" --budget 1h
  went_ahead "(c) ($m): resume --budget on an intact run"
  eq "(c) ($m): the budget grew" "$(rjq .budget_seconds)" "$((old_budget + 3600))"
  if [[ "$(rjq -r .approved.sha)" != "$old_sha" ]]; then ok; else out=$old_sha; bad "(c) ($m): the approval hash changed"; fi
  eq "(c) ($m): the record holds the new hash" "$(jq -r .approval "$REC" 2>&1)" "$(rjq -r .approved.sha)"
  eq "(c) ($m): and the run file's hash is the core's own" "$(approval_hash "$COPY" "$RJ")" "$(rjq -r .approved.sha)"
  keep_copy

  hw overlay "$ID" --add 'git status *'; code "fixture ($m): an overlay with one more rule" 0
  approve_at "(c) ($m), a changed overlay" 600
  old_budget=$(rjq .budget_seconds); snap
  hw_split resume "$ID" --new-overlay --budget 1h
  went_ahead "(c) ($m): resume --new-overlay --budget"
  eq "(c) ($m): the budget grew" "$(rjq .budget_seconds)" "$((old_budget + 3600))"
  same "(c) ($m): the copy is the new overlay" "$COPY" "$OV"
  eq "(c) ($m): the record holds the run file's hash" "$(jq -r .approval "$REC" 2>&1)" "$(rjq -r .approved.sha)"
}

export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
suite web make_web
rm -f "$STUB_DIR"/call-*
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
suite workspace make_workspace

cd "$CORE" || exit 2
finish
