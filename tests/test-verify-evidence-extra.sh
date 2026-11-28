#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines and step commands are literal text: nothing may expand here
# core-verify-kit T10 (R15, R16, R17, R18, R27; design.md §4): test evidence a kit can widen, and colour stripped.
# The adapter's TEST_EVIDENCE_EXTRA entries are OR-ed onto TEST_EVIDENCE_DEFAULT; a repo's TEST_EVIDENCE_REGEX still
# replaces the whole pattern, the extras too. A bad entry (not a valid ERE) is warned once and left out, and health
# FAILs naming it; it never makes evidence easier to find. ANSI escapes are stripped before a log is matched, so a
# coloured summary counts, and the log on disk keeps its colour. Extras come from the adapter only.
#
# What the implementer provides (plan.md T10):
#   lib/verify/evidence.sh  check_tests_ran: the pattern is built once per call: TEST_EVIDENCE_REGEX if set, else
#                           TEST_EVIDENCE_DEFAULT|(e1)|(e2)... for each valid entry of the adapter's TEST_EVIDENCE_EXTRA
#                           (ka_val; never the environment or repo config). An entry is valid when [[ "" =~ $e ]]
#                           doesn't return 2; a bad one is left out with one warning (warn) naming the entry, however
#                           many test logs there are. Each log is matched through a copy with ANSI escapes stripped
#                           (sed into a temp file under $LOGDIR, no pipe); the log itself is never rewritten.
#   bin/kit-info            health_verify_keys: one "FAIL adapter ..." line for each invalid TEST_EVIDENCE_EXTRA entry,
#                           naming the entry; none for a valid one.
#
# What this file pins (and nothing else): through the driver, a run's exit, its last line (VERIFY fast: PASS..., or
# exactly the FAIL at "test evidence in test output"), the first word of .agent/last-tests, the text "printed no test
# results" under REQUIRE_TESTS=0, that the bad entry's text is in the output and appears as often with three test logs
# as with one, and that a test step's log under .agent/logs still holds its escapes; in health, the FAIL lines that
# name an entry, and that the committed mocks give no "FAIL adapter" line. The warning's wording is never pinned.
# A pattern that matches the empty string (such as .*) is the review's call (plan "Needs attention" 4): not tested.
#
# Kits are $WORK copies of a mock's kit/ with VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS dropped and the demo module
# (tests/mocks/workspace/kit/stack-demo.sh) as the one stack; its fast plan's test steps each print .demo/out.txt, the
# case's output:
#   web   (web mock)        repo mode; the mock's own TEST_EVIDENCE_EXTRA=Tests run: [1-9]
#   bad   (web mock)        the same, plus a bad entry (Tests run: [1-9) and a good one after it (MYSUITE ok [1-9])
#   ws    (workspace mock)  no extras; a workspace at $WORK/ws, .wskit/kit.conf (BASE_BRANCH=dev), src/pkga changed
# Health runs on those and on plain copies of both mocks as committed, from $WORK (not a kit root). The driver and
# kit-info run by path. ANSI fixtures are built with printf escapes here; the file holds no escape byte. Synthetic data
# only; nothing reaches the network. Scratch branches are trunk and dev, never main. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
umask 022
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
KI="$CORE/bin/kit-info"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX TEST_EVIDENCE_EXTRA CI FORCE_COLOR \
  NO_COLOR VERIFY_STAMP VERIFY_STAMP_TRUSTED AGENT_SKIP_VERIFY_GATE VENDORED_PATHS KIT_STATUS_NOW MOCK_CONFIG_TRUST \
  MOCK_TEST_GLOBS MOCK_CALL_LOG AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE AV_MAY_MISS \
  AV_NOT_INSTALLED CORE_HOME KIT_DIR
E=$(printf '\033')
EV_FAIL='VERIFY fast: FAIL — at "test evidence in test output"'
BAD='Tests run: [1-9'          # not a valid ERE: the bracket never closes
GOOD2='MYSUITE ok [1-9]'       # a good entry listed after the bad one

# ---- Kits -------------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock> [<adapter line>...]: prints the kit's adapter.conf
  local d="$WORK/kits/$1/kit" mock=$2 l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$mock/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/$mock/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp "$CORE/tests/mocks/workspace/kit/stack-demo.sh" "$d/stack-demo.sh" || return 2
  chmod 755 "$d/stack-demo.sh" || return 2
  printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' >> "$d/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
asis() {  # asis <name> <mock>: a plain copy of the mock's kit/, as committed; prints its adapter.conf
  local d="$WORK/kits/$1/kit"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$2/kit/." "$d/" || return 2
  printf '%s\n' "$d/adapter.conf"
}
KWEB=$(mkkit web web) || exit 2
KBAD=$(mkkit bad web "TEST_EVIDENCE_EXTRA=$BAD" "TEST_EVIDENCE_EXTRA=$GOOD2") || exit 2
KWS=$(mkkit ws workspace) || exit 2
CWEB=$(asis web-asis web) || exit 2
CWS=$(asis ws-asis workspace) || exit 2

# The mock values the cases depend on
got=$(KIT_ADAPTER=$KWEB "$KI" get TEST_EVIDENCE_EXTRA 2>&1)
eq "the web mock's TEST_EVIDENCE_EXTRA is exactly Tests run: [1-9]" "$got" 'Tests run: [1-9]'
got=$(KIT_ADAPTER=$KWS "$KI" get TEST_EVIDENCE_EXTRA 2>&1)
eq "the workspace mock sets no TEST_EVIDENCE_EXTRA" "$got" ''
got=$(KIT_ADAPTER=$KBAD "$KI" get TEST_EVIDENCE_EXTRA 2>&1)
eq "the bad kit lists three entries, the bad one second" "$got" "Tests run: [1-9]"$'\n'"$BAD"$'\n'"$GOOD2"
[[ "" =~ $BAD ]] 2>/dev/null; brc=$?
eq "the bad entry isn't a valid ERE: [[ =~ ]] returns 2 (fixture)" "$brc" 2

# ---- Repos and plans --------------------------------------------------------------------------------------------------
mkrepo() {  # mkrepo <name> [<config line>...]: a kit-enabled web repo on trunk with src/app.sh changed; prints its path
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
plan() {  # plan <repo> <n>: the demo module applies there; its fast plan is <n> test steps, each printing .demo/out.txt
  local i
  mkdir -p "$1/.demo" || return 2
  : > "$1/.demo/detect"
  : > "$1/.demo/plan-fast"
  for (( i = 1; i <= $2; i++ )); do
    printf 'step\ttest\tunit tests %d\t.\t%s\n' "$i" 'cat .demo/out.txt' >> "$1/.demo/plan-fast"
  done
}
fx() {  # fx <repo> <line>: the case's output, the line between two lines a runner prints anyway
  printf '%s\n' 'synthetic runner: starting' "$2" 'synthetic runner: done' > "$1/.demo/out.txt"
}

DC=""
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
LASTL=""
av() {  # av <dir> [VAR=value...] <command...>: run from <dir> under env, stdin /dev/null; colourless in out, exit in rc
  local d=$1 raw; shift
  raw=$(cd "$d" && env "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  LASTL=$(grep -v '^[[:space:]]*$' <<<"$out" | tail -n 1)
  if (( SHOW )); then printf '\n$ (%s) %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
last_word() {  # last_word <label> <root> <yes|partial|no>: .agent/last-tests' first word
  local w=""
  [[ -f "$2/.agent/last-tests" ]] && read -r w _ < "$2/.agent/last-tests"
  eq "$1: .agent/last-tests says $3" "$w" "$3"
}
passed() {  # passed <label> <root>: exit 0, a PASS line last, and the evidence found in every test step
  code "$1: exit 0" 0
  if [[ "$LASTL" == "VERIFY fast: PASS"* ]]; then ok; else bad "$1: the last line is the PASS line (got '$LASTL')"; fi
  last_word "$1" "$2" yes
}
failed() {  # failed <label>: exit 1, failing at exactly the evidence step
  code "$1: exit 1" 1
  if [[ "$LASTL" == "$EV_FAIL" ]]; then ok; else bad "$1: fails at the evidence step (last line '$LASTL')"; fi
}
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
ev() {  # ev <root> <kit> <line> [VAR=value...]: the case's output is <line>; fast runs in <root>
  local r=$1 k=$2 t=$3 tgt; shift 3
  tgt=$r; [[ -d "$r/src/pkga/.demo" ]] && tgt="$r/src/pkga"
  fx "$tgt" "$t"
  av "$r" KIT_ADAPTER="$k" "$@" "$AV" fast
}

# The fixtures. JUNIT_C colours the count, so without the strip no pattern sees "Tests run: 3". JEST_C is jest's own
# colouring, where "3 passed" survives in one piece. SPLIT_C colours the count apart from its word, so only the strip
# lets the default see "3 passed".
JUNIT='Tests run: 3, Failures: 0, Errors: 0, Skipped: 0'
JUNIT0='Tests run: 0, Failures: 0, Errors: 0, Skipped: 0'
JUNIT_C="${E}[1mTests run: ${E}[1;32m3${E}[0m, Failures: ${E}[1;32m0${E}[0m, Errors: 0, Skipped: 0"
JEST_C="${E}[1mTests:${E}[0m ${E}[32m3 passed${E}[0m"
SPLIT_C="${E}[1mTests:${E}[22m ${E}[1;32m3${E}[39;22m passed, ${E}[38;5;2m3${E}[0m total"
[[ "$JUNIT_C$JEST_C$SPLIT_C" == *$'\033'* ]] || { echo "the ANSI fixtures hold no escape" >&2; exit 2; }

# ---- The web mock: Tests run: [1-9] -------------------------------------------------------------------------------------
R=$(mkrepo web) || exit 2
plan "$R" 1 || exit 2
ev "$R" "$KWEB" "$JUNIT"
passed "web mock, '$JUNIT' (the kit's extra)" "$R"

ev "$R" "$KWEB" "$JUNIT0"
failed "web mock, '$JUNIT0' (a count of 0), REQUIRE_TESTS unset"
ev "$R" "$KWEB" "$JUNIT0" REQUIRE_TESTS=1
failed "web mock, '$JUNIT0', REQUIRE_TESTS=1"
ev "$R" "$KWEB" "$JUNIT0" REQUIRE_TESTS=0
code "web mock, '$JUNIT0', REQUIRE_TESTS=0: exit 0" 0
if [[ "$LASTL" == "VERIFY fast: PASS"* ]]; then ok; else bad "web mock, '$JUNIT0', REQUIRE_TESTS=0: PASS (got '$LASTL')"; fi
has "web mock, '$JUNIT0', REQUIRE_TESTS=0: warned" 'printed no test results'

ev "$R" "$KWEB" 'vstub: 3 passed'
passed "web mock (extras set), the default's '3 passed'" "$R"

ev "$R" "$KWEB" "$JEST_C"
passed "web mock, jest's coloured summary" "$R"
ev "$R" "$KWEB" "$SPLIT_C"
passed "web mock, a summary whose count is coloured apart from its word (R16)" "$R"

ev "$R" "$KWEB" "$JUNIT_C"
passed "web mock, a coloured JUnit line counts under the extra (R16)" "$R"
logs=$(grep -rlF -- "${E}[1mTests run: ${E}[1;32m3" "$R/.agent/logs" 2>/dev/null)
if [[ -n "$logs" ]]; then ok; else out=$(ls -la "$R/.agent/logs" 2>&1); bad "web mock, coloured JUnit: the step's log on disk keeps its colour"; fi

# A repo's TEST_EVIDENCE_REGEX replaces the default and the extras
RX=$(mkrepo web-regex 'TEST_EVIDENCE_REGEX=MYRUNNER OK [0-9]+') || exit 2
plan "$RX" 1 || exit 2
ev "$RX" "$KWEB" "$JUNIT"
failed "repo TEST_EVIDENCE_REGEX: a log matching only the kit's extra"
ev "$RX" "$KWEB" 'vstub: 3 passed'
failed "repo TEST_EVIDENCE_REGEX: a log matching only the default"
ev "$RX" "$KWEB" 'MYRUNNER OK 3'
passed "repo TEST_EVIDENCE_REGEX: a log matching it" "$RX"

# ---- A bad entry: warned once, left out; the good entries still apply ----------------------------------------------------
RB=$(mkrepo web-bad) || exit 2
plan "$RB" 1 || exit 2
ev "$RB" "$KBAD" "$JUNIT"
passed "bad entry: the good entry before it still applies ('$JUNIT')" "$RB"
hasF "bad entry: the run warns, naming the entry" "$BAD"
x=$(grep -rhF -- "$BAD" "$RB/.agent/logs" 2>/dev/null)
n1=$(grep -cF -- "$BAD" <<<"$out"$'\n'"$x")
plan "$RB" 3 || exit 2
ev "$RB" "$KBAD" "$JUNIT"
passed "bad entry, three test logs" "$RB"
x=$(grep -rhF -- "$BAD" "$RB/.agent/logs" 2>/dev/null)
n3=$(grep -cF -- "$BAD" <<<"$out"$'\n'"$x")
if (( n1 >= 1 )); then ok; else out="lines naming it: $n1"; bad "bad entry: the warning is somewhere in the output or the logs"; fi
eq "bad entry: the warning comes once a run, not once a log (lines naming it, with one log and with three)" "$n3" "$n1"
plan "$RB" 1 || exit 2
ev "$RB" "$KBAD" 'MYSUITE ok 2'
passed "bad entry: the good entry after it still applies ('MYSUITE ok 2')" "$RB"
ev "$RB" "$KBAD" 'vstub: 3 passed'
passed "bad entry: the default still applies" "$RB"
ev "$RB" "$KBAD" "$BAD"
failed "bad entry: a log holding the bad entry's literal text doesn't count"

# ---- Health ----------------------------------------------------------------------------------------------------------
hl() { out=$(cd "$WORK" && KIT_ADAPTER=$1 "$KI" health 2>&1 </dev/null); rc=$?; if (( SHOW )); then printf '\n$ kit-info health (%s)\n%s\n' "$1" "$out"; fi; }
hl "$KBAD"
fl=$(grep -E '^FAIL' <<<"$out")
n=$(grep -cF -- "$BAD" <<<"$fl")
eq "health, bad entry: one FAIL line naming it (and none for Tests run: [1-9], which it's a prefix of)" "$n" 1
n=$(grep -cF -- "MYSUITE" <<<"$fl")
eq "health, bad entry: no FAIL line for the good entry after it" "$n" 0
for k in "$CWEB" "$CWS" "$KWEB" "$KWS"; do
  hl "$k"
  hasnt "health, $k: no FAIL adapter line" '^FAIL adapter'
done

# ---- The workspace mock: no extras --------------------------------------------------------------------------------------
WS="$WORK/ws"
mkdir -p "$WS/.wskit" || exit 2
printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
for p in pkga pkgb; do
  mkdir -p "$WS/src/$p/src" || exit 2
  git init -q -b dev "$WS/src/$p" || exit 2
  printf 'export const app = 1;\n' > "$WS/src/$p/src/app.js"
  printf '/.demo/\n/.agent/\n' > "$WS/src/$p/.gitignore"
  git -C "$WS/src/$p" add -A && git -C "$WS/src/$p" commit -qm base || exit 2
  plan "$WS/src/$p" 1 || exit 2
done
printf 'export const app = 2;\n' > "$WS/src/pkga/src/app.js"
ev "$WS" "$KWS" 'vstub: 3 passed'
passed "workspace mock (no extras), the default's '3 passed'" "$WS"
ev "$WS" "$KWS" "$JEST_C"
passed "workspace mock, jest's coloured summary (R16)" "$WS"
ev "$WS" "$KWS" "$SPLIT_C"
passed "workspace mock, a summary whose count is coloured apart from its word (R16)" "$WS"
ev "$WS" "$KWS" "$JUNIT"
failed "workspace mock: '$JUNIT' isn't evidence without the extra"
# Extras come from the adapter only: neither the repo config nor the environment adds one
printf 'BASE_BRANCH=dev\nTEST_EVIDENCE_EXTRA=%s\n' "$GOOD2" > "$WS/.wskit/kit.conf"
ev "$WS" "$KWS" 'MYSUITE ok 3'
failed "workspace mock: a TEST_EVIDENCE_EXTRA line in the repo config adds nothing"
printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
ev "$WS" "$KWS" 'MYSUITE ok 3' TEST_EVIDENCE_EXTRA="$GOOD2"
failed "workspace mock: TEST_EVIDENCE_EXTRA in the environment adds nothing"

finish
