#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown and regexes
# core-status-people T12 (tasks.md T11 and T12; R10, R11, R15; D-4 A): S5 review round 2's finding 2
# (docs/proposals/core-status-people-review-s5-r2.md), a false refusal. The floor refuses a Recommendation only when
# another letter is joined to its leading letter as a second choice; a reason that mentions another option, an id such
# as C-19, "plan B", "A/B test" or "B-tree" is decided. The Option field keeps its full scan.
# On scratch copies of both mocks (the web mock, one repo on branch trunk; the workspace mock, specs at a root outside
# any repo), each with a scratch run made as tests/test-hawthorne-decide-floor.sh makes one, then $CORE/bin/hawthorne
# decide called directly. Every brief is in the CORE-RULES format: options A, B and "(C. defer ...)", [reversible: yes],
# Confidence: high; the answer is "Option: <letter>".
# - allowed (exit 0, decided-by-hawthorne in the log and the run file): finding 2's repro forms, Option matching;
# - refused (exit 3, "names no option of the brief, or more than one", nothing written or recorded): A or B, A/B,
#   A and B, Option A or Option B, A, B and A & C leading the Recommendation; each sits next to an allowed twin (R15);
# - the Option field: "Option: A or B", "Option: A, not B" and "Option: A/B" still refused, "Option: A" allowed;
# - guard rows, kept light (the r1, r2 and r3 files run separately): Confidence missing, and the deferral chosen.
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
SLUG=names-demo
NAMES='names no option of the brief, or more than one'

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
mkkit() {  # mkkit <name> <mock>: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1"
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$2/kit" "$d/" || { echo "Bail out! can't copy the $2 mock" >&2; exit 2; }
  printf '%s\n' "$d/kit/adapter.conf"
}
NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() {  # ks <args...>: kit-status from $P with $A, stdout and stderr in $out, the exit in $rc
  out=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
spec_files() {  # spec_files <specs dir>: requirements and a one-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$1/$SLUG/plan.md"
}
approve() {  # init, sync and approve the spec in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
# place <name> <mock> <adapter>: a scratch checkout of that mock with an approved spec and a run; sets P, A, LOG, J
place() {
  local n=$1 m=$2 r; A=$3
  if [[ "$m" == web ]]; then
    P="$WORK/$n/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs"; approve
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    LOG="$P/docs/specs/$SLUG/decisions.md"
  else
    P="$WORK/$n/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs"; approve
    LOG="$P/specs/$SLUG/decisions.md"
  fi
  hw preflight "$SLUG"
  code "fixture ($n): preflight passes" 0
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($n): init makes the run" 0
  J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"
  if [[ -f "$J" ]]; then ok; else out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($n): the run file exists"; fi
}

# ---- Briefs and answers ---------------------------------------------------------------------------------------------
B="$WORK/brief.md" AN="$WORK/answer.md" Q=0
# mkbrief <recommendation text> [<confidence text>]: a CORE-RULES brief with options A, B and (C. defer ...), a new
# question each time. The Recommendation line is "**Recommendation:** <text> <confidence text>"; the confidence text
# defaults to "Confidence: high." and an empty one leaves the field out.
mkbrief() {
  local conf=${2-Confidence: high.}
  Q=$((Q + 1))
  {
    printf '### D-?: Which layout should case %s use?   [blocks: T1]  [reversible: yes]\n' "$Q"
    printf '%s\n' "**Why it matters now:** the task can't finish without this, and a wrong guess means rework." \
      '**Context:** requirements.md R1 leaves it open. Guess: either works.' '**Options:**' \
      "  A. The simple way $D small, one file." "  B. The other way $D larger, rules nothing out." \
      "  (C. defer $D the default the agent would use)" \
      "**Recommendation:** $1${conf:+ $conf}" \
      '  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.' \
      '**Timeline impact:** none.'
  } > "$B"
}
mkanswer() {  # mkanswer <Option: text>: the stub's in-rules answer, choosing it
  printf 'Option: %s\nWhy: the smallest change inside the spec\nReverse: move the file back\nCost: ten minutes\n' "$1" > "$AN"
}

# ---- Deciding, and what a refusal and an answer leave behind ------------------------------------------------------
snap() {  # the log, byte for byte, and how many decisions the run file has recorded
  if [[ -f "$LOG" ]]; then cat "$LOG"; else echo '(no decisions.md)'; fi
  printf '\n#decisions in the run file: %s\n' "$(jq -c '.decisions | length' "$J" 2>&1)"
}
SNAP="" NREC=0
decide() {  # decide: hawthorne decide on $B and $AN at --risk low, after a snapshot
  SNAP=$(snap); NREC=$(jq '.decisions | length' "$J" 2>/dev/null || echo 0)
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
}
refused() {  # refused <label> <reason, literal>: the last decide was refused for that reason and left nothing behind
  local L=$1 o=$out
  code "$L: exit 3" 3
  has "$L: prints OUTSIDE THE RULES" '^OUTSIDE THE RULES: '
  hasF "$L: says why" "$2"
  hasF "$L: prints the park step" "Park the task with this brief: hawthorne task <slug> <id> park --kind decision --brief-file $B"
  eq "$L: nothing written to decisions.md, and no answer recorded in the run" "$(snap)" "$SNAP"
  out=$o
}
allowed() {  # allowed <label> <letter>: the last decide answered that option, as decided-by-hawthorne, in the log and the run
  local L=$1 o=$out d n
  code "$L: exit 0" 0
  has "$L: says decided-by-hawthorne" '^D-[0-9]+ decided-by-hawthorne'
  d=$(grep -oE '^D-[0-9]+' <<<"$out" | head -n1)
  if [[ -n "$d" ]]; then
    ks decision show "$SLUG" "$d"
    has "$L: $d is decided-by-hawthorne in decisions.md" '^\*\*Status:\*\* decided-by-hawthorne'
    has "$L: with Hawthorne's answer, option $2" "^\*\*Answer \(Hawthorne, review in the morning\):\*\* Option $2\."
  fi
  n=$(jq '.decisions | length' "$J" 2>/dev/null || echo 0)
  eq "$L: the run file records one more decision" "$n" "$((NREC + 1))"
  out=$o
}

# ---- The cases: <allowed|refused>|<the answer's letter>|<the Recommendation's text before Confidence: high.> -----------
# Each refused case comes first, its allowed twin right after it (R15): the twin keeps the leading letter and the other
# letter, and says it as a reason rather than as a second choice. Finding 2's repro forms are all among the allowed.
CASES=(
  "refused|A|A or B: either works for T1."
  "allowed|A|A over B because it's smaller."
  "refused|A|A/B, whichever is smaller."
  "allowed|A|A because the A/B test showed it's smaller."
  "refused|A|A and B together, one file each."
  "allowed|A|A because B needs a migration."
  "refused|A|Option A or Option B: both are small."
  "allowed|A|Option A, not Option B: it keeps plan B open."
  "refused|A|A, B: both are small."
  "allowed|A|A, not C: the task can't wait."
  "refused|A|A & C: start small, then wait."
  "allowed|A|A because C-19's floor already holds for it."
  "refused|B|B or A: either rules nothing out."
  "allowed|B|B over A because it rules nothing out."
  "allowed|A|A because it keeps plan B open."
  "allowed|A|A because a B-tree supports range scans."
)

for m in web workspace; do
  K=$(mkkit "$m" "$m")
  place "$m" "$m" "$K"

  # ---- Finding 2: the Recommendation's scan ---------------------------------------------------------------------------
  for c in "${CASES[@]}"; do
    kind=${c%%|*} rest=${c#*|}; letter=${rest%%|*} text=${rest#*|}
    mkbrief "$text"; mkanswer "$letter"; decide
    if [[ "$kind" == refused ]]; then
      refused "finding 2 ($m): Recommendation '$text', Option: $letter, is a second choice" "option $letter: the answer or the recommendation $NAMES"
    else
      allowed "finding 2 ($m): Recommendation '$text', Option: $letter, is a reason" "$letter"
    fi
  done

  # ---- The Option field keeps its full scan -------------------------------------------------------------------------
  for opt in 'A or B' 'A, not B' 'A/B'; do
    mkbrief "A because it's smaller."; mkanswer "$opt"; decide
    refused "Option field ($m): 'Option: $opt' still names a second option" "option A: the answer or the recommendation $NAMES"
  done
  mkbrief "A because it's smaller."; mkanswer A; decide
  allowed "Option field ($m): its twin, 'Option: A'" A

  # ---- Guard rows: earlier refusals still hold ------------------------------------------------------------------------
  mkbrief "A because B needs a migration." ''; mkanswer A; decide
  out2=$out; out=$(cat "$B"); hasnt "fixture ($m): the brief has no Confidence:" '[Cc]onfidence'; out=$out2
  refused "guard ($m): a reason naming B, with no Confidence: at all" 'confidence is missing'
  mkbrief "A because B needs a migration." 'Confidence: low.'; mkanswer A; decide
  refused "guard ($m): a reason naming B, with Confidence: low" 'confidence is low'
  mkbrief "C because the task can wait for A or B."; mkanswer C; decide
  refused "guard ($m): the deferral chosen as recommended" 'option C is the deferral'
  mkbrief "C because the task can wait."; mkanswer C; decide
  refused "guard ($m): the deferral chosen, its reason naming no other option" 'option C is the deferral'
  mkbrief "A because B needs a migration."; mkanswer B; decide
  refused "guard ($m): Option: B against a Recommendation of A whose reason names B" "option B isn't the brief's recommendation (A)"
done

finish
