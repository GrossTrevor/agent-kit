#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold regexes and stub scripts
# shellcheck disable=SC2317,SC2329,SC2034,SC2030,SC2031  # the stand-ins are called by hw_write_report; subshells are the point
# Review round 2 for core-0.3.1 (C-16). On both mocks:
#   - report_scrub runs every rule on a line that holds a link, an ARN or an id: the email, IP, path, host, file
#     name and a backtick-split id on the same line all go (a second `:a` label in the one sed script made GNU sed
#     jump the first id loop past them); lines with no link, ARN or id and no backtick come out as exact strings;
#   - hw_write_report with id redaction forced to fail puts the warning before the first `## ` line and keeps
#     every section.
# Ids are built at run time: no literal run of twelve digits in this file (tests/test-clean.sh). Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset IDENTIFIER_PATTERNS
B12='(^|[^0-9])[0-9]{12}([^0-9]|$)'
SIX=$(printf '%s' 424242); SIX2=$(printf '%s' 135790)
ID="$SIX$SIX2"
REAL_SED=$(command -v sed)
REST='mail dev@example.invalid about apps/web/src/secret.ts on 10.1.2.3 and build.example.com'

mkdir -p "$WORK/stubs"
cat > "$WORK/stubs/sed" <<EOF2
#!/usr/bin/env bash
for a in "\$@"; do [[ \$a == ':a;'* ]] && exit 4; done
exec "$REAL_SED" "\$@"
EOF2
chmod +x "$WORK/stubs/sed"

scrub() {  # scrub <mock> <line>: report_scrub on one line
  (
    export CORE_HOME="$CORE" MAIN="$WORK/scrub-$1" KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"; mkdir -p "$MAIN"
    # shellcheck source=/dev/null
    . "$CORE/lib/adapter.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/common.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/status/report.sh"
    printf '%s\n' "$2" | report_scrub
  ) 2>&1
}

for m in web workspace; do
  # ---- every rule runs on lines with a link, an ARN or an id (with and without a backtick-split id)
  for kind in link arn id; do
    case $kind in
      link) lead='see https://example.invalid/x then' ;;
      arn) lead='role arn:mockcloud:iam::acct:role/x then' ;;
      id) lead="account $ID then" ;;
    esac
    for tail in "$REST" "$REST and ${SIX}\`${SIX2} too" "$REST and ${SIX}\`${SIX2}\`${SIX},${SIX2}"; do
      out=$(scrub "$m" "$lead $tail")
      hasnt "$m: $kind line keeps no email" 'dev@example'
      hasnt "$m: $kind line keeps no IP" '10\.1\.2\.3'
      hasnt "$m: $kind line keeps no path" 'apps/|src/'
      hasnt "$m: $kind line keeps no host" 'build\.example\.com'
      hasnt "$m: $kind line keeps no file name" 'secret\.ts'
      hasnt "$m: $kind line keeps no 12-digit run" "$B12"
      hasnt "$m: $kind line keeps no backtick" '`'
    done
  done
  out=$(scrub "$m" "account $ID then $REST")
  eq "$m: an id line comes out whole" "$out" 'account [id] then mail [id] about [path] on [ip] and [host]'
  out=$(scrub "$m" "see https://example.invalid/x then $REST")
  eq "$m: a link line comes out whole" "$out" 'see [link] then mail [id] about [path] on [ip] and [host]'

  # ---- lines with no link, ARN, id or backtick: exact strings (what 0.3.0's scrub gave)
  eq "$m: plain line" "$(scrub "$m" "$REST")" 'mail [id] about [path] on [ip] and [host]'
  eq "$m: ip alone" "$(scrub "$m" 'host 192.0.2.7 is down')" 'host [ip] is down'
  eq "$m: path and file" "$(scrub "$m" 'edit ./notes.md and ~/x/y now')" 'edit [path] and [path] now'
  eq "$m: a file name" "$(scrub "$m" 'changed config.json today')" 'changed [file] today'
  eq "$m: text with nothing to remove" "$(scrub "$m" 'Task 3 of 5 done; 2 decisions open')" 'Task 3 of 5 done; 2 decisions open'

  # ---- hw_write_report with redaction forced to fail: the warning is before the first section
  d="$WORK/hw-$m"; mkdir -p "$d/main" "$d/hw"
  (
    export KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" CORE_HOME="$CORE" MAIN="$d/main"
    # shellcheck source=/dev/null
    . "$CORE/lib/adapter.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/common.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/redact.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/hawthorne/report.sh"
    HW_DIR="$d/hw" RUN=20261124T000000Z
    say() { printf '%s\n' "$*"; }; st() { echo "the summary line"; }; hw_kit() { :; }; hw_clean() { cat; }
    die() { echo "die: $*" >&2; exit 1; }
    hw_section_needs() { say '## Needs you'; say "body $ID"; }
    hw_section_decided() { say '## Decided'; say 'body'; }
    hw_section_actions() { :; }; hw_section_evidence() { :; }; hw_section_timeline() { :; }; hw_section_next() { :; }
    PATH="$WORK/stubs:$PATH"
    hw_write_report
  ) > "$d/stdout" 2>&1
  rep="$d/hw/report-20261124T000000Z.md"
  out=$(cat "$rep" 2>/dev/null)
  has "$m: a failed redaction warns" 'id redaction failed'
  has "$m: a failed redaction keeps the header" '^# Hawthorne report 20261124T000000Z$'
  has "$m: a failed redaction keeps the Needs you section" '^## Needs you$'
  has "$m: a failed redaction keeps the Decided section" '^## Decided$'
  has "$m: a failed redaction keeps the summary line" '^the summary line$'
  wl=$(grep -n 'id redaction failed' "$rep" | head -n1 | cut -d: -f1); sl=$(awk '/^## /{print NR; exit}' "$rep")
  if [[ -n "$wl" && -n "$sl" ]] && (( wl < sl )); then ok; else out="warning line ${wl:-none}, first section line ${sl:-none}"; bad "$m: the warning is before the first section"; fi
done
finish
