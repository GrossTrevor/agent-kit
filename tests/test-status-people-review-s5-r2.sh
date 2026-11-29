#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown and regexes
# core-status-people, S5 review round 2, finding 1 (docs/proposals/core-status-people-review-s5-r2.md): a word that
# ends in "confidence:" (Overconfidence: high) is not the Confidence field. hawthorne decide's floor (hw_confs) and the
# decision lint (dec_lint) both need a left boundary on the key. Every earlier test file is locked, so it is all here.
# - refused: a brief whose only key is Overconfidence:, Selfconfidence: or NoConfidence: (decide exits 3 or 2 and writes
#   and records nothing; kit-status decision add exits 2);
# - allowed: Confidence: high, **Confidence:** high, (Confidence: high) and _Confidence: medium_ (decide exits 0 with
#   decided-by-hawthorne; decision add accepts each).
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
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
SLUG=conf-demo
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
hw() { NOW=$((NOW + 60)); out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
       if (( SHOW )); then printf '\n$ hawthorne %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
hw preflight "$SLUG"; code "fixture: preflight passes" 0
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture: init makes the run" 0

B="$WORK/brief.md" AN="$WORK/answer.md"
# brief <recommendation line> [<line after it>]: a brief like the stub's, with the Confidence text under test
N=0
brief() {
  N=$((N + 1))
  {
    printf '### D-?: Which layout should case %s use?   [blocks: T1]  [reversible: yes]\n' "$N"
    printf '%s\n' "**Why it matters now:** the task can't finish without this, and a wrong guess means rework." \
      '**Context:** requirements.md R1 leaves it open. Guess: either works.' '**Options:**' \
      "  A. The simple way $D small, one file." "  B. The other way $D larger, rules nothing out." \
      "$1"
    [[ -z "${2:-}" ]] || printf '%s\n' "$2"
    printf '%s\n' '  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.' \
      '**Timeline impact:** none.'
  } > "$B"
}
printf 'Option: A\nWhy: the smallest change inside the spec\nReverse: move the file back\nCost: ten minutes\n' > "$AN"
LOG="$P/docs/specs/$SLUG/decisions.md"
state() { cat "$LOG" "$P"/.agent/hawthorne/run-*.json 2>/dev/null | cksum; }

# ---- hawthorne decide: the floor ------------------------------------------------------------------------------------------
for key in 'Overconfidence' 'Selfconfidence' 'NoConfidence' 'overconfidence'; do
  brief "**Recommendation:** A because it's smaller. $key: high."
  before=$(state)
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
  if (( rc == 2 || rc == 3 )); then ok; else bad "F1: '$key: high' is refused (exit 2 or 3), got $rc"; fi
  eq "F1: '$key: high' writes nothing to decisions.md and records nothing in the run" "$(state)" "$before"
  brief "**Recommendation:** A because it's smaller." "  $key: high"
  before=$(state)
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
  if (( rc == 2 || rc == 3 )); then ok; else bad "F1: '$key: high' on the next line is refused (exit 2 or 3), got $rc"; fi
  eq "F1: '$key: high' on the next line writes and records nothing" "$(state)" "$before"
done
for form in 'Confidence: high' '**Confidence: high**' '(Confidence: high.)' '_Confidence: medium._'; do
  brief "**Recommendation:** A because it's smaller. $form"
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
  code "F1 twin: $form: exit 0" 0; has "F1 twin: $form: decided-by-hawthorne" '^D-[0-9]+ decided-by-hawthorne'
done

# ---- kit-status decision add: the lint ------------------------------------------------------------------------------------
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
  out=$(cd "$R" && KIT_ADAPTER="$KA" "$KS" decision add lint-demo --file "$WORK/add.md" --by lead 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status decision add\n%s\nexit %s\n' "$out" "$rc"; fi
}
for key in 'Overconfidence' 'Selfconfidence' 'NoConfidence'; do
  add "$key: high"; code "F1: decision add refuses '$key: high'" 2
done
for form in 'Confidence: high' '**Confidence: high**' '(Confidence: high.)' '_Confidence: medium._'; do
  add "$form"; code "F1 twin: decision add accepts $form" 0
done

finish
