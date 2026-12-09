#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and markdown
# core-0-7-0-backlog T6 (tasks.md T5: R23; design §6 "Moab check-in"). The check-in lists what the last stage's night
# filed in the backlog. On scratch copies of both mocks (mocks/web, one repo with docs/specs; mocks/workspace, specs at
# the workspace root), under tests/lib.sh's HOME and a fake clock (MOAB_NOW), the core by path.
# The campaign is set up by hand, not by a real Moab night (tests/test-moab.sh is slow): campaign.md, `moab init`, then
# stage S1 marked finished with a run id through jq on its campaign.json, and that run's JSON written by hand, its
# backlog_at_start varied as R21 records it. For each variant `moab checkin` exits 0, prints no `jq: error`, and:
#   - `## Filed for later: S1's night` comes once, the next `## ` heading after the "Still open" section, and
#     `## Exit criteria` is the next after it;
#   - each entry above the mark is a line `- B-<n> (<kind>): <title>`, oldest first, and nothing at or under the mark
#     (marks 1 and 0, with B-1 to B-3 in the backlog);
#   - "Nothing was filed for later." with no backlog file and a mark of 0, and with the highest id as the mark;
#   - "Not recorded for this run." with no backlog_at_start in the run file, or null, a string or 1.5, and no entry
#     lines then.
# Fails until T6 lands: the check-in has no such section. Synthetic data only; no git history needed.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z MOAB_NOW=1796806800  # 2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX REPO_DECISIONS_FILE IDENTIFIER_PATTERNS USER_LABEL CHECK_WORKSPACE_REPOS
MB="$CORE/bin/moab" KS="$CORE/bin/kit-status"
SLUG=later-demo C=demo
RUN_ID="20261209T010000Z"
HEAD="## Filed for later: S1's night"
NOTHING='Nothing was filed for later.'
NOTREC='Not recorded for this run.'
T1='Synthetic widget cache needs a limit'
T2='Synthetic "quoted" idea with `ticks` in it'
T3='Synthetic guard misreads a flag'
bail() { echo "Bail out! $*"; exit 2; }
mkdir -p "$HOME/.claude"
printf 'Synthetic text for a synthetic backlog entry.\n' > "$WORK/text.md"

hasX() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi; }
ks() {  # ks <args...>: kit-status in $P with $A; bails on failure
  local o; o=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1) || bail "kit-status $* in $P: $o"
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\n' "$*" "$P" "$o"; fi
  return 0
}
mb() {  # mb <args...>: moab in $P with $A; output in $out, exit in $rc
  out=$(cd "$P" && KIT_ADAPTER="$A" "$MB" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ moab %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
add_entry() { ks backlog add --kind "$1" --size S --title "$2" --text-file "$WORK/text.md" --by test; }
nums() { (cd "$P" && KIT_ADAPTER="$A" "$KS" backlog list --status all --json 2>/dev/null) | jq -c '[.[].num]' 2>&1; }

campaign_md() {  # campaign_md <file>: a one-stage campaign as /moab plan would leave it
  cat > "$1" <<EOF
# Campaign: Later demo

## Goal
The later demo is done, in one night.

## Definition of done
- mock-verify fast passes on the base with $SLUG merged.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 3
- Hours a night: 2
- USD a night: 3
- USD total: 10

## Stages

### S1: Groundwork
- Covers: $SLUG
- Depends on: none
- Exit criteria:
  - $SLUG's tasks are done and verify passes

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the review.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
}
setup() {  # setup <mock>: M, P, A; a campaign whose S1 finished with run $RUN_ID (that run file still to write)
  local sd st="" tmp
  M=$1 P="$WORK/$1" A="$CORE/tests/mocks/$1/kit/adapter.conf"
  if [[ "$M" == web ]]; then
    new_git "$P"; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=main\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"; sd="$P/docs/specs"
  else
    mkdir -p "$P/.wskit" "$P/src"; printf 'BASE_BRANCH=main\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r"; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
    sd="$P/specs"
  fi
  mkdir -p "$sd/$SLUG" "$sd/$C"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$sd/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n' > "$sd/$SLUG/plan.md"
  ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  campaign_md "$sd/$C/campaign.md"
  if [[ "$M" == web ]]; then
    git -C "$P" add .kit docs >/dev/null 2>&1 || bail "git add in $P"
    git -C "$P" commit -q -m "kit, spec and campaign" || bail "git commit in $P"
  fi
  mb init "$C"; [[ "$rc" == 0 ]] || bail "moab init ($M): $out"
  st="$P/.agent/moab/$C/campaign.json"; [[ -f "$st" ]] || bail "no campaign.json ($M)"
  tmp="$st.tmp"
  if ! jq --arg r "$RUN_ID" --argjson s $((MOAB_NOW - 8 * 3600)) --argjson f $((MOAB_NOW - 3600)) '
    .stages[0] |= (.status = "finished" | .run = $r | .prepped_at = ($s - 3600) | .started_at = $s | .finished_at = $f
      | .outcome = {stop_reason: "all-done", total: 1, done: 1, parked: 0, decisions: [], spent_usd: 0.5, used_seconds: 1800,
                    report: ".agent/hawthorne/report-\($r).md"}
      | .exit[0].result = "pass")' "$st" > "$tmp"; then bail "can't mark S1 finished ($M)"; fi
  mv "$tmp" "$st" || bail "can't mark S1 finished ($M)"
  mkdir -p "$P/.agent/hawthorne"
  printf '# Hawthorne report %s\n\n## Morning actions\n\nNothing to do: a synthetic report.\n\n## Evidence\n\nNone.\n' "$RUN_ID" > "$P/.agent/hawthorne/report-$RUN_ID.md"
  jq -n --arg id "$RUN_ID" --arg s "$SLUG" '
    {schema: 1, id: $id, created: "2026-12-09T01:00:00Z", base: "main", base_sha: null, refs_sha: null, approved: null,
     campaign: {name: "demo", stage: "S1"}, budget_seconds: 7200, used_seconds: 1800, retries: 3, max_usd: null, spent_usd: 0.5,
     heartbeat_seconds: 7200, delegation: "## May decide\nnaming\n## Must park\nschema\n",
     specs: [{slug: $s, title: "Later demo", ship: "ship/demo-s1-later-demo", from: null, scoped: false, finished: true,
              verify_line: "VERIFY full: PASS (1 steps)", evidence: null, level: "LOW", change_report: null, partial: false}],
     tasks: [{slug: $s, id: "T1", goal: "the first part", size: "S", deps: [], verify: "true", status: "done", attempts: 1,
              failures: [], parked: null, branch: "task/T1", verify_line: "VERIFY fast: PASS (1 steps)",
              started: "2026-12-09T01:05:00Z", finished: "2026-12-09T01:10:00Z"}],
     decisions: [], stop_reason: "all-done", stop_detail: null, finished_at: "2026-12-09T08:00:00Z",
     segment_started: null, session: null, restarts: 0, safety: null, log: [{at: "2026-12-09T01:00:00Z", text: "run created"}]}' \
    > "$WORK/run-base-$M.json" || bail "can't write the base run file ($M)"
}
checkin() {  # checkin <label> <jq filter> [jq args...]: the base run file through the filter, as S1's run; moab checkin
  local L=$1 f=$2; shift 2
  jq "$@" "$f" "$WORK/run-base-$M.json" > "$P/.agent/hawthorne/run-$RUN_ID.json" || bail "can't write the run file ($L)"
  mb checkin "$C"
  CI=$out
  code "R23 ($L): moab checkin exits 0" 0
  hasntF "R23 ($L): no jq error" 'jq: error'
  out=$CI; hasX "fixture ($L): the check-in is about S1" "## Last night: S1, Groundwork"
}
later() { awk -v h="$HEAD" '$0 == h {on = 1; next} on && /^## / {exit} on' <<<"$CI"; }  # the section, heading excluded
entries() { grep -E '^- ' <<<"$1" || true; }
placed() {  # placed <label>: the heading once, right after the Still open section and right before Exit criteria
  local L=$1 n hs
  n=$(grep -cxF -- "$HEAD" <<<"$CI")
  out=$CI; eq "R23 ($L): one '$HEAD' heading" "$n" 1
  hs=$(grep -E '^## ' <<<"$CI" | grep -A2 -E '^## Still open' | sed -E 's/^(## Still open).*/\1/' | paste -sd'|' -)
  eq "R23 ($L): the section is after the Still open section and before ## Exit criteria" "$hs" "## Still open|$HEAD|## Exit criteria"
}
empty_case() {  # empty_case <label> <wording>
  local L=$1 w=$2 s; s=$(later)
  placed "$L"
  out=$s; hasX "R23 ($L): the section says '$w'" "$w"
  eq "R23 ($L): no entry is listed" "$(entries "$s")" ""
}

for m in web workspace; do
  setup "$m"

  checkin "$m, no backlog file, mark 0" '.backlog_at_start = 0'
  empty_case "$m, no backlog file, mark 0" "$NOTHING"

  add_entry follow-up "$T1"; add_entry idea "$T2"; add_entry kit-issue "$T3"
  [[ "$(nums)" == '[1,2,3]' ]] || bail "the fixture's backlog ($m) isn't B-1 to B-3: $(nums)"

  checkin "$m, mark 1" '.backlog_at_start = 1'
  placed "$m, mark 1"
  s=$(later)
  eq "R23 ($m, mark 1): the entries above the mark, as - B-<n> (<kind>): <title>, oldest first" "$(entries "$s")" \
    "$(printf '%s\n' "- B-2 (idea): $T2" "- B-3 (kit-issue): $T3")"
  out=$s; hasntF "R23 ($m, mark 1): nothing at or under the mark" 'B-1'

  checkin "$m, mark 0" '.backlog_at_start = 0'
  placed "$m, mark 0"
  eq "R23 ($m, mark 0): every entry is above a mark of 0" "$(entries "$(later)")" \
    "$(printf '%s\n' "- B-1 (follow-up): $T1" "- B-2 (idea): $T2" "- B-3 (kit-issue): $T3")"

  checkin "$m, mark 3" '.backlog_at_start = 3'
  empty_case "$m, mark 3" "$NOTHING"

  checkin "$m, no field" 'del(.backlog_at_start)'
  empty_case "$m, no field" "$NOTREC"
  checkin "$m, null" '.backlog_at_start = null'
  empty_case "$m, null" "$NOTREC"
  checkin "$m, a string" '.backlog_at_start = "three"'
  empty_case "$m, a string" "$NOTREC"
  checkin "$m, 1.5" '.backlog_at_start = 1.5'
  empty_case "$m, 1.5" "$NOTREC"
done

finish
