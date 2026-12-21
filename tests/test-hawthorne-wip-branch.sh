#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, markdown with backticks, regexes and jq
# core-0-9-0-report T3 (C-34): wip branches. On both mock kits, a real short night whose stub lead parks T2 with
# `--branch wip/x-t2` (two commits ahead of the ship branch), then `hawthorne task` and `hawthorne report` run by hand on
# copies of the finished run's file.
# - R11: park --branch records .parked.branch and .parked.repo ("." in one repo, the repo's name in a workspace), from
#   the lead and for each kind (question, blocked, decision); without --branch, nothing is recorded.
# - R12: park refuses (exit 2), the run file byte for byte as it was and the task as it was: an empty value, bad..name,
#   -x, a name in no repo of the run, the spec's ship branch, the run's base, and in a workspace another repo's base
#   (src/pkgb is on master). Neighbours: a valid name passes; in a workspace, one that exists only in src/pkgb records it.
# - R13: the parked task's Needs you entry has "Unfinished work: `<b>`" with "N commits ahead of `<ship>`" (N from git),
#   the repo named in a workspace, and "?" for N when that repo has no ship branch. Wording beyond that isn't pinned.
# - R14: a wip branch the ship branch already holds, checked out in a worktree inside the repo: the cleanup step neither
#   deletes it nor removes that worktree, and a "# kept" line names it as a parked task's unfinished work. Neighbour:
#   the same branch and worktree with no parked task naming it are removed and deleted, as 0.8.3 does.
# - `hawthorne --help` names --branch on the park line and is still 29 lines.
# Green before the change, pinned: with no wip branch, no "Unfinished work" line, the cleanup deletes task/T1 and keeps
# nothing (the locked report tests pin the bytes). Synthetic data only; no git history needed. SHOW=1 prints each
# command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() {
  local f
  for f in "$WORK"/*/.agent/hawthorne/pid "$WORK/stub/lead-pid"; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME HW_NOTIFY_SECS IDENTIFIER_PATTERNS
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.3 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
umask 022
mkdir -p "$STUB_DIR" "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NOW=$(date +%s)
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"

# ---- Stubs -----------------------------------------------------------------------------------------------------------
# The lead: T1 done on a task branch merged into the ship branch; T2 leaves two commits on wip/x-t2 and parks with
# --branch (and, when that's refused, parks without it so the night still ends); T3 waits on T2. It records what park
# said in $STUB_DIR/lead.log.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
echo $$ > "$STUB_DIR/lead-pid"
log() { printf '%s\n' "$*" >> "$STUB_DIR/lead.log"; }
VC=$(kit-info get VERIFY_CMD); FAST=$(kit-info get VERIFY_FAST_MODE)
MULTI=0; [[ "$(kit-info get WORKSPACE_MODE)" == multi-repo-workspace ]] && MULTI=1
vline() { "$VC" "$FAST" | tail -n 1; }
repo_of() { if (( MULTI )); then echo "src/$(sed -nE 's/.* in ([a-z0-9]+)$/\1/p' <<<"$1")"; else echo .; fi; }
loops=0
while :; do
  loops=$((loops + 1)); (( loops < 30 )) || { log "too many loops"; break; }
  n=$(hawthorne next); action=$(jq -r .action <<<"$n")
  [[ "$action" == stop ]] && break
  s=$(jq -r .spec <<<"$n"); ship=$(jq -r .ship <<<"$n")
  if [[ "$action" == spec ]]; then
    if [[ "$(jq -r .complete <<<"$n")" == true ]]; then hawthorne spec "$s" done --verify-line "$(vline)" >> "$STUB_DIR/lead.log" 2>&1
    else hawthorne spec "$s" done --verify-line "$(vline)" --partial >> "$STUB_DIR/lead.log" 2>&1; fi
    log "spec-exit=$?"; continue
  fi
  t=$(jq -r .task <<<"$n"); goal=$(jq -r .goal <<<"$n"); R=$(repo_of "$goal")
  git -C "$R" rev-parse --verify -q "refs/heads/$ship" >/dev/null || git -C "$R" switch -qc "$ship" main
  git -C "$R" switch -q "$ship"
  hawthorne task "$s" "$t" start >/dev/null
  case "$goal" in
    *wip*)
      git -C "$R" switch -qc wip/x-t2 "$ship"
      for k in 1 2; do echo "$k" > "$R/wip-$k.txt"; git -C "$R" add "wip-$k.txt"; git -C "$R" commit -qm "wip($t): part $k"; done
      git -C "$R" switch -q "$ship"
      hawthorne task "$s" "$t" park --kind question --brief-file "$STUB_DIR/b.md" --branch wip/x-t2 >> "$STUB_DIR/lead.log" 2>&1
      rc=$?; log "park-branch-exit=$rc"
      if (( rc != 0 )); then
        hawthorne task "$s" "$t" park --kind question --brief-file "$STUB_DIR/b.md" >> "$STUB_DIR/lead.log" 2>&1 || log "park failed"
      fi ;;
    *)
      git -C "$R" switch -qC "task/$t" "$ship"; echo "$t" > "$R/src-$t.txt"; git -C "$R" add "src-$t.txt"; git -C "$R" commit -qm "feat($t): the work"
      git -C "$R" switch -q "$ship"; git -C "$R" merge -q --no-ff --no-edit "task/$t"
      hawthorne task "$s" "$t" "done" --branch "task/$t" --verify-line "$(vline)" >> "$STUB_DIR/lead.log" 2>&1 || log "done failed: $t" ;;
  esac
done
if (( MULTI )); then for r in src/*/; do [[ -d "$r.git" ]] && git -C "$r" switch -q "$(git -C "$r" rev-parse --verify -q refs/heads/main >/dev/null && echo main || echo master)" 2>/dev/null; done
else git switch -q main 2>/dev/null; fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
brief() {  # brief <file> <question>: a decision brief kit-status files
  printf '%s\n' "### D-?: $2   [blocks: T2]  [reversible: no]" \
    '**Why it matters now:** the task cannot finish without this, and a wrong guess means rework.' \
    '**Context:** requirements.md R1 leaves it open. Guess: either works.' \
    '**Options:**' '  A. The simple way — small, one file.' '  B. The other way — larger, rules nothing out.' \
    "**Recommendation:** A because it's smaller. Confidence: medium." \
    '  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.' \
    '**Timeline impact:** none.' > "$1"
}
brief "$STUB_DIR/b.md" "Which store should T2 keep its records in?"
brief "$WORK/q.md" "Should T3 read the records lazily?"
brief "$WORK/d.md" "Should T3 change the record format?"
printf '%s\n' 'docker compose up -d db' '# seen: the sandbox refused it' > "$WORK/cmd.txt"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
rjq() { jq "$@" "$RJ"; }
edit_run() { jq "$@" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }  # edit_run <jq args>
back() { cat "$WORK/$M-run.json" > "$RJ"; rm -f "$HWD/report-$ID.md"; }  # the finished run's file, as the night left it
task_field() { rjq -r --arg i "$1" ".tasks[] | select(.id == \$i) | $2"; }  # task_field <id> <jq path>
wait_finished() {  # wait_finished <label>: the run ends (finished_at set); a supervisor that died says so at once
  local i p
  for (( i = 0; i < 600; i++ )); do
    if [[ ! -f "$HWD/pid" ]]; then
      [[ "$(jq -r '.finished_at // ""' "$RJ" 2>/dev/null)" == "" ]] || { ok; return 0; }
    else
      p=$(cat "$HWD/pid" 2>/dev/null); [[ -z "$p" ]] || kill -0 "$p" 2>/dev/null || [[ ! -f "$HWD/pid" ]] || break
    fi
    sleep 0.1
  done
  out=$(tail -n 5 "$HWD"/supervise-*.log 2>/dev/null); bad "$1: the run ends"
  return 1
}
spec() {  # spec <specs dir> <slug> <goal suffix>: T1, T2 (the lead parks it with a wip branch), T3 after T2; approved
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  { printf '# Plan\n\n## Tasks\n'
    printf '### %s\n- `goal`: %s%s\n- `verify`: `%s`\n\n' T1 "lays the groundwork" "$3" "$VCMD" T2 "leaves wip behind" "$3" "$VCMD" \
      T3 "builds on T2" "$3" "$VCMD"
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    printf '| T1 | S | - | - | lays the groundwork%s |\n| T2 | S | - | - | leaves wip behind%s |\n| T3 | S | T2 | - | builds on T2%s |\n' "$3" "$3" "$3"
  } > "$1/$2/plan.md"
  kst init "$2"; kst sync "$2"; kst set "$2" phase approved
}
make_web() {  # one repo with an approved spec
  ROOT="$WORK/web-repo"; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  spec docs/specs wipspec ""
  git add .kit docs; git commit -qm "spec wipspec"
  REPOS=("$ROOT")
}
make_workspace() {  # src/pkga on main (the run's base), src/pkgb on master (its own base); the run's state at the root
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  printf '# no BASE_BRANCH: each repo finds its own\n' > .wskit/kit.conf
  new_git src/pkga main; new_git src/pkgb master
  for p in pkga pkgb; do printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs wipspec " in pkga"
  REPOS=("$ROOT/src/pkga" "$ROOT/src/pkgb")
}
night() {  # a 2 h run, approved and started; the stub lead works T1 and T2. Sets HWD, ID, RJ, SHIP, R (T2's repo)
  HWD="$ROOT/.agent/hawthorne"
  hw preflight wipspec; code "fixture ($M): preflight" 0
  run env HAWTHORNE_NOW="$NOW" "$HW" init wipspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"
  code "fixture ($M): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  hw dry-run; code "fixture ($M): dry run" 0
  hw overlay "$ID"; code "fixture ($M): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M): approve" 0
  rm -f "$STUB_DIR"/lead-pid "$STUB_DIR"/lead.log
  hw start "$ID"; code "fixture ($M): start" 0
  wait_finished "fixture ($M): start"
  SHIP=$(rjq -r '.specs[0].ship'); R=${REPOS[0]}
  eq "fixture ($M): T1 is done" "$(task_field T1 .status)" "done"
  eq "fixture ($M): T2 is parked" "$(task_field T2 .status)" parked
  eq "fixture ($M): T3 waits on T2" "$(task_field T3 .status)" pending
  eq "fixture ($M): wip/x-t2 is two commits ahead of $SHIP" "$(git -C "$R" rev-list --count "$SHIP..wip/x-t2" 2>&1)" 2
  cp "$RJ" "$WORK/$M-run.json"
}
report() {  # report <label>: hawthorne report by hand into $out; sets SEC (Morning actions) and CLEAN (its cleanup step)
  hw report "$ID"; code "$1: hawthorne report" 0
  REP=$out
  SEC=$(awk '/^## Morning actions$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$REP")
  CLEAN=$(awk '/^### Clean up merged worktree branches$/ {on = 1; print; next} on && /^##/ {exit} on' <<<"$SEC")
  local l
  if l=$(steps_lint --generated - <<<"$SEC"); then ok; else out="$l"$'\n'"$SEC"; bad "$1: Morning actions passes steps_lint --generated"; fi
}
entry() {  # entry <id>: the parked task's Needs you entry, from its ### line to the next heading
  awk -v h="### wipspec $1:" 'index($0, h) == 1 {on = 1; print; next} on && /^#/ {exit} on' <<<"$REP"
}
wip_line() {  # wip_line <id> <branch>: the entry's "Unfinished work: `<branch>`" line (bold or not), or nothing
  local e; e=$(entry "$1")
  grep -E -- "Unfinished work:(\*\*)? \`${2//./\\.}\`" <<<"$e" | head -n 1
}
unfinished() {  # unfinished <label> <id> <branch> <N or ?> [<repo name>]: the R13 line, its count and its repo
  local L=$1 line rest
  line=$(wip_line "$2" "$3")
  if [[ -z "$line" ]]; then out=$(entry "$2"); [[ -n "$out" ]] || out=$REP; bad "$L: $2's entry says Unfinished work: \`$3\`"; return; fi
  ok; out=$line
  if [[ "$4" == "?" ]]; then
    if [[ "$line" == *"?"* ]]; then ok; else bad "$L: N is ? when the repo has no \`$SHIP\`"; fi
    hasnt "$L: and no count" '[0-9]+ commits? ahead'
  elif [[ "$line" == *"$4 commits ahead of \`$SHIP\`"* ]]; then ok
  else bad "$L: '$4 commits ahead of \`$SHIP\`'"; fi
  if [[ -n "${5:-}" ]]; then
    rest=${line//"$3"/}
    if [[ "$rest" == *"$5"* ]]; then ok; else bad "$L: the line names the repo, $5"; fi
  fi
}
parks() {  # parks <label> <branch> <repo ERE> <park args...>: T3 parks, recording the branch and repo
  local L=$1 b=$2 re=$3 got; shift 3
  back; hw task wipspec T3 park "$@"; code "$L: park exits 0" 0
  eq "$L: T3 is parked" "$(task_field T3 .status)" parked
  eq "$L: parked.branch" "$(task_field T3 '.parked.branch // "none"')" "$b"
  got=$(task_field T3 '.parked.repo // "none"')
  if [[ "$got" =~ $re ]]; then ok; else out="got: $got"; bad "$L: parked.repo is /$re/"; fi
}
refuses() {  # refuses <label> <park args...>: exit 2, nothing written, T3 as it was
  local L=$1; shift
  back; hw task wipspec T3 park "$@"; code "$L: park refuses" 2
  if cmp -s "$WORK/$M-run.json" "$RJ"; then ok; else out=$(diff <(jq -S . "$WORK/$M-run.json") <(jq -S . "$RJ")); bad "$L: the run file is unchanged"; fi
  eq "$L: T3 is still pending" "$(task_field T3 .status)" pending
}
no_line() {  # no_line <label> <ERE> <text>
  local was=$out; out=$3; hasnt "$1" "$2"; out=$was
}
set_parked() {  # set_parked <id> <branch> <repo>: the run file as a park --branch writes it (design.md's fields)
  edit_run --arg i "$1" --arg b "$2" --arg r "$3" '.tasks |= map(if .id == $i then .status = "parked"
    | .parked = ((.parked // {kind: "question", d: null, waiting: "You: read the brief", command: null, log: null}) + {branch: $b, repo: $r}) else . end)'
}

# ==== --help =========================================================================================================
help_case() {
  export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  hw --help; code "--help exits 0" 0
  eq "--help is still 29 lines" "$(wc -l <<<"$out" | tr -d ' ')" 29
  has "--help: the park line names --branch" 'park --kind question\|blocked\|decision.*--branch'
}

# ==== R11 from the lead, and R13 in the night's own report =============================================================
from_lead() {
  local L="lead ($M)" lg
  lg=$(cat "$STUB_DIR/lead.log" 2>/dev/null)
  out=$lg; has "$L: park --branch wip/x-t2 exits 0" '^park-branch-exit=0$'
  eq "$L: T2's parked.branch" "$(task_field T2 '.parked.branch // "none"')" wip/x-t2
  local got; got=$(task_field T2 '.parked.repo // "none"')
  if [[ "$got" =~ $REPO_A ]]; then ok; else out="got: $got"; bad "$L: T2's parked.repo is /$REPO_A/"; fi
  eq "$L: T2's kind" "$(task_field T2 .parked.kind)" question
  REP=$(cat "$HWD/report-$ID.md" 2>&1)
  unfinished "$L, the night's report" T2 wip/x-t2 2 "$NAME_A"
}

# ==== Pinned: no wip branch ===========================================================================================
pinned() {
  local L="pinned ($M)"
  back; edit_run '.tasks |= map(if .parked then .parked |= del(.branch, .repo) else . end)'
  report "$L"
  no_line "$L: no Unfinished work line" 'Unfinished work' "$REP"
  out=$(entry T2)
  has "$L: T2's entry" '^- \*\*Parked because:\*\* '; has "$L: Waiting on" '^- \*\*Waiting on:\*\* '; has "$L: Blocks" '^- \*\*Blocks:\*\* T3$'
  out=$CLEAN
  has "$L: the cleanup deletes task/T1" 'branch -D( [^ ]+)* task/T1( |$)'
  hasnt "$L: and keeps nothing" '^# kept'
}

# ==== R11 by hand, R12 ================================================================================================
by_hand() {
  local P="$M" b c
  # A wip branch for T3, three commits ahead of the ship branch, in the first repo; no checkout moves.
  c=$(git -C "$R" rev-parse "$SHIP")
  for b in 1 2 3; do c=$(git -C "$R" commit-tree "$c^{tree}" -p "$c" -m "wip(T3): part $b"); done
  git -C "$R" branch -q wip/x-t3 "$c"
  eq "fixture ($P): wip/x-t3 is three commits ahead of $SHIP" "$(git -C "$R" rev-list --count "$SHIP..wip/x-t3")" 3
  # In one repo the night's decisions.md lives on the ship branch, so a brief is filed from there, as the lead does.
  [[ "$M" == workspace ]] || git -C "$ROOT" switch -q "$SHIP"
  parks "R11 ($P): question" wip/x-t3 "$REPO_A" --kind question --brief-file "$WORK/q.md" --branch wip/x-t3
  eq "R11 ($P): question: the kind" "$(task_field T3 .parked.kind)" question
  parks "R11 ($P): blocked" wip/x-t3 "$REPO_A" --kind blocked --command-file "$WORK/cmd.txt" --branch wip/x-t3
  eq "R11 ($P): blocked: the command" "$(task_field T3 '.parked.command | split("\n")[0]')" 'docker compose up -d db'
  parks "R11 ($P): decision" wip/x-t3 "$REPO_A" --kind decision --brief-file "$WORK/d.md" --branch wip/x-t3
  eq "R11 ($P): decision: the kind" "$(task_field T3 .parked.kind)" decision
  parks "R11 ($P): --branch first" wip/x-t3 "$REPO_A" --branch wip/x-t3 --kind blocked --command-file "$WORK/cmd.txt"
  # Without --branch, nothing is recorded, as before.
  back; hw task wipspec T3 park --kind blocked --command-file "$WORK/cmd.txt"; code "R11 ($P): no --branch: park exits 0" 0
  eq "R11 ($P): no --branch: no parked.branch" "$(task_field T3 '.parked.branch // "none"')" none

  refuses "R12 ($P): an empty value" --kind blocked --command-file "$WORK/cmd.txt" --branch ""
  refuses "R12 ($P): an empty value (question)" --kind question --brief-file "$WORK/q.md" --branch ""
  refuses "R12 ($P): bad..name" --kind blocked --command-file "$WORK/cmd.txt" --branch bad..name
  refuses "R12 ($P): -x" --kind blocked --command-file "$WORK/cmd.txt" --branch -x
  refuses "R12 ($P): in no repo of the run" --kind blocked --command-file "$WORK/cmd.txt" --branch wip/nowhere
  refuses "R12 ($P): the ship branch" --kind blocked --command-file "$WORK/cmd.txt" --branch "$SHIP"
  refuses "R12 ($P): the ship branch (question)" --kind question --brief-file "$WORK/q.md" --branch "$SHIP"
  refuses "R12 ($P): the run's base" --kind blocked --command-file "$WORK/cmd.txt" --branch "$(rjq -r .base)"
  refuses "R12 ($P): the decision kind too" --kind decision --brief-file "$WORK/d.md" --branch "$(rjq -r .base)"
  if [[ "$M" == workspace ]]; then
    eq "fixture ($P): src/pkgb has master, not main" "$(git -C "$ROOT/src/pkgb" branch --format='%(refname:short)' | paste -sd' ')" master
    eq "fixture ($P): the run's base is main" "$(rjq -r .base)" main
    refuses "R12 ($P): src/pkgb's base" --kind blocked --command-file "$WORK/cmd.txt" --branch master
    git -C "$ROOT/src/pkgb" branch -q wip/x-pkgb
    parks "R12 ($P): a branch only src/pkgb has" wip/x-pkgb '^(src/)?pkgb$' --kind blocked --command-file "$WORK/cmd.txt" --branch wip/x-pkgb
  fi
  [[ "$M" == workspace ]] || git -C "$ROOT" switch -q main
}

# ==== R13 by hand ======================================================================================================
r13() {
  local P="$M" repo_a
  repo_a=$(task_field T2 '.parked.repo // empty'); [[ -n "$repo_a" ]] || repo_a=$DEF_A
  back; set_parked T2 wip/x-t2 "$repo_a"
  report "R13 ($P)"
  unfinished "R13 ($P)" T2 wip/x-t2 "$(git -C "$R" rev-list --count "$SHIP..wip/x-t2")" "$NAME_A"
  if [[ "$M" == workspace ]]; then
    eq "fixture ($P): src/pkgb has no $SHIP" "$(git -C "$ROOT/src/pkgb" rev-parse --verify -q "refs/heads/$SHIP")" ""
    back; set_parked T2 wip/x-t2 "$repo_a"; set_parked T3 wip/x-pkgb "${repo_a/pkga/pkgb}"
    report "R13 ($P), no ship branch in pkgb"
    unfinished "R13 ($P), no ship branch in pkgb" T3 wip/x-pkgb "?" pkgb
    unfinished "R13 ($P), and T2's still counts" T2 wip/x-t2 2 "$NAME_A"
    # The same, parked for real.
    back; hw task wipspec T3 park --kind blocked --command-file "$WORK/cmd.txt" --branch wip/x-pkgb; code "R13 ($P): park wip/x-pkgb" 0
    report "R13 ($P), parked for real"
    unfinished "R13 ($P), parked for real" T3 wip/x-pkgb "?" pkgb
  fi
}

# ==== R14 =============================================================================================================
cleanup_keeps() {  # cleanup_keeps <label>: the cleanup leaves wip/x-t3h and its worktree, and says why
  local L=$1
  out=$CLEAN
  has "$L: there's a cleanup step" '^### Clean up merged worktree branches$'
  has "$L: task/T1 is still deleted" 'branch -D( [^ ]+)* task/T1( |$)'
  hasnt "$L: no branch -D names wip/x-t3h" 'branch -D( [^ ]+)* wip/x-t3h( |$)'
  hasnt "$L: no worktree remove of agent-T3" 'worktree remove.*agent-T3'
  local kept; kept=$(grep -E '^# kept' <<<"$CLEAN" | grep -F 'wip/x-t3h' | grep -iE 'unfinished work')
  if [[ -n "$kept" ]]; then ok; else bad "$L: a '# kept' line names wip/x-t3h as a parked task's unfinished work"; fi
}
r14() {
  local P="$M" repo_a
  repo_a=$(task_field T2 '.parked.repo // empty'); [[ -n "$repo_a" ]] || repo_a=$DEF_A
  git -C "$R" worktree add -q "$R/.claude/worktrees/agent-T3" -b wip/x-t3h "$SHIP"
  eq "fixture ($P): $SHIP holds wip/x-t3h" "$(git -C "$R" merge-base --is-ancestor wip/x-t3h "$SHIP" && echo yes)" yes

  # Neighbour first: nothing parked names it, so it goes, as 0.8.3 does.
  back; report "R14 neighbour ($P)"
  out=$CLEAN
  has "R14 neighbour ($P): the worktree is removed" 'worktree remove (--force )?\.claude/worktrees/agent-T3$'
  has "R14 neighbour ($P): and its branch deleted" 'branch -D( [^ ]+)* wip/x-t3h( |$)'

  back; set_parked T3 wip/x-t3h "$repo_a"
  report "R14 ($P)"
  cleanup_keeps "R14 ($P)"
  unfinished "R14 ($P)" T3 wip/x-t3h 0 "$NAME_A"

  back; hw task wipspec T3 park --kind blocked --command-file "$WORK/cmd.txt" --branch wip/x-t3h; code "R14 ($P): park wip/x-t3h" 0
  report "R14 ($P), parked for real"
  cleanup_keeps "R14 ($P), parked for real"
  # Once the task is done, the protection ends (task_done sets .parked = null).
  back; edit_run '.tasks |= map(if .id == "T3" then .status = "done" | .parked = null else . end)'
  report "R14 ($P), the task done"
  out=$CLEAN; has "R14 ($P), the task done: the worktree goes again" 'worktree remove (--force )?\.claude/worktrees/agent-T3$'
}

suite() {  # suite <mock> <make function>
  M=$1
  "$2"; night
  from_lead
  pinned
  by_hand
  r13
  r14
}
help_case
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
REPO_A='^\.$' NAME_A="" DEF_A=.
suite web make_web
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
REPO_A='^(src/)?pkga$' NAME_A=pkga DEF_A=src/pkga
suite workspace make_workspace

cd "$CORE" || exit 2
finish
