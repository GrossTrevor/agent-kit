#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# The adapter contract, end to end, on two mock kits: mocks/web (one npm-workspaces repo) and mocks/workspace (git
# repos under src/, a stand-in build and a credential that expires). For each: the keys it sets, health, credentials,
# the forbidden list (the core's and the kit's), and a short Hawthorne run with a stub lead that hits every outcome:
# decided, parked, retry limit, blocked and done. Synthetic data only. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"; chmod +x "$WORK/bin/claude"
printf '#!/usr/bin/env bash\ncat >> "%s/notify.log"; echo >> "%s/notify.log"\n' "$WORK" "$WORK" > "$WORK/bin/notify"
printf '#!/usr/bin/env bash\necho "NAME   IMAGE   STATUS"\n' > "$WORK/bin/docker"
# The two kits' verify commands. mock-verify plays a web kit's; ws-verify runs each repo's build.sh.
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
{"permissions": {"ask": ["Bash(git commit *)", "Bash(git push *)"], "deny": ["Bash(rm -rf *)"]},
 "sandbox": {"enabled": true, "excludedCommands": ["docker compose *"]}}
EOF
hw() { run hawthorne "$@"; }
j() { jq -r "$1" "$ROOT/.agent/hawthorne/run-$(cat "$ROOT/.agent/hawthorne/current").json"; }
wait_finished() {
  local i; for (( i = 0; i < 900; i++ )); do [[ ! -f "$ROOT/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$STUB_LOG"); bad "the run never finished"; return 1
}
spec() {  # spec <specs dir> <slug> <rows on stdin: id|deps|goal>: requirements and a plan, tracked and approved
  local dir=$1 slug=$2 id deps goal; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  cat > "$WORK/rows"
  { printf '# Plan\n\n## Tasks\n'
    # shellcheck disable=SC2016  # the backticks are markdown
    while IFS='|' read -r id deps goal; do printf '### %s\n- `goal`: %s\n- `verify`: `%s`\n\n' "$id" "$goal" "$VCMD"; done < "$WORK/rows"
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    while IFS='|' read -r id deps goal; do printf '| %s | S | %s | - | %s |\n' "$id" "${deps:--}" "$goal"; done < "$WORK/rows"
  } > "$dir/$slug/plan.md"
  kit-status init "$slug" >/dev/null; kit-status sync "$slug" >/dev/null; kit-status set "$slug" phase approved >/dev/null
}
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n## Stop conditions\nThe usual.\n' > "$WORK/deleg.md"
remote_for() { git init -q --bare "$1.remote.git"; git -C "$1" remote add origin "$1.remote.git"; git -C "$1" push -q origin main; git -C "$1" fetch -q origin; }

# ================================================================================================================
# mocks/web: one repo, npm workspaces
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit packages/ui apps/site
printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '{"name":"root","private":true,"workspaces":["packages/*","apps/*"],"scripts":{"test":"node --test"}}\n' > package.json
printf '{"lockfileVersion":3}\n' > package-lock.json
printf '{"name":"ui"}\n' > packages/ui/package.json; printf '{"name":"site"}\n' > apps/site/package.json
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
git add -A; git commit -qm "workspaces"; remote_for "$ROOT"

# ---- keys and defaults
run kit-info; has "kit-info names the kit" '^# mock-web-kit 1\.2\.3'
has "a key the kit set" '^VERIFY_CMD +adapter +mock-verify'; has "a default it left" '^VERIFY_FAST_MODE +default +fast'
has "a {{KEY}} default follows the kit's value" '^VERIFY_BIN +default +mock-verify'
has "REPO_CONFIG's list is the kit's" '^REPO_CONFIG +adapter +\.kit/mock\.conf  ·  \.agent/mock\.local\.conf'
has "REQUIRED_TOOLS adds to the core's" '^REQUIRED_TOOLS +adapter +git jq claude  ·  node'
has "@KIT@ is the directory holding kit/" "^GUARD_HOOK +adapter +$CORE/tests/mocks/web/kit/guard\.sh"
has "a function the kit defines" '^kit_health\(\) +adapter +defined'; has "and one it doesn't" '^kit_credentials_ok_for\(\) +- +not defined'
run kit-info get SKILL_STATUS; eq "get prints one value" "$out" mw-status
run kit-info root; eq "root is the repo" "$out" "$ROOT"

# ---- health and credentials
run kit-info health; code "health passes on a clean base" 0
has "the adapter" '^PASS adapter '; has "the tools" '^PASS tool node'; has "the base" '^PASS base webrepo: main exists'
has "verify on the base" '^PASS verify on the base: VERIFY fast: PASS'; has "the kit's own check" '^PASS workspaces package\.json found'
MOCK_HEALTH_FAIL="the mock says no" run kit-info health; code "a kit FAIL fails health" 1; has "and is passed through" '^FAIL mock the mock says no'
MOCK_HEALTH_JUNK=1 run kit-info health; has "a line in another shape is a WARN" '^WARN kit_health not PASS/WARN/FAIL'
echo stray > stray.txt; run kit-info health --no-verify; code "a dirty tree fails" 1; has "and says which" '^FAIL tree webrepo: not clean'; rm -f stray.txt
run kit-info credentials 8; code "KIT_CREDENTIALS=none: OK" 0; has "and says why" 'declares no credentials of its own'
mkdir -p "$WORK/nocred/kit"; cp "$CORE/tests/mocks/web/kit/"* "$WORK/nocred/kit/"; sed -i '/^KIT_CREDENTIALS=/d' "$WORK/nocred/kit/adapter.conf"
KIT_ADAPTER="$WORK/nocred/kit/adapter.conf" run kit-info credentials 8; code "no check and no statement: UNKNOWN, exit 3" 3; has "never a guess" '^UNKNOWN'

# ---- the forbidden list: the core's always, the kit's added
run kit-info forbidden; code "forbidden lists cleanly" 0
has "the core's push rule" '^core	pushing	'; has "the kit's own entry" '^kit	skipping the mock gate	MOCK_SKIP_GATE'
spec docs/specs nightly <<'EOF'
T1||in-rules decision
T2||out-of-rules question
T3||always-fails its tests
T4||blocked command
T5|T1|succeeds normally
EOF
git add -A docs; git commit -qm "spec nightly"
printf 'MOCK_SKIP_GATE=1 npm test' > "$STUB_DIR/blocked-cmd"
hw preflight nightly; code "preflight passes" 0; has "with the kit's verify" 'ok    VERIFY fast: PASS'
hw init nightly --budget 1h --retries 3 --delegation-file "$WORK/deleg.md"; code "init" 0; has "five tasks" '5 tasks'
eq "the ship branch uses the kit's prefix" "$(j '.specs[0].ship')" "ship/nightly"
hw dry-run; code "dry run" 0
has "the kit's verify is a rule" 'mock-verify fast +sandboxed'; has "a fixed kit candidate" 'mock-metrics log x'
has "the kit's function adds npm ci" 'npm ci +sandboxed'; has "and the test script" 'npm test +sandboxed'
hw overlay --add 'git push origin main'; code "a core-forbidden rule is refused" 2; has "and says why" 'a run never does this: pushing'
hw overlay --add 'mockdeploy --prod'; code "a rule the kit's guard blocks is refused" 2; has "and says so" "the kit's guard blocks it"
hw overlay --add 'gh pr create'; code "opening a PR is refused" 2
hw overlay --add 'touch .kit/x'; code "a protected path is refused" 2; has "with the kit's paths in the core rule" "protected files"
# A kit can only add. One that tries to take something away gets the core's list anyway; a broken one fails closed.
tamper() {  # tamper <name> <adapter lines...>: a copy of the mock kit with these lines added; sets T_ADAPTER
  local d="$WORK/$1"; shift; mkdir -p "$d/kit"; cp "$CORE/tests/mocks/web/kit/"* "$d/kit/"
  printf '%s\n' "$@" >> "$d/kit/adapter.conf"; T_ADAPTER="$d/kit/adapter.conf"
}
tamper unwind 'OVERLAY_FORBIDDEN=pushing|re:^$' 'PROTECTED_PATHS=' 'WEAKENED_ENV='
KIT_ADAPTER=$T_ADAPTER run hawthorne overlay --add 'git push origin main'; code "a kit can't unforbid pushing" 2; has "the core's label" 'pushing'
KIT_ADAPTER=$T_ADAPTER run hawthorne overlay --add 'touch .agent/hawthorne/x'; code "nor free the run's controls" 2
tamper broken 'OVERLAY_FORBIDDEN=a broken pattern|re:(unclosed'
KIT_ADAPTER=$T_ADAPTER run kit-info forbidden; code "a broken pattern fails kit-info forbidden" 1; has "naming it" '^BROKEN	a broken pattern'
KIT_ADAPTER=$T_ADAPTER run hawthorne overlay --add 'npm run lint'; code "and refuses every rule" 2; has "saying why" "isn't a valid pattern"
KIT_ADAPTER=$T_ADAPTER run kit-info health --no-verify; has "health FAILs it" "^FAIL adapter OVERLAY_FORBIDDEN 'a broken pattern'"
tamper noexec; chmod -x "$WORK/noexec/kit/guard.sh"; sed -i "s|^GUARD_HOOK=.*|GUARD_HOOK=$WORK/noexec/kit/guard.sh|" "$T_ADAPTER"
KIT_ADAPTER=$T_ADAPTER run hawthorne overlay --add 'npm run lint'; code "a guard that can't run passes nothing" 2; has "and says so" "can't be run"
KIT_ADAPTER=$T_ADAPTER run kit-info health --no-verify; has "health FAILs it" '^FAIL adapter GUARD_HOOK'
hw overlay; code "the overlay is written" 0; has "with the kit's candidates" 'Bash\(npm ci\)'
run jq -r '.hooks.PreToolUse[0].hooks[0].command' .agent/hawthorne/settings.json; eq "the run guard is the core's" "$out" "$CORE/hooks/hawthorne-guard.sh"
hw approve; code "approve" 0
MOCK_SKIP_GATE=1 run hawthorne start; code "a weakened gate refuses to start" 2; has "naming it" 'MOCK_SKIP_GATE is set, which switches off the mock gate'
touch .agent/allow-test-edits; hw start; code "a weakening file refuses to start" 2; has "naming it" 'allow-test-edits exists, which unlocks existing tests'; rm .agent/allow-test-edits
CLAUDECODE=1 run hawthorne start; code "an agent can't start it" 2
hw start; code "start" 0; wait_finished
eq "T1 decided and done" "$(j '.tasks[] | select(.id == "T1") | .status')" "done"
eq "T2 parked as a question" "$(j '.tasks[] | select(.id == "T2") | .parked.kind')" question
eq "T3 parked at the retry limit" "$(j '.tasks[] | select(.id == "T3") | "\(.parked.kind) \(.attempts)"')" "retries 3"
eq "T4 parked as blocked" "$(j '.tasks[] | select(.id == "T4") | .parked.kind')" blocked
eq "T5 done" "$(j '.tasks[] | select(.id == "T5") | .status')" "done"
eq "one decision made" "$(j '.decisions | length')" 1
out=$(cat "$STUB_LOG"); has "the out-of-rules decide exited 3" 'decide-exit=3'; has "the core guard blocked the kit's forbidden command" 'skipping the mock gate'
has "the guard exit was 2" 'guard-exit=2'
run hawthorne report
has "the morning actions are the kit's template" 'gh pr create --base main --head ship/nightly --title "nightly" --fill'
has "followed by the core's marks" 'kit-status mark nightly pr-open'
has "the report has what needs the user" '## Needs you'
has "the blocked command is in the report" 'MOCK_SKIP_GATE=1 npm test'
hasnt "a parked task's question isn't listed twice" '### Questions waiting on you'
run git ls-remote "$ROOT.remote.git"; hasnt "nothing was pushed" 'ship/|task/'
run cat "$WORK/notify.log"; has "the notifier got counts" '"message":"hawthorne: [0-9]+/5 tasks done'

# ---- the gate: -q commits, and `cd <worktree> && <one command>` from a subagent, judged where it runs
gate() { jq -cn --arg c "$1" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | "$CORE/hooks/hawthorne-gate.sh"; }
cmdg() { jq -cn --arg c "$1" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | "$CORE/hooks/hawthorne-guard.sh" 2>&1; echo "exit=$?"; }
git worktree add -q .claude/worktrees/wt -b task/wt ship/nightly; WT="$ROOT/.claude/worktrees/wt"
run jq -r '.permissions.allow[]' .agent/hawthorne/settings.json; has "the overlay has the -q commit" '^Bash\(git commit -q -m \*\)$'; has "and -q -F" '^Bash\(git commit -q -F \*\)$'
run gate "git commit -q -m 'feat(T9): x'" "$WT"; has "a -q commit is approved" '"behavior":"allow"'
run gate "cd .claude/worktrees/wt && git commit -m 'feat(T9): x'" "$ROOT"; has "cd into a worktree, then commit: approved" '"behavior":"allow"'
run gate "cd '$WT'; git commit -q -F .agent/tmp/msg.txt" "$ROOT"; has "with ; and a quoted path too" '"behavior":"allow"'
run gate "cd /tmp && git commit -m x" "$ROOT"; has "a cd out of the checkout is denied" "leaves the run's checkout"
run gate "cd $WT && git add x && git add y" "$WT"; has "two commands after the cd are still two" 'Only one plain command'
run gate "cd .claude/worktrees/wt && git push origin task/wt" "$ROOT"; has "a push after a cd is still a push" 'never does this: pushing'
run gate "cd $ROOT && git commit -m x" "$WT"; has "a cd onto the base checkout can't commit there" 'changing the base branch \(main\)'
run cmdg "cd $ROOT && git commit -m x" "$WT"; has "nor past the guard" 'exit=2'
run cmdg "cd .claude/worktrees/wt && git commit -m x" "$ROOT"; has "but a worktree commit passes the guard" 'exit=0'
grep -q "cd .claude/worktrees/wt && git commit" .agent/hawthorne/gate.log && ok || bad "the gate log keeps the command as it was run"
git worktree remove --force .claude/worktrees/wt; git branch -qD task/wt

# ---- a repo with no remote: a local review, the night's worktrees cleaned up, the checkout back on the base
ROOT="$WORK/localrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '{"name":"root","private":true,"scripts":{"test":"node --test"}}\n' > package.json; printf '{"lockfileVersion":3}\n' > package-lock.json
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
git add -A; git commit -qm "local only"
printf 'T1||succeeds normally\n' | spec docs/specs tidy
git add -A docs; git commit -qm "spec tidy"
touch "$STUB_DIR/worktree" "$STUB_DIR/stay" "$STUB_DIR/evidence" "$STUB_DIR/followup"
hw preflight tidy; code "preflight passes without a remote" 0
hw init tidy --budget 1h --delegation-file "$WORK/deleg.md"; code "init tidy" 0; hw dry-run; hw overlay; code "overlay tidy" 0; hw approve; code "approve tidy" 0
hw start; code "start" 0; wait_finished
rm -f "$STUB_DIR/worktree" "$STUB_DIR/stay" "$STUB_DIR/evidence" "$STUB_DIR/followup"
eq "the checkout is back on the base" "$(git symbolic-ref --short HEAD)" main
eq "and the run says so" "$(j '.safety.checkout[0] | "\(.from) \(.to)"')" "ship/tidy main"
run kit-status tidy --line; has "the spec is ready to hand off, not 'integrate, then review'" 'hand-off ready'
run hawthorne report
has "a local review" 'git diff main\.\.\.ship/tidy'; has "and a local merge" 'git switch main && git merge --no-ff --no-edit ship/tidy'
hasnt "no push" 'git push'; hasnt "no PR" 'gh pr create|pr-open'
has "the merge mark stays" 'kit-status mark tidy merged'
has "the worktree goes first, by force, naming the file git doesn't have" "# \.claude/worktrees/agent-T1 holds files git doesn't have \(questions-T1\.md\)"
has "then removed" 'git worktree remove --force \.claude/worktrees/agent-T1'
has "then the branches, the worktree's too" 'git worktree prune && git branch -D task/T1 worktree-agent-T1'
has "the follow-up question is shown" '### Questions waiting on you'; has "with its id" 'tidy D-1: Should tidy reject extra arguments\?'
hasnt "so it isn't 'Nothing is parked'" 'Nothing is parked'
has "the checkout line" 'back on .main., from .ship/tidy.'
# The cleanup the report gives works as written.
bash -c "$(awk '/^### Clean up/ {on = 1; next} on && /^```bash/ {c = 1; next} c && /^```/ {exit} c' <<<"$out" | grep -v '^#')"; code "the cleanup runs" 0
eq "no worktree left" "$(git worktree list | wc -l)" 1
eq "no task branch left" "$(git branch --list 'task/*' 'worktree-agent-*' | wc -l)" 0
ROOT="$WORK/webrepo"; cd "$ROOT" || exit 2

# ================================================================================================================
# mocks/workspace: several repos under src/, its own build, a credential that expires
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"
  printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add -A; git -C "src/$p" commit -qm build; remote_for "$ROOT/src/$p"
done
mkdir -p src/notarepo
export MOCK_NOW=1900000000; echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential

run kit-info; has "the workspace kit" '^# mock-workspace-kit 0\.9\.0'; has "its mode" '^WORKSPACE_MODE +adapter +multi-repo-workspace'
run kit-info root; eq "root is the workspace, from inside a repo too" "$(cd src/pkga && kit-info root)" "$ROOT"
run kit-info repos; has "both repos" 'src/pkga$'; has "the second" 'src/pkgb$'; hasnt "not a plain directory" 'notarepo'
run kit-info health; code "health passes" 0; has "per repo" '^PASS base src/pkga: main exists'; has "and the other" '^PASS tree src/pkgb: clean'
has "verify ran the build" "^PASS verify on the base: ws-verify quick: OK \(2 repos\)"; has "the kit's check" '^PASS builds 2 repos have a build.sh'
run kit-info credentials 8; code "credentials last 8h: OK" 0; has "says so" '^OK '
run kit-info credentials 12; code "not 12h: EXPIRED" 1; has "with the kit's reason" '^EXPIRED .*under the 12h asked for'
run kit-info health --hours 12 --no-verify; code "health with --hours fails" 1; has "on credentials" '^FAIL credentials'
run kit-info forbidden
has "the kit's cmd: entry" '^kit	publishing a workspace release	'; has "the kit's re: entry" '^kit	touching the shared cache	/var/cache/wsshared'
has "the core's list is all there" '^core	deploying	'

spec specs ws1 <<'EOF'
T1||in-rules decision in pkga
T2||out-of-rules question in pkgb
T3||always-fails its build in pkga
T4||blocked command in pkgb
T5|T1|succeeds normally in pkgb
EOF
printf 'wsctl release --all' > "$STUB_DIR/blocked-cmd"
hw preflight ws1; code "preflight passes" 0; has "each repo on its base" 'ok    src/pkga: on the base branch'; has "the kit's verify" 'ok    ws-verify quick: OK'
git -C src/pkgb switch -qc side; hw preflight ws1; code "a repo off its base fails" 1; has "naming it" 'src/pkgb: on side, not main'; git -C src/pkgb switch -q main
hw preflight ws1; hw init ws1 --budget 1h --retries 3 --delegation-file "$WORK/deleg.md"; code "init" 0
eq "the ship branch uses the kit's prefix" "$(j '.specs[0].ship')" "feature/ws1"
hw dry-run; code "dry run" 0; has "the kit's verify" 'ws-verify quick +sandboxed'
hw overlay --add 'wsctl release now'; code "the kit's own forbidden command is refused" 2; has "with its label" 'publishing a workspace release'
hw overlay --add 'git push origin main'; code "and the core's" 2
hw overlay --add 'touch .wskit/x'; code "the kit's protected path" 2
hw overlay; code "overlay" 0; hw approve; code "approve" 0
WS_SKIP_CHECKS=1 run hawthorne start; code "a weakened check refuses to start" 2
hw start; code "start" 0; wait_finished
eq "T1 done" "$(j '.tasks[] | select(.id == "T1") | .status')" "done"
eq "T2 parked as a question" "$(j '.tasks[] | select(.id == "T2") | .parked.kind')" question
eq "T3 at the retry limit" "$(j '.tasks[] | select(.id == "T3") | "\(.parked.kind) \(.attempts)"')" "retries 3"
eq "T4 blocked" "$(j '.tasks[] | select(.id == "T4") | .parked.kind')" blocked
eq "T5 done in the other repo" "$(j '.tasks[] | select(.id == "T5") | .status')" "done"
out=$(cat "$STUB_LOG"); has "the core guard refused the kit's command in a repo" 'a run never does this: publishing a workspace release'
eq "the base of each repo is recorded" "$(j '.base_sha' | cut -d' ' -f1 | paste -sd' ')" "src/pkga src/pkgb"
eq "safety: no base moved" "$(j '.safety.base_moved')" false
run hawthorne report
has "a review per repo, from the kit's template" 'wsctl review create --repo src/pkga --branch feature/ws1 --onto main'
has "and the other repo" 'wsctl review create --repo src/pkgb --branch feature/ws1'
has "each starts in its repo" "cd $ROOT/src/pkga"
has "cleanup names each repo" 'git -C src/pkga worktree prune && git -C src/pkga branch -D task/T1'
for p in pkga pkgb; do run git ls-remote "$ROOT/src/$p.remote.git"; hasnt "nothing pushed from $p" 'feature/|task/'; done
# The gate in a workspace: a push from inside a repo is denied, a plain allowed command is approved.
run gate "git push origin feature/ws1" "$ROOT/src/pkga"; has "the gate denies a push in a repo" '"behavior":"deny"'
run gate "git add src-x.txt" "$ROOT/src/pkga"; has "and approves an overlay rule" '"behavior":"allow"'
git -C src/pkga switch -q feature/ws1; run gate "git commit -m x" "$ROOT/src/pkga"; has "a commit on a ship branch is fine" '"behavior":"allow"'
git -C src/pkga switch -q main; run gate "git commit -m x" "$ROOT/src/pkga"; has "but not on that repo's base" 'changing the base branch \(main\)'
edit() { jq -cn --arg f "$1" --arg d "$2" '{tool_name: "Write", tool_input: {file_path: $f}, cwd: $d}' | "$CORE/hooks/hawthorne-guard.sh" 2>&1; echo "exit=$?"; }
run edit "$ROOT/.agent/hawthorne/settings.json" "$ROOT/src/pkga"; has "the run's controls can't be edited from a repo" 'exit=2'
run edit "$ROOT/.wskit/kit.conf" "$ROOT/src/pkga"; has "nor the kit's protected file" 'exit=2'
run edit "$ROOT/src/pkga/src-new.txt" "$ROOT/src/pkga"; has "a source file can" 'exit=0'
run cmdg "moab approve demo" "$ROOT/src/pkga"; has "the guard blocks the user's own Moab commands" 'exit=2'; has "naming the rule" "the user's own Moab commands"
run cmdg "moab journal demo add lesson --text x" "$ROOT/src/pkga"; has "but not the lead's" 'exit=0'
git -C src/pkga switch -q feature/ws1; run cmdg 'git commit -m "docs: how moab start works"' "$ROOT/src/pkga"; has "and a message naming one is fine" 'exit=0'

finish
