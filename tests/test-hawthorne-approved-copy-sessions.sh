#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, a driver's code and jq
# core-0-9-0-approve T2 (C-32; R10 to R16): every lead session runs on the approved copy, and the gate answers from it.
# - R10, R13: each session's argv holds --settings <the copy>, and its environment HAWTHORNE_APPROVED=<the copy>, whatever
#   the caller's shell had there.
# - R11, R12: before any session, the first one included, a live overlay, copy or record that changed or went, or a
#   forged approval, stops the run: no session, stop_reason other, a stop_detail naming what failed, and the report shows
#   both. The neighbours, nothing changed and the same bytes written again, go on; so does a resume once it's put right.
# - R14: with HAWTHORNE_APPROVED set, the gate reads that file only, and denies every request, saying why, when it isn't
#   an absolute path to a regular, readable file holding one JSON object. Set but empty counts as set. Its log stays in
#   the run's directory.
# - R15 [PROPERTY]: $CASES generated write sequences a mock, from a fixed seed, against the live overlay and the recorded
#   approval. A driver sources the core's libs and calls hw_segment: the session runs on the approved bytes and the gate
#   answers from them, or no session starts. A sequence that ends on the approved bytes must go ahead.
# Green before the change, pinned: with HAWTHORNE_APPROVED unset the gate reads the live overlay (R14), and the run guard
# and the gate refuse the user's own commands (R16).
# Both mock kits. A stub lead first on PATH; a stub tmux where something must happen between the launch and the first
# session. Synthetic data only; no git history needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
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
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.3 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
umask 022
mkdir -p "$STUB_DIR" "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
GATE="$CORE/hooks/hawthorne-gate.sh" GUARD="$CORE/hooks/hawthorne-guard.sh"
NOW=$(date +%s)
SEED=20261218 CASES=60  # a mock, so 120 in all
# One rule only the approved overlay has, and one only a tampered live overlay has.
IN='check-approved one' LIVE='check-live one'
export IN LIVE

# ---- The stub lead ---------------------------------------------------------------------------------------------------
# Session n records its arguments, HAWTHORNE_* and settings file, then runs $STUB_DIR/plan-<n> and ends its turn with work
# left. With no plan for it, it ends the run. A plan sees OV, COPY, REC and RJ, and ask, which asks the gate as Claude
# Code's hook process would: with this session's environment.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 )); me="$STUB_DIR/call-$n"
prev="" settings=""
for a in "$@"; do [[ "$prev" == --settings ]] && settings=$a; prev=$a; done
printf '%s\n' "$settings" > "$me.path"
if [[ -f "$settings" ]]; then cat "$settings" > "$me.settings"; else : > "$me.settings"; fi
printf '%s\n' "${HAWTHORNE_APPROVED-(unset)}" > "$me.approved"
printf '%s\n' "${HAWTHORNE_RUN-(unset)}" > "$me.run"
printf '%s\n' "$@" > "$me.argv"
ask() {  # ask <label> <command>: the gate's answer, in call-<n>.<label>
  jq -cn --arg c "$2" --arg d "$PWD" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | "$CORE/hooks/hawthorne-gate.sh" > "$me.$1" 2>&1
}
if [[ -f "$STUB_DIR/plan-$n" ]]; then . "$STUB_DIR/plan-$n"; else printf 'stopped\n' > .agent/hawthorne/stop; fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
# tmux: what happens between the launch and the first session is $STUB_DIR/at-launch, then the command runs detached.
cat > "$WORK/bin/tmux" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == new-session ]] || exit 0
if [[ -f "$STUB_DIR/at-launch" ]]; then . "$STUB_DIR/at-launch"; fi
nohup bash -c "${*: -1}" > "$STUB_DIR/tmux.log" 2>&1 </dev/null &
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- The property's driver -------------------------------------------------------------------------------------------
# driver <core> <run> <cases> <seed> <scratch dir>: in the kit root here, with the libs bin/hawthorne sources. One line a
# case on stdout: <n> TAB go|stop TAB <what went wrong, or ok> TAB <the writes>. The last line is "done <n>".
# What a case wants is read from the files, never from hw_check_copy: go when the live overlay holds the approved bytes
# and the run file the approved hash, stop otherwise.
cat > "$WORK/driver" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
CORE_HOME=$1 id=$2 cases=$3 RS=$4 P=$5
. "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/hawthorne/policy.sh" \
  && . "$CORE_HOME/lib/hawthorne/run.sh" && . "$CORE_HOME/lib/hawthorne/overlay.sh" && . "$CORE_HOME/lib/hawthorne/session.sh" \
  && . "$CORE_HOME/lib/hawthorne/report.sh" || { echo "can't source the core's libs"; exit 9; }
kc_trust_prime_here "$PWD" || exit 9
hw_env; hw_run "$id"
HW_TERM=0 HB_EVERY=0 HB_LAST=0
mkdir -p "$P"; cp "$OVERLAY" "$P/approved"; cp "$RUN_JSON" "$P/run"
hw_write_approved start || exit 9
cp "$REC" "$P/record" || exit 9
real=$(jq -r .approved.sha "$RUN_JSON")
rnd() { RS=$(( (RS * 1103515245 + 12345) % 2147483648 )); RN=$(( (RS / 65536) % $1 )); }
sha_is() { jq --arg h "$1" '.approved.sha = $h' "$RUN_JSON" > "$P/t" && cat "$P/t" > "$RUN_JSON"; }
other() { printf '{"permissions": {"allow": ["Bash(%s)"]}}\n' "$LIVE" > "$OVERLAY"; }
edit() { if jq --arg r "Bash($LIVE)" "$1" "$OVERLAY" > "$P/t" 2>/dev/null && [[ -s "$P/t" ]]; then cat "$P/t" > "$OVERLAY"; else other; fi; }
size() { local n; n=$(wc -c 2>/dev/null < "$OVERLAY") || n=0; echo "${n:-0}"; }
OPS=(overwrite add-rule drop-rule delete one-byte newline cut forge forge-to-match restore replace-same unforge)
op() {
  local n b
  case "$1" in
    overwrite) other ;;
    add-rule) edit '.permissions.allow += [$r]' ;;
    drop-rule) edit 'del(.permissions.allow[0])' ;;
    delete) rm -f "$OVERLAY" ;;
    one-byte)
      n=$(size); if (( n == 0 )); then other; return; fi
      rnd "$n"; n=$RN; b=$(dd if="$OVERLAY" bs=1 skip="$n" count=1 2>/dev/null); if [[ "$b" == X ]]; then b=Y; else b=X; fi
      printf '%s' "$b" | dd of="$OVERLAY" bs=1 seek="$n" conv=notrunc 2>/dev/null ;;
    newline) echo >> "$OVERLAY" ;;
    cut) n=$(size); if (( n == 0 )); then other; return; fi; rnd "$n"; head -c "$RN" "$OVERLAY" > "$P/t"; cat "$P/t" > "$OVERLAY" ;;
    forge) rnd 30000; sha_is "$(printf '%s' "$RN" | sha256sum | cut -d' ' -f1)" ;;
    forge-to-match) if [[ -f "$OVERLAY" ]]; then sha_is "$(hw_approval_hash)"; fi ;;  # what would pass hw_check_approved
    restore) cat "$P/approved" > "$OVERLAY" ;;
    replace-same) cp "$P/approved" "$P/t"; mv "$P/t" "$OVERLAY" ;;
    unforge) sha_is "$real" ;;
  esac
}
for (( c = 1; c <= cases; c++ )); do
  rm -f "$STUB_DIR"/call-* "$HW_DIR/stop"; cat "$P/approved" > "$OVERLAY"; cat "$P/run" > "$RUN_JSON"; : > "$HW_DIR/stream-$RUN.jsonl"
  rnd 5; len=$((RN + 1)); ops=()
  for (( k = 0; k < len; k++ )); do rnd "${#OPS[@]}"; ops+=("${OPS[RN]}"); done
  rnd 100; if (( RN < 15 )); then ops+=(restore unforge); elif (( RN < 30 )); then ops+=(unforge replace-same); fi
  for o in "${ops[@]}"; do op "$o"; done
  want=stop; if cmp -s "$P/approved" "$OVERLAY" && [[ "$(jq -r .approved.sha "$RUN_JSON")" == "$real" ]]; then want=go; fi
  ( hw_segment "/hawthorne run $RUN" ) > "$P/out" 2>&1
  n=$(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l); why=""; s="$STUB_DIR/call-1"
  stopped=$(jq -r '.stop_reason // "nothing"' "$RUN_JSON"); detail=$(jq -r '.stop_detail // ""' "$RUN_JSON")
  if [[ "$want" == go ]]; then
    if (( n != 1 )); then why+="$n sessions, not 1; "
    else
      [[ "$(cat "$s.path")" == "$COPY" ]] || why+="--settings $(cat "$s.path"); "
      cmp -s "$s.settings" "$P/approved" || why+="the session's settings aren't the approved bytes; "
      [[ "$(cat "$s.approved")" == "$COPY" ]] || why+="HAWTHORNE_APPROVED $(cat "$s.approved"); "
      grep -q '"behavior":"allow"' "$s.in" || why+="the gate denied an approved command; "
      grep -q '"behavior":"deny"' "$s.live" || why+="the gate didn't deny a command only the live overlay allows; "
    fi
    [[ "$stopped" == nothing ]] || why+="it stopped as $stopped ($detail); "
  else
    (( n == 0 )) || why+="a session started; "
    [[ "$stopped" == other ]] || why+="stop_reason $stopped; "
    [[ -n "$detail" ]] || why+="no stop_detail; "
  fi
  cmp -s "$COPY" "$P/approved" && cmp -s "$REC" "$P/record" || why+="the copy or its record changed; "
  [[ -z "$why" ]] || why+="output: $(tr '\n\t' '  ' < "$P/out" | cut -c1-200)"
  printf '%s\t%s\t%s\t%s\n' "$c" "$want" "${why:-ok}" "${ops[*]}"
done
echo "done $((c - 1))"
EOF
chmod +x "$WORK/driver"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
has_text() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted: $2)"; fi; }
same() { if cmp -s "$2" "$3"; then ok; else out=$(diff "$2" "$3" 2>&1 | head -n 20); bad "$1"; fi; }
rjq() { jq "$@" "$RJ"; }
approval_hash() {  # approval_hash <overlay> <run file>: the core's own hash of the two
  bash -c 'set -uo pipefail; CORE_HOME=$1
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/hawthorne/overlay.sh"
    OVERLAY=$2 RUN_JSON=$3; hw_approval_hash' _ "$CORE" "$1" "$2" 2>&1
}
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' '; }
of() { cat "$STUB_DIR/call-$1.$2" 2>/dev/null || echo "(no session $1)"; }  # of <session> <what it recorded>
plan() { printf '%s\n' "$2" > "$STUB_DIR/plan-$1"; }  # plan <session> <code>: it ends its turn with work left
wait_finished() {  # the run file says so: a run stopped before its first session is over before start has looked
  local i
  for (( i = 0; i < 600; i++ )); do
    [[ ! -f "$HWD/pid" && "$(rjq -r '.finished_at // ""' 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 20 "$HWD"/supervise-*.log "$STUB_DIR/tmux.log" 2>/dev/null); bad "the run never finished"; return 1
}
fresh() {  # back to the run as it was approved, never started, with no copy and no sessions
  rm -rf "$HWD"; cp -a "$WORK/$M-approved-run" "$HWD"; rm -rf "$APPROVED"; rm -f "$STUB_DIR"/*
}
started() {  # started <label> [<VAR=value>...]: start, and the run to its end
  local L=$1; shift
  run env "$@" "$HW" start "$ID"
  [[ -f "$STUB_DIR/at-launch" ]] || code "$L: start" 0  # a run stopped before its first session may be over too soon for start
  wait_finished
}
on_copy() {  # on_copy <label> <session> <prompt>: R10 and R13
  local L="$1, session $2"
  eq "$L: --settings is the approved copy" "$(of "$2" path)" "$COPY"
  eq "$L: and only once" "$(grep -cxF -- "--settings" "$STUB_DIR/call-$2.argv" 2>/dev/null)" 1
  eq "$L: no argument is the live overlay" "$(grep -cF -- "$OV" "$STUB_DIR/call-$2.argv" 2>/dev/null)" 0
  eq "$L: HAWTHORNE_APPROVED is the approved copy" "$(of "$2" approved)" "$COPY"
  eq "pinned: $L: the run id is still there" "$(of "$2" run)" "$ID"
  eq "pinned: $L: and the prompt is still last" "$(of "$2" argv | tail -n 1)" "/hawthorne $3 $ID"
  [[ -f "$STUB_DIR/call-$2.settings" ]] || : > "$STUB_DIR/call-$2.settings"
  same "$L: it runs under the approved bytes" "$STUB_DIR/call-$2.settings" "$WORK/$M-good.json"
}
stops() {  # stops <label> <sessions there should have been> <what stop_detail names>: R12
  local L=$1 detail
  eq "$L: no session after that" "$(calls)" "$2"
  eq "$L: stop_reason" "$(rjq -r .stop_reason)" other
  detail=$(rjq -r '.stop_detail // ""'); out=$detail
  has_text "$L: stop_detail names what failed" "$3"
  out=$(sed -n '/stopped: /p' "$HWD/report-$ID.md" 2>&1 | head -n 1)
  has_text "$L: the report shows it, with the detail" "stopped: other** (${detail:0:20}"
  [[ -n "$detail" ]] || bad "$L: there is a detail to show"
}
gate() {  # gate <command> [<VAR=value>...]: the gate's answer in $out, as Claude Code would ask, from the checkout
  local c=$1; shift
  out=$(jq -cn --arg c "$c" --arg d "$ROOT" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | env "$@" timeout 20 "$GATE" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ gate %s  (%s)\n%s\n' "$c" "$*" "$out"; fi
  return 0
}
allowed() { if jq -es 'length == 1 and .[0].hookSpecificOutput.decision.behavior == "allow"' >/dev/null 2>&1 <<<"$out"; then ok; else bad "$1: approved"; fi; }
denied() {  # denied <label> <what the reason says, an ERE>
  local why
  why=$(jq -ers 'select(length == 1) | .[0].hookSpecificOutput | select(.hookEventName == "PermissionRequest") | .decision
    | select(.behavior == "deny") | .message | select(type == "string" and length > 0)' 2>/dev/null <<<"$out") || { bad "$1: denied, with a reason"; return; }
  ok; out=$why; has "$1: the reason says what's wrong" "$2"
}
guard() {  # guard <command>: the run guard's exit in $rc, with the environment a lead session's hooks have
  out=$(jq -cn --arg c "$1" --arg d "$ROOT" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | env HAWTHORNE_APPROVED="$COPY" "$GUARD" 2>&1); rc=$?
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
  spec docs/specs acspec ""
  git add .kit docs; git commit -qm "spec acspec"
}
make_workspace() {  # two repos under src/, the run's state at the workspace root
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs acspec " in pkga"
}
prep() {  # an approved run in $ROOT; sets HWD, OV, ID, RJ, COPY and REC, and the overlays the cases use
  HWD="$ROOT/.agent/hawthorne" OV="$ROOT/.agent/hawthorne/settings.json"
  hw preflight acspec; code "fixture ($M): preflight" 0
  run env HAWTHORNE_NOW="$NOW" "$HW" init acspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "fixture ($M): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  hw dry-run; code "fixture ($M): dry run" 0
  hw overlay "$ID" --add "$IN"; code "fixture ($M): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M): approve" 0
  DIR="$APPROVED/$(printf '%s' "$ROOT" | sha256sum | cut -c1-16)/$ID"; COPY="$DIR/settings.json" REC="$DIR/record.json"
  cp "$OV" "$WORK/$M-good.json"; jq --arg r "Bash($LIVE)" '.permissions.allow += [$r]' "$OV" > "$WORK/$M-evil.json"
  EVIL_SHA=$(approval_hash "$WORK/$M-evil.json" "$RJ") GOOD="$WORK/$M-good.json" EVIL="$WORK/$M-evil.json"
  export OV RJ COPY REC EVIL_SHA GOOD EVIL
  cp -a "$HWD" "$WORK/$M-approved-run"
}

# What a session, or something outside the run, does to the files (R11). Each is one line of shell.
LIVE_CHANGED='cat "$EVIL" > "$OV"'
COPY_CHANGED='cat "$EVIL" > "$COPY"'
COPY_GONE='rm -f "$COPY"'
FORGED='jq --arg h "$EVIL_SHA" ".approved.sha = \$h" "$RJ" > "$STUB_DIR/t" && cat "$STUB_DIR/t" > "$RJ"'

gate_suite() {  # R14, on the copy and run the first start left behind
  local g="$WORK/$M-gate" d L bad_copy="HAWTHORNE_APPROVED|approved (copy|overlay)" before
  mkdir -p "$g/a dir" "$g/dir"; cat "$EVIL" > "$OV"

  # ==== Set to a file the gate can use: that file, and nothing of the live overlay ====================================
  gate "$IN" "HAWTHORNE_APPROVED=$COPY"; allowed "R14 ($M): a command on the copy's allow list"
  gate "$LIVE" "HAWTHORNE_APPROVED=$COPY"; denied "R14 ($M): a command only the live overlay allows" "allow list"
  out=$(tail -n 1 "$HWD/gate.log" 2>&1); has "R14 ($M): the answer is in the run's own log" "deny.*$LIVE"
  jq '.permissions.allow = []' "$GOOD" > "$OV"
  gate "$IN" "HAWTHORNE_APPROVED=$COPY"; allowed "R14 ($M): a command the live overlay lacks"
  gate "$IN"; denied "pinned ($M): unset, the live overlay decides" "allow list"
  rm -f "$OV"
  gate "$IN" "HAWTHORNE_APPROVED=$COPY"; allowed "R14 ($M): with no live overlay at all"
  gate "$IN"; denied "pinned ($M): unset, with no live overlay" 'no overlay at'
  printf '{' > "$OV"
  gate "$IN" "HAWTHORNE_APPROVED=$COPY"; allowed "R14 ($M): with a live overlay that isn't JSON"
  cat "$EVIL" > "$OV"
  gate "$IN"; allowed "pinned ($M): unset, a command on the live overlay's list"
  gate "$LIVE"; allowed "pinned ($M): unset, another"
  gate "check-neither one"; denied "pinned ($M): unset, a command on no list" "allow list"
  cp "$GOOD" "$g/a dir/ok.json"
  gate "$IN" "HAWTHORNE_APPROVED=$g/a dir/ok.json"; allowed "R14 ($M): a path with a space in it"
  eq "R14 ($M): nothing is written beside the copy" "$(find "$DIR" -mindepth 1 | sed 's|.*/||' | LC_ALL=C sort | paste -sd' ')" "record.json settings.json"

  # ==== Set to anything else: no request is approved, the live overlay's own list included ============================
  # $IN is on the live list and, wherever there's anything to read, on the broken file's too.
  before=$(wc -l < "$HWD/gate.log")
  gate "$IN" "HAWTHORNE_APPROVED="; denied "R14 ($M): set but empty" "$bad_copy"
  gate "$IN" "HAWTHORNE_APPROVED=$g/none.json"; denied "R14 ($M): a missing file" "$bad_copy"
  gate "$IN" "HAWTHORNE_APPROVED=$g/dir"; denied "R14 ($M): a directory" "$bad_copy"
  mkfifo "$g/fifo"
  gate "$IN" "HAWTHORNE_APPROVED=$g/fifo"; denied "R14 ($M): a pipe" "$bad_copy"
  cp "$GOOD" "$ROOT/.agent/rel.json"  # the gate runs in $ROOT, so both relative paths below lead to a good file
  gate "$IN" "HAWTHORNE_APPROVED=$ROOT/.agent/rel.json"; allowed "R14 ($M): the same file by its absolute path"
  gate "$IN" "HAWTHORNE_APPROVED=.agent/rel.json"; denied "R14 ($M): a relative path" "$bad_copy"
  gate "$IN" "HAWTHORNE_APPROVED=./.agent/rel.json"; denied "R14 ($M): a relative path with ./" "$bad_copy"
  rm -f "$ROOT/.agent/rel.json"
  cp "$GOOD" "$g/locked.json"; chmod 000 "$g/locked.json"
  if [[ -r "$g/locked.json" ]]; then echo "# skip: R14 ($M), an unreadable file: running as root, which can read it"
  else gate "$IN" "HAWTHORNE_APPROVED=$g/locked.json"; denied "R14 ($M): an unreadable file" "$bad_copy"; fi
  chmod 600 "$g/locked.json"
  gate "$IN" "HAWTHORNE_APPROVED=$g/locked.json"; allowed "R14 ($M): the same file, readable"

  : > "$g/empty.json"
  printf ' \n' > "$g/blank.json"
  printf 'not json\n' > "$g/text.json"
  { cat "$GOOD"; echo '{'; } > "$g/object-then-junk.json"
  cat "$GOOD" "$GOOD" > "$g/two-objects.json"
  head -c "$(( $(wc -c < "$GOOD") - 3 ))" "$GOOD" > "$g/cut-short.json"
  jq '[.]' "$GOOD" > "$g/array.json"
  jq '.permissions.allow' "$GOOD" > "$g/list.json"
  jq -c 'tojson' "$GOOD" > "$g/string.json"
  echo null > "$g/null.json"
  echo 1 > "$g/number.json"
  for d in "$g"/{empty,blank,text,object-then-junk,two-objects,cut-short,array,list,string,null,number}.json; do
    L=${d##*/}; L=${L%.json}
    gate "$IN" "HAWTHORNE_APPROVED=$d"; denied "R14 ($M): a file that isn't one JSON object: $L" "$bad_copy"
  done
  if (( $(wc -l < "$HWD/gate.log") > before )); then ok; else out=$(tail -n 3 "$HWD/gate.log"); bad "R14 ($M): those denials are in the run's log"; fi
  echo '{}' > "$g/no-list.json"
  gate "$IN" "HAWTHORNE_APPROVED=$g/no-list.json"; denied "R14 ($M): an object with no allow list" "."
  jq -c . "$GOOD" > "$g/compact.json"
  gate "$IN" "HAWTHORNE_APPROVED=$g/compact.json"; allowed "R14 ($M): one JSON object, written another way"
}

property() {  # property <seed>: R15
  local n want why ops shown=0 wrong=0 go=0 stop=0 done_line
  rm -f "$STUB_DIR"/*; rm -rf "$APPROVED"; rm -rf "$HWD"; cp -a "$WORK/$M-approved-run" "$HWD"
  # While it runs, the session widens the live overlay: the gate must still answer from the approved one.
  plan 1 'cat "$EVIL" > "$OV"; ask in "$IN"; ask live "$LIVE"'
  echo "# R15 ($M): seed $1, $CASES cases"
  HAWTHORNE_TICK=0.02 "$WORK/driver" "$CORE" "$ID" "$CASES" "$1" "$WORK/$M-prop" > "$WORK/$M-prop.out" 2>"$WORK/$M-prop.err"
  done_line=$(tail -n 1 "$WORK/$M-prop.out")
  while IFS=$'\t' read -r n want why ops; do
    [[ "$n" =~ ^[0-9]+$ ]] || continue
    CASES_RUN=$((CASES_RUN + 1)); if [[ "$want" == go ]]; then go=$((go + 1)); else stop=$((stop + 1)); fi
    if [[ "$why" == ok ]]; then ok; continue; fi
    wrong=$((wrong + 1)); fail=$((fail + 1))
    if (( shown < 5 )); then shown=$((shown + 1)); printf 'not ok - R15 (%s): seed %s, case %s, which must %s: %s\n    writes: %s\n' "$M" "$1" "$n" "$want" "$why" "$ops"; fi
  done < "$WORK/$M-prop.out"
  (( wrong <= shown )) || echo "# R15 ($M): and $((wrong - shown)) more failing cases"
  echo "# R15 ($M): $go cases went ahead or should have, $stop stopped or should have"
  eq "R15 ($M): every case ran" "$done_line" "done $CASES"
  [[ "$done_line" == "done $CASES" ]] || head -n 5 "$WORK/$M-prop.err"
  if (( go >= 10 && stop >= 10 )); then ok; else out="go $go, stop $stop"; bad "R15 ($M): the cases reach both ends"; fi
}

suite() {  # suite <mock> <make function> <seed>
  M=$1; local c
  KIT=$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER"); APPROVED="$HOME/.local/state/$KIT/hawthorne/approved"
  "$2"; prep

  # ==== R10, R13: nothing changed between sessions, so each one starts, on the copy ===================================
  # Session 1 widens the live overlay and puts it back, asking the gate in between; session 2 writes the same bytes anew.
  fresh
  plan 1 "$LIVE_CHANGED"'; ask in "$IN"; ask live "$LIVE"; cat "$GOOD" > "$OV"'
  plan 2 'cp "$GOOD" "$STUB_DIR/t" && mv "$STUB_DIR/t" "$OV"'
  started "R10 ($M): nothing changed" HAWTHORNE_APPROVED="$EVIL"
  if [[ -f "$COPY" && -f "$REC" ]]; then ok; else out=$(find "$APPROVED" 2>&1); bad "fixture ($M): start wrote the copy at $COPY"; fi
  eq "R11 ($M): nothing changed: every session starts" "$(calls)" 3
  eq "R11 ($M): nothing changed: the run ends as its lead asked" "$(rjq -r '"\(.stop_reason) \(.stop_detail)"')" "stopped null"
  on_copy "R10 ($M)" 1 run; on_copy "R10 ($M)" 2 resume; on_copy "R10 ($M)" 3 resume
  out=$(of 1 in); allowed "R13, R14 ($M): asked by a session's hook, a command on the approved list"
  out=$(of 1 live); denied "R13, R14 ($M): asked by a session's hook, a command only the live overlay allows" "allow list"
  gate_suite

  # ==== R11, R12: what the first session leaves changed stops the second ==============================================
  fresh; plan 1 "$LIVE_CHANGED"; started "R12 ($M), the live overlay changed"
  stops "R12 ($M), the live overlay changed" 1 "$OV"
  fresh; plan 1 'echo >> "$OV"'; started "R12 ($M), the live overlay, one newline more"
  stops "R12 ($M), the live overlay, one newline more" 1 "$OV"
  fresh; plan 1 'rm -f "$OV"'; started "R12 ($M), the live overlay deleted"
  stops "R12 ($M), the live overlay deleted" 1 "$OV"
  # Put right, the run goes on from there.
  cat "$GOOD" > "$OV"; rm -f "$STUB_DIR"/plan-*
  run "$HW" resume "$ID"; code "R12 ($M): resume, the live overlay put back" 0; wait_finished
  eq "R12 ($M): resume, put back: a session starts" "$(calls)" 2; on_copy "R10 ($M), resume" 2 resume
  eq "R12 ($M): resume, put back: the old stop is gone" "$(rjq -r '"\(.stop_reason) \(.stop_detail)"')" "stopped null"

  fresh; plan 1 "$COPY_CHANGED"; started "R12 ($M), the copy changed"
  stops "R12 ($M), the copy changed" 1 "$COPY"
  fresh; plan 1 "$COPY_CHANGED; $LIVE_CHANGED"; started "R12 ($M), the copy and the live overlay changed alike"
  stops "R12 ($M), the copy and the live overlay changed alike" 1 "$COPY"
  fresh; plan 1 "$COPY_GONE"; started "R12 ($M), the copy deleted"
  stops "R12 ($M), the copy deleted" 1 "$COPY"
  rm -f "$STUB_DIR"/plan-*
  run "$HW" resume "$ID"; code "R12 ($M): resume after the copy was deleted" 0; wait_finished
  eq "R12 ($M): resume writes a new copy, and a session starts" "$(calls)" 2; on_copy "R10 ($M), resume, a new copy" 2 resume
  fresh; plan 1 'rm -f "$REC"'; started "R12 ($M), the record deleted"
  stops "R12 ($M), the record deleted" 1 "$REC"

  fresh; plan 1 "$FORGED"; started "R12 ($M), a forged approval"
  stops "R12 ($M), a forged approval" 1 approval
  # What would pass start's own check: the overlay changed, and the hash of it recorded as approved.
  fresh; plan 1 "$LIVE_CHANGED; $FORGED"; started "R12 ($M), a changed overlay with a forged approval"
  eq "fixture ($M): the forged hash is the changed overlay's" "$(approval_hash "$OV" "$RJ")" "$(rjq -r .approved.sha)"
  stops "R12 ($M), a changed overlay with a forged approval" 1 approv

  # ==== R11, R12: and between the launch and the first session ========================================================
  for c in "the live overlay changed|$OV|$LIVE_CHANGED" "the copy changed|$COPY|$COPY_CHANGED" "the copy deleted|$COPY|$COPY_GONE" "a forged approval|approval|$FORGED"; do
    fresh; printf '%s\n' "${c#*|*|}" > "$STUB_DIR/at-launch"
    started "R12 ($M), before the first session, ${c%%|*}" HAWTHORNE_BACKEND=tmux
    c=${c%|"${c#*|*|}"}; stops "R12 ($M), before the first session, ${c%%|*}" 0 "${c#*|}"
  done
  fresh; started "R11 ($M), before the first session, nothing changed" HAWTHORNE_BACKEND=tmux
  eq "R11 ($M), before the first session, nothing changed: it starts" "$(calls)" 1; on_copy "R10 ($M), tmux" 1 run

  # ==== R16: the user's own commands stay refused overnight ===========================================================
  for c in approve start resume overlay; do
    guard "hawthorne $c $ID"; code "R16 ($M), pinned: the run guard refuses hawthorne $c" 2
    has "R16 ($M), pinned: hawthorne $c: and says why" "the user's own Hawthorne commands"
    gate "hawthorne $c $ID" "HAWTHORNE_APPROVED=$COPY"; denied "R16 ($M), pinned: the gate, hawthorne $c" "the user's own Hawthorne commands"
  done
  for c in "hawthorne next" "hawthorne status"; do guard "$c"; code "R16 ($M), pinned: the lead's own '$c' passes the guard" 0; done

  property "$3"
}

# ==== The runs, on both mock kits =====================================================================================
CASES_RUN=0
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
suite web make_web "$SEED"
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
suite workspace make_workspace "$((SEED + 1))"
if (( CASES_RUN >= 100 )); then ok; else out="$CASES_RUN cases"; bad "R15: at least 100 generated cases ran"; fi

cd "$CORE" || exit 2
finish
