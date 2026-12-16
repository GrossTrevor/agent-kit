#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and awk
# core-0-8-2 T1 (K-18, B-132; R1, R2, R3). `moab status` says "merge <stage>'s review before <stages> can start from
# the base" only for dependents that still need that merge: not finished, and not stacked on that stage.
# On scratch copies of both mocks (mocks/web, one repo; mocks/workspace, specs at the workspace root), under
# tests/lib.sh's HOME and a fake clock (MOAB_NOW), the core by path. The campaign comes from `moab init`; its stages are
# then written into campaign.json by this test, so no stage runs (tests/test-moab.sh is slow).
#   - R1, R2: S3 is finished and unmerged. The exact waiting lines are read from `moab status`, `moab status --json`
#     and `kit-status campaign`, and the check-in's "Reviews to merge" lists S3 in every case until it's merged:
#     S4 stacked on S3 (prepped, running, stopped): no line; S5 not stacked beside it: S5 alone; a finished dependent
#     isn't named, stacked or not; S4 stacked on another unmerged stage: named for S3 only; S4 prepared afresh, or not
#     prepared: named.
#   - [PROPERTY] R3: for generated campaigns where no stage records a `.from`, the three outputs are byte-identical to
#     those of a core copy holding 0.8.1's entry ($OLD_ENTRY below, patched in). One state is left out, as plan.md
#     settles: a finished dependent of a finished, unmerged stage, which `moab prep` only makes by stacking.
#     Replay a failure with SEED=<the printed seed>; N=<n> sets the campaigns per mock.
# The stacked and finished-dependent cases fail until T1 lands. The others, and R3, pass before and after.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z MOAB_NOW=1796806800  # 2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX REPO_DECISIONS_FILE IDENTIFIER_PATTERNS USER_LABEL CHECK_WORKSPACE_REPOS
C=demo RUN_ID=20261209T010000Z
OLD="$WORK/core-0.8.1"
bail() { echo "Bail out! $*"; exit 2; }
mkdir -p "$HOME/.claude"

# ---- a core copy with 0.8.1's waiting entry
# 0.8.1's lib/moab/view.jq, lines 56-58, verbatim.
OLD_ENTRY=$(cat <<'EOF'
        (.stages[] | select(.status == "finished" and (.merged_at | not)) | . as $s
          | select(any($c.stages[]; (.deps | index($s.id)) and .status != "finished"))
          | "merge \($s.id)'s review before \([$c.stages[] | select(.deps | index($s.id)) | .id] | join(", ")) can start from the base"),
EOF
)
# The entry ends at the one line holding its message, and starts at the nearest line above that opens an entry (eight
# spaces and a parenthesis). So the patch applies to 0.8.1's entry and to the fix's; anything else stops the test.
old_core() {
  local v=lib/moab/view.jq end start last got
  mkdir -p "$OLD"; cp -R "$CORE/bin" "$CORE/lib" "$CORE/VERSION" "$OLD/" || bail "can't copy the core"
  end=$(grep -nF 'can start from the base"' "$CORE/$v" | cut -d: -f1)
  [[ "$end" =~ ^[0-9]+$ ]] || bail "$v: wanted one line holding the waiting message, got lines '${end//$'\n'/ }'"
  last=$(sed -n "${end}p" "$CORE/$v")
  [[ "$last" == *'),' ]] || bail "$v:$end: the waiting entry doesn't end on its message's line"
  start=$(awk -v e="$end" 'NR <= e && /^        \(/ {s = NR} END {print s + 0}' "$CORE/$v")
  (( start > 0 && end - start < 12 )) || bail "$v: can't find where the waiting entry starts (line $start to $end)"
  { head -n "$((start - 1))" "$CORE/$v"; printf '%s\n' "$OLD_ENTRY"; tail -n "+$((end + 1))" "$CORE/$v"; } > "$OLD/$v" \
    || bail "can't write the patched $v"
  got=$(sed -n "${start},$((start + 2))p" "$OLD/$v")
  [[ "$got" == "$OLD_ENTRY" ]] || bail "0.8.1's entry isn't in the patched $v"
  jq -n -L "$OLD/lib/moab" 'include "view"; 1' >/dev/null || bail "the patched $v doesn't compile"
}

# The copy shares the rest of view.jq with the core under test, so a change outside the entry (a new --json field) would
# show on both sides. While the core is 0.8.1 or 0.8.2, the patched file must be 0.8.1's, comment lines aside.
OLD_SUM=17fc8e9f5d7d39cf0a6ce32bbcc566c1f1b485a3e95bb254455ee6631e09ef10
only_the_entry() {
  local ver; ver=$(<"$CORE/VERSION")
  case "$ver" in
    0.8.1|0.8.2) eq "R3: view.jq differs from 0.8.1's only in the waiting entry" \
      "$(grep -v '^ *#' "$OLD/lib/moab/view.jq" | sha256sum | cut -d' ' -f1)" "$OLD_SUM" ;;
    *) echo "# SKIP R3: the rest of view.jq against 0.8.1's (this core is $ver)" ;;
  esac
}

# ---- the campaign
campaign_md() {  # campaign_md <file>
  cat > "$1" <<'EOF'
# Campaign: Stacked demo

## Goal
The stacked demo is done.

## Definition of done
- mock-verify fast passes on the base.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 9
- Hours a night: 2
- USD a night: 3
- USD total: 40

## Stages

### S1: Groundwork
- Covers: stacked-demo
- Depends on: none
- Exit criteria:
  - the tasks are done and verify passes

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
cli() {  # cli <core> <command> <args...>: a core's command in $P with $A; output in $out, exit in $rc
  local c=$1 x=$2; shift 2
  out=$(cd "$P" && KIT_ADAPTER="$A" "$c/bin/$x" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s %s  (in %s)\n%s\nexit %s\n' "$x" "$*" "$P" "$out" "$rc"; fi
  return 0
}
setup() {  # setup <mock>: M, P, A, ST, SHA and the base state $BASE, with no stages in it yet
  local sd r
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
  mkdir -p "$sd/$C"; campaign_md "$sd/$C/campaign.md"
  if [[ "$M" == web ]]; then
    git -C "$P" add .kit docs >/dev/null 2>&1 || bail "git add in $P"
    git -C "$P" commit -q -m "kit and campaign" || bail "git commit in $P"
  fi
  cli "$CORE" moab init "$C"; [[ "$rc" == 0 ]] || bail "moab init ($M): $out"
  ST="$P/.agent/moab/$C/campaign.json" BASE="$WORK/base-$M.json"
  SHA=$(sha256sum "$sd/$C/campaign.md" | cut -d' ' -f1)
  # Approved, and checked in after the last finish, so only a stage can be waiting on the user.
  jq --arg sha "$SHA" --argjson now "$MOAB_NOW" '.status = "approved" | .approved = {sha: $sha, at: ($now - 400000)}
    | .started = ($now - 390000) | .checkins = [{at: ($now - 600), verdict: "on-track", why: "fine", merged: []}] | .stages = []' \
    "$ST" > "$BASE" || bail "can't write the base state ($M)"
  # The check-in reads the last finished stage's run file and report. A running stage names a run with no file here.
  mkdir -p "$P/.agent/hawthorne"
  printf '# Hawthorne report\n\n## Morning actions\n\nNothing to do: a synthetic report.\n' > "$P/.agent/hawthorne/report-$RUN_ID.md"
  jq -n --arg id "$RUN_ID" '{schema: 1, id: $id, specs: [], tasks: [], decisions: [], stop_reason: "all-done", approved: {at: 1}}' \
    > "$P/.agent/hawthorne/run-$RUN_ID.json" || bail "can't write the run file ($M)"
}
# jq: stage(<n>; <dep ids>; <status>; <from>; <merged>), as campaign.json keeps it
STAGE='def stage($n; $deps; $status; $from; $merged):
  ($now - 90000 + $n * 3600) as $t | ($status == "finished") as $fin | ($status == "pending") as $pend
  | {id: "S\($n)", title: "Part \($n)", covers: [{slug: "stacked-demo", tasks: null}], deps: $deps,
     exit: [{n: 1, text: "verify passes", result: (if $fin then "pass" else null end), note: null}],
     status: $status, run: (if $pend then null elif $status == "running" then "not-on-disk" else $run end), from: $from,
     branches: (if $pend then [] else [{slug: "stacked-demo", branch: "ship/demo-s\($n)", from: null}] end),
     prepped_at: (if $pend then null else $t - 1800 end),
     started_at: (if $pend or $status == "prepped" then null else $t - 1200 end),
     finished_at: (if $fin then $t else null end), merged_at: (if $merged then $t + 60 else null end),
     outcome: (if $fin then {stop_reason: "all-done", total: 1, done: 1, parked: 0, decisions: [], spent_usd: 0.5,
       used_seconds: 1800, report: ".agent/hawthorne/report-\($run).md"} else null end), parked_resolved: $fin};'
state() {  # state <stages>: campaign.json from the base state, with S1 merged and these stages after it
  jq --argjson now "$MOAB_NOW" --arg run "$RUN_ID" "$STAGE .stages = [stage(1; []; \"finished\"; null; true), $1]" "$BASE" > "$ST" \
    || bail "can't write the state: $1"
}

# ---- R1, R2
merge_lines() { grep -E "^(- )?merge .* can start from the base" <<<"$out" | sed 's/^- //'; }
# waits <label> <lines>: each screen prints exactly these "merge …" lines (none: "")
waits() {
  local L="$1 ($M)" want=$2
  cli "$CORE" moab status "$C"; code "$L: moab status exits 0" 0
  has "$L: moab status has its waiting section" '^## Waiting on you$'
  eq "$L: moab status" "$(merge_lines)" "$want"
  cli "$CORE" moab status "$C" --json; code "$L: moab status --json exits 0" 0
  out=$(jq -r '.waiting[]' <<<"$out" 2>&1); eq "$L: moab status --json" "$(merge_lines)" "$want"
  cli "$CORE" kit-status campaign "$C"; code "$L: kit-status campaign exits 0" 0
  has "$L: kit-status campaign has its waiting section" '^## Waiting on you$'
  eq "$L: kit-status campaign" "$(merge_lines)" "$want"
}
# reviews <label> <ids>: the stages the check-in's "Reviews to merge" lists
reviews() {
  cli "$CORE" moab checkin "$C"; code "$1 ($M): moab checkin exits 0" 0
  has "$1 ($M): the check-in has its reviews section" '^## Reviews to merge$'
  out=$(awk '/^## / {on = ($0 == "## Reviews to merge")} on' <<<"$out")
  eq "$1 ($M): the reviews to merge" "$(sed -nE 's/^- (S[0-9]+): .*/\1/p' <<<"$out" | paste -sd' ' -)" "$2"
}
S2='stage(2; ["S1"]; "finished"; null; true)'
S3='stage(3; ["S1"]; "finished"; null; false)'
M3="merge S3's review before"
examples() {
  local s
  for s in prepped running stopped; do
    state "$S2, $S3, stage(4; [\"S3\"]; \"$s\"; \"S3\"; false)"
    waits "R2: S4 $s, stacked on S3" ""
    reviews "R2: S4 $s, stacked on S3" "S3"
    state "$S2, $S3, stage(4; [\"S3\"]; \"$s\"; \"S3\"; false), stage(5; [\"S3\"]; \"pending\"; null; false)"
    waits "R1: S4 $s, stacked on S3, and S5 isn't" "$M3 S5 can start from the base"
  done
  # Nothing else waits on the user here, so the section says so.
  state "$S2, $S3, stage(4; [\"S3\"]; \"running\"; \"S3\"; false)"
  cli "$CORE" moab status "$C" --json
  eq "R2 ($M): nothing waits on the user while the stacked S4 runs" "$(jq -c .waiting <<<"$out" 2>&1)" "[]"

  state "$S2, $S3, stage(4; [\"S3\"]; \"finished\"; \"S3\"; false), stage(5; [\"S3\"]; \"pending\"; null; false)"
  waits "R1: S4 finished, stacked on S3, and S5 is pending" "$M3 S5 can start from the base"
  reviews "R1: S4 finished, stacked on S3, and S5 is pending" "S3 S4"
  state "$S2, $S3, stage(4; [\"S2\", \"S3\"]; \"finished\"; \"S2\"; false), stage(5; [\"S3\"]; \"pending\"; null; false)"
  waits "R1: S4 finished, not stacked on S3, and S5 is pending" "$M3 S5 can start from the base"
  state "$S2, $S3, stage(4; [\"S3\"]; \"finished\"; \"S3\"; false)"
  waits "R2: the only dependent finished" ""

  state "stage(2; [\"S1\"]; \"finished\"; null; false), $S3, stage(4; [\"S2\", \"S3\"]; \"prepped\"; \"S2\"; false)"
  waits "R1: S4 stacked on S2, and it needs S3 too" "$M3 S4 can start from the base"

  state "$S2, $S3, stage(4; [\"S3\"]; \"prepped\"; null; false)"
  waits "R1: S4 prepared afresh, not stacked" "$M3 S4 can start from the base"
  reviews "R1: S4 prepared afresh, not stacked" "S3"
  state "$S2, $S3, stage(4; [\"S3\"]; \"pending\"; null; false), stage(5; [\"S1\", \"S3\"]; \"pending\"; null; false)"
  waits "R1: two dependents, neither prepared" "$M3 S4, S5 can start from the base"
  state "$S2, stage(3; [\"S1\"]; \"finished\"; null; true), stage(4; [\"S3\"]; \"pending\"; null; false)"
  waits "R2: S3 is merged" ""
  reviews "R2: S3 is merged" ""
}

# ---- R3
SEED=${SEED:-$(( (RANDOM << 15) | RANDOM ))} N=${N:-24}
[[ "$SEED" =~ ^[0-9]+$ && "$N" =~ ^[0-9]+$ ]] || bail "SEED and N are whole numbers"
LCG=$SEED
draws() {  # draws <n>: the next n numbers as a JSON array in $DRAWS (an LCG, so a seed replays on any bash)
  local i; DRAWS=""
  for (( i = 0; i < $1; i++ )); do LCG=$(( (LCG * 1103515245 + 12345) & 0x7fffffff )); DRAWS+="${DRAWS:+,}$(( LCG >> 8 ))"; done
  DRAWS="[$DRAWS]"
}
# Two to six stages with random earlier dependencies. A stage finishes only when every dependency is finished and
# merged, which leaves out the state the header names. $kind fixes a few, so every seed covers them: S1 is unmerged and
# one stage waits for it, or at least two do; or nothing has finished. The rest are free.
GEN='def d($k; $m): $r[$k] % $m;
  .status = (["approved", "approved", "running", "paused", "closed"][d(1; 5)])
  | (if d(2; 4) == 0 then .approved.sha = "edited since" else . end)
  | (if d(3; 3) == 0 then .checkins = [] else . end)
  | ($kind == "one" or $kind == "several") as $s1
  | .stages = (reduce range(1; (if $kind == "one" then 3 elif $kind == "several" then 4 + d(0; 4) else 3 + d(0; 5) end)) as $n ([]; . as $prev | (10 + $n * 12) as $b
      | [$prev | to_entries[] | select(d($b + .key; 2) == 0 or ($s1 and $n < 4 and .value.id == "S1")) | .value.id] as $deps
      | all($prev[]; (.id as $i | $deps | index($i) | not) or .merged_at != null) as $free
      | (if $s1 and $n == 1 then "finished" elif $free and $kind != "none" and d($b + 6; 10) < 6 then "finished"
         else ["pending", "prepped", "running", "stopped"][d($b + 7; 4)] end) as $status
      | . + [stage($n; $deps; $status; null; $status == "finished" and d($b + 8; 2) == 0 and ($s1 and $n == 1 | not))
          | (if .outcome and d($b + 9; 3) == 0 then .outcome.parked = 2 | .parked_resolved = false else . end)
          | (if d($b + 10; 4) == 0 then del(.from) else . end)]))'
property() {
  local i kind one=0 many=0 none=0 bad0=$fail w
  local -a cmd; local gen="$WORK/gen-$M.json" a="$WORK/old.out" b="$WORK/new.out"
  for (( i = 0; i < N; i++ )); do
    case $(( i % 6 )) in 0) kind=several ;; 1) kind=one ;; 2) kind=none ;; *) kind=free ;; esac
    draws 96
    jq --argjson now "$MOAB_NOW" --arg run "$RUN_ID" --argjson r "$DRAWS" --arg kind "$kind" "$STAGE $GEN" "$BASE" > "$gen" \
      || bail "can't generate campaign $i (SEED=$SEED)"
    jq -e '. as $c | all(.stages[]; .from == null) and ([.stages[] | select(.status == "finished" and .merged_at == null) | .id] as $u
      | all(.stages[]; .status != "finished" or (.deps - $u) == .deps))' "$gen" >/dev/null || bail "campaign $i is outside R3 (SEED=$SEED)"
    for w in "moab status $C" "moab status $C --json" "kit-status campaign $C"; do
      read -ra cmd <<<"$w"
      cp "$gen" "$ST" || bail "can't write campaign $i"
      (cd "$P" && KIT_ADAPTER="$A" "$OLD/bin/${cmd[0]}" "${cmd[@]:1}") > "$a" 2>&1 || bail "0.8.1's $w failed: $(cat "$a")"
      cp "$gen" "$ST" || bail "can't write campaign $i"
      (cd "$P" && KIT_ADAPTER="$A" "$CORE/bin/${cmd[0]}" "${cmd[@]:1}") > "$b" 2>&1; rc=$?
      [[ -s "$a" ]] || bail "0.8.1's $w printed nothing"
      out=$(cat "$b"); code "R3 ($M, campaign $i, SEED=$SEED): $w exits 0" 0
      if cmp -s "$a" "$b"; then ok; else
        out=$(diff "$a" "$b" | head -n 10; jq -c '[.stages[] | {id, deps, status, merged_at, from}]' "$gen")
        bad "R3 ($M, campaign $i, SEED=$SEED): $w prints what 0.8.1 prints"
      fi
    done
    out=$(cat "$a")  # kit-status campaign's, from 0.8.1's entry
    case "$(merge_lines)" in "") none=$((none + 1)) ;; *,*) many=$((many + 1)) ;; *) one=$((one + 1)) ;; esac
  done
  echo "# R3 ($M): SEED=$SEED, $N campaigns: $none with no merge line, $one naming one stage, $many naming several"
  if (( N >= 3 && fail == bad0 )); then
    out="no line $none, one $one, several $many"
    if (( none > 0 && one > 0 && many > 0 )); then ok; else bad "R3 ($M, SEED=$SEED): the campaigns cover no line, one stage and several"; fi
  fi
}

old_core
only_the_entry
for m in web workspace; do
  setup "$m"
  examples
  # The control: the copy really holds 0.8.1's entry, so after the fix it still asks for the stacked stage's merge.
  state "$S2, $S3, stage(4; [\"S3\"]; \"prepped\"; \"S3\"; false)"
  cli "$OLD" moab status "$C"
  eq "R3 ($M): the 0.8.1 copy still names a stacked dependent" "$(merge_lines)" "$M3 S4 can start from the base"
  property
done
finish
