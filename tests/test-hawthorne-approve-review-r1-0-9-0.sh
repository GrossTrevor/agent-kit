#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, hostile values and jq
# core-0-9-0-approve, review r1, findings 1 to 7 (C-32). Each has what must be refused or have no effect, and its nearest
# neighbour that works.
# 1. R15: the supervisor runs in the user's shell, so no value the lead can write may run a command there by way of bash
#    arithmetic: stop.grace, and the run file's .heartbeat_seconds, .restarts, .gate_lines_at_start and .budget_seconds
#    (the last two in the morning report). The run still ends with a report. Numbers work as before.
# 2. D-6 A (narrows R9): no copy for this run, but another run of this repo has one: resume refuses without --new-overlay.
#    A run forged through `current` is that case. Another repo's copy doesn't count.
# 3. R6, R8: an overlay swapped while resume --budget works never becomes the copy; a good --budget rewrites the record only.
# 4. R6 (workspace only: git prints a single repo's real path): one copy for a run, however the root is reached.
# 5. R2, R7: no control character from a rule, the approval time, a run id or a campaign's name reaches the terminal.
# 6. R6, R25: a campaign stage's refusals name moab resume, a plain run's hawthorne resume.
# 7. R4: an overlay swapped while start makes the copy refuses the start. Green before the fixes, pinned: no test had it.
# Swaps happen inside stubs of mv, chmod and mkdir, at a known step, never by racing; each case checks that it happened.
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
# mv puts the run file in place. With SWAP_ON_BUDGET=<seconds>, the overlay is swapped for $EVIL just before or just after
# (SWAP_WHEN) the run file with that budget lands.
{ printf '#!/usr/bin/env bash\nREAL=%q\n' "$(type -P mv)"; cat <<'EOF'; } > "$WORK/mv"
hit=0
if [[ -n "${SWAP_ON_BUDGET:-}" && "${*: -1}" == "$RJ" && ! -f "$STUB_DIR/swapped" ]] \
  && jq -e --argjson b "$SWAP_ON_BUDGET" '.budget_seconds == $b' "${*: -2:1}" >/dev/null 2>&1; then hit=1; fi
swap() { : > "$STUB_DIR/swapped"; cat "$EVIL" > "$OV"; }
if (( hit )) && [[ "${SWAP_WHEN:-}" == before ]]; then swap; fi
"$REAL" "$@"; rc=$?
if (( hit )) && [[ "${SWAP_WHEN:-}" == after ]]; then swap; fi
exit $rc
EOF
# mkdir and chmod make the copy's directories, after the approval was checked and before the overlay is copied. With
# SWAP_AT_COPY set, the first of them there swaps the overlay.
for c in mkdir chmod; do
  { printf '#!/usr/bin/env bash\nREAL=%q\n' "$(type -P "$c")"; cat <<'EOF'; } > "$WORK/$c"
if [[ -n "${SWAP_AT_COPY:-}" && "${*: -1}" == */hawthorne/approved* && ! -f "$STUB_DIR/swapped" ]]; then
  : > "$STUB_DIR/swapped"; cat "$EVIL" > "$OV"
fi
exec "$REAL" "$@"
EOF
done
chmod +x "$WORK/mv" "$WORK/mkdir" "$WORK/chmod" "$WORK/bin/"*
mv "$WORK/mv" "$WORK/mkdir" "$WORK/chmod" "$WORK/bin/"
hash -r
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
has_text() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted: $2)"; fi; }
no_text() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }
same() { if cmp -s "$2" "$3"; then ok; else out=$(diff "$2" "$3" 2>&1 | head -n 20); bad "$1"; fi; }
rjq() { jq "$@" "$RJ"; }
edit_run() { jq "$@" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }  # edit_run <jq args>
approval_hash() {  # approval_hash <overlay> <run file>: the core's own hash, which anyone who can read both can work out
  bash -c 'set -uo pipefail; CORE_HOME=$1
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/hawthorne/overlay.sh"
    OVERLAY=$2 RUN_JSON=$3; hw_approval_hash' _ "$CORE" "$1" "$2" 2>&1
}
widen() {  # the overlay with one more rule, and its hash recorded as approved: what approving it again leaves, forged or not
  cat "$EVIL" > "$OV"; edit_run --arg h "$(approval_hash "$EVIL" "$RJ")" '.approved.sha = $h'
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
ctrl() { tr -d '\011\012\040-\176\200-\377' <<<"$out" | wc -c | tr -d ' '; }  # control bytes in $out, tab and newline aside
clean() { local n; n=$(ctrl); if [[ "$n" == 0 ]]; then ok; else out=$(cat -v <<<"$out"); bad "$1: $n control characters reach the terminal"; fi; }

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

# ==== 1. Values the lead writes, where the supervisor does arithmetic =================================================
finding_1() {
  local L="1 ($M)"

  # A round of the supervisor reads each grace. The second value is for a check that looks at one line at a time; the last
  # is no expression at all, and `set -u` ends a supervisor that evaluates it.
  back approved
  plan 1 'printf "%s\n" "UID[\$(pwn stop.grace)]" > "$HWD/stop.grace"; printf "stopped\n" > "$HWD/stop"; ticks 2
    printf "%s\n" "UID[\$(pwn stop.grace-two-lines)]" 300 > "$HWD/stop.grace"; ticks 2
    printf "no_such_name\n" > "$HWD/stop.grace"; ticks 2 && : > "$STUB_DIR/seen-all"'
  hw start "$ID"; ended_well "$L, stop.grace"
  quiet "$L" stop.grace stop.grace-two-lines
  if [[ -f "$STUB_DIR/seen-all" ]]; then ok; else out=$(tail -n 3 "$HWD"/supervise-*.log 2>&1); bad "$L, stop.grace: the supervisor outlives each value, and kills nobody for it"; fi

  # There before the launch: start reads .heartbeat_seconds in the user's shell too.
  back approved
  edit_run '.heartbeat_seconds = "UID[$(pwn heartbeat_seconds)]" | .restarts = "UID[$(pwn restarts)]"'
  plan 1 'ticks 2; printf "stopped\n" > "$HWD/stop"'
  hw start "$ID"; ended_well "$L, heartbeat and restarts before start"; quiet "$L, before start" heartbeat_seconds restarts

  # Planted overnight, for the same night's next session, and for the resume after it.
  back approved
  plan 1 'plant ".heartbeat_seconds = \"UID[\$(pwn heartbeat_seconds)]\" | .restarts = \"UID[\$(pwn restarts)]\""'
  hw start "$ID"; ended_well "$L, heartbeat and restarts overnight"; quiet "$L, overnight" heartbeat_seconds restarts
  eq "$L, heartbeat and restarts overnight: the night goes on to a second session" "$(calls)" 2
  back started
  edit_run '.heartbeat_seconds = "UID[$(pwn heartbeat_seconds)]"'; plan 1 'ticks 2; printf "stopped\n" > "$HWD/stop"'
  hw resume "$ID"; ended_well "$L, heartbeat at resume"; quiet "$L, resume" heartbeat_seconds

  # The morning report's, at the end of the run and when the user prints it again.
  back approved
  plan 1 'plant ".gate_lines_at_start = \"UID[\$(pwn gate_lines_at_start)]\" | .budget_seconds = \"UID[\$(pwn budget_seconds)]\""
    printf "stopped\n" > "$HWD/stop"'
  hw start "$ID"; ended_well "$L, the report's values"; quiet "$L, the report" gate_lines_at_start budget_seconds
  rm -f "$STUB_DIR"/ran-*
  hw report "$ID"; code "$L: hawthorne report prints it again" 0; quiet "$L, hawthorne report" gate_lines_at_start budget_seconds

  # The neighbour: plain numbers. A heartbeat goes out, a lead that won't stop is stopped after its grace, the report skips
  # a denial from before the start and shows the night's own.
  back approved
  edit_run '.heartbeat_seconds = 1'
  printf '%s\tdeny\tbash\t%s\tnot on the list\n' earlier early-denied > "$HWD/gate.log"
  plan 1 'printf "%s\tdeny\tbash\t%s\tnot on the list\n" later late-denied >> "$HWD/gate.log"
    for (( i = 0; i < 100; i++ )); do grep -q "running" "$STUB_DIR/notified" 2>/dev/null && break; sleep 0.1; done
    printf "1\n" > "$HWD/stop.grace"; printf "stopped\n" > "$HWD/stop"
    for (( i = 0; i < 300; i++ )); do sleep 0.1; done; : > "$STUB_DIR/outlived"'
  hw start "$ID"; ended_well "$L, plain numbers"
  has_text "$L, plain numbers: the budget" " of 2h 00m"
  has_text "$L, plain numbers: no restart" "Lead sessions restarted:** 0"
  has_text "$L, plain numbers: the night's denial" late-denied
  no_text "$L, plain numbers: not the one before it" early-denied
  out=$(rjq -r '.log[].text'); has_text "$L, a 1 s heartbeat is sent" "heartbeat sent (running)"
  has_text "$L, a 1 s grace stops the lead" "did not stop within the grace period"
  if [[ -f "$STUB_DIR/outlived" ]]; then bad "$L, a 1 s grace: the lead is gone"; else ok; fi
}

# ==== 2. No copy for this run, while another run of this repo has one =================================================
finding_2() {
  local L="2 ($M)" new=20990101T000000Z new_rj esc c
  esc=$(printf '\033')

  back started; mv "$DIR" "$(dirname "$DIR")/another-run"; save no-copy
  hw resume "$ID"; refused "$L, another run's copy"
  has_text "$L, another run's copy: it names the flag" "--new-overlay"
  if [[ -e "$COPY" ]]; then out=$(find "$APPROVED"); bad "$L, another run's copy: no copy is written"; else ok; fi
  back no-copy; c=$(rjq .budget_seconds)
  hw resume "$ID" --budget 1h; refused "$L, another run's copy, --budget"
  eq "$L, another run's copy, --budget: no time is added" "$(rjq .budget_seconds)" "$c"
  if [[ -e "$COPY" ]]; then out=$(find "$APPROVED"); bad "$L, another run's copy, --budget: no copy is written"; else ok; fi
  back no-copy
  hw resume "$ID" --new-overlay; went_ahead "$L, another run's copy, --new-overlay" "$GOOD"
  same "$L: the other run's copy is left alone" "$(dirname "$DIR")/another-run/settings.json" "$GOOD"

  # A second run file overnight, with the approval hash of a wider overlay, and `current` pointing at it.
  back started; cat "$EVIL" > "$OV"; new_rj="$HWD/run-$new.json"
  jq --arg h "$(approval_hash "$EVIL" "$RJ")" --arg i "$new" '.id = $i | .approved.sha = $h' "$RJ" > "$new_rj"
  printf '%s\n' "$new" > "$HWD/current"
  hw resume; refused "$L, a run forged through current" "$new_rj"
  has_text "$L, a run forged through current: it names the flag" "--new-overlay"
  out=$(find "$APPROVED" -name "*$new*"); eq "$L, a run forged through current: no copy is written" "$out" ""
  # The same, with a terminal escape in its id (finding 5).
  back started; cat "$EVIL" > "$OV"; new+="${esc}[2K"; new_rj="$HWD/run-$new.json"
  jq --arg h "$(approval_hash "$EVIL" "$RJ")" --arg i "$new" '.id = $i | .approved.sha = $h' "$RJ" > "$new_rj"
  printf '%s\n' "$new" > "$HWD/current"
  hw resume; refused "$L, a forged run id with an escape in it" "$new_rj"; clean "$L, a forged run id with an escape in it"

  # The neighbours: R9 as before.
  back started; rm -rf "$DIR"
  hw resume "$ID"; went_ahead "$L, no copy anywhere" "$GOOD"
  eq "$L, no copy anywhere: the record says who wrote it" "$(jq -r .by "$REC" 2>&1)" resume
  back started; mkdir "$APPROVED/0123456789abcdef"; mv "$DIR" "$APPROVED/0123456789abcdef/another-run"
  hw resume "$ID"; went_ahead "$L, only another repo's copy" "$GOOD"
}

# ==== 3. The overlay swapped while resume --budget works ==============================================================
finding_3() {
  local L when b
  for when in before after; do
    L="3 ($M), swapped just $when the budget lands"
    back started; b=$(( $(rjq .budget_seconds) + 3600 ))
    run env SWAP_ON_BUDGET="$b" SWAP_WHEN="$when" "$HW" resume "$ID" --budget 1h
    if [[ -f "$STUB_DIR/swapped" ]] && cmp -s "$OV" "$EVIL"; then ok; else bad "fixture: $L: the swap happened"; fi
    refused "$L"
    same "$L: the copy is the approved one" "$COPY" "$GOOD"
  done

  L="3 ($M), a good --budget"
  back started; cp "$REC" "$WORK/rec.before"
  hw resume "$ID" --budget 1h; went_ahead "$L" "$GOOD"
  eq "$L: the budget grew" "$(rjq .budget_seconds)" "$b"
  if cmp -s "$REC" "$WORK/rec.before"; then out=$(cat "$REC"); bad "$L: the record is rewritten"; else ok; fi
  eq "$L: by" "$(jq -r .by "$REC" 2>&1)" "resume --budget"
  eq "$L: the record holds the run file's new hash" "$(jq -r .approval "$REC" 2>&1)" "$(rjq -r .approved.sha)"
  eq "$L: which is the hash over the copy" "$(approval_hash "$COPY" "$RJ")" "$(rjq -r .approved.sha)"
  eq "$L: and the copy's own sha256, as before" "$(jq -r .copy_sha "$REC" 2>&1)" "$(jq -r .copy_sha "$WORK/rec.before")"
  eq "$L: nothing else is there" "$(find "$DIR" -mindepth 1 | sed 's|.*/||' | LC_ALL=C sort | paste -sd' ')" "record.json settings.json"
}

# ==== 4. The workspace root through a symlink =========================================================================
finding_4() {
  local L="4 ($M)"
  ln -s "$ROOT" "$WORK/ws-link"
  back started; cp "$REC" "$WORK/rec.before"
  cd "$WORK/ws-link" || exit 2
  hw resume "$ID"; went_ahead "$L, resumed through a symlink" "$GOOD"
  eq "$L: one copy for the run" "$(find "$APPROVED" -mindepth 2 -maxdepth 2 -name "$ID" | wc -l | tr -d ' ')" 1
  same "$L: the one start wrote" "$REC" "$WORK/rec.before"

  back started; widen
  hw resume "$ID"; refused "$L, a changed overlay, through the symlink"
  has_text "$L, a changed overlay, through the symlink: it names the flag" "--new-overlay"
  eq "$L, a changed overlay: still one copy" "$(find "$APPROVED" -mindepth 2 -maxdepth 2 -name "$ID" | wc -l | tr -d ' ')" 1
  same "$L, a changed overlay: the approved one" "$COPY" "$GOOD"
  cd "$ROOT" || exit 2; rm -f "$STUB_DIR"/*
  hw resume "$ID"; refused "$L, a changed overlay, from the real path"
}

# ==== 5. Control characters in what resume prints =====================================================================
finding_5() {
  local L="5 ($M)" ctl at=2026-12-18T01:02:03Z
  ctl=$(printf '\033[2K\033[1A\007\010\015\013\177\001')
  back started
  hw overlay "$ID" --add 'git show *' --add "git log x${ctl}y"; code "fixture: $L: the overlay's check lets the rule through" 0
  hw approve "$ID"; code "fixture: $L: approve" 0
  eq "fixture: $L: the overlay holds the characters" "$(jq --arg c "$ctl" '[.permissions.allow[] | select(contains($c))] | length' "$OV")" 1
  edit_run --arg a "$at$ctl" '.approved.at = $a'

  hw resume "$ID"; refused "$L, a changed overlay"
  has_text "$L, the refusal: still says when" "$at"; clean "$L, the refusal"
  cp "$OV" "$WORK/$M-ctl.json"
  hw resume "$ID" --new-overlay; went_ahead "$L, --new-overlay" "$WORK/$M-ctl.json"
  clean "$L, --new-overlay"
  has "$L, --new-overlay: a plain rule shows" '^\+ Bash\(git show \*\)$'
  has "$L, --new-overlay: the rule's printable text shows" '^\+ Bash\(git log x.*y\)'
  has "$L, --new-overlay: and the approval line" "^approved $at.*, in your shell"

  # Taking the rule out again prints it on the - side.
  rm -f "$STUB_DIR"/*; hw overlay "$ID"; hw approve "$ID"; code "fixture: $L: approve without the rule" 0
  cp "$OV" "$WORK/$M-plain.json"
  hw resume "$ID" --new-overlay; went_ahead "$L, the rule removed" "$WORK/$M-plain.json"
  clean "$L, the rule removed"; has "$L, the rule removed: its printable text shows" '^- Bash\(git log x.*y\)'
}

# ==== 6. The command a refusal names ==================================================================================
refusals_name() {  # refusals_name <label> <saved state> <the command> <what must not be named> [<VAR=value>]: every refusal of resume that names --new-overlay
  local L=$1 at=$2 want=$3 not=$4; shift 4
  back "$at"; widen
  run env "$@" "$HW" resume "$ID"; refused "$L, a changed overlay"
  has_text "$L, a changed overlay: names its command" "$want"; no_text "$L, a changed overlay: and no other" "$not"
  back "$at"; mv "$DIR" "$(dirname "$DIR")/another-run"
  run env "$@" "$HW" resume "$ID"; refused "$L, another run's copy"
  has_text "$L, another run's copy: names its command" "$want"; no_text "$L, another run's copy: and no other" "$not"
  back "$at"; printf '{' > "$REC"
  run env "$@" "$HW" resume "$ID"; refused "$L, a damaged record"
  has_text "$L, a damaged record: names its command" "$want"; no_text "$L, a damaged record: and no other" "$not"
  run env "$@" "$HW" resume "$ID" --budget 1h; refused "$L, a damaged record, --budget"
  has_text "$L, a damaged record, --budget: names its command" "$want"; no_text "$L, a damaged record, --budget: and no other" "$not"
}
finding_6() {
  local L="6 ($M)"
  refusals_name "$L, a plain run" started "hawthorne resume $ID --new-overlay" "moab resume"

  back approved; edit_run '.campaign = {name: "demo", stage: "S1"}'
  hw approve "$ID"; code "fixture: $L: approve the stage" 0
  run env MOAB_STAGE_RUN="$ID" "$HW" start "$ID"; went_ahead "fixture: $L: the stage starts" "$GOOD"; save stage
  refusals_name "$L, a stage" stage "moab resume demo --new-overlay" "hawthorne resume" MOAB_STAGE_RUN="$ID"
  # The neighbour: the flag it names gets the stage going.
  back stage; widen
  run env MOAB_STAGE_RUN="$ID" "$HW" resume "$ID" --new-overlay; went_ahead "$L, a stage, --new-overlay" "$EVIL"
  # The name is the run file's, so it can hold an escape too (finding 5).
  back stage; edit_run --arg e "$(printf '\033')" '.campaign.name += $e + "[2K"'; widen
  run env MOAB_STAGE_RUN="$ID" "$HW" resume "$ID"; refused "$L, a stage with an escape in its name"
  clean "$L, a stage with an escape in its name"
}

# ==== 7. The overlay swapped while start makes the copy ===============================================================
finding_7() {
  local L="7 ($M), swapped while the copy is made"
  back approved
  run env SWAP_AT_COPY=1 "$HW" start "$ID"
  if [[ -f "$STUB_DIR/swapped" ]] && cmp -s "$OV" "$EVIL"; then ok; else bad "fixture: $L: the swap happened"; fi
  refused "$L"
  has_text "$L: it names the copy" "$COPY"; has_text "$L: and the live overlay" "$OV"
  # The neighbour: put back, the same start goes ahead, over what the refused one left.
  cat "$GOOD" > "$OV"; rm -f "$STUB_DIR"/*
  hw start "$ID"; went_ahead "$L, then put back" "$GOOD"
}

suite() {  # suite <mock> <make function>
  M=$1
  APPROVED="$HOME/.local/state/$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER")/hawthorne/approved"
  "$2"; prep
  finding_1; finding_2; finding_3
  [[ "$M" != workspace ]] || finding_4
  finding_5; finding_6; finding_7
}
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
suite web make_web
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
suite workspace make_workspace

cd "$CORE" || exit 2
finish
