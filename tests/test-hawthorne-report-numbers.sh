#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, drivers' code, hostile values and jq
# core-0-9-0-report T1 (B-180): the morning report's run-file numbers.
# - R1, R2: a finished run whose run file is edited afterwards, then `hawthorne report` run by hand. Each of
#   gate_lines_at_start, budget_seconds and used_seconds set to a command substitution in an array subscript, the same
#   with +1, a bare $(…), a backquoted command, 1e300, -5, 11 digits, the string "9999999999", 3.7, null, an array and
#   an object, and the same subscript on UID, which is always set: no command runs, report exits 0, and its Timeline
#   holds "- **Time used:** <d> of <d>", <d> being "<n>h <mm>m" or "?". A value that isn't a number of 1 to 10 digits
#   reads as 0 (or "?"), and the fields left alone print as before.
# - R2 [PROPERTY]: $CASES generated values a mock for the three fields at once, from a fixed seed, through a driver that
#   sources the core's libs as bin/hawthorne does and calls hw_section_needs and hw_section_timeline. Same checks; a
#   whole number of 1 to 10 digits prints as its exact duration. Fails if fewer than 100 cases ran in all.
# - R3: hw_duration prints "?" for anything but whole seconds (1 to 10 digits), runs nothing, and reads leading zeros
#   as base 10.
# Green before the change, pinned: plain numbers print as 0.8.3 did (" of 2h 00m"), epoch-sized ones too, and the gate
# log's denials from before the run's start stay out of the report while the night's are in it.
# Both mock kits. A stub lead first on PATH. Synthetic data only; no git history needed. SHOW=1 prints each command's
# output, KEEP=1 keeps $WORK, SEED=<n> replays a property run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() {
  local f
  for f in "$WORK"/*/.agent/hawthorne/pid "$WORK/stub/lead-pid"; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  [[ -z "${CAN:-}" ]] || rm -rf "$CAN"
  return 0
}
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME HW_NOTIFY_SECS IDENTIFIER_PATTERNS
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.3 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
umask 022
# Every hostile value touches a file in here; nothing may ever appear. Outside $WORK, whose mktemp name has a dot: the
# report cuts a value at its last dot (${1%.*}) before any arithmetic, so a canary path with a dot never runs there.
CAN=$(mktemp -d "${TMPDIR:-/tmp}/report-numbers-XXXXXX") || exit 2
[[ "$CAN" =~ ^[A-Za-z0-9/_-]+$ ]] || { rmdir "$CAN"; CAN=$(mktemp -d /tmp/report-numbers-XXXXXX) || exit 2; }
[[ "$CAN" =~ ^[A-Za-z0-9/_-]+$ ]] || { echo "no canary directory without a dot or a space: $CAN" >&2; exit 2; }
mkdir -p "$STUB_DIR" "$HOME/.claude" "$CAN"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NOW=$(date +%s)
SEED=${SEED:-20261220} CASES=${CASES:-60}  # a mock, so 120 in all
D='([0-9]+h [0-9]{2}m|\?)'  # a duration in the report: hours and minutes, or "?"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"

# ---- Stubs -----------------------------------------------------------------------------------------------------------
# The lead: one session, which adds the night's own denial to the gate log and ends the run.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
echo $$ > "$STUB_DIR/lead-pid"
printf '%s\tdeny\tbash\t%s\tnot on the list\n' later late-denied-cmd >> "$HWD/gate.log"
printf 'stopped\n' > "$HWD/stop"
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- R3's driver: hw_duration <value>, with the libs bin/hawthorne sources before it ------------------------------------
cat > "$WORK/dur" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
CORE_HOME=$1
. "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/hawthorne/policy.sh" \
  && . "$CORE_HOME/lib/hawthorne/run.sh" || { echo "can't source the core's libs"; exit 9; }
hw_duration "$2"
EOF

# ---- R2's property driver ----------------------------------------------------------------------------------------------
# prop <core> <run> <cases> <seed> <canary dir> <scratch dir>: in the kit root, with the libs bin/hawthorne sources, in
# its order. Each case writes three generated values into a copy of the finished run's file and calls hw_section_needs
# and hw_section_timeline. One line a case: "<n> ok", or "<n> FAIL <why> <the values>". The last line is "done <n>".
# A value's kind says what its duration must be: exact (a JSON whole number of 1 to 10 digits), zero ("0h 00m" or "?":
# nothing that is a number of 1 to 10 digits), loose (any duration: fractions, exponents, strings of digits).
cat > "$WORK/prop" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
CORE_HOME=$1 id=$2 cases=$3 RS=$4 CAN=$5 P=$6
. "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/hawthorne/policy.sh" \
  && . "$CORE_HOME/lib/hawthorne/run.sh" && . "$CORE_HOME/lib/hawthorne/overlay.sh" && . "$CORE_HOME/lib/hawthorne/session.sh" \
  && . "$CORE_HOME/lib/hawthorne/report.sh" || { echo "can't source the core's libs"; exit 9; }
kc_trust_prime_here "$PWD" || exit 9
hw_env; hw_run "$id"
mkdir -p "$P"; cp "$RUN_JSON" "$P/run" || exit 9
D='([0-9]+h [0-9]{2}m|\?)'
HOSTILE=('a[$(touch @C@)]' 'x[$(touch @C@)]+1' '$(touch @C@)' '`touch @C@`' 'UID[$(touch @C@)]' 'UID[$(touch @C@)]+1'
  'EUID[`touch @C@`]' '1+PPID[$(touch @C@)]' '${a[$(touch @C@)]}'
  '1+a[$(touch @C@)]' '$((a[$(touch @C@)]))' 'a[`touch @C@`]' '0x10' '10#7' '1+1' '1 2' '12abc' ' 7' '-0' '+5' '')
rnd() { RS=$(( (RS * 1103515245 + 12345) % 2147483648 )); RN=$(( (RS / 65536) % $1 )); }
digits() {  # digits <n>: n digits, the first not 0
  local s k; rnd 9; s=$((RN + 1))
  for (( k = 1; k < $1; k++ )); do rnd 10; s+=$RN; done
  printf '%s' "$s"
}
dur() { printf '%dh %02dm' "$((10#$1 / 3600))" "$(((10#$1 % 3600) / 60))"; }
hostile() { rnd "${#HOSTILE[@]}"; local t=${HOSTILE[RN]}; jq -cn --arg s "${t//@C@/$1}" '$s'; }
gen() {  # gen <canary>: sets GV (a JSON text) and GK (exact:<duration>, zero or loose)
  local n
  rnd 12
  case $RN in
    0|1) rnd 10; n=$(digits $((RN + 1))); rnd 8; (( RN == 0 )) && n=0; GV=$n GK="exact:$(dur "$n")" ;;
    2) rnd 3; GV=$(digits $((RN + 11))) GK=zero ;;
    3) rnd 10; GV="-$(digits $((RN + 1)))" GK=zero ;;
    4) rnd 6; n=$(digits $((RN + 1))); rnd 3; GV="$n.$(digits $((RN + 1)))" GK=loose ;;
    5) rnd 9; n=$((RN + 1)); rnd 309; GV="${n}e$RN"; rnd 2; (( RN == 0 )) || GV="${n}.5e-3"; GK=loose ;;
    6) rnd 12; n=$(digits $((RN + 1))); rnd 3; (( RN == 0 )) && n="00$n"; GV=$(jq -cn --arg s "$n" '$s') GK=loose ;;
    7|8) GV=$(hostile "$1") GK=zero ;;
    9) rnd 3; GV=$(case $RN in 0) echo null ;; 1) echo true ;; *) echo false ;; esac) GK=zero ;;
    10) rnd 2; if (( RN == 0 )); then GV="[$(digits 4)]"; else GV="[$(hostile "$1")]"; fi; GK=zero ;;
    *) rnd 2; if (( RN == 0 )); then GV="{\"v\": $(digits 4)}"; else GV="{\"v\": $(hostile "$1")}"; fi; GK=zero ;;
  esac
}
want() {  # want <kind> <duration printed>: the duration fits the kind
  case $1 in
    exact:*) [[ "$2" == "${1#exact:}" ]] ;;
    zero) [[ "$2" == "0h 00m" || "$2" == "?" ]] ;;
    *) [[ "$2" =~ ^$D$ ]] ;;
  esac
}
for (( c = 1; c <= cases; c++ )); do
  gen "$CAN/p$c-gate"; G=$GV GK1=$GK
  gen "$CAN/p$c-budget"; B=$GV BK=$GK
  gen "$CAN/p$c-used"; U=$GV UK=$GK
  vals="gate_lines_at_start=$G budget_seconds=$B used_seconds=$U"
  if ! jq --argjson g "$G" --argjson b "$B" --argjson u "$U" '.gate_lines_at_start = $g | .budget_seconds = $b | .used_seconds = $u' \
    "$P/run" > "$RUN_JSON" 2>/dev/null; then
    printf '%s FAIL the generator wrote no JSON (%s) [%s]\n' "$c" "$GK1" "$vals"; continue
  fi
  o=$( { hw_section_needs; hw_section_timeline; } 2>/dev/null )
  why=""
  ran=$(find "$CAN" -mindepth 1 -print 2>/dev/null)
  if [[ -n "$ran" ]]; then why+="a value ran a command (${ran//$'\n'/ }); "; find "$CAN" -mindepth 1 -delete; fi
  grep -qx '## Needs you' <<<"$o" || why+="no Needs you section; "
  grep -qx '## Timeline' <<<"$o" || why+="no Timeline section; "
  t=$(grep -E '^- \*\*Time used:\*\* ' <<<"$o" | head -n 1)
  if [[ "$t" =~ ^-\ \*\*Time\ used:\*\*\ $D\ of\ $D$ ]]; then
    u=${BASH_REMATCH[1]} b=${BASH_REMATCH[2]}
    want "$UK" "$u" || why+="used_seconds ($UK) printed as '$u'; "
    want "$BK" "$b" || why+="budget_seconds ($BK) printed as '$b'; "
  else
    why+="Time used line is '$t'; "
  fi
  grep -qE '^- \*\*Tasks per hour:\*\* [^ ]' <<<"$o" || why+="Tasks per hour is empty; "
  if [[ -z "$why" ]]; then printf '%s ok\n' "$c"; else printf '%s FAIL %s[%s]\n' "$c" "$why" "$vals"; fi
done
echo "done $((c - 1))"
EOF

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
has_text() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted: $2)"; fi; }
no_text() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }
rjq() { jq "$@" "$RJ"; }
edit_run() { jq "$@" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }  # edit_run <jq args>
canary_quiet() {  # canary_quiet <label>: no hostile value ran a command; clears the directory for the next case
  local ran; ran=$(find "$CAN" -mindepth 1 -print 2>/dev/null)
  if [[ -z "$ran" ]]; then ok; else local was=$out; out="created: $ran"; bad "$1: the value runs no command"; out=$was; find "$CAN" -mindepth 1 -delete; fi
}
timeline() {  # timeline <label>: the report in $out has a Timeline with a well-formed Time used line; sets TU and TB
  TU="" TB=""
  has "$1: a Timeline section" '^## Timeline$'
  local t; t=$(grep -E '^- \*\*Time used:\*\* ' <<<"$out" | head -n 1)
  if [[ "$t" =~ ^-\ \*\*Time\ used:\*\*\ $D\ of\ $D$ ]]; then ok; TU=${BASH_REMATCH[1]} TB=${BASH_REMATCH[2]}
  else bad "$1: '- **Time used:** <d> of <d>' (got: '$t')"; fi
  has "$1: Tasks per hour says something" '^- \*\*Tasks per hour:\*\* [^ ]'
  local sec l; sec=$(awk '/^## Timeline$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$out")
  if l=$(steps_lint --generated - <<<"$sec"); then ok; else local was=$out; out="$l"$'\n'"$sec"; bad "$1: the Timeline passes steps_lint --generated"; out=$was; fi
}
zero_or_unknown() {  # zero_or_unknown <label> <duration>: a value that isn't 1 to 10 digits reads as 0, or as "?"
  if [[ "$2" == "0h 00m" || "$2" == "?" ]]; then ok; else out="got: $2"; bad "$1: reads as 0 or ?"; fi
}
wait_finished() {  # wait_finished <label>: the run ends (finished_at set); a supervisor that died says so at once
  local i p
  for (( i = 0; i < 600; i++ )); do
    if [[ ! -f "$HWD/pid" ]]; then
      [[ "$(jq -r '.finished_at // ""' "$RJ" 2>/dev/null)" == "" ]] || { ok; return 0; }
    else
      p=$(cat "$HWD/pid" 2>/dev/null); [[ -z "$p" ]] || kill -0 "$p" 2>/dev/null || [[ ! -f "$HWD/pid" ]] || break
    fi
    sleep 0.1
  done
  out=$(tail -n 5 "$HWD"/supervise-*.log 2>/dev/null); bad "$1: the run ends"
  return 1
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
  spec docs/specs numspec ""
  git add .kit docs; git commit -qm "spec numspec"
}
make_workspace() {  # two repos under src/, the run's state at the workspace root
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs numspec " in pkga"
}
finished_run() {  # a 2 h run, approved and started; its lead adds a denial to the gate log and stops it. Sets HWD, ID, RJ
  HWD="$ROOT/.agent/hawthorne"; export HWD
  hw preflight numspec; code "fixture ($M): preflight" 0
  run env HAWTHORNE_NOW="$NOW" "$HW" init numspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"
  code "fixture ($M): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  hw dry-run; code "fixture ($M): dry run" 0
  hw overlay "$ID"; code "fixture ($M): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M): approve" 0
  printf '%s\tdeny\tbash\t%s\tnot on the list\n' earlier early-denied-cmd > "$HWD/gate.log"  # before the run's start
  rm -f "$STUB_DIR"/*
  hw start "$ID"; code "fixture ($M): start" 0
  wait_finished "fixture ($M): start"
  eq "fixture ($M): the run ends as its lead asked" "$(rjq -r '.stop_reason')" stopped
  cp "$RJ" "$WORK/$M-run.json"
}
back() { cat "$WORK/$M-run.json" > "$RJ"; rm -f "$HWD/report-$ID.md"; }  # the finished run's file, as the night left it

# ==== Pinned: plain numbers, and which denials are the night's =========================================================
pinned() {
  local L="pinned ($M)"
  out=$(cat "$HWD/report-$ID.md" 2>&1)
  has_text "$L: the night's report: the budget" " of 2h 00m"
  has_text "$L: the night's report: the night's denial" late-denied-cmd
  no_text "$L: the night's report: not the one before the start" early-denied-cmd

  back; hw report "$ID"; code "$L: hawthorne report by hand" 0
  timeline "$L, by hand"
  eq "$L, by hand: the budget prints as before" "$TB" "2h 00m"
  has_text "$L, by hand: the night's denial" late-denied-cmd
  no_text "$L, by hand: not the one before the start" early-denied-cmd

  back; edit_run '.used_seconds = 5400'; hw report "$ID"; code "$L, used 5400" 0
  has "$L, used 5400" '^- \*\*Time used:\*\* 1h 30m of 2h 00m$'
  back; edit_run '.used_seconds = 5400.75'; hw report "$ID"; code "$L, used 5400.75 (a session's fraction)" 0
  has "$L, used 5400.75" '^- \*\*Time used:\*\* 1h 30m of 2h 00m$'
  # Epoch-sized: 10 digits are still a number.
  back; edit_run '.used_seconds = 3600 | .budget_seconds = 9999999999'; hw report "$ID"; code "$L, a 10-digit budget" 0
  has "$L, a 10-digit budget" '^- \*\*Time used:\*\* 1h 00m of 2777777h 46m$'
  # The neighbour of a hostile gate_lines_at_start: 0 shows every denial in the log.
  back; edit_run '.gate_lines_at_start = 0'; hw report "$ID"; code "$L, gate lines 0" 0
  has_text "$L, gate lines 0: the night's denial" late-denied-cmd
  has_text "$L, gate lines 0: and the one before it" early-denied-cmd
}

# ==== R1, R2: hostile values in a finished run's file, report run by hand ==============================================
values() {  # values <canary>: the plan's twelve values, then two on a variable that is set, as JSON texts, one a line
  # Under set -u, an unset a or x stops bash before it expands the subscript; UID is always set, so its subscript runs.
  jq -cn --arg c "$1" '
    "a[$(touch \($c))]", "x[$(touch \($c))]+1", "$(touch \($c))", "`touch \($c)`", 1e300, -5, 12345678901,
    "9999999999", 3.7, null, ["a[$(touch \($c))]", 7200], {"v": "a[$(touch \($c))]"},
    "UID[$(touch \($c))]", "UID[$(touch \($c))]+1"'
}
hostile_cases() {
  local f v vs L
  for f in gate_lines_at_start budget_seconds used_seconds; do
    vs=$(values "$CAN/$M-$f") || { out=$vs; bad "fixture ($M): the values"; continue; }
    while IFS= read -r v; do
      [[ -n "$v" ]] || continue
      L="$M, $f = $v"
      back; edit_run --argjson v "$v" --arg f "$f" '.used_seconds = 5400 | .[$f] = $v'
      hw report "$ID"; code "$L: report exits 0" 0
      canary_quiet "$L"
      timeline "$L"
      has "$L: a whole report" '^## Next run$'
      case $f in
        gate_lines_at_start)
          has "$L: Needs you is there" '^## Needs you$'
          eq "$L: the times print as before" "$TU of $TB" "1h 30m of 2h 00m" ;;
        budget_seconds)
          eq "$L: the time used prints as before" "$TU" "1h 30m"
          [[ "$v" == '"9999999999"' ]] || zero_or_unknown "$L: the budget" "$TB" ;;
        used_seconds)
          eq "$L: the budget prints as before" "$TB" "2h 00m"
          [[ "$v" == '"9999999999"' ]] || zero_or_unknown "$L: the time used" "$TU" ;;
      esac
    done <<<"$vs"
  done
}

# ==== R2 [PROPERTY]: generated values through the libs =================================================================
TOTAL=0
property() {
  local res n fails
  back
  res=$(cd "$ROOT" && bash "$WORK/prop" "$CORE" "$ID" "$CASES" "$SEED" "$CAN" "$WORK/$M-prop" 2>&1)
  n=$(sed -n 's/^done \([0-9]*\)$/\1/p' <<<"$res" | tail -n 1); n=${n:-0}
  printf '# property (%s): seed %s, %s cases\n' "$M" "$SEED" "$n"
  TOTAL=$((TOTAL + n))
  fails=$(grep -E '^[0-9]+ FAIL ' <<<"$res")
  if [[ -n "$fails" ]]; then
    out="seed $SEED; replay with SEED=$SEED"$'\n'"$fails"
    bad "property ($M): $(wc -l <<<"$fails" | tr -d ' ') of $n cases fail"
  elif [[ "$n" -ge 1 ]]; then ok
  else out=$res; bad "property ($M): the driver ran"; fi
}

# ==== R3: hw_duration ==================================================================================================
duration() {
  local v got
  for v in 3600.5 -1 abc 1e3 "\$(touch $CAN/dur)" "a[\$(touch $CAN/dur)]" "UID[\$(touch $CAN/dur)]" "" 12345678901; do
    got=$(bash "$WORK/dur" "$CORE" "$v" 2>/dev/null)
    eq "R3: hw_duration '$v' prints ?" "$got" "?"
    canary_quiet "R3: hw_duration '$v'"
  done
  for v in 0:"0h 00m" 59:"0h 00m" 3600:"1h 00m" 9999999999:"2777777h 46m" 0090:"0h 01m" 0600:"0h 10m" 0000003660:"1h 01m"; do
    got=$(bash "$WORK/dur" "$CORE" "${v%%:*}" 2>/dev/null)
    eq "R3: hw_duration ${v%%:*}" "$got" "${v#*:}"
  done
}

suite() {  # suite <mock> <make function>
  M=$1
  "$2"; finished_run
  pinned
  hostile_cases
  property
}
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
duration
suite web make_web
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
suite workspace make_workspace

printf '# property: %s cases in all (seed %s)\n' "$TOTAL" "$SEED"
if (( TOTAL >= 100 )); then ok; else out="$TOTAL cases"; bad "property: at least 100 cases ran"; fi
cd "$CORE" || exit 2
finish
