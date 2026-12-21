#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, a driver's code and jq
# core-0-9-0-report T6 (R26 to R31, D-1 A): the lead's structured output.
# - R26: when the CLI's --help lists --json-schema, every lead session's argv holds --json-schema once, followed by one
#   argument, the core's schema (lib/hawthorne/lead-result.schema.json, as jq -c prints it); the rest of argv is 0.8.3's,
#   --disallowedTools=AskUserQuestion one word, the prompt last and once. The run file says json_schema "on". --help is
#   read once per supervisor process, with that one argument and stdin /dev/null, and never before the copy and
#   spend-cap checks.
# - R27: with a --help that doesn't list it, argv is 0.8.3's byte for byte, the run file says json_schema "off", and the
#   report prints nothing new.
# - R28: each session's last result event: .structured_output (or .result, when it parses as a JSON object) of the
#   right shape records {n, ended, outcome, summary (cleaned), tasks}; anything else records {n, ended, outcome: "none"}.
# - R29 [PROPERTY]: generated results (fixed seed) recorded on copies of a few fixed run files leave every input of the
#   supervisor's decision as it is with no result: the run file but .sessions and .json_schema, the stop file, next's
#   action, the checkpoint test and hw_progress. And end-to-end twins (results, none, CLI without the flag) end alike.
# - R30: stop-said while a task was ready, or tasks naming a task not done or parked, says "differs from the run file"
#   on that session's Timeline line; decided when the session is recorded.
# - R31: "- **Lead sessions:**" only when some session's outcome isn't none; otherwise the Timeline is as before.
# Green before the change, pinned: argv off is 0.8.3's, session counts, hw_sane_numbers leaves the file unchanged, a
# go case starts one session and a stop case none.
# Both mock kits, side by side. A stub lead first on PATH, whose --help lists --json-schema only with STUB_SCHEMA=on.
# A driver sources the core's libs and calls hw_segment, as test-hawthorne-approved-copy-sessions.sh does. Synthetic
# data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() {
  local f
  for f in $(jobs -p); do kill "$f" 2>/dev/null; done
  for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME STUB_SCHEMA STUB_LINGER
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify"
umask 022
mkdir -p "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status" SCHEMA_FILE="$CORE/lib/hawthorne/lead-result.schema.json"
NOW=$(date +%s)
SEED=20261221 PCASES=60  # a mock, so 120 in all
SLUG=lrspec
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"

# ---- The stub lead ---------------------------------------------------------------------------------------------------
# --help is never a call: it's logged apart (argument count, stdin), and lists --json-schema only with STUB_SCHEMA=on.
# Session n records its argv, runs $STUB_DIR/plan-<n> (none: it ends the run), and ends with $STUB_DIR/event-<n>, or a
# result event with no structured output. A plan sees RJ, change <jq args> and finish <task ids>.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then
  printf '%s %s\n' "$#" "$(readlink /proc/$$/fd/0 2>/dev/null || echo unknown)" >> "$STUB_DIR/help.log"
  if [[ "${STUB_SCHEMA:-off}" == on ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools --json-schema <schema>"
  else echo "--settings --permission-prompts --permission-mode --disallowedTools"; fi
  exit 0
fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 )); me="$STUB_DIR/call-$n"
printf '%s\n' "$@" > "$me.argv"
printf '%s\n' "$#" > "$me.argc"
change() { jq "$@" "$RJ" > "$me.tmp" && cat "$me.tmp" > "$RJ"; }
finish() { local t; for t in "$@"; do change --arg t "$t" '.tasks |= map(if .id == $t then .status = "done" else . end)'; done; }
if [[ -f "$STUB_DIR/plan-$n" ]]; then . "$STUB_DIR/plan-$n"; else printf 'stopped\n' > .agent/hawthorne/stop; fi
if [[ -f "$STUB_DIR/event-$n" ]]; then cat "$STUB_DIR/event-$n"
else jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'; fi
sleep "${STUB_LINGER:-0.2}"  # so the stream's tee has the event on disk before the session counts as ended
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- The driver ------------------------------------------------------------------------------------------------------
# driver <core> <run id> cases <dir> | prop <cases> <seed> <scratch> <slug> | timeline <run file> | sane <run file>
# In the kit root, with the libs bin/hawthorne sources. The clock is fixed, so two sessions of a case write the same
# bytes. Each session runs on a fresh copy of a start file, with the approved copy written anew, through hw_segment.
cat > "$WORK/driver" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
CORE_HOME=$1 d_id=$2 d_mode=$3; shift 3
. "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/hawthorne/policy.sh" \
  && . "$CORE_HOME/lib/hawthorne/run.sh" && . "$CORE_HOME/lib/hawthorne/overlay.sh" && . "$CORE_HOME/lib/hawthorne/session.sh" \
  && . "$CORE_HOME/lib/hawthorne/report.sh" || { echo "can't source the core's libs"; exit 9; }
kc_trust_prime_here "$PWD" || exit 9
export HAWTHORNE_NOW=1893456000 HAWTHORNE_TICK=0.02 STUB_LINGER=0.1 STUB_SCHEMA=on
hw_env; hw_run "$d_id"
HW_TERM=0 HB_EVERY=0 HB_LAST=0
export RJ=$RUN_JSON
d_tmp="$STUB_DIR/drv"; mkdir -p "$d_tmp"
[[ -f "$d_tmp/base.json" ]] || cp "$RUN_JSON" "$d_tmp/base.json"
[[ -f "$d_tmp/overlay" ]] || cp "$OVERLAY" "$d_tmp/overlay"
d_adir=$(hw_approved_dir) || exit 9
d_seg() {  # d_seg <start file> <event file or ""> <plan code> <pre code>: one session; its summary in $d_tmp/res
  local rc calls same=false ap help
  cat "$d_tmp/overlay" > "$OVERLAY"; cp "$1" "$RUN_JSON"
  rm -f "$HW_DIR/stop" "$HW_DIR/stop.grace" "$STUB_DIR"/call-* "$STUB_DIR"/plan-* "$STUB_DIR"/event-* "$STUB_DIR/help.log"
  : > "$HW_DIR/stream-$RUN.jsonl"; : > "$HW_DIR/stream-$RUN.err"
  hw_write_approved start >/dev/null 2>&1 || { echo "can't write the approved copy" >&2; return 9; }
  [[ -z "$2" ]] || cp "$2" "$STUB_DIR/event-1"
  printf '%s\n' "$3" > "$STUB_DIR/plan-1"
  [[ -z "$4" ]] || eval "$4"
  ap=$(find "$d_adir" -type f -exec sha256sum {} + | sort)
  ( hw_segment "/hawthorne run $RUN" ) > "$d_tmp/seg.out" 2>&1; rc=$?
  calls=$(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' ')
  [[ "$(find "$d_adir" -type f -exec sha256sum {} + | sort)" == "$ap" ]] && same=true
  help=$(cat "$STUB_DIR/help.log" 2>/dev/null)
  jq -c --argjson rc "$rc" --argjson calls "$calls" --arg help "$help" --argjson same "$same" \
    '{rc: $rc, calls: $calls, help: ($help | split("\n") | map(select(. != ""))), approved_same: $same,
      stop_reason: .stop_reason, json_schema: .json_schema, sessions: .sessions}' "$RUN_JSON" > "$d_tmp/res"
}
d_snap() {  # everything the supervisor decides from after a session, but .sessions and .json_schema
  local sf act cp prog
  sf=$(cat "$HW_DIR/stop" 2>/dev/null) || sf="(no stop file)"
  cp "$RUN_JSON" "$HW_DIR/run-probe.json"
  act=$( ( cmd_next probe ) 2>/dev/null | jq -c '{action, reason}' 2>/dev/null) || act="(next failed)"
  cp=$(jq -r "$HW_CHECKPOINT_JQ"'if hw_due then hw_since else "not due" end' "$RUN_JSON" 2>&1)
  prog=$(hw_progress)
  jq -cS --arg sf "$sf" --arg act "$act" --arg cp "$cp" --arg prog "$prog" \
    '{file: del(.sessions, .json_schema), stop_file: $sf, next: $act, checkpoint: $cp, progress: $prog}' "$RUN_JSON"
}
case "$d_mode" in
  cases)
    for f in $(find "$1" -maxdepth 1 -name '*.event' | sort); do
      name=$(basename "$f" .event); start="$d_tmp/base.json"; pre=""; ev=""
      [[ -f "$1/$name.start" ]] && start="$1/$name.start"
      [[ -f "$1/$name.pre" ]] && pre=$(cat "$1/$name.pre")
      [[ -s "$f" ]] && ev=$f
      d_seg "$start" "$ev" ":" "$pre" || exit 9
      cp "$RUN_JSON" "$1/$name.after.json"
      printf '%s\t%s\n' "$name" "$(cat "$d_tmp/res")"
    done
    echo "done" ;;
  timeline)
    cp "$1" "$HW_DIR/run-tl.json"; hw_run tl; hw_section_timeline ;;
  sane)
    cp "$1" "$RUN_JSON"; hw_sane_numbers; cat "$RUN_JSON" ;;
  prop)
    cases=$1 RS=$2 P=$3 slug=$4; mkdir -p "$P"
    rnd() { RS=$(( (RS * 1103515245 + 12345) % 2147483648 )); RN=$(( (RS / 65536) % $1 )); }
    # The fixed run files: as approved; T1 done; all done (spec open); T1 parked and T2 running; T1 done, per_session 1.
    VF=('.' '.tasks[0].status = "done"' '.tasks |= map(.status = "done")'
        '.tasks[0].status = "parked" | .tasks[1].status = "running"' '.tasks[0].status = "done" | .per_session = 1')
    for v in 0 1 2 3 4; do jq "${VF[v]}" "$d_tmp/base.json" > "$P/v$v.json" || exit 9; done
    PLANS=(':' 't=$(jq -r "[.tasks[] | select(.status == \"pending\" or .status == \"running\")][0].id // empty" "$RJ"); [[ -z "$t" ]] || finish "$t"'
           "printf 'stopped\n' > .agent/hawthorne/stop")
    OUTS=(stop-said checkpoint halted context other)
    CHARS=(a b c x y z ' ' . - T 1 é $'\t' $'\n')
    BADIDS=('x/T1;rm' 'Ab/T1' 'ab/t1' 'ab/T' '/T1' '-a/T1' 'a/T1 ' 'a//T1' $'a/T1\n' $'x y\na/T1' 'a/T1/T2' 'a_b/T1' 'a/T01x' 'a/T1$(id)')
    plain='{"type": "result", "subtype": "success", "session_id": "stub", "total_cost_usd": 0.01, "is_error": false, "permission_denials": []}'
    text() { local i s=""; for (( i = 0; i < $1; i++ )); do rnd ${#CHARS[@]}; s+=${CHARS[RN]}; done; T=$s; }
    ids() { local i pfx; IDS=(); for (( i = 0; i < $1; i++ )); do rnd 4; case $RN in 0) pfx=$slug ;; 1) pfx=other-spec ;; 2) pfx=a ;; *) pfx=x9 ;; esac; rnd 30; IDS+=("$pfx/T$RN"); done; }
    valid() {  # valid <max tasks>: a valid object in SO
      local o; rnd 5; o=${OUTS[RN]}
      rnd 4; if (( RN == 0 )); then text 500; else rnd 120; text "$RN"; fi
      rnd 4; if (( RN == 0 && $1 >= 50 )); then ids 50; else rnd $(( $1 < 6 ? $1 + 1 : 7 )); ids "$RN"; fi
      SO=$(jq -cn --arg o "$o" --arg s "$T" '{outcome: $o, summary: $s, tasks: $ARGS.positional}' --args "${IDS[@]}")
    }
    for (( c = 1; c <= cases; c++ )); do
      rnd 5; kind=$RN; rnd 5; v=$RN; rnd 3; p=$RN; want=none; SO=""; T=""; mode=so
      case $kind in
        0) valid 50; want=valid ;;
        1) valid 10; rnd 9
           case $RN in
             0) rnd 5; b=(done STOP-SAID '' 'stop said' none); SO=$(jq -c --arg x "${b[RN]}" '.outcome = $x' <<<"$SO") ;;
             1) rnd 20; text $((501 + RN)); SO=$(jq -c --arg s "$T" '.summary = $s' <<<"$SO") ;;
             2) rnd 5; SO=$(jq -c --argjson k "$((51 + RN))" '.tasks = [range($k) | "a/T\(.)"]' <<<"$SO") ;;
             3) rnd ${#BADIDS[@]}; b=${BADIDS[RN]}; SO=$(jq -c --arg b "$b" '.tasks = (.tasks[:1] + [$b] + .tasks[1:])' <<<"$SO") ;;
             4) rnd 4; b=(extra note outcome2 Outcome); SO=$(jq -c --arg k "${b[RN]}" '. + {($k): 1}' <<<"$SO") ;;
             5) rnd 3; b=(outcome summary tasks); SO=$(jq -c --arg k "${b[RN]}" 'del(.[$k])' <<<"$SO") ;;
             6) rnd 8; b=('.summary = 5' '.summary = null' '.tasks = "a/T1"' '.tasks = null' '.outcome = 1' '.outcome = null' '.tasks = {}' '.summary = ["x"]')
                SO=$(jq -c "${b[RN]}" <<<"$SO") ;;
             7) rnd 4; b=('[1]' '[null]' '[{"a": 1}]' '[["a/T1"]]'); SO=$(jq -c --argjson x "${b[RN]}" '.tasks += $x' <<<"$SO") ;;
             *) rnd 4; b=('"stop-said"' "[$SO]" '3' 'true'); SO=${b[RN]} ;;
           esac ;;
        2) rnd 4; case $RN in 0) mode=plain ;; 1) mode=text; T="All done, stopping." ;; 2) mode=text; T="[1, 2]" ;; *) SO=null ;; esac ;;
        3) rnd 4; v=$(( RN == 2 ? 0 : RN )); p=0; valid 10; SO=$(jq -c '.outcome = "stop-said"' <<<"$SO"); want=valid ;;
        *) p=0; rnd 2; if (( RN )); then IDS=("$slug/T2"); else IDS=(); fi
           SO=$(jq -cn '{outcome: "halted", summary: "nothing done", tasks: $ARGS.positional}' --args "${IDS[@]}"); want=valid ;;
      esac
      if [[ "$mode" == so ]]; then rnd 4; (( RN == 0 )) && mode=result; fi
      case $mode in
        so) jq -c --argjson s "$SO" '. + {structured_output: $s}' <<<"$plain" > "$P/ev" ;;
        result) jq -c --arg s "$SO" '. + {result: $s}' <<<"$plain" > "$P/ev" ;;
        text) jq -c --arg s "$T" '. + {result: $s}' <<<"$plain" > "$P/ev" ;;
        *) printf '%s\n' "$plain" | jq -c . > "$P/ev" ;;
      esac
      desc="kind $kind, run file v$v, plan $p, $mode: ${SO:-$T}"; desc=$(printf '%s' "$desc" | tr '\n\t' '  ' | cut -c1-220)
      if [[ ! -f "$P/base-$v-$p" ]]; then
        d_seg "$P/v$v.json" "" "${PLANS[p]}" "" || exit 9; d_snap > "$P/base-$v-$p"
      fi
      d_seg "$P/v$v.json" "$P/ev" "${PLANS[p]}" "" || exit 9
      why=""
      d_snap > "$P/got"
      cmp -s "$P/got" "$P/base-$v-$p" || why+="the supervisor's inputs differ from the run with no result: $(diff <(jq . "$P/base-$v-$p") <(jq . "$P/got") | grep '^[<>]' | head -n 4 | tr '\n' ' '); "
      jq -e '.rc == 0 and .calls == 1 and .stop_reason == null and .approved_same' "$d_tmp/res" >/dev/null || why+="segment: $(jq -c '{rc, calls, stop_reason, approved_same}' "$d_tmp/res"); "
      last=$(jq -c '(.sessions // []) | if type == "array" and length > 0 then .[-1] else "no session recorded" end' "$d_tmp/res")
      if [[ "$want" == valid ]]; then
        exp=$(jq -c '{outcome, summary: (.summary | gsub("[\t\n]"; " ") | sub("^ +"; "") | sub(" +$"; "")), tasks}' <<<"$SO")
        jq -e --argjson e "$exp" 'type == "object" and has("ended") and .n == 1
          and .outcome == $e.outcome and .summary == $e.summary and .tasks == $e.tasks' <<<"$last" >/dev/null \
          || why+="recorded $(printf '%s' "$last" | cut -c1-200), wanted $(printf '%s' "$exp" | cut -c1-200); "
      else
        jq -e 'type == "object" and has("ended") and (has("summary") or has("tasks") | not) and .n == 1 and .outcome == "none"' <<<"$last" >/dev/null \
          || why+="recorded $(printf '%s' "$last" | cut -c1-200), wanted outcome none; "
      fi
      printf '%s\t%s\t%s\t%s\n' "$c" "$want" "${why:-ok}" "$desc"
    done
    echo "done $((c - 1))" ;;
esac
EOF
chmod +x "$WORK/driver"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
rjq() { jq "$@" "$RJ"; }
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' '; }
plan() { printf '%s\n' "$2" > "$STUB_DIR/plan-$1"; }  # plan <session> <code>
drv() { (cd "$ROOT" && "$WORK/driver" "$CORE" "$ID" "$@"); }
wait_finished() {
  local i
  for (( i = 0; i < 600; i++ )); do
    [[ ! -f "$HWD/pid" && "$(rjq -r '.finished_at // ""' 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished"; kill "$(cat "$HWD/pid")" 2>/dev/null; sleep 2; return 1
}
fresh() { rm -rf "$HWD"; cp -a "$SCR/approved-run" "$HWD"; rm -rf "$APPROVED"; rm -f "$STUB_DIR"/call-* "$STUB_DIR"/plan-* "$STUB_DIR"/event-* "$STUB_DIR/help.log"; }
plain_ev() { jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'; }
so_ev() { jq -c '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: [], structured_output: .}'; }
res_ev() { jq -c '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: [], result: .}'; }
expected_off() {  # expected_off <prompt>: a 0.8.3 session's argv, one argument a line
  printf '%s\n' -p --permission-mode auto --permission-prompts none --settings "$COPY" --output-format stream-json --verbose \
    --disallowedTools=AskUserQuestion "$1"
}
timeline_of() { awk '/^## Timeline$/ {on = 1; print; next} on && /^## / {exit} on' "$1" 2>/dev/null; }  # timeline_of <report>
linted() {  # linted <label> <section text>
  local l
  if l=$(steps_lint --generated - <<<"$2"); then ok; else local was=$out; out="$l"$'\n'"$2"; bad "$1: passes steps_lint --generated"; out=$was; fi
}
SCHEMA_OK='(."$schema" | tostring | test("2020-12")) and .type == "object" and .additionalProperties == false
  and ((.required // []) | sort) == ["outcome", "summary", "tasks"] and (.properties | keys) == ["outcome", "summary", "tasks"]
  and ((.properties.outcome.enum // []) | sort) == (["stop-said", "checkpoint", "halted", "context", "other"] | sort)
  and .properties.summary.type == "string" and .properties.summary.maxLength == 500
  and .properties.tasks.type == "array" and .properties.tasks.maxItems == 50
  and .properties.tasks.items.type == "string" and .properties.tasks.items.pattern == "^[a-z0-9][a-z0-9-]*/T[0-9]+$"'

check_argv() {  # check_argv <label> <session> <prompt> on|off
  local L="$1, session $2" f="$STUB_DIR/call-$2.argv" argv sch rest
  argv=$(cat "$f" 2>/dev/null) || { out="no $f"; bad "$L: the session ran"; return; }
  eq "pinned: $L: one argument a line" "$(wc -l < "$f" | tr -d ' ')" "$(cat "$STUB_DIR/call-$2.argc")"
  eq "pinned: $L: the prompt is the last argument" "$(tail -n 1 <<<"$argv")" "$3"
  eq "pinned: $L: and appears once" "$(grep -cxF -- "$3" <<<"$argv")" 1
  eq "pinned: $L: --disallowedTools=AskUserQuestion, one word" "$(grep -cxF -- --disallowedTools=AskUserQuestion <<<"$argv")" 1
  if [[ "$4" == off ]]; then
    eq "R27 $L: argv is 0.8.3's, byte for byte" "$argv" "$(expected_off "$3")"
    return
  fi
  eq "R26 $L: --json-schema once" "$(grep -cxF -- --json-schema <<<"$argv")" 1
  sch=$(awk 'p {print; exit} $0 == "--json-schema" {p = 1}' "$f")
  eq "R26 $L: its one argument is the core's schema, as jq -c prints it" "$sch" "$(jq -c . "$SCHEMA_FILE" 2>&1)"
  if jq -e "$SCHEMA_OK" <<<"$sch" >/dev/null 2>&1; then ok; else out=$sch; bad "R26 $L: the schema: five outcomes, summary maxLength 500, tasks maxItems 50 of <slug>/T<n>, all required, no other key"; fi
  rest=$(awk 'skip {skip = 0; next} $0 == "--json-schema" {skip = 1; next} {print}' "$f")
  eq "R26 $L: the rest of argv is 0.8.3's" "$rest" "$(expected_off "$3")"
}

# ---- Fixtures --------------------------------------------------------------------------------------------------------
spec() {  # spec <specs dir> <slug> <goal suffix>: three tasks with no dependencies, approved
  local i
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  {
    printf '# Plan\n\n## Tasks\n'
    for i in 1 2 3; do printf '### T%s\n- `goal`: step %s%s\n- `verify`: `%s`\n\n' "$i" "$i" "$3" "$VCMD"; done
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for i in 1 2 3; do printf '| T%s | S | - | - | step %s%s |\n' "$i" "$i" "$3"; done
  } > "$1/$2/plan.md"
  kst init "$2"; kst sync "$2"; kst set "$2" phase approved
}
make_web() {
  ROOT="$WORK/web-repo"; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  spec docs/specs "$SLUG" ""
  git add .kit docs; git commit -qm "spec $SLUG"
}
make_workspace() {
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs "$SLUG" " in pkga"
}
prep() {  # an approved run in $ROOT; sets HWD, ID, RJ and COPY
  HWD="$ROOT/.agent/hawthorne"
  hw preflight "$SLUG"; code "fixture ($M): preflight" 0
  run "$HW" init "$SLUG" --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "fixture ($M): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  hw dry-run; code "fixture ($M): dry run" 0
  hw overlay "$ID"; code "fixture ($M): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M): approve" 0
  COPY="$APPROVED/$(printf '%s' "$ROOT" | sha256sum | cut -c1-16)/$ID/settings.json"
  export RJ
  cp -a "$HWD" "$SCR/approved-run"
}

# ==== End to end: three nights a mock, alike but for the CLI's --help and the results ===================================
# Session 1 finishes T1 and ends with work left; session 2 does nothing; session 3 finishes T2 and T3 and the spec.
# With results: 1 says stop-said (T2 was ready: R30), 2 halted naming pending T3 (R30), 3 checkpoint through .result.
night() {  # night <label> <STUB_SCHEMA> <results: yes|no>
  fresh
  plan 1 'finish T1'; plan 2 ':'; plan 3 "finish T2 T3; change '.specs |= map(.finished = true)'"
  if [[ "$3" == yes ]]; then
    jq -cn --arg s "$SLUG" '{outcome: "stop-said", summary: "Stopping\there.", tasks: ["\($s)/T1"]}' | so_ev > "$STUB_DIR/event-1"
    jq -cn --arg s "$SLUG" '{outcome: "halted", summary: "Nothing done.", tasks: ["\($s)/T3"]}' | so_ev > "$STUB_DIR/event-2"
    jq -cn --arg s "$SLUG" '{outcome: "checkpoint", summary: "All three done.", tasks: ["\($s)/T2", "\($s)/T3"]} | tojson' | res_ev > "$STUB_DIR/event-3"
  fi
  run env STUB_SCHEMA="$2" timeout 60 "$HW" start "$ID"; code "$1: start" 0
  if (( rc == 0 )); then wait_finished; fi
  eq "pinned: $1: three sessions" "$(calls)" 3
  eq "pinned: $1: the run ends all-done" "$(rjq -r .stop_reason)" all-done
  eq "$1: --help read once, with one argument and stdin /dev/null" "$(cat "$STUB_DIR/help.log" 2>/dev/null)" "1 /dev/null"
  jq -c '{tasks: [.tasks[] | [.slug, .id, .status, .attempts]], stop_reason, restarts, log: [.log[].text]}' "$RJ" > "$SCR/twin-$2-$3"
  cp "$HWD/report-$ID.md" "$SCR/report-$2-$3.md" 2>/dev/null || : > "$SCR/report-$2-$3.md"
}

e2e() {
  local L tl
  # ---- R26, R28, R30, R31: the CLI lists --json-schema, and each session ends with a result
  L="R26 ($M), on, results"; night "$L" on yes
  eq "R26 ($M): the run file says json_schema on" "$(rjq -c .json_schema)" '"on"'
  check_argv "$L" 1 "/hawthorne run $ID" on; check_argv "$L" 2 "/hawthorne resume $ID" on; check_argv "$L" 3 "/hawthorne resume $ID" on
  eq "R28 ($M), end to end: a session a record, numbered from 1" "$(rjq -c '[.sessions[]?.n]')" '[1,2,3]'
  eq "R28 ($M), end to end: the outcomes, the third read from .result" "$(rjq -c '[.sessions[]?.outcome]')" '["stop-said","halted","checkpoint"]'
  eq "R28 ($M), end to end: the summaries, cleaned" "$(rjq -c '[.sessions[]?.summary]')" '["Stopping here.","Nothing done.","All three done."]'
  eq "R28 ($M), end to end: the tasks" "$(rjq -c --arg s "$SLUG" '[.sessions[]?.tasks] == [["\($s)/T1"], ["\($s)/T3"], ["\($s)/T2", "\($s)/T3"]]')" true
  eq "R28 ($M), end to end: each record holds n, ended, outcome, summary and tasks" "$(rjq -c '[.sessions[]? | has("n") and has("ended") and has("outcome") and has("summary") and has("tasks")] | unique')" '[true]'
  tl=$(timeline_of "$SCR/report-on-yes.md"); out=$tl
  has "R31 ($M): the Timeline lists the lead sessions" '^- \*\*Lead sessions:\*\*'
  has "R30 ($M): session 1, stop-said while T2 was ready, differs from the run file" '^  - 1: stop-said, Stopping here\..*differs from the run file'
  has "R30 ($M): session 2, halted naming pending T3, differs from the run file" '^  - 2: halted, Nothing done\..*differs from the run file'
  has "R31 ($M): session 3 has its line" '^  - 3: checkpoint, All three done\.'
  hasnt "R30 ($M): session 3, naming done tasks, doesn't differ" '^  - 3: .*differs from the run file'
  linted "R31 ($M): the Timeline with sessions" "$tl"

  # ---- R31, R29: the CLI lists it, and no session gives a result
  L="R31 ($M), on, no results"; night "$L" on no
  eq "R28 ($M), end to end: no result is recorded as none, each session" "$(rjq -c '[.sessions[]? | [.n, .outcome, has("ended"), has("summary") or has("tasks")]]')" '[[1,"none",true,false],[2,"none",true,false],[3,"none",true,false]]'
  out=$(timeline_of "$SCR/report-on-no.md")
  hasnt "R31 ($M): every session none: no Lead sessions line" '^- \*\*Lead sessions:\*\*'
  hasnt "R31 ($M): every session none: nothing differs" 'differs from the run file'

  # ---- R27: the CLI doesn't list it (every stub before 0.9.0)
  L="R27 ($M), off"; night "$L" off no
  eq "R27 ($M): the run file says json_schema off" "$(rjq -c .json_schema)" '"off"'
  check_argv "$L" 1 "/hawthorne run $ID" off; check_argv "$L" 2 "/hawthorne resume $ID" off; check_argv "$L" 3 "/hawthorne resume $ID" off
  out=$(cat "$SCR/report-off-no.md")
  hasnt "R27 ($M): the report has no Lead sessions line" '^- \*\*Lead sessions:\*\*'
  hasnt "R27 ($M): and no session line" 'differs from the run file'
  eq "R27 ($M): the report reads as the one with every session none, digits aside" \
    "$(sed 's/[0-9]/N/g' "$SCR/report-off-no.md")" "$(sed 's/[0-9]/N/g' "$SCR/report-on-no.md")"

  # ---- R29 end to end: the twins end alike
  eq "R29 ($M): with results and without, the same statuses, stop_reason, restarts and log texts" "$(cat "$SCR/twin-on-yes")" "$(cat "$SCR/twin-on-no")"
  eq "R29 ($M): and as with a CLI without the flag" "$(cat "$SCR/twin-off-no")" "$(cat "$SCR/twin-on-no")"
}

# ==== R28, R30, R31 and the pinned cases, through the driver ===========================================================
cases() {
  local cd="$SCR/cases" V b name names res last e2 t0 t1
  mkdir -p "$cd"
  V=$(jq -cn --arg s "$SLUG" '{outcome: "stop-said", summary: "ok", tasks: ["\($s)/T1"]}')
  # The start file: restarts 2 (so the session is number 3), T1 done.
  b=$(jq '.restarts = 2 | .tasks[0].status = "done"' "$SCR/approved-run/run-$ID.json")
  k() { cat > "$cd/$1.event"; [[ -z "${2:-}" ]] || printf '%s\n' "$2" > "$cd/$1.start"; [[ -z "${3:-}" ]] || printf '%s\n' "$3" > "$cd/$1.pre"; }  # k <name> [<start>] [<pre>]
  vj() { jq -c "$@" <<<"$V"; }
  # Recorded:
  vj '.summary = "Did T1.\tThen\u0007 stopped\u202e here " | .tasks += ["'"$SLUG"'/T2"]' | so_ev | k a-valid "$b"
  for o in stop-said checkpoint halted context other; do vj --arg o "$o" '.outcome = $o' | so_ev | k "b-outcome-$o" "$b"; done
  vj '.outcome = "context" | .summary = "via result" | tojson' | res_ev | k c-result-string "$b"
  vj '.summary = ([range(500) | "a"] | add)' | so_ev | k d-summary-500 "$b"
  vj --arg s "$SLUG" '.tasks = [range(50) | "\($s)/T\(.)"]' | so_ev | k e-tasks-50 "$b"
  head -c 204800 /dev/zero | tr '\0' x | jq -Rsc --argjson v "$V" '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: [], structured_output: ($v | .outcome = "halted"), result: .}' | k f-big-event "$b"
  { vj '.outcome = "done"' | so_ev; vj '.outcome = "halted"' | so_ev; } | k g-last-event-counts "$b"
  vj '.' | so_ev | k h-sessions-not-array "$(jq '.sessions = "junk"' <<<"$b")"
  vj '.' | so_ev | k i-sessions-append "$(jq '.sessions = [{n: 1, ended: "x", outcome: "none"}]' <<<"$b")"
  # Recorded as none:
  plain_ev | k n-no-field "$b"
  jq -cn '"All done, stopping."' | res_ev | k n-result-not-json "$b"
  jq -cn '"[1, 2]"' | res_ev | k n-result-array "$b"
  vj '.outcome = "done"' | so_ev | k n-unknown-outcome "$b"
  vj '.summary = ([range(501) | "a"] | add)' | so_ev | k n-summary-501 "$b"
  vj --arg s "$SLUG" '.tasks = [range(51) | "\($s)/T\(.)"]' | so_ev | k n-tasks-51 "$b"
  vj '.tasks = ["x/T1;rm"]' | so_ev | k n-task-semicolon "$b"
  vj '.tasks = ["Lrspec/T1"]' | so_ev | k n-task-upper "$b"
  vj '.tasks = ["'"$SLUG"'/T1\n"]' | so_ev | k n-task-trailing-newline "$b"
  vj '.tasks = ["x y\n'"$SLUG"'/T1"]' | so_ev | k n-task-two-lines "$b"
  vj '.tasks = [1]' | so_ev | k n-task-not-string "$b"
  vj '.extra = "x"' | so_ev | k n-extra-key "$b"
  vj 'del(.tasks)' | so_ev | k n-missing-tasks "$b"
  vj 'del(.summary)' | so_ev | k n-missing-summary "$b"
  vj 'del(.outcome)' | so_ev | k n-missing-outcome "$b"
  jq -cn '"stop-said"' | so_ev | k n-not-object-string "$b"
  vj '[.]' | so_ev | k n-not-object-array "$b"
  jq -cn 'null' | so_ev | k n-null "$b"
  vj '.summary = 5' | so_ev | k n-summary-number "$b"
  vj '.tasks = "'"$SLUG"'/T1"' | so_ev | k n-tasks-string "$b"
  head -c 204800 /dev/zero | tr '\0' y | jq -Rsc --argjson v "$V" '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: [], structured_output: ($v | .summary = .)}' | k n-big-summary "$b"
  { vj '.' | so_ev; plain_ev; } | k n-last-event-has-none "$b"
  # No session at all: the help read and json_schema come after these checks (pinned).
  vj '.' | so_ev | k s-copy-changed "$b" 'echo >> "$OVERLAY"'
  vj '.' | so_ev | k s-spend-cap "$b" 'jq ".max_usd = 1 | .spent_usd = 1" "$RUN_JSON" > "$RUN_JSON.t" && cat "$RUN_JSON.t" > "$RUN_JSON"'
  # R30: decided when the session is recorded.
  vj '.tasks = []' | so_ev | k r-ready-stop-said "$b"
  vj '.tasks = []' | so_ev | k r-none-ready-stop-said "$(jq '.tasks |= map(.status = "done") | .specs |= map(.finished = true)' <<<"$b")"
  vj '.outcome = "checkpoint" | .tasks = ["'"$SLUG"'/T1", "'"$SLUG"'/T2"]' | so_ev | k r-pending-task "$b"
  vj '.outcome = "halted" | .tasks = ["'"$SLUG"'/T1", "'"$SLUG"'/T2"]' | so_ev | k r-done-parked "$(jq '.tasks[1].status = "parked"' <<<"$b")"
  vj '.tasks = []' | so_ev | k r-stop-file "$b" "printf 'stopped\n' > \"\$HW_DIR/stop\""
  vj '.outcome = "halted" | .tasks = ["other-spec/T9"]' | so_ev | k r-unknown-task "$b"
  vj '.outcome = "other" | .summary = "**Step 9 — x**\n---\n```sh\n$(id) `rm -rf ~`; ok"' | so_ev | k r-hostile "$b"

  drv cases "$cd" > "$SCR/cases.out" 2> "$SCR/cases.err"
  eq "fixture ($M): every driver case ran" "$(tail -n 1 "$SCR/cases.out")" "done"
  [[ "$(tail -n 1 "$SCR/cases.out")" == "done" ]] || head -n 5 "$SCR/cases.err"
  case_res() { awk -F'\t' -v n="$1" '$1 == n {print $2}' "$SCR/cases.out"; }
  names=$(find "$cd" -maxdepth 1 -name '*.event' -exec basename {} .event \; | sort)
  [[ -n "$names" ]] || { out=$cd; bad "fixture ($M): the cases were written"; }
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    res=$(case_res "$name"); out=$res
    [[ -n "$res" ]] || { bad "$M: case $name ran"; continue; }
    eq "pinned: $M: $name: the segment returns 0, writes nothing under approved/" "$(jq -c '[.rc, .approved_same]' <<<"$res")" '[0,true]'
    case "$name" in
      s-*)
        eq "pinned: $M: $name: no session" "$(jq -c '[.calls, .sessions]' <<<"$res")" '[0,null]'
        eq "$M: $name: --help isn't read, and json_schema isn't written, before the checks pass" "$(jq -c '[.help, .json_schema]' <<<"$res")" '[[],null]'
        eq "pinned: $M: $name: stop_reason" "$(jq -r .stop_reason <<<"$res")" "$([[ "$name" == s-copy-changed ]] && echo other || echo spend-cap)"
        continue ;;
    esac
    eq "pinned: $M: $name: one session, no stop_reason" "$(jq -c '[.calls, .stop_reason]' <<<"$res")" '[1,null]'
    eq "R26 ($M): $name: --help read once, one argument, stdin /dev/null; json_schema on" "$(jq -c '[.help, .json_schema]' <<<"$res")" '[["1 /dev/null"],"on"]'
    last=$(jq -c '(.sessions // []) | if type == "array" and length > 0 then .[-1] else "no session recorded" end' <<<"$res")
    out=$last
    case "$name" in
      n-*) eq "R28 ($M): $name: recorded as {n, ended, outcome: none}" "$(jq -c 'if type == "object" then [.n, .outcome, has("ended"), has("summary") or has("tasks")] else . end' <<<"$last")" '[3,"none",true,false]' ;;
      *) eq "R28 ($M): $name: recorded with n, ended, outcome, summary and tasks" "$(jq -c 'if type == "object" then [.n, has("ended"), .outcome != "none", has("summary"), has("tasks")] else . end' <<<"$last")" '[3,true,true,true,true]' ;;
    esac
  done <<<"$names"
  r() { jq -c "$2" <<<"$(case_res "$1")"; }  # r <case> <filter on its result>
  lastof() { printf '(.sessions // [] | if type == "array" then .[-1] else null end) | %s' "$1"; }
  eq "R28 ($M): the summary is cleaned: controls and direction marks become spaces, trimmed" "$(r a-valid "$(lastof .summary)")" '"Did T1. Then  stopped  here"'
  eq "R28 ($M): the outcome and tasks as given" "$(r a-valid "$(lastof '[.outcome, .tasks]')")" "[\"stop-said\",[\"$SLUG/T1\",\"$SLUG/T2\"]]"
  for o in stop-said checkpoint halted context other; do eq "R28 ($M): outcome $o is recorded" "$(r "b-outcome-$o" "$(lastof .outcome)")" "\"$o\""; done
  eq "R28 ($M): .result holding a JSON object is read" "$(r c-result-string "$(lastof '[.outcome, .summary]')")" '["context","via result"]'
  eq "R28 ($M): a 500-character summary is kept whole" "$(r d-summary-500 "$(lastof '.summary | length')")" 500
  eq "R28 ($M): 50 tasks are kept" "$(r e-tasks-50 "$(lastof '.tasks | length')")" 50
  eq "R28 ($M): a 200 KiB event reaches jq whole" "$(r f-big-event "$(lastof .outcome)")" '"halted"'
  eq "R28 ($M): the last result event counts" "$(r g-last-event-counts "$(lastof .outcome)")" '"halted"'
  eq "R28 ($M): a .sessions that isn't an array is replaced" "$(r h-sessions-not-array '[(.sessions | type), (.sessions | length)]')" '["array",1]'
  eq "R28 ($M): a record is appended" "$(r i-sessions-append '[.sessions[].n]')" '[1,3]'

  # ---- R30 and R31: the Timeline, from the recorded run files
  tlx() { drv timeline "$1" 2>&1; }  # the Timeline of a run file
  minus() { jq 'del(.sessions, .json_schema)' "$1" > "$1.minus"; tlx "$1.minus"; }
  jq '.tasks |= map(.status = "done") | .specs |= map(.finished = true)' "$cd/r-ready-stop-said.after.json" > "$cd/r-ready-later-done.json"
  out=$(tlx "$cd/r-ready-later-done.json")
  has "R31 ($M): a result gives the Lead sessions line" '^- \*\*Lead sessions:\*\*'
  has "R30 ($M): stop-said while a task was ready differs, though everything is done by report time" '^  - 3: stop-said, ok.*differs from the run file'
  linted "R30 ($M): the Timeline" "$out"
  out=$(tlx "$cd/r-none-ready-stop-said.after.json")
  has "R30 ($M): stop-said with nothing ready has its line" '^  - 3: stop-said, ok'
  hasnt "R30 ($M): and doesn't differ" 'differs from the run file'
  out=$(tlx "$cd/r-pending-task.after.json")
  has "R30 ($M): tasks naming a pending task differ" '^  - 3: checkpoint, ok.*differs from the run file'
  out=$(tlx "$cd/r-done-parked.after.json")
  has "R30 ($M): tasks naming done and parked tasks have their line" '^  - 3: halted, ok'
  hasnt "R30 ($M): and don't differ" 'differs from the run file'
  out=$(tlx "$cd/r-stop-file.after.json")
  has "R30 ($M): stop-said with a stop file has its line" '^  - 3: stop-said, ok'
  hasnt "R30 ($M): and doesn't differ (no task was ready)" 'differs from the run file'
  out=$(tlx "$cd/r-unknown-task.after.json")
  has "R30 ($M): tasks naming a task the run doesn't have differ" '^  - 3: halted, ok.*differs from the run file'
  out=$(tlx "$cd/r-hostile.after.json")
  has "R31 ($M): a hostile summary stays on its one line" '^  - 3: other, .*Step 9.*ok$'
  linted "R31 ($M): the Timeline with a hostile summary" "$out"
  t0=$(minus "$cd/n-no-field.after.json"); t1=$(tlx "$cd/n-no-field.after.json")
  eq "R31 ($M): every session none: the Timeline is as without sessions" "$t1" "$t0"
  jq '.json_schema = "off"' "$cd/a-valid.after.json" > "$cd/a-valid-off.json"
  t0=$(minus "$cd/a-valid-off.json"); t1=$(tlx "$cd/a-valid-off.json")
  eq "R27, R31 ($M): json_schema off: the Timeline is as without sessions" "$t1" "$t0"
  t0=$(minus "$cd/a-valid.after.json"); t1=$(tlx "$cd/a-valid.after.json")
  if [[ "$t1" != "$t0" ]]; then ok; else out=$t1; bad "R31 ($M): a result changes the Timeline"; fi
  e2=$(diff <(printf '%s\n' "$t0") <(printf '%s\n' "$t1")); e2=$(grep -m 1 '^>' <<<"$e2")
  eq "R31 ($M): the first new line is the Lead sessions line" "$e2" '> - **Lead sessions:**'

  # ---- pinned: hw_sane_numbers leaves a run file with sessions as it is
  drv sane "$cd/a-valid.after.json" > "$cd/sane.json" 2>&1
  eq "pinned: $M: hw_sane_numbers leaves a run file with .sessions and .json_schema unchanged" "$(jq -cS . "$cd/sane.json" 2>&1)" "$(jq -cS . "$cd/a-valid.after.json")"
}

property() {  # property <seed>: R29
  local n want why desc shown=0 wrong=0 nv=0 nn=0 done_line
  echo "# R29 ($M): seed $1, $PCASES cases"
  drv prop "$PCASES" "$1" "$SCR/prop" "$SLUG" > "$SCR/prop.out" 2> "$SCR/prop.err"
  done_line=$(tail -n 1 "$SCR/prop.out")
  while IFS=$'\t' read -r n want why desc; do
    [[ "$n" =~ ^[0-9]+$ ]] || continue
    CASES_RUN=$((CASES_RUN + 1)); if [[ "$want" == valid ]]; then nv=$((nv + 1)); else nn=$((nn + 1)); fi
    if [[ "$why" == ok ]]; then ok; continue; fi
    wrong=$((wrong + 1)); fail=$((fail + 1))
    if (( shown < 5 )); then shown=$((shown + 1)); printf 'not ok - R29 (%s): seed %s, case %s (%s): %s\n    %s\n' "$M" "$1" "$n" "$want" "$why" "$desc"; fi
  done < "$SCR/prop.out"
  (( wrong <= shown )) || echo "# R29 ($M): and $((wrong - shown)) more failing cases"
  echo "# R29 ($M): $nv valid results, $nn recorded as none"
  eq "R29 ($M): every case ran" "$done_line" "done $PCASES"
  [[ "$done_line" == "done $PCASES" ]] || head -n 5 "$SCR/prop.err"
  if (( nv >= 10 && nn >= 10 )); then ok; else out="valid $nv, none $nn"; bad "R29 ($M): the cases reach both kinds"; fi
}

suite() {  # suite <mock> <make function> <seed>: in a background shell of its own, so its totals go through a file
  local kit
  M=$1 pass=0 fail=0 CASES_RUN=0 SCR="$WORK/$1-tmp"; export STUB_DIR="$WORK/$1-stub"
  mkdir -p "$SCR" "$STUB_DIR"
  kit=$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER"); APPROVED="$HOME/.local/state/$kit/hawthorne/approved"
  "$2"; prep
  e2e
  fresh; cases
  fresh; property "$3"
  echo "$pass $fail $CASES_RUN" > "$SCR/totals"
}

# ==== The runs, on both mock kits =====================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
suite web make_web "$SEED" > "$WORK/web.out" 2>&1 &
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
suite workspace make_workspace "$((SEED + 1))" > "$WORK/workspace.out" 2>&1 &
wait
total_cases=0
for m in web workspace; do
  cat "$WORK/$m.out"
  if read -r p f c 2>/dev/null < "$WORK/$m-tmp/totals"; then pass=$((pass + p)) fail=$((fail + f)) total_cases=$((total_cases + c))
  else out="no totals"; bad "the $m suite ran to its end"; fi
done
echo "# R29: seed $SEED (web) and $((SEED + 1)) (workspace), $total_cases generated cases"
if (( total_cases >= 100 )); then ok; else out="$total_cases cases"; bad "R29: at least 100 generated cases ran"; fi

cd "$CORE" || exit 2
finish
