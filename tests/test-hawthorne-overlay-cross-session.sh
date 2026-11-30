#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-6-1 T4 (FB-1, R19; design §8): the run overlay refuses cross-session messages.
#   1. `hawthorne overlay` writes "crossSessionInbound": "refuse" at the top level, even when the user's own settings
#      say "accept", and `hawthorne lint-overlay` passes that overlay.
#   2. The key removed, set to "hold", "accept" or null, or moved under permissions (not at the top level): lint-overlay
#      exits 2, naming the key and the fix (`hawthorne overlay`, then approve again), not "holds a forbidden rule".
#   3. `hawthorne approve` refuses each of those overlays, the same way; the rewritten overlay approves again.
#   4. `hawthorne start` refuses an overlay edited after approval to drop the key, and so does `hawthorne resume`, each
#      naming the key and the fix, and neither starts a lead session. Rewritten and approved again, each goes ahead.
# Both mock kits. A stub `claude` first on PATH ends each run at its first segment. Synthetic data only. SHOW=1 prints
# each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
unset HAWTHORNE_RUN HAWTHORNE_NOW
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"

# ---- the stub lead: records each call, then ends the run at the next safe point
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 ))
printf '%s\n' "$@" > "$STUB_DIR/call-$n.argv"
last=${*: -1}
if [[ "$last" == *"one-command check"* ]]; then  # the sandbox probe, should this machine's settings call for one
  jq -cn '{type: "assistant", message: {content: [{type: "tool_use", id: "t1", name: "Bash", input: {command: "docker compose ps"}}]}}'
  jq -cn '{type: "user", message: {content: [{type: "tool_result", tool_use_id: "t1", is_error: false, content: "NAME"}]}}'
elif [[ "$last" == "/hawthorne "* && -d .agent/hawthorne ]]; then
  printf 'stopped\n' > .agent/hawthorne/stop
fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '#!/usr/bin/env bash\ncat >> "%s/notify.log"; echo >> "%s/notify.log"\n' "$WORK" "$WORK" > "$WORK/bin/notify"
printf '#!/usr/bin/env bash\necho "NAME   IMAGE   STATUS"\n' > "$WORK/bin/docker"
cat > "$WORK/bin/mock-verify" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == diff ]]; then mkdir -p .agent; printf '# Change report: LOW\n' > .agent/change-report.md; echo "VERIFY diff: report written"; exit 0; fi
echo "VERIFY ${1:-fast}: PASS (1 steps)"
EOF
cat > "$WORK/bin/ws-verify" <<'EOF'
#!/usr/bin/env bash
n=0; for b in src/*/build.sh; do [[ -f "$b" ]] || continue; (cd "${b%/build.sh}" && bash build.sh) || { echo "ws-verify ${1:-quick}: FAILED ($b)"; exit 1; }; n=$((n + 1)); done
echo "ws-verify ${1:-quick}: OK ($n repos)"
EOF
chmod +x "$WORK/bin/"*
USER_FILE="$HOME/.claude/settings.json"
printf '{"permissions": {"ask": ["Bash(git push *)"], "deny": ["Bash(rm -rf *)"]}, "sandbox": {"enabled": true, "excludedCommands": ["docker compose *"]}}\n' > "$USER_FILE"
cp "$USER_FILE" "$WORK/user-settings.good"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n## Stop conditions\nThe usual.\n' > "$WORK/deleg.md"

KEY=crossSessionInbound
OV_REL=.agent/hawthorne/settings.json
# Each way an overlay can miss the key: name|jq filter over a good overlay.
VARIANTS=(
  'removed|del(.crossSessionInbound)'
  'hold|.crossSessionInbound = "hold"'
  'accept|.crossSessionInbound = "accept"'
  'null|.crossSessionInbound = null'
  'nested|del(.crossSessionInbound) | .permissions.crossSessionInbound = "refuse"'
)

hw() { run hawthorne "$@"; }
run_id() { cat "$ROOT/.agent/hawthorne/current"; }
segments() {  # how many lead segments (prompt "/hawthorne ...") the stub has seen
  local f n=0
  for f in "$STUB_DIR"/call-*.argv; do [[ -f "$f" ]] || continue; [[ "$(tail -n 1 "$f")" == "/hawthorne "* ]] && n=$((n + 1)); done
  echo "$n"
}
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$ROOT/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$ROOT"/.agent/hawthorne/supervise-*.log 2>/dev/null); bad "the run never finished"; return 1
}
spec() {  # spec <specs dir> <slug> <goal suffix>: one task, approved
  local dir=$1 slug=$2; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  # shellcheck disable=SC2016  # the backticks are markdown
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$3" "$VCMD" "$3" > "$dir/$slug/plan.md"
  kit-status init "$slug" >/dev/null; kit-status sync "$slug" >/dev/null; kit-status set "$slug" phase approved >/dev/null
}
remote_for() { git init -q --bare "$1.remote.git"; git -C "$1" remote add origin "$1.remote.git"; git -C "$1" push -q origin main; git -C "$1" fetch -q origin; }
names_fix() {  # names_fix <label>: $out names the key and the fix, and isn't the forbidden-rule message
  has "$1: names the key" "$KEY"
  has "$1: names the fix, hawthorne overlay" 'hawthorne overlay'
  has "$1: and approving again" 'hawthorne approve|approv[a-z]* (it )?again'
  hasnt "$1: not as a forbidden rule" 'holds a forbidden rule'
}
bad_overlay() {  # bad_overlay <jq filter> <dest>: the good overlay in $WORK/<mock>-good.json, broken
  jq "$1" "$GOOD" > "$2"
}

suite() {  # suite <mock> <slug>, from inside the kit's root
  local m=$1 slug=$2 v name filter f id before
  GOOD="$WORK/$m-good.json"

  hw preflight "$slug"; code "$m: preflight" 0
  hw init "$slug" --budget 1h --retries 3 --delegation-file "$WORK/deleg.md"; code "$m: init" 0
  hw dry-run; code "$m: dry run" 0

  # ---- 1. the overlay writes the key at the top level, and lint passes it
  hw overlay; code "$m: overlay" 0
  cp "$OV_REL" "$GOOD"
  eq "$m: the overlay sets $KEY at the top level" "$(jq -r --arg k "$KEY" 'if type == "object" and has($k) then .[$k] | tostring else "(absent)" end' "$GOOD")" refuse
  eq "$m: as a string" "$(jq -r --arg k "$KEY" '.[$k] | type' "$GOOD")" string
  hw lint-overlay "$ROOT/$OV_REL"; code "$m: lint-overlay passes the written overlay" 0
  has "$m: and says so" '^overlay ok: '
  hasnt "$m: without naming the key as a problem" "$KEY"

  # The user's own settings asking for cross-session messages don't carry into the run.
  jq --arg k "$KEY" '.[$k] = "accept"' "$WORK/user-settings.good" > "$USER_FILE"
  hw overlay; code "$m: overlay, with the user's settings set to accept" 0
  eq "$m: the overlay still says refuse" "$(jq -r --arg k "$KEY" '.[$k] // "(absent)"' "$OV_REL")" refuse
  hw lint-overlay "$ROOT/$OV_REL"; code "$m: and lint passes it" 0
  cp "$WORK/user-settings.good" "$USER_FILE"
  hw overlay; code "$m: overlay again, with the usual user settings" 0

  # ---- 2. and 3. each overlay without the key: lint and approve refuse, naming the key and the fix
  for v in "${VARIANTS[@]}"; do
    name=${v%%|*}; filter=${v#*|}
    f="$WORK/$m-$name.json"
    bad_overlay "$filter" "$f"
    hw lint-overlay "$f"; code "$m ($name): lint-overlay refuses" 2
    names_fix "$m ($name): lint-overlay"
    hasnt "$m ($name): lint-overlay doesn't call it ok" '^overlay ok: '
    cp "$f" "$OV_REL"
    hw approve; code "$m ($name): approve refuses" 2
    names_fix "$m ($name): approve"
  done
  hw overlay; code "$m: overlay rewrites it" 0
  eq "$m: with the key back" "$(jq -r --arg k "$KEY" '.[$k] // "(absent)"' "$OV_REL")" refuse
  hw approve; code "$m: the rewritten overlay approves" 0

  # ---- 4. start refuses an overlay edited after approval
  bad_overlay 'del(.crossSessionInbound)' "$OV_REL"
  before=$(segments)
  hw start; code "$m: start refuses an overlay edited to drop the key after approval" 2
  names_fix "$m: start"
  eq "$m: and starts no lead session" "$(segments)" "$before"
  if [[ -f "$ROOT/.agent/hawthorne/pid" ]]; then out=$(cat "$ROOT/.agent/hawthorne/pid"); bad "$m: start left no running session"; wait_finished; else ok; fi
  hw overlay; code "$m: rewritten" 0
  hw approve; code "$m: and approved again" 0
  if (( $(segments) == before )); then  # a start that wrongly went ahead above has already started the run
    hw start; code "$m: start then goes ahead" 0; wait_finished
  fi
  id=$(run_id)

  # ... and so does resume
  bad_overlay '.crossSessionInbound = "accept"' "$OV_REL"
  before=$(segments)
  hw resume "$id"; code "$m: resume refuses an overlay edited to accept after approval" 2
  names_fix "$m: resume"
  eq "$m: and starts no lead session" "$(segments)" "$before"
  if [[ -f "$ROOT/.agent/hawthorne/pid" ]]; then out=$(cat "$ROOT/.agent/hawthorne/pid"); bad "$m: resume left no running session"; wait_finished; else ok; fi
  hw overlay "$id"; code "$m: rewritten after the run started" 0
  hw approve "$id"; code "$m: and approved again" 0
  before=$(segments)
  hw resume "$id"; code "$m: resume then goes ahead" 0; wait_finished
  eq "$m: with one more lead session" "$(segments)" "$((before + 1))"
}

# ================================================================================================================
# mocks/web: one repo
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
spec docs/specs csweb ""
git add .kit docs; git commit -qm "spec csweb"; remote_for "$ROOT"
suite web csweb

# ================================================================================================================
# mocks/workspace: repos under src/, the run's state at the workspace root
# ================================================================================================================
rm -f "$STUB_DIR"/call-*
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"
  printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add build.sh; git -C "src/$p" commit -qm build; remote_for "$ROOT/src/$p"
done
export MOCK_NOW; MOCK_NOW=$(date +%s); echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
spec specs csws " in pkga"
suite workspace csws

finish
