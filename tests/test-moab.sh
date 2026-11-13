#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# Moab end to end on both mock kits: a three-stage campaign over simulated nights, with a fake clock (MOAB_NOW) and
# the stub lead. S1 runs clean; S2 runs without a check-in (UNATTENDED_NIGHTS=2), stacked on S1, and parks one task,
# decides one in-rules question and records a lesson; the check-in resolves the parked item and re-plans S3 because
# of the lesson; S3 fails preflight on an expired stand-in credential, starts once it's renewed, is stopped mid-task
# and resumed; then the campaign closes. Also: the unattended rule refusing, the Moab forbidden entry on both sides
# and against an adapter that tries to remove it, kit-status's campaign view and report. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
export STUB_COST=0.07  # sums with float noise (0.07 * 9 = 0.6300000000000001), so unrounded spend shows
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"; chmod +x "$WORK/bin/claude"
printf '#!/usr/bin/env bash\ncat > /dev/null\n' > "$WORK/bin/notify"
printf '#!/usr/bin/env bash\necho "NAME   IMAGE   STATUS"\n' > "$WORK/bin/docker"
cat > "$WORK/bin/mock-verify" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == diff ]]; then mkdir -p .agent; printf '# Change report: LOW\n' > .agent/change-report.md; echo "VERIFY diff: report written"; exit 0; fi
echo "VERIFY ${1:-fast}: PASS (1 steps)"
EOF
cat > "$WORK/bin/ws-verify" <<'EOF'
#!/usr/bin/env bash
n=0; for b in src/*/build.sh; do [[ -f "$b" ]] || continue; (cd "${b%/build.sh}" && bash build.sh) || { echo "ws-verify ${1:-quick}: FAILED ($b)"; exit 1; }; n=$((n + 1)); done
echo "ws-verify ${1:-quick}: OK ($n repos)"
EOF
chmod +x "$WORK/bin/"*
cat > "$HOME/.claude/settings.json" <<'EOF'
{"permissions": {"ask": ["Bash(git commit *)", "Bash(git push *)"]}, "sandbox": {"enabled": true, "excludedCommands": ["docker compose *"]}}
EOF

H=3600; D=86400
T0=1793642400  # 2026-11-02T18:00:00Z, the evening the campaign is approved
at() { export MOAB_NOW=$(( T0 + $1 )) MOCK_NOW=$(( T0 + $1 )); }  # at <seconds after T0>
mb() { run moab "$@"; }
st() { jq -r "$1" "$ROOT/.agent/moab/demo/campaign.json"; }
runj() { jq -r "$1" "$ROOT/.agent/hawthorne/run-$(cat "$ROOT/.agent/hawthorne/current").json"; }
wait_finished() {
  local i; for (( i = 0; i < 900; i++ )); do [[ ! -f "$ROOT/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$STUB_LOG"); bad "the run never finished"; return 1
}
wait_running() {  # wait_running <slug> <task>
  local i; for (( i = 0; i < 900; i++ )); do
    [[ "$(runj ".tasks[] | select(.slug == \"$1\" and .id == \"$2\") | .status")" == running ]] && return 0; sleep 0.1
  done
  out=$(tail -n 20 "$STUB_LOG"); bad "$1 $2 never started"; return 1
}
spec() {  # spec <slug> <rows on stdin: id|deps|goal>: requirements and a plan, tracked and approved
  local slug=$1 dir="$ROOT/$SPECS/$1" id deps goal; mkdir -p "$dir"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/requirements.md"
  cat > "$WORK/rows"
  { printf '# Plan\n\n## Tasks\n'
    # shellcheck disable=SC2016  # the backticks are markdown
    while IFS='|' read -r id deps goal; do printf '### %s\n- `goal`: %s%s\n- `verify`: `%s`\n\n' "$id" "$goal" "$SUF" "$VCMD"; done < "$WORK/rows"
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    while IFS='|' read -r id deps goal; do printf '| %s | S | %s | - | %s%s |\n' "$id" "${deps:--}" "$goal" "$SUF"; done < "$WORK/rows"
  } > "$dir/plan.md"
  kit-status init "$slug" >/dev/null; kit-status sync "$slug" >/dev/null; kit-status set "$slug" phase approved >/dev/null
}
campaign_md() {  # the campaign as /moab plan would leave it, written over the template
  cat > "$ROOT/$SPECS/demo/campaign.md" <<EOF
# Campaign: Demo rework

## Goal
The demo app has the new flow, in three nights.

## Definition of done
- $VCMD passes on the base with alpha, beta and gamma merged.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 5
- Hours a night: 2
- USD a night: 3
- USD total: 10

## Options
- UNATTENDED_NIGHTS: 2

## Stages

### S1: Groundwork
- Covers: alpha
- Depends on: none
- Exit criteria:
  - alpha's tasks are done and verify passes

### S2: The flow
- Covers: beta
- Depends on: S1
- Exit criteria:
  - beta's tasks are done

### S3: Polish
- Covers: gamma: T2
- Depends on: S2
- Exit criteria:
  - gamma T2 is done

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the reviews, newest first.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
}
commit_specs() {  # commit_specs <message>: in a one-repo kit the specs are tracked; a workspace's live in a plain directory
  [[ -d "$ROOT/.git" ]] || return 0
  git -C "$ROOT" add -A "$SPECS" && git -C "$ROOT" commit -qm "$1" && git -C "$ROOT" push -q origin main
}
merge_review() {  # merge_review <branch> <repo>: the user merges a review into the base and the remote has it
  git -C "$2" merge -q --no-ff --no-edit "$1" && git -C "$2" push -q origin main
}
guard() {  # guard <command>: the run guard's exit code
  jq -cn --arg c "$1" --arg d "$ROOT" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | "$CORE/hooks/hawthorne-guard.sh" >/dev/null 2>&1
  echo $?
}

suite() {  # suite <label>: the whole campaign, in $ROOT, with $SPECS, $SUF, $VCMD and the kit's $REPOS set
  local L=$1 r
  : > "$STUB_LOG"; rm -f "$STUB_DIR/go"
  export STUB_LOGIN_EXPIRES=$(( T0 + 30 * D ))
  spec alpha <<'EOF'
T1||succeeds normally
T2|T1|succeeds again
EOF
  spec beta <<'EOF'
T1||in-rules decision
T2||out-of-rules question
T3||records a lesson
EOF
  SUF=${SUF2:-$SUF} spec gamma <<'EOF'
T1||seeds the cache
T2|T1|waits for the go-signal
EOF
  commit_specs "specs"

  # ---- day 1, evening: plan, init, approve, prepare S1
  at 0
  mb plan demo; code "$L: plan writes the template" 0; has "$L: and says what next" "wrote $SPECS/demo/campaign.md from the template"
  mb lint demo; code "$L: the bare template doesn't lint" 1
  campaign_md
  mb lint demo; code "$L: the filled campaign lints" 0
  commit_specs "campaign demo"
  mb init demo; code "$L: init" 0
  eq "$L: three stages" "$(st '.stages | length')" 3
  eq "$L: S3 covers one task of gamma" "$(st '.stages[2].covers[0] | "\(.slug) \(.tasks | join(","))"')" "gamma T2"
  eq "$L: the option is read" "$(st .options.unattended_nights)" 2
  mb prep demo; code "$L: prep refuses before the user approves" 2; has "$L: saying so" 'moab approve demo'
  CLAUDECODE=1 run moab approve demo; code "$L: an agent can't approve the campaign" 2; has "$L: and gets the command" 'Give the user the exact command: moab approve demo'
  mb approve demo; code "$L: the user approves" 0
  run kit-status campaign demo --line; has "$L: kit-status has the campaign" '^demo: 0/3 stages, day 0 of 5'
  mb prep demo --stack; code "$L: --stack with nothing to stack on is refused" 2
  mb prep demo; code "$L: prep S1" 0; has "$L: it gives the start command" 'moab start demo +\(from their own shell\)'
  eq "$L: S1 is prepared" "$(st '.stages[0].status')" prepped
  eq "$L: its run is scoped to the campaign" "$(runj '"\(.campaign.name)/\(.campaign.stage)"')" "demo/S1"
  eq "$L: with its own branch" "$(runj '.specs[0].ship')" "${PREFIX}demo-s1-alpha"
  eq "$L: the overlay lets the lead write the journal" "$(jq -r '[.permissions.allow[] | select(startswith("Bash(moab journal"))] | length' .agent/hawthorne/settings.json)" 1
  eq "$L: and has the delegation rules and limits" "$(grep -c 'Never touch the billing package' .agent/moab/demo/delegation-S1.md)" 1
  mb status demo; has "$L: status asks for the stage's approval" 'S1 is prepared: hawthorne approve [0-9TZ]+, then'
  run hawthorne approve; has "$L: approving a stage names moab start, not hawthorne start" 'From your own shell: moab start demo'
  hasnt "$L: and not hawthorne's own" 'hawthorne start'
  mb status demo; has "$L: status sees the approval" 'S1 is prepared and approved: from your own shell: moab start demo'
  run kit-status campaign demo; has "$L: so does kit-status" 'S1 is prepared and approved'
  run hawthorne start; code "$L: hawthorne start refuses a campaign's stage, which skips preflight" 2
  has "$L: and gives the moab command" 'stage S1 of the Moab campaign demo.*moab start demo'
  CLAUDECODE=1 run moab start demo; code "$L: an agent can't start a stage" 2

  # ---- night 1: S1, clean
  at $(( 4 * H ))
  # stdin left open, as from a terminal: the login check must not hand it to claude (the stub then gives no answer)
  mb start demo < <(:); code "$L: start S1" 0; has "$L: preflight passed first" 'ok  claude: the Claude login lasts'
  has "$L: the base was checked against the remote" 'main is up to date with origin'
  wait_finished
  at $(( 14 * H ))  # day 2, 08:00
  mb status demo --json; eq "$L: S1 finished" "$(jq -r '.stages[0].status' <<<"$out")" finished
  eq "$L: all done" "$(jq -r '.stages[0].outcome | "\(.done)/\(.total) \(.stop_reason)"' <<<"$out")" "2/2 all-done"
  eq "$L: the stub recorded its exit criterion" "$(jq -r '.stages[0].exit[0].result' <<<"$out")" pass
  eq "$L: a clean night" "$(jq -r '.stages[0].clean' <<<"$out")" true
  # One stage a night: two stages left can't finish before two more nights, however fast S1 went.
  eq "$L: the forecast gives each stage left a night" "$(jq -r .forecast.date <<<"$out")" "$(date -u -d "@$(( $(st '.stages[0].finished_at') + 2 * D ))" +%F)"
  has "$L: and says so" 'one stage a night, so a day for each stage left'
  out=$(cat "$STUB_LOG"); has "$L: the lead read the journal first" 'journal-read=0'
  mb status demo; has "$L: the check-in is waiting on the user" 'check in: /moab checkin demo'

  # ---- night 2: S2 without a check-in (UNATTENDED_NIGHTS=2 after a clean night), stacked on the unmerged S1
  at $(( D + 3 * H ))  # day 2, 21:00
  mb prep demo; code "$L: S2 can't start from the base before S1 is merged" 2; has "$L: and offers stacking" 'moab prep demo --stack'
  mb prep demo --stack; code "$L: prep S2 stacked, no check-in" 0
  eq "$L: S2 stacks on S1's branch" "$(runj '.specs[0].from')" "${PREFIX}demo-s1-alpha"
  hawthorne approve >/dev/null
  at $(( D + 4 * H ))
  mb start demo; code "$L: start S2 unattended" 0; has "$L: says why it's allowed" 'allowed, because UNATTENDED_NIGHTS=2 and last night was clean'
  has "$L: preflight created the stacked branch" 'created .*demo-s2-beta from .*demo-s1-alpha \(stacked\)'
  wait_finished
  at $(( D + 14 * H ))  # day 3, 08:00
  mb status demo --json
  eq "$L: S2 parked one" "$(jq -r '.stages[1].outcome | "\(.done)/\(.total) parked \(.parked)"' <<<"$out")" "2/3 parked 1"
  eq "$L: decided one, low risk" "$(jq -r '.stages[1].outcome.decisions | map(.risk) | join(",")' <<<"$out")" low
  for r in "${REPOS[@]}"; do
    git -C "$r" rev-parse -q --verify "${PREFIX}demo-s1-alpha" >/dev/null || continue
    git -C "$r" merge-base --is-ancestor "${PREFIX}demo-s1-alpha" "${PREFIX}demo-s2-beta" 2>/dev/null && ok || bad "$L: S2's branch holds S1's work in $r"
  done
  mb journal demo; has "$L: the lesson is in the journal" '\[S2\] \*\*lesson:\*\* T3: the fixture loader needs a warm cache'

  # ---- day 3: no third night without a check-in
  mb prep demo; code "$L: the unattended rule refuses after a parked night" 2
  has "$L: because S2 parked a task" 'S2 parked 1 task'; has "$L: and two nights is the most" 'S2 itself ran without a check-in: never more than 2 nights'
  run kit-status campaign demo; has "$L: kit-status shows what's waiting" '1 parked item from S2: /decide, at the check-in'
  has "$L: and the reviews to merge first" "merge S2's review before S3 can start from the base"
  KIT_STATUS_NOW=2026-11-04T08:00:00Z run kit-status --report --no-record
  has "$L: the report has a Campaigns section" '^\*\*Campaigns\*\*'; has "$L: in plain words" 'Demo rework:\*\* 2 of 3 stages done, day 3 of 5'

  # ---- the check-in
  mb checkin demo; code "$L: the check-in" 0
  has "$L: last night" '## Last night: S2, The flow'; has "$L: the parked task" 'beta T2: out-of-rules question'
  has "$L: the decision made for the user" 'beta D-[0-9]+ \(low\): option A'
  has "$L: the morning actions from Hawthorne's report" "${PREFIX}demo-s2-beta"
  has "$L: the journal" '\*\*lesson:\*\*'; has "$L: and a nudge to re-plan" 'New lessons or dead ends above'
  # The user answers the parked question, merges S2 (which holds S1) and agrees a re-plan of S3 from the lesson.
  local d; printf 'A, keep the schema as it is.\n' > "$WORK/answer.md"
  for d in $(kit-status decision list beta --open --json | jq -r '.[].id'); do
    run kit-status decision answer beta "$d" --status decided --answer-file "$WORK/answer.md"; code "$L: the parked item $d is answered" 0
  done
  run kit-status decision list beta --open; eq "$L: nothing open in beta" "$out" "no decisions here"
  for r in "${REPOS[@]}"; do
    git -C "$r" rev-parse -q --verify "${PREFIX}demo-s2-beta" >/dev/null && merge_review "${PREFIX}demo-s2-beta" "$r"
  done
  mb status demo --json
  eq "$L: Moab sees both merges in git, unrecorded" "$(jq -r '[.stages[0].merged, .stages[1].merged] | join(" ")' <<<"$out")" "true true"
  hasnt "$L: so nothing asks for them" "merge S[12]'s review"
  sed -i 's/^- Covers: gamma: T2$/- Covers: gamma/; s/^  - gamma T2 is done$/  - gamma T2 is done\n  - the cache is seeded before the fixtures load (the S2 lesson)/' "$SPECS/demo/campaign.md"
  commit_specs "campaign demo: re-plan S3 from S2's lesson"
  mb prep demo; code "$L: prep refuses an unapproved re-plan" 2; has "$L: naming the command" 'moab approve demo'
  mb approve demo; code "$L: the user approves the re-plan" 0
  eq "$L: S3 covers all of gamma now" "$(st '.stages[2].covers[0].tasks')" null
  eq "$L: with the new exit criterion" "$(st '.stages[2].exit | length')" 2
  eq "$L: the re-plan is recorded" "$(st '.replans[-1].stages | join(",")')" S3
  mb checkin demo --record --verdict at-risk --why "S2 parked a schema question; answered, and S3 re-planned" --merged S1,S2
  code "$L: the verdict is recorded" 0; eq "$L: one line, on track or not and why" "$out" "demo: at risk: S2 parked a schema question; answered, and S3 re-planned"
  mb status demo --json; hasnt "$L: nothing parked waits now" 'parked item'
  mb prep demo; code "$L: prep S3 from the base" 0
  eq "$L: not stacked" "$(runj '.specs[0].from')" null
  hawthorne approve >/dev/null

  # ---- night 3: an expired stand-in credential fails preflight; renewed, S3 starts, is stopped mid-task, resumed
  at $(( 2 * D + 4 * H ))
  expire_credential
  mb start demo; code "$L: preflight fails" 1; has "$L: on the credential" "$EXPIRED_LINE"; has "$L: and the stage doesn't start" "The stage doesn't start"
  eq "$L: S3 stays prepared" "$(st '.stages[2].status')" prepped
  mb status demo; has "$L: the failure waits for the check-in" "S3's preflight failed: FAIL"
  renew_credential
  mb preflight demo; code "$L: renewed, preflight passes" 0
  mb start demo; code "$L: S3 starts" 0
  wait_running gamma T2
  eq "$L: a Moab command in a run is forbidden" "$(guard 'moab approve demo')" 2
  eq "$L: start too" "$(guard 'cd . && moab start demo')" 2
  eq "$L: the journal is fine" "$(guard 'moab journal demo add quirk --text x')" 0
  eq "$L: a commit message naming it is fine" "$(guard 'git commit -m "docs: explain moab start"')" 0
  mb stop demo; code "$L: stop mid-stage" 0; has "$L: it checkpoints" 'S3 finishes its current step and checkpoints'
  wait_finished
  mb status demo --json
  eq "$L: S3 stopped, not finished" "$(jq -r '.stages[2].status' <<<"$out")" stopped
  eq "$L: the campaign is paused" "$(jq -r .status <<<"$out")" paused
  mb start demo; code "$L: start refuses while paused" 2
  CLAUDECODE=1 run moab resume demo; code "$L: an agent can't resume" 2
  run hawthorne resume; code "$L: hawthorne resume refuses a campaign's stage" 2; has "$L: naming moab resume" 'moab resume demo'
  touch "$STUB_DIR/go" "$STUB_DIR/followup"
  mb resume demo; code "$L: resume" 0; has "$L: S3 continues" 'S3 continues'
  wait_finished
  at $(( 2 * D + 14 * H ))  # day 4, 08:00
  mb checkin demo; code "$L: the last check-in" 0
  hasnt "$L: with every stage done, no jq error" 'jq: error'; has "$L: and it says to close" 'Remaining stages: none. Close it: /moab close demo'
  has "$L: the night's follow-up question is shown" "^- gamma D-[0-9]+: Should gamma reject extra arguments\\?"
  hasnt "$L: spend in whole cents" '\$[0-9]+\.[0-9]{3}'
  mb status demo --json
  eq "$L: S3 finished after the resume" "$(jq -r '.stages[2].outcome | "\(.done)/\(.total) \(.stop_reason)"' <<<"$out")" "2/2 all-done"
  eq "$L: every stage done" "$(jq -r '"\(.stages_done)/\(.stages_total)"' <<<"$out")" 3/3
  has "$L: a forecast, labelled an estimate" '"basis": "an estimate, from 3 finished stages'
  mb close demo; code "$L: close" 0
  local A=".agent/moab/archive/demo"
  [[ -f "$A/final-report.md" && -f "$A/lessons-proposal.md" && ! -e .agent/moab/demo ]] && ok || bad "$L: closed into the archive"
  out=$(cat "$A/final-report.md"); has "$L: the report has every stage" '\| S3 Polish \| finished \| 2/2'
  has "$L: the re-plan" '## Re-plans'; has "$L: the check-ins" 'at-risk, S2 parked a schema question'
  out=$(cat "$A/lessons-proposal.md"); has "$L: the lesson is proposed for AGENTS.md" 'the fixture loader needs a warm cache.*\(from S2, lesson\)'
  has "$L: for the user to approve" 'the user approves'
  run kit-status campaign; eq "$L: no live campaign after close" "$out" "No Moab campaigns here."
  for r in "${REPOS[@]}"; do run git ls-remote "$r.remote.git"; hasnt "$L: nothing pushed by a run from $r" 'demo-s3|task/'; done
}

# ================================================================================================================
# mocks/web: one repo
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
SPECS=docs/specs SUF="" PREFIX=ship/
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '{"name":"root","private":true,"workspaces":["packages/*"],"scripts":{"test":"node --test"}}\n' > package.json
printf '{"lockfileVersion":3}\n' > package-lock.json
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
git add -A; git commit -qm "workspaces"
git init -q --bare "$ROOT.remote.git"; git remote add origin "$ROOT.remote.git"; git push -q -u origin main
REPOS=("$ROOT")
EXPIRED_LINE='FAIL  claude: the Claude login ends in 60m, under the 2h asked for'
expire_credential() { export STUB_LOGIN_EXPIRES=$(( MOAB_NOW + H )); }
renew_credential() { export STUB_LOGIN_EXPIRES=$(( MOAB_NOW + 30 * D )); }
suite web

# An adapter can only add to the forbidden list: one that tries to drop the Moab entry still gets it.
mkdir -p "$WORK/unwind/kit"; cp "$CORE/tests/mocks/web/kit/"* "$WORK/unwind/kit/"
printf 'OVERLAY_FORBIDDEN=the user'"'"'s own Moab commands|re:^$\n' >> "$WORK/unwind/kit/adapter.conf"
KIT_ADAPTER="$WORK/unwind/kit/adapter.conf" run kit-info forbidden; has "web: the core's Moab entry stays" "^core	the user's own Moab commands	"
KIT_ADAPTER="$WORK/unwind/kit/adapter.conf" run hawthorne overlay --add 'moab start demo'
code "web: an adapter can't allow a Moab command" 2; has "web: saying why" "a run never does this: the user's own Moab commands"
printf 'MOAB_STATUS=off\n' >> "$WORK/unwind/kit/adapter.conf"
KIT_ADAPTER="$WORK/unwind/kit/adapter.conf" run moab status demo; code "MOAB_STATUS=off refuses Moab" 2; has "and says so" 'Moab is off in this kit'

# ================================================================================================================
# mocks/workspace: two repos under src/, a kit credential that expires
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
SPECS=specs SUF=" in pkga" SUF2=" in pkgb" PREFIX=feature/
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add -A; git -C "src/$p" commit -qm build
  git init -q --bare "$ROOT/src/$p.remote.git"; git -C "src/$p" remote add origin "$ROOT/src/$p.remote.git"; git -C "src/$p" push -q -u origin main
done
REPOS=("$ROOT/src/pkga" "$ROOT/src/pkgb")
EXPIRED_LINE='FAIL  credentials: .*under the 2h asked for'
at 0; echo $(( T0 + 30 * D )) > .wskit/credential
expire_credential() { echo $(( MOAB_NOW + H )) > "$ROOT/.wskit/credential"; }
renew_credential() { echo $(( MOAB_NOW + 30 * D )) > "$ROOT/.wskit/credential"; }
suite workspace

finish
