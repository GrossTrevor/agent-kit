# shellcheck shell=bash
# shellcheck disable=SC2154  # ROOT is set by the driver
# The fast and full modes. Later tasks add the stack modules and the scanners around the extra step.

# The stamp is what clears the Stop gate. SKIP in the repo config is a reviewed, committed decision;
# AGENT_VERIFY_SKIP is ad hoc, so a run that used it proves less than the gate asks for. Only this function
# writes the stamp, only through kit_stamp_write, and only after every step passed.
write_stamp() {
  local stamp
  if [[ -n "${AGENT_VERIFY_SKIP:-}" && -n "${AGENT_VERIFY_SKIP//[ ]/}" ]]; then
    warn "no verify stamp written: AGENT_VERIFY_SKIP='$AGENT_VERIFY_SKIP' skipped checks, so the Stop gate still wants a run without it"
    return 0
  fi
  kit_scope "$ROOT" || return 0
  if ! stamp=$(kit_stamp_file "$ROOT"); then
    note "no verify stamp written: VERIFY_STAMP is empty, so the Stop gate is off for this kit"
    return 0
  fi
  if ! kit_stamp_write "$ROOT"; then
    printf 'could not write the verify stamp: %s\n' "$stamp"
    fail_now 'at "write the verify stamp"'
  fi
  local t=""; ka_val t VERIFY_STAMP_TRUSTED
  # run.sh prints it just before the summary (the record hook's R4 check)
  # the value kit_stamp_write computed, never a re-read of the agent-writable file
  # shellcheck disable=SC2034  # read by finish() in run.sh
  if [[ -n "$t" ]]; then AV_STAMP_FP=$KIT_STAMP_FP; fi
}

extra_fast() {  # EXTRA_FAST_CMD: the repo's own command, a step of kind extra
  [[ -n "${EXTRA_FAST_CMD:-}" ]] || return 0
  step extra "extra: $EXTRA_FAST_CMD" run_in "$ROOT" "$EXTRA_FAST_CMD"
  OPTIONAL_TEST_LOGS+=("$LAST_LOG")
}

# The modules and coverage: once, or once per repo in a workspace (workspace.sh), where the extra command runs once at the root
av_stacks_covered() { av_run_stacks; av_coverage; }
av_checks() {
  if av_ws_active; then av_ws_each av_stacks_covered; extra_fast
  else av_run_stacks; extra_fast; av_coverage; fi
}

mode_fast() {
  av_ws_root_plan fast
  av_checks
  tests_check
  untested_account
  write_stamp
}
# After every scanner has run (core-0-8-0-verify R15-R17): any row in the failures list ends the run, with the list and
# one FAIL line naming the first and the rest. A list that can't be read is a failure too, never a stamp.
av_scan_list() {  # prints the failures list; nothing when it is empty or can't be read (the caller decides)
  [[ -s "${AV_SCAN_TSV:-}" ]] || return 0
  local rows row repo label log shown
  rows=$(cat "$AV_SCAN_TSV") || return 0
  printf 'scanners failed:\n'
  while IFS= read -r row; do
    repo=${row%%$'\t'*}; row=${row#*$'\t'}; label=${row%%$'\t'*}; log=${row#*$'\t'}
    if [[ -n "$repo" ]]; then shown="$repo: $label"; printf '  %s (%s): %s\n' "$label" "$repo" "$log"
    else shown=$label; printf '  %s: %s\n' "$label" "$log"; fi
  done <<<"$rows"
}
av_scan_fail_if_any() {
  local rows row repo label log first="" rest="" n=0 shown
  rows=$(cat "$AV_SCAN_TSV") || fail_now 'at "scan-failures list" (could not be read)'
  [[ -n "$rows" ]] || return 0
  av_scan_list
  while IFS= read -r row; do
    # split by hand: read with a tab IFS would drop an empty first field (a single repo has no repo name)
    repo=${row%%$'\t'*}; row=${row#*$'\t'}; label=${row%%$'\t'*}
    if [[ -n "$repo" ]]; then shown="$repo: $label"; else shown=$label; fi
    n=$((n + 1))
    if (( n == 1 )); then first=$shown; else rest+="${rest:+, }\"$shown\""; fi
  done <<<"$rows"
  fail_now "at \"$first\"${rest:+; also failed: $rest}"
}
mode_full() {
  av_ws_root_plan full
  av_slots_check
  av_checks
  tests_check
  untested_account
  av_ws_each av_scan
  av_ws_each av_full_attention   # outside any step: no step line, no change to the step count (design §3)
  av_scan_fail_if_any
  write_stamp
}
