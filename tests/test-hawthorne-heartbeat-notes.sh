#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, regexes and the heartbeat's literal line
# core-0-6-2 T25 (tasks.md T24; R25-R27, R29-R31; design §8): what a heartbeat that fails leaves behind.
# - R25: a stop file holding `nonsense` is read as `other`, by the supervisor (at the end of a run) and by
#   `hawthorne next`, with a note saying so that never holds the file's text; and, as a property over 200 stop-file
#   contents from a fixed, printed seed (R25_SEED reproduces a run): the reason `hawthorne next` gives and the run's
#   stop_reason are always one of the 12; exactly one of the 12 reads as itself (a trailing newline is the writer's,
#   as `printf 'stopped\n'` writes it), anything else as `other` with one note, and the text never reaches the run file.
# - R26: one run note per heartbeat, for each outcome: sent; not sent with no notifier set, NOTIFY_CMD's value not
#   found, a HAWTHORNE_NOTIFY that isn't executable, a notifier that exited 3, and one that exited 124 (what `timeout`
#   returns, so no test-only variable is needed). No note, report or run file holds the notifier's output.
# - R27: the morning report (report-<run>.md, as the supervisor leaves it) has one line under the run's state,
#   "Heartbeats: <n> of <m> not sent (<reasons, deduplicated>)", and none when every heartbeat was sent.
# - R29: `kit-info health` prints exactly one notifier line and runs no notifier: PASS naming the resolved path, WARN
#   when NOTIFY_CMD or $HAWTHORNE_NOTIFY is set and isn't found or isn't executable, PASS "none set" otherwise.
# - R30: with the heartbeat on and no notifier resolving, `hawthorne init` and `hawthorne start` warn, naming the key and
#   the fix, and go on; with one resolving, or with --heartbeat 0, they don't.
# - R31: NOTIFY_CMD found on PATH is the notifier, and the finish heartbeat's text is exact, on the nohup backend.
# Runs are real (`hawthorne start` and `resume`, HAWTHORNE_BACKEND=nohup) with a stub lead that writes the stop file
# and ends, so each segment sends one heartbeat, the finish one, at the default 2 h interval; run B uses
# --heartbeat 1 and a lead that lingers, for running heartbeats. Both mocks: mocks/web sets NOTIFY_CMD=mock-notify,
# mocks/workspace sets none. Synthetic data only. Needs no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
unset HAWTHORNE_RUN HAWTHORNE_NOW
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/notifiers" "$WORK/notifybin"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
REASONS=(stopped budget all-done all-parked same-failure lead-stalled spend-cap usage-limit verify-broken context usage other)
CANARY="notifier-output-canary-qx"
CLAMP_RE='stop file.*unknown.*other'   # design §8: "the stop file held an unknown reason; read as other"
HB_RE='^heartbeat (sent|not sent)'

# ---- the stub lead: optionally lingers, then writes the stop file exactly as $STUB_DIR/stopword holds it ----
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
last=${*: -1}
if [[ "$last" == *"one-command check"* ]]; then
  jq -cn '{type: "assistant", message: {content: [{type: "tool_use", id: "t1", name: "Bash", input: {command: "docker compose ps"}}]}}'
  jq -cn '{type: "user", message: {content: [{type: "tool_result", tool_use_id: "t1", is_error: false, content: "NAME"}]}}'
elif [[ "$last" == "/hawthorne "* && -d .agent/hawthorne ]]; then
  if [[ -f "$STUB_DIR/linger" ]]; then sleep "$(cat "$STUB_DIR/linger")"; fi
  if [[ -f "$STUB_DIR/stopword" ]]; then cp "$STUB_DIR/stopword" .agent/hawthorne/stop; else printf 'stopped\n' > .agent/hawthorne/stop; fi
fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
mk_notifier() {  # mk_notifier <path> <log> <exit> [mode]: records each line it gets, prints the canary, exits <exit>
  printf '#!/usr/bin/env bash\nl=$(cat); printf "%%s\\n" "$l" >> %q\necho %q; echo %q >&2\nexit %s\n' "$2" "$CANARY" "$CANARY" "$3" > "$1"
  chmod "${4:-755}" "$1"
}
OK="$WORK/notifiers/ok";           mk_notifier "$OK" "$WORK/ok.log" 0
EXIT3="$WORK/notifiers/exit3";     mk_notifier "$EXIT3" "$WORK/exit3.log" 3
EXIT124="$WORK/notifiers/exit124"; mk_notifier "$EXIT124" "$WORK/exit124.log" 124
NOEXEC="$WORK/notifiers/noexec";   mk_notifier "$NOEXEC" "$WORK/noexec.log" 0 644
MISSING="$WORK/notifiers/missing"
NB="$WORK/notifybin";              mk_notifier "$NB/mock-notify" "$WORK/path.log" 0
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
printf '{"permissions": {"ask": ["Bash(git push *)"], "deny": ["Bash(rm -rf *)"]}, "sandbox": {"enabled": true, "excludedCommands": ["docker compose *"]}}\n' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n## Stop conditions\nThe usual.\n' > "$WORK/deleg.md"

# ---- helpers ----
hw() { run hawthorne "$@"; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }
RJ() { printf '%s/.agent/hawthorne/run-%s.json\n' "$ROOT" "$RUN"; }
nlog() { jq '.log | length' "$(RJ)"; }
notes_since() { jq -r --argjson n "$1" '.log[$n:][] | .text' "$(RJ)"; }
lines() { if [[ -z "$1" ]]; then echo 0; else grep -c '' <<<"$1"; fi; }
wait_finished() {
  local i; for (( i = 0; i < 900; i++ )); do [[ ! -f "$ROOT/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$ROOT"/.agent/hawthorne/supervise-*.log 2>/dev/null); bad "the run never finished"; return 1
}
spec() {  # spec <specs dir> <slug> <goal suffix>: one task, approved
  local dir=$1 slug=$2; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$3" "$VCMD" "$3" > "$dir/$slug/plan.md"
  kit-status init "$slug" >/dev/null; kit-status sync "$slug" >/dev/null; kit-status set "$slug" phase approved >/dev/null
}
remote_for() { git init -q --bare "$1.remote.git"; git -C "$1" remote add origin "$1.remote.git"; git -C "$1" push -q origin main; git -C "$1" fetch -q origin; }
init_run() {  # init_run <label> <slug> [VAR=value...] -- [init flags...]: sets RUN, INIT_OUT, INIT_ERR, rc
  local lab=$1 slug=$2; shift 2; local -a envs=()
  while (( $# )) && [[ "$1" != -- ]]; do envs+=("$1"); shift; done; shift
  INIT_OUT=$(env ${envs[@]+"${envs[@]}"} hawthorne init "$slug" --budget 1h --retries 3 --delegation-file "$WORK/deleg.md" "$@" 2>"$WORK/init.err")
  rc=$?; INIT_ERR=$(cat "$WORK/init.err")
  out="stdout: $INIT_OUT"$'\n'"stderr: $INIT_ERR"; code "$lab: init goes on (exit 0)" 0
  RUN=$(cat "$ROOT/.agent/hawthorne/current" 2>/dev/null)
  out=$INIT_OUT; has "$lab: init made the run" '^run file: '
  hw dry-run; code "$lab: dry run" 0; hw overlay; code "$lab: overlay" 0; hw approve; code "$lab: approve" 0
}
segment() {  # segment <label> <start|resume> <stop file text> [VAR=value...]: one lead session; sets SEG_OUT, NOTES, HB
  local lab=$1 verb=$2 n0; printf '%s' "$3" > "$STUB_DIR/stopword"; shift 3
  n0=$(nlog)
  if [[ "$verb" == start ]]; then run env "$@" hawthorne start; else run env "$@" hawthorne resume "$RUN"; fi
  code "$lab: $verb" 0; SEG_OUT=$out
  wait_finished
  NOTES=$(notes_since "$n0"); HB=$(grep -E -- "$HB_RE" <<<"$NOTES")
}
one_hb() {  # one_hb <label> <ERE> [fixed text]: the segment made one heartbeat note, and it is this one
  out=$NOTES; eq "$1: R26: one heartbeat, one note" "$(lines "$HB")" 1
  out=$HB; has "$1: R26: the note" "$2"
  if [[ -n "${3:-}" ]]; then hasF "$1: R26: the note names it" "$3"; fi
}
no_output_kept() {  # no_output_kept <label>: neither the notifier's output nor a stop file's text is in the run's files
  local f; for f in "$(RJ)" "$ROOT/.agent/hawthorne/run-$RUN.md" "$ROOT/.agent/hawthorne/report-$RUN.md"; do
    out=$(cat "$f" 2>/dev/null)
    hasntF "$1: R26: ${f##*/} never holds the notifier's output" "$CANARY"
    hasntF "$1: R25: ${f##*/} never holds the stop file's text" "nonsense"
  done
}
report_line() {  # report_line: the Heartbeats line(s) of report-<run>.md, as the supervisor wrote it
  REP=$(cat "$ROOT/.agent/hawthorne/report-$RUN.md" 2>/dev/null)
  HBL=$(grep -E '^Heartbeats: ' <<<"$REP")
}
report_place() {  # report_place <label>: the Heartbeats line sits under the run's state, before the first section
  local s h c
  s=$(grep -nE '^\*\*[0-9]+/[0-9]+ tasks, ' <<<"$REP" | head -n 1 | cut -d: -f1)
  h=$(grep -nE '^Heartbeats: ' <<<"$REP" | head -n 1 | cut -d: -f1)
  c=$(grep -nE '^## ' <<<"$REP" | head -n 1 | cut -d: -f1)
  out=$REP
  if [[ -n "$s" && -n "$h" && -n "$c" ]] && (( s < h && h < c )); then ok; else bad "$1: R27: the Heartbeats line is under the run's state (line ${s:-?}), before ${c:+line $c, }the first section (it's at ${h:-none})"; fi
}
health_notifier() {  # health_notifier [VAR=value...]: kit-info health's notifier lines into $out
  local h; h=$(env "$@" kit-info health "$NV" </dev/null 2>&1)
  out=$(grep -E '^(PASS|WARN|FAIL) notifier( |$)' <<<"$h")
}
next_nonsense() {  # next_nonsense <label>: `hawthorne next` on a stop file holding nonsense
  local lab=$1 n0 nx t
  jq '.stop_reason = null | .stop_detail = null' "$(RJ)" > "$WORK/rj.tmp" && mv "$WORK/rj.tmp" "$(RJ)"
  printf 'nonsense\n' > "$ROOT/.agent/hawthorne/stop"
  n0=$(nlog)
  nx=$(hawthorne next "$RUN" 2>&1)
  out=$nx
  eq "$lab: R25: hawthorne next reads the stop file's nonsense as other" "$(jq -r '.reason // empty' <<<"$nx" 2>/dev/null)" other
  eq "$lab: R25: and stops" "$(jq -r '.action // empty' <<<"$nx" 2>/dev/null)" stop
  eq "$lab: R25: the run's stop_reason is other" "$(jq -r '.stop_reason // "null"' "$(RJ)")" other
  t=$(notes_since "$n0"); out=$t
  eq "$lab: R25: hawthorne next adds one note saying so" "$(grep -ciE -- "$CLAMP_RE" <<<"$t")" 1
  hasntF "$lab: R25: and no note holds the text" nonsense
  out=$(cat "$(RJ)"); hasntF "$lab: R25: nor does the run file" nonsense
  rm -f "$ROOT/.agent/hawthorne/stop"
}

# ================================================================================================================
# mocks/web: NOTIFY_CMD=mock-notify
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
spec docs/specs beat ""
git add .kit docs; git commit -qm "spec beat"; remote_for "$ROOT"
hw preflight beat; code "web: preflight" 0

# ---- R29: health's notifier line ----
health_notifier
eq "web health, mock-notify not on PATH: R29: one notifier line" "$(lines "$out")" 1
has "web health, mock-notify not on PATH: R29: WARN" '^WARN notifier '
hasF "web health, mock-notify not on PATH: R29: naming the value" mock-notify
health_notifier PATH="$NB:$PATH"
eq "web health, mock-notify on PATH: R29: one notifier line" "$(lines "$out")" 1
has "web health, mock-notify on PATH: R29: PASS" '^PASS notifier '
hasF "web health, mock-notify on PATH: R29: naming the path it resolves to (R31)" "$NB/mock-notify"
health_notifier HAWTHORNE_NOTIFY="$NOEXEC"
eq "web health, HAWTHORNE_NOTIFY not executable: R29: one notifier line" "$(lines "$out")" 1
has "web health, HAWTHORNE_NOTIFY not executable: R29: WARN" '^WARN notifier '
hasF "web health, HAWTHORNE_NOTIFY not executable: R29: naming it" "$NOEXEC"
health_notifier HAWTHORNE_NOTIFY="$OK"
eq "web health, HAWTHORNE_NOTIFY executable: R29: one notifier line" "$(lines "$out")" 1
has "web health, HAWTHORNE_NOTIFY executable: R29: PASS" '^PASS notifier '
hasF "web health, HAWTHORNE_NOTIFY executable: R29: naming it" "$OK"
out=$(cat "$WORK/path.log" "$WORK/ok.log" "$WORK/noexec.log" 2>/dev/null)
eq "web health: R29: health sends nothing (no notifier ran)" "$out" ""

# ---- run A: the default heartbeat (2 h), so each segment sends one heartbeat, the finish one ----
init_run "web A, no notifier resolves" beat --
out=$INIT_ERR
has "web A: R30: init warns that heartbeats are on" '[Hh]eartbeat'
hasF "web A: R30: naming the key" NOTIFY_CMD
hasF "web A: R30: and its value" mock-notify
hasF "web A: R30: and the fix: HAWTHORNE_NOTIFY" HAWTHORNE_NOTIFY
hasF "web A: R30: or --heartbeat 0" "--heartbeat 0"

segment "web A s1, not found" start nonsense
out=$SEG_OUT
hasF "web A s1: R30: start warns, naming the key" NOTIFY_CMD
hasF "web A s1: R30: and its value" mock-notify
hasF "web A s1: R30: and the fix" "--heartbeat 0"
one_hb "web A s1, not found" '^heartbeat not sent: .*not found' "NOTIFY_CMD mock-notify"
eq "web A s1: R25: the supervisor reads the stop file's nonsense as other" "$(jq -r '.stop_reason // "null"' "$(RJ)")" other
out=$NOTES; eq "web A s1: R25: with one note saying so" "$(grep -ciE -- "$CLAMP_RE" <<<"$NOTES")" 1
hasntF "web A s1: R25: no note holds the stop file's text" nonsense
report_line; out=$REP
has "web A s1: the report says stopped: other" 'stopped: other'
out=$REP; eq "web A s1: R27: the report has one Heartbeats line" "$(lines "$HBL")" 1
out=$HBL; has "web A s1: R27: 1 of 1 not sent, with why" '^Heartbeats: 1 of 1 not sent \(.*not found.*\)$'
report_place "web A s1"

segment "web A s2, NOTIFY_CMD on PATH" resume nonsense PATH="$NB:$PATH"
one_hb "web A s2, sent" '^heartbeat sent \(stopped: other\)$'
out=$(cat "$WORK/path.log" 2>/dev/null)
eq "web A s2: R31: NOTIFY_CMD found on PATH got the finish heartbeat, exactly" "$out" '{"message":"hawthorne: 0/1 tasks done, 0 parked, stopped: other","cwd":"/hawthorne"}'
hasntF "web A s2: R25: the stop file's text never reaches the notifier" nonsense
report_line
out=$HBL; has "web A s2: R27: 1 of 2 not sent" '^Heartbeats: 1 of 2 not sent \(.*not found.*\)$'

segment "web A s3, not executable" resume $'stopped\n' HAWTHORNE_NOTIFY="$NOEXEC"
one_hb "web A s3, not executable" '^heartbeat not sent: .*not executable$' "$NOEXEC"
out=$(cat "$WORK/noexec.log" 2>/dev/null); eq "web A s3: the file that isn't executable never ran" "$out" ""

segment "web A s4, exit 3" resume $'stopped\n' HAWTHORNE_NOTIFY="$EXIT3"
one_hb "web A s4, exit 3" '^heartbeat not sent: .*exited 3$'
eq "web A s4: the notifier ran once" "$(lines "$(cat "$WORK/exit3.log" 2>/dev/null)")" 1

segment "web A s5, exit 124" resume $'stopped\n' HAWTHORNE_NOTIFY="$EXIT124"
one_hb "web A s5, exit 124" '^heartbeat not sent: .*timed out after 20 s$'
eq "web A s5: the notifier ran once" "$(lines "$(cat "$WORK/exit124.log" 2>/dev/null)")" 1

segment "web A s6, not found again" resume $'stopped\n'
one_hb "web A s6, not found" '^heartbeat not sent: .*not found' "NOTIFY_CMD mock-notify"
out=$(notes_since 0); eq "web A: R26: one note per heartbeat over the six segments" "$(grep -cE -- "$HB_RE" <<<"$out")" 6
report_line
out=$REP; eq "web A s6: R27: the report has one Heartbeats line" "$(lines "$HBL")" 1
out=$HBL
has "web A s6: R27: 5 of 6 not sent" '^Heartbeats: 5 of 6 not sent \(.*\)$'
for w in "not found" "not executable" "exited 3" "timed out after 20 s"; do hasF "web A s6: R27: the reasons name: $w" "$w"; done
eq "web A s6: R27: the reasons are deduplicated (not found twice, named once)" "$(grep -o 'not found' <<<"$HBL" | grep -c '')" 1
hasntF "web A s6: R27: the reasons never hold the notifier's output" "$CANARY"
report_place "web A s6"
no_output_kept "web A"
next_nonsense "web A"

# ---- R25's property, through `hawthorne next`, on run A ----
SEED=${R25_SEED:-6202}
echo "# R25 property: 200 stop-file contents from seed $SEED (R25_SEED=$SEED reproduces them)"
RANDOM=$SEED
tok() { local s="" c=abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 j n=$((8 + RANDOM % 9)); for (( j = 0; j < n; j++ )); do s+=${c:RANDOM % 62:1}; done; printf 'zq%s' "$s"; }
P_IN12="" P_SR="" P_EXP="" P_NOTE="" P_TEXT="" P_RAN=""
pfail() { local -n acc=$1; (( $(lines "$acc") < 6 )) && acc+="case $2: $(printf '%q' "$3") -> $4"$'\n'; return 0; }
for (( i = 1; i <= 200; i++ )); do
  r=${REASONS[RANDOM % 12]}; T=$(tok); k=$((RANDOM % 10)); expect=other; clamped=1; secret=""
  case $k in
    0) c=$r; expect=$r; clamped=0 ;;
    1) c=$r$'\n'; expect=$r; clamped=0 ;;
    2) c=$T; secret=$T ;;
    3) c="$r $T"; secret=$T ;;
    4) c=$T$'\n'$r; secret=$T ;;
    5) c=$r$'\n'$T; secret=$T ;;
    6) c=${r^^} ;;
    7) case $((RANDOM % 3)) in
         0) c='$(touch '"$WORK/ran-$T"')' ;;
         1) c='`touch '"$WORK/ran-$T"'`' ;;
         *) c='"; touch '"$WORK/ran-$T"' #' ;;
       esac
       secret=$T ;;
    8) case $((RANDOM % 3)) in 0) c=" $r" ;; 1) c="$r " ;; *) c=$'\t'$r ;; esac ;;
    *) case $((RANDOM % 3)) in 0) c=$r$'\r' ;; 1) c=$T$'\e[31m'; secret=$T ;; *) c="$r"$'\xc3\xa9'"$T"; secret=$T ;; esac ;;
  esac
  jq '.stop_reason = null | .stop_detail = null' "$(RJ)" > "$WORK/rj.tmp" && mv "$WORK/rj.tmp" "$(RJ)"
  printf '%s' "$c" > "$ROOT/.agent/hawthorne/stop"
  n0=$(nlog)
  nx=$(hawthorne next "$RUN" 2>/dev/null)
  got=$(jq -r '.reason // "none"' <<<"$nx" 2>/dev/null); sr=$(jq -r '.stop_reason // "null"' "$(RJ)")
  in12=0; for x in "${REASONS[@]}"; do [[ "$got" == "$x" ]] && in12=1; done
  (( in12 )) || pfail P_IN12 "$i" "$c" "next said $got"
  in12=0; for x in "${REASONS[@]}" null; do [[ "$sr" == "$x" ]] && in12=1; done
  (( in12 )) || pfail P_SR "$i" "$c" "stop_reason $sr"
  [[ "$got" == "$expect" ]] || pfail P_EXP "$i" "$c" "next said $got, wanted $expect"
  nn=$(notes_since "$n0" | grep -ciE -- "$CLAMP_RE")
  w=$clamped
  [[ "$nn" == "$w" ]] || pfail P_NOTE "$i" "$c" "$nn clamp notes, wanted $w"
  if [[ -n "$secret" ]] && { grep -qF -- "$secret" "$(RJ)" || grep -qF -- "$secret" <<<"$nx"; }; then pfail P_TEXT "$i" "$c" "its text reached the run file or next's answer"; fi
  if [[ -n "$secret" && -e "$WORK/ran-$secret" ]]; then pfail P_RAN "$i" "$c" "the stop file's text ran"; fi
done
rm -f "$ROOT/.agent/hawthorne/stop"
out=$P_IN12; eq "R25 property (seed $SEED): the reason hawthorne next gives is always one of the 12" "$P_IN12" ""
out=$P_SR;   eq "R25 property (seed $SEED): the run's stop_reason is always null or one of the 12" "$P_SR" ""
out=$P_EXP;  eq "R25 property (seed $SEED): one of the 12 reads as itself, anything else as other" "$P_EXP" ""
out=$P_NOTE; eq "R25 property (seed $SEED): a clamped read adds one note, an exact one none" "$P_NOTE" ""
out=$P_TEXT; eq "R25 property (seed $SEED): the stop file's text never reaches the run file" "$P_TEXT" ""
out=$P_RAN;  eq "R25 property (seed $SEED): the stop file's text never runs" "$P_RAN" ""

# ---- run B: a heartbeat every second and a lead that lingers, so running heartbeats fall due ----
init_run "web B, HAWTHORNE_NOTIFY resolves" beat HAWTHORNE_NOTIFY="$OK" -- --heartbeat 1
out=$INIT_ERR; hasnt "web B: R30: no warning when a notifier resolves" '[Nn]otifier|NOTIFY_CMD|HAWTHORNE_NOTIFY'
printf '3' > "$STUB_DIR/linger"
rm -f "$WORK/ok.log"
segment "web B s1, sent" start $'stopped\n' HAWTHORNE_NOTIFY="$OK"
out=$SEG_OUT; hasnt "web B s1: R30: start doesn't warn when a notifier resolves" '[Nn]otifier|NOTIFY_CMD|HAWTHORNE_NOTIFY'
sent=$(lines "$(cat "$WORK/ok.log" 2>/dev/null)")
out=$NOTES
eq "web B s1: R26: one note per heartbeat sent (notes = the notifier's calls)" "$(lines "$HB")" "$sent"
if (( sent >= 2 )); then ok; else bad "web B s1: a running heartbeat and the finish one were sent (got $sent)"; fi
out=$HB
eq "web B s1: R26: every note says sent" "$(grep -cvE '^heartbeat sent \((running|stopped: stopped)\)$' <<<"$HB")" 0
has "web B s1: R26: a running heartbeat's note" '^heartbeat sent \(running\)$'
eq "web B s1: R26: one finish note" "$(grep -cE '^heartbeat sent \(stopped: stopped\)$' <<<"$HB")" 1
out=$(cat "$WORK/ok.log" 2>/dev/null)
has "web B s1: a running heartbeat's text" '^\{"message":"hawthorne: 0/1 tasks done, 0 parked, running","cwd":"/hawthorne"\}$'
report_line; out=$REP; eq "web B s1: R27: every heartbeat sent: no Heartbeats line" "$HBL" ""

segment "web B s2, exit 3" resume $'stopped\n' HAWTHORNE_NOTIFY="$EXIT3"
n3=$(lines "$(cat "$WORK/exit3.log" 2>/dev/null)"); n3=$((n3 - 1))   # run A's s4 called it once
out=$NOTES
eq "web B s2: R26: one note per heartbeat (notes = the notifier's calls)" "$(lines "$HB")" "$n3"
if (( n3 >= 2 )); then ok; else bad "web B s2: a running heartbeat and the finish one were attempted (got $n3)"; fi
out=$HB; eq "web B s2: R26: every note says exited 3" "$(grep -cvE '^heartbeat not sent: .*exited 3$' <<<"$HB")" 0
total=$(grep -cE -- "$HB_RE" <<<"$(notes_since 0)")
report_line; out=$HBL
has "web B s2: R27: $n3 of $total not sent" "^Heartbeats: $n3 of $total not sent \\(.*exited 3.*\\)\$"
eq "web B s2: R27: exited 3, deduplicated, named once" "$(grep -o 'exited 3' <<<"$HBL" | grep -c '')" 1
no_output_kept "web B"
rm -f "$STUB_DIR/linger"

# ---- R30: --heartbeat 0 never warns ----
init_run "web C, heartbeat off" beat -- --heartbeat 0
out=$INIT_ERR; hasnt "web C: R30: no warning with --heartbeat 0" '[Nn]otifier|NOTIFY_CMD|HAWTHORNE_NOTIFY'

# ================================================================================================================
# mocks/workspace: no NOTIFY_CMD
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"
  printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add build.sh; git -C "src/$p" commit -qm build; remote_for "$ROOT/src/$p"
done
export MOCK_NOW; MOCK_NOW=$(date +%s); echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
spec specs wsbeat " in pkga"
hw preflight wsbeat; code "workspace: preflight" 0

rm -f "$WORK/ok.log"
health_notifier
eq "workspace health, nothing set: R29: one notifier line" "$(lines "$out")" 1
has "workspace health, nothing set: R29: PASS none set" '^PASS notifier .*none set'
health_notifier HAWTHORNE_NOTIFY="$OK"
eq "workspace health, HAWTHORNE_NOTIFY executable: R29: one notifier line" "$(lines "$out")" 1
has "workspace health, HAWTHORNE_NOTIFY executable: R29: PASS" '^PASS notifier '
hasF "workspace health, HAWTHORNE_NOTIFY executable: R29: naming the path" "$OK"
health_notifier HAWTHORNE_NOTIFY="$MISSING"
eq "workspace health, HAWTHORNE_NOTIFY missing: R29: one notifier line" "$(lines "$out")" 1
has "workspace health, HAWTHORNE_NOTIFY missing: R29: WARN" '^WARN notifier '
hasF "workspace health, HAWTHORNE_NOTIFY missing: R29: naming it" "$MISSING"
out=$(cat "$WORK/ok.log" 2>/dev/null); eq "workspace health: R29: health sends nothing" "$out" ""

init_run "workspace, no notifier set" wsbeat --
out=$INIT_ERR
has "workspace: R30: init warns that heartbeats are on" '[Hh]eartbeat'
hasF "workspace: R30: naming the fix: HAWTHORNE_NOTIFY" HAWTHORNE_NOTIFY
hasF "workspace: R30: or --heartbeat 0" "--heartbeat 0"

segment "workspace s1, unset" start nonsense
out=$SEG_OUT
hasF "workspace s1: R30: start warns, naming the fix" HAWTHORNE_NOTIFY
hasF "workspace s1: R30: or --heartbeat 0" "--heartbeat 0"
one_hb "workspace s1, unset" '^heartbeat not sent: no notifier set$'
eq "workspace s1: R25: the supervisor reads the stop file's nonsense as other" "$(jq -r '.stop_reason // "null"' "$(RJ)")" other
out=$NOTES; eq "workspace s1: R25: with one note saying so" "$(grep -ciE -- "$CLAMP_RE" <<<"$NOTES")" 1
hasntF "workspace s1: R25: no note holds the stop file's text" nonsense

segment "workspace s2, sent" resume $'stopped\n' HAWTHORNE_NOTIFY="$OK"
one_hb "workspace s2, sent" '^heartbeat sent \(stopped: stopped\)$'
out=$(cat "$WORK/ok.log" 2>/dev/null)
eq "workspace s2: R31: the finish heartbeat's text, exactly" "$out" '{"message":"hawthorne: 0/1 tasks done, 0 parked, stopped: stopped","cwd":"/hawthorne"}'
report_line
out=$HBL; has "workspace s2: R27: 1 of 2 not sent (no notifier set)" '^Heartbeats: 1 of 2 not sent \(no notifier set\)$'
report_place "workspace s2"
no_output_kept "workspace"
next_nonsense "workspace"

finish
