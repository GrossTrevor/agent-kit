# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, LOGDIR, VERBOSE are set by the driver; LAST_LOG is read by the modes
# The agent-verify runner: output, steps, the skip list and the summary (R2, R3, R8a, R12). Sourced; reads no config
# at source time, so it can be sourced after MODE and LOGDIR are set and before the config is loaded.
#   step <kind> <label> <cmd> [args...]   runs one step, output to .agent/logs/<mode>-<NN>-<label>.log; a kind that
#                                         the skip list names returns 0 without running. Kinds: install typecheck
#                                         lint test property build mutation e2e extra.
#   finish                                the summary line; exits 0 (a failing step already exited 1)
c_ok=$'\033[1;32m'; c_bad=$'\033[1;31m'; c_dim=$'\033[2m'; c_warn=$'\033[1;33m'; c_off=$'\033[0m'
STEPS=0; IN_STEP=0; LAST_LOG=""; UNTESTED_PACKAGES=0; UNTESTED_FILES=0
AV_STAMP_FP=""; export -n AV_STAMP_FP  # reserved (AV_*): cleared here so nothing inherited or set by a tree file prints
AV_MAY_MISS=0; AV_NOT_INSTALLED=0; export -n AV_MAY_MISS AV_NOT_INSTALLED  # R14: only a module's plan sets them
WARN_FILE="$LOGDIR/$MODE-warnings.txt"; : > "$WARN_FILE"
# R14 (core-0-8-0-review): a result file from an earlier run is gone before the first step; never -r, never a directory
AV_STEPS_TSV="$LOGDIR/.$MODE-steps.tsv"; AV_RESULT_FILE="$LOGDIR/$MODE-result.json"; AV_RESULT_WARNED=0; AV_REC_FAILED=0
rm -f "$AV_RESULT_FILE" "$AV_STEPS_TSV" 2>/dev/null

note() { printf '%s· %s%s\n' "$c_dim" "$*" "$c_off"; }
warn() {  # inside a step, warnings are collected and repeated in the summary
  if (( IN_STEP )); then echo "$*" >> "$WARN_FILE"; echo "WARN: $*"
  else echo "$*" >> "$WARN_FILE"; printf '%s! %s%s\n' "$c_warn" "$*" "$c_off"; fi
}
flush_warnings() {
  [[ -s "$WARN_FILE" ]] || { rm -f "$WARN_FILE"; return 0; }
  printf '%swarnings:%s\n' "$c_warn" "$c_off"
  awk '!seen[$0]++' "$WARN_FILE" | while IFS= read -r w; do printf '%s  ! %s%s\n' "$c_warn" "$w" "$c_off"; done
}
av_json() {  # av_json <text>: the text as the inside of a JSON string, in AV_JSON (no subshell, no jq; every control character below 0x20 escaped, R17)
  local t=$1 i h c
  t=${t//\\/\\\\}; t=${t//\"/\\\"}; t=${t//$'\t'/\\t}; t=${t//$'\n'/\\n}; t=${t//$'\r'/\\r}
  if [[ $t == *[[:cntrl:]]* ]]; then
    for (( i = 1; i < 32; i++ )); do
      printf -v h '%02x' "$i"; printf -v c '%b' "\\x$h"
      t=${t//"$c"/\\u00$h}
    done
  fi
  AV_JSON=$t
}
av_rec() {  # av_rec <label> <kind> <ok|fail|skipped> [<log>]: one JSON line a step for the result file
  local l k s g
  av_json "$1"; l=$AV_JSON; av_json "$2"; k=$AV_JSON; av_json "$3"; s=$AV_JSON; av_json "${4:-}"; g=$AV_JSON
  { printf '{"label":"%s","kind":"%s","status":"%s","log":"%s"}\n' "$l" "$k" "$s" "$g" >> "$AV_STEPS_TSV"; } 2>/dev/null ||
    AV_REC_FAILED=1
}
av_result() {  # av_result pass|fail "<line>": the verify result file (design §5); never changes output or exit status
  local verdict=$1 line=$2 root tmp="" esc=$'\033'
  [[ "$MODE" == diff || "$MODE" == paths ]] && return 0
  line=$(printf '%s' "$line" | sed "s/$esc\[[0-9;]*m//g"); line=${line%%  logs: *}; line=${line//[[:cntrl:]]/ }  # R18: one line, control characters as spaces
  root=${LOGDIR%/.agent/logs}
  if (( AV_REC_FAILED == 0 )) && [[ ! -d "$AV_RESULT_FILE" ]] && tmp=$(mktemp "$LOGDIR/.$MODE-result.XXXXXX" 2>/dev/null) &&
    { if [[ -f "$AV_STEPS_TSV" ]]; then cat "$AV_STEPS_TSV"; fi; } | jq -n --arg v "$verdict" --arg s "$line" \
      --arg m "$MODE" --arg r "${AV_REPO_LABEL:-}" --arg root "$root" '
      {schema: "agent-kit-result/1", kind: "verify", verdict: $v, summary: $s,
       subject: ({mode: $m} + (if $r == "" then {} else {repo: $r} end)), findings: [],
       steps: [inputs | {label, kind, status}
         + (if .log == "" then {} else {log: (.log | ltrimstr($root + "/"))} end)]}' > "$tmp" 2>/dev/null &&
    mv -T "$tmp" "$AV_RESULT_FILE" 2>/dev/null; then return 0; fi
  [[ -z "$tmp" ]] || rm -f "$tmp" 2>/dev/null
  if (( AV_RESULT_WARNED == 0 )); then AV_RESULT_WARNED=1; echo "agent-verify: could not write $AV_RESULT_FILE" >&2; fi
  return 0
}
fail_now() { flush_warnings; av_result fail "VERIFY $MODE: FAIL — $*"; printf '%sVERIFY %s: FAIL — %s%s\n' "$c_bad" "$MODE" "$*" "$c_off"; exit 1; }
finish() {
  local pk=${UNTESTED_PACKAGES:-0} fl=${UNTESTED_FILES:-0} u="" clause=""
  flush_warnings
  if [[ "$MODE" == diff ]]; then
    printf '%sVERIFY diff: report written%s (%s)\n' "$c_ok" "$c_off" "${REPORT_REL:-.agent/change-report.md}"; exit 0
  fi
  # The attention seam: in full, each AV_ATTENTION_HOOKS function's lines come before the summary (diff.sh)
  if [[ "$MODE" == full ]] && declare -F diff_hooks >/dev/null; then diff_hooks; fi
  # then each module's attention lines from this run (av_full_attention, diff.sh)
  if [[ "$MODE" == full && -s "$AV_ATTN_FULL" ]]; then cat "$AV_ATTN_FULL"; fi
  (( pk > 0 )) && u="$pk packages"
  (( fl > 0 )) && u="${u:+$u, }$fl files"
  [[ -z "${AV_STAMP_FP:-}" ]] || printf 'fingerprint: %s\n' "$AV_STAMP_FP"
  if (( STEPS == 0 )) && [[ -z "$u" ]]; then
    av_result pass "VERIFY $MODE: PASS (nothing to check)"
    printf '%sVERIFY %s: PASS (nothing to check)%s\n' "$c_ok" "$MODE" "$c_off"; exit 0
  fi
  [[ -z "$u" ]] || clause="; untested: $u"
  (( AV_NOT_INSTALLED > 0 )) && clause+="; $AV_NOT_INSTALLED step(s) skipped: not installed"
  av_result pass "VERIFY $MODE: PASS ($STEPS steps$clause)"
  printf '%sVERIFY %s: PASS (%d steps%s)%s  logs: %s\n' "$c_ok" "$MODE" "$STEPS" "$clause" "$c_off" "$LOGDIR"
  exit 0
}

SKIP_WARNED=" "
skipped() {  # skipped <name>: the config's skip list, or AGENT_VERIFY_SKIP, names it; warns once per name
  local s=" ${SKIP:-} ${AGENT_VERIFY_SKIP:-} "
  [[ "$s" == *" $1 "* ]] || return 1
  [[ "$SKIP_WARNED" == *" $1 "* ]] || { SKIP_WARNED+="$1 "; warn "SKIPPED BY CONFIG: $1"; }
  return 0
}
step_skip_name() {  # step_skip_name <kind>: the name a kind answers to, or nothing
  case "$1" in lint) echo lint ;; test|property) echo test ;; build) echo build ;; mutation) echo mutation ;; esac
}
step() {  # step <kind> "<label>" cmd args... — output to a log; on failure show the tail and stop
  local kind=$1 label=$2 sk; shift 2
  sk=$(step_skip_name "$kind")
  if [[ -n "$sk" ]] && skipped "$sk"; then av_rec "$label" "$kind" skipped; return 0; fi
  STEPS=$((STEPS + 1))
  local slug log rc t0=$SECONDS w0
  slug=$(printf '%s' "$label" | tr -c 'A-Za-z0-9' '-' | tr -s '-' | cut -c1-48 | sed 's/^-//; s/-$//')
  log=$(printf '%s/%s-%02d-%s.log' "$LOGDIR" "$MODE" "$STEPS" "$slug"); LAST_LOG=$log
  printf '%s▶ %s%s' "$c_dim" "$label" "$c_off"
  w0=$(wc -l < "$WARN_FILE"); IN_STEP=1
  if (( VERBOSE )); then printf '\n'; "$@" 2>&1 </dev/null | tee "$log"; rc=${PIPESTATUS[0]}
  else "$@" > "$log" 2>&1 </dev/null; rc=$?; fi
  IN_STEP=0
  if (( rc == 0 )); then
    if (( VERBOSE )); then :
    elif (( $(wc -l < "$WARN_FILE") > w0 )); then printf ' %sWARN%s %s\n' "$c_warn" "$c_off" "$((SECONDS - t0))s"
    else printf ' %sok%s %s\n' "$c_ok" "$c_off" "$((SECONDS - t0))s"; fi
    av_rec "$label" "$kind" ok "$log"
    return 0
  fi
  if (( rc == 127 && AV_MAY_MISS == 1 )); then   # R13: a may-be-missing lint step whose tool isn't installed
    (( VERBOSE )) || printf ' %sSKIPPED: not installed%s\n' "$c_warn" "$c_off"
    AV_NOT_INSTALLED=$((AV_NOT_INSTALLED + 1))
    warn "SKIPPED: not installed ($label)"
    av_rec "$label" "$kind" skipped "$log"
    return 0
  fi
  (( VERBOSE )) || { printf ' %sFAIL%s\n' "$c_bad" "$c_off"; tail -n 40 "$log" | sed 's/^/    /'; }
  printf 'full log: %s\n' "$log"
  av_rec "$label" "$kind" fail "$log"
  fail_now "at \"$label\""
}
# scan_step <kind> "<label>" cmd args... (core-0-8-0-verify R15-R18, design §5): runs exactly as step (log, tail, warning
# count, skip list, repo prefix) but a failure doesn't stop the run: it appends <repo>\t<bare label>\t<log> to
# $LOGDIR/scan-failures.tsv and returns 1. av_scan_fail_if_any (modes.sh) ends the run once every scanner has run. A failure
# that can't be recorded is fatal at once, so none is ever lost. step is unchanged: a failing build or test still stops.
AV_SCAN_TSV="$LOGDIR/scan-failures.tsv"
if [[ "$MODE" == full ]]; then
  : > "$AV_SCAN_TSV" || fail_now 'at "scan-failures list"'
fi
# full's module attention lines (diff.sh's av_full_attention appends, finish prints); emptied here so a stale one never shows
AV_ATTN_FULL="$LOGDIR/attention-full.txt"
if [[ "$MODE" == full ]]; then
  : > "$AV_ATTN_FULL" || fail_now 'at "attention list"'
fi
scan_step() {
  local kind=$1 bare=$2 sk label; shift 2
  label=$bare; [[ -z "${AV_REPO_LABEL:-}" ]] || label="$AV_REPO_LABEL: $bare"
  sk=$(step_skip_name "$kind")
  if [[ -n "$sk" ]] && skipped "$sk"; then av_rec "$label" "$kind" skipped; return 0; fi
  STEPS=$((STEPS + 1))
  local slug log rc t0=$SECONDS w0
  slug=$(printf '%s' "$label" | tr -c 'A-Za-z0-9' '-' | tr -s '-' | cut -c1-48 | sed 's/^-//; s/-$//')
  log=$(printf '%s/%s-%02d-%s.log' "$LOGDIR" "$MODE" "$STEPS" "$slug"); LAST_LOG=$log
  printf '%s▶ %s%s' "$c_dim" "$label" "$c_off"
  w0=$(wc -l < "$WARN_FILE"); IN_STEP=1
  if (( VERBOSE )); then printf '\n'; "$@" 2>&1 </dev/null | tee "$log"; rc=${PIPESTATUS[0]}
  else "$@" > "$log" 2>&1 </dev/null; rc=$?; fi
  IN_STEP=0
  if (( rc == 0 )); then
    if (( VERBOSE )); then :
    elif (( $(wc -l < "$WARN_FILE") > w0 )); then printf ' %sWARN%s %s\n' "$c_warn" "$c_off" "$((SECONDS - t0))s"
    else printf ' %sok%s %s\n' "$c_ok" "$c_off" "$((SECONDS - t0))s"; fi
    av_rec "$label" "$kind" ok "$log"
    return 0
  fi
  if (( rc == 127 && AV_MAY_MISS == 1 )); then
    (( VERBOSE )) || printf ' %sSKIPPED: not installed%s\n' "$c_warn" "$c_off"
    AV_NOT_INSTALLED=$((AV_NOT_INSTALLED + 1))
    warn "SKIPPED: not installed ($label)"
    av_rec "$label" "$kind" skipped "$log"
    return 0
  fi
  (( VERBOSE )) || { printf ' %sFAIL%s\n' "$c_bad" "$c_off"; tail -n 40 "$log" | sed 's/^/    /'; }
  printf 'full log: %s\n' "$log"
  av_rec "$label" "$kind" fail "$log"
  printf '%s\t%s\t%s\n' "${AV_REPO_LABEL:-}" "$bare" "$log" >> "$AV_SCAN_TSV" || fail_now "at \"$label\" (could not record the failure)"
  return 1
}
# The guard keys (release-0-4-0 R3, D-1 A): the repo config keys a kit hook reads through cfg_get, where an environment
# value wins. A command run_in starts doesn't inherit one the driver's own environment didn't bring (R4).
AV_GUARD_KEYS=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS)
# Two more keys (core-0-6-2 R17, G-6): a kit hook reads them too, but av_guard_unexport alone treats them, so AV_GUARD_KEYS
# stays the four. A repo-config value of either never reaches a step; the plan verb (driver side) still sees it.
AV_STEP_HIDDEN_KEYS=(VENDORED_PATHS IDENTIFIER_PATTERNS)
unset AV_GUARD_INHERITED   # set only by av_guard_env_init (config.sh), never taken from the environment
av_guard_unexport() {  # in run_in's subshell: stop exporting each guard key the environment didn't bring
  [[ -n "${AV_GUARD_INHERITED+x}" ]] || return 0   # never initialised (a kit mode's script): 0.3.2's run_in
  local k
  for k in "${AV_GUARD_KEYS[@]}" "${AV_STEP_HIDDEN_KEYS[@]}"; do
    [[ "$AV_GUARD_INHERITED" == *" $k "* ]] || export -n "${k?}" 2>/dev/null
  done
  return 0
}
run_in() { (cd "$1" && av_guard_unexport && bash -c "$2"); }
