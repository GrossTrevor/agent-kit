# shellcheck shell=bash
# The mock workspace kit's functions. The credential is a file holding its expiry (epoch seconds), read against
# MOCK_NOW, so a test can expire it with a fake clock.

kit_credentials_ok_for() {  # kit_credentials_ok_for <hours>
  local f="$KIT_ROOT/.wskit/credential" exp now need
  [[ -f "$f" ]] || { echo "no workspace credential: run wsctl login"; return 1; }
  read -r exp < "$f"; now=${MOCK_NOW:-$(date +%s)}; need=$(( now + ${1%.*} * 3600 ))
  if (( exp >= need )); then echo "workspace credential good for $(( (exp - now) / 3600 ))h"; return 0; fi
  echo "workspace credential expires in $(( (exp - now) / 3600 ))h, under the $1h asked for: run wsctl login"; return 1
}

kit_health() {
  local r n=0
  for r in "$KIT_ROOT"/src/*/; do [[ -f "$r/build.sh" ]] && n=$((n + 1)); done
  echo "PASS builds $n repos have a build.sh"
}

# kit_config_file and kit_test_globs (0.4.0): inert unless a test asks. With MOCK_CONFIG_TRUST or MOCK_TEST_GLOBS
# unset, each exits 3 and prints nothing. Set, it names a file of tab-separated answers; the first line that matches
# (a field of * matches anything) gives the exit, and kill makes it SIGKILL its own bash. MOCK_CALL_LOG, when set,
# gets one line per call. Both are self-contained, so a test can copy them with declare -f.
kit_config_file() {  # kit_config_file <path> <role>; MOCK_CONFIG_TRUST lines: <role> <path> <exit> <print>
  local role path rc print
  [[ -z "${MOCK_CALL_LOG:-}" ]] || printf 'kit_config_file %s %s\n' "${1:-}" "${2:-}" >> "$MOCK_CALL_LOG"
  [[ -n "${MOCK_CONFIG_TRUST:-}" ]] || return 3
  while IFS=$'\t' read -r role path rc print || [[ -n "$role" ]]; do
    [[ "$role" == '*' || "$role" == "${2:-}" ]] || continue
    [[ "$path" == '*' || "$path" == "${1:-}" ]] || continue
    [[ "$print" == - ]] || printf '%s\n' "$print"
    [[ "$rc" != kill ]] || kill -KILL "$BASHPID"
    return "$rc"
  done < "$MOCK_CONFIG_TRUST"
  return 3
}

kit_test_globs() {  # kit_test_globs <root>; MOCK_TEST_GLOBS lines: <root> <exit> <glob>
  local root rc glob first=""
  [[ -z "${MOCK_CALL_LOG:-}" ]] || printf 'kit_test_globs %s\n' "${1:-}" >> "$MOCK_CALL_LOG"
  [[ -n "${MOCK_TEST_GLOBS:-}" ]] || return 3
  while IFS=$'\t' read -r root rc glob || [[ -n "$root" ]]; do
    [[ "$root" == '*' || "$root" == "${1:-}" ]] || continue
    [[ -n "$first" ]] || first=$rc
    [[ "$first" != kill ]] || kill -KILL "$BASHPID"
    [[ "$glob" == - ]] || printf '%s\n' "$glob"
  done < "$MOCK_TEST_GLOBS"
  return "${first:-3}"
}

# kit_isolation (0.5.0): a repo with a .demo/in-place marker must run its tasks in place. AGENT_ISOLATION stays
# worktree here, so nothing calls it unless a test sets caller on a scratch copy. MOCK_CALL_LOG, when set, gets one
# line per call.
kit_isolation() {  # kit_isolation <root>
  [[ -z "${MOCK_CALL_LOG:-}" ]] || printf 'kit_isolation %s\n' "${1:-}" >> "$MOCK_CALL_LOG"
  if [[ -e "${1:-}/.demo/in-place" ]]; then echo none; else echo worktree; fi
  return 0
}

kit_review_units() {  # kit_review_units <slug> <ship> <base>: the file MOCK_REVIEW_UNITS names, exiting MOCK_REVIEW_UNITS_EXIT; 3 when neither is set
  [[ -n "${MOCK_REVIEW_UNITS:-}${MOCK_REVIEW_UNITS_EXIT:-}" ]] || return 3
  [[ -z "${MOCK_REVIEW_UNITS:-}" ]] || cat "$MOCK_REVIEW_UNITS"
  return "${MOCK_REVIEW_UNITS_EXIT:-0}"
}
