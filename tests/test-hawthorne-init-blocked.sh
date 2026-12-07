#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and markdown
# Hawthorne and tasks blocked by hand (core-0-7-0-status T18, tasks.md T17: R10, R11; design §4 "Init parks
# hand-blocked tasks" and "questions"; R33 and D-3 A make both deliberate changes). On scratch copies of both mocks
# (mocks/web, one repo; mocks/workspace, specs at the workspace root), under tests/lib.sh's HOME, the core by path.
# No run is approved or started: init writes the run file, and `hawthorne report` is computed from it.
# The spec has seven tasks:
#   T1 pending, with a verify command;   T2 blocked by hand ("a synthetic vendor reply");
#   T3 pending, waiting on the open D-1; T4 pending, with no verify command in plan.md;
#   T5 done, with no verify command;     T6 started, then blocked by hand ("a synthetic licence check");
#   T7 blocked by hand and waiting on the open D-2.
# 1. R10: init parks T2 and T6 with {kind: hand, d: null, waiting: "You: <reason>; then kit-status set <slug> task
#    <id> unblock", command: null, log: null} (design §4, exactly). Unchanged: T3 and T7 are parked as kind decision
#    on D-1 and D-2, T1 and T4 are pending and not parked, and T5 isn't in the run.
# 2. R10: the morning report gives T2's and T6's reasons under "Parked because" ("it was blocked before the run:
#    <reason>"); T3's stays "it needs a decision outside the rules".
# 3. R11: `hawthorne questions` adds "### <slug>: tasks with no verify command in plan.md" (T4 alone: T5 is done) and
#    "### <slug>: tasks already blocked" (`T2 — <reason>`, `T6 — <reason>`, `T3 — waiting on D-1`, and T7). A spec
#    whose tasks all have a verify command and none blocked adds neither section, and a slug with no status file adds
#    nothing (both as in 0.6.2).
# Fail until T18: the hand parks, the report's two lines and the two questions sections. Pass before and after: the
# unchanged parks and pending tasks, T3's report line and the sections that must stay absent. Synthetic data only.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW REPO_DECISIONS_FILE IDENTIFIER_PATTERNS
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=hand-demo CLEAN=clean-demo
R2='a synthetic vendor reply' R6='a synthetic licence check' R7='a synthetic font choice'
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands --------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (3 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P ($M)"; }
block() { printf '%s' "$3" > "$WORK/reason.txt"; ks set "$1" task "$2" block --reason-file "$WORK/reason.txt"; }
g() { git -C "$1" "${@:2}" >/dev/null 2>&1 || bail "git ${*:2} in $1"; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasX() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line '$2')"; fi; }
hasntX() { if grep -qxF -- "$2" <<<"$out"; then bad "$1 (must not have the line '$2')"; else ok; fi; }
section() {  # section <heading text>: the lines under "### <heading>" in $out, up to the next blank line or heading
  awk -v h="### $1" '$0 == h { on = 1; next } on && (/^$/ || /^### /) { exit } on { print }' <<<"$out"
}
body() {  # the rest of a complete brief (CORE-RULES labels in full)
  printf '%s\n' '**Why it matters now:** synthetic.' '**Context:** synthetic.' '**Options:**' \
    '  A. One, small.' '  B. Two, large.' \
    "**Recommendation:** A because it's smaller. Confidence: high." \
    '  What would change it: nothing. If it turns out wrong: an hour.' '**Timeline impact:** none.'
}
entry() {  # entry <n> <question> <blocks>: one open entry
  printf '\n### D-%s: %s   [blocks: %s]  [reversible: yes]\n%s\n' "$1" "$2" "$3" '**Status:** open · **Raised:** 2026-12-01 by lead'
  body
}
spec_files() {  # spec_files <specs dir>
  local d="$1/$SLUG" c="$1/$CLEAN"
  mkdir -p "$d" "$c"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$d/requirements.md"
  printf '%s\n' '# Plan' '' '## Tasks' \
    '### T1' '- goal: the first part' '- verify: `true`' \
    '### T2' '- goal: the second part' '- verify: `true`' \
    '### T3' '- goal: the third part' '- verify: `true`' \
    '### T4' '- goal: the fourth part, with no verify command' \
    '### T5' '- goal: the fifth part, done already' \
    '### T6' '- goal: the sixth part' '- verify: `true`' \
    '### T7' '- goal: the seventh part' '- verify: `true`' \
    '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | the first part |' '| T2 | S | - | - | the second part |' '| T3 | S | - | - | the third part |' \
    '| T4 | S | - | - | the fourth part, with no verify command |' '| T5 | S | - | - | the fifth part, done already |' \
    '| T6 | S | - | - | the sixth part |' '| T7 | S | - | - | the seventh part |' > "$d/plan.md"
  { printf '# Decisions - %s\n\nSynthetic.\n' "$SLUG"
    entry 1 'Which synthetic colour should T3 use?' T3
    entry 2 'Which synthetic font should T7 use?' T7; } > "$d/decisions.md"
  printf '# %s\n\nSomething small.\n' "$CLEAN" > "$c/requirements.md"
  printf '%s\n' '# Plan' '' '## Tasks' '### T1' '- goal: the only part' '- verify: `true`' '' \
    '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' '| T1 | S | - | - | the only part |' > "$c/plan.md"
}
statuses() {
  local s
  for s in "$SLUG" "$CLEAN"; do ks init "$s"; ks sync "$s"; ks set "$s" phase approved; done
  block "$SLUG" T2 "$R2"
  ks set "$SLUG" task T5 start; ks set "$SLUG" task T5 "done"
  ks set "$SLUG" task T6 start; block "$SLUG" T6 "$R6"
  block "$SLUG" T7 "$R7"
  local j; j=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$SLUG" --json 2>/dev/null) || bail "kit-status $SLUG --json ($M)"
  [[ "$(jq -r '[.tasks[] | "\(.id)=\(.eff)"] | join(" ")' <<<"$j")" == "T1=pending T2=blocked T3=blocked T4=pending T5=done T6=blocked T7=blocked" ]] \
    || bail "the fixture's tasks aren't as planned ($M): $(jq -c '[.tasks[] | [.id, .status, .eff, .waiting]]' <<<"$j")"
}

setup() {  # setup <mock>: sets M, P, A; the specs approved, the tasks as above, preflight passed
  M=$1
  if [[ "$M" == web ]]; then
    P="$WORK/web" A="$CORE/tests/mocks/web/kit/adapter.conf"
    new_git "$P"; mkdir -p "$P/.kit"
    printf 'BASE_BRANCH=main\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    spec_files "$P/docs/specs"
    g "$P" add .kit docs; g "$P" commit -q -m "kit and specs"
  else
    P="$WORK/ws" A="$CORE/tests/mocks/workspace/kit/adapter.conf"
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=main\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r"; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
    spec_files "$P/specs"
  fi
  statuses
  hw preflight "$SLUG"; [[ "$rc" == 0 ]] || bail "preflight fails on the fixture ($M): $out"
}
runj() { jq -c "$@" "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json" 2>&1; }
park() { runj --arg i "$1" '.tasks[] | select(.id == $i) | {status, parked} | .parked |= (if . then to_entries | sort_by(.key) | from_entries else . end)'; }
hand() {  # the park design §4 gives a hand-blocked task
  jq -cn --arg w "You: $1; then kit-status set $SLUG task $2 unblock" \
    '{status: "parked", parked: ({kind: "hand", d: null, waiting: $w, command: null, log: null} | to_entries | sort_by(.key) | from_entries)}'
}

for m in web workspace; do
  setup "$m"

  # ---- 1: init (R10) ------------------------------------------------------------------------------------------------
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "$M: init exits 0" 0
  eq "$M: R10: T2, blocked by hand, is parked with kind hand and its reason" "$(park T2)" "$(hand "$R2" T2)"
  eq "$M: R10: T6, started and then blocked by hand, is parked with kind hand" "$(park T6)" "$(hand "$R6" T6)"
  eq "$M: unchanged: T3, waiting on D-1, is parked on the decision" "$(runj '.tasks[] | select(.id == "T3") | [.status, .parked.kind, .parked.d]')" '["parked","decision","D-1"]'
  eq "$M: unchanged: T7, blocked and waiting on D-2, is parked on the decision" "$(runj '.tasks[] | select(.id == "T7") | [.status, .parked.kind, .parked.d]')" '["parked","decision","D-2"]'
  eq "$M: unchanged: T1 and T4 are pending, not parked" "$(runj '[.tasks[] | select(.id == "T1" or .id == "T4") | [.id, .status, .parked]]')" '[["T1","pending",null],["T4","pending",null]]'
  eq "$M: unchanged: T5 (done) isn't in the run" "$(runj '[.tasks[].id]')" '["T1","T2","T3","T4","T6","T7"]'

  # ---- 2: the morning report (R10) ----------------------------------------------------------------------------------
  hw report
  code "$M: the report is written" 0
  hasX "$M: R10: T2 is under Needs you" "### $SLUG T2: the second part"
  hasX "$M: R10: the report gives T2's reason" "- **Parked because:** it was blocked before the run: $R2"
  hasX "$M: R10: and T6's" "- **Parked because:** it was blocked before the run: $R6"
  hasX "$M: unchanged: T3's park is a decision" "- **Parked because:** it needs a decision outside the rules"

  # ---- 3: questions (R11) -------------------------------------------------------------------------------------------
  hw questions "$SLUG" "$CLEAN" no-such-spec
  code "$M: questions exits 0" 0
  all=$out
  hasX "$M: R11: a section for tasks with no verify command" "### $SLUG: tasks with no verify command in plan.md"
  out=$(section "$SLUG: tasks with no verify command in plan.md")
  if grep -qE '(^|[^A-Za-z0-9])T4([^0-9]|$)' <<<"$out"; then ok; else bad "$M: R11: T4 is listed as having no verify command"; fi
  if grep -qE '(^|[^A-Za-z0-9])T[123567]([^0-9]|$)' <<<"$out"; then bad "$M: R11: only T4 is listed (T5 is done; the rest have one)"; else ok; fi
  out=$all
  hasX "$M: R11: a section for tasks already blocked" "### $SLUG: tasks already blocked"
  out=$(section "$SLUG: tasks already blocked")
  hasF "$M: R11: T2 with its reason" "T2 — $R2"
  hasF "$M: R11: T6 with its reason" "T6 — $R6"
  hasF "$M: R11: T3 waiting on D-1" "T3 — waiting on D-1"
  hasF "$M: R11: T7 is listed" "T7 — "
  if grep -qE '(^|[^A-Za-z0-9])T[145] —' <<<"$out"; then bad "$M: R11: T1, T4 and T5 aren't blocked"; else ok; fi
  out=$all
  hasntX "$M: unchanged: a spec with every verify command gets no such section" "### $CLEAN: tasks with no verify command in plan.md"
  hasntX "$M: unchanged: nor a blocked section with nothing blocked" "### $CLEAN: tasks already blocked"
  if grep -qF 'no-such-spec:' <<<"$out"; then bad "$M: unchanged: a slug with no status file adds nothing"; else ok; fi
done

finish
