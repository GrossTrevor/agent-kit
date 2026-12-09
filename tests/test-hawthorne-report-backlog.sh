#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, markdown and the backticks of the report's line
# core-0-7-0-backlog T6 (tasks.md T5: R21, R22; design §6 "Hawthorne start" and "Morning report"). On scratch copies
# of both mocks (mocks/web, one repo with docs/specs; mocks/workspace, specs at the workspace root), under
# tests/lib.sh's HOME, the core by path.
# 1. R21: a real `hawthorne start` (HAWTHORNE_BACKEND=nohup, tests/stub-claude.sh as the lead) records the backlog's
#    highest id in the run file as `backlog_at_start`, a JSON number:
#    - 0 with no backlog file;
#    - 5 with two entries, B-1 and B-5 (B-2's heading renumbered by hand, so the highest isn't the count), B-5
#      dropped (the highest id over every status, not only the open ones).
#    run-<id>.md doesn't show the field (plan.md T6).
# 2. R22, from a run file written by hand and `hawthorne report` (as tests/test-hawthorne-fold-report.sh does):
#    - `## Filed for later` comes once, the next `## ` heading after `## Decided for you`, and `## Morning actions` is
#      the next after it;
#    - each entry above the mark is a line `- B-<n> (<kind>): <title>`, oldest first, and nothing at or under the mark;
#      then the line "Look at them with `kit-status backlog list`.";
#    - "Nothing was filed for later." when nothing is above the mark (no backlog file and a mark of 0; the highest id
#      as the mark);
#    - "Not recorded for this run." when the run file has no backlog_at_start, or null, a string or 1.5, and no entry
#      lines then even though the backlog has entries;
#    - `## Morning actions` is byte for byte the same in every variant, with and without a backlog;
#    - the report exits 0 and prints no `jq: error`.
# Fails until T6 lands: no backlog_at_start, no Filed for later section. Synthetic data only; no git history needed.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
cleanup() { local f; for f in "$WORK"/r21/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export TZ=UTC LC_ALL=C HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 KIT_STATUS_NOW=2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX REPO_DECISIONS_FILE IDENTIFIER_PATTERNS HANDOFF_TEMPLATE
unset MORNING_ACTIONS_TEMPLATE REVIEW_UNIT USER_LABEL CHECK_WORKSPACE_REPOS RUN_FOLD_FIXUPS
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=later-demo
LOOK='Look at them with `kit-status backlog list`.'
NOTHING='Nothing was filed for later.'
NOTREC='Not recorded for this run.'
bail() { echo "Bail out! $*"; exit 2; }

# ---- The stub lead and the kits' verify commands ---------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude" || bail "no tests/stub-claude.sh"
printf '%s\n' '#!/usr/bin/env bash' \
  'if [[ "${1:-}" == diff ]]; then mkdir -p .agent; printf "# Change report: LOW\n" > .agent/change-report.md; echo "VERIFY diff: report written"; exit 0; fi' \
  'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n## Stop conditions\nThe usual.\n' > "$WORK/deleg.md"
printf 'Synthetic text for a synthetic backlog entry.\n' > "$WORK/text.md"

hasX() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi; }
ks() {  # ks <args...>: kit-status in $P with $A; bails on failure
  local o; o=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1) || bail "kit-status $* in $P: $o"
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\n' "$*" "$P" "$o"; fi
  return 0
}
hw() {  # hw <args...>: hawthorne in $P with $A; output in $out, exit in $rc
  out=$(cd "$P" && KIT_ADAPTER="$A" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
kit_of() { echo "$CORE/tests/mocks/$1/kit/adapter.conf"; }
specs_of() { if [[ "$1" == web ]]; then echo docs/specs; else echo specs; fi; }
scratch() {  # scratch <mock> <dir>: a kit-enabled repo (web) or workspace with two repos (workspace) at <dir>, base main
  local m=$1 d=$2 r
  if [[ "$m" == web ]]; then
    new_git "$d"; mkdir -p "$d/.kit"; printf 'BASE_BRANCH=main\n' > "$d/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$d/.git/info/exclude"
  else
    mkdir -p "$d/.wskit" "$d/src"; printf 'BASE_BRANCH=main\n' > "$d/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$d/src/$r"; printf '.claude/worktrees/\n' > "$d/src/$r/.git/info/exclude"; done
    if git -C "$d" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$d is inside a git repo on this machine"; fi
  fi
  mkdir -p "$d/$(specs_of "$m")"
}
add_entry() {  # add_entry <kind> <title>: one backlog entry, through kit-status, in $P
  ks backlog add --kind "$1" --size S --title "$2" --text-file "$WORK/text.md" --by test
}
nums() {  # the backlog's ids as numbers, every status, oldest first
  (cd "$P" && KIT_ADAPTER="$A" "$KS" backlog list --status all --json 2>/dev/null) | jq -c '[.[].num]' 2>&1
}

# ======================================================================================================================
# 1. R21: hawthorne start records backlog_at_start
# ======================================================================================================================
spec_files() {  # spec_files <specs dir> <goal suffix>
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part%s\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part%s |\n' "$2" "$2" > "$1/$SLUG/plan.md"
}
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$P/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$P"/.agent/hawthorne/supervise-*.log "$STUB_LOG" 2>/dev/null); bad "the run in $P never finished"; return 1
}
started() {  # started <mock> <case>: P, A; the spec approved, the backlog as the case has it, the run started and finished
  local m=$1 c=$2 suf="" sd
  P="$WORK/r21/$m-$c" A=$(kit_of "$m")
  scratch "$m" "$P"
  sd="$P/$(specs_of "$m")"
  [[ "$m" == web ]] || suf=" in pkga"
  spec_files "$sd" "$suf"
  ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  if [[ "$c" == two ]]; then
    add_entry follow-up 'Synthetic first entry for the start'
    add_entry idea 'Synthetic second entry for the start'
    sed -i 's/^### B-2: /### B-5: /' "$sd/backlog.md" || bail "can't renumber B-2 by hand"
    ks backlog set B-5 dropped --reason 'synthetic: not needed'
    [[ "$(nums)" == '[1,5]' ]] || bail "the fixture's backlog ($m) isn't B-1 and B-5: $(nums)"
  fi
  if [[ "$m" == web ]]; then
    git -C "$P" add .kit docs >/dev/null 2>&1 || bail "git add in $P"
    git -C "$P" commit -q -m "kit, spec and backlog" || bail "git commit in $P"
  fi
  hw preflight "$SLUG"; [[ "$rc" == 0 ]] || bail "preflight ($m, $c): $out"
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; [[ "$rc" == 0 ]] || bail "init ($m, $c): $out"
  hw dry-run; [[ "$rc" == 0 ]] || bail "dry run ($m, $c): $out"
  hw overlay; [[ "$rc" == 0 ]] || bail "overlay ($m, $c): $out"
  hw approve; [[ "$rc" == 0 ]] || bail "approve ($m, $c): $out"
  hw start; code "R21 ($m, $c): hawthorne start exits 0" 0
  wait_finished
  J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"
  [[ -f "$J" ]] || bail "no run file in $P ($m, $c)"
}

for m in web workspace; do
  started "$m" none
  eq "R21 ($m): with no backlog file, backlog_at_start is 0, a number" "$(jq -c '.backlog_at_start' "$J" 2>&1)" 0
  out=$(cat "${J%.json}.md" 2>/dev/null); hasntF "R21 ($m): run-<id>.md doesn't show the field" backlog_at_start

  started "$m" two
  eq "R21 ($m): with B-1 and B-5 (dropped), backlog_at_start is the highest id, 5" "$(jq -c '.backlog_at_start' "$J" 2>&1)" 5
  out=$(cat "${J%.json}.md" 2>/dev/null); hasntF "R21 ($m): run-<id>.md doesn't show the field, with a backlog" backlog_at_start
done

# ======================================================================================================================
# 2. R22: the morning report's Filed for later, from a run file written by hand
# ======================================================================================================================
RUN_ID="20261209T010000Z"
T1='Synthetic widget cache needs a limit'
T2='Synthetic "quoted" idea with `ticks` in it'
T3='Synthetic guard misreads a flag'

run_base() {  # run_base <file> <ship>: the run file every variant starts from, with no backlog_at_start
  jq -n --arg id "$RUN_ID" --arg s "$SLUG" --arg b "$2" '
    {schema: 1, id: $id, created: "2026-12-09T01:00:00Z", base: "main", base_sha: null, refs_sha: null,
     approved: null, campaign: null, budget_seconds: 3600, used_seconds: 1800, retries: 3, max_usd: null, spent_usd: 0,
     heartbeat_seconds: 7200, delegation: "## May decide\nnaming\n## Must park\nschema\n",
     specs: [{slug: $s, title: "Later demo", ship: $b, from: null, scoped: false, finished: true,
              verify_line: "VERIFY full: PASS (1 steps)", evidence: null, level: "LOW", change_report: null, partial: false}],
     tasks: [{slug: $s, id: "T1", goal: "synthetic goal", size: "S", deps: [], verify: null, status: "done", attempts: 1,
              failures: [], parked: null, branch: "task/T1", verify_line: "VERIFY fast: PASS (1 steps)",
              started: "2026-12-09T01:05:00Z", finished: "2026-12-09T01:10:00Z"}],
     decisions: [], stop_reason: "everything in scope finished", stop_detail: null, finished_at: "2026-12-09T01:30:00Z",
     segment_started: null, session: null, restarts: 0, safety: null, log: [{at: "2026-12-09T01:00:00Z", text: "run created"}]}' \
    > "$1" || bail "can't write the base run file"
}
report() {  # report <label> <jq filter> [jq args...]: the base run file through the filter, as the run's; hawthorne report
  local L=$1 f=$2; shift 2
  jq "$@" "$f" "$BASE" > "$P/.agent/hawthorne/run-$RUN_ID.json" || bail "can't write the run file ($L)"
  printf '%s\n' "$RUN_ID" > "$P/.agent/hawthorne/current"
  hw report
  REP=$out
  code "R22 ($L): hawthorne report exits 0" 0
  hasntF "R22 ($L): no jq error" 'jq: error'
}
later() { awk '$0 == "## Filed for later" {on = 1; next} on && /^## / {exit} on' <<<"$REP"; }  # the section, heading excluded
msec() { awk '$0 == "## Morning actions" {on = 1; print; next} on && /^## / {exit} on' <<<"$REP"; }
placed() {  # placed <label>: the heading once, between Decided for you and Morning actions, nothing in between
  local L=$1 hs n
  n=$(grep -cxF '## Filed for later' <<<"$REP")
  out=$REP; eq "R22 ($L): one ## Filed for later heading" "$n" 1
  hs=$(grep -E '^## ' <<<"$REP" | grep -A2 -xF '## Decided for you' | paste -sd'|' -)
  eq "R22 ($L): the section is after ## Decided for you and before ## Morning actions" "$hs" '## Decided for you|## Filed for later|## Morning actions'
}
entries() { grep -E '^- ' <<<"$1" || true; }  # entries <section>: its bullet lines
same_actions() {  # same_actions <label>: Morning actions byte for byte the first variant's
  if [[ "$(msec)" == "$MA0" ]]; then ok; else out=$(diff <(printf '%s\n' "$MA0") <(msec)); bad "R22 ($1): ## Morning actions is the same as with no backlog"; fi
}
empty_case() {  # empty_case <label> <wording>: the section holds the wording and no entry lines
  local L=$1 w=$2 s; s=$(later)
  placed "$L"
  out=$s; hasX "R22 ($L): the section says '$w'" "$w"
  eq "R22 ($L): no entry is listed" "$(entries "$s")" ""
  same_actions "$L"
}

for m in web workspace; do
  P="$WORK/r22/$m" A=$(kit_of "$m"); BASE="$WORK/r22-base-$m.json"
  scratch "$m" "$P"
  if [[ "$m" == web ]]; then ship=ship/$SLUG; R=$P; else ship=feature/$SLUG; R=$P/src/pkga; fi
  git -C "$R" switch -q -c "$ship" main || bail "git switch in $R"
  printf 'synthetic work\n' > "$R/work.txt"; git -C "$R" add work.txt; git -C "$R" commit -qm "synthetic work" || bail "git commit in $R"
  git -C "$R" switch -q main || bail "git switch main in $R"
  mkdir -p "$P/.agent/hawthorne"
  run_base "$BASE" "$ship"

  # No backlog file, a mark of 0: nothing filed.
  report "$m, no backlog file, mark 0" '.backlog_at_start = 0'
  MA0=$(msec)
  out=$MA0; if [[ -n "$MA0" ]]; then ok; else bad "fixture ($m): the report has a ## Morning actions section"; fi
  empty_case "$m, no backlog file, mark 0" "$NOTHING"

  add_entry follow-up "$T1"; add_entry idea "$T2"; add_entry kit-issue "$T3"
  [[ "$(nums)" == '[1,2,3]' ]] || bail "the fixture's backlog ($m) isn't B-1 to B-3: $(nums)"

  # Mark 1: B-2 and B-3 were filed during the night.
  report "$m, mark 1" '.backlog_at_start = 1'
  placed "$m, mark 1"
  s=$(later)
  eq "R22 ($m, mark 1): the entries above the mark, as - B-<n> (<kind>): <title>, oldest first" "$(entries "$s")" \
    "$(printf '%s\n' "- B-2 (idea): $T2" "- B-3 (kit-issue): $T3")"
  out=$s; hasntF "R22 ($m, mark 1): nothing at or under the mark" 'B-1'
  hasX "R22 ($m, mark 1): then the kit-status backlog list line" "$LOOK"
  last=$(grep -nE '^- B-' <<<"$s" | tail -n1 | cut -d: -f1); look=$(grep -nxF -- "$LOOK" <<<"$s" | head -n1 | cut -d: -f1)
  if [[ -n "$last" && -n "$look" ]] && (( look > last )); then ok; else bad "R22 ($m, mark 1): the kit-status backlog list line comes after the entries"; fi
  same_actions "$m, mark 1"

  # Mark 0 with a backlog: every entry.
  report "$m, mark 0" '.backlog_at_start = 0'
  placed "$m, mark 0"
  eq "R22 ($m, mark 0): every entry is above a mark of 0" "$(entries "$(later)")" \
    "$(printf '%s\n' "- B-1 (follow-up): $T1" "- B-2 (idea): $T2" "- B-3 (kit-issue): $T3")"
  same_actions "$m, mark 0"

  # The highest id as the mark: nothing filed.
  report "$m, mark 3" '.backlog_at_start = 3'
  empty_case "$m, mark 3" "$NOTHING"

  # A run file without the field, or with a value that isn't a whole number: not recorded.
  report "$m, no field" 'del(.backlog_at_start)'
  empty_case "$m, no field" "$NOTREC"
  report "$m, null" '.backlog_at_start = null'
  empty_case "$m, null" "$NOTREC"
  report "$m, a string" '.backlog_at_start = "three"'
  empty_case "$m, a string" "$NOTREC"
  report "$m, 1.5" '.backlog_at_start = 1.5'
  empty_case "$m, 1.5" "$NOTREC"
done

finish
