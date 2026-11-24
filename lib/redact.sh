# shellcheck shell=bash
# Id redaction shared by kit-status --report and the Hawthorne morning report (core-0.3.1 T7, C-16).
# Sourced; holds no state. The two sed expressions are plain variables so report_scrub can splice them into
# its own sed call without a subshell per line.

REDACT_ARN_SED='s#(^|[^A-Za-z0-9])arn:[a-z][a-z-]*:[^ )|]+#\1[id]#g'
# Loops so that two ids separated by one character both go: the first match consumes the shared separator.
# `[id]` has no digit, so the loop ends.
# shellcheck disable=SC2034  # used by lib/status/report.sh
REDACT_ID12_SED=':a; s#(^|[^0-9])[0-9]{12}([^0-9]|$)#\1[id]\2#; ta'

# redact_ids <root>: stdin to stdout. Built-in rules first, then the kit's IDENTIFIER_PATTERNS (an ERE).
# Exit 3 when those patterns can't be applied; the output then has the built-in rules applied.
redact_ids() {
  local cfgroot=$1 extra built res
  extra=$(cfg_get "$cfgroot" IDENTIFIER_PATTERNS) || extra=""
  # The trailing x keeps the final newlines through the substitution.
  # The x is only printed when the command succeeded, so a missing x means failure.
  built=$(sed -E -e "$REDACT_ARN_SED" -e "$REDACT_ID12_SED" && printf x) || return 2
  [[ $built == *x ]] || return 2
  built=${built%x}
  if [[ -z "$extra" ]]; then printf '%s' "$built"; return 0; fi
  if ! PAT="$extra" awk 'BEGIN { if ("" ~ ENVIRON["PAT"]) {} }' 2>/dev/null; then
    printf '%s' "$built"; return 3
  fi
  res=$(printf '%s' "$built" | PAT="$extra" awk '{ gsub(ENVIRON["PAT"], "[id]"); print }' 2>/dev/null && printf x) || res=""
  if [[ $res == *x ]]; then
    printf '%s' "${res%x}"
  else
    printf '%s' "$built"; return 3
  fi
}
