#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold regexes and stub scripts
# shellcheck disable=SC2317,SC2329,SC2030,SC2031,SC2034,SC2269  # the stand-ins are called by hw_write_report; subshells are the point
# Redaction edge cases from the core-0.3.1 review (C-16: R7, R10). On both mocks (the adapter is read for the
# warning's config name):
#   - report_scrub (kit-status --report) strips backticks, which can join two halves of an id or an ARN prefix:
#     the result holds no run of exactly 12 digits and no bare ARN, and a second scrub changes nothing;
#   - hw_write_report (the Hawthorne morning report) never loses the night's report: when id redaction fails and the
#     fallback copy fails too, and even when the warning can't be inserted either, the report file still holds every
#     section, with the warning on top; the bad-IDENTIFIER_PATTERNS path (exit 3) keeps its warning before the first
#     section and the rest as the built-in rules left it.
# Failures are forced with stubs on PATH (sed, cp, awk). Ids are built at run time: no literal run of twelve digits
# in this file (tests/test-clean.sh). Synthetic data only. SHOW=1 prints each case's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset IDENTIFIER_PATTERNS
B12='(^|[^0-9])[0-9]{12}([^0-9]|$)'
SIX=$(printf '%s' 424242); SIX2=$(printf '%s' 135790)
REAL_SED=$(command -v sed); REAL_CP=$(command -v cp); REAL_AWK=$(command -v awk)

# The report's stand-ins: hw_write_report's tail (redaction and warning) is under test, so the sections are stubbed.
shim() {
  say() { printf '%s\n' "$*"; }; st() { echo "the summary line"; }; hw_kit() { :; }; hw_clean() { cat; }
  die() { echo "die: $*" >&2; exit 1; }
  hw_section_needs() { say '## Needs you'; say "body $SIX"; }
  hw_section_decided() { say '## Decided'; say 'body'; }
  hw_section_actions() { :; }; hw_section_evidence() { :; }; hw_section_timeline() { :; }; hw_section_next() { :; }
}

stubs() {  # stubs <dir>: sed fails on the id rules' loop, cp fails to a .red file, awk fails when given the warning
  mkdir -p "$1"
  cat > "$1/sed" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do [[ \$a == ':a;'* ]] && exit 4; done
exec "$REAL_SED" "\$@"
EOF
  cat > "$1/cp" <<EOF
#!/usr/bin/env bash
[[ \${*: -1} == *.red ]] && { echo "cp: simulated failure" >&2; exit 1; }
exec "$REAL_CP" "\$@"
EOF
  cat > "$1/awk" <<EOF
#!/usr/bin/env bash
[[ \${1:-} == -v && \${2:-} == w=* && -n "\${AWK_FAILS:-}" ]] && { echo "awk: simulated failure" >&2; exit 1; }
exec "$REAL_AWK" "\$@"
EOF
  chmod +x "$1/sed" "$1/cp" "$1/awk"
}

case_report() {  # case_report <mock> <name> <stubs: 0|1> <awk fails: 0|1> [<patterns>]: runs hw_write_report; the file is $WORK/<name>.md
  local m=$1 name=$2 stub=$3 awkfail=$4 pats=${5:-} d="$WORK/$2"
  mkdir -p "$d/main" "$d/hw"
  (
    export KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" CORE_HOME="$CORE" MAIN="$d/main"
    [[ -z "$pats" ]] || export IDENTIFIER_PATTERNS="$pats"
    # shellcheck source=/dev/null
    . "$CORE/lib/adapter.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/common.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/redact.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/hawthorne/report.sh"
    HW_DIR="$d/hw" RUN=20261124T000000Z
    shim
    (( stub )) && export PATH="$WORK/stubs:$PATH"
    (( awkfail )) && export AWK_FAILS=1
    hw_write_report
  ) > "$d/stdout" 2>&1
  out=$(cat "$d/stdout" 2>/dev/null)
  cp "$d/hw/report-20261124T000000Z.md" "$WORK/$name.md" 2>/dev/null || : > "$WORK/$name.md"
}

stubs "$WORK/stubs"
for m in web workspace; do
  export KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf"
  CONF=$(sed -n 's/^REPO_CONFIG=//p' "$KIT_ADAPTER" | head -n1)

  # ---- report_scrub: an id or an ARN prefix split by a backtick
  out=$(
    export CORE_HOME="$CORE" MAIN="$WORK/scrub-$m"; mkdir -p "$MAIN"
    # shellcheck source=/dev/null
    . "$CORE/lib/adapter.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/common.sh"
    # shellcheck source=/dev/null
    . "$CORE/lib/status/report.sh"
    for in in "account ${SIX}\`${SIX2} was used" "see ${SIX}\`\`${SIX2}x" "role ar\`n:mockcloud:iam::acct:role/x now" \
      "a ${SIX}\`${SIX2}\`${SIX},${SIX2}"; do
      once=$(printf '%s\n' "$in" | report_scrub); twice=$(printf '%s\n' "$once" | report_scrub)
      printf 'once: %s\n' "$once"
      [[ $once == "$twice" ]] || printf 'NOT IDEMPOTENT: %s => %s\n' "$once" "$twice"
    done
  )
  hasnt "$m: report_scrub leaves no 12-digit run" "$B12"
  hasnt "$m: report_scrub leaves no bare ARN" 'arn:'
  hasnt "$m: report_scrub is idempotent on these texts" 'NOT IDEMPOTENT'
  has "$m: report_scrub still marks the ids" '\[id\]'

  # ---- hw_write_report: redaction fails (sed), the fallback copy fails (cp)
  case_report "$m" "cpfail-$m" 1 0
  full=$(cat "$WORK/cpfail-$m.md")
  out=$full
  has "$m: cp failure keeps the Needs you section" '^## Needs you$'
  has "$m: cp failure keeps the Decided section" '^## Decided$'
  has "$m: cp failure keeps the summary line" '^the summary line$'
  has "$m: cp failure says redaction failed" 'id redaction failed'
  has "$m: cp failure keeps the header" '^# Hawthorne report 20261124T000000Z$'

  # ---- the warning can't be inserted either (awk fails too): the full report with the warning on top
  case_report "$m" "awkfail-$m" 1 1
  out=$(cat "$WORK/awkfail-$m.md")
  has "$m: awk failure keeps the Needs you section" '^## Needs you$'
  has "$m: awk failure keeps the Decided section" '^## Decided$'
  has "$m: awk failure keeps the header" '^# Hawthorne report 20261124T000000Z$'
  eq "$m: awk failure puts the warning on the first line" "$(head -n1 "$WORK/awkfail-$m.md" | cut -c1-30)" '**Warning:** id redaction fail'

  # ---- redaction fails but the copy works: warning before the first section, nothing else changed
  case_report "$m" "sedfail-$m" 1 0
  eq "$m: the warning sits before the first section" "$(awk '/^## /{print NR; exit}' "$WORK/cpfail-$m.md")" "$(awk '/^## /{print NR; exit}' "$WORK/sedfail-$m.md")"

  # ---- exit 3 (bad IDENTIFIER_PATTERNS): the warning before the first section, the rest as the built-in rules left it
  case_report "$m" "ok-$m" 0 0
  case_report "$m" "bad-$m" 0 0 'tenant-('
  out=$(cat "$WORK/bad-$m.md")
  has "$m: a bad pattern warns" "IDENTIFIER_PATTERNS couldn't be applied"
  has "$m: the warning names the kit's config" "$CONF"
  eq "$m: the warning is the report's only addition" "$(awk '/^\*\*Warning:\*\*/ { skip = 1; next } skip { skip = 0; next } { print }' "$WORK/bad-$m.md")" "$(cat "$WORK/ok-$m.md")"
  eq "$m: the warning is the line before the first section's blank" "$(awk '/^## /{print prev2; exit} {prev2 = prev; prev = $0}' "$WORK/bad-$m.md" | cut -c1-12)" '**Warning:**'
  out=$(cat "$WORK/ok-$m.md"); hasnt "$m: the clean report holds no 12-digit run" "$B12"
done
finish
