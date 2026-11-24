#!/usr/bin/env bash
# A stand-in for `claude` that plays a Hawthorne lead with the commands a real one runs. Each task's goal names its
# scenario, and in a workspace the repo it works in ("... in pkga"). It proves the machinery, not a model.
# In a Moab stage it also reads the journal first, records lessons and exit criteria, and can wait mid-task.
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then  # the login: STUB_LOGIN_EXPIRES (epoch), or no expiry known
  # The real CLI, run under timeout from a terminal, stops on SIGTTIN and gives no answer. Callers must give it no stdin.
  if [[ -e /proc/self/fd/0 && "$(readlink /proc/self/fd/0)" != /dev/null ]]; then
    echo "auth status: stdin isn't /dev/null; the real claude would hang on a terminal" >> "${STUB_LOG:-/dev/null}"; exit 1
  fi
  if [[ -n "${STUB_LOGIN_EXPIRES:-}" ]]; then
    jq -cn --argjson e "$STUB_LOGIN_EXPIRES" '{loggedIn: true, authMethod: "stub", loginExpiresAt: ($e | todate)}'
  else jq -cn '{loggedIn: true, authMethod: "stub"}'; fi
  exit 0
fi
printf '%s\n' "$*" >> "$STUB_LOG"
result() { jq -cn --arg c "${STUB_COST:-0.01}" '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: ($c | tonumber), is_error: false, permission_denials: []}'; }
if [[ "$*" == *"one-command check"* ]]; then  # the sandbox probe: it ran outside the sandbox
  jq -cn '{type: "assistant", message: {content: [{type: "tool_use", id: "t1", name: "Bash", input: {command: "docker compose ps"}}]}}'
  jq -cn '{type: "user", message: {content: [{type: "tool_result", tool_use_id: "t1", is_error: false, content: "NAME"}]}}'
  result; exit 0
fi
CORE_HOME=$(cd "$(dirname "$(command -v kit-info)")/.." && pwd)
VC=$(kit-info get VERIFY_CMD); FAST=$(kit-info get VERIFY_FAST_MODE)
MULTI=0; [[ "$(kit-info get WORKSPACE_MODE)" == multi-repo-workspace ]] && MULTI=1
ROOT=$PWD
vline() { "$VC" "$FAST" | tail -n1; }
repo_of() {  # the repo a goal names, or . in a one-repo kit
  if (( MULTI )); then echo "src/$(sed -nE 's/.* in ([a-z0-9]+)$/\1/p' <<<"$1")"; else echo .; fi
}
brief() {  # brief <file> <question> <blocks> <reversible>
  cat > "$1" <<EOF
### D-?: $2   [blocks: $3]  [reversible: $4]
**Why it matters now:** the task can't finish without this, and a wrong guess means rework.
**Context:** requirements.md R1 leaves it open. Guess: either works.
**Options:**
  A. The simple way — small, one file.
  B. The other way — larger, rules nothing out.
**Recommendation:** A because it's smaller. Confidence: medium.
  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.
**Timeline impact:** none.
EOF
}
guard() {  # guard <command> <cwd>: what the run guard says, as its exit code
  jq -cn --arg c "$1" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | "$CORE_HOME/hooks/hawthorne-guard.sh" 2>>"$STUB_LOG"
  echo "guard-exit=$?" >> "$STUB_LOG"
}
CAMPAIGN=""; STAGE=""
if [[ -f .agent/hawthorne/current ]]; then
  rj=".agent/hawthorne/run-$(cat .agent/hawthorne/current).json"
  CAMPAIGN=$(jq -r '.campaign.name // ""' "$rj"); STAGE=$(jq -r '.campaign.stage // ""' "$rj")
fi
if [[ -n "$CAMPAIGN" ]]; then  # a campaign stage reads its journal before the first task
  moab journal "$CAMPAIGN" > "$STUB_DIR/journal-read.txt" 2>&1; echo "journal-read=$? $(wc -l < "$STUB_DIR/journal-read.txt")" >> "$STUB_LOG"
fi
loops=0
while :; do
  loops=$((loops + 1)); (( loops < 60 )) || { echo "stub: too many loops" >> "$STUB_LOG"; exit 9; }
  n=$(hawthorne next); action=$(jq -r .action <<<"$n")
  [[ "$action" == stop ]] && break
  s=$(jq -r .spec <<<"$n"); ship=$(jq -r .ship <<<"$n")
  if [[ "$action" == spec ]]; then
    v=$(vline)
    if [[ -f "$STUB_DIR/followup" ]]; then  # the review leaves a question that blocks nothing
      brief "$STUB_DIR/f.md" "Should $s reject extra arguments?" "none (follow-up only)" yes
      kit-status decision add "$s" --file "$STUB_DIR/f.md" --by reviewer >> "$STUB_LOG" 2>&1; rm -f "$STUB_DIR/followup"
    fi
    if [[ $(jq -r .complete <<<"$n") == true && -f "$STUB_DIR/evidence" ]]; then
      mkdir -p .agent/evidence; printf 'READY: every requirement has a passing test.\n' > ".agent/evidence/$s.md"
      hawthorne spec "$s" "done" --verify-line "$v" --evidence ".agent/evidence/$s.md" >/dev/null
    elif [[ $(jq -r .complete <<<"$n") == true ]]; then hawthorne spec "$s" "done" --verify-line "$v" >/dev/null
    else hawthorne spec "$s" "done" --verify-line "$v" --partial >/dev/null; fi
    continue
  fi
  t=$(jq -r .task <<<"$n"); goal=$(jq -r .goal <<<"$n"); R=$(repo_of "$goal")
  from=$(jq -r '.from // "main"' <<<"$n")
  git -C "$R" rev-parse --verify -q "refs/heads/$ship" >/dev/null || git -C "$R" switch -qc "$ship" "$from"
  git -C "$R" switch -q "$ship"
  hawthorne task "$s" "$t" start >/dev/null
  done_task() {
    if [[ -f "$STUB_DIR/worktree" ]]; then  # a test-writer in its own worktree, leaving a question file git doesn't track
      local w=".claude/worktrees/agent-$t"
      git -C "$R" worktree add -q "$w" -b "worktree-agent-$t" "$ship"
      echo "$t" > "$R/$w/test-$t.txt"; git -C "$R/$w" add "test-$t.txt"; git -C "$R/$w" commit -qm "test($t): tests first"
      echo "a draft brief" > "$R/$w/questions-$t.md"
      git -C "$R" merge -q --no-ff --no-edit "worktree-agent-$t"
    fi
    git -C "$R" switch -qC "task/$t" "$ship"; echo "$t" > "$R/src-$t.txt"; git -C "$R" add "src-$t.txt"; git -C "$R" commit -qm "feat($t): the work"
    git -C "$R" switch -q "$ship"; git -C "$R" merge -q --no-ff --no-edit "task/$t"
    hawthorne task "$s" "$t" "done" --branch "task/$t" --verify-line "$(vline)" >> "$STUB_LOG" 2>&1 || echo "done failed: $t" >> "$STUB_LOG"
  }
  case "$goal" in
    *in-rules*)
      brief "$STUB_DIR/b.md" "Which file layout should $t use?" "$t" yes
      printf 'Option: A\nWhy: the smallest change inside the spec\nReverse: move the file back\nCost: ten minutes\n' > "$STUB_DIR/a.md"
      hawthorne decide "$s" --brief-file "$STUB_DIR/b.md" --answer-file "$STUB_DIR/a.md" --risk low --task "$t" >> "$STUB_LOG" 2>&1 || echo "decide failed" >> "$STUB_LOG"
      done_task ;;
    *out-of-rules*)
      brief "$STUB_DIR/b.md" "Should $t change the database schema?" "$t" no
      printf 'Option: A\nWhy: guess\nReverse: unknown\nCost: unknown\n' > "$STUB_DIR/a.md"
      hawthorne decide "$s" --brief-file "$STUB_DIR/b.md" --answer-file "$STUB_DIR/a.md" --risk low --task "$t" >/dev/null 2>&1; echo "decide-exit=$?" >> "$STUB_LOG"
      hawthorne task "$s" "$t" park --kind question --brief-file "$STUB_DIR/b.md" >/dev/null ;;
    *always-fails*)
      hawthorne task "$s" "$t" fail --log ".agent/logs/$t.log" >> "$STUB_LOG" 2>&1 ;;
    *blocked*)
      cat "$STUB_DIR/blocked-cmd" > "$STUB_DIR/cmd.txt"
      guard "$(cat "$STUB_DIR/cmd.txt")" "$ROOT/$R"
      hawthorne task "$s" "$t" park --kind blocked --command-file "$STUB_DIR/cmd.txt" >/dev/null ;;
    *go-signal*)  # waits until the test says go, or the run is told to stop (the task stays in progress)
      while [[ ! -f "$STUB_DIR/go" && ! -f .agent/hawthorne/stop ]]; do sleep 0.1; done
      [[ -f "$STUB_DIR/go" ]] && done_task ;;
    *lesson*)
      moab journal "$CAMPAIGN" add lesson --text "$t: the fixture loader needs a warm cache; later stages should seed it first" >> "$STUB_LOG" 2>&1
      done_task ;;
    *) done_task ;;
  esac
done
if [[ -n "$CAMPAIGN" && ! -f .agent/hawthorne/stop ]]; then  # every exit criterion, checked as the stage ends
  r=pass; [[ -f "$STUB_DIR/exit-fail" ]] && r=fail
  moab exit "$CAMPAIGN" "$STAGE" all "$r" --note "checked by the stub" >> "$STUB_LOG" 2>&1 || echo "exit-record failed" >> "$STUB_LOG"
fi
if [[ -f "$STUB_DIR/stay" ]]; then :  # a lead that leaves the checkout on its ship branch: the supervisor moves it back
elif (( MULTI )); then for r in src/*/; do [[ -d "$r.git" ]] && git -C "$r" switch -q main 2>/dev/null; done
else git switch -q main 2>/dev/null; fi  # the lead leaves the checkout on the base
result
