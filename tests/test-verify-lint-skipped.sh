#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, step commands and jq programs are literal text: nothing may expand here
# core-verify-kit T8 (R12, R13, R14, R27; design.md §3): `may-be-missing` lint steps. A module's plan line of kind lint
# may end with one more tab field, exactly `may-be-missing`. When such a step exits 127 (its tool isn't installed), the
# run doesn't fail: the step's line says SKIPPED: not installed, the summary warns, and the PASS line counts it. Any
# other exit from it, 127 from any step without the field, and the field on any other kind (or on a lint line short of
# its four fields) fail as in 0.3.2. Nothing outside a module's plan can mark a step.
#
# What the implementer provides (plan.md T8, "Settled"):
#   lib/verify/stacks.sh  av_plan_line_ok <line>: a step line whose last tab field is exactly may-be-missing is valid
#                         only when its kind is lint and kind, label, dir and command come before the field; otherwise
#                         AV_BAD is set and it returns 1 (so the run fails at "<module> plan <mode>").
#                         av_run_plan <file>: for a marked lint line, strips the field from the command and sets
#                         AV_MAY_MISS=1 for that one step call.
#   lib/verify/run.sh     sets AV_MAY_MISS=0 and AV_NOT_INSTALLED=0 when sourced (whatever the environment held).
#                         step: when AV_MAY_MISS=1 and the command exits 127, the step's line ends
#                         " SKIPPED: not installed", warn "SKIPPED: not installed (<label>)" (the label as step got it,
#                         so in a workspace "<repo>: <label>"), AV_NOT_INSTALLED+1, return 0. Every other exit is as now.
#                         finish: when AV_NOT_INSTALLED > 0, the PASS line's parenthesis ends
#                         "; <n> step(s) skipped: not installed", after any "; untested: ..." clause.
#   lib/verify/config.sh  unchanged: AV_* is already reserved, so a repo-config AV_MAY_MISS or AV_NOT_INSTALLED line is
#                         warned "<file>:<n>: <KEY> is reserved; line ignored".
#
# What this file pins (and nothing else): the texts above; that the run exits 0 and still writes the stamp; that the
# PASS line still matches the web mock's VERIFY_PASS_REGEX; that SKIP=lint is unchanged (SKIPPED BY CONFIG, no
# not-installed count); and that, with VERIFY_STAMP_TRUSTED set, the record hook records such a pass: its output has no
# "SKIPPED BY" and the fingerprint line is still the line just before the summary. The step count is never pinned.
#
# Kits are $WORK copies of a mock's kit/ with VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS dropped and the demo module
# (tests/mocks/workspace/kit/stack-demo.sh, which prints $AV_ROOT/.demo/plan-fast for "plan fast") as the one stack:
#   web   (web mock)        repo mode; VERIFY_STAMP=.agent/verify-stamp is the mock's own
#   webt  (web mock)        the same, plus VERIFY_STAMP_TRUSTED=$WORK/trusted, for the record hook
#   ws    (workspace mock)  a workspace at $WORK/ws: .wskit/kit.conf (BASE_BRANCH=dev), src/pkga and src/pkgc changed,
#                           src/pkgb clean
# A missing tool is a command that doesn't exist (bash exits 127). The driver runs by path ($CORE/bin/agent-verify), the
# record hook by path ($CORE/hooks/kit-record-verify.sh). Synthetic data only; nothing reaches the network. Scratch
# branches are trunk and dev, never main. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths, and the trusted file is named by one
umask 022
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
RECORD="$CORE/hooks/kit-record-verify.sh"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  VERIFY_STAMP_TRUSTED AGENT_SKIP_VERIFY_GATE VENDORED_PATHS KIT_STATUS_NOW MOCK_CONFIG_TRUST MOCK_TEST_GLOBS \
  MOCK_CALL_LOG AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE AV_MAY_MISS AV_NOT_INSTALLED CORE_HOME \
  KIT_DIR
MARKS="$WORK/marks"; mkdir -p "$MARKS"
MISSING=t8-no-such-linter   # no such command anywhere: bash exits 127
command -v "$MISSING" >/dev/null 2>&1 && { echo "$MISSING exists on PATH; the fixture needs it missing" >&2; exit 2; }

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
TD="$WORK/trusted"
KWEB=$(mkkit web web) || exit 2
KWT=$(mkkit webt web "VERIFY_STAMP_TRUSTED=$TD") || exit 2
KWS=$(mkkit ws workspace) || exit 2
PASS_RE=$(KIT_ADAPTER=$KWEB "$CORE/bin/kit-info" get VERIFY_PASS_REGEX) || exit 2
[[ -n "$PASS_RE" ]] || { echo "the web mock's VERIFY_PASS_REGEX is empty" >&2; exit 2; }

# ---- Repos ------------------------------------------------------------------------------------------------------------
mkrepo() {  # mkrepo <name> [<config line>...]: a kit-enabled web repo on trunk with src/app.sh changed; prints its path
  local d="$WORK/$1" l; shift
  new_git "$d" trunk || return 2
  mkdir -p "$d/.kit" "$d/src" "$d/.demo" || return 2
  printf 'BASE_BRANCH=trunk\n' > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.demo/\n/.agent/\n' > "$d/.gitignore"
  printf 'echo one\n' > "$d/src/app.sh"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf 'echo two\n' > "$d/src/app.sh"
  printf '%s\n' "$d"
}
sl() { printf 'step\t%s\t%s\t.\t%s\n' "$1" "$2" "$3"; }                      # sl <kind> <label> <command>
ml() { printf 'step\tlint\t%s\t.\t%s\tmay-be-missing\n' "$1" "$2"; }          # ml <label> <command>: marked lint
mk() { printf "echo ran >> '%s/%s'; " "$MARKS" "$1"; }                         # mk <name>: a command's marker part
marked() { [[ -s "$MARKS/$1" ]]; }
UNIT="$(mk unit)echo '# pass 1'"   # the test step every passing plan has
plan() {  # plan <repo> <line>...: the demo module applies there, and its fast plan is exactly these lines; no stamp
  rm -rf "$1/.demo" "$1/.agent/verify-stamp" "$MARKS"; mkdir -p "$1/.demo" "$MARKS" || return 2
  : > "$1/.demo/detect"
  local r=$1; shift
  printf '%s\n' "$@" > "$r/.demo/plan-fast"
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
lastl() {  # lastl <label> <ERE>: the last non-empty line matches
  if grep -qE -- "$2" <<<"$LASTL"; then ok; else bad "$1 (last line '$LASTL', wanted /$2/)"; fi
}
fail_at() {  # fail_at <label> <step label>: exit 1, failing at exactly that step
  code "$1: exit 1" 1
  local want="VERIFY fast: FAIL — at \"$2\""
  if [[ "$LASTL" == "$want" ]]; then ok; else bad "$1: fails at \"$2\" (last line '$LASTL')"; fi
}
fail_plan() {  # fail_plan <label>: exit 1, at a step naming the demo module and "plan fast"
  code "$1: exit 1" 1
  local fl; fl=$(grep -oE 'FAIL — at "[^"]*"' <<<"$out" | tail -n 1)
  if [[ "$fl" == *stack-demo* && "$fl" == *"plan fast"* ]]; then ok
  else bad "$1: fails at a step naming the module (stack-demo) and the verb (plan fast) (got '$fl')"; fi
}
no_stamp() { if [[ ! -e "$2/.agent/verify-stamp" ]]; then ok; else out="stamp: $(cat "$2/.agent/verify-stamp")"; bad "$1: no stamp written"; fi; }
SKIPLINE='SKIPPED: not installed'
clause() { printf '^VERIFY fast: PASS \\([0-9]+ steps%s; %s step\\(s\\) skipped: not installed\\)' "${2:-}" "$1"; }   # clause <n> [<before>]

R=$(mkrepo web) || exit 2

# ---- R13: a marked lint step exiting 127 is skipped, warned and counted -------------------------------------------------
plan "$R" "$(sl lint 'lint style' "$(mk style)echo style ok")" "$(ml 'lint types' "$(mk types)$MISSING --check src")" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
code "marked lint, exit 127: the run passes" 0
has "marked lint, exit 127: its line says SKIPPED: not installed" "^▶ lint types $SKIPLINE"
has "marked lint, exit 127: the summary warns, naming the step" "^  ! $SKIPLINE \\(lint types\\)\$"
lastl "marked lint, exit 127: the PASS line counts one step skipped" "$(clause 1)"
if grep -qE -- "$PASS_RE" <<<"$LASTL"; then ok; else bad "marked lint, exit 127: the PASS line still matches VERIFY_PASS_REGEX (/$PASS_RE/)"; fi
hasnt "marked lint, exit 127: no SKIPPED BY line" 'SKIPPED BY'
if marked types; then ok; else bad "marked lint, exit 127: the marked step's command ran"; fi
if marked unit; then ok; else bad "marked lint, exit 127: the steps after it still ran"; fi
if [[ -f "$R/.agent/verify-stamp" ]] && grep -qxE '[0-9a-f]{64}' "$R/.agent/verify-stamp"; then ok
else out=$(cat "$R/.agent/verify-stamp" 2>&1); bad "marked lint, exit 127: the pass writes the stamp (VERIFY_STAMP)"; fi

plan "$R" "$(ml 'lint types' "$MISSING")" "$(ml 'lint docs' "$MISSING --docs")" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
code "two marked lint steps, exit 127: the run passes" 0
has "two marked lint steps: the first is warned" "^  ! $SKIPLINE \\(lint types\\)\$"
has "two marked lint steps: the second is warned" "^  ! $SKIPLINE \\(lint docs\\)\$"
lastl "two marked lint steps: the PASS line counts 2" "$(clause 2)"

plan "$R" "$(printf 'untested\tpkg-x\tno test runner\n')" "$(ml 'lint types' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
code "an untested package and a skip: the run passes" 0
lastl "an untested package and a skip: the not-installed clause comes after the untested clause" "$(clause 1 '; untested: 1 packages')"

# ---- R14: these fail as in 0.3.2 ----------------------------------------------------------------------------------------
plan "$R" "$(sl lint 'lint types' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
fail_at "unmarked lint, exit 127" "lint types"
hasnt "unmarked lint, exit 127: nothing says not installed" "$SKIPLINE"
no_stamp "unmarked lint, exit 127" "$R"
if marked unit; then bad "unmarked lint, exit 127: no later step ran"; else ok; fi

plan "$R" "$(printf 'step\tlint\tlint types\t.\t%s\tmaybe-missing\n' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
fail_at "a lint line ending in a field that isn't exactly may-be-missing, exit 127" "lint types"

for e in 1 126; do
  plan "$R" "$(ml 'lint types' "exit $e")" "$(sl test 'unit tests' "$UNIT")"
  av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
  fail_at "marked lint, exit $e" "lint types"
  hasnt "marked lint, exit $e: nothing says not installed" "$SKIPLINE"
  no_stamp "marked lint, exit $e" "$R"
done

RX=$(mkrepo web-extra "EXTRA_FAST_CMD=$MISSING --all") || exit 2
plan "$RX" "$(ml 'lint types' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$RX" KIT_ADAPTER="$KWEB" "$AV" fast
fail_at "EXTRA_FAST_CMD exiting 127 (beside a marked step)" "extra: $MISSING --all"
no_stamp "EXTRA_FAST_CMD exiting 127" "$RX"

# ---- R12: the plan check takes the field on lint only, with its four fields before it ----------------------------------
for k in test build extra; do
  plan "$R" "$(printf 'step\t%s\t%s step\t.\t%secho "# pass 1"\tmay-be-missing\n' "$k" "$k" "$(mk "field-$k")")" "$(sl test 'unit tests' "$UNIT")"
  av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
  fail_plan "may-be-missing on a step of kind $k"
  if marked "field-$k"; then bad "may-be-missing on a step of kind $k: the step didn't run"; else ok; fi
  if marked unit; then bad "may-be-missing on a step of kind $k: no step of the plan ran"; else ok; fi
  no_stamp "may-be-missing on a step of kind $k" "$R"
done
plan "$R" "$(printf 'step\tlint\tlint types\t.\tmay-be-missing\n')" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
fail_plan "a lint line with three fields before may-be-missing (no command)"
hasnt "a lint line with no command: nothing says not installed" "$SKIPLINE"
plan "$R" "$(printf 'step\tlint\tlint types\tmay-be-missing\n')" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" "$AV" fast
fail_plan "a lint line with two fields before may-be-missing"

# ---- R14: nothing but a module's plan marks a step -----------------------------------------------------------------------
plan "$R" "$(sl lint 'lint types' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" AV_MAY_MISS=1 AV_NOT_INSTALLED=3 "$AV" fast
fail_at "AV_MAY_MISS=1 exported into agent-verify's environment: an unmarked 127 still fails" "lint types"
hasnt "AV_MAY_MISS=1 exported: nothing says not installed" "$SKIPLINE"

plan "$R" "$(sl lint 'lint style' 'echo style ok')" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" AV_MAY_MISS=1 AV_NOT_INSTALLED=3 "$AV" fast
code "AV_NOT_INSTALLED=3 exported, nothing skipped: the run passes" 0
hasnt "AV_NOT_INSTALLED=3 exported, nothing skipped: no not-installed clause" 'skipped: not installed'

plan "$R" "$(ml 'lint types' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$R" KIT_ADAPTER="$KWEB" AV_NOT_INSTALLED=3 "$AV" fast
code "AV_NOT_INSTALLED=3 exported, one skip: the run passes" 0
lastl "AV_NOT_INSTALLED=3 exported, one skip: the count starts at 0 (1, not 4)" "$(clause 1)"

RC=$(mkrepo web-cfg 'AV_MAY_MISS=1' 'AV_NOT_INSTALLED=7') || exit 2
plan "$RC" "$(sl lint 'lint types' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$RC" KIT_ADAPTER="$KWEB" "$AV" fast
fail_at "repo config setting AV_MAY_MISS=1: an unmarked 127 still fails" "lint types"
has "repo config: the AV_MAY_MISS line is warned as reserved and ignored" 'AV_MAY_MISS is reserved; line ignored'
has "repo config: the AV_NOT_INSTALLED line is warned as reserved and ignored" 'AV_NOT_INSTALLED is reserved; line ignored'
plan "$RC" "$(ml 'lint types' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$RC" KIT_ADAPTER="$KWEB" "$AV" fast
code "repo config setting AV_NOT_INSTALLED=7, one skip: the run passes" 0
lastl "repo config setting AV_NOT_INSTALLED=7, one skip: the count is 1" "$(clause 1)"

# ---- SKIP=lint is as before -------------------------------------------------------------------------------------------
RS=$(mkrepo web-skip 'SKIP=lint') || exit 2
plan "$RS" "$(ml 'lint types' "$(mk types)$MISSING")" "$(sl lint 'lint style' "$(mk style)$MISSING")" "$(sl test 'unit tests' "$UNIT")"
av "$RS" KIT_ADAPTER="$KWEB" "$AV" fast
code "SKIP=lint: the run passes" 0
has "SKIP=lint: SKIPPED BY CONFIG: lint" 'SKIPPED BY CONFIG: lint'
hasnt "SKIP=lint: nothing says not installed" 'not installed'
lastl "SKIP=lint: the PASS line has no not-installed clause" '^VERIFY fast: PASS \([0-9]+ steps\)'
if marked types || marked style; then bad "SKIP=lint: no lint step ran"; else ok; fi
if marked unit; then ok; else bad "SKIP=lint: the test step ran"; fi

# ---- The trusted stamp: the record hook records a pass with a skip ------------------------------------------------------
RT=$(mkrepo web-trusted) || exit 2
plan "$RT" "$(ml 'lint types' "$MISSING")" "$(sl test 'unit tests' "$UNIT")"
AVOUT=$(cd "$RT" && KIT_ADAPTER=$KWT "$AV" fast </dev/null 2>"$WORK/av.err"); rc=$?
decolor "$AVOUT"; out=$DC
if (( SHOW )); then printf '\n$ (%s) agent-verify fast (trusted)\n%s\n' "$RT" "$AVOUT"; fi
code "VERIFY_STAMP_TRUSTED set, one skip: the run passes" 0
has "VERIFY_STAMP_TRUSTED set: the skip is warned" "^  ! $SKIPLINE \\(lint types\\)\$"
hasnt "VERIFY_STAMP_TRUSTED set: the output has no SKIPPED BY" 'SKIPPED BY'
NE=$(grep -v '^[[:space:]]*$' <<<"$DC")
mapfile -t LN <<<"$NE"
n=${#LN[@]}
FP=$(cat "$RT/.agent/verify-stamp" 2>/dev/null)
if [[ "$FP" =~ ^[0-9a-f]{64}$ ]]; then ok; else out="stamp: $FP"; bad "VERIFY_STAMP_TRUSTED set: the in-checkout stamp is written"; fi
if (( n >= 2 )) && grep -qE -- "$(clause 1)" <<<"${LN[n-1]}"; then ok; else bad "VERIFY_STAMP_TRUSTED set: the summary, with its clause, is the last line"; fi
eq "VERIFY_STAMP_TRUSTED set: the line just before the summary is the fingerprint line" "${LN[n-2]:-}" "fingerprint: $FP"
c=$(grep -c '^fingerprint:' <<<"$DC")
eq "VERIFY_STAMP_TRUSTED set: one fingerprint line" "$c" 1
PAY=$(jq -n --arg cwd "$RT" --arg c "mock-verify fast" --arg o "$AVOUT" '
  {session_id: "t8-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
   hook_event_name: "PostToolUse", tool_name: "Bash",
   tool_input: {command: $c, description: "synthetic", timeout: 600000, run_in_background: false},
   tool_response: {stdout: $o, stderr: "", interrupted: false, isImage: false}, tool_use_id: "toolu_t8_synthetic"}') || exit 2
( cd "$RT" && printf '%s' "$PAY" | KIT_ADAPTER=$KWT "$RECORD" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
eq "the record hook exits 0" "$hrc" 0
TF="$TD/$(printf '%s' "$RT" | sha256sum | cut -d' ' -f1)"
if [[ -f "$TF" ]] && cmp -s "$TF" <(printf '%s\n' "$FP"); then ok
else out="trusted: $(cat "$TF" 2>&1); hook: $(cat "$WORK/hook.err" "$WORK/hook.out")"; bad "the record hook records the pass with a skip in the trusted stamp"; fi

# ---- A workspace: the label carries the repo's name -----------------------------------------------------------------------
WS="$WORK/ws"
mkdir -p "$WS/.wskit" || exit 2
printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
for p in pkga pkgb pkgc; do
  mkdir -p "$WS/src/$p/src" "$WS/src/$p/.demo" || exit 2
  git init -q -b dev "$WS/src/$p" || exit 2
  printf 'export const app = 1;\n' > "$WS/src/$p/src/app.js"
  : > "$WS/src/$p/.demo/detect"
  { ml 'lint types' "$MISSING"; sl test 'unit tests' "echo '# pass 1'"; } > "$WS/src/$p/.demo/plan-fast"
  git -C "$WS/src/$p" add -A && git -C "$WS/src/$p" commit -qm base || exit 2
done
printf 'export const app = 2;\n' > "$WS/src/pkga/src/app.js"
printf 'export const app = 3;\n' > "$WS/src/pkgc/src/app.js"
av "$WS" KIT_ADAPTER="$KWS" "$AV" fast
code "workspace, a marked skip in two changed repos: the run passes" 0
has "workspace: the step's line names the repo" "^▶ src/pkga: lint types $SKIPLINE"
has "workspace: the warning's label carries the first repo's name" "^  ! $SKIPLINE \\(src/pkga: lint types\\)\$"
has "workspace: the warning's label carries the second repo's name" "^  ! $SKIPLINE \\(src/pkgc: lint types\\)\$"
lastl "workspace: the PASS line counts 2" "$(clause 2)"
sl lint 'lint types' "$MISSING" > "$WS/src/pkga/.demo/plan-fast"
av "$WS" KIT_ADAPTER="$KWS" "$AV" fast
fail_at "workspace, an unmarked 127" "src/pkga: lint types"

finish
