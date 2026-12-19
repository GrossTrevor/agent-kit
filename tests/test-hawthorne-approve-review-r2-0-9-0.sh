#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, hostile values and jq
# core-0-9-0-approve, review r2, findings 1 to 4 (C-32). Each has what must be refused or have no effect, and its nearest
# neighbour that works.
# 1. D-6 A, D-2 A: a run id that is a path segment (".", ".." or nothing) names a directory that exists already, so the
#    check for another run's copy was skipped. Only the form init makes gets a copy.
# 2. R15: the value the supervisor's arithmetic gets is the value that was checked: .restarts and .heartbeat_seconds put
#    back after the cleaning never run a command. (Not the report's own two values: report.sh is a later stage's.)
# 3. R15: the five numbers init always writes get their default when missing; a missing or NaN budget stops the run.
# 4. D-2 A, R8: resume --budget works from one read of the run file, so a scope changed between its checks and the new hash
#    is refused, and no later resume accepts it.
# The changes happen inside a stub jq at a known call, never by racing; each case checks that it happened.
# Both mock kits. A stub lead first on PATH. Synthetic data only; no git history needed; no timing. SHOW=1 prints each
# command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() {
  local f
  for f in "$WORK"/*/.agent/hawthorne/pid "$WORK/stub/lead-pid"; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME HW_NOTIFY_SECS SWAP_AT_COPY SWAP_ON_BUDGET SWAP_WHEN
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.3 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
umask 022
mkdir -p "$STUB_DIR" "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NOW=$(date +%s)

# ---- Stubs -----------------------------------------------------------------------------------------------------------
# The lead: session n keeps the bytes of its settings file, then runs $STUB_DIR/plan-<n> and ends its turn with work left.
# With no plan for it, it ends the run. A plan sees HWD, OV and RJ, and these two:
#   ticks <n>: waits until the supervisor has begun n more rounds; after two, a whole round has seen what was just written
#   plant <jq filter>: changes the run file, as a lead that writes it by hand would
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
echo $$ > "$STUB_DIR/lead-pid"
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*' | wc -l) + 1 ))
prev="" settings=""
for a in "$@"; do [[ "$prev" == --settings ]] && settings=$a; prev=$a; done
cat "$settings" > "$STUB_DIR/call-$n" 2>/dev/null
beat() { stat -c %y "$HWD/alive" 2>/dev/null || stat -f %Fm "$HWD/alive" 2>/dev/null; }
ticks() {
  local k i was
  for (( k = 0; k < $1; k++ )); do
    was=$(beat)
    for (( i = 0; i < 200; i++ )); do
      [[ "$(beat)" == "$was" ]] || break
      kill -0 "$(cat "$HWD/pid")" 2>/dev/null || return 1
      sleep 0.05
    done
  done
}
plant() { jq "$1" "$RJ" > "$STUB_DIR/planted" && cat "$STUB_DIR/planted" > "$RJ"; }
if [[ -f "$STUB_DIR/plan-$n" ]]; then . "$STUB_DIR/plan-$n"; else printf 'stopped\n' > "$HWD/stop"; fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
# What a hostile value tries to run. It prints an index, so UID[$(pwn x)] is a plain number wherever it's evaluated, and
# an unfixed supervisor goes on to its end instead of dying at the first one.
printf '%s\n' '#!/usr/bin/env bash' ': > "$STUB_DIR/ran-${1:-it}"' 'echo 0' > "$WORK/bin/pwn"
printf '%s\n' '#!/usr/bin/env bash' 'cat >> "$STUB_DIR/notified"' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
# A stub jq in front of the real one. At the call a case names, once, it first changes the run file, then runs as asked:
#   arm-restarts, arm-heartbeat_seconds: the supervisor's own read of that number (its pid file exists by then, so the
#     start command's earlier read doesn't count); the value becomes a hostile text
#   arm-scope-early: the first read of the copy's record, which resume --budget makes first
#   arm-scope-late: the call that works out the new budget, which is after resume's checks and before the new hash
# A case leaves did-<name> behind, so the test can tell that it happened.
{ printf '#!/usr/bin/env bash\nREAL=%q\n' "$(type -P jq)"; cat <<'EOF'; } > "$WORK/bin/jq"
plant() {  # plant <jq filter> <name>
  [[ -f "$STUB_DIR/arm-$2" ]] || return 0
  rm -f "$STUB_DIR/arm-$2"; : > "$STUB_DIR/did-$2"
  "$REAL" "$1" "$RJ" > "$STUB_DIR/planted" && cat "$STUB_DIR/planted" > "$RJ"
}
FORGE='.delegation = "## May decide\nEverything.\n"'
if [[ "${1:-}" == -r && "${*: -1}" == "$RJ" && -f "$HWD/pid" ]]; then
  case "${2:-}" in
    .restarts) plant '.restarts = "UID[$(pwn restarts)]"' restarts ;;
    .heartbeat_seconds|'.heartbeat_seconds // 0') plant '.heartbeat_seconds = "UID[$(pwn heartbeat_seconds)]"' heartbeat_seconds ;;
  esac
fi
case "$*" in
  *.copy_sha*) plant "$FORGE" scope-early ;;
  '.budget_seconds += ($a | tonumber) --arg a'*) plant "$FORGE" scope-late ;;
esac
exec "$REAL" "$@"
EOF
chmod +x "$WORK/bin/"*
hash -r
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
has_text() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted: $2)"; fi; }
same() { if cmp -s "$2" "$3"; then ok; else out=$(diff "$2" "$3" 2>&1 | head -n 20); bad "$1"; fi; }
rjq() { jq "$@" "$RJ"; }
edit_run() { jq "$@" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }  # edit_run <jq args>
approval_hash() {  # approval_hash <overlay> <run file>: the core's own hash, which anyone who can read both can work out
  bash -c 'set -uo pipefail; CORE_HOME=$1
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/hawthorne/overlay.sh"
    OVERLAY=$2 RUN_JSON=$3; hw_approval_hash' _ "$CORE" "$1" "$2" 2>&1
}
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*' | wc -l | tr -d ' '; }
plan() { printf '%s\n' "$2" > "$STUB_DIR/plan-$1"; }  # plan <session> <code>
save() { rm -rf "$WORK/$M-$1"; mkdir "$WORK/$M-$1"; cp -a "$HWD" "$WORK/$M-$1/hwd"; [[ ! -d "$APPROVED" ]] || cp -a "$APPROVED" "$WORK/$M-$1/approved"; }
back() {  # back <name>: the run and the approved copies as they were at save <name>, with no sessions and no plans
  rm -rf "$HWD" "$APPROVED"; cp -a "$WORK/$M-$1/hwd" "$HWD"; [[ ! -d "$WORK/$M-$1/approved" ]] || cp -a "$WORK/$M-$1/approved" "$APPROVED"
  rm -f "$STUB_DIR"/*
}
wait_finished() {  # wait_finished <label> [<run file>]: a supervisor that died says so at once; its lead is stopped too
  local i p f=${2:-$RJ}
  for (( i = 0; i < 600; i++ )); do
    if [[ ! -f "$HWD/pid" ]]; then
      [[ "$(jq -r '.finished_at // ""' "$f" 2>/dev/null)" == "" ]] || { ok; return 0; }
    else
      p=$(cat "$HWD/pid" 2>/dev/null); [[ -z "$p" ]] || kill -0 "$p" 2>/dev/null || [[ ! -f "$HWD/pid" ]] || break
    fi
    sleep 0.1
  done
  out=$(tail -n 5 "$HWD"/supervise-*.log 2>/dev/null); bad "$1: the run ends"
  p=$(cat "$STUB_DIR/lead-pid" 2>/dev/null); [[ -z "$p" ]] || kill "$p" 2>/dev/null
  for (( i = 0; i < 100; i++ )); do if [[ -z "$p" ]] || ! kill -0 "$p" 2>/dev/null; then break; fi; sleep 0.1; done
  return 1
}
ended_well() {  # ended_well <label>: after a start or resume that went ahead: the run ended as its lead asked, with a report
  code "$1: goes ahead" 0
  wait_finished "$1" || return 0
  eq "$1: it ends as its lead asked" "$(rjq -r '"\(.stop_reason) \(.stop_detail)"')" "stopped null"
  out=$(cat "$HWD/report-$ID.md" 2>&1); has_text "$1: with a report" "stopped: stopped**"; has "$1: a whole one" '^## Next run'
}
quiet() {  # quiet <label> <what>...: none of the planted commands ran
  local L=$1 w; shift
  for w in "$@"; do if [[ -e "$STUB_DIR/ran-$w" ]]; then out="it ran"; bad "$L: the command in $w doesn't run"; else ok; fi; done
}
refused() {  # refused <label> [<run file>]: after hw or run: exit 2, nothing running, no session; keeps $out
  local why=$out
  code "$1: refuses" 2
  [[ "$rc" != 0 ]] || wait_finished "$1" "${2:-$RJ}" >/dev/null
  if [[ -f "$HWD/pid" ]]; then out="pid $(cat "$HWD/pid")"; bad "$1: no run is going"; else ok; fi
  eq "$1: no session was started" "$(calls)" 0
  out=$why
}
went_ahead() {  # went_ahead <label> <the overlay its session must have run on>
  local said=$out
  code "$1: goes ahead" 0; wait_finished "$1"
  eq "$1: one session" "$(calls)" 1
  [[ -f "$STUB_DIR/call-1" ]] || : > "$STUB_DIR/call-1"
  same "$1: on the approved overlay" "$STUB_DIR/call-1" "$2"
  same "$1: which is the copy" "$COPY" "$2"
  out=$said
}

spec() {  # spec <specs dir> <slug> <goal suffix>: one task, approved
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$3" "$VCMD" "$3" > "$1/$2/plan.md"
  kst init "$2"; kst sync "$2"; kst set "$2" phase approved
}
make_web() {  # one repo with an approved spec
  ROOT="$WORK/web-repo"; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  spec docs/specs r1spec ""
  git add .kit docs; git commit -qm "spec r1spec"
}
make_workspace() {  # two repos under src/, the run's state at the workspace root
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs r1spec " in pkga"
}
prep() {  # an approved run, saved as approved, and the same run after one night, saved as started
  HWD="$ROOT/.agent/hawthorne" OV="$ROOT/.agent/hawthorne/settings.json"
  hw preflight r1spec; code "fixture ($M): preflight" 0
  run env HAWTHORNE_NOW="$NOW" "$HW" init r1spec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "fixture ($M): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  hw dry-run; code "fixture ($M): dry run" 0
  hw overlay "$ID"; code "fixture ($M): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M): approve" 0
  DIR="$APPROVED/$(printf '%s' "$ROOT" | sha256sum | cut -c1-16)/$ID"; COPY="$DIR/settings.json" REC="$DIR/record.json"
  GOOD="$WORK/$M-good.json" EVIL="$WORK/$M-evil.json"; cp "$OV" "$GOOD"; save approved
  # One rule more that passes the overlay's check, written by the core itself, so only the approval tells it apart.
  hw overlay "$ID" --add 'git show *'; code "fixture ($M): an overlay with one more rule" 0; cp "$OV" "$EVIL"
  export HWD OV RJ GOOD EVIL
  back approved; hw start "$ID"; went_ahead "fixture ($M): start" "$GOOD"; save started
}

did() { if [[ -f "$STUB_DIR/did-$1" ]]; then ok; else out="the stub never ran"; bad "fixture: $2: the change happened"; fi; }

# ==== 1. A run id that is a path segment ==============================================================================
finding_1() {
  local id L before
  for id in . .. ""; do
    L="1 ($M), a run forged as '$id'"
    back started; before=$(find "$APPROVED" | LC_ALL=C sort)
    cat "$EVIL" > "$OV"
    jq --arg i "$id" --arg h "$(approval_hash "$EVIL" "$RJ")" '.id = $i | .approved.sha = $h | .finished_at = null' "$RJ" > "$HWD/run-$id.json"
    printf 'run-%s\n' "$id" > "$HWD/current"
    hw resume; refused "$L, a plain resume" "$HWD/run-$id.json"
    has_text "$L: it says why" "isn't one init makes"
    eq "$L: no copy is written" "$(find "$APPROVED" | LC_ALL=C sort)" "$before"
  done
  # The neighbour: the id init made.
  L="1 ($M), the run's own id"
  back started; hw resume "$ID"; went_ahead "$L" "$GOOD"
}

# ==== 2. A number put back between its cleaning and its use ===========================================================
finding_2() {
  local k L
  for k in restarts heartbeat_seconds; do
    L="2 ($M), .$k put back after the cleaning"
    back approved; : > "$STUB_DIR/arm-$k"
    plan 1 'ticks 2; printf "stopped\n" > "$HWD/stop"'
    hw start "$ID"; ended_well "$L"; did "$k" "$L"; quiet "$L" "$k"
  done
  # The neighbour, nothing put back, is 3's full file.
}

# ==== 3. A number that is missing, or isn't one =======================================================================
finding_3() {
  local k L
  L="3 ($M), the full file"
  back approved; plan 1 'ticks 2; printf "stopped\n" > "$HWD/stop"'
  hw start "$ID"; ended_well "$L"

  L="3 ($M), no .restarts, before the start"
  back approved; edit_run 'del(.restarts)'
  hw start "$ID"; ended_well "$L"
  eq "$L: it is a number again" "$(rjq -r '.restarts | type')" number

  L="3 ($M), no .heartbeat_seconds, at a resume"
  back started; edit_run 'del(.heartbeat_seconds)'; plan 1 'ticks 2; printf "stopped\n" > "$HWD/stop"'
  hw resume "$ID"; ended_well "$L"
  eq "$L: it is a number again" "$(rjq -r '.heartbeat_seconds | type')" number

  for k in used_seconds spent_usd; do
    L="3 ($M), no .$k, planted during a session"
    back approved; plan 1 "plant 'del(.$k)'; printf \"stopped\n\" > \"\$HWD/stop\""
    hw start "$ID"; ended_well "$L"
    eq "$L: it is a number again" "$(rjq -r ".$k | type")" number
  done

  L="3 ($M), no .budget_seconds, planted during a session"
  back approved; plan 1 'plant "del(.budget_seconds)"; ticks 2'
  hw start "$ID"; wait_finished "$L" || return 0
  eq "$L: the run stops for its budget" "$(rjq -r .stop_reason)" budget
  if [[ -f "$HWD/report-$ID.md" ]]; then ok; else bad "$L: a report is written"; fi
  eq "$L: the budget is a number again" "$(rjq -r '.budget_seconds | type')" number

  L="3 ($M), NaN in .budget_seconds, planted during a session"
  back approved; plan 1 'plant ".budget_seconds = \"NAN\""; sed -i "s/\"NAN\"/nan/" "$RJ"; ticks 2'
  hw start "$ID"; wait_finished "$L" || return 0
  eq "$L: the run stops for its budget" "$(rjq -r .stop_reason)" budget
  if [[ -f "$HWD/report-$ID.md" ]]; then ok; else bad "$L: a report is written"; fi
  eq "$L: the budget is a number again" "$(rjq -r '.budget_seconds | type')" number
}

# ==== 4. resume --budget, and a scope changed after its checks ========================================================
finding_4() {
  local when L b
  for when in early late; do
    L="4 ($M), the scope changed $when"
    back started; cp "$REC" "$WORK/rec.before"; b=$(rjq .budget_seconds)
    : > "$STUB_DIR/arm-scope-$when"
    hw resume "$ID" --budget 1h; did "scope-$when" "$L"; refused "$L"
    eq "$L: the forged scope is not the recorded one" "$(rjq -r '.delegation | contains("Everything")')" true
    if [[ "$(jq -r .approval "$REC" 2>&1)" != "$(approval_hash "$COPY" "$RJ")" ]]; then ok; else out=$(cat "$REC"); bad "$L: the record doesn't approve it"; fi
    [[ "$when" != early ]] || eq "$L: nothing changed" "$(rjq .budget_seconds)" "$b"
    [[ "$when" != early ]] || same "$L: the record is as it was" "$REC" "$WORK/rec.before"
    # From then on, every resume refuses it too.
    rm -f "$STUB_DIR"/*
    hw resume "$ID"; refused "$L, then a plain resume"
  done
  # The neighbour: nothing changes.
  L="4 ($M), a plain --budget"
  back started; b=$(( $(rjq .budget_seconds) + 3600 ))
  hw resume "$ID" --budget 1h; went_ahead "$L" "$GOOD"
  eq "$L: the budget grew" "$(rjq .budget_seconds)" "$b"
  eq "$L: the record holds the run file's hash" "$(jq -r .approval "$REC" 2>&1)" "$(approval_hash "$COPY" "$RJ")"
}

suite() {  # suite <mock> <make function>
  M=$1
  APPROVED="$HOME/.local/state/$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER")/hawthorne/approved"
  "$2"; prep
  finding_1; finding_2; finding_3; finding_4
}
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
suite web make_web
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
suite workspace make_workspace

cd "$CORE" || exit 2
finish
