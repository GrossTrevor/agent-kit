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

# redact_scrub <identifier patterns>: stdin to stdout. The free-text scrub that kit-status --report and kit-info
# bug-report share: links, ids, IPs, emails, paths, host names and file names become tokens, backticks go, and the
# kit's IDENTIFIER_PATTERNS (an ERE, or empty) become [id]. Fails when those patterns can't be applied.
redact_scrub() {
  local extra=${1:-}
  sed -E \
    -e 's#https?://[^ )|]+#[link]#g' \
    -e "$REDACT_ARN_SED" \
    -e "$REDACT_ID12_SED" \
    -e 's#(^|[^0-9.])[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}([^0-9.]|$)#\1[ip]\2#g' \
    -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]+#[id]#g' \
    -e 's#(^|[ (`"'"'"'])(\.{0,2}/|~/)[A-Za-z0-9._/*-]+#\1[path]#g' \
    -e 's#(^|[ (`"'"'"'])(apps|packages|src|lib|docs|scripts|tests?|e2e|formal|prisma|supabase|ship|\.agent|\.kit|\.claude)/[A-Za-z0-9._/*-]*#\1[path]#g' \
    -e 's#[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/[A-Za-z0-9._/*-]*#[path]#g' \
    -e 's#([a-z0-9-]+\.)+(com|net|org|io|dev|app|internal|local|cloud|co)([^a-z0-9.-]|$)#[host]\3#g' \
    -e 's#[A-Za-z0-9_.-]+\.(tsx?|jsx?|mjs|cjs|md|json|ya?ml|toml|sh|py|sql|css|html|lock|env)([^A-Za-z0-9]|$)#[file]\2#g' \
    -e 's#`##g' \
  | sed -E -e "$REDACT_ARN_SED" -e "$REDACT_ID12_SED" \
  | if [[ -n "$extra" ]]; then PAT="$extra" awk '{ gsub(ENVIRON["PAT"], "[id]"); print }'; else cat; fi
}

# redact_literals <pairs file> <count file>: stdin to stdout. Each line of the pairs file is `<literal><TAB><token>`,
# longest literal first, and every occurrence of the literal becomes its token. Literals go through index(), not a
# regex, so a name with regex characters can't break the pass. The number of replacements goes to the count file.
redact_literals() {
  awk -v cf="$2" 'BEGIN { FS = "\t" }
    FILENAME == ARGV[1] { if ($1 != "") { lit[++n] = $1; tok[n] = $2 } next }
    { line = $0
      for (i = 1; i <= n; i++) {
        out = ""
        while ((p = index(line, lit[i])) > 0) { out = out substr(line, 1, p - 1) tok[i]; line = substr(line, p + length(lit[i])); c++ }
        line = out line
      }
      print line }
    END { print c + 0 > cf }' "$1" -
}
