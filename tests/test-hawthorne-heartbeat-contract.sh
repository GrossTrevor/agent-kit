#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, markdown backticks and the heartbeat's literal shape
# core-0-6-2 T25 (tasks.md T24; R24, R28): the heartbeat's contract.
# - R24: ADAPTER.md's Notifier section states the line's shape,
#     {"message":"hawthorne: <d>/<t> tasks done, <p> parked, <state>","cwd":"/hawthorne"}
#   where <state> is `running` or `stopped: <reason>`, and names the 12 stop reasons.
# - R24: lib/hawthorne/run.sh holds those 12 in one top-level array (design §8: "the one list the docs test reads"),
#   exactly, with no others and no duplicates, and the docs name every one of them.
# - R28: the section requires a notifier to exit non-zero when nothing was delivered, and says the core never reads
#   the notifier's output (design §8).
# - The line itself, pinned against that shape: a real run (HAWTHORNE_BACKEND=nohup, a stub lead, a stub notifier that
#   records stdin) sends running and finish heartbeats, and every line it sends matches the shape, with a stop reason
#   from the 12. Both mocks. Synthetic data only. Needs no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
unset HAWTHORNE_RUN HAWTHORNE_NOW
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"

# R24's list, in R24's order, and R24's shape, as requirements.md states them.
REASONS=(stopped budget all-done all-parked same-failure lead-stalled spend-cap usage-limit verify-broken context usage other)
SHAPE='{"message":"hawthorne: <d>/<t> tasks done, <p> parked, <state>","cwd":"/hawthorne"}'

# ================================================================================================================
# The docs: ADAPTER.md's Notifier section
# ================================================================================================================
DOC="$CORE/ADAPTER.md"
SECTION=$(awk '/^### Notifier[[:space:]]*$/ { p = 1; print; next } p && /^##/ { exit } p' "$DOC")
out=$SECTION
has "ADAPTER.md has a ### Notifier section" '^### Notifier'
if grep -qF -- "$SHAPE" <<<"$SECTION"; then ok; else bad "R24: the Notifier section states the line's shape, exactly: $SHAPE"; fi
if grep -qF -- '`running`' <<<"$SECTION"; then ok; else bad 'R24: the section names the state `running`'; fi
if grep -qF -- 'stopped: <reason>' <<<"$SECTION"; then ok; else bad 'R24: the section names the state stopped: <reason>'; fi
for r in "${REASONS[@]}"; do
  if grep -qF -- "\`$r\`" <<<"$SECTION"; then ok; else bad "R24: the Notifier section names the stop reason \`$r\`"; fi
done
# Prose can wrap anywhere, so the section is read as one line for the sentences.
flat=$(tr '\n' ' ' <<<"$SECTION" | tr -s ' ')
out=$flat
has "R28: the section requires a non-zero exit when nothing was delivered" '[Nn]on-?zero[^.]*deliver|deliver[^.]*[Nn]on-?zero'
has "R28: and says 0 means delivered" '[Ee]xit[^.]*\b0\b[^.]*deliver|deliver[^.]*[Ee]xit[^.]*\b0\b'
has "design §8: the section says the core never reads the notifier's output" "([Nn]ever|doesn't|does not) reads?[^.]*output"

# ================================================================================================================
# The code: the one array in lib/hawthorne/run.sh
# ================================================================================================================
# Sourced in a child bash, so whatever the array is called, it's found: the arrays run.sh adds at its top level, and
# of those, the ones that hold a reason only a stop can have.
arrays=$(bash -c '
  before=" $(compgen -A arrayvar | tr "\n" " ") "
  . "$1" >/dev/null 2>&1 || true
  for a in $(compgen -A arrayvar); do
    [[ "$before" == *" $a "* ]] && continue
    declare -n ref=$a
    for v in "${ref[@]}"; do [[ "$v" == lead-stalled ]] && { printf "%s\n" "$a"; break; }; done
    unset -n ref
  done' _ "$CORE/lib/hawthorne/run.sh")
out="arrays found: ${arrays:-none}"
eq "R24: exactly one top-level array in lib/hawthorne/run.sh holds the stop reasons" "$(grep -c . <<<"$arrays")" 1
NAME=$(head -n 1 <<<"$arrays")
if [[ -n "$NAME" ]]; then
  CODE=$(bash -c '. "$1" >/dev/null 2>&1 || true; declare -n ref=$2; printf "%s\n" "${ref[@]}"' _ "$CORE/lib/hawthorne/run.sh" "$NAME")
  eq "R24: $NAME has 12 entries" "$(grep -c '' <<<"$CODE")" 12
  eq "R24: none twice" "$(sort <<<"$CODE" | uniq -d)" ""
  eq "R24: they're R24's 12, no more and no fewer" "$(sort <<<"$CODE" | paste -sd' ')" "$(printf '%s\n' "${REASONS[@]}" | sort | paste -sd' ')"
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    if grep -qF -- "\`$r\`" <<<"$SECTION"; then ok; else out=$SECTION; bad "R24: the docs name $NAME's \`$r\`"; fi
  done <<<"$CODE"
else
  bad "R24: lib/hawthorne/run.sh has a top-level array of the 12 stop reasons (design §8)"
fi

# ================================================================================================================
# The line, end to end: every heartbeat a real run sends matches the documented shape
# ================================================================================================================
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
# A lead that does nothing for a few seconds (so running heartbeats fall due), then asks the run to stop.
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
last=${*: -1}
if [[ "$last" == *"one-command check"* ]]; then
  jq -cn '{type: "assistant", message: {content: [{type: "tool_use", id: "t1", name: "Bash", input: {command: "docker compose ps"}}]}}'
  jq -cn '{type: "user", message: {content: [{type: "tool_result", tool_use_id: "t1", is_error: false, content: "NAME"}]}}'
elif [[ "$last" == "/hawthorne "* && -d .agent/hawthorne ]]; then
  sleep 3
  printf 'stopped\n' > .agent/hawthorne/stop
fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
# The notifier: one line of stdin a call, recorded as it came.
printf '#!/usr/bin/env bash\nl=$(cat); printf "%%s\\n" "$l" >> "%s/heartbeats.log"\n' "$WORK" > "$WORK/bin/hb-notify"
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
wait_finished() {
  local i; for (( i = 0; i < 900; i++ )); do [[ ! -f "$ROOT/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$ROOT"/.agent/hawthorne/supervise-*.log 2>/dev/null); bad "the run never finished"; return 1
}
spec() {  # spec <specs dir> <slug> <goal suffix>: two tasks, approved
  local dir=$1 slug=$2; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n### T2\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n| T2 | S | T1 | - | succeeds normally%s |\n' \
    "$3" "$VCMD" "$3" "$VCMD" "$3" "$3" > "$dir/$slug/plan.md"
  kit-status init "$slug" >/dev/null; kit-status sync "$slug" >/dev/null; kit-status set "$slug" phase approved >/dev/null
}
remote_for() { git init -q --bare "$1.remote.git"; git -C "$1" remote add origin "$1.remote.git"; git -C "$1" push -q origin main; git -C "$1" fetch -q origin; }

# The documented shape as an ERE: counts are digits, the state is running or stopped: <one of the 12>.
alt=$(printf '%s|' "${REASONS[@]}"); alt=${alt%|}
LINE_RE=$(sed -e 's/[]\/$*.^|[(){}+?]/\\&/g' <<<"$SHAPE")
LINE_RE=${LINE_RE//<d>/[0-9]+}; LINE_RE=${LINE_RE//<t>/[0-9]+}; LINE_RE=${LINE_RE//<p>/[0-9]+}
LINE_RE="^${LINE_RE//<state>/(running|stopped: ($alt))}\$"

drive() {  # drive <label> <slug>: init with a heartbeat every second, start, and check every line the notifier got
  local lab=$1 slug=$2 lines n bad_lines
  rm -f "$WORK/heartbeats.log"
  hw init "$slug" --budget 1h --retries 3 --heartbeat 1 --delegation-file "$WORK/deleg.md"; code "$lab: init" 0
  hw dry-run; code "$lab: dry run" 0; hw overlay; code "$lab: overlay" 0; hw approve; code "$lab: approve" 0
  HAWTHORNE_NOTIFY="$WORK/bin/hb-notify" run hawthorne start; code "$lab: start" 0; wait_finished
  lines=$(cat "$WORK/heartbeats.log" 2>/dev/null)
  n=$(grep -c . <<<"$lines")
  out=$lines
  if (( n >= 2 )); then ok; else bad "$lab: the notifier got a running heartbeat and the finish one (got $n lines)"; fi
  bad_lines=$(grep -vE -- "$LINE_RE" <<<"$lines" | grep .)
  out=$bad_lines; eq "$lab: R24: every line the notifier got has the documented shape" "$bad_lines" ""
  out=$lines
  has "$lab: R24: a running heartbeat: counts and running" '^\{"message":"hawthorne: 0/2 tasks done, 0 parked, running","cwd":"/hawthorne"\}$'
  eq "$lab: R24: the last line is the finish heartbeat" "$(tail -n 1 <<<"$lines")" '{"message":"hawthorne: 0/2 tasks done, 0 parked, stopped: stopped","cwd":"/hawthorne"}'
  eq "$lab: R24: each line is one JSON object with only message and cwd" \
    "$(jq -c 'keys' <<<"$lines" 2>/dev/null | sort -u)" '["cwd","message"]'
}

# ---- mocks/web ----
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
spec docs/specs beat ""
git add .kit docs; git commit -qm "spec beat"; remote_for "$ROOT"
hw preflight beat; code "web: preflight" 0
drive web beat

# ---- mocks/workspace ----
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"
  printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add build.sh; git -C "src/$p" commit -qm build; remote_for "$ROOT/src/$p"
done
export MOCK_NOW; MOCK_NOW=$(date +%s); echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
spec specs wsbeat " in pkga"
hw preflight wsbeat; code "workspace: preflight" 0
drive workspace wsbeat

finish
