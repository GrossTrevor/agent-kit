# shellcheck shell=bash
# The mock web kit's functions. No kit_credentials_ok_for: the core must answer UNKNOWN, never guess.

kit_health() {
  if [[ -f "$KIT_ROOT/package.json" ]]; then echo "PASS workspaces package.json found"; else echo "WARN workspaces no package.json here"; fi
  [[ -z "${MOCK_HEALTH_FAIL:-}" ]] || echo "FAIL mock $MOCK_HEALTH_FAIL"
  [[ -z "${MOCK_HEALTH_JUNK:-}" ]] || echo "this line has no level"
  return 0
}

kit_overlay_candidates() {  # npm installs and the root test script, as a web kit's would be
  [[ -f "$KIT_ROOT/package-lock.json" ]] && printf 'npm ci\tnpm ci\tpackage install\n'
  jq -e '.scripts.test' "$KIT_ROOT/package.json" >/dev/null 2>&1 && printf 'npm test *\tnpm test\ttest runner (package.json)\n'
  return 0
}

kit_tool_hint() {  # one line for the mock's own tool; exit 3 for anything else
  [[ "${1:-}" == mocktool ]] || return 3
  echo "mocktool: install it with the mock installer"
}

kit_probe_tool() {  # the mock's own tool only, so the core probes the rest (exit 3); MOCK_TOOL_BROKEN makes it fail
  [[ "${1:-}" == mocktool ]] || return 3
  if [[ -n "${MOCK_TOOL_BROKEN:-}" ]]; then echo "mocktool: broken ($MOCK_TOOL_BROKEN)"; return 1; fi
  echo "mocktool: works"
}

kit_install_tool() {  # installs the synthetic mockinst into INSTALL_BIN; MOCK_INSTALL_FAIL makes it fail; exit 3 otherwise
  [[ "${1:-}" == mockinst ]] || return 3
  if [[ -n "${MOCK_INSTALL_FAIL:-}" ]]; then echo "mockinst: install failed ($MOCK_INSTALL_FAIL)"; return 1; fi
  [[ -n "${INSTALL_BIN:-}" && -d "$INSTALL_BIN" ]] || { echo "mockinst: INSTALL_BIN isn't a directory"; return 1; }
  printf '#!/bin/sh\necho "mockinst 1.0.0"\n' > "$INSTALL_BIN/mockinst" && chmod 755 "$INSTALL_BIN/mockinst"
}

kit_review_units() {  # kit_review_units <slug> <ship> <base>: the file MOCK_REVIEW_UNITS names, exiting MOCK_REVIEW_UNITS_EXIT; 3 when neither is set
  [[ -n "${MOCK_REVIEW_UNITS:-}${MOCK_REVIEW_UNITS_EXIT:-}" ]] || return 3
  [[ -z "${MOCK_REVIEW_UNITS:-}" ]] || cat "$MOCK_REVIEW_UNITS"
  return "${MOCK_REVIEW_UNITS_EXIT:-0}"
}
