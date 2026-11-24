#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, markdown and regexes
# shellcheck disable=SC2034  # A and B are read through a nameref (state)
# The morning report's id redaction (core-0.3.1 T6, C-16: R9, R10, R29). No lead runs: each case writes a synthetic
# run state (the run file, a ship branch and a merged task branch, kit-status tracking the spec) and calls
# `hawthorne report`. On both mocks:
#   - ids, ARNs and IDENTIFIER_PATTERNS matches in the run's free text (stop detail, a parked task's goal and wait,
#     a verify line, a decision's why, reverse and cost) become [id], adjacent ones included;
#   - the report is byte-for-byte the report of the same state with [id] already in those places: everything else,
#     including every Morning actions command line, the blocked command, links, hosts, paths and file names, is kept;
#   - text that already holds [id] comes out as it went in (idempotence);
#   - a bad IDENTIFIER_PATTERNS still writes the report, with the built-in rules applied and design §4's warning,
#     naming the kit's first REPO_CONFIG entry, in the first section.
# On the web mock, a seeded property case (SEED=<n> replays one): random decision reasons of ids, longer and shorter
# digit runs, words and separators leave no run of exactly 12 digits, and redacting them again changes nothing.
# Step commands hold paths and branch names and no 12-digit run (plan.md, Open questions on R9). Ids are built at run
# time: no literal run of twelve digits in this file (tests/test-clean.sh). Synthetic data only. SHOW=1 prints each
# command's output; KEEP=1 keeps the reports (report-<case>.md in the kept directory).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset IDENTIFIER_PATTERNS
export KIT_STATUS_NOW=2026-11-24T08:00:00Z
ID=$(printf '%s%s' 123456 789012); ID2=$(printf '%s%s' 210987 654321)
TOK=tenant-abcd12  # what the cases' IDENTIFIER_PATTERNS matches
GOODPAT='tenant-[a-z]+[0-9]+'
RUNID=20261124T080000Z
B12='(^|[^0-9])[0-9]{12}([^0-9]|$)'
WARN_PRE="**Warning:** the kit's IDENTIFIER_PATTERNS couldn't be applied, so only the built-in id rules ran. Check that value in "

# The free text the run state carries, as the night wrote it (A) and with [id] already in place of each id (B).
declare -A A B
A[stop]="after $ID $ID2 and $ID,$ID2";                         B[stop]="after [id] [id] and [id],[id]"
A[goal]="rotate arn:mockcloud:iam::$ID:role/deployer now";     B[goal]="rotate [id] now"
A[waiting]="You: $TOK holds $ID $ID2";                         B[waiting]="You: [id] holds [id] [id]"
A[verify]="VERIFY fast: PASS (3 steps) build $ID,$ID2";        B[verify]="VERIFY fast: PASS (3 steps) build [id],[id]"
A[why]="see https://ci.example.invalid/runs/77, docs/notes.md and apps/web/src/app.tsx for $ID $ID2"
B[why]="see https://ci.example.invalid/runs/77, docs/notes.md and apps/web/src/app.tsx for [id] [id]"
A[reverse]="revert arn:mockcloud:s3:::bucket-$ID then rerun";  B[reverse]="revert [id] then rerun"
A[cost]="low, for $TOK";                                       B[cost]="low, for [id]"
# Commands and paths carry no id: they must come out exactly as they went in.
BLOCKED=$'rm -rf /srv/data/2026-11-24/build-42 && git push origin HEAD:refs/heads/release-7\n# seen: the guard refused it'
EVIDENCE=.agent/evidence/redact.md CHANGE_REPORT=.agent/change-report.md FAILLOG=.agent/logs/fast-03-unit.log
KEPT=("https://ci.example.invalid/runs/77" "ci.example.invalid" "docs/notes.md" "apps/web/src/app.tsx" "$EVIDENCE"
  "$CHANGE_REPORT" "$FAILLOG" "/srv/data/2026-11-24/build-42" ".agent/hawthorne/gate.log" ".agent/hawthorne/stream-$RUNID.jsonl")

setup() {  # setup <mock> <dir>: a kit-enabled repo or workspace with a remote, the spec tracked, a ship branch holding
  # a merged task branch. Sets KIT_ADAPTER, ROOT, GR (the git repo with the branches), SHIP, CONF and HWD.
  local m=$1
  export KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf"
  CONF=$(sed -n 's/^REPO_CONFIG=//p' "$KIT_ADAPTER" | head -n1)
  ROOT="$WORK/$2"
  case "$m" in
    web) new_git "$ROOT"; GR=$ROOT; SPECS=docs/specs; SHIP=ship/redact
      printf '.agent/\n.claude/worktrees/\n' > "$ROOT/.git/info/exclude" ;;
    workspace) mkdir -p "$ROOT/src"; new_git "$ROOT/src/pkga"; GR=$ROOT/src/pkga; SPECS=specs; SHIP=feature/redact
      printf '.claude/worktrees/\n' > "$GR/.git/info/exclude" ;;
  esac
  mkdir -p "$ROOT/$(dirname "$CONF")"; printf 'BASE_BRANCH=main\n' > "$ROOT/$CONF"
  git -C "$GR" add -A; git -C "$GR" commit -qm config
  git init -q --bare "$GR.remote.git"; git -C "$GR" remote add origin "$GR.remote.git"; git -C "$GR" push -q origin main
  mkdir -p "$ROOT/$SPECS/redact"; printf '# Redaction demo\n\nSomething small.\n' > "$ROOT/$SPECS/redact/requirements.md"
  cd "$ROOT" || exit 2
  if kit-status init redact >/dev/null && kit-status sync redact >/dev/null; then ok; else out="kit-status init/sync failed"; bad "$m: set up the spec"; fi
  git -C "$GR" switch -qc wt/redact-T1; printf 'x\n' > "$GR/a.txt"; git -C "$GR" add a.txt; git -C "$GR" commit -qm T1
  git -C "$GR" switch -qc "$SHIP"; git -C "$GR" switch -q main
  HWD="$ROOT/.agent/hawthorne"; mkdir -p "$HWD"
}
state() {  # state <A|B>: the run file, with that set of free text, and the run made current
  local -n T=$1
  jq -n --arg run "$RUNID" --arg ship "$SHIP" --arg ev "$EVIDENCE" --arg cr "$CHANGE_REPORT" --arg log "$FAILLOG" --arg cmd "$BLOCKED" \
    --arg stop "${T[stop]}" --arg goal "${T[goal]}" --arg waiting "${T[waiting]}" --arg verify "${T[verify]}" \
    --arg why "${T[why]}" --arg reverse "${T[reverse]}" --arg cost "${T[cost]}" --argjson extra "${EXTRA:-[]}" '
    {schema: 1, id: $run, created: "2026-11-24T08:00:00Z", base: "main", base_sha: null, refs_sha: null, approved: null, campaign: null,
     budget_seconds: 3600, used_seconds: 1800, retries: 3, max_usd: null, spent_usd: 1.5, heartbeat_seconds: 60, delegation: "",
     specs: [{slug: "redact", title: "Redaction demo", ship: $ship, from: null, scoped: false, finished: true,
              verify_line: "VERIFY full: PASS (4 steps)", evidence: $ev, level: "LOW", change_report: $cr, partial: true}],
     tasks: [{slug: "redact", id: "T1", goal: "the first step", size: "S", deps: [], verify: null, status: "done", attempts: 1,
              failures: [], parked: null, branch: "wt/redact-T1", verify_line: $verify, started: null, finished: null},
             {slug: "redact", id: "T2", goal: $goal, size: "S", deps: ["T1"], verify: null, status: "parked", attempts: 1, failures: [],
              parked: {kind: "blocked", d: null, waiting: $waiting, command: $cmd, log: $log},
              branch: null, verify_line: null, started: null, finished: null}],
     decisions: ([{slug: "redact", d: "D-1", task: "T1", option: "A", why: $why, reverse: $reverse, cost: $cost}] + $extra),
     stop_reason: "all-parked", stop_detail: $stop, finished_at: "2026-11-24T08:30:00Z", segment_started: null, session: null,
     restarts: 0, safety: {base_moved: false, remote_refs_moved: false, pushes_approved: 0, checkout: [{repo: ".", from: "main", to: "main"}]},
     log: [{at: "2026-11-24T08:00:00Z", text: "run created"}]}' > "$HWD/run-$RUNID.json"
  printf '%s\n' "$RUNID" > "$HWD/current"
}
report() {  # report <case>: hawthorne report into $out, kept as report-<case>.md
  rm -f "$HWD/report-$RUNID.md"
  run hawthorne report
  printf '%s\n' "$out" > "$WORK/report-$1.md"
}
fences() {  # the lines inside the Morning actions section's ```bash fences, in order
  awk '/^## Morning actions$/ {on = 1; next} on && /^## / {exit} on' <<<"$1" | awk '/^```bash$/ {f = 1; next} f && /^```$/ {f = 0; next} f'
}
blocked_fence() {  # the fence under "Blocked command:"
  awk '/^- \*\*Blocked command:\*\*$/ {on = 1; next} on && /^```$/ {if (f) exit; f = 1; next} on && f' <<<"$1"
}
first_section() { awk 'NR > 1 && /^## / {exit} {print}' <<<"$1"; }  # the title up to the first ## heading
want_fences() {  # want_fences <mock>: the Morning actions commands this state gives, as the kit's template writes them
  case "$1" in
    web) printf '%s\n' "git switch $SHIP" "git push -u origin $SHIP" \
      "gh pr create --base main --head $SHIP --title \"Redaction demo\" --body-file $EVIDENCE" \
      'kit-status mark redact pr-open' 'kit-status mark redact merged' 'kit-status mark redact deployed <stage>' \
      'git worktree prune && git branch -D wt/redact-T1' ;;
    workspace) printf '%s\n' "cd $(printf '%q' "$GR")" "git switch $SHIP" \
      "wsctl review create --repo src/pkga --branch $SHIP --onto main --title \"Redaction demo\"" "# attach $EVIDENCE to the CR" \
      "cd $(printf '%q' "$ROOT")" 'kit-status mark redact pr-open' 'kit-status mark redact merged' 'kit-status mark redact deployed <stage>' \
      'git -C src/pkga worktree prune && git -C src/pkga branch -D wt/redact-T1' ;;
  esac
}

for m in web workspace; do
  setup "$m" "$m"
  printf 'IDENTIFIER_PATTERNS=%s\n' "$GOODPAT" >> "$ROOT/$CONF"

  # ---- B: [id] already in place. Nothing in it is redacted again, and it's the reference for A.
  state B; report "$m-B"; code "$m: hawthorne report (B)" 0; REPB=$out
  for k in stop goal waiting verify why reverse cost; do
    out=$REPB; has "$m: text already holding [id] comes out as it went in ($k)" "$(printf '%s' "${B[$k]}" | sed 's/[][\.*^$()|+?{}]/\\&/g')"
  done

  # ---- A: the night's own text
  state A; report "$m-A"; code "$m: hawthorne report (A)" 0; REPA=$out
  if [[ -f "$HWD/report-$RUNID.md" ]]; then ok; else out="no $HWD/report-$RUNID.md"; bad "$m: the report file is written"; fi
  out=$REPA; hasnt "$m: no run of exactly 12 digits is left" "$B12"
  hasnt "$m: no ARN is left" 'arn:'
  hasnt "$m: no IDENTIFIER_PATTERNS match is left" "$TOK"
  hasnt "$m: no warning when the patterns apply" 'Warning:'
  if [[ "$REPA" == "$REPB" ]]; then ok
  else out=$(diff <(printf '%s\n' "$REPB") <(printf '%s\n' "$REPA")); bad "$m: the report is the [id] report byte-for-byte (only the ids changed; diff [id] report -> report)"; fi
  out=$REPA
  eq "$m: every Morning actions command line is kept byte-for-byte" "$(fences "$REPA")" "$(want_fences "$m")"
  eq "$m: the blocked command is kept byte-for-byte" "$(blocked_fence "$REPA")" "$BLOCKED"
  for p in "${KEPT[@]}"; do
    if grep -qF -- "$p" <<<"$REPA"; then ok; else out=$REPA; bad "$m: $p is kept byte-for-byte"; fi
  done

  # ---- a bad IDENTIFIER_PATTERNS: the report is still written, with the built-in rules and the warning
  sed -i '/^IDENTIFIER_PATTERNS=/d' "$ROOT/$CONF"; printf 'IDENTIFIER_PATTERNS=tenant-(\n' >> "$ROOT/$CONF"
  state A; report "$m-badpattern"; REPX=$out
  if [[ -f "$HWD/report-$RUNID.md" ]]; then ok; FILEX=$(cat "$HWD/report-$RUNID.md"); else out=$REPX; bad "$m: a bad pattern still writes the report file"; FILEX=""; fi
  out=$REPX; has "$m: and prints it" "^# Hawthorne report $RUNID$"
  has "$m: with every section" '^## Next run$'
  out=$(first_section "$FILEX")
  if grep -qxF -- "$WARN_PRE$CONF." <<<"$out"; then ok; else bad "$m: the first section warns, naming $CONF (wanted the line: $WARN_PRE$CONF.)"; fi
  eq "$m: the warning is there once" "$(grep -cF -- "$WARN_PRE" <<<"$FILEX")" 1
  out=$FILEX; hasnt "$m: the built-in rules still ran: no 12-digit run" "$B12"
  hasnt "$m: the built-in rules still ran: no ARN" 'arn:'
  eq "$m: and the command lines are kept" "$(fences "$FILEX")" "$(want_fences "$m")"
  sed -i '/^IDENTIFIER_PATTERNS=/d' "$ROOT/$CONF"
done

# ---- R9 with R7's adjacency and idempotence, as a property: seeded random decision reasons on the web mock --------
SEED=${SEED:-$(( $(date +%s) % 32768 ))}; RANDOM=$SEED
WORDS=(acct job build x run)
digits() { local s=""; while (( ${#s} < $1 )); do s+=$(( RANDOM % 10 )); done; printf '%s' "$s"; }
token() {
  case $(( RANDOM % 7 )) in
    0|1|2) digits 12 ;;
    3) digits 13 ;;
    4) digits 11 ;;
    5) digits $(( 1 + RANDOM % 4 )) ;;
    6) printf '%s' "${WORDS[RANDOM % ${#WORDS[@]}]}" ;;
  esac
}
sep() { case $(( RANDOM % 6 )) in 0|1) printf ' ' ;; 2) printf ',' ;; 3) printf ', ' ;; 4) printf -- '-' ;; 5) printf ';' ;; esac; }
sample() { local i n s; s=$(token); n=$(( 5 + RANDOM % 4 )); for (( i = 0; i < n; i++ )); do s+=$(sep)$(token); done; printf '%s' "$s"; }
whys() { awk '/^- \*\*Why:\*\* / {sub(/^- \*\*Why:\*\* /, ""); print}' <<<"$1"; }
setup web web-property
N=12
EXTRA=$(for (( k = 0; k < N; k++ )); do sample; echo; done \
  | jq -Rn '[inputs | select(length > 0)] | to_entries | map({slug: "redact", d: "D-\(.key + 2)", task: null, option: "A", why: .value, reverse: "-", cost: "-"})')
state B; report property-1; REP1=$out
hasnt "property (seed $SEED): no run of exactly 12 digits in the report" "$B12"
# Each reason as the report gave it goes back into the run file; the report must come out the same.
EXTRA=$(whys "$REP1" | tail -n +2 | jq -Rn --argjson n "$N" '[inputs] | .[:$n] | to_entries | map({slug: "redact", d: "D-\(.key + 2)", task: null, option: "A", why: .value, reverse: "-", cost: "-"})')
state B; report property-2; REP2=$out
if [[ "$REP2" == "$REP1" ]]; then ok
else out=$(diff <(printf '%s\n' "$REP1") <(printf '%s\n' "$REP2")); bad "property (seed $SEED): redacting the redacted report again changes nothing (diff once -> twice)"; fi

finish
