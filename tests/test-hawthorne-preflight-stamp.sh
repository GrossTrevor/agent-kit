#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, literal backticks and {{KEY}}s
# core-stamp-trust T8 (R17, R18, R19, R20, R21, R22, R27): preflight from the trusted stamp inside Claude Code, its two
# health lines, and the prep step. VERIFY_BIN is a stub (mock-verify, ws-verify) that appends a line to a log and
# fails, so any call to it shows; with $VPASS present it passes instead. Every preflight sets CLAUDECODE explicitly
# (CLAUDECODE=1, or env -u CLAUDECODE). On scratch copies of both mocks under $WORK (R25: the committed mocks don't set
# VERIFY_STAMP_TRUSTED), with tests/lib.sh's HOME, the core by path, and no git history of this repo.
#
# What the implementer must produce, as this file pins it:
#   lib/hawthorne/run.sh, cmd_preflight's verify check, on a clean base:
#     - PREFLIGHT_VERIFY=stamp and CLAUDECODE set (R17): VERIFY_BIN is never run.
#         - VERIFY_STAMP_TRUSTED empty (R20): one FAIL line naming VERIFY_STAMP_TRUSTED, even with a matching
#           in-checkout stamp.
#         - kit_stamp_ok "$MAIN" (the trusted stamp of the main checkout, the workspace root in a workspace) passes:
#           an "ok" line holding "recorded" and the stamp file's mtime (hw_mtime) as epoch seconds or as a date
#           (2030-01-01, or date(1)'s "Jan  1 00:00"); preflight passes.
#         - otherwise (missing, stale, or only the in-checkout stamp; R18): a FAIL line naming the stamp, then
#             a line starting "Step 1" (after any indent or **) that holds "bare", "Bash tool call" and "this session";
#             a line holding exactly "<VERIFY_CMD> <VERIFY_FAST_MODE>" after its indent;
#             a line starting "Step 2", with "hawthorne preflight <slugs>" on it or, exactly, on the next line.
#           That FAIL is the only one, and preflight FAILs.
#     - anything else (CLAUDECODE unset; run; the key unset; a bad value such as sometimes; R19, R21): VERIFY_BIN runs
#       once, in the main checkout, and the lines are 0.3.2's ("FAIL  <VC> <FAST> fails on the base: <last line>", or
#       "ok    <its summary line>"), with no "recorded" and no step lines.
#   bin/kit-info health: a FAIL line naming PREFLIGHT_VERIFY and VERIFY_STAMP_TRUSTED for stamp with the key empty
#     (R20); a FAIL line naming PREFLIGHT_VERIFY and the bad value for PREFLIGHT_VERIFY=sometimes (R21); no FAIL line
#     naming PREFLIGHT_VERIFY for run, stamp with the key set, or the key unset.
#   skills/hawthorne/SKILL.md, the "## /hawthorne prep" section (R22): one sentence (text up to ". ") naming
#     PREFLIGHT_VERIFY literally (not as a {{KEY}}), `stamp`, the word bare, the word preflight, and
#     `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}` in backticks. It renders on both mocks with no {{ left, as the mock's
#     `mock-verify fast` and `ws-verify quick`.
# Synthetic data only; every tree is built under $WORK. Scratch branches: trunk. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths, and the trusted stamp is named by one
export CORE TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE AGENT_SKIP_VERIFY_GATE
unset AGENT_VERIFY_SKIP SKIP CORE_HOME KIT_ADAPTER
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
EPOCH=1893456000                                   # 2030-01-01T00:00:00Z: the trusted stamp's mtime, never "now"
TIME_RE='1893456000|2030-01-01|Jan +1 00:00|01 Jan 2030'

# ---- Stubs: claude's --help, and the verify command that logs every call ---------------------------------------------
mkdir -p "$HOME/.claude"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
cat > "$WORK/bin/claude" <<'EOS'
#!/usr/bin/env bash
[[ "${1:-}" == --help ]] && { echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; }
exit 0
EOS
export VLOG="$WORK/verify.log" VPASS="$WORK/verify-pass"
cat > "$WORK/bin/mock-verify" <<'EOS'
#!/usr/bin/env bash
printf '%s %s @ %s\n' "${0##*/}" "$*" "$PWD" >> "$VLOG"
if [[ "${0##*/}" == ws-verify ]]; then w="ws-verify ${1:-quick}:" y=OK n=FAILED; else w="VERIFY ${1:-fast}:" y=PASS n=FAIL; fi
if [[ -f "$VPASS" ]]; then echo "$w $y (stub)"; exit 0; fi
echo "$w $n (stub)"; exit 1
EOS
cp "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
: > "$VLOG"

# ---- Kits: scratch copies of the mocks, PREFLIGHT_VERIFY's committed line dropped, lines appended ---------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  sed -i '/^[[:space:]]*PREFLIGHT_VERIFY[[:space:]]*=/d' "$KIT"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
TDW="$HOME/.local/state/mock-web-kit/stamps" TDS="$HOME/.local/state/mock-workspace-kit/stamps"
TKEY='VERIFY_STAMP_TRUSTED=~/.local/state/mock-web-kit/stamps'
mkkit stamp web PREFLIGHT_VERIFY=stamp "$TKEY"; K_STAMP=$KIT
mkkit stamp-nokey web PREFLIGHT_VERIFY=stamp; K_NOKEY=$KIT
mkkit run web PREFLIGHT_VERIFY=run "$TKEY"; K_RUN=$KIT
mkkit unset web "$TKEY"; K_UNSET=$KIT
mkkit sometimes web PREFLIGHT_VERIFY=sometimes "$TKEY"; K_SOME=$KIT
mkkit ws-stamp workspace PREFLIGHT_VERIFY=stamp VERIFY_STAMP=.agent/ws-stamp "VERIFY_STAMP_TRUSTED=$TDS"; K_WS=$KIT
WS_COMMITTED="$CORE/tests/mocks/workspace/kit/adapter.conf"

# libs <adapter> <body> [args...]: a child bash with the core's libraries loaded against <adapter>, as a hook loads them.
libs() {
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/common.sh" || exit 99; . "$CORE/lib/kit-common.sh" || exit 99
    '"$body" _ "$@"
}
sha() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
spec() {  # spec <adapter> <specs dir> <slug>, from the kit root: requirements and a one-task plan, approved
  local a=$1 dir=$2 slug=$3; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$dir/$slug/plan.md"
  KIT_ADAPTER="$a" "$KS" init "$slug" >/dev/null; KIT_ADAPTER="$a" "$KS" sync "$slug" >/dev/null
  KIT_ADAPTER="$a" "$KS" set "$slug" phase approved >/dev/null
}
trusted() {  # trusted <adapter> <dir>: write the trusted stamp of <dir>'s scope as the record hook would; mtime EPOCH
  local f
  libs "$1" 'kit_trusted_stamp_write "$1"' "$2" || { out="kit_trusted_stamp_write $2"; bad "fixture: the trusted stamp is written"; return 0; }
  f=$(libs "$1" 'kit_trusted_stamp_file "$1"' "$2"); touch -d "@$EPOCH" "$f"
}

# ---- Running preflight and reading the log -----------------------------------------------------------------------------
vlog=""
pf() {  # pf <adapter> <1|unset> <dir> <slug...>: preflight from <dir>, CLAUDECODE set or not; out, rc and vlog
  local a=$1 cc=$2 d=$3; shift 3
  : > "$VLOG"
  if [[ "$cc" == 1 ]]; then out=$(cd "$d" && env KIT_ADAPTER="$a" CLAUDECODE=1 "$HW" preflight "$@" 2>&1); rc=$?
  else out=$(cd "$d" && env -u CLAUDECODE KIT_ADAPTER="$a" "$HW" preflight "$@" 2>&1); rc=$?; fi
  vlog=$(<"$VLOG")
  if (( SHOW )); then printf '\n$ CLAUDECODE=%s hawthorne preflight %s  (in %s)\n%s\n[verify log]\n%s\n' "$cc" "$*" "$d" "$out" "$vlog"; fi
  return 0
}
no_verify() { local keep=$out; out="verify log: $vlog"; eq "$1: verify isn't called" "$vlog" ""; out=$keep; }
verify_once() {  # verify_once <label> <VC FAST> <main>
  local keep=$out; out="verify log: $vlog"
  eq "$1: verify runs once, with the fast mode, in the main checkout" "$vlog" "$2 @ $3"
  out=$keep
}
fails() { grep -c '^FAIL' <<<"$out"; }
pf_ok_file() {  # pf_ok_file <label> <main> <yes|no>
  local have=no
  [[ -f "$2/.agent/hawthorne/preflight-ok" ]] && have=yes
  if [[ "$have" == "$3" ]]; then ok
  elif [[ "$3" == yes ]]; then bad "$1: preflight-ok is written"
  else bad "$1: no preflight-ok is left"; fi
}
# r18 <label> <VC FAST> <slugs>: a FAIL line naming the stamp, then R18's step lines (plan.md, "Settled").
r18() {
  local label=$1 cmd=$2 slugs=$3 i n s1 c s2 s3
  local -a L
  mapfile -t L <<<"$out"; n=${#L[@]}
  for (( i = 0; i < n; i++ )); do
    [[ "${L[i]}" == FAIL* && "${L[i+1]:-}" =~ ^[[:space:]]*(\*\*)?Step\ 1 ]] && break
  done
  if (( i >= n )); then bad "$label: a FAIL line is followed by a line starting Step 1 (R18)"; return 0; fi
  if grep -qi stamp <<<"${L[i]}"; then ok; else bad "$label: the FAIL line names the stamp: ${L[i]}"; fi
  s1=${L[i+1]}
  if [[ "$s1" =~ (^|[^A-Za-z])[Bb]are([^A-Za-z]|$) && "$s1" == *"Bash tool call"* && "$s1" == *"this session"* ]]; then ok
  else bad "$label: Step 1 says to run the bare command as a Bash tool call in this session: $s1"; fi
  c=${L[i+2]:-}; c=${c#"${c%%[![:space:]]*}"}
  eq "$label: the line after Step 1 is exactly the bare command, after its indent" "$c" "$cmd"
  s2=${L[i+3]:-}; s3=${L[i+4]:-}; s3=${s3#"${s3%%[![:space:]]*}"}
  if [[ "$s2" =~ ^[[:space:]]*(\*\*)?Step\ 2 ]]; then ok; else bad "$label: then a line starting Step 2: $s2"; fi
  if [[ "$s2" == *"hawthorne preflight $slugs"* || "$s3" == "hawthorne preflight $slugs" ]]; then ok
  else bad "$label: Step 2 says to rerun hawthorne preflight $slugs: $s2 / $s3"; fi
}
stamp_fail() {  # stamp_fail <label> <adapter> <dir> <main> <VC FAST> <slug>: CLAUDECODE=1, the stamp doesn't match
  pf "$2" 1 "$3" "$6"
  code "$1: preflight FAILs" 1
  r18 "$1" "$5" "$6"
  eq "$1: and that FAIL is the only one" "$(fails)" 1
  hasnt "$1: no line says recorded" 'recorded'
  has "$1: preflight: FAIL" '^preflight: FAIL'
  no_verify "$1"
  pf_ok_file "$1" "$4" no
}
stamp_pass() {  # stamp_pass <label> <adapter> <dir> <main> <slug>: CLAUDECODE=1, a matching trusted stamp
  pf "$2" 1 "$3" "$5"
  code "$1: preflight passes" 0
  has "$1: an ok line says when it was recorded" "^ok +.*recorded.*($TIME_RE)"
  hasnt "$1: no FAIL line" '^FAIL'
  hasnt "$1: no step lines" '^[[:space:]]*(\*\*)?Step [12]'
  has "$1: preflight: PASS" '^preflight: PASS'
  no_verify "$1"
  pf_ok_file "$1" "$4" yes
}
as_032() {  # as_032 <label> <adapter> <1|unset> <dir> <main> <VC FAST> <slug> <pass line ERE>: verify runs, as 0.3.2
  rm -f "$VPASS"
  pf "$2" "$3" "$4" "$7"
  code "$1, verify failing: preflight FAILs" 1
  verify_once "$1, verify failing" "$6" "$5"
  has "$1, verify failing: 0.3.2's line" "^FAIL +$6 fails on the base: .*\(stub\)\$"
  eq "$1, verify failing: and that FAIL is the only one" "$(fails)" 1
  hasnt "$1, verify failing: no line says recorded" 'recorded'
  hasnt "$1, verify failing: no step lines" '^[[:space:]]*(\*\*)?Step [12]'
  pf_ok_file "$1, verify failing" "$5" no
  : > "$VPASS"
  pf "$2" "$3" "$4" "$7"
  code "$1, verify passing: preflight passes" 0
  verify_once "$1, verify passing" "$6" "$5"
  has "$1, verify passing: 0.3.2's ok line is verify's summary" "^ok +$8"
  hasnt "$1, verify passing: no line says recorded" 'recorded'
  pf_ok_file "$1, verify passing" "$5" yes
  rm -f "$VPASS"
}
health() {  # health <adapter> <dir>: kit-info health --no-verify from <dir>, outside Claude Code
  out=$(cd "$2" && env -u CLAUDECODE KIT_ADAPTER="$1" "$KI" health --no-verify 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health --no-verify  (%s)\n%s\n' "${1#"$WORK"/}" "$out"; fi
  return 0
}

# =====================================================================================================================
# The web mock: one repo
# =====================================================================================================================
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/src"
printf 'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\n' > "$RW/.kit/mock.conf"
printf '.agent/\n.claude/worktrees/\n.claude/settings.json\n.claude/settings.local.json\n' > "$RW/.git/info/exclude"
printf 'export const one = 1;\n' > "$RW/src/app.js"; commit "$RW" kit
(cd "$RW" && spec "$K_STAMP" docs/specs pfweb); commit "$RW" "spec pfweb"
WVC="mock-verify fast" WPASS='VERIFY fast: PASS \(stub\)'

# ---- Controls: the fixture itself ------------------------------------------------------------------------------------
tf=$(libs "$K_STAMP" 'kit_trusted_stamp_file "$1"' "$RW")
eq "fixture: the web trusted stamp is <dir>/<sha256 of the repo root>" "$tf" "$TDW/$(sha "$RW")"
out=$(git -C "$RW" status --porcelain --untracked-files=all)
eq "fixture: the web repo is clean, on trunk" "$out$(git -C "$RW" symbolic-ref --short HEAD)" "trunk"

# ---- stamp, CLAUDECODE=1: the trusted stamp, never a build (R17, R18) -------------------------------------------------
rm -rf "$TDW"; rm -f "$RW/.agent/verify-stamp"
stamp_fail "web stamp, no stamp at all" "$K_STAMP" "$RW" "$RW" "$WVC" pfweb
libs "$K_STAMP" 'kit_stamp_write "$1"' "$RW" || { out="kit_stamp_write"; bad "fixture: the in-checkout stamp is written"; }
stamp_fail "web stamp, only the in-checkout stamp (it matches)" "$K_STAMP" "$RW" "$RW" "$WVC" pfweb
trusted "$K_STAMP" "$RW"
stamp_pass "web stamp, a matching trusted stamp" "$K_STAMP" "$RW" "$RW" pfweb
stamp_pass "web stamp, a matching trusted stamp, from a subdirectory" "$K_STAMP" "$RW/src" "$RW" pfweb
rm -f "$RW/.agent/verify-stamp"
stamp_pass "web stamp, a matching trusted stamp and no in-checkout stamp" "$K_STAMP" "$RW" "$RW" pfweb
# Stale: the base moves on after the record; the in-checkout stamp is rewritten for the new tree, which doesn't help.
printf 'export const later = 2;\n' > "$RW/src/later.js"; commit "$RW" later
libs "$K_STAMP" 'kit_stamp_write "$1"' "$RW"
out=$(cat "$tf" 2>&1)
if [[ "$out" != "$(libs "$K_STAMP" 'kit_scope_fingerprint "$1"' "$RW")" ]]; then ok; else bad "fixture: the trusted stamp is stale after the commit"; fi
stamp_fail "web stamp, a stale trusted stamp (and a matching in-checkout one)" "$K_STAMP" "$RW" "$RW" "$WVC" pfweb
# A malformed trusted file (two lines) counts as no match either.
{ libs "$K_STAMP" 'kit_scope_fingerprint "$1"' "$RW"; echo extra; } > "$tf"
stamp_fail "web stamp, a trusted file with a second line" "$K_STAMP" "$RW" "$RW" "$WVC" pfweb
trusted "$K_STAMP" "$RW"
stamp_pass "web stamp, re-recorded after the commit" "$K_STAMP" "$RW" "$RW" pfweb

# ---- stamp, CLAUDECODE unset: verify runs as 0.3.2 does, even with a matching trusted stamp (R19) --------------------
as_032 "web stamp, CLAUDECODE unset, a matching trusted stamp" "$K_STAMP" unset "$RW" "$RW" "$WVC" pfweb "$WPASS"
rm -f "$tf"
as_032 "web stamp, CLAUDECODE unset, no trusted stamp" "$K_STAMP" unset "$RW" "$RW" "$WVC" pfweb "$WPASS"
trusted "$K_STAMP" "$RW"

# ---- run, and the key unset: verify runs, as 0.3.2 (R16) -------------------------------------------------------------
as_032 "web run, CLAUDECODE=1, a matching trusted stamp" "$K_RUN" 1 "$RW" "$RW" "$WVC" pfweb "$WPASS"
as_032 "web run, CLAUDECODE unset" "$K_RUN" unset "$RW" "$RW" "$WVC" pfweb "$WPASS"
as_032 "web PREFLIGHT_VERIFY unset, CLAUDECODE=1, a matching trusted stamp" "$K_UNSET" 1 "$RW" "$RW" "$WVC" pfweb "$WPASS"
as_032 "web mock as committed (run), CLAUDECODE=1" "$CORE/tests/mocks/web/kit/adapter.conf" 1 "$RW" "$RW" "$WVC" pfweb "$WPASS"

# ---- stamp with VERIFY_STAMP_TRUSTED empty: FAIL naming it; the in-checkout stamp doesn't help (R20) -----------------
libs "$K_NOKEY" 'kit_stamp_write "$1"' "$RW"
out=$(libs "$K_NOKEY" 'kit_stamp_ok "$1" && echo matches' "$RW")
eq "fixture: with the key empty, the in-checkout stamp matches" "$out" matches
pf "$K_NOKEY" 1 "$RW" pfweb
code "web stamp, key empty, CLAUDECODE=1: preflight FAILs" 1
has "web stamp, key empty: a FAIL line names VERIFY_STAMP_TRUSTED" '^FAIL .*VERIFY_STAMP_TRUSTED'
eq "web stamp, key empty: and that FAIL is the only one" "$(fails)" 1
hasnt "web stamp, key empty: no line says recorded" 'recorded'
hasnt "web stamp, key empty: no ok line accepts the in-checkout stamp" '^ok .*([Ss]tamp|VERIFY fast)'
no_verify "web stamp, key empty"
pf_ok_file "web stamp, key empty" "$RW" no
rm -f "$RW/.agent/verify-stamp"
as_032 "web stamp, key empty, CLAUDECODE unset" "$K_NOKEY" unset "$RW" "$RW" "$WVC" pfweb "$WPASS"

# ---- a value that is neither run nor stamp: preflight acts as run (R21) ----------------------------------------------
as_032 "web sometimes, CLAUDECODE=1, a matching trusted stamp" "$K_SOME" 1 "$RW" "$RW" "$WVC" pfweb "$WPASS"

# ---- kit-info health: the two FAIL lines (R20, R21) ------------------------------------------------------------------
health "$K_RUN" "$RW"
code "health, run with the key set: exits 0 (the control)" 0
hasnt "health, run: no FAIL names PREFLIGHT_VERIFY" '^FAIL .*PREFLIGHT_VERIFY'
health "$CORE/tests/mocks/web/kit/adapter.conf" "$RW"
code "health, the web mock as committed: exits 0 (the control)" 0
health "$K_NOKEY" "$RW"
code "health, stamp with VERIFY_STAMP_TRUSTED empty: exits 1" 1
has "health, stamp with the key empty: a FAIL line names PREFLIGHT_VERIFY and VERIFY_STAMP_TRUSTED" \
  '^FAIL .*(PREFLIGHT_VERIFY.*VERIFY_STAMP_TRUSTED|VERIFY_STAMP_TRUSTED.*PREFLIGHT_VERIFY)'
health "$K_SOME" "$RW"
code "health, PREFLIGHT_VERIFY=sometimes: exits 1" 1
has "health, sometimes: a FAIL line names PREFLIGHT_VERIFY and the value" '^FAIL .*PREFLIGHT_VERIFY.*sometimes'
health "$K_STAMP" "$RW"
hasnt "health, stamp with the key set: no FAIL names PREFLIGHT_VERIFY" '^FAIL .*PREFLIGHT_VERIFY'
health "$K_UNSET" "$RW"
hasnt "health, the key unset: no FAIL names PREFLIGHT_VERIFY" '^FAIL .*PREFLIGHT_VERIFY'

# =====================================================================================================================
# The workspace mock: the workspace root's trusted stamp is the one read
# =====================================================================================================================
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for r in pkga pkgb; do
  new_git "$W/src/$r" trunk; printf 'export const %s = 1;\n' "$r" > "$W/src/$r/app.js"
  printf '.claude/worktrees/\n' > "$W/src/$r/.git/info/exclude"; commit "$W/src/$r" app
done
(cd "$W" && spec "$K_WS" specs pfws)
SVC="ws-verify quick" SPASS='ws-verify quick: OK \(stub\)'
tfs=$(libs "$K_WS" 'kit_trusted_stamp_file "$1"' "$W")
eq "fixture: the workspace trusted stamp is <dir>/<sha256 of the workspace root>" "$tfs" "$TDS/$(sha "$W")"
eq "fixture: and a repo's directory resolves to the same file" "$(libs "$K_WS" 'kit_trusted_stamp_file "$1"' "$W/src/pkga")" "$tfs"

rm -rf "$TDS"
stamp_fail "workspace stamp, no trusted stamp" "$K_WS" "$W" "$W" "$SVC" pfws
# A file named for one repo's path, holding the workspace's fingerprint, then the repo's own: neither is the root's.
mkdir -p "$TDS"; chmod 700 "$TDS"
libs "$K_WS" 'kit_scope_fingerprint "$1"' "$W" > "$TDS/$(sha "$W/src/pkga")"
stamp_fail "workspace stamp, a file named for src/pkga with the workspace fingerprint" "$K_WS" "$W" "$W" "$SVC" pfws
libs "$K_WS" 'kc_repo_fingerprint "$1"' "$W/src/pkga" > "$TDS/$(sha "$W/src/pkga")"
stamp_fail "workspace stamp, a file named for src/pkga with its own fingerprint" "$K_WS" "$W" "$W" "$SVC" pfws
libs "$K_WS" 'kit_stamp_write "$1"' "$W" || { out="kit_stamp_write $W"; bad "fixture: the workspace in-checkout stamp is written"; }
stamp_fail "workspace stamp, only the in-checkout stamp" "$K_WS" "$W" "$W" "$SVC" pfws
trusted "$K_WS" "$W"
stamp_pass "workspace stamp, the root's trusted stamp" "$K_WS" "$W" "$W" pfws
stamp_pass "workspace stamp, the root's trusted stamp, from inside src/pkga" "$K_WS" "$W/src/pkga" "$W" pfws
printf 'export const later = 2;\n' > "$W/src/pkgb/later.js"; commit "$W/src/pkgb" later
stamp_fail "workspace stamp, stale after a commit in src/pkgb" "$K_WS" "$W" "$W" "$SVC" pfws
trusted "$K_WS" "$W"
as_032 "workspace stamp, CLAUDECODE unset, a matching trusted stamp" "$K_WS" unset "$W" "$W" "$SVC" pfws "$SPASS"
as_032 "workspace mock as committed (key unset), CLAUDECODE=1" "$WS_COMMITTED" 1 "$W" "$W" "$SVC" pfws "$SPASS"
health "$K_WS" "$W"
hasnt "health, workspace stamp with the key set: no FAIL names PREFLIGHT_VERIFY" '^FAIL .*PREFLIGHT_VERIFY'
health "$WS_COMMITTED" "$W"
hasnt "health, the workspace mock as committed: no FAIL names PREFLIGHT_VERIFY" '^FAIL .*PREFLIGHT_VERIFY'

# =====================================================================================================================
# skills/hawthorne/SKILL.md: the prep step (R22)
# =====================================================================================================================
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
prep() { awk '/^## \/hawthorne prep/ { f = 1; next } f && /^## / { exit } f { print }' "$1"; }
sentences() { flat | sed 's/\. /.\n/g'; }
# r22 <label> <file> <bare command as the text shows it>: one sentence of the prep section names it all
r22() {
  local s
  s=$(prep "$2" | sentences | while IFS= read -r l; do
    [[ "$l" == *PREFLIGHT_VERIFY* && "$l" != *'{{PREFLIGHT_VERIFY}}'* && "$l" == *'`stamp`'* && "$l" == *"\`$3\`"* ]] || continue
    [[ "$l" =~ (^|[^A-Za-z])bare([^A-Za-z]|$) && "$l" =~ (^|[^A-Za-z_])preflight([^A-Za-z_]|$) ]] || continue
    printf '%s\n' "$l"
  done)
  out=$(prep "$2" | flat)
  if [[ -n "$s" ]]; then ok
  else bad "$1: a prep-step sentence names PREFLIGHT_VERIFY, \`stamp\`, bare, preflight and \`$3\` (R22)"; fi
}
SKILL="$CORE/skills/hawthorne/SKILL.md"
r22 "the source" "$SKILL" '{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}'
for m in web workspace; do
  R="$WORK/hawthorne-$m.md"
  out=$(env KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" "$KI" render "$SKILL" 2>&1 > "$R"); rc=$?
  code "the $m mock: the skill renders" 0
  out=$(grep -n '{{' "$R")
  eq "the $m mock: no {{ is left in the render" "$out" ""
  if [[ $m == web ]]; then r22 "the web render" "$R" "$WVC"; else r22 "the workspace render" "$R" "$SVC"; fi
done

finish
