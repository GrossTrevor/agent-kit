#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts and jq
# core-0-9-0-approve T4 (R25, R26; R28 for the pinned cases): `moab start` passes --per-session N on to hawthorne, and
# `moab resume` passes --per-session N and --new-overlay on. What counts is what the run file and the approved copy hold
# afterwards, never how moab builds the call.
# - start: --per-session 2, alone and in either order with --usage-reset, is stored in the run file; preflight still
#   comes first, and --per-session doesn't stand in for --usage-reset. A bad, empty or missing value is refused: the
#   stage stays prepared, nothing is marked running and no session starts.
# - resume: --per-session 0 turns checkpoints off, 3 changes the number, no flag keeps it. After the overlay was changed
#   and approved again, plain resume refuses, naming --new-overlay, and resume --new-overlay goes ahead on the new
#   overlay, also with --per-session in either order. A bad, empty or missing value leaves the stage stopped.
# - A flag the command doesn't take (a typo, --new-overlay on start, --usage-reset or --budget on resume) is refused by
#   name, before preflight, with the campaign's state and the run file byte for byte as they were.
# - Help: `moab --help` is 23 lines, and the lines for start and resume (bin/moab lines 14 and 18) list the flags.
# Green before the change, pinned: start and resume without flags, --usage-reset alone, CLAUDECODE's refusal of both.
# Not pinned: what resume says to these flags when no stage was stopped mid-way, and what an extra plain word does.
# Both mock kits: a two-stage campaign under a fake clock (MOAB_NOW), whose S1 is written into the state as finished, so
# only S2 is prepared; its state is kept as snapshots and each case starts from one. A stub lead holds its session until
# the case is read. Synthetic data only; no git history needed; no timing (`timeout` only caps a command that never
# returns). SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME MOAB_STATUS BRANCH_PREFIX SPECS_TRACKED
T0=1793642400  # 2026-11-02T18:00:00Z, the evening the campaign is approved
export TZ=UTC LC_ALL=C MOAB_NOW=$T0 MOCK_NOW=$T0 STUB_LOGIN_EXPIRES=$(( T0 + 30 * 86400 ))
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
MB="$CORE/bin/moab" HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NEW='check-new one'  # the rule only the re-approved overlay has
bail() { echo "Bail out! $*"; printf '%s\n' "$out" | head -n 40; exit 2; }
mkdir -p "$STUB_DIR" "$HOME/.claude"

# ---- The stubs -------------------------------------------------------------------------------------------------------
# The lead records its settings file and holds until the test says go (it then ends the run as stopped) or the run is
# told to stop, so a run never ends before start or resume has looked at it.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then
  jq -cn --argjson e "$STUB_LOGIN_EXPIRES" '{loggedIn: true, authMethod: "stub", loginExpiresAt: ($e | todate)}'; exit 0
fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*' | wc -l) + 1 ))
prev="" settings=""
for a in "$@"; do [[ "$prev" == --settings ]] && settings=$a; prev=$a; done
cat "$settings" > "$STUB_DIR/call-$n" 2>&1
for (( i = 0; i < 1800; i++ )); do
  [[ -f "$STUB_DIR/go" || -f .agent/hawthorne/stop ]] && break
  sleep 0.1
done
[[ -f .agent/hawthorne/stop ]] || printf 'stopped\n' > .agent/hawthorne/stop
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "NAME   IMAGE   STATUS"' > "$WORK/bin/docker"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
# A failed eq replaces $out, so a case reads what the command printed before it calls went, refused or untouched.
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi; }
must() { run "$@"; [[ "$rc" == 0 ]] || bail "fixture ($M): exit $rc from $*"; }
cst() { jq -r "$1" "$ST" 2>&1; }  # cst <filter>: from the campaign's state
rst() { jq -r "$1" "$RJ" 2>&1; }  # rst <filter>: from the stage's run file
sessions() { find "$STUB_DIR" -maxdepth 1 -name 'call-*' | wc -l | tr -d ' '; }
wait_finished() {
  local i
  for (( i = 0; i < 900; i++ )); do
    [[ ! -f "$HWD/pid" && "$(jq -r '.finished_at // ""' "$RJ" 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  bail "the run never finished ($M): $(tail -n 5 "$HWD"/supervise-*.log 2>&1)"
}
keep() {  # keep <name>: the campaign's and the run's state, and the approved copy, as a snapshot
  mkdir -p "$SNAP/$1" "$HOME/.local/state"
  { cp -a "$ROOT/.agent" "$SNAP/$1/agent" && cp -a "$HOME/.local/state" "$SNAP/$1/state"; } || bail "can't snapshot $1 ($M)"
}
from() {  # from <name>: back to that snapshot, with no session recorded
  SNAPPED=$SNAP/$1
  rm -rf "$ROOT/.agent" "$HOME/.local/state"; rm -f "$STUB_DIR"/*
  { cp -a "$SNAPPED/agent" "$ROOT/.agent" && cp -a "$SNAPPED/state" "$HOME/.local/state"; } || bail "can't restore $1 ($M)"
}
mb() {  # mb <args...>: moab, capped; then whatever run it left going is ended, so a case can be read and restored
  run timeout 90 "$MB" "$@" </dev/null
  : > "$STUB_DIR/go"
  if [[ -f "$HWD/pid" ]]; then wait_finished; fi
}
went() {  # went <label> <per_session wanted>: the stage is running and one session ran
  code "$1: exit 0" 0
  eq "$1: the stage is marked running" "$(cst '.stages[1].status')" running
  eq "$1: and so is the campaign" "$(cst .status)" running
  eq "$1: one session ran" "$(sessions)" 1
  eq "$1: the run file's .per_session" "$(rst .per_session)" "$2"
}
refused() {  # refused <label> <stage status before>: an exit of its own, the stage as it was, no session
  if [[ "$rc" != 0 && "$rc" != 124 ]]; then ok; else bad "$1: refused (exit $rc; 124 is a command that never returned)"; fi
  eq "$1: the stage stays $2" "$(cst '.stages[1].status')" "$2"
  eq "$1: nothing is marked running" "$(cst '[.status, .stages[].status] | map(select(. == "running")) | length')" 0
  eq "$1: no session started" "$(sessions)" 0
  eq "$1: the run file's .per_session is as it was" "$(rst .per_session)" "$(jq -r .per_session "$SNAPPED/agent/hawthorne/${RJ##*/}" 2>&1)"
}
untouched() {  # untouched <label>: the campaign's state and the run file, byte for byte
  if cmp -s "$ST" "$SNAPPED/agent/moab/demo/campaign.json"; then ok
  else out=$(diff "$SNAPPED/agent/moab/demo/campaign.json" "$ST" 2>&1 | head -n 20); bad "$1: the campaign's state is unchanged"; fi
  if cmp -s "$RJ" "$SNAPPED/agent/hawthorne/${RJ##*/}"; then ok
  else out=$(diff "$SNAPPED/agent/hawthorne/${RJ##*/}" "$RJ" 2>&1 | head -n 20); bad "$1: the run file is unchanged"; fi
}
unknown() {  # unknown <start|resume> <the flag it must name> <args...>
  local cmd=$1 flag=$2 L st; shift 2
  L="unknown flag ($M): moab $cmd demo $*"; if [[ "$cmd" == start ]]; then st=prepped; else st=stopped; fi
  from "$st"; mb "$cmd" demo "$@"
  code "$L: exit 2" 2
  hasF "$L: names it" "$flag"
  hasntF "$L: before preflight" '== preflight'
  hasntF "$L: and before hawthorne" '== hawthorne'
  refused "$L" "$st"
  untouched "$L"
}

# ---- The campaign ----------------------------------------------------------------------------------------------------
spec() {  # spec <slug>: one task, approved
  local d="$SPECS/$1"; mkdir -p "$d"
  printf '# %s\n\nSomething small.\n' "$1" > "$d/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$SUF" "$VCMD" "$SUF" > "$d/plan.md"
  must "$KST" init "$1"; must "$KST" sync "$1"; must "$KST" set "$1" phase approved
}
campaign_md() {
  mkdir -p "$SPECS/demo"
  cat > "$SPECS/demo/campaign.md" <<EOF
# Campaign: Flags demo

## Goal
The flags demo is done, in two nights.

## Definition of done
- $VCMD passes on the base with alpha and beta merged.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 5
- Hours a night: 2

## Stages

### S1: Groundwork
- Covers: alpha
- Depends on: none
- Exit criteria:
  - alpha's tasks are done

### S2: The flow
- Covers: beta
- Depends on: none
- Exit criteria:
  - beta's tasks are done

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the reviews.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
}
make_web() {  # one repo with a remote
  ROOT="$WORK/web-repo"; new_git "$ROOT"; cd "$ROOT" || exit 2
  SPECS=docs/specs SUF="" VCMD="mock-verify fast"
  mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  spec alpha; spec beta; campaign_md
  git add .kit docs; git commit -qm "kit, specs and campaign"
  git init -q --bare "$ROOT.remote.git"; git remote add origin "$ROOT.remote.git"; git push -q -u origin main
}
make_workspace() {  # two repos under src/, each with a remote; the campaign at the workspace root
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  SPECS=specs SUF=" in pkga" VCMD="ws-verify quick"
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf; echo "$STUB_LOGIN_EXPIRES" > .wskit/credential
  for p in pkga pkgb; do
    new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
    git init -q --bare "$ROOT/src/$p.remote.git"; git -C "src/$p" remote add origin "$ROOT/src/$p.remote.git"; git -C "src/$p" push -q -u origin main
  done
  spec alpha; spec beta; campaign_md
}
prepare() {  # the snapshots: prepped, usage (the last stage hit a usage limit), stopped, unapproved and reapproved
  local id
  SNAP="$WORK/$M-snap" ST="$ROOT/.agent/moab/demo/campaign.json" HWD="$ROOT/.agent/hawthorne"
  must "$MB" init demo; must "$MB" approve demo
  # S1 ended before the campaign's approval, which counts as a check-in, so S2 can be prepared and started tonight.
  jq --argjson t "$((T0 - 3600))" '.stages[0] |= (.status = "finished" | .started_at = $t - 3600 | .finished_at = $t | .merged_at = $t
    | .outcome = {stop_reason: "all-done", total: 1, done: 1, parked: 0, decisions: [], spent_usd: 0, used_seconds: 60})' "$ST" > "$WORK/t" && cat "$WORK/t" > "$ST"
  must "$MB" prep demo
  id=$(cat "$HWD/current"); RJ="$HWD/run-$id.json" OV="$HWD/settings.json"
  must "$HW" approve "$id"
  COPY="$HOME/.local/state/$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER")/hawthorne/approved/$(printf '%s' "$ROOT" | sha256sum | cut -c1-16)/$id/settings.json"
  eq "fixture ($M): S2 is prepared" "$(cst '.stages | map(.status) | join(" ")')" "finished prepped"
  keep prepped
  jq '.stages[0].outcome.stop_reason = "usage-limit"' "$ST" > "$WORK/t" && cat "$WORK/t" > "$ST"
  keep usage

  # Stopped by the user's own stop. --per-session is written into the run file here, so resume's cases don't need start's.
  from prepped
  must timeout 90 "$MB" start demo
  must "$MB" stop demo; wait_finished; must "$MB" status demo
  eq "fixture ($M): S2 was stopped mid-stage" "$(cst '"\(.status) \(.stages[1].status)"')" "paused stopped"
  jq '.per_session = 2' "$RJ" > "$WORK/t" && cat "$WORK/t" > "$RJ"
  keep stopped
  must "$HW" overlay "$id" --add "$NEW"
  if cmp -s "$OV" "$COPY"; then bail "fixture ($M): the new overlay is the approved copy"; fi
  keep unapproved
  must "$HW" approve "$id"
  keep reapproved
}

# ---- The cases -------------------------------------------------------------------------------------------------------
start_cases() {
  local L v
  L="pinned ($M): start, no flags"
  from prepped; mb start demo; hasF "$L: says so" 'moab: demo stage S2 started'; went "$L" null
  L="R25 ($M): start --per-session 2"
  from prepped; mb start demo --per-session 2; has "$L: preflight came first" '^== preflight S2'; went "$L" 2

  L="pinned ($M): start, after a usage limit"
  from usage; mb start demo; hasF "$L: names --usage-reset" '--usage-reset'; refused "$L" prepped
  L="pinned ($M): start --usage-reset"
  from usage; mb start demo --usage-reset; went "$L" null
  L="R25 ($M): start --usage-reset --per-session 2"
  from usage; mb start demo --usage-reset --per-session 2; went "$L" 2
  L="R25 ($M): start --per-session 2 --usage-reset"
  from usage; mb start demo --per-session 2 --usage-reset; went "$L" 2
  L="R25 ($M): start --per-session 2 alone, after a usage limit"
  from usage; mb start demo --per-session 2; hasF "$L: names --usage-reset" '--usage-reset'; refused "$L" prepped

  for v in x 0; do  # hawthorne's to refuse: moab checks nothing about the number
    L="R25 ($M): start --per-session $v"
    from prepped; mb start demo --per-session "$v"; hasF "$L: in hawthorne's words" 'hawthorne: --per-session'
    refused "$L" prepped
  done
  L="R25 ($M): start --per-session with an empty value"
  from prepped; mb start demo --per-session ""; hasF "$L: names the flag" '--per-session'; refused "$L" prepped
  L="R25 ($M): start --per-session with no value"
  from prepped; mb start demo --per-session; hasF "$L: names the flag" '--per-session'; refused "$L" prepped

  unknown start --per-sesion --per-sesion 3
  unknown start --new-overlay --new-overlay
  unknown start --bogus --per-session 2 --bogus

  L="pinned ($M): start --per-session 2 inside Claude Code"
  from prepped; CLAUDECODE=1 mb start demo --per-session 2; code "$L: exit 2" 2
  hasF "$L: the user gets the command" 'moab start demo'; refused "$L" prepped; untouched "$L"
}
resume_cases() {
  local L v
  L="pinned ($M): resume, no flags"
  from stopped; mb resume demo; hasF "$L: says so" 'S2 continues'; went "$L" 2
  L="R25 ($M): resume --per-session 0"
  from stopped; mb resume demo --per-session 0; went "$L" null
  L="R25 ($M): resume --per-session 3"
  from stopped; mb resume demo --per-session 3; went "$L" 3

  L="R25 ($M): resume --per-session x"
  from stopped; mb resume demo --per-session x; hasF "$L: in hawthorne's words" 'hawthorne: --per-session'
  refused "$L" stopped
  L="R25 ($M): resume --per-session with an empty value"
  from stopped; mb resume demo --per-session ""; hasF "$L: names the flag" '--per-session'; refused "$L" stopped
  L="R25 ($M): resume --per-session with no value"
  from stopped; mb resume demo --per-session; hasF "$L: names the flag" '--per-session'; refused "$L" stopped

  # The overlay was changed and approved again since the run started.
  for v in "" "--per-session 5"; do
    L="pinned ($M): resume ${v:-without flags}, the overlay approved again"
    from reapproved
    # shellcheck disable=SC2086  # two words, or none
    mb resume demo $v
    hasF "$L: names --new-overlay" '--new-overlay'; refused "$L" stopped
    if grep -qF -- "$NEW" "$COPY"; then bad "$L: the approved copy is as it was"; else ok; fi
  done
  while IFS='|' read -r v ps; do
    L="R25 ($M): resume $v, the overlay approved again"
    from reapproved
    # shellcheck disable=SC2086  # one to three words
    mb resume demo $v
    hasF "$L: shows the rule added" "+ Bash($NEW)"
    went "$L" "$ps"
    if cmp -s "$OV" "$COPY"; then ok; else out=$(diff "$COPY" "$OV" 2>&1 | head -n 20); bad "$L: the approved copy is the new overlay"; fi
    out=$(cat "$STUB_DIR/call-1" 2>&1); hasF "$L: and the session runs under it" "Bash($NEW)"
  done <<'EOF'
--new-overlay|2
--new-overlay --per-session 0|null
--per-session 3 --new-overlay|3
EOF
  L="pinned ($M): resume --new-overlay, the overlay not approved"
  from unapproved; mb resume demo --new-overlay; hasF "$L: says to approve it" 'hawthorne approve'; refused "$L" stopped

  unknown resume --per-sesion --per-sesion 3
  unknown resume --bogus --new-overlay --bogus
  unknown resume --usage-reset --usage-reset
  unknown resume --budget --budget 1h

  L="pinned ($M): resume with both flags inside Claude Code"
  from reapproved; CLAUDECODE=1 mb resume demo --per-session 3 --new-overlay; code "$L: exit 2" 2
  hasF "$L: the user gets the command" 'moab resume demo'; refused "$L" stopped; untouched "$L"
}

M=web
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
make_web; prepare; start_cases; resume_cases
M=workspace
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
make_workspace; prepare; start_cases; resume_cases
cd "$CORE" || exit 2

# ---- R26: the help ---------------------------------------------------------------------------------------------------
run "$MB" --help; help=$out
code "R26: moab --help exits 0" 0
eq "pinned: moab --help is 23 lines" "$(printf '%s\n' "$help" | wc -l | tr -d ' ')" 23
out=$(sed -n 24p "$MB"); has "pinned: and ends on the header's last line" '^# Exit: '
for where in "bin/moab line 14|$(sed -n 14p "$MB")" "the help|$(grep -E '^# +moab start ' <<<"$help")"; do
  out=${where#*|}; where=${where%%|*}
  has "pinned: $where: start" '^# +moab start <campaign> .*\[--usage-reset\]'
  hasF "R26: $where: start lists --per-session" '[--per-session N]'
  hasntF "pinned: $where: start has no --new-overlay" '--new-overlay'
done
for where in "bin/moab line 18|$(sed -n 18p "$MB")" "the help|$(grep -E '^# +moab resume ' <<<"$help")"; do
  out=${where#*|}; where=${where%%|*}
  has "pinned: $where: resume" '^# +moab resume <campaign> '
  hasF "R26: $where: resume lists --per-session" '[--per-session N]'
  hasF "R26: $where: resume lists --new-overlay" '[--new-overlay]'
done

finish
