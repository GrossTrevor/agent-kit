# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, LOGDIR are set by the driver; the arrays are read by other lib/verify files
# Test evidence and the untested accounting (core-verify R14, R16, R17). Sourced; defines functions only.
#   tests_check            0 with no test logs. Else the step "test evidence in test output": every TEST_LOGS entry
#                          must show results (TEST_EVIDENCE_REGEX replaces the default pattern); OPTIONAL_TEST_LOGS
#                          (EXTRA_FAST_CMD's) count when they show results and needn't. REQUIRE_TESTS=0 warns
#                          instead of failing. Writes .agent/last-tests: "yes|partial|no YYYY-MM-DD HH:MM:SS <mode>".
#                          R15: the kit's TEST_EVIDENCE_EXTRA entries (adapter only, never repo config or the
#                          environment) are OR-ed onto the default; the pattern is built once per run. A repo's
#                          TEST_EVIDENCE_REGEX replaces the default and the extras.
#                          R16: each log is matched through a copy with ANSI escapes removed, written to a temp file
#                          under $LOGDIR (no pipe) and deleted after. The log on disk keeps its colour. Stripping
#                          only removes escapes, so it can't add a match.
#                          R17: an extra that isn't a valid ERE is warned once, naming it, and left out whole (its
#                          literal text counts for nothing); `kit-info health` FAILs it. The other entries still apply.
#                          Review S3 (F4, F8; D-4 A): an entry that matches an empty line (`.*`, a trailing bar) is bad
#                          the same way, and the default and each entry are separate grep -e patterns, so one entry's
#                          back-reference can't shift another's groups.
#   untested_account       R14: with VERIFY_STACKS empty and changed source, the one warning, every changed source
#                          file counted in UNTESTED_FILES. Then writes .agent/verify/untested.txt (R17).
# .agent/verify/untested.txt, rewritten by every fast and full run, read by the change report (T16), line-based:
#   line 1       the tree's fingerprint (kit_scope_fingerprint), 64 hex digits
#   other lines  one untested item each: "file <path>" or "package <name>"; no other lines, none when nothing is untested
# Items come from UNTESTED_ITEMS (an array, "file <path>" / "package <name>"); later tasks append to it and to the
# UNTESTED_FILES and UNTESTED_PACKAGES counters in run.sh.

# vitest "Tests  3 passed", jest "Tests: 3 passed", pytest "3 passed", playwright "3 passed", node --test "# pass 3"
# (also "ℹ pass 3" in its spec reporter), unittest "Ran 3 tests"
TEST_EVIDENCE_DEFAULT='([0-9]+ (passed|failed)|Tests:?[[:space:]]+[0-9]+|Test Files[[:space:]]+[0-9]+|collected [0-9]+ items?|Ran [0-9]+ tests?|^# (pass|tests) [0-9]+|ℹ (pass|tests) [0-9]+)'
TEST_LOGS=()
OPTIONAL_TEST_LOGS=()
UNTESTED_ITEMS=()

# The pattern (core-verify-kit R15, R17): a repo's TEST_EVIDENCE_REGEX replaces everything; else the default, with each
# valid TEST_EVIDENCE_EXTRA entry (the adapter's, never the environment's) OR-ed on. A bad entry is warned and left out.
evidence_re() {  # evidence_re: sets EV_ARGS, the grep -E arguments: one -e <pattern> for the default and for each valid extra
  local list e rc
  if [[ -n "${TEST_EVIDENCE_REGEX:-}" ]]; then EV_ARGS=(-e "$TEST_EVIDENCE_REGEX"); return 0; fi
  EV_ARGS=(-e "$TEST_EVIDENCE_DEFAULT")
  ka_val list TEST_EVIDENCE_EXTRA
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    # Checked as the run uses it (grep -E, a pattern of its own, so one entry can't change another's groups): an entry
    # that isn't a valid ERE, or that matches an empty line (so any log would count: `.*`, a trailing bar), is left out.
    printf '\n' | grep -Eq -e "$e" 2>/dev/null; rc=$?
    if (( rc == 1 )); then EV_ARGS+=(-e "$e"); continue; fi
    if (( rc == 0 )); then warn "TEST_EVIDENCE_EXTRA entry '$e' matches the empty string, so any log would count: left out"
    else warn "TEST_EVIDENCE_EXTRA entry '$e' isn't a valid ERE: left out"; fi
  done <<<"$list"
}
# A log matches through a copy without ANSI escapes (R16); the log itself keeps them.
log_shows_results() {  # log_shows_results <log> <tmp>
  [[ -f "$1" ]] || return 1
  sed $'s/\e\\[[0-9;?]*[A-Za-z]//g' "$1" > "$2" 2>/dev/null || return 1
  grep -Eq "${EV_ARGS[@]}" -- "$2"
}

# Every required log must show results: one package's passing suite doesn't vouch for another that found none.
check_tests_ran() {
  local f found=no missing=() tmp="$LOGDIR/.evidence.$$.txt"
  evidence_re
  for f in "${TEST_LOGS[@]}"; do
    if log_shows_results "$f" "$tmp"; then found=yes; else missing+=("$f"); fi
  done
  for f in "${OPTIONAL_TEST_LOGS[@]}"; do
    if log_shows_results "$f" "$tmp"; then found=yes; fi
  done
  rm -f "$tmp"
  (( ${#missing[@]} )) && found=partial
  mkdir -p "$ROOT/.agent" && echo "$found $(date '+%F %T') $MODE" > "$ROOT/.agent/last-tests"
  [[ $found == yes ]] && { echo "test evidence found in every test step"; return 0; }
  local names=("${missing[@]}")
  (( ${#names[@]} )) || names=("${OPTIONAL_TEST_LOGS[@]}")
  if [[ "${REQUIRE_TESTS:-1}" != 0 ]]; then
    echo "These test steps ran but printed no test results (REQUIRE_TESTS=1):"; printf '  %s\n' "${names[@]}"
    echo "Either there are no tests, or the runner's summary isn't recognized (set TEST_EVIDENCE_REGEX in the repo config)."
    return 1
  fi
  warn "test steps printed no test results — the change may be untested (REQUIRE_TESTS=0): ${names[*]}"
}
tests_check() {
  (( ${#TEST_LOGS[@]} + ${#OPTIONAL_TEST_LOGS[@]} )) || return 0
  skipped test && return 0
  step test "test evidence in test output" check_tests_ran
}

untested_account() {
  local stacks changed f fp tmp dir="$ROOT/.agent/verify" i
  ka_val stacks VERIFY_STACKS
  if [[ -z "$stacks" ]]; then
    changed=$(kit_changed_source "$ROOT") || fail_now 'at "changed files"'
    if [[ -n "$changed" ]]; then
      warn "no stack module checks this repo: nothing was typechecked, linted or tested"
      while IFS= LC_ALL=C read -r f; do
        [[ -n "$f" ]] || continue
        UNTESTED_ITEMS+=("file $f"); UNTESTED_FILES=$((UNTESTED_FILES + 1))
      done <<<"$changed" || fail_now 'at "changed files"'
    fi
  fi
  kit_scope "$ROOT" || return 0   # not kit-enabled: no fingerprint, so no record
  # no fingerprint prints nothing, so an empty one fails the check below
  fp=$(kit_scope_fingerprint "$ROOT")
  [[ "$fp" =~ $KIT_HEX64 ]] || fail_now 'at "record untested items"'
  tmp="$dir/untested.txt.tmp.$$"
  { mkdir -p "$dir" && { printf '%s\n' "$fp"; for i in "${UNTESTED_ITEMS[@]}"; do printf '%s\n' "$i"; done; } > "$tmp" \
    && mv -f "$tmp" "$dir/untested.txt"; } || { rm -f "$tmp"; fail_now 'at "record untested items"'; }
}
