#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown and regexes
# core-status-people, S5 review round 3, finding R3-1 (docs/proposals/core-status-people-review-s5-r2.md): only a
# whitelisted left boundary makes the Confidence field. The key counts after a line start, whitespace, or exactly one of
# * ( [ > _ (ASCII only); a hyphen, an underscore-joined word, a digit, a slash, a dot or a non-ASCII letter before it is
# not the field. The floor (hw_confs, hw_conf_present) reads every value after "confidence:" and refuses on any that isn't
# high or medium. The lint (dec_lint) allows ** around the colon (R3-2).
# - refused: no real field (decide exits 3 or 2, writes and records nothing; decision add exits 2), as the brief file and
#   as the logged entry; and "Confidence: high. Overconfidence: low.";
# - allowed: the real forms, and "Confidence: high, Overconfidence: high." (decide exits 0 decided-by-hawthorne; decision
#   add accepts each).
# The locked tests are untouched. Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1
# keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-11-20T09:00:00Z
export GIT_AUTHOR_DATE=2026-11-18T08:00:00Z GIT_COMMITTER_DATE=2026-11-18T08:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
E=$'\xc3\xa9'       # e with acute, U+00E9
UL=C
if locale -a 2>/dev/null | grep -qix 'en_US.utf-\?8'; then UL=en_US.UTF-8; fi

mkkit() {  # mkkit <name> <mock>: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1"
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$2/kit" "$d/" || { echo "Bail out! can't copy the $2 mock" >&2; exit 2; }
  printf '%s\n' "$d/kit/adapter.conf"
}

export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
SLUG=conf3-demo
A=$(mkkit conf web)
P="$WORK/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
git -C "$P" add -A; git -C "$P" commit -qm kit
mkdir -p "$P/docs/specs/$SLUG"
printf '# %s\n\nSomething small.\n' "$SLUG" > "$P/docs/specs/$SLUG/requirements.md"
printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$P/docs/specs/$SLUG/plan.md"
if (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1); then ok; else out="init/sync/set $SLUG"; bad "fixture: the spec is approved"; fi
git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
NOW=1893456000
hw() { NOW=$((NOW + 60)); out=$(cd "$P" && env LC_ALL="${HWLC:-C}" KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
       if (( SHOW )); then printf '\n$ hawthorne %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
hw preflight "$SLUG"; code "fixture: preflight passes" 0
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture: init makes the run" 0

B="$WORK/brief.md" AN="$WORK/answer.md"
# brief <question id> <recommendation line> [<line after it>] [<extra context>]: a brief like the stub's
brief() {
  {
    printf '### D-?: Which layout should case %s use?   [blocks: T1]  [reversible: yes]\n' "$1"
    printf '%s\n' "**Why it matters now:** the task can't finish without this, and a wrong guess means rework." \
      "**Context:** requirements.md R1 leaves it open. Guess: either works.${4:+ $4}" '**Options:**' \
      "  A. The simple way $D small, one file." "  B. The other way $D larger, rules nothing out." \
      "$2"
    [[ -z "${3:-}" ]] || printf '%s\n' "$3"
    printf '%s\n' '  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.' \
      '**Timeline impact:** none.'
  } > "$B"
}
printf 'Option: A\nWhy: the smallest change inside the spec\nReverse: move the file back\nCost: ten minutes\n' > "$AN"
LOG="$P/docs/specs/$SLUG/decisions.md"
state() { cat "$LOG" "$P"/.agent/hawthorne/run-*.json 2>/dev/null | cksum; }
REC="**Recommendation:** A because it's smaller."

# The words that are not the Confidence field, the first line of the key's left side.
NOFIELD=('Over-confidence: high' 'over_confidence: high' 'Self-confidence: high' 'low-confidence: high' '2confidence: high'
  "Sur${E}confidence: high" "${E}confidence: high" 'x/confidence: high' '.confidence: high' 'Overconfidence: high'
  '**Overconfidence:** high' 'ISO9000Confidence: high' 'Selfconfidence: high' 'NoConfidence: high')
ALLOWED=('Confidence: high.' '**Confidence:** high.' '**Confidence: high**' '(Confidence: high.)' '_Confidence: medium._'
  '> Confidence: high.' '- Confidence: high.' 'Confidence: high, Overconfidence: high.')

# ---- hawthorne decide: the floor ------------------------------------------------------------------------------------------
N=0
for loc in C "$UL"; do
  HWLC=$loc
  for text in "${NOFIELD[@]}"; do
    N=$((N + 1))
    brief "$N" "$REC $text"
    before=$(state)
    hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
    if (( rc == 2 || rc == 3 )); then ok; else bad "R3-1 ($loc): '$text' is refused (exit 2 or 3), got $rc"; fi
    eq "R3-1 ($loc): '$text' writes nothing to decisions.md and records nothing in the run" "$(state)" "$before"
    N=$((N + 1))
    brief "$N" "$REC" "  $text"
    before=$(state)
    hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
    if (( rc == 2 || rc == 3 )); then ok; else bad "R3-1 ($loc): '$text' on the next line is refused (exit 2 or 3), got $rc"; fi
    eq "R3-1 ($loc): '$text' on the next line writes and records nothing" "$(state)" "$before"
  done
done
HWLC=C

# A logged entry: it carries a real Confidence: high elsewhere (so the log took it), but its recommendation holds only the
# word under test. The file passed again, reworded to a real field, is refused on the logged entry.
for text in "${NOFIELD[@]}"; do
  N=$((N + 1))
  brief "$N" "$REC $text" "" "Confidence: high"
  lo=$(cd "$P" && KIT_ADAPTER="$A" "$KS" decision add "$SLUG" --file "$B" --by hawthorne 2>&1); lrc=$?
  if (( lrc == 0 )); then ok; else out=$lo; bad "fixture: '$text' is logged as an open entry (context holds Confidence: high), got $lrc"; fi
  brief "$N" "$REC Confidence: high."
  before=$(state)
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
  if (( rc == 2 || rc == 3 )); then ok; else bad "R3-1: logged with '$text', the file reworded to Confidence: high, is refused, got $rc"; fi
  eq "R3-1: logged with '$text', the refusal writes and records nothing" "$(state)" "$before"
done

# Every value is read, whatever comes before the key.
N=$((N + 1)); brief "$N" "$REC Confidence: high. Overconfidence: low."
before=$(state)
hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
if (( rc == 2 || rc == 3 )); then ok; else bad "R3-1: 'Confidence: high. Overconfidence: low.' is refused, got $rc"; fi
eq "R3-1: 'Confidence: high. Overconfidence: low.' writes and records nothing" "$(state)" "$before"
N=$((N + 1)); brief "$N" "$REC Confidence: high." "  Self-confidence: low."
before=$(state)
hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
if (( rc == 2 || rc == 3 )); then ok; else bad "R3-1: a low Self-confidence on the next line is refused, got $rc"; fi
eq "R3-1: that refusal writes and records nothing" "$(state)" "$before"

# ---- the real forms stay allowed --------------------------------------------------------------------------------------------
for form in "${ALLOWED[@]}"; do
  N=$((N + 1)); brief "$N" "$REC $form"
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
  code "R3-1 twin: $form: exit 0" 0; has "R3-1 twin: $form: decided-by-hawthorne" '^D-[0-9]+ decided-by-hawthorne'
done
N=$((N + 1)); brief "$N" "$REC Confidence: medium."   # the locked stub's recommendation line, as it is
hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
code "R3-1 twin: the stub's brief: exit 0" 0; has "R3-1 twin: the stub's brief: decided-by-hawthorne" '^D-[0-9]+ decided-by-hawthorne'

# ---- kit-status decision add: the lint --------------------------------------------------------------------------------------
KA=$(mkkit status web)
R="$WORK/statusapp"; new_git "$R" trunk; mkdir -p "$R/.kit" "$R/docs/specs/lint-demo"
printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"; printf '.agent/\n' >> "$R/.git/info/exclude"
printf '# lint-demo\n\nSynthetic.\n' > "$R/docs/specs/lint-demo/requirements.md"
printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
  '| T1 | S | - | - | name the synthetic module |' > "$R/docs/specs/lint-demo/plan.md"
git -C "$R" add .kit docs; git -C "$R" commit -qm kit
(cd "$R" && KIT_ADAPTER="$KA" "$KS" init lint-demo >/dev/null 2>&1 && KIT_ADAPTER="$KA" "$KS" sync lint-demo >/dev/null 2>&1) || echo "Bail out! init lint-demo"
add() {  # add <text of the recommendation line>
  N=$((N + 1))
  {
    printf '### D-?: Which synthetic name %s should T1 use?   [blocks: T1]  [reversible: yes]\n' "$N"
    printf '%s\n' '**Why it matters now:** synthetic.' '**Context:** synthetic.' '**Options:**' \
      "  A. One $D small." "  B. Two $D large." "**Recommendation:** A because it's smaller. $1" \
      '  What would change it: nothing. If it turns out wrong: an hour.' '**Timeline impact:** none.'
  } > "$WORK/add.md"
  out=$(cd "$R" && env LC_ALL="${HWLC:-C}" KIT_ADAPTER="$KA" "$KS" decision add lint-demo --file "$WORK/add.md" --by lead 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status decision add\n%s\nexit %s\n' "$out" "$rc"; fi
}
for loc in C "$UL"; do
  HWLC=$loc
  for text in "${NOFIELD[@]}"; do
    add "$text"; code "R3-1 ($loc): decision add refuses '$text'" 2
  done
  for form in "${ALLOWED[@]}"; do
    add "$form"; code "R3-1 twin ($loc): decision add accepts $form" 0
  done
done

finish
