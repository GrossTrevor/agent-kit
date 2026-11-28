#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, stub bodies and fixtures are literal text: nothing may expand when written
# core-verify-kit, S3 review fix round: one case for each confirmed finding in docs/proposals/core-verify-kit-review-s3.md
# (F1-F4, F6-F11; F5 is docs only). Each case fails on the branch the review read and passes after the fix round. Driver
# and kit-info run by path ("$CORE/bin/..."), on scratch kits copied from the mocks and scratch repos under $WORK, branch
# "trunk", never main. semgrep and gitleaks are stubs that find nothing. CLAUDECODE is set where it matters. Synthetic data
# only; nothing reaches the network. SHOW=1 prints each run.
#
#   F1, F7  a kit mode named like the kit's VERIFY_FAST_MODE, VERIFY_FULL_MODE or `help` is reserved as the core names
#           are (D-3 A): agent-verify never runs its script (`quick` and `release` stay "unknown mode", exit 2; `help`
#           prints the usage), and health FAILs naming it. A kit mode of another name still runs.
#   F4      a TEST_EVIDENCE_EXTRA entry that matches the empty string (D-4 A: `x*`, `.*`, a trailing bar) is bad: warned,
#           left out, health FAILs it; a good entry beside it still counts. A log with no summary then fails the check.
#   F8      a valid extra with a back-reference (`(B)\1`) can't break the default: a real "3 passed" summary still counts.
#   F2      workspace fast passes (as 0.3.2) when the last path WORKSPACE_REPOS matches isn't a repo, with VERIFY_STACKS set.
#   F3      AUDIT_VALUES=on: a failing value pass fails the audit (exit 1, no baseline written by --accept).
#   F6      an item with an empty mode name is one FAIL line, and health goes on to every later section, with no bash error.
#   F9      the audit pre-filter keeps a line that `full` flags once VALUE_ALLOW is stripped.
#   F10     audit value rows name the right file and line for a tracked path holding a colon.
#   F11, F5 ADAPTER.md gives TEST_EVIDENCE_EXTRA examples, and says the `user` refusal isn't a boundary.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
umask 022
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
KI="$CORE/bin/kit-info"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX TEST_EVIDENCE_EXTRA CI FORCE_COLOR NO_COLOR \
  VERIFY_STAMP VERIFY_STAMP_TRUSTED AGENT_SKIP_VERIFY_GATE VENDORED_PATHS MOCK_CONFIG_TRUST MOCK_MODE_MARK MOCK_MODE_EXIT \
  MOCK_MODE_ENV AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE AV_MAY_MISS AV_NOT_INSTALLED AV_KIT_MODE \
  CORE_HOME KIT_DIR ROOT LOGDIR MODE VERBOSE ENV BASH_ENV CDPATH ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS \
  VALUE_EXCLUDE AUDIT_VALUES SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS
REALGIT=$(command -v git) || { echo "Bail out! no git"; exit 2; }
MARK="$WORK/mark"
EV_FAIL='VERIFY fast: FAIL — at "test evidence in test output"'
TAB=$'\t'

# ---- Stubs: semgrep and gitleaks find nothing; the mocks' REQUIRED_TOOLS exist ----------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
o="" prev=""
for a in "$@"; do
  [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }
  case "$prev" in -o|--output|--json-output) o=$a ;; esac
  prev=$a
done
r='{"results":[],"errors":[]}'
if [[ -n "$o" ]]; then printf '%s\n' "$r" > "$o"; else printf '%s\n' "$r"; fi
exit 0
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in version|--version|-v) echo 8.19.0; exit 0 ;; git) exit 0 ;; esac
rp="" prev=""
for a in "$@"; do case "$prev" in --report-path|-r) rp=$a ;; esac; prev=$a; done
if [[ -n "$rp" && "$rp" != - ]]; then printf '[]\n' > "$rp"; else printf '[]\n'; fi
exit 0
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
for t in claude node make; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
# A git that fails only a grep naming the marker rule (the audit value pass), else the real one
mkdir -p "$WORK/shim"
printf '%s\n' '#!/usr/bin/env bash' \
  'for a in "$@"; do [[ "$a" == *MARKERRULE* ]] && { echo "fatal: synthetic grep failure" >&2; exit 128; }; done' \
  "exec $REALGIT \"\$@\"" > "$WORK/shim/git"
chmod +x "$WORK/shim/git"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
at() {  # at <dir> <cmd...>: the command in <dir>, stdin /dev/null; colourless output in $out, exit in $rc
  local d=$1 raw; shift
  raw=$(cd "$d" && "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
mark_absent() { if [[ -e "$MARK" ]]; then bad "$1: the kit's script didn't run (\$MOCK_MODE_MARK absent)"; else ok; fi; }
mark_present() { if [[ -e "$MARK" ]]; then ok; else bad "$1: the kit's script ran (\$MOCK_MODE_MARK present)"; fi; }
mkkit() {  # mkkit <name> <mock: web|workspace> <drop-regex> [<adapter line>...]: the mock's kit with the lines whose KEY
  # matches <drop-regex> removed, then the lines given; the demo stack module is copied in; prints adapter.conf
  local d="$WORK/kits/$1/kit" m=$2 drop=$3 l; shift 3
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE "^($drop)=" "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp "$CORE/tests/mocks/workspace/kit/stack-demo.sh" "$d/stack-demo.sh" || return 2
  chmod 755 "$d/stack-demo.sh" "$d/mode-baseline.sh" 2>/dev/null
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
health() {  # health <adapter>: kit-info health outside any repo, so no repo checks
  mkdir -p "$WORK/out"
  at "$WORK/out" env KIT_ADAPTER="$1" "$KI" health
}
health_fail() {  # health_fail <label> <key> <name>: a FAIL line naming <key> and <name> as a word, and exit 1
  local f
  code "$1: health exits 1" 1
  f=$(grep -E "^FAIL .*$2" <<<"$out")
  if grep -qE -- "(^|[^A-Za-z0-9_-])$3([^A-Za-z0-9_-]|$)" <<<"$f"; then ok; else bad "$1: a FAIL line names $2 and '$3'"; fi
}
mkrepo() {  # mkrepo <name> [<config line>...]: a web-mock repo on trunk with src/app.sh changed; prints its path
  local d="$WORK/$1" l; shift
  new_git "$d" trunk || return 2
  mkdir -p "$d/.kit" "$d/src" || return 2
  printf 'BASE_BRANCH=trunk\n' > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.demo/\n/.agent/\n' > "$d/.gitignore"
  printf 'echo one\n' > "$d/src/app.sh"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf 'echo two\n' > "$d/src/app.sh"
  printf '%s\n' "$d"
}
fxplan() {  # fxplan <repo> <line>: the demo module applies; its fast plan is one test step printing <line>
  mkdir -p "$1/.demo" || return 2
  : > "$1/.demo/detect"
  printf 'step\ttest\tunit tests\t.\t%s\n' "echo '$2'" > "$1/.demo/plan-fast"
}

# =======================================================================================================================
# F1, F7: kit modes named like VERIFY_FAST_MODE, VERIFY_FULL_MODE or help are reserved (workspace mock: quick, release)
WS="$WORK/ws"
mkdir -p "$WS/.wskit" "$WS/src" || exit 2
printf 'BASE_BRANCH=trunk\n' > "$WS/.wskit/kit.conf"
new_git "$WS/src/one" trunk || exit 2
K1=$(mkkit res workspace 'VERIFY_KIT_MODES' 'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-baseline.sh' \
  'VERIFY_KIT_MODES=quick|@KIT@/kit/mode-baseline.sh' 'VERIFY_KIT_MODES=release|@KIT@/kit/mode-baseline.sh' \
  'VERIFY_KIT_MODES=help|@KIT@/kit/mode-baseline.sh') || exit 2
for m in quick release; do
  rm -f "$MARK"
  at "$WS" env KIT_ADAPTER="$K1" CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" "$m"
  code "F1: agent-verify $m (the kit's own fast or full mode name) exits 2" 2
  has "F1: agent-verify $m is an unknown mode" 'unknown mode'
  hasnt "F1: agent-verify $m never ran the kit's script" '^(arg|env): '
  mark_absent "F1: agent-verify $m"
done
rm -f "$MARK"
at "$WS" env KIT_ADAPTER="$K1" CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" help
code "F7: agent-verify help exits 0" 0
eq "F7: agent-verify help prints the usage, not the kit's script" "$out" "$(sed -n 3,20p "$AV")"
mark_absent "F7: agent-verify help"
rm -f "$MARK"
at "$WS" env KIT_ADAPTER="$K1" CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" baseline
code "F1 control: another kit mode still runs" 0
mark_present "F1 control: baseline"
health "$K1"
for m in quick release help; do health_fail "F1/F7: $m as a kit mode" VERIFY_KIT_MODES "$m"; done

# =======================================================================================================================
# F4, F8: TEST_EVIDENCE_EXTRA entries (web mock + the demo stack; one test step printing the case's line)
NOTESTS='no test files found; exiting with code 0'
JUNIT0='Tests run: 0, Failures: 0, Errors: 0, Skipped: 0'
JUNIT='Tests run: 3, Failures: 0, Errors: 0, Skipped: 0'
evrun() {  # evrun <repo> <kit> <line>: fast in <repo>, its one test step printing <line>
  fxplan "$1" "$3" || return 2
  at "$1" env KIT_ADAPTER="$2" "$AV" fast
  LASTL=$(grep -v '^[[:space:]]*$' <<<"$out" | tail -n 1)
}
failed_ev() {  # failed_ev <label>
  code "$1: exit 1" 1
  if [[ "$LASTL" == "$EV_FAIL" ]]; then ok; else bad "$1: fails at the evidence step (last line '$LASTL')"; fi
}
passed_ev() {  # passed_ev <label>
  code "$1: exit 0" 0
  if [[ "$LASTL" == "VERIFY fast: PASS"* ]]; then ok; else bad "$1: PASS (last line '$LASTL')"; fi
}
RE=$(mkrepo ev) || exit 2
KEY='TEST_EVIDENCE_EXTRA'
EVD='VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|TEST_EVIDENCE_EXTRA'
STK='VERIFY_STACKS=@KIT@/kit/stack-demo.sh'
n=0
for e in 'x*' '.*' 'Tests run: [1-9]|'; do
  n=$((n + 1))
  k=$(mkkit "ev$n" web "$EVD" "$STK" "$KEY=$e" "$KEY=MYSUITE ok [1-9]") || exit 2
  evrun "$RE" "$k" "$NOTESTS"
  failed_ev "F4: extra '$e' (matches the empty string), a log with no summary"
  hasF "F4: the run names the refused entry '$e'" "$e"
  evrun "$RE" "$k" 'MYSUITE ok 3'
  passed_ev "F4: extra '$e' left out, the good entry beside it still counts"
  health "$k"
  q=""; for ((i = 0; i < ${#e}; i++)); do c=${e:i:1}; [[ "$c" =~ [][\\.*^\$|] ]] && q+=\\; q+=$c; done
  health_fail "F4: extra '$e'" "$KEY" "$q"
  if [[ "$(grep -c "^FAIL .*$KEY" <<<"$out")" == 1 ]]; then ok; else bad "F4: extra '$e': exactly one FAIL line for the key"; fi
done
k=$(mkkit ev-junit web "$EVD" "$STK" "$KEY=Tests run: [1-9]|") || exit 2
evrun "$RE" "$k" "$JUNIT0"
failed_ev "F4: a trailing-bar typo doesn't make a zero-test summary evidence"
# the web mock's own extra, as committed, is still fine
k=$(mkkit ev-web web 'VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS' "$STK") || exit 2
evrun "$RE" "$k" "$JUNIT"
passed_ev "F4 control: the web mock's own extra counts a real summary"
health "$k"
hasnt "F4 control: the web mock has no FAIL for its extra" "^FAIL .*$KEY"

k=$(mkkit ev-back web "$EVD" "$STK" "$KEY=(B)\\1") || exit 2
evrun "$RE" "$k" '3 passed'
passed_ev "F8: a valid extra with a back-reference leaves the default working ('3 passed' counts)"
evrun "$RE" "$k" "$NOTESTS"
failed_ev "F8: and a log with no summary still fails"
health "$k"
hasnt "F8: health doesn't FAIL the back-reference entry" "^FAIL .*$KEY"

# =======================================================================================================================
# F2: workspace fast, VERIFY_STACKS set, the last path src/* matches isn't a repo
K2=$(mkkit wsroot workspace 'VERIFY_KIT_MODES|VERIFY_GRAPHS') || exit 2
W2="$WORK/ws2"
mkdir -p "$W2/.wskit" "$W2/src/zz-notes" || exit 2
printf 'BASE_BRANCH=trunk\n' > "$W2/.wskit/kit.conf"
new_git "$W2/src/one" trunk || exit 2
printf 'echo one\n' > "$W2/src/one/app.sh"
git -C "$W2/src/one" add -A || exit 2
git -C "$W2/src/one" commit -qm app || exit 2
printf 'echo two\n' > "$W2/src/one/app.sh"
printf '/.demo/\n' >> "$W2/src/one/.git/info/exclude"
fxplan "$W2/src/one" '# pass 1' || exit 2
printf 'notes\n' > "$W2/src/zz-notes/readme.txt"
at "$W2" env KIT_ADAPTER="$K2" "$AV" fast
code "F2: workspace fast with a plain directory last under src/ exits 0" 0
has "F2: and ends with the PASS line" 'VERIFY fast: PASS'
hasnt "F2: not failing at changed files" 'at "changed files"'
at "$W2" env KIT_ADAPTER="$K2" "$AV" fast --all
code "F2: workspace fast --all exits 0 too" 0

# =======================================================================================================================
# F3, F9, F10: the audit value pass (web mock, AUDIT_VALUES=on)
K3=$(mkkit au web 'VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VALUE_EXCLUDE|AUDIT_VALUES' 'AUDIT_VALUES=on' \
  'VALUE_RULES=marker|MARKERRULE[0-9]+' 'VALUE_RULES=anchored id|^zq-[0-9]{6}$' 'VALUE_ALLOW=-docsample') || exit 2
RA="$WORK/audit"
new_git "$RA" trunk || exit 2
mkdir -p "$RA/.kit" "$RA/src" || exit 2
printf 'BASE_BRANCH=trunk\n' > "$RA/.kit/mock.conf"
printf '/.agent/\n' > "$RA/.gitignore"
printf 'nothing here\n' > "$RA/src/a.txt"
printf 'zq-482911-docsample\n' > "$RA/src/b.txt"
printf 'acct-482911\n' > "$RA/fixtures:sample.txt"
git -C "$RA" add -A || exit 2
git -C "$RA" commit -qm files || exit 2
TSV="$RA/.agent/audit/findings.tsv"
at "$RA" env KIT_ADAPTER="$K3" PATH="$WORK/shim:$PATH" "$AV" audit --accept
code "F3: a failing value pass fails the audit (exit 1)" 1
has "F3: the summary says FAIL" 'VERIFY audit: FAIL'
if [[ -e "$RA/.agent/audit/accepted.tsv" ]]; then bad "F3: --accept saved no baseline from an incomplete scan"; else ok; fi

at "$RA" env KIT_ADAPTER="$K3" "$AV" audit
code "F3 control: without the failure the audit passes" 0
if grep -qxF -- "values${TAB}anchored id${TAB}src/b.txt${TAB}1" "$TSV"; then ok; else out=$(cat "$TSV"); bad "F9: a line that matches once VALUE_ALLOW is stripped gets its row"; fi
if grep -qxF -- "values${TAB}demo account id${TAB}fixtures:sample.txt${TAB}1" "$TSV"; then ok; else out=$(cat "$TSV"); bad "F10: a path holding a colon gets its own name and line"; fi
if grep -qE "zq-482911|acct-482911" "$TSV" "$RA/.agent/audit/report.md"; then bad "no value reaches the rows or the report"; else ok; fi

# =======================================================================================================================
# F6: an item with an empty mode name is one FAIL line, and health goes on
K6=$(mkkit empty workspace 'VERIFY_KIT_MODES' 'VERIFY_KIT_MODES=|@KIT@/kit/mode-baseline.sh' \
  'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-baseline.sh') || exit 2
health "$K6"
code "F6: health exits 1" 1
has "F6: a FAIL line for the item" '^FAIL .*VERIFY_KIT_MODES'
has "F6: the later item still gets its PASS line" '^PASS adapter VERIFY_KIT_MODES baseline'
has "F6: health goes on to the hooks section" '^PASS hooks hooks/kit-guard-bash\.sh'
has "F6: and to the builds section" '^PASS builds'
hasnt "F6: no bash error" 'bad array subscript|line [0-9]+:'

# =======================================================================================================================
# F11, F5: ADAPTER.md
if grep -qE 'Tests run: \[1-9\]' "$CORE/ADAPTER.md"; then ok; else out=""; bad "F11: ADAPTER.md has a TEST_EVIDENCE_EXTRA example"; fi
if grep -qE 'matches? the empty string' "$CORE/ADAPTER.md"; then ok; else out=""; bad "F4/F11: ADAPTER.md says an empty-matching entry is refused"; fi
if grep -qE 'not a boundary' "$CORE/ADAPTER.md"; then ok; else out=""; bad "F5: ADAPTER.md says the user refusal isn't a boundary"; fi

finish
