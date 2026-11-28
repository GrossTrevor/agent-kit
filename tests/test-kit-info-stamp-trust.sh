#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the child bash's body and literal backticks
# core-stamp-trust T2 (R1, R2, R16, R23-R26): the interface for the trusted stamp and preflight from it.
# - KA_KEYS has VERIFY_STAMP_TRUSTED (default empty) and PREFLIGHT_VERIFY (default run), right after VERIFY_STAMP,
#   with design.md §4's text; kit-info get and --json show them with no adapter and on both mocks, and the web mock
#   sets PREFLIGHT_VERIFY itself (source "adapter" in kit-info's table).
# - hooks/kit-hooks.json's last entry is record-verify, exactly as design.md §2 gives it (needs VERIFY_STAMP: D-1 A).
# - hooks/kit-record-verify.sh is executable and, with VERIFY_STAMP_TRUSTED empty (both mocks), exits 0 printing
#   nothing on stdout, whatever the payload (R13: with the key empty it exits at once).
# - MIGRATION.md's "## New adapter keys" has a (0.4.0) row for each key with its default, parsed as
#   tests/test-migration.sh parses that table. ADAPTER.md documents both keys under "### Verification", rewrites
#   "The stamp" for both stamps (VERIFY_STAMP_TRUSTED, the bare-command rule, the sandbox as the boundary: R10, D-2 A)
#   and names the hook in "The hooks file". The CHANGELOG lines are in the spec's release-notes.md (R26), and
#   CHANGELOG.md has no "## Unreleased" heading.
# - Neither committed mock sets VERIFY_STAMP_TRUSTED (R25; R2 as amended by D-1 A).
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
WANT_TRUSTED='VERIFY_STAMP_TRUSTED|s||a directory outside every repo where a hook records bare verify passes; the Stop gate trusts only these (empty: off)'
WANT_PREFLIGHT='PREFLIGHT_VERIFY|s|run|run: preflight runs verify; stamp: inside Claude Code it checks the trusted stamp instead'
WANT_ENTRY='{"id": "record-verify", "event": "PostToolUse", "matcher": "Bash", "script": "hooks/kit-record-verify.sh", "timeout": null, "needs": ["VERIFY_STAMP"]}'
HOOK="$CORE/hooks/kit-record-verify.sh"

# ---- KA_KEYS: both rows, design §4's text, right after VERIFY_STAMP ------------------------------------------------
keys=$(env -u CORE_HOME KIT_ADAPTER="$WORK/none/adapter.conf" bash -c 'set -uo pipefail; . "$1" || exit 9
  printf "%s\n" "${KA_KEYS[@]}"' _ "$CORE/lib/adapter.sh") \
  || { echo "Bail out! can't read KA_KEYS from lib/adapter.sh"; exit 2; }
after=$(awk '/^VERIFY_STAMP\|/ { f = 1; next } f && n < 2 { print; n++ }' <<<"$keys")
out=$keys
eq "KA_KEYS: VERIFY_STAMP_TRUSTED comes right after VERIFY_STAMP, with design §4's text" "$(sed -n 1p <<<"$after")" "$WANT_TRUSTED"
eq "KA_KEYS: PREFLIGHT_VERIFY comes next, with design §4's text" "$(sed -n 2p <<<"$after")" "$WANT_PREFLIGHT"
for k in VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY; do
  eq "KA_KEYS has $k once" "$(grep -c "^$k|" <<<"$keys")" 1
done

# ---- kit-info get and --json: no adapter, then each mock -----------------------------------------------------------
check_keys() {  # check_keys <label> <adapter path> <PREFLIGHT_VERIFY's source in kit-info's table>
  local label=$1 src=$3 j
  export KIT_ADAPTER=$2
  run kit-info get VERIFY_STAMP_TRUSTED; code "$label: get VERIFY_STAMP_TRUSTED exits 0" 0
  eq "$label: get VERIFY_STAMP_TRUSTED is empty" "$out" ""
  run kit-info get PREFLIGHT_VERIFY; code "$label: get PREFLIGHT_VERIFY exits 0" 0
  eq "$label: get PREFLIGHT_VERIFY is run" "$out" run
  j=$(kit-info --json 2>&1)
  out=$j
  eq "$label: --json has VERIFY_STAMP_TRUSTED as an empty string" "$(jq -c '.keys.VERIFY_STAMP_TRUSTED' <<<"$j" 2>&1)" '""'
  eq "$label: --json has PREFLIGHT_VERIFY as \"run\"" "$(jq -c '.keys.PREFLIGHT_VERIFY' <<<"$j" 2>&1)" '"run"'
  eq "$label: --json lists them right after VERIFY_STAMP" \
    "$(jq -r '.keys | keys_unsorted | . as $k | index("VERIFY_STAMP") as $i | if $i == null then "no VERIFY_STAMP" else $k[$i + 1:$i + 3] | join(" ") end' <<<"$j" 2>&1)" \
    "VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY"
  run kit-info
  has "$label: the table shows VERIFY_STAMP_TRUSTED as an empty default" '^VERIFY_STAMP_TRUSTED +default *$'
  has "$label: the table shows PREFLIGHT_VERIFY run, from the $src" "^PREFLIGHT_VERIFY +$src +run *\$"
}
check_keys "no adapter" "$WORK/none/adapter.conf" default
check_keys "web mock" "$WEB" adapter
check_keys "workspace mock" "$WS" default
unset KIT_ADAPTER

# ---- Neither committed mock sets VERIFY_STAMP_TRUSTED (R25) --------------------------------------------------------
for f in "$WEB" "$WS"; do
  out=$(grep -nE '^[[:space:]]*VERIFY_STAMP_TRUSTED[[:space:]]*=' "$f" 2>&1)
  eq "${f#"$CORE/"} doesn't set VERIFY_STAMP_TRUSTED" "$out" ""
done
out=$(grep -nE '^[[:space:]]*PREFLIGHT_VERIFY[[:space:]]*=' "$WEB" 2>&1)
eq "the web mock sets PREFLIGHT_VERIFY once, to run" "$(sed -E 's/^[0-9]+:[[:space:]]*//; s/[[:space:]]+$//' <<<"$out")" "PREFLIGHT_VERIFY=run"

# ---- The registry entry (R2, D-1 A) --------------------------------------------------------------------------------
J="$CORE/hooks/kit-hooks.json"
if jq -e . "$J" >/dev/null 2>&1; then ok; else out=$(jq . "$J" 2>&1); bad "kit-hooks.json is valid JSON"; fi
out=$(jq -c '.hooks[-1]' "$J" 2>&1)
if jq -e --argjson want "$WANT_ENTRY" '.hooks[-1] == $want' "$J" >/dev/null 2>&1; then ok
else out="last entry: $out"$'\n'"wanted: $WANT_ENTRY"; bad "the registry's last entry is exactly record-verify's"; fi
eq "record-verify has one entry" "$(jq '[.hooks[] | select(.id == "record-verify")] | length' "$J" 2>&1)" 1
eq "and hooks/kit-record-verify.sh is registered once" \
  "$(jq '[.hooks[] | select(.script == "hooks/kit-record-verify.sh")] | length' "$J" 2>&1)" 1

# ---- The hook: executable, exit 0, nothing on stdout ---------------------------------------------------------------
out=$(ls -l "$HOOK" 2>&1)
if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else bad "hooks/kit-record-verify.sh exists and is executable"; fi
hook_quiet() {  # hook_quiet <label> <payload file>: runs the hook by path, in $REPO, with stdin from the file
  local label=$1 so se
  so="$WORK/hook.out" se="$WORK/hook.err"
  (cd "$REPO" && "$HOOK" < "$2" > "$so" 2> "$se"); rc=$?
  out="stdout: $(cat "$so")"$'\n'"stderr: $(cat "$se")"
  code "$label: exits 0" 0
  if [[ -f "$so" && ! -s "$so" ]]; then ok; else bad "$label: prints nothing on stdout"; fi
}
mkdir -p "$WORK/payloads"
: > "$WORK/payloads/empty"
printf 'this is { not JSON\n' > "$WORK/payloads/garbage"
for kit in web workspace; do
  REPO="$WORK/repo-$kit"; new_git "$REPO" trunk
  if [[ $kit == web ]]; then export KIT_ADAPTER="$WEB"; mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=trunk\n' > "$REPO/.kit/mock.conf"
    cmd="mock-verify fast"; pass_line="VERIFY fast: PASS (1 steps)"
  else export KIT_ADAPTER="$WS"; mkdir -p "$REPO/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$REPO/.wskit/kit.conf"
    cmd="ws-verify quick"; pass_line="ws-verify quick: OK (2 repos)"; fi
  jq -cn --arg cwd "$REPO" --arg cmd "$cmd" --arg so "$pass_line" '{session_id: "s-synthetic", transcript_path: "/dev/null",
    cwd: $cwd, hook_event_name: "PostToolUse", tool_name: "Bash", tool_input: {command: $cmd, description: "verify"},
    tool_response: {stdout: $so, stderr: "", interrupted: false, isImage: false}}' > "$WORK/payloads/bash-$kit"
  jq -cn --arg cwd "$REPO" '{session_id: "s-synthetic", transcript_path: "/dev/null", cwd: $cwd,
    hook_event_name: "PostToolUse", tool_name: "Bash", tool_input: {command: "ls -la", description: "list"},
    tool_response: {stdout: "total 0", stderr: "", interrupted: false, isImage: false}}' > "$WORK/payloads/other-$kit"
  hook_quiet "$kit mock, an empty payload" "$WORK/payloads/empty"
  hook_quiet "$kit mock, a payload that isn't JSON" "$WORK/payloads/garbage"
  hook_quiet "$kit mock, a Bash payload of a bare passing verify" "$WORK/payloads/bash-$kit"
  hook_quiet "$kit mock, a Bash payload of another command" "$WORK/payloads/other-$kit"
  out=$(find "$HOME" -mindepth 1 -newer "$WORK/payloads/empty" 2>&1)
  eq "$kit mock: with VERIFY_STAMP_TRUSTED empty, the hook writes nothing under HOME" "$out" ""
done
unset KIT_ADAPTER

# ---- Reading the docs ---------------------------------------------------------------------------------------------
md_section() {  # md_section <file> <heading line>: the lines after it, up to the next heading of its level or above
  awk -v h="$2" '
    BEGIN { lvl = h; sub(/ .*/, "", lvl); n = length(lvl) }
    { line = $0; sub(/[ \t]+$/, "", line); isfence = (line ~ /^```/) }
    !fence && !isfence && line ~ /^#+ / { m = line; sub(/ .*/, "", m); if (f && length(m) <= n) exit; if (line == h) { f = 1; next } }
    isfence { fence = !fence }
    f { print }' "$1"
}
cells() {  # cells <row>: the row's cells, one a line, trimmed, with \| kept as a bar inside a cell
  local line=$1
  line=${line//\\|/$'\001'}
  CELLS_ROW=$line awk 'BEGIN { s = ENVIRON["CELLS_ROW"]; sub(/^[ \t]*\|/, "", s); sub(/\|[ \t]*$/, "", s); m = split(s, c, "|")
    for (i = 1; i <= m; i++) { gsub(/\001/, "|", c[i]); gsub(/^[ \t]+|[ \t]+$/, "", c[i]); print c[i] } }'
}
unquote() { local c=$1; if [[ "$c" == \`*\` && ${#c} -ge 2 ]]; then c=${c:1:${#c}-2}; fi; printf '%s' "$c"; }

# ---- MIGRATION.md (R24) -------------------------------------------------------------------------------------------
MD="$CORE/MIGRATION.md"
keys_tbl=$(md_section "$MD" "## New adapter keys" | grep -E '^[[:space:]]*\|')
for k in VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY; do
  rows=()
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    first=$(cells "$r" | sed -n 1p)
    [[ "$first" =~ ^(.*[^[:space:]])[[:space:]]+\(.*\)$ ]] && first=${BASH_REMATCH[1]}
    [[ "$(unquote "$first")" == "$k" ]] && rows+=("$r")
  done <<<"$keys_tbl"
  out=$keys_tbl
  eq "MIGRATION.md's New adapter keys has one row for $k" "${#rows[@]}" 1
  r=${rows[0]:-}
  mapfile -t c < <(cells "$r")
  out="row: $r"
  if [[ "${c[0]:-}" =~ ^\`?$k\`?[[:space:]]+\(0\.4\.0\)$ ]]; then ok; else bad "$k's row is marked (0.4.0)"; fi
  if [[ $k == VERIFY_STAMP_TRUSTED ]]; then
    if [[ "${c[1]:-}" =~ ^\(none(\)|[\;:][[:space:]].*\))$ ]]; then ok; else bad "$k's default is (none)"; fi
  else
    eq "$k's default is run" "$(unquote "${c[1]:-}")" run
  fi
  out="row: $r"
  if [[ -n "${c[2]:-}" && -n "${c[3]:-}" ]]; then ok; else bad "$k's row names its layer and what a kit does"; fi
done

# ---- ADAPTER.md (R23) ---------------------------------------------------------------------------------------------
AD="$CORE/ADAPTER.md"
verif=$(md_section "$AD" "### Verification")
for k in VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY; do
  r=$(grep -E '^[[:space:]]*\|' <<<"$verif" | while IFS= read -r l; do
    [[ "$(cells "$l" | sed -n 1p)" == *"\`$k\`"* ]] && printf '%s\n' "$l"; done)
  out=$verif
  eq "ADAPTER.md's Verification table has one row for $k" "$(grep -c . <<<"$r")" 1
  mapfile -t c < <(cells "$(head -n1 <<<"$r")")
  out="row: $r"
  if [[ $k == VERIFY_STAMP_TRUSTED ]]; then
    if [[ "${c[1]:-}" =~ ^none ]]; then ok; else bad "$k's documented default is none"; fi
  else
    if [[ "$(unquote "${c[1]:-}")" == run ]]; then ok; else bad "$k's documented default is run"; fi
    if grep -qw stamp <<<"${c[2]:-}" && grep -qw run <<<"${c[2]:-}"; then ok; else bad "$k's row explains run and stamp"; fi
  fi
  if [[ -n "${c[2]:-}" ]]; then ok; else bad "$k's row says what it does"; fi
done

# "The stamp": from its label to the next heading, or the next labelled paragraph that isn't about a stamp.
stamp=$(awk '
  !on && /^\*\*The stamp/ { on = 1; print; next }
  on && (/^#/ || (/^\*\*/ && !/^\*\*[^*]*[Ss]tamp[^*]*\*\*/)) { exit }
  on { print }' "$AD")
out=$stamp
if [[ -n "$stamp" ]]; then ok; else bad "ADAPTER.md has a \"The stamp\" paragraph"; fi
has "The stamp still names the in-checkout VERIFY_STAMP" 'VERIFY_STAMP([^_A-Z]|$)'
has "The stamp names VERIFY_STAMP_TRUSTED" 'VERIFY_STAMP_TRUSTED'
if grep -qiw bare <<<"$stamp"; then ok; else bad "The stamp states the bare-command rule (a bare verify command)"; fi
if grep -qi sandbox <<<"$stamp"; then ok; else bad "The stamp names the sandbox"; fi
if grep -qi boundary <<<"$stamp"; then ok; else bad "The stamp says the sandbox is the boundary"; fi

hooksfile=$(awk '
  !on && /^\*\*The hooks file/ { on = 1; print; next }
  on && (/^#/ || /^\*\*/) { exit }
  on { print }' "$AD")
out=$hooksfile
if [[ -n "$hooksfile" ]]; then ok; else bad "ADAPTER.md has a \"The hooks file\" paragraph"; fi
has "The hooks file names hooks/kit-record-verify.sh" 'hooks/kit-record-verify\.sh'

# ---- Release notes and CHANGELOG (R26) ----------------------------------------------------------------------------
RN="$CORE/docs/specs/core-stamp-trust/release-notes.md"
if [[ -d "$CORE/docs/specs" ]]; then  # docs/specs/ isn't shipped (export-ignore): a vendored copy skips this
  out=$(ls -l "$RN" 2>&1)
  if [[ -f "$RN" && -s "$RN" ]]; then ok; else bad "docs/specs/core-stamp-trust/release-notes.md exists and isn't empty"; fi
  notes=$(grep -E '^[[:space:]]*- ' "$RN" 2>/dev/null)
  out=$notes
  if [[ -n "$notes" ]]; then ok; else bad "the release notes hold CHANGELOG lines (- bullets)"; fi
  has "a CHANGELOG line for the trusted stamp (C-15) names VERIFY_STAMP_TRUSTED" 'VERIFY_STAMP_TRUSTED'
  has "a CHANGELOG line for preflight from the stamp (C-10) names PREFLIGHT_VERIFY" 'PREFLIGHT_VERIFY'
else
  echo "# SKIP the release notes: docs/specs/ isn't shipped, so a vendored copy has none"
fi
out=$(grep -nE '^##[[:space:]]+Unreleased' "$CORE/CHANGELOG.md" 2>&1)
eq "CHANGELOG.md has no ## Unreleased heading" "$out" ""

finish
