#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0.3.1 T8 (C-29; R11, R12, R29): a run's lead sessions know they're a run's, and can't ask.
# - A segment's session has HAWTHORNE_RUN set to the run id, even when the caller's environment has another value.
# - Its argv holds --disallowedTools=AskUserQuestion as ONE word: `--disallowedTools <tools...>` is variadic, so a
#   separate word before the prompt would take the prompt as a tool name. The prompt stays the last argument.
# - rules/CORE-RULES.md's "Unattended runs" section names HAWTHORNE_RUN, and keeps its place after "Decision briefs".
# - HAWTHORNE_RUN is a hint, never a boundary (design 5): no guard or hook reads it.
# A stub `claude` first on PATH records each call's argv (one argument a line) and environment. It doesn't use the
# shared tests/stub-claude.sh. Both mock kits: the segment runs under the kit's adapter. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
unset HAWTHORNE_RUN HAWTHORNE_NOW
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"

# ---- the stub lead: records, then ends the run at the next safe point
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
# --help lists every flag a run needs, so preflight passes before and after it checks for --disallowedTools.
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 ))
printf '%s\n' "$@" > "$STUB_DIR/call-$n.argv"
printf '%s\n' "$#" > "$STUB_DIR/call-$n.argc"
if [[ -n "${HAWTHORNE_RUN+set}" ]]; then printf 'set=%s\n' "$HAWTHORNE_RUN"; else printf 'unset\n'; fi > "$STUB_DIR/call-$n.env"
printf '%s\n' "$PWD" > "$STUB_DIR/call-$n.cwd"
last=${*: -1}
if [[ "$last" == *"one-command check"* ]]; then  # the sandbox probe, should this machine's settings call for one
  jq -cn '{type: "assistant", message: {content: [{type: "tool_use", id: "t1", name: "Bash", input: {command: "docker compose ps"}}]}}'
  jq -cn '{type: "user", message: {content: [{type: "tool_result", tool_use_id: "t1", is_error: false, content: "NAME"}]}}'
elif [[ "$last" == "/hawthorne "* && -d .agent/hawthorne ]]; then
  printf 'stopped\n' > .agent/hawthorne/stop  # one segment is all this test needs
fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '#!/usr/bin/env bash\ncat >> "%s/notify.log"; echo >> "%s/notify.log"\n' "$WORK" "$WORK" > "$WORK/bin/notify"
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
printf '{"permissions": {"ask": ["Bash(git push *)"], "deny": ["Bash(rm -rf *)"]}, "sandbox": {"enabled": true, "excludedCommands": ["docker compose *"]}}\n' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n## Stop conditions\nThe usual.\n' > "$WORK/deleg.md"

hw() { run hawthorne "$@"; }
run_id() { cat "$ROOT/.agent/hawthorne/current"; }
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$ROOT/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$ROOT"/.agent/hawthorne/supervise-*.log 2>/dev/null); bad "the run never finished"; return 1
}
spec() {  # spec <specs dir> <slug> <goal suffix>: one task, approved
  local dir=$1 slug=$2; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  # shellcheck disable=SC2016  # the backticks are markdown
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$3" "$VCMD" "$3" > "$dir/$slug/plan.md"
  kit-status init "$slug" >/dev/null; kit-status sync "$slug" >/dev/null; kit-status set "$slug" phase approved >/dev/null
}
remote_for() { git init -q --bare "$1.remote.git"; git -C "$1" remote add origin "$1.remote.git"; git -C "$1" push -q origin main; git -C "$1" fetch -q origin; }
segments() {  # the calls that were lead segments (prompt "/hawthorne run|resume <id>"), oldest first
  local f n
  for (( n = 1; ; n++ )); do
    f="$STUB_DIR/call-$n.argv"; [[ -f "$f" ]] || break
    [[ "$(tail -n 1 "$f")" == "/hawthorne "* ]] && echo "$n"
  done
}
check_segment() {  # check_segment <label> <call number> <wanted prompt> <run id>
  local lab=$1 n=$2 prompt=$3 id=$4 argv words
  argv=$(cat "$STUB_DIR/call-$n.argv"); words=$(cat "$STUB_DIR/call-$n.argc")
  eq "$lab: one argument a line (no argument holds a newline)" "$(wc -l <<<"$argv" | tr -d ' ')" "$words"
  eq "$lab: HAWTHORNE_RUN is the run id (R11)" "$(cat "$STUB_DIR/call-$n.env")" "set=$id"
  out=$argv
  has "$lab: argv holds --disallowedTools=AskUserQuestion as one word (R11)" '^--disallowedTools=AskUserQuestion$'
  hasnt "$lab: no bare --disallowedTools word, which would take the prompt as a tool name (R11)" '^--disallowedTools$'
  hasnt "$lab: AskUserQuestion is never a word of its own (R11)" '^AskUserQuestion$'
  eq "$lab: the prompt is still the last argument (R11)" "$(tail -n 1 <<<"$argv")" "$prompt"
  eq "$lab: and appears once" "$(grep -cxF -- "$prompt" <<<"$argv")" 1
  eq "$lab: the session runs in the main checkout" "$(cat "$STUB_DIR/call-$n.cwd")" "$ROOT"
}
drive() {  # drive <label>: start a run, then resume it with a stale HAWTHORNE_RUN in the caller's environment
  local lab=$1 id segs first second
  hw start; code "$lab: start" 0; wait_finished
  id=$(run_id)
  segs=$(segments); first=$(head -n 1 <<<"$segs")
  if [[ -n "$first" ]]; then ok; check_segment "$lab start" "$first" "/hawthorne run $id" "$id"
  else out=$(ls "$STUB_DIR"); bad "$lab: a lead segment ran"; fi
  HAWTHORNE_RUN="stale-$id-from-another-shell" run hawthorne resume "$id"; code "$lab: resume" 0; wait_finished
  segs=$(segments); second=$(sed -n 2p <<<"$segs")
  if [[ -n "$second" ]]; then ok; check_segment "$lab resume, with a stale HAWTHORNE_RUN around" "$second" "/hawthorne resume $id" "$id"
  else out=$(ls "$STUB_DIR"); bad "$lab: a resumed lead segment ran"; fi
}

# ================================================================================================================
# mocks/web: one repo
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
spec docs/specs envrun ""
git add .kit docs; git commit -qm "spec envrun"; remote_for "$ROOT"
hw preflight envrun; code "web: preflight passes with the stub's --help" 0; has "web: it found the flags" 'ok    claude has --settings'
hw init envrun --budget 1h --retries 3 --delegation-file "$WORK/deleg.md"; code "web: init" 0
hw dry-run; code "web: dry run" 0; hw overlay; code "web: overlay" 0; hw approve; code "web: approve" 0
drive web

# ================================================================================================================
# mocks/workspace: repos under src/, the run's state at the workspace root
# ================================================================================================================
rm -f "$STUB_DIR"/call-*
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"
  printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add build.sh; git -C "src/$p" commit -qm build; remote_for "$ROOT/src/$p"
done
export MOCK_NOW; MOCK_NOW=$(date +%s); echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
spec specs wsenv " in pkga"
hw preflight wsenv; code "workspace: preflight passes with the stub's --help" 0; has "workspace: it found the flags" 'ok    claude has --settings'
hw init wsenv --budget 1h --retries 3 --delegation-file "$WORK/deleg.md"; code "workspace: init" 0
hw dry-run; code "workspace: dry run" 0; hw overlay; code "workspace: overlay" 0; hw approve; code "workspace: approve" 0
drive workspace

# ================================================================================================================
# The rules (R12) and the hint that's never a boundary (design 5)
# ================================================================================================================
RULES="$CORE/rules/CORE-RULES.md"
unattended=$(awk '/^## Unattended runs/ {p = 1; print; next} /^## / {p = 0} p' "$RULES")
out=$unattended
has "CORE-RULES has an Unattended runs section" '^## Unattended runs'
has "R12: the Unattended runs section names HAWTHORNE_RUN" 'HAWTHORNE_RUN'
l_dec=$(grep -n '^## Decision briefs' "$RULES" | head -n1 | cut -d: -f1)
l_un=$(grep -n '^## Unattended runs' "$RULES" | head -n1 | cut -d: -f1)
if [[ -n "$l_dec" && -n "$l_un" ]] && (( l_dec < l_un )); then ok
else out="Decision briefs: ${l_dec:-none}, Unattended runs: ${l_un:-none}"; bad "R12: Unattended runs stays after Decision briefs"; fi
readers=$(grep -ln 'HAWTHORNE_RUN' "$CORE"/hooks/*.sh "$CORE"/lib/kit-*.sh "$CORE"/lib/hawthorne/policy.sh 2>/dev/null)
out=$readers; eq "no guard or hook reads HAWTHORNE_RUN: it's a hint, not a boundary" "$readers" ""

finish
