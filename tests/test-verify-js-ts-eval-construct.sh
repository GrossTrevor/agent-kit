#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0.3.1 T4 (C-25; R5, R6; design.md section 3): the js pack's ts-eval rule (lib/stacks/js/rules.yml), run by the
# real semgrep on synthetic fixtures in $WORK, with metrics and the version check off and no registry config.
#   - R5, not flagged: a construct call, `new Function(this, <id>, { ... })`: exactly three arguments, the first
#     `this`, the last an object literal. The id is a plain identifier or a member expression.
#   - R6, still flagged: `new Function('a', 'return a')`, `new Function(code)`, `new Function(this, id)`,
#     `new Function(other, id, {a: 1})`, `new Function(this, id, opts)` and `eval(x)`.
# Each case sits on a known line of one .js and one .ts fixture; findings are matched by rule id (ts-eval) and line.
# No working semgrep (missing, or a short probe scan with a throwaway rule fails or times out; under a sandbox that
# refuses the network, semgrep can wait out long timeouts): it prints "# SKIP semgrep unavailable" and counts nothing.
# A probe that works but a fixture scan that then fails is a failure, never a skip.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export SEMGREP_ENABLE_VERSION_CHECK=0 SEMGREP_SEND_METRICS=off
RULES="$CORE/lib/stacks/js/rules.yml"
SG_FLAGS=(--metrics=off --disable-version-check --json --quiet)

skip_all() { printf '# SKIP semgrep unavailable (%s)\n' "$1"; finish; exit $?; }

# ---------------------------------------------------------------------------------------------------------------------
# Probe: semgrep on PATH, and a scan with a throwaway rule finds the one hit in a one-line file, within 20 seconds.
# ---------------------------------------------------------------------------------------------------------------------
command -v semgrep >/dev/null 2>&1 || skip_all "not on PATH"
mkdir -p "$WORK/probe"
cat > "$WORK/probe/probe.yml" <<'EOF'
rules:
  - id: probe-hit
    message: probe
    severity: INFO
    languages: [javascript]
    pattern: probe_call_7731(...)
EOF
printf 'probe_call_7731(1);\n' > "$WORK/probe/p.js"
if ! (cd "$WORK/probe" && timeout 20 semgrep scan --config probe.yml "${SG_FLAGS[@]}" p.js \
      >"$WORK/probe/out.json" 2>"$WORK/probe/err.txt" </dev/null); then
  skip_all "the probe scan failed or timed out: $(tail -n 1 "$WORK/probe/err.txt" 2>/dev/null)"
fi
n=$(jq '[.results[]? | select(.check_id | test("(^|\\.)probe-hit$"))] | length' "$WORK/probe/out.json" 2>/dev/null) \
  || skip_all "the probe scan's output isn't JSON"
[[ "$n" == 1 ]] || skip_all "the probe scan found $n hits, wanted 1"

# ---------------------------------------------------------------------------------------------------------------------
# Fixtures: line 1 is a comment, then one case per line, the same lines in case.js and case.ts.
# ---------------------------------------------------------------------------------------------------------------------
NOT_FLAGGED=(
  "new Function(this, id, { a: 1 })"
  "new Function(this, ns.id, { a: 1 })"
)
FLAGGED=(
  "new Function('a', 'return a')"
  "new Function(code)"
  "new Function(this, id)"
  "new Function(other, id, {a: 1})"
  "new Function(this, id, opts)"
  "eval(x)"
)
FX="$WORK/fx"; mkdir -p "$FX"
declare -A LINE=()
{
  printf '// Synthetic fixture: one case per line.\n'
  i=1
  for c in "${NOT_FLAGGED[@]}" "${FLAGGED[@]}"; do
    i=$((i + 1)); LINE["$c"]=$i
    printf 'const v%d = %s;\n' "$i" "$c"
  done
} > "$FX/case.js"
cp "$FX/case.js" "$FX/case.ts"

rc=0
(cd "$FX" && timeout 120 semgrep scan --config "$RULES" "${SG_FLAGS[@]}" case.js case.ts \
  >"$WORK/scan.json" 2>"$WORK/scan.err" </dev/null) || rc=$?
out=$(tail -n 20 "$WORK/scan.err")
code "semgrep scans the fixtures with the js pack's rules.yml" 0
errs=$(jq -c '.errors // ["no errors key"]' "$WORK/scan.json" 2>&1)
eq "the scan reports no errors" "$errs" "[]"
scanned=$(jq -r '.paths.scanned[]?' "$WORK/scan.json" 2>/dev/null | sort | tr '\n' ' ')
eq "the scan covers both fixtures" "$scanned" "case.js case.ts "

FIND=$(jq -r '.results[]? | select(.check_id | test("(^|\\.)ts-eval$")) | "\(.path):\(.start.line)"' \
  "$WORK/scan.json" 2>/dev/null | sort -u)

for f in case.js case.ts; do
  for c in "${NOT_FLAGGED[@]}"; do
    out="ts-eval findings:"$'\n'"$FIND"
    hasnt "R5 ($f): ts-eval doesn't flag \`$c\` (line ${LINE[$c]})" "^$f:${LINE[$c]}\$"
  done
  for c in "${FLAGGED[@]}"; do
    out="ts-eval findings:"$'\n'"$FIND"
    has "R6 ($f): ts-eval still flags \`$c\` (line ${LINE[$c]})" "^$f:${LINE[$c]}\$"
  done
done

finish
