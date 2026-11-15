#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the snippets are literal shell text for the sourced libraries: nothing in them may expand
# Test evidence, untested accounting, tool hints and the verify stamp (core-verify T4: R5, R9, R10, R14, R16, R17),
# on a $WORK copy of the web mock with no stacks (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped,
# plan.md "Pin the mock lines you depend on"). Driver runs call the core's driver by path ("$CORE/bin/agent-verify"),
# in scratch git repos under $WORK; the cases that aren't about the command source the libraries the way the driver
# does and call one function. Tools are stubs in $WORK/bin; nothing reaches the network. Synthetic data only.
#   - R9: a PASS of fast and of full writes <root>/.agent/verify-stamp (the mock's VERIFY_STAMP) holding exactly
#     kit_scope_fingerprint <root> and a newline, with no .tmp. file left; modes.sh writes it only through
#     kit_stamp_write. VERIFY_STAMP empty: no stamp, and the note that the Stop gate is off (core-workflow D-11: A).
#     Outside a kit-enabled root: no stamp, still PASS. An unwritable stamp directory: FAIL at "write the verify
#     stamp", naming the path;
#   - [PROPERTY] R10 over 50 seeded AGENT_VERIFY_SKIP values, through the driver: anything besides spaces writes no
#     stamp (an existing one is left byte for byte, mtime too) and warns that the gate still wants a run without it;
#     spaces only write it. A FAIL leaves an existing stamp as it was;
#   - R14: no stacks and changed source: the one warning, every changed source file counted as untested, never
#     "PASS (nothing to check)" alone, and the stamp still written. Nothing changed: no warning;
#   - R16, sourced: TEST_LOGS (each must show results) and OPTIONAL_TEST_LOGS (EXTRA_FAST_CMD's: counts when it shows
#     results, needn't), tests_check's step "test evidence in test output", REQUIRE_TESTS=0, TEST_EVIDENCE_REGEX
#     replacing the default, each default form (vitest, jest, pytest, playwright, node's runner, unittest), and
#     .agent/last-tests as "yes|partial|no <YYYY-MM-DD HH:MM:SS> <mode>";
#   - R17's write side: .agent/verify/untested.txt holds the tree's fingerprint and each untested item, and a later
#     run with nothing untested leaves none of the old items;
#   - R5, sourced: reinstall_hint asks the kit's kit_tool_hint first (the mock's line for mocktool) and falls back to
#     the core's hint when the kit's function exits 3 or doesn't exist; need prints the hint; no hook asks it.
# Answers ported from the web kit's lib/vlib/{common,modes}.sh and pinned here: the evidence forms, the
# yes/partial/no rule, last-tests' date format, OPTIONAL_TEST_LOGS for EXTRA_FAST_CMD, write_stamp's warning
# ("the Stop gate still wants a run without it"), and need's "<tool>: <why>" and "fix: <hint>" lines.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS
R14_WARN='no stack module checks this repo: nothing was typechecked, linted or tested'
R10_WARN='the Stop gate still wants a run without it'
GATE_OFF='Stop gate is off'
STAMP_FAIL='FAIL — at "write the verify stamp"'
EV_FAIL='FAIL — at "test evidence in test output"'
LAST_RE='^(yes|partial|no) [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} (fast|full)$'
MOCK_HINT='mocktool: install it with the mock installer'

# ---- The kits: the web mock, verify lists dropped; and three variants ----------------------------------------------
mkkit() {  # mkkit <name> [<extra adapter line>...]: $WORK/<name>/kit, the web mock's kit without its verify lists
  local d="$WORK/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
KIT_MAIN=$(mkkit mk 'VERIFY_STAMP=.agent/verify-stamp') || exit 2      # the mock's own value, as committed
KIT_NOSTAMP=$(mkkit mk-nostamp) || exit 2                               # VERIFY_STAMP emptied (D-11)
KIT_RO=$(mkkit mk-ro 'VERIFY_STAMP=.agent/ro/verify-stamp') || exit 2   # a stamp directory the test can lock
KIT_NOSH=$(mkkit mk-nosh 'VERIFY_STAMP=.agent/verify-stamp') || exit 2  # no adapter.sh: no kit_tool_hint
rm -f "${KIT_NOSH%/*}/adapter.sh"
export KIT_ADAPTER=$KIT_MAIN
v=$(grep -E '^VERIFY_STAMP=' "$CORE/tests/mocks/web/kit/adapter.conf")
eq "the web mock's VERIFY_STAMP is .agent/verify-stamp (the value the stamp cases use)" "$v" 'VERIFY_STAMP=.agent/verify-stamp'

# ---- Stubs ---------------------------------------------------------------------------------------------------------
# vstub: EXTRA_FAST_CMD's only tool. "ok" prints a default evidence form; "quiet" prints no test result.
cat > "$WORK/bin/vstub" <<'EOF'
#!/usr/bin/env bash
case ${1:-} in
  ok) echo "vstub ok: 3 passed" ;;
  quiet) echo "vstub: built, nothing else to say" ;;
  *) echo "vstub: unknown $*"; exit 1 ;;
esac
EOF
chmod +x "$WORK/bin/vstub"

# ---- Helpers -------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <args...>: the core's driver in <dir>; colours stripped in $out, exit in $rc
  local d=$1 raw; shift
  raw=$(cd "$d" && "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
mkrepo() {  # mkrepo <name> [<config line>...]: a kit-enabled repo at $WORK/<name>, its .kit/mock.conf committed
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm config || return 2
  printf '%s\n' "$d"
}
FP="$WORK/fp.sh"
cat > "$FP" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
kit_scope_fingerprint "$1"
EOF
fp_of() { bash "$FP" "$1" 2>/dev/null; }  # fp_of <dir>: kit_scope_fingerprint, under the current KIT_ADAPTER
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
OLD=1000000000   # a fixed, synthetic mtime (2001) for "the stamp wasn't touched"
stamp_is_fp() {  # stamp_is_fp <label> <stamp> <root>: the stamp is exactly kit_scope_fingerprint <root> and a newline
  local f=$2 want got n
  want=$(fp_of "$3")
  if [[ ! -f "$f" ]]; then out="(no file $f)"$'\n'"$out"; bad "$1: no stamp at $f"; return 0; fi
  got=$(cat "$f"); n=$(wc -c < "$f" | tr -d ' ')
  if [[ "$want" =~ ^[0-9a-f]{64}$ && "$got" == "$want" && "$n" == 65 ]]; then ok
  else out="stamp: $got ($n bytes)"$'\n'"kit_scope_fingerprint: $want"; bad "$1: the stamp holds kit_scope_fingerprint and a newline"; fi
}
no_tmp() {  # no_tmp <label> <dir>: no <stamp>.tmp.* left in <dir>
  local t=("$2"/*.tmp.*)
  if (( ${#t[@]} == 0 )); then ok; else out="${t[*]}"; bad "$1: no .tmp. file left"; fi
}
no_file() { if [[ -e "$2" ]]; then out="$(ls -la "$2")"$'\n'"$out"; bad "$1 (found $2)"; else ok; fi; }
summary() { grep -E 'VERIFY [a-z0-9]+: (PASS|FAIL)' <<<"$out" | tail -n1; }

# The driver's libraries, sourced as bin/agent-verify sources them. h.sh <root> <snippet>: exports env.tsv's
# KEY<TAB>value lines, cds to <root>, sources lib/adapter.sh, lib/common.sh, lib/kit-common.sh and every lib/verify/*.sh
# with the driver's variables set (MODE from H_MODE, fast by default), then sources <snippet>.
H="$WORK/h.sh"
cat > "$H" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT=$1; H_SNIP=$2
if [[ -f "$ROOT/env.tsv" ]]; then while IFS=$'\t' read -r h_k h_v; do export "$h_k=$h_v"; done < "$ROOT/env.tsv"; fi
cd "$ROOT" || exit 2
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
MODE=${H_MODE:-fast}; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$ROOT/.agent/logs"
mkdir -p "$LOGDIR"
for h_f in "$CORE"/lib/verify/*.sh; do . "$h_f"; done
. "$H_SNIP"
EOF
chmod +x "$H"
hrun() {  # hrun <root> <snippet text>: h.sh on a snippet; output in $out (colours stripped)
  local raw
  printf '%s\n' "$2" > "$1/snip.sh"
  raw=$(bash "$H" "$1" "$1/snip.sh" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ h.sh %s\n%s\n' "$1" "$out"; fi
  return 0
}
hroot() { local d="$WORK/h/$1"; rm -rf "$d"; mkdir -p "$d/.kit" "$d/.agent" || return 2; : > "$d/env.tsv"; printf '%s\n' "$d"; }

for f in evidence.sh tools.sh; do
  if [[ -f "$CORE/lib/verify/$f" ]]; then ok; else out=""; bad "lib/verify/$f exists (design.md's layout)"; fi
done

# =================================================================================================================
# R9: a PASS of fast and of full writes the stamp, through kit_stamp_write, and leaves no temporary file
R=$(mkrepo r-pass 'EXTRA_FAST_CMD=vstub ok' 'SKIP="semgrep gitleaks"') || exit 2
av "$R" fast
code "fast PASS: exit 0" 0
has "fast: PASS" 'VERIFY fast: PASS'
stamp_is_fp "fast PASS" "$R/.agent/verify-stamp" "$R"
no_tmp "fast PASS" "$R/.agent"
hasnt "fast PASS with VERIFY_STAMP set: no gate-off note" "$GATE_OFF"
rm -f "$R/.agent/verify-stamp"
av "$R" full
code "full PASS: exit 0" 0
has "full: PASS" 'VERIFY full: PASS'
stamp_is_fp "full PASS" "$R/.agent/verify-stamp" "$R"
no_tmp "full PASS" "$R/.agent"
# a stale stamp (source edited since) is replaced by the new fingerprint on the next PASS
printf 'x\n' > "$R/app.sh"
printf '%064d\n' 0 > "$R/.agent/verify-stamp"
av "$R" fast
stamp_is_fp "a PASS after a source edit replaces a stale stamp" "$R/.agent/verify-stamp" "$R"

# Static: the stamp is written in modes.sh's write_stamp, only through kit_stamp_write; nothing else names or writes it
M="$CORE/lib/verify/modes.sh"
src=$(cat "$M" 2>/dev/null)
out=$src
has "modes.sh defines write_stamp" '(^|[[:space:]])write_stamp[[:space:]]*\(\)'
has "modes.sh calls kit_stamp_write" 'kit_stamp_write[[:space:]]+"?\$'
files=("$CORE"/lib/verify/*.sh "$AV")
hits=$(grep -nE 'kit_stamp_write' "${files[@]}" 2>/dev/null | grep -vF "$M:")
out=$hits; if [[ -z "$hits" ]]; then ok; else bad "only modes.sh calls kit_stamp_write"; fi
hits=$(grep -nE 'verify-stamp' "${files[@]}" 2>/dev/null)
out=$hits; if [[ -z "$hits" ]]; then ok; else bad "no driver file names the stamp's path itself (it comes from kit_stamp_file)"; fi
hits=$(grep -nE 'kit_stamp_file' "${files[@]}" 2>/dev/null | grep -E '>|(^|[^a-z_])(mv|cp|tee|touch|install|ln|dd|truncate)[[:space:]]')
out=$hits; if [[ -z "$hits" ]]; then ok; else bad "no line writes, moves or touches kit_stamp_file's path directly"; fi
hits=$(grep -nE 'VERIFY_STAMP' "${files[@]}" 2>/dev/null | grep -E '>|(^|[^a-z_])(mv|cp|tee|touch|install|ln|dd|truncate)[[:space:]]')
out=$hits; if [[ -z "$hits" ]]; then ok; else bad "no line writes VERIFY_STAMP's path directly"; fi

# VERIFY_STAMP emptied: no stamp, and the note that the Stop gate is off (D-11: A), in fast and in full
R=$(mkrepo r-nostamp 'EXTRA_FAST_CMD=vstub ok' 'SKIP="semgrep gitleaks"') || exit 2
for m in fast full; do
  KIT_ADAPTER=$KIT_NOSTAMP av "$R" "$m"
  code "VERIFY_STAMP empty, $m: still exit 0" 0
  has "VERIFY_STAMP empty, $m: still PASS" "VERIFY $m: PASS"
  has "VERIFY_STAMP empty, $m: the note that the Stop gate is off" "$GATE_OFF"
  hasnt "VERIFY_STAMP empty, $m: not a stamp-write failure" 'write the verify stamp'
  no_file "VERIFY_STAMP empty, $m: no stamp at the mock's old path" "$R/.agent/verify-stamp"
  st=("$R"/.agent/*stamp* "$R"/*stamp*)
  if (( ${#st[@]} == 0 )); then ok; else out="${st[*]}"; bad "VERIFY_STAMP empty, $m: no stamp anywhere (no fallback path)"; fi
done

# Outside a kit-enabled root: no stamp, still PASS
new_git "$WORK/r-off" || exit 2
EXTRA_FAST_CMD="vstub ok" av "$WORK/r-off" fast
code "not kit-enabled: exit 0" 0
has "not kit-enabled: still PASS" 'VERIFY fast: PASS'
hasnt "not kit-enabled: not a stamp-write failure" 'write the verify stamp'
no_file "not kit-enabled: no stamp" "$WORK/r-off/.agent/verify-stamp"
st=("$WORK"/r-off/.agent/*stamp*)
if (( ${#st[@]} == 0 )); then ok; else out="${st[*]}"; bad "not kit-enabled: no stamp anywhere"; fi

# An unwritable stamp directory: FAIL at "write the verify stamp", naming the path; nothing half-written
R=$(mkrepo r-ro 'EXTRA_FAST_CMD=vstub ok') || exit 2
mkdir -p "$R/.agent/ro" || exit 2
chmod 555 "$R/.agent/ro"
if [[ -w "$R/.agent/ro" ]]; then
  echo "# the stamp directory stays writable after chmod 555 (running as root?): unwritable-stamp cases NOT RUN"
else
  KIT_ADAPTER=$KIT_RO av "$R" fast
  code "an unwritable stamp directory: exit 1" 1
  has "an unwritable stamp directory: FAIL at \"write the verify stamp\"" "VERIFY fast: $STAMP_FAIL"
  if grep -qF -- "$R/.agent/ro/verify-stamp" <<<"$out"; then ok; else bad "the stamp-write failure names the path ($R/.agent/ro/verify-stamp)"; fi
  c=$(grep -cE 'VERIFY [a-z0-9]+: (PASS|FAIL)' <<<"$out")
  eq "the stamp-write failure: exactly one summary line" "$c" 1
  hasnt "the stamp-write failure: no PASS line" 'VERIFY fast: PASS'
  no_file "the stamp-write failure: no stamp" "$R/.agent/ro/verify-stamp"
  no_tmp "the stamp-write failure" "$R/.agent/ro"
fi
chmod 755 "$R/.agent/ro"

# =================================================================================================================
# [PROPERTY] R10: AGENT_VERIFY_SKIP with anything besides spaces writes no stamp, leaves an existing one as it was,
# and warns that the gate still wants a run without it; spaces only write it. Each case is one real driver run.
R=$(mkrepo r-r10 'EXTRA_FAST_CMD=vstub ok') || exit 2
ST="$R/.agent/verify-stamp"
FP10=""
TOKS=(lint test build mutation semgrep gitleaks install typecheck e2e extra ruff x1 zz-9 'a.b' ',')
RANDOM=5113
r10_bad=0 r10_first="" r10_blank=0 r10_set=0
for ((it = 1; it <= 50; it++)); do
  case $((RANDOM % 8)) in
    0|1) val=$(printf '%*s' $((RANDOM % 5)) ''); blank=1 ;;          # "" or 1-4 spaces
    2) val=$'\t'; blank=0 ;;                                         # a tab is not a space
    *) val=""; blank=0
       for ((j = 0; j <= RANDOM % 3; j++)); do
         val+=$(printf '%*s' $((RANDOM % 3)) '')${TOKS[RANDOM % ${#TOKS[@]}]}
       done
       val+=$(printf '%*s' $((RANDOM % 3)) '') ;;
  esac
  pre=$((RANDOM % 2))
  rm -f "$ST"
  if (( pre )); then
    printf 'stale-%s-%s\n' "$it" "$RANDOM" > "$ST"; touch -d "@$OLD" "$ST"; cp -p "$ST" "$WORK/r10-before"
  fi
  AGENT_VERIFY_SKIP=$val av "$R" fast
  why=""
  [[ "$rc" == 0 ]] || why+="exit $rc; "
  grep -qE 'VERIFY fast: PASS' <<<"$out" || why+="no PASS line; "
  if (( blank )); then
    r10_blank=$((r10_blank + 1))
    [[ -n "$FP10" ]] || FP10=$(fp_of "$R")
    if [[ ! -f "$ST" ]]; then why+="spaces only, but no stamp; "
    elif [[ "$(cat "$ST")" != "$FP10" ]]; then why+="spaces only: the stamp isn't the fingerprint ($(cat "$ST")); "; fi
    ! grep -qF -- "$R10_WARN" <<<"$out" || why+="spaces only, but warned that the gate still wants a run; "
  else
    r10_set=$((r10_set + 1))
    if (( pre )); then
      cmp -s "$ST" "$WORK/r10-before" || why+="the existing stamp changed: $(cat "$ST" 2>/dev/null || echo '(gone)'); "
      [[ "$(mtime "$ST")" == "$OLD" ]] || why+="the existing stamp was touched (mtime $(mtime "$ST")); "
    else
      [[ ! -e "$ST" ]] || why+="a stamp was written: $(cat "$ST"); "
    fi
    grep -qF -- "$R10_WARN" <<<"$out" || why+="no warning that the Stop gate still wants a run without it; "
  fi
  if [[ -n "$why" ]]; then
    r10_bad=$((r10_bad + 1))
    [[ -n "$r10_first" ]] || r10_first="case $it: AGENT_VERIFY_SKIP=$(printf '%q' "$val") pre-existing stamp: $pre: $why"$'\n'"$out"
  fi
done
if (( r10_bad == 0 )); then ok; else out=$r10_first; bad "[PROPERTY] R10: $r10_bad of 50 seeded AGENT_VERIFY_SKIP values broke the stamp rule"; fi
if (( r10_blank >= 5 && r10_set >= 5 )); then ok; else out="blank $r10_blank, set $r10_set"; bad "[PROPERTY] R10: the seed covers both sides (at least 5 each)"; fi

# A failing run never writes or touches the stamp: a step's FAIL, and an evidence FAIL
AGENT_VERIFY_SKIP="" av "$R" fast
stamp_is_fp "a clean PASS before the FAIL cases" "$ST" "$R"
touch -d "@$OLD" "$ST"; cp -p "$ST" "$WORK/fail-before"
printf 'edited\n' > "$R/src.sh"   # the stamp is stale now; a FAIL must still leave it alone
for cmd in false 'vstub quiet'; do
  EXTRA_FAST_CMD=$cmd av "$R" fast
  code "EXTRA_FAST_CMD=$cmd: exit 1" 1
  has "EXTRA_FAST_CMD=$cmd: FAIL" 'VERIFY fast: FAIL'
  if cmp -s "$ST" "$WORK/fail-before"; then ok; else out="$(cat "$ST" 2>/dev/null || echo '(gone)')"; bad "after a FAIL (EXTRA_FAST_CMD=$cmd) the stamp is byte for byte the same"; fi
  eq "after a FAIL (EXTRA_FAST_CMD=$cmd) the stamp's mtime is the same" "$(mtime "$ST")" "$OLD"
  no_tmp "after a FAIL (EXTRA_FAST_CMD=$cmd)" "$R/.agent"
done

# =================================================================================================================
# R14 (no stacks), R17's write side: changed source is counted untested, warned once, and recorded with the fingerprint
R=$(mkrepo r-r14 'SKIP="semgrep gitleaks"') || exit 2
mkdir -p "$R/src" "$R/docs" || exit 2
printf 'one\n' > "$R/src/a.js"; printf 'gone\n' > "$R/src/c.sh"
git -C "$R" add -A; git -C "$R" commit -qm source
av "$R" fast
has "nothing changed: PASS (nothing to check)" 'VERIFY fast: PASS \(nothing to check\)'
hasnt "nothing changed: no R14 warning" "$R14_WARN"
hasnt "nothing changed: no untested clause" 'untested:'
printf 'two\n' >> "$R/src/a.js"          # modified
printf 'x = 1\n' > "$R/src/b.py"         # untracked
rm -f "$R/src/c.sh"                      # deleted
printf 'notes\n' > "$R/docs/notes.md"    # excluded (FINGERPRINT_EXCLUDE): not source
printf 'more\n' >> "$R/README.md"        # excluded (*.md)
for m in fast full; do
  av "$R" "$m"
  code "R14 $m: no stacks, source changed: exit 0" 0
  if grep -qF -- "$R14_WARN" <<<"$out"; then ok; else bad "R14 $m: the warning \"$R14_WARN\""; fi
  s=$(summary)
  out=$s
  has "R14 $m: every changed source file is counted untested (3 files)" "^VERIFY $m: PASS \([0-9]+ steps; untested: 3 files\)"
  hasnt "R14 $m: never PASS (nothing to check)" 'nothing to check'
  hasnt "R14 $m: no package count without a package" 'packages'
done
stamp_is_fp "R14: the stamp is still written (as for any untested item)" "$R/.agent/verify-stamp" "$R"
U="$R/.agent/verify/untested.txt"
fp=$(fp_of "$R")
if [[ -f "$U" ]]; then ok; else out=$(ls -la "$R/.agent" 2>&1); bad "R17: .agent/verify/untested.txt is written"; fi
if [[ -f "$U" ]] && grep -qF -- "$fp" "$U"; then ok; else out="fingerprint: $fp"$'\n'"$(cat "$U" 2>/dev/null)"; bad "R17: untested.txt holds the tree's fingerprint"; fi
for item in src/a.js src/b.py src/c.sh; do
  if [[ -f "$U" ]] && grep -qE -- "(^|[^A-Za-z0-9_./-])${item//./\\.}([^A-Za-z0-9_./-]|$)" "$U"; then ok
  else out=$(cat "$U" 2>/dev/null); bad "R17: untested.txt lists $item"; fi
done
for item in docs/notes.md README.md; do
  if [[ -f "$U" ]] && grep -qF -- "$item" "$U"; then out=$(cat "$U"); bad "R17: untested.txt doesn't list $item (not source)"; else ok; fi
done
hdr=$(sed -n '1,25p' "$CORE/lib/verify/evidence.sh" 2>/dev/null | grep -E '^#')
out=$hdr; has "evidence.sh's header documents untested.txt's format (T16 reads it)" 'untested\.txt'
# a clean tree afterwards: the record holds the new fingerprint and none of the old items
git -C "$R" add -A; git -C "$R" commit -qm more
av "$R" fast
hasnt "after committing on the base: no R14 warning" "$R14_WARN"
fp=$(fp_of "$R")
if [[ -f "$U" ]] && grep -qF -- "$fp" "$U"; then ok; else out="fingerprint: $fp"$'\n'"$(cat "$U" 2>/dev/null)"; bad "R17: a run with nothing untested records the new fingerprint"; fi
if [[ -f "$U" ]] && ! grep -qE 'src/(a\.js|b\.py|c\.sh)' "$U"; then ok; else out=$(cat "$U" 2>/dev/null); bad "R17: a run with nothing untested leaves none of the old items"; fi

# =================================================================================================================
# R16, sourced: test evidence. Fixture logs: each default form, and logs with no result.
LG="$WORK/ev-logs"; mkdir -p "$LG" || exit 2
printf '%s\n' ' RUN  v1.6.0 /repo' ' Test Files  1 passed (1)' '      Tests  3 passed (3)' > "$LG/vitest.log"
printf '%s\n' ' Test Files  1 failed (1)' > "$LG/vitest-files.log"
printf '%s\n' 'PASS src/a.test.js' 'Tests:       1 failed, 2 passed, 3 total' > "$LG/jest.log"
printf '%s\n' 'Tests:       4 total' > "$LG/jest-total.log"
printf '%s\n' '============ test session starts ============' 'collected 3 items' > "$LG/pytest-collected.log"
printf '%s\n' '============ 3 passed in 0.02s ============' > "$LG/pytest.log"
printf '%s\n' 'Running 3 tests using 1 worker' '  3 passed (1.2s)' > "$LG/playwright.log"
printf '%s\n' '  1 failed' > "$LG/playwright-failed.log"
printf '%s\n' 'TAP version 13' 'ok 1 - adds' '1..1' '# tests 1' '# suites 0' > "$LG/node-tap.log"
printf '%s\n' '# pass 1' > "$LG/node-tap-pass.log"
printf '%s\n' '✔ adds (0.5ms)' 'ℹ tests 1' 'ℹ suites 0' > "$LG/node-spec.log"
printf '%s\n' 'ℹ pass 1' > "$LG/node-spec-pass.log"
printf '%s\n' '...' 'Ran 3 tests in 0.001s' '' 'OK' > "$LG/unittest.log"
printf '%s\n' 'No test files found, exiting with code 1' > "$LG/none-vitest.log"
printf '%s\n' 'npm warn: no test specified' 'build ok' > "$LG/none-npm.log"
printf '%s\n' 'Test suite failed to run' 'ERROR: file or directory not found: tests' > "$LG/none-error.log"
printf '%s\n' 'MYRUNNER OK 4' > "$LG/custom.log"
GOOD=(vitest vitest-files jest jest-total pytest-collected pytest playwright playwright-failed node-tap node-tap-pass node-spec node-spec-pass unittest)
NONE=(custom none-vitest none-npm none-error)   # custom: an unknown runner's line, without TEST_EVIDENCE_REGEX
EV_SNIP='TEST_LOGS=(); OPTIONAL_TEST_LOGS=()
if [[ -s "$ROOT/req.txt" ]]; then mapfile -t TEST_LOGS < "$ROOT/req.txt"; fi
if [[ -s "$ROOT/opt.txt" ]]; then mapfile -t OPTIONAL_TEST_LOGS < "$ROOT/opt.txt"; fi
tests_check
echo "H_RC=$?"
finish'
ev() {  # ev <case> "<required log names>" "<optional log names>" [KEY=value...]: tests_check, sourced; root in $er
  local n=$1 req=$2 opt=$3 l kv; shift 3
  er=$(hroot "ev-$n") || return 2
  : > "$er/req.txt"; : > "$er/opt.txt"
  for l in $req; do printf '%s\n' "$LG/$l.log" >> "$er/req.txt"; done
  for l in $opt; do printf '%s\n' "$LG/$l.log" >> "$er/opt.txt"; done
  for kv in "$@"; do printf '%s\t%s\n' "${kv%%=*}" "${kv#*=}" >> "$er/env.tsv"; done
  hrun "$er" "$EV_SNIP"
}
last_is() {  # last_is <label> <root> <yes|partial|no> <mode>
  local got; got=$(cat "$2/.agent/last-tests" 2>/dev/null)
  if [[ "$got" =~ $LAST_RE && "${got%% *}" == "$3" && "${got##* }" == "$4" ]]; then ok
  else out="last-tests: ${got:-(none)}"; bad "$1: .agent/last-tests is \"$3 <YYYY-MM-DD HH:MM:SS> $4\""; fi
}
passed() {  # passed <label>: tests_check returned 0, with no FAIL line
  if grep -qx 'H_RC=0' <<<"$out" && ! grep -qE 'VERIFY [a-z]+: FAIL' <<<"$out"; then ok; else bad "$1: passes"; fi
}
failed_ev() {  # failed_ev <label> <mode>: FAIL at "test evidence in test output", exit 1, nothing after it
  if [[ "$rc" == 1 ]] && grep -qF -- "VERIFY $2: $EV_FAIL" <<<"$out" && ! grep -q '^H_RC=' <<<"$out"; then ok
  else bad "$1: FAIL at \"test evidence in test output\" (exit $rc)"; fi
}

# each default form is recognized
for g in "${GOOD[@]}"; do
  ev "form-$g" "$g" ""
  passed "the default evidence pattern recognizes $g's summary"
done
last_is "every required log shows results" "$er" yes fast
# a log with no result fails, naming the log. As in the web kit, any required log without results makes the record
# "partial"; "no" is for a run whose only (optional) log showed none (below)
for nl in "${NONE[@]}"; do
  ev "no-$nl" "$nl" ""
  failed_ev "a test log with no result ($nl)" fast
done
if grep -qF -- "$LG/none-error.log" <<<"$out"; then ok; else bad "the evidence failure names the log that showed no results"; fi
last_is "a required log without results" "$er" partial fast
# one package's suite doesn't vouch for another's: partial fails
ev partial "jest none-npm" ""
failed_ev "one required log with results, one without" fast
last_is "some required logs show results" "$er" partial fast
if grep -qF -- "$LG/none-npm.log" <<<"$out"; then ok; else bad "the partial failure names the log without results"; fi
if grep -qF -- "$LG/jest.log" <<<"$out"; then bad "the partial failure names only the logs without results, not jest.log"; else ok; fi
# REQUIRE_TESTS=0 warns instead
ev rt0 "none-npm" "" REQUIRE_TESTS=0
passed "REQUIRE_TESTS=0: no results only warns"
has "REQUIRE_TESTS=0: the warning says the steps printed no test results" 'printed no test results'
last_is "REQUIRE_TESTS=0, a required log without results" "$er" partial fast
ev rt0o "" "none-npm" REQUIRE_TESTS=0
passed "REQUIRE_TESTS=0: an optional log alone without results only warns"
has "REQUIRE_TESTS=0, optional alone: warned" 'printed no test results'
last_is "REQUIRE_TESTS=0, nothing showed results" "$er" no fast
ev rt0p "pytest none-vitest" "" REQUIRE_TESTS=0
passed "REQUIRE_TESTS=0: partial results only warn"
last_is "REQUIRE_TESTS=0, partial" "$er" partial fast
ev rt1 "none-npm" "" REQUIRE_TESTS=1
failed_ev "REQUIRE_TESTS=1 (explicit)" fast
# TEST_EVIDENCE_REGEX replaces the default (not added to it)
ev re-custom "custom" "" 'TEST_EVIDENCE_REGEX=MYRUNNER OK [0-9]+'
passed "TEST_EVIDENCE_REGEX: a log matching it counts"
last_is "TEST_EVIDENCE_REGEX matched" "$er" yes fast
ev re-replaces "vitest" "" 'TEST_EVIDENCE_REGEX=MYRUNNER OK [0-9]+'
failed_ev "TEST_EVIDENCE_REGEX replaces the default: vitest's summary no longer counts" fast
ev re-default "custom" ""
failed_ev "without TEST_EVIDENCE_REGEX, an unknown runner's line doesn't count" fast
# EXTRA_FAST_CMD's log (OPTIONAL_TEST_LOGS) counts when it shows results, and needn't when the others do
ev opt-only "" "playwright"
passed "an optional log with results is evidence on its own"
last_is "an optional log with results" "$er" yes fast
ev opt-quiet "vitest" "none-npm"
passed "an optional log without results doesn't fail when the required logs show results"
last_is "an optional log without results" "$er" yes fast
ev opt-no-vouch "none-npm" "pytest"
failed_ev "an optional log's results don't vouch for a required log without them" fast
last_is "optional with results, required without" "$er" partial fast
ev opt-alone-quiet "" "none-npm"
failed_ev "an optional log alone, without results (as the web kit: the only test step must show results)" fast
last_is "an optional log alone, without results" "$er" no fast
# no test step at all: no evidence step, nothing recorded
ev nothing "" ""
passed "no test logs: nothing to check"
hasnt "no test logs: no evidence step" 'test evidence in test output'
no_file "no test logs: no last-tests" "$er/.agent/last-tests"
# SKIP's test name skips the evidence step (design.md: it maps to test)
ev skip-test "none-npm" "" 'SKIP= test '
passed "SKIP=test: the evidence step doesn't run"
has "SKIP=test: SKIPPED BY CONFIG: test" 'SKIPPED BY CONFIG: test'
# the mode is recorded
ev mode-full "pytest" "" H_MODE=full
passed "full: evidence found"
last_is "full records its mode" "$er" yes full
ev mode-full-no "none-npm" "" H_MODE=full
failed_ev "full: no results" full

# Through the driver: EXTRA_FAST_CMD's log is the evidence, and .agent/last-tests is written
R=$(mkrepo r-ev 'EXTRA_FAST_CMD=vstub ok') || exit 2
av "$R" fast
code "fast, EXTRA_FAST_CMD with results: exit 0" 0
has "fast runs the evidence step" 'test evidence in test output'
last_is "the driver records fast's evidence" "$R" yes fast
EXTRA_FAST_CMD='vstub quiet' av "$R" fast
code "fast, EXTRA_FAST_CMD without results: exit 1" 1
has "fast, EXTRA_FAST_CMD without results: FAIL at the evidence step" "VERIFY fast: $EV_FAIL"
last_is "the driver records no evidence" "$R" no fast
EXTRA_FAST_CMD='vstub quiet' REQUIRE_TESTS=0 av "$R" fast
code "REQUIRE_TESTS=0 through the driver: exit 0" 0
has "REQUIRE_TESTS=0 through the driver: PASS" 'VERIFY fast: PASS'
has "REQUIRE_TESTS=0 through the driver: warned" 'printed no test results'

# =================================================================================================================
# R5: hints come from the kit's kit_tool_hint first, else the core's; need prints them; no hook asks the kit
TOOLS_SNIP='reinstall_hint mocktool > "$ROOT/h-mock.txt" 2>&1; echo "RC_MOCK=$?"
reinstall_hint gitleaks > "$ROOT/h-gl.txt" 2>&1; echo "RC_GL=$?"
probe_tool mocktool > "$ROOT/probe.txt" 2>&1; echo "RC_PROBE=$?"
need mocktool > "$ROOT/need.txt" 2>&1; echo "RC_NEED=$?"'
hr=$(hroot tools) || exit 2
hrun "$hr" "$TOOLS_SNIP"
hout=$out
eq "reinstall_hint mocktool: exit 0" "$(grep -o 'RC_MOCK=.*' <<<"$out")" RC_MOCK=0
eq "reinstall_hint mocktool prints the kit's line (kit_tool_hint)" "$(cat "$hr/h-mock.txt" 2>/dev/null)" "$MOCK_HINT"
eq "reinstall_hint gitleaks: exit 0" "$(grep -o 'RC_GL=.*' <<<"$out")" RC_GL=0
gl=$(cat "$hr/h-gl.txt" 2>/dev/null)
out=$gl
if [[ -n "$gl" ]]; then ok; else bad "reinstall_hint gitleaks (the kit's function exits 3) prints the core's hint"; fi
hasnt "the core's gitleaks hint isn't the kit's" 'mock installer'
hasnt "the core's gitleaks hint is a hint, not an error" 'command not found|No such file|unbound variable'
hasnt "the core's gitleaks hint names no kit's script or host" 'check-tools|droplet|bootstrap|web-agent-kit|verify\.env'
c=$(grep -c '' "$hr/h-gl.txt" 2>/dev/null)
eq "the core's gitleaks hint is one line" "${c:-0}" 1
eq "probe_tool mocktool (not on PATH): exit 1" "$(grep -o 'RC_PROBE=.*' <<<"$hout")" RC_PROBE=1
eq "need mocktool (not on PATH): exit 1" "$(grep -o 'RC_NEED=.*' <<<"$hout")" RC_NEED=1
out=$(cat "$hr/probe.txt" 2>/dev/null)
has "probe_tool says it isn't installed" 'not installed'
out=$(cat "$hr/need.txt" 2>/dev/null)
if grep -qxF -- 'mocktool: not installed' <<<"$out"; then ok; else bad "need names the tool and why (mocktool: not installed)"; fi
if grep -qxF -- "fix: $MOCK_HINT" <<<"$out"; then ok; else bad "need prints the kit's hint (fix: $MOCK_HINT)"; fi
printf '#!/usr/bin/env bash\necho mocktool 1.0\n' > "$WORK/bin/mocktool"; chmod +x "$WORK/bin/mocktool"
hrun "$hr" "$TOOLS_SNIP"
eq "probe_tool mocktool (on PATH): exit 0" "$(grep -o 'RC_PROBE=.*' <<<"$out")" RC_PROBE=0
eq "need mocktool (on PATH): exit 0" "$(grep -o 'RC_NEED=.*' <<<"$out")" RC_NEED=0
rm -f "$WORK/bin/mocktool"
# a kit with no kit_tool_hint (no adapter.sh): the core's hint for its own tool, never the mock's line
hr=$(hroot tools-nosh) || exit 2
printf 'KIT_ADAPTER\t%s\n' "$KIT_NOSH" >> "$hr/env.tsv"
hrun "$hr" "$TOOLS_SNIP"
eq "no kit_tool_hint: reinstall_hint mocktool exits 0" "$(grep -o 'RC_MOCK=.*' <<<"$out")" RC_MOCK=0
nm=$(cat "$hr/h-mock.txt" 2>/dev/null)
if [[ -n "$nm" && "$nm" != "$MOCK_HINT" ]]; then ok; else out=$nm; bad "no kit_tool_hint: reinstall_hint mocktool prints the core's generic hint"; fi
eq "no kit_tool_hint: reinstall_hint gitleaks is the same core hint" "$(cat "$hr/h-gl.txt" 2>/dev/null)" "$gl"
# no hook asks the kit's function (R5: it runs only when a tool fails, from agent-verify)
hk=("$CORE"/hooks/*.sh "$CORE"/lib/kit-common.sh "$CORE"/lib/kit-rules.sh)
hits=$(grep -nE 'kit_tool_hint|reinstall_hint' "${hk[@]}" 2>/dev/null)
out=$hits; if [[ -z "$hits" ]]; then ok; else bad "no hooks/*.sh (nor the hook libraries) asks kit_tool_hint or reinstall_hint"; fi
hits=$(grep -nE 'kit_tool_hint' "$CORE"/lib/verify/tools.sh 2>/dev/null)
out=$hits; if grep -qE 'ka_call[[:space:]]+kit_tool_hint' <<<"$hits"; then ok; else bad "tools.sh asks kit_tool_hint through ka_call"; fi

finish
