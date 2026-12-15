#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-0-8-1 T5 (R13, R14 [PROPERTY], R28; D-1 A, design K-16, B-116): when the Stop gate (hooks/kit-require-verify.sh)
# blocks a SubagentStop, its message gets one more line before its last, for a subagent whose brief gives verify to the
# lead. The decision doesn't move, and Stop's message is byte-identical. Driven as test-kit-stop-gate.sh drives it.
# - R13: a blocked SubagentStop's stderr is 0.8.0's lines in order, the new line second to last and "Fix failures ..."
#   last; with VERIFY_STAMP_TRUSTED set, the new line follows the trusted-stamp line. Every agent_type (the mock's
#   implementer, reviewer and test-writer, and a synthetic one). The second SubagentStop, with stop_hook_active, passes
#   and prints nothing.
# - R14: Stop's stderr is 0.8.0's text, pinned here byte for byte, and so is the text for another event, a missing
#   event field and input that isn't JSON (each still exits 2). Known exit codes over the event, agent_type,
#   background_tasks, stop_hook_active, AGENT_SKIP_VERIFY_GATE and tree (changed, clean, fresh stamp) inputs.
#   [PROPERTY], over generated inputs on each tree: every exit code equals a 0.8.0 copy's, made under $WORK from $CORE
#   with each line holding the new sentence removed (and first pinned to 0.8.0's text); nothing on stdout; the new line
#   never appears except in a blocked SubagentStop; a passing SubagentStop prints nothing.
# Mocks: web, web with VERIFY_STAMP_TRUSTED, copies of the workspace mock with VERIFY_STAMP (and VERIFY_STAMP_TRUSTED)
# appended, and the workspace mock as it stands (the gate off). Synthetic data only; every tree is built under $WORK.
# Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
HOOK="$CORE/hooks/kit-require-verify.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
NEWL="If your brief says the lead runs verify in this checkout, don't run it: say so in your final message and stop."
FIXL="Fix failures and paste the final summary. If verify itself is broken, say so instead of retrying."
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED
cd "$WORK" || exit 2

if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else out="$HOOK"; bad "hooks/kit-require-verify.sh exists and is executable"; fi

# ---- Kits ----------------------------------------------------------------------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit/ in $WORK/kits/<name>, lines appended
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
TD="$HOME/.local/state/t5-kit/stamps"
mkkit web-t web "VERIFY_STAMP_TRUSTED=$TD/web"; WEB_T=$KIT
mkkit ws-s workspace 'VERIFY_STAMP=.agent/ws-stamp'; WS_S=$KIT
mkkit ws-t workspace 'VERIFY_STAMP=.agent/ws-stamp' "VERIFY_STAMP_TRUSTED=$TD/ws"; WS_T=$KIT

# ---- The 0.8.0 copy: $CORE's hooks and lib, with every line holding the new sentence removed -------------------------
REF="$WORK/core-0-8-0"; mkdir -p "$REF"; cp -R "$CORE/hooks" "$CORE/lib" "$CORE/VERSION" "$REF/"
RH="$REF/hooks/kit-require-verify.sh"
grep -vF -- "If your brief says the lead runs verify" "$HOOK" > "$RH"; chmod +x "$RH"
run bash -n "$RH"; code "the 0.8.0 copy of the gate parses" 0

# ---- Driving the hook ----------------------------------------------------------------------------------------------
# Globals each section sets: A (KIT_ADAPTER), ROOT (the checkout root, the payload's cwd), CREPO (the repo the change is
# in), BASE and BR (its clean and changed branches), CFILE (the changed file as the message names it), VCMD, FAST, MORE
# (the Run line's names), TRUST (non-empty with VERIFY_STAMP_TRUSTED), IMPL, REV, TW (agent types), STAMPS (the gate is on).
A="$WEB_A" ROOT="$WORK" CREPO="" BASE=main BR="" CFILE="" VCMD="" FAST="" MORE="" TRUST="" IMPL="" REV="" TW="" STAMPS=1
MSG=x hrc=0 picked=""
HENV=()
# gate <script> <dir> <raw stdin> <name>: run it from <dir>; stderr in $WORK/<name>.err, stdout in <name>.out, exit in
# $hrc, stderr also in $out.
gate() {
  ( cd "$2" && printf '%s' "$3" | env KIT_ADAPTER="$A" "${HENV[@]}" "$1" >"$WORK/$4.out" 2>"$WORK/$4.err" ); hrc=$?
  out=$(<"$WORK/$4.err")
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n' "${1#"$WORK"/}" "$3" "$hrc" "$out"; fi
  return 0
}
# payload <event, or "missing"> <background_tasks JSON, or "absent"> <stop_hook_active> <agent_type> [cwd, or "nocwd"]
payload() {
  jq -nc --arg e "$1" --arg t "$2" --argjson a "$3" --arg at "$4" --arg cwd "${5:-$ROOT}" --arg m "$MSG" '
    {stop_hook_active: $a, session_id: "test", last_assistant_message: $m}
    + (if $e == "missing" then {} else {hook_event_name: $e} end)
    + (if $cwd == "nocwd" then {} else {cwd: $cwd} end)
    + (if $t == "absent" then {} else {background_tasks: ($t | fromjson)} end)
    + (if $e == "SubagentStop" then {agent_id: "a1", agent_type: $at, agent_transcript_path: ""} else {} end)'
}
task() {  # task <type> <status> [command]: one background_tasks entry
  jq -nc --arg t "$1" --arg s "$2" --arg c "${3:-}" --arg impl "$IMPL" '
    {id: "t1", type: $t, status: $s, description: "synthetic"}
    + (if $t == "shell" then {command: $c} elif $t == "subagent" then {agent_type: $impl} else {} end)'
}
want() {  # want <event> <background_tasks> <stop_hook_active> <agent_type>: the hook under test, from ROOT
  gate "$HOOK" "$ROOT" "$(payload "$1" "$2" "$3" "$4")" h
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
quiet() {  # quiet <label>: the last run printed nothing on stderr or stdout
  if [[ ! -s "$WORK/h.err" && ! -s "$WORK/h.out" ]]; then ok; else out="stderr: $(<"$WORK/h.err") stdout: $(<"$WORK/h.out")"; bad "$1: prints nothing"; fi
}
no_out() { if [[ ! -s "$WORK/h.out" ]]; then ok; else out="stdout: $(<"$WORK/h.out")"; bad "$1: nothing on stdout"; fi; }
same() {  # same <label> <got file> <wanted file>: byte-identical
  if cmp -s "$2" "$3"; then ok; else out=$(diff "$3" "$2"); bad "$1"; fi
}
# expect <name> <0|1>: 0.8.0's block message for this section in $WORK/<name>.exp; with 1, the new line before the last.
expect() {
  {
    printf '%s\n' "Source changed since the last passing $VCMD run in $ROOT, so this work isn't done yet." \
      "Changed (first 5):" "  - $CFILE" "Run: $VCMD $FAST   ($MORE before review)."
    [[ -z "$TRUST" ]] || printf '%s\n' "A pass counts only from a bare \`$VCMD $FAST\` run as a Bash tool call, with nothing around it (VERIFY_STAMP_TRUSTED)."
    (( $2 == 0 )) || printf '%s\n' "$NEWL"
    printf '%s\n' "$FIXL"
  } > "$WORK/$1.exp"
}
lastline() {  # lastline <label> <n from the end> <text>: line <n> from the end of the last stderr is <text>
  local -a l=(); mapfile -t l < "$WORK/h.err"
  local k=$(( ${#l[@]} - $2 ))
  if (( k >= 0 )) && [[ "${l[k]}" == "$3" ]]; then ok; else out="got: ${l[k]:-<none>}"; bad "$1"; fi
}
g() { git -C "$CREPO" "$@"; }
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
stampit() {  # write ROOT's fresh stamp through the interface verify uses (the trusted one with TRUST set)
  local fn=kit_stamp_write; [[ -z "$TRUST" ]] || fn=kit_trusted_stamp_write
  KIT_ADAPTER="$A" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" && "$3" "$2"' _ "$CORE" "$ROOT" "$fn" \
    || { out="$fn $ROOT failed"; bad "$fn writes the stamp for $ROOT"; }
}
unstamp() { rm -f "$ROOT/.agent/verify-stamp" "$ROOT/.agent/ws-stamp"; rm -rf "$TD"; }
pick() { local a=("$@"); picked=${a[RANDOM % $#]}; }  # no subshell, so the seed holds

# ---- The reference is 0.8.0's: pinned against the text before it is used as an oracle ------------------------------
refcheck() {  # refcheck <tag>: on the changed tree, the copy prints 0.8.0's text for Stop and SubagentStop
  local p
  expect ref 0
  for p in "$(payload Stop absent false "$IMPL")" "$(payload SubagentStop absent false "$IMPL")"; do
    gate "$RH" "$ROOT" "$p" r
    if [[ "$hrc" == 2 ]] && cmp -s "$WORK/r.err" "$WORK/ref.exp"; then ok
    else out="exit $hrc; $(diff "$WORK/ref.exp" "$WORK/r.err")"; bad "$1: the 0.8.0 copy prints 0.8.0's text ($(jq -r .hook_event_name <<<"$p"))"; fi
  done
}

# ---- Known values and the messages, on the hook under test -----------------------------------------------------------
explicit() {
  local tag=$1 at bg p
  g checkout -q "$BR"
  expect stop 0; expect sub 1
  # R14: Stop's message is 0.8.0's, byte for byte, and so is every other block that isn't a SubagentStop.
  want Stop absent false "$IMPL"; hcode "$tag: Stop on a changed tree blocks" 2
  same "$tag R14: Stop's message is byte-identical to 0.8.0's" "$WORK/h.err" "$WORK/stop.exp"
  no_out "$tag: Stop"
  want Stop '[]' false "$IMPL"; hcode "$tag: Stop with empty background_tasks blocks" 2
  same "$tag R14: and its message is 0.8.0's" "$WORK/h.err" "$WORK/stop.exp"
  MSG='Next comes the SubagentStop hook_event_name'
  want Stop absent false "$IMPL"; hcode "$tag: Stop whose last message names SubagentStop blocks" 2
  same "$tag R14: and its message is 0.8.0's (the event is read, not the text)" "$WORK/h.err" "$WORK/stop.exp"
  MSG=x
  want Notification "[$(task subagent running)]" false "$IMPL"; hcode "$tag: another event blocks" 2
  same "$tag R14: another event's message is 0.8.0's" "$WORK/h.err" "$WORK/stop.exp"
  want missing absent false "$IMPL"; hcode "$tag R14: a missing hook_event_name still exits 2" 2
  same "$tag R14: and its message is 0.8.0's" "$WORK/h.err" "$WORK/stop.exp"
  gate "$HOOK" "$ROOT" 'not json at all' h; hcode "$tag R14: input that isn't JSON still exits 2" 2
  same "$tag R14: and its message is 0.8.0's" "$WORK/h.err" "$WORK/stop.exp"
  gate "$HOOK" "$ROOT" '{"hook_event_name": "SubagentStop", "cwd": ' h; hcode "$tag R14: cut-off JSON naming SubagentStop still exits 2" 2
  same "$tag R14: and its message is 0.8.0's (it doesn't parse, so no new line)" "$WORK/h.err" "$WORK/stop.exp"
  # R13: a blocked SubagentStop, for every agent_type and with a running or pending background subagent.
  for at in "$IMPL" "$REV" "$TW" synthetic; do
    for bg in absent "[$(task subagent running)]" "[$(task subagent pending)]"; do
      want SubagentStop "$bg" false "$at"; hcode "$tag: SubagentStop ($at, background $bg) blocks" 2
      same "$tag R13: the blocked SubagentStop ($at, background $bg) is 0.8.0's lines with the new line before the last" \
        "$WORK/h.err" "$WORK/sub.exp"
    done
    lastline "$tag R13: ($at) the last line is still the Fix failures line" 1 "$FIXL"
    lastline "$tag R13: ($at) the new line is second to last" 2 "$NEWL"
    no_out "$tag: SubagentStop ($at)"
  done
  # R13: the second stop passes on stop_hook_active.
  want SubagentStop absent false "$IMPL"; hcode "$tag R13: the first SubagentStop blocks" 2
  want SubagentStop absent true "$IMPL"; hcode "$tag R13: the second SubagentStop (stop_hook_active) passes" 0
  quiet "$tag R13: the second SubagentStop"
  # R14: the exits 0.8.0 gives on a changed tree.
  want Stop absent true "$IMPL"; hcode "$tag: Stop with stop_hook_active passes" 0
  for bg in "[$(task subagent running)]" "[$(task subagent pending)]" "[$(task workflow running)]" "[$(task shell running "$VCMD $FAST")]"; do
    want Stop "$bg" false "$IMPL"; hcode "$tag: Stop with background $bg passes" 0; quiet "$tag: Stop with background $bg"
  done
  want SubagentStop "[$(task shell running "$VCMD $FAST")]" false "$TW"; hcode "$tag: SubagentStop with a background verify still blocks" 2
  want Stop "[$(task subagent completed)]" false "$IMPL"; hcode "$tag: Stop with a completed subagent blocks" 2
  HENV=(AGENT_SKIP_VERIFY_GATE=1)
  want Stop absent false "$IMPL"; hcode "$tag: AGENT_SKIP_VERIFY_GATE=1 passes a Stop" 0
  want SubagentStop absent false "$REV"; hcode "$tag: AGENT_SKIP_VERIFY_GATE=1 passes a SubagentStop" 0; quiet "$tag: the skipped SubagentStop"
  HENV=(AGENT_SKIP_VERIFY_GATE=0)
  want SubagentStop absent false "$REV"; hcode "$tag: AGENT_SKIP_VERIFY_GATE=0 changes nothing" 2
  HENV=()
  # A clean tree and a fresh stamp pass both events, printing nothing.
  g checkout -q "$BASE"
  for at in "$IMPL" "$REV" "$TW" synthetic; do
    want SubagentStop absent false "$at"; hcode "$tag: SubagentStop ($at) on a clean tree passes" 0; quiet "$tag: SubagentStop ($at) on a clean tree"
  done
  want Stop absent false "$IMPL"; hcode "$tag: Stop on a clean tree passes" 0; quiet "$tag: Stop on a clean tree"
  g checkout -q "$BR"; stampit
  want SubagentStop absent false "$TW"; hcode "$tag: SubagentStop with a fresh stamp passes" 0; quiet "$tag: SubagentStop with a fresh stamp"
  want Stop absent false "$IMPL"; hcode "$tag: Stop with a fresh stamp passes" 0; quiet "$tag: Stop with a fresh stamp"
  unstamp
}

# ---- [PROPERTY] R14 (and R13's text) over generated inputs, against the 0.8.0 copy -----------------------------------
PSTATS=""
prop() {
  local tag=$1 state ev bg sha at skip cw p i sub fix crc rrc
  local codes=0 text=0 never=0 stdout=0 silent=0 r13=0 n=0 sb=0 sp=0 tb=0 tp=0
  local -a bgs evs l
  for state in changed clean stamped; do
    case $state in
      changed) g checkout -q "$BR" ;;
      clean) g checkout -q "$BASE" ;;
      stamped) (( STAMPS )) || continue; g checkout -q "$BR"; stampit ;;
    esac
    bgs=(absent '[]' "[$(task subagent running)]" "[$(task subagent pending)]" "[$(task workflow running)]"
         "[$(task teammate pending)]" "[$(task shell running "$VCMD $FAST")]" "[$(task shell running 'pnpm dev')]"
         "[$(task subagent completed)]" "[$(task monitor running),$(task subagent running)]" '"x"' 'null')
    evs=()
    for bg in "${bgs[@]}"; do evs+=("Stop|$bg" "SubagentStop|$bg"); done
    for ev in Notification missing badjson cutjson; do pick "${bgs[@]}"; evs+=("$ev|$picked"); done
    for (( i = 0; i < ${#evs[@]}; i++ )); do
      ev=${evs[i]%%|*} bg=${evs[i]#*|}
      pick "$IMPL" "$REV" "$TW" synthetic; at=$picked
      pick false false false true; sha=$picked
      pick unset unset 1 0; skip=$picked
      pick "$ROOT" "$ROOT" nocwd; cw=$picked
      if [[ "$bg" == absent ]]; then sha=false skip=unset cw=$ROOT; fi  # so every tree has a plain case of each event
      case $ev in
        badjson) p='not json at all' ;;
        cutjson) p='{"hook_event_name": "SubagentStop", "background_tasks": [' ;;
        *) p=$(payload "$ev" "$bg" "$sha" "$at" "$cw") ;;
      esac
      HENV=(); [[ "$skip" == unset ]] || HENV=(AGENT_SKIP_VERIFY_GATE="$skip")
      gate "$HOOK" "$ROOT" "$p" cur; crc=$hrc
      gate "$RH" "$ROOT" "$p" ref; rrc=$hrc
      n=$((n + 1)) sub=0 fix=0
      jq -e '.hook_event_name == "SubagentStop"' <<<"$p" >/dev/null 2>&1 && sub=1
      mapfile -t l < "$WORK/ref.err"
      (( ${#l[@]} > 0 )) && [[ "${l[-1]}" == "$FIXL" ]] && fix=1
      [[ "$crc" == "$rrc" ]] || { codes=$((codes + 1)); out="$state $p: exit $crc, the 0.8.0 copy $rrc"; }
      [[ -s "$WORK/cur.out" ]] && { stdout=$((stdout + 1)); out="$state $p: stdout $(<"$WORK/cur.out")"; }
      if (( sub == 0 )); then
        cmp -s "$WORK/cur.err" "$WORK/ref.err" || { text=$((text + 1)); out="$state $p: $(diff "$WORK/ref.err" "$WORK/cur.err")"; }
        grep -qF -- "$NEWL" "$WORK/cur.err" && never=$((never + 1))
        if [[ "$ev" == Stop ]]; then if (( rrc == 0 )); then tp=$((tp + 1)); else tb=$((tb + 1)); fi; fi
      elif (( rrc == 2 && fix == 1 )); then
        sb=$((sb + 1))
        printf '%s\n' "${l[@]:0:${#l[@]}-1}" "$NEWL" "${l[-1]}" > "$WORK/prop.exp"
        cmp -s "$WORK/cur.err" "$WORK/prop.exp" || r13=$((r13 + 1))
      else
        cmp -s "$WORK/cur.err" "$WORK/ref.err" || { text=$((text + 1)); out="$state $p: $(diff "$WORK/ref.err" "$WORK/cur.err")"; }
        if (( crc == 0 )); then
          sp=$((sp + 1))
          [[ -s "$WORK/cur.err" || -s "$WORK/cur.out" ]] && silent=$((silent + 1))
        fi
      fi
    done
    [[ "$state" != stamped ]] || unstamp
  done
  HENV=()
  if (( codes == 0 )); then ok; else bad "$tag R14 [PROPERTY]: every exit code equals the 0.8.0 copy's ($codes of $n differ)"; fi
  if (( stdout == 0 )); then ok; else bad "$tag R14 [PROPERTY]: nothing on stdout ($stdout of $n)"; fi
  if (( text == 0 )); then ok; else bad "$tag R14 [PROPERTY]: every message but a blocked SubagentStop's is byte-identical to the 0.8.0 copy's ($text of $n differ)"; fi
  if (( never == 0 )); then ok; else out=""; bad "$tag R14 [PROPERTY]: the new line never appears outside a SubagentStop ($never of $n)"; fi
  if (( silent == 0 )); then ok; else out=""; bad "$tag R14 [PROPERTY]: a passing SubagentStop prints nothing ($silent of $sp)"; fi
  if (( r13 == 0 )); then ok; else out=""; bad "$tag R13 [PROPERTY]: every blocked SubagentStop is the 0.8.0 copy's lines with the new line before the last ($r13 of $sb differ)"; fi
  PSTATS="$n $tb $tp $sb $sp"
}
covers() {  # covers <tag> <gate on: 1|0>: the generated inputs reached blocked and passing Stops and SubagentStops
  local n tb tp sb sp; read -r n tb tp sb sp <<<"$PSTATS"
  if (( $2 )); then
    if (( tb > 0 && tp > 0 && sb > 0 && sp > 0 )); then ok
    else out="inputs $n; Stop blocked $tb, passed $tp; SubagentStop blocked $sb, passed $sp"; bad "$1 [PROPERTY]: the inputs reach both outcomes of both events"; fi
  else
    if (( n > 0 && tb == 0 && sb == 0 && sp > 0 )); then ok
    else out="inputs $n; Stop blocked $tb; SubagentStop blocked $sb, passed $sp"; bad "$1 [PROPERTY]: with the gate off nothing blocks"; fi
  fi
}
RANDOM=81

# ==== The web mock: one repo ========================================================================================
REPO="$WORK/web/repo"
mkdir -p "$REPO/.kit" "$REPO/src"
git init -q -b main "$REPO"
printf 'BASE_BRANCH=main\n' > "$REPO/.kit/mock.conf"
echo 'export const a = 1;' > "$REPO/src/app.js"
commit "$REPO" base
git -C "$REPO" checkout -q -b ship/x
echo 'export const a = 2;' > "$REPO/src/app.js"
commit "$REPO" change
A="$WEB_A" ROOT="$REPO" CREPO="$REPO" BASE=main BR=ship/x CFILE=src/app.js VCMD=mock-verify FAST=fast
MORE="mock-verify full and mock-verify diff" TRUST="" IMPL=mw-implementer REV=mw-reviewer TW=mw-test-writer STAMPS=1
g checkout -q "$BR"; refcheck web
explicit web
prop web; covers web 1

A="$WEB_T" TRUST=1
g checkout -q "$BR"; refcheck web-trusted
explicit web-trusted
prop web-trusted; covers web-trusted 1

# ==== The workspace mock, with VERIFY_STAMP set: repos under src/ ====================================================
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
new_git "$W/src/a"; new_git "$W/src/b"
mkdir -p "$W/src/a/src"; echo 'export const a = 1;' > "$W/src/a/src/app.js"; commit "$W/src/a" base
git -C "$W/src/a" checkout -q -b feature/x
echo 'export const a = 2;' > "$W/src/a/src/app.js"; commit "$W/src/a" change
A="$WS_S" ROOT="$W" CREPO="$W/src/a" BASE=main BR=feature/x CFILE=src/a/src/app.js VCMD=ws-verify FAST=quick
MORE="ws-verify release" TRUST="" IMPL=ws-implementer REV=ws-reviewer TW=ws-test-writer STAMPS=1
g checkout -q "$BR"; refcheck ws
explicit ws
prop ws; covers ws 1

A="$WS_T" TRUST=1
g checkout -q "$BR"; refcheck ws-trusted
explicit ws-trusted
prop ws-trusted; covers ws-trusted 1

# ==== The workspace mock as it stands: no VERIFY_STAMP, so the gate is off and a SubagentStop prints nothing ==========
A="$WS_A" TRUST="" STAMPS=0
g checkout -q "$BR"
for at in "$IMPL" "$REV" "$TW" synthetic; do
  want SubagentStop absent false "$at"; hcode "ws as it stands: SubagentStop ($at) on a changed tree passes" 0
  quiet "ws as it stands: SubagentStop ($at)"
done
want Stop absent false "$IMPL"; hcode "ws as it stands: Stop on a changed tree passes" 0; quiet "ws as it stands: Stop"
prop ws-asis; covers ws-asis 0

finish
