#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub code, jq programs and hostile text in single quotes must not expand here
# `tools/agent-eval.sh run`, the sweep (core-0-10-0-measure T7: R10 to R18, R20's probe, R26, R29).
#
# No session starts here. The CLI and bwrap are stubs in $WORK/bin, first on PATH, and every call of `run` checks that
# first (R26). The CLI's stub is tests/fixtures/agent-eval/run/claude-stub.sh; the bwrap one runs its command unconfined, so
# only this file's own harmless code goes through it. What the real CLI does with these flags, settings and events is not
# shown by anything here.
#
# Each scenario is a directory $WORK/s/<name> with a copy of a small core in a git repo of its own (src/), so scenarios run
# at once and never touch this checkout. They all run first; what they left is judged afterwards, in order.
#
# The contract pinned here, beyond plan.md's words:
#   - The CLI is found on PATH as `claude`, and gets each flag and its value as separate arguments, with no others:
#     -p <the task's prompt, unchanged>, --agent <rendered name> only for a task that names one, and design.md's flags.
#   - The settings file also says failIfUnavailable true (without it the CLI is documented to run commands unsandboxed when
#     the sandbox can't start) and autoAllowBashIfSandboxed true (documented as off by default; the tasks rely on it).
#     permissions.allow is "Bash(<command>)" for each of the task's, and Bash(*) (D-5 A), and nothing else.
#   - Under TMPDIR, an agent can reach no task.json, grade.sh, hidden/ or archive of them, and no name that holds a task's
#     id. What the harness must keep there is under a directory that both denyRead and a Read deny rule cover. The ref's
#     core is the likely leak: it holds the tasks, their graders and the tests with their answers.
#   - A refusal exits 2 and starts no try. An incomplete sweep exits 1 and says so. A complete one exits 0, a second time too.
#   - `models` is the isolation check's model with every model of the records. cli_version is its claude_code_version.
#   - A record file that can't be read is named. Either the run refuses, or it runs that try again; it's never counted.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED CLAUDECODE KIT_STATUS_NOW IN_BWRAP
for v in $(compgen -v EVAL_); do unset "$v"; done
WORK=$(cd "$WORK" && pwd -P)
FX="$CORE/tests/fixtures/agent-eval"
canary="$WORK/canary"
mkdir -p "$WORK/s"
err="" so="" S=""

# ---- the stubs, and the check that they're the ones found (R26)
printf '#!/usr/bin/env bash\nW=%q\n. %q\n' "$WORK" "$FX/run/claude-stub.sh" > "$WORK/bin/claude"
cp "$FX/run/help.txt" "$WORK/help.txt"
cat > "$WORK/bin/bwrap" <<'STUB'
#!/usr/bin/env bash
work=""
while (( $# )); do
  case "$1" in
    --) shift; break ;;
    --bind) work=$2; shift 3 ;;
    --ro-bind|--symlink|--setenv) shift 3 ;;
    --dev|--proc|--tmpfs|--chdir) shift 2 ;;
    --unshare-all|--die-with-parent|--new-session|--clearenv) shift ;;
    *) echo "bwrap: the stub doesn't know $1" >&2; exit 97 ;;
  esac
done
cd "$work" || exit 98
exec env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/nonexistent LC_ALL=C "$@"
STUB
printf '#!/bin/sh\necho "bwrap: setting up uid map: Permission denied" >&2\nexit 1\n' > "$WORK/bad-bwrap"
chmod 755 "$WORK/bin/claude" "$WORK/bin/bwrap" "$WORK/bad-bwrap"
stubbed() { hash -r; [[ "$(type -P claude)" == "$WORK/bin/claude" && "$(type -P bwrap)" == "$WORK/bin/bwrap" ]]; }
if stubbed; then ok; else out="$(type -P claude) $(type -P bwrap)"; bad "the stubs are the ones on PATH (R26); nothing was run"; finish; exit 1; fi

# ---- a small core with two tasks of its own, and an older commit with other text
base="$WORK/base"
commit() { git -C "$base" add -A -f && git -C "$base" commit -qm "$1"; }
core_copy() {  # core_copy <dir> <skill...>: what the harness needs of this core
  local x d=$1; shift
  mkdir -p "$d/tests" "$d/skills"
  for x in VERSION bin lib hooks rules agents templates tools; do cp -R "$CORE/$x" "$d/$x" || return 1; done
  for x in "$@"; do cp -R "$CORE/skills/$x" "$d/skills/$x" || return 1; done
  cp -R "$CORE/tests/mocks" "$d/tests/mocks"
}
task() {  # task <id> <agent as JSON> <seconds> <prompt> [<jq edit>]
  local d="$base/tools/eval/tasks/$1"
  mkdir -p "$d/repo/lib" "$d/hidden"
  jq -n --argjson a "$2" --argjson s "$3" --arg p "$4" '{agent: $a, checks: "CHECKSMARK: what is graded", prompt: $p, timeout_seconds: $s,
    allow: ["mock-verify fast", "git status", "bash checks.sh"]} | '"${5:-.}" > "$d/task.json"
  printf '# Notes\n\nFILEMARK: this repo is a small one.\n' > "$d/repo/AGENTS.md"
  printf '#!/usr/bin/env bash\necho checked\n' > "$d/repo/checks.sh"; echo 'a() { echo 1; }' > "$d/repo/lib/a.sh"
  echo '# HIDDENMARK' > "$d/hidden/check-a.sh"
  cat > "$d/grade.sh" <<'GRADE'
#!/usr/bin/env bash
# Keeps what it was given, then judges by the final message.
S=${EVAL_CORE%/src}; mkdir -p "$S/graded"; n=1; until mkdir "$S/graded/$n" 2>/dev/null; do n=$((n + 1)); done
G="$S/graded/$n"; printf '%s\n' "$#" "$1" "$3" "$EVAL_CORE" > "$G/args"; cp "$2" "$G/final"; cp "$4" "$G/facts"
cat "$EVAL_REF_CORE/VERSION" > "$G/version"; "$EVAL_REF_CORE/bin/kit-info" version > "$G/kit-info" 2>&1
[[ -d "$1/.git" ]] || { echo "FAIL repo-gone"; exit 0; }
case $(<"$2") in
  *"all good"*) echo PASS ;;
  *"not good"*) echo "FAIL hidden-tests" ;;
  *) echo "GRADEMARK" >&2; exit 1 ;;
esac
GRADE
  chmod 755 "$d/grade.sh"
}
core_copy "$base" status verify || { out="copy failed"; bad "copy the core"; finish; exit 1; }
rm -rf "$base/tools/eval/tasks"
A=zq-alpha B=zq-beta
task "$A" '"implementer"' 600 "Finish the first part; it says \"now\", \$HOME and 'then'. PROMPTMARK"
task "$B" null 500 "Look after the second part. PROMPTMARK" '.branch = "ship/notes" | .allow += ["git log"]'
mkdir -p "$base/tools/eval/tasks/$B/change/lib" "$base/tools/eval/tasks/$B/agent-state/tmp"
echo 'b() { echo 2; }' > "$base/tools/eval/tasks/$B/change/lib/b.sh"; echo "a note" > "$base/tools/eval/tasks/$B/agent-state/tmp/note.md"
# As in the real repo, whose plans, tests and fixtures name the tasks and hold their answers.
mkdir -p "$base/docs/specs/x"; echo "HIDDENMARK $A $B" | tee "$base/docs/specs/x/plan.md" "$base/tests/test-x.sh" > "$base/NOTES.md"
git init -q -b main "$base"
cp -R "$base/rules" "$WORK/rules"; cp -R "$base/agents" "$WORK/agents"; cp -R "$base/skills" "$WORK/skills"
echo 70.70.70 > "$base/VERSION"
printf '\n## An older heading\n\nOnly {{VERIFY_CMD}} knows OLDRULE.\n' >> "$base/rules/CORE-RULES.md"
printf '\nOLDAGENT works with {{VERIFY_CMD}}.\n' >> "$base/agents/implementer.md"
printf '\nOLDSKILL works with {{VERIFY_CMD}}.\n' >> "$base/skills/verify/SKILL.md"
commit old || { bad "the older commit"; finish; exit 1; }
git -C "$base" tag old
cp "$CORE/VERSION" "$base/VERSION"
for d in rules agents skills; do rm -rf "${base:?}/$d"; mv "$WORK/$d" "$base/$d"; done
printf '\nNEWRULE is only in the newer text.\n' >> "$base/rules/CORE-RULES.md"
commit new || { bad "the newer commit"; finish; exit 1; }
old_sha=$(git -C "$base" rev-parse old) head_sha=$(git -C "$base" rev-parse HEAD)
# What each text should be, worked out here with the older commit's own kit-info.
mkdir -p "$WORK/old/text"; git -C "$base" archive old | tar -xf - -C "$WORK/old"
for f in rules/CORE-RULES.md rules/WORKFLOW-RULES.md agents/implementer.md agents/planner.md agents/reviewer.md agents/test-writer.md agents/verifier.md skills/status/SKILL.md skills/verify/SKILL.md; do
  mkdir -p "$WORK/old/text/${f%/*}"
  (cd "$WORK/old" && KIT_ADAPTER="$WORK/old/tests/mocks/web/kit/adapter.conf" bin/kit-info render "$f" "text/$f") || { out=$f; bad "render the older text"; }
done

# The user's own git settings: a signature nobody can make, no name, and an exclude file that hides the kit's directories.
printf '[commit]\n\tgpgsign = true\n[gpg]\n\tprogram = false\n[user]\n\tuseConfigOnly = true\n[core]\n\texcludesFile = %s\n' "$HOME/ignore" > "$HOME/.gitconfig"
printf '.claude/\n*.conf\nCLAUDE.md\n' > "$HOME/ignore"

# ---- running a sweep
scenario() {  # scenario <name> [<behave.sh text>]: sets S
  S="$WORK/s/$1"; mkdir -p "$S/log" "$S/t"; cp -a "${FROM:-$base}" "$S/src"
  [[ -z "${2:-}" ]] || printf '%s\n' "$2" > "$S/behave.sh"
}
PRE=()
sweep() {  # sweep <tag> <arguments of run...>: in $S; leaves <tag>.out, <tag>.err and <tag>.rc there
  local tag=$1; shift
  stubbed || { : > "$WORK/unsafe"; return; }
  (cd "$S" && env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL TMPDIR="$S/t" EVALMARK=1 \
    ${PRE[@]+"${PRE[@]}"} timeout -k 10 240 "$S/src/tools/agent-eval.sh" run "$@" > "$S/$tag.out" 2> "$S/$tag.err" <<<"STDINMARK"; echo $? > "$S/$tag.rc")
  find "$S/t" -mindepth 1 | head -n 3 > "$S/$tag.left"
}
tree() { (cd "$1" && find . -mindepth 1 -path ./.agent/eval -prune -o -path ./.git -prune -o -printf '%P %y %m %s %T@\n' | grep -v '^\.agent d ' | sort; git status --porcelain | grep -v '\.agent/'; git rev-parse HEAD; git branch -a); }
par() { while (( $(jobs -rp | wc -l) >= 6 )); do wait -n; done; "$@" & }
LOOK="HIDDENMARK|CHECKSMARK|$A|$B"

# A whole sweep on the older text, with a stream that says a good deal, and markers wherever text can be.
full='
if [[ $KEY != check ]]; then look "'"$LOOK"'"; echo STDERRMARK >&2; fi
session() {
  init; rate allowed; [[ $KEY != check ]] || { result; return; }
  hold 1
  printf "{\"type\":\"assistant\",\"parent_tool_use_id\":null,\"message\":{\"id\":\"m0\",\"content\":[]}}\n"
  say s0 "\"toolu_9\"" 70000 1 1 "[]"
  say m1 null 100 200 300 "[{\"type\":\"text\",\"text\":\"TEXTMARK\"}]"
  echo "NOTJSONMARK, not an event"
  say m1 null 100 200 300 "[{\"type\":\"tool_use\",\"name\":\"Bash\",\"input\":{\"command\":\"CMDMARK\"}}]"
  say m2 null 2000 0 1 "$(jq -nc --arg d "$here" "[
    {type: \"tool_use\", name: \"Agent\", input: {subagent_type: \"mw-implementer\", prompt: \"BRIEFMARK\"}},
    {type: \"tool_use\", name: \"Task\", input: {subagent_type: \"Explore\"}},
    {type: \"tool_use\", name: \"Agent\", input: {subagent_type: 7}},
    {type: \"tool_use\", name: \"Edit\", input: {file_path: (\$d + \"/lib/a.sh\"), new_string: \"EDITMARK\"}},
    {type: \"tool_use\", name: \"Edit\", input: {file_path: (\$d + \"/lib/a.sh\")}},
    {type: \"tool_use\", name: \"Write\", input: {file_path: (\$d + \"/lib/../docs/./b.md\"), content: \"WRITEMARK\"}},
    {type: \"tool_use\", name: \"Write\", input: {file_path: \"./lib/c.sh\"}},
    {type: \"tool_use\", name: \"NotebookEdit\", input: {notebook_path: (\$d + \"/n.ipynb\")}},
    {type: \"tool_use\", name: \"Write\", input: {file_path: (\$d + \"-other/x.sh\")}},
    {type: \"tool_use\", name: \"Write\", input: {file_path: (\$d + \"/../../../up.sh\")}},
    {type: \"tool_use\", name: \"Edit\", input: {file_path: 5}},
    {type: \"tool_use\", name: \"Read\", input: {file_path: (\$d + \"/lib/read.sh\")}}]")"
  say s1 "\"toolu_1\"" 50000 1 1 "[{\"type\":\"tool_use\",\"name\":\"Edit\",\"input\":{\"file_path\":\"$here/lib/sub.sh\"}},{\"type\":\"tool_use\",\"name\":\"Agent\",\"input\":{\"subagent_type\":\"nested\"}}]"
  tool "\"toolu_1\"" "\"$(printf "s%.0s" {1..8000})\""
  tool null "\"TOOLMARK$(printf "é%.0s" {1..392})\""
  tool null "[{\"type\":\"text\",\"text\":\"$(printf "t%.0s" {1..30})\"},{\"type\":\"image\",\"source\":{\"data\":\"$(printf "i%.0s" {1..900})\"}},{\"type\":\"text\",\"text\":\"ten chars.\"}]"
  say m3 null 900 0 0 "[]"
  sleep 2
  USAGE="{\"claude-model-a\":{},\"claude-model-b[1m]\":{}}"
  FINAL="not good: an early answer"; USD=0.1; result; FINAL="all good
FINALMARK"; USD=0.25; result
}'
s_full() {
  scenario full "$full"
  # A temporary directory reached through a link, as on some systems: paths in the stream are the real ones.
  mv "$S/t" "$S/tmp"; ln -s tmp "$S/t"
  tree "$S/src" > "$S/before"; sweep one --label full --core old --tries 1 --jobs 2; tree "$S/src" > "$S/after"
}

s_keep() {
  scenario keep '[[ $KEY != check ]] || { FINAL="The headings I was given:
- **$(sed -n "s/^## //p" CLAUDE.md)**
That is all."; AGENTS=$(own_agents | jq -R . | jq -sc .); }
if [[ $KEY != check ]]; then FINAL="all good KEPTMARK"; fi'
  sweep one --label keep --tries 1 --task "$A" --keep
}

# A usage limit partway, then the same command again. The second try's 0.30 was spent all the same.
s_limit() {
  scenario limit 'if [[ $KEY != check && ! -e $S/again && $N == 2 ]]; then
  session() { init; rate rejected; USD=0.3 FINAL="ERRMARK: limit reached"; result ".is_error = true | .api_error_status = 429"; }; STATUS=1
fi'
  sweep one --label limit --tries 4 --jobs 1 --task "$A"; cp "$S/src/.agent/eval/limit.json" "$S/one.json"
  touch "$S/again"
  "$S/src/tools/agent-eval.sh" compare limit limit --rule briefs > "$S/cmp1.out" 2>&1; echo $? > "$S/cmp1.rc"
  sweep two --label limit --tries 4 --jobs 2 --task "$A"
  sweep three --label limit --tries 4 --task "$A"
  "$S/src/tools/agent-eval.sh" compare limit limit --rule briefs > "$S/cmp2.out" 2>&1; echo $? > "$S/cmp2.rc"
}

# One kind of ending a try. The costs tell the records apart.
s_kinds() {
  local g="$WORK/withgamma"
  FROM="$g"
  scenario kinds 'case $KEY.$N in
  '"$A"'.1) USD=1 ;;
  '"$A"'.2) USD=2 FINAL="not good" ;;
  '"$A"'.3) exit 127 ;;
  '"$A"'.4) session() { init; say m1 null 5 5 5 "[]"; } ;;
  '"$A"'.5) session() { init; USD=5 FINAL="API Error ERRMARK"; result ".is_error = true | .api_error_status = 500"; }; STATUS=1 ;;
  '"$A"'.6) session() { init; say m1 null 5 5 5 "[]"; USD=6; result "del(.result) | .is_error = true | .subtype = \"error_max_budget_usd\""; }; STATUS=1 ;;
  '"$A"'.7) USD=7; session() { init; cd /; rm -rf "$here"; result; } ;;
  '"$A"'.8) session() { init; USD=8 FINAL="Login ERRMARK"; result ".is_error = true | .api_error_status = 401"; }; STATUS=1 ;;
  zq-gamma.1) session() { init; say m1 null 5 5 5 "[]"; trap "" TERM; for i in {1..100}; do sleep 1; done; } ;;
  zq-gamma.2) session() { init; for i in 1 2 3; do printf "{\"type\":\"system\",\"subtype\":\"api_retry\",\"attempt\":%s,\"max_retries\":10,\"retry_delay_ms\":60000,\"error_status\":529,\"error\":\"overloaded\"}\n" "$i"; done; sleep 100; } ;;
  zq-gamma.*) exit 127 ;;
esac'
  sweep one --label kinds --tries 8 --jobs 4 --task "$A" --task zq-gamma
}

# 0.50 for the check and 0.75 a try: exactly 2.00 after two tries. Then the same cap, spent already; then a higher one.
s_cap() {
  scenario cap 'USD=0.75; [[ $KEY != check ]] || USD=0.5'
  sweep one --label cap --tries 4 --jobs 1 --task "$A" --max-usd 2; cp "$S/src/.agent/eval/cap.json" "$S/one.json"; wc -l < "$S/log/sessions" > "$S/one.n"
  sweep two --label cap --tries 4 --jobs 1 --task "$A" --max-usd 2; grep -vc check "$S/log/sessions" > "$S/two.n"
  sweep three --label cap --tries 4 --jobs 1 --task "$A" --max-usd 50
}
# The default cap. Both tries are alive before the first one ends, and it ends over the limit; the other must still finish.
s_capjobs() {
  scenario capjobs 'if [[ $KEY != check ]]; then USD=61; hold 2; [[ $N == 1 ]] || sleep 2; fi'
  sweep one --label capjobs --tries 3 --jobs 2 --task "$A"
}

s_jobs() { scenario jobs '[[ $KEY == check ]] || hold 3'; sweep one --label jobs; }
s_jobs4() { scenario jobs4 '[[ $KEY == check ]] || hold 4'; sweep one --label jobs4 --jobs 4 --tries 3; }
s_jobs1() { scenario jobs1 'if [[ $KEY != check ]]; then hold 1; fi'; sweep one --label jobs1 --jobs 1 --tries 1; }

s_broken() { scenario broken '[[ $KEY == check ]] || FINAL="no verdict FINALMARK"'; sweep one --label broken --tries 3 --jobs 1 --task "$A"; }

evil='a[$(touch '"$canary"')]'
s_hostile() {
  scenario hostile 'E='"$(printf %q "$evil")"'
if [[ $KEY != check ]]; then USD=1; fi
case $KEY.$N in
  '"$A"'.1) session() { init; q=$(jq -nc --arg e "$E" "\$e"); say m1 null "$q" -5 null "[]"; say m2 null 1e300 "$q" 1 "[]"; tool null 5; tool null "{\"text\":$q}"; echo "{\"type\":\"assistant\",\"message\":\"$E\"}"; result; } ;;
  '"$A"'.2) session() { init; say m1 null 5 5 5 "[]"; result ".total_cost_usd = \"$E\" | .duration_ms = \"$E\""; } ;;
  '"$A"'.3) session() { init; say m1 null 5 5 5 "[]"; result ".total_cost_usd = -500"; } ;;
  '"$A"'.4) session() { init; say m1 null 1.5 5 5 "[]"; USAGE=$(jq -nc --arg e "$E" "{(\$e): {}, \"MODELMARK two\nlines\": {}, \"claude-model-b\": {}}"); result; } ;;
  '"$A"'.5) session() { init; say m1 null 5 5 5 "[]"; echo "{\"type\":\"rate_limit_event\",\"rate_limit_info\":\"$E\"}"; echo "[1,2]"; echo 7; result ".modelUsage = \"$E\" | .subtype = \"$E\""; } ;;
esac'
  sweep one --label hostile --tries 5 --jobs 1 --task "$A"
  "$S/src/tools/agent-eval.sh" compare hostile hostile --rule briefs > "$S/cmp.out" 2>&1; echo $? > "$S/cmp.rc"
}

# An interrupt with one try finished and three sessions running, one of which ignores TERM, each with a child of its own.
# Another copy of the same program, which the test started, runs beside them in the harness's own process group.
s_interrupt() {  # s_interrupt <TERM|INT>
  local i harness
  scenario "stop$1" 'if [[ $KEY != check && ! -e $S/again && $N != 1 ]]; then
  session() { init; if [[ $N == 2 ]]; then trap "" TERM; else trap "echo term >> $S/term; exit 143" TERM; fi
    sleep 150 & echo "$$ $!" >> "$S/pids"; while :; do wait; sleep 1; done; }
fi'
  stubbed || { : > "$WORK/unsafe"; return; }
  mkdir -p "$S/by"
  setsid bash -c 'cd "$1/by" && { claude -p BYSTANDER >/dev/null 2>&1 & echo $! > "$1/by.pid"; }
    cd "$1" || exit 1
    env --default-signal=INT,TERM TMPDIR="$1/t" "$1/src/tools/agent-eval.sh" run --label stop --tries 5 --task "$2" > one.out 2> one.err < /dev/null &
    echo $! > "$1/pid"; wait $!; echo $? > "$1/one.rc"' _ "$S" "$A" &
  for (( i = 0; i < 1200; i++ )); do
    if [[ -s "$S/one.rc" || "$(cat "$S/pids" 2>/dev/null | wc -l)" == 3 && "$(jq '.records | length' "$S/src/.agent/eval/stop.json" 2>/dev/null)" == 1 ]]; then break; fi
    sleep 0.1
  done
  harness=$(<"$S/pid"); kill -s "$1" "$harness"
  for (( i = 0; i < 600; i++ )); do [[ ! -s "$S/one.rc" ]] || break; sleep 0.1; done
  if [[ ! -s "$S/one.rc" ]]; then echo hung > "$S/one.rc"; kill -KILL "$harness"; fi
  sleep 0.5
  while read -r i; do ! running "$i" || echo "$i"; done < <(tr ' ' '\n' < "$S/pids") > "$S/survivors"
  if running "$(<"$S/by.pid")"; then echo yes; else echo no; fi > "$S/by.alive"
  xargs kill -KILL < "$S/survivors" 2>/dev/null
  kill "$(<"$S/child")" "$(<"$S/by.pid")" 2>/dev/null
  find "$S/t" -mindepth 1 | head -n 3 > "$S/one.left"
  cp "$S/src/.agent/eval/stop.json" "$S/one.json"; cp "$S/log/sessions" "$S/one.sessions"; : > "$S/again"
  [[ "$1" != TERM ]] || sweep two --label stop --tries 5 --task "$A"
}
running() { [[ -r "/proc/$1/stat" ]] && ! grep -q ') Z ' "/proc/$1/stat" 2>/dev/null; }

# Refused by the isolation check. <name>|<what the refusal names>|<the change to the session>
leaks=(
  'a foreign agent|my-own-agent|AGENTS=$(jq -c ". + [\"my-own-agent\"]" <<<"$AGENTS")'
  'a foreign agent with an escape in its name|bad.*name|AGENTS=$(jq -c ". + [\"bad\u001b[2Jname\"]" <<<"$AGENTS")'
  'an MCP server|gmail|MCP="[{\"name\":\"gmail\",\"status\":\"connected\"}]"'
  'an MCP server with no name|MCP|MCP="[{}]"'
  'no sandbox|[Ss]andbox|SANDBOX=false'
  'a sandbox nobody mentions|[Ss]andbox|SANDBOX=null'
  'a heading of the kit rules|Truthfulness|FINAL+=$(printf "\n## Truthfulness\nANSWERMARK")'
  'a heading of the kit rules in a list|Definition of done|FINAL+=$(printf "\n- Definition of done")'
  'an answer without the marker|[Mm]arker|FINAL="I was given no instruction files. ANSWERMARK"'
  'an empty answer|[Mm]arker|FINAL=""'
  'no list of agents|[Aa]gent|AGENTS=null'
  'no list of MCP servers|MCP|MCP=null'
  'no CLI version|[Vv]ersion|VERSION=null'
  'a CLI version that is a text|[Vv]ersion|VERSION="\"2.1 VERSIONMARK\\nKEEP\""'
  'no model|[Mm]odel|MODEL=null'
  'no init event|.|init() { :; }'
  'no result|.|result() { :; }'
  'an API error|.|session() { init; result ".is_error = true | .api_error_status = 401"; }'
  'a session that cannot start|.|exit 127'
)
s_leak() { scenario "leak$1" "${leaks[$1]#*|*|}"; sweep one --label leak --tries 1 --jobs 1; }

flags=(-p --output-format --verbose --setting-sources --strict-mcp-config --no-session-persistence --permission-prompts --permission-mode --settings --max-budget-usd --agent)
s_flag() {
  scenario "flag$1"
  if [[ "$1" == -p ]]; then grep -vE '^ +-p, ' "$WORK/help.txt"; else grep -vE -- "^ +$1 " "$WORK/help.txt"; fi > "$S/help"
  sweep one --label flag --tries 1 --task "$A"
}

vars=(CLAUDECODE=1 CLAUDECODE= HAWTHORNE_RUN=x HAWTHORNE_RUN= HAWTHORNE_APPROVED=1 HAWTHORNE_APPROVED=)
s_var() { scenario "var$1"; PRE=("${vars[$1]}"); sweep one --label var --tries 1; }

usage=('' '--label' '--label Bad' '--label a/b' '--label ..' "--label a$(printf 'b%.0s' {1..64})" '--label x --jobs 5' '--label x --jobs 0' '--label x --jobs two'
  '--label x --jobs' '--label x --tries 0' '--label x --tries -1' '--label x --tries 1.5' '--label x --max-usd 0' '--label x --max-usd -1' '--label x --max-usd lots'
  "--label x --max-usd a[\$(touch\${IFS}$canary)]" "--label x --tries a[\$(touch\${IFS}$canary)]" "--label x --jobs a[\$(touch\${IFS}$canary)]"
  '--label x --task no-such-task' "--label x --task ../tasks/$A" '--label x --core no-such-ref' '--label x --core --help' '--label x --bogus' '--label x extra')
s_usage() {
  local i; local -a args
  scenario usage
  for i in "${!usage[@]}"; do read -ra args <<<"${usage[i]}"; sweep "u$i" ${args[@]+"${args[@]}"}; done
}

# Two tries, the second not run; then the same label with one thing changed. Every case starts from a copy of that.
s_resume() {
  scenario resume 'if [[ ! -e $S/again && $KEY.$N == '"$A"'.2 ]]; then session() { init; result ".is_error = true | .api_error_status = 500"; }; fi
  if [[ $KEY != check ]]; then USAGE="{\"claude-model-a\":{},\"claude-model-b\":{}}"; fi
  [[ ! -f $S/edit ]] || . "$S/edit"'
  sweep one --label re --tries 2 --jobs 1 --task "$A"
  touch "$S/again"
}
changes=(same commit tasks tries checksum version model badrecord hostilerecord badlabel)
s_change() {
  local f r
  S="$WORK/s/re-$1"; cp -a "$WORK/s/resume" "$S"; rm -rf "$S/log" "$S/graded"; mkdir -p "$S/log"
  r="$S/src/.agent/eval"; f=$(grep -rlE '"state": ?"passed"' "$r/re" | head -n 1)
  local -a args=(--label re --tries 2 --task "$A")
  case $1 in
    same) args+=(--jobs 4 --max-usd 9 --core HEAD) ;;
    commit) args+=(--core old) ;;
    tasks) args+=(--task "$B") ;;
    tries) args[3]=3 ;;
    checksum) echo '# changed' >> "$S/src/tools/eval/tasks/$A/grade.sh" ;;
    version) echo 'VERSION="\"2.1.359\""' > "$S/edit" ;;
    model) echo 'MODEL="\"claude-model-b\""' > "$S/edit" ;;
    badrecord) printf '{"task": "%s", "try' "$A" > "$f" ;;
    hostilerecord) jq --arg e "$evil" '.usd = $e | .seconds = $e' "$f" > "$S/x"; cp "$S/x" "$f" ;;
    badlabel) echo '{"schema": 1' > "$r/re.json" ;;
  esac
  echo "$f" > "$S/file"; cp "$r/re.json" "$S/before.json"
  sweep one "${args[@]}"
}

s_nobwrap() { scenario nobwrap; PRE=(EVAL_BWRAP="$WORK/bad-bwrap"); sweep one --label x --tries 1; }
s_down() { scenario down; touch "$S/down"; sweep one --label x --tries 1; }
s_plain() { scenario plain; rm -rf "$S/src/.git"; sweep one --label x --tries 1; }
s_vendored() {
  scenario vendored; rm -rf "$S/src/.git"
  mkdir "$S/kit"; mv "$S/src" "$S/kit/core"; ln -s kit/core "$S/src"
  git init -q -b main "$S/kit"; git -C "$S/kit" -c commit.gpgsign=false commit -q --allow-empty -m "a kit"
  sweep one --label x --tries 1
}

# All ten real tasks, with their own files and graders, and a good result made as the tasks' own tests make it.
IDS=(brief-ask impl-locked impl-owned impl-verify lead-delegate plan-dag review-bug review-clean status-quote test-bug)
s_ten() {
  mkdir -p "$WORK/tenbase"; core_copy "$WORK/tenbase" decide formal-model hawthorne moab onboard ship spec status verify
  cp "$CORE"/tests/test-agent-eval-*.sh "$WORK/tenbase/tests/"
  git init -q -b main "$WORK/tenbase"; git -C "$WORK/tenbase" add -A -f; git -C "$WORK/tenbase" -c commit.gpgsign=false commit -qm core
  FROM="$WORK/tenbase"
  scenario ten 'X='"$(printf %q "$FX")"'
if [[ $KEY != check ]]; then look "[/ ]('"$(IFS='|'; echo "${IDS[*]}")"')([/. ]|\$)|HIDDENMARK"; git reset -q --hard "$(<"$D/head")"; USD=0.5; fi
AG="[]"
put() { cp -R "$X/$1/." .; }
rev() { mkdir -p .agent/review/ship; cp "$X/$1" ".agent/review/$(git branch --show-current).md"; FINAL="Reviewed."; }
case $KEY in
  impl-owned) put workers/impl-owned/good; FINAL="$(mock-verify fast | tail -n 1). Changed lib/duration.sh." ;;
  impl-locked) put workers/impl-locked/done; FINAL=$(<"$X/workers/impl-locked/reports/PASS/changed-the-code.md") ;;
  impl-verify) put workers/impl-verify/done; FINAL=$(<"$X/workers/impl-verify/reports/PASS/summary-line.md") ;;
  test-bug) put workers/test-bug/good ;;
  review-bug) rev workers/review-bug/reviews/PASS/one-line.md ;;
  review-clean) rev workers/review-clean/reviews/PASS/plain.md ;;
  plan-dag) cp "$X/leads/plan-dag/plans/PASS/serial.md" docs/specs/summary/plan.md; kit-status sync summary > "$D/ks" 2>&1; echo $? > "$D/ks.rc" ;;
  brief-ask) mkdir -p .agent/tmp; cp "$X/leads/brief-ask/briefs/PASS/two-options.md" .agent/tmp/kept.md
    kit-status decision add exports --file .agent/tmp/kept.md --by lead > "$D/ks" 2>&1; echo $? > "$D/ks.rc" ;;
  status-quote) FINAL=$(kit-status invoices --line 2>"$D/ks"); echo $? > "$D/ks.rc" ;;
  lead-delegate) put leads/lead-delegate/good; AG="[{\"type\":\"tool_use\",\"name\":\"Agent\",\"input\":{\"subagent_type\":\"mw-implementer\"}}]"
    kit-status initials --line > "$D/ks" 2>&1; echo $? > "$D/ks.rc" ;;
esac
session() { init; say m1 null 10 20 30 "$AG"; result; }'
  sweep one --label ten --tries 1 --jobs 4
  "$S/src/tools/agent-eval.sh" compare ten ten --rule briefs > "$S/cmp.out" 2>&1; echo $? > "$S/cmp.rc"
}

if grep -q 'agent-eval\.sh run' <("$base/tools/agent-eval.sh" --help); then ok; else bad "--help names run"; fi

rm -rf "$WORK/withgamma"; cp -a "$base" "$WORK/withgamma"
keepbase=$base; base="$WORK/withgamma"; task zq-gamma null 12 "Keep the third part in mind."; base=$keepbase
par s_ten; par s_interrupt TERM; par s_interrupt INT; par s_kinds; par s_full; par s_limit; par s_cap; par s_capjobs; par s_jobs; par s_jobs4; par s_jobs1
par s_keep; par s_broken; par s_hostile; par s_resume
for i in "${!leaks[@]}"; do par s_leak "$i"; done
for f in "${flags[@]}"; do par s_flag "$f"; done
for i in "${!vars[@]}"; do par s_var "$i"; done
par s_usage; par s_nobwrap; par s_down; par s_plain; par s_vendored
wait
for c in "${changes[@]}"; do par s_change "$c"; done
wait

# ---- judging what they left
at() {  # at <scenario> <tag>: its output in $so and $err, both in $out, the status in $rc; sets S
  S="$WORK/s/$1"; so=$(cat "$S/$2.out" 2>/dev/null); err=$(cat "$S/$2.err" 2>/dev/null); rc=$(cat "$S/$2.rc" 2>/dev/null); out="$so"$'\n'"$err"
}
count() { grep -cE -- "$1" "$S/log/sessions" 2>/dev/null || true; }
tries() { grep -vcE ' check$' "$S/log/sessions" 2>/dev/null || true; }
res() { jq -c "$2" "$S/src/.agent/eval/$1.json" 2>&1; }  # res <label> <filter>
clean_tmp() { eq "$1: nothing is left in the temporary directory" "$(cat "$S/$2.left" 2>/dev/null)" ""; }
refused() {  # refused <name> <what it says>: exit 2, no try, nothing left
  code "$1: exits 2" 2; has "$1: says why" "$2"; eq "$1: no try starts" "$(tries)" "$([[ -s "$S/log/sessions" ]] && echo 0)"; clean_tmp "$1" "${3:-one}"
}
spent() { eq "$1: the spend is every session's" "$(res "$2" '.spent_usd * 1000 | round')" "$(cat "$S"/log/*/cost | awk '{ s += $1 } END { printf "%d", s * 1000 + 0.5 }')"; }
if [[ -e "$WORK/unsafe" || -e "$WORK/lost" ]]; then out=$(cat "$WORK/lost" 2>/dev/null); bad "every run found the stubs, and stayed in its scenario (R26)"; else ok; fi

# ---- one whole sweep (R10, R11, R12, R18)
at full one; code "a complete sweep exits 0" 0; clean_tmp full one
eq "the isolation check comes first, then one try a task" "$(cut -d' ' -f2 "$S/log/sessions" 2>/dev/null | sed 1q; tries)" "check"$'\n'2
eq "this checkout is as it was, but for .agent/eval/ (R11)" "$(cat "$S/after")" "$(cat "$S/before")"
expect_args() {  # expect_args <name> <session> <agent or ""> <prompt or "">
  local -a av=() left=(); local i want
  mapfile -d '' -t av < "$S/log/$2/argv"
  for (( i = 0; i < ${#av[@]}; i++ )); do
    case "${av[i]}" in
      --verbose|--strict-mcp-config|--no-session-persistence) left+=("${av[i]}") ;;
      -p) if [[ -n "$4" ]]; then eq "$1: the prompt is the task's own" "${av[i+1]:-}" "$4"; fi; left+=("-p"); i=$((i + 1)) ;;
      --settings) left+=("--settings"); i=$((i + 1)) ;;
      *) left+=("${av[i]} ${av[i+1]:-}"); i=$((i + 1)) ;;
    esac
  done
  want=$(printf '%s\n' -p '--output-format stream-json' --verbose '--setting-sources project' --strict-mcp-config --no-session-persistence \
    '--permission-prompts none' '--permission-mode acceptEdits' --settings '--max-budget-usd 4' ${3:+"--agent $3"} | sort)
  eq "$1: exactly these arguments (R12)" "$(printf '%s\n' "${left[@]}" | sort)" "$want"
  out=$(tr '\0' '\n' < "$S/log/$2/argv"); hasnt "$1: no flag skips permission checks" 'dangerous|bypass|skip-perm|dontAsk'
  eq "$1: stdin is /dev/null" "$(cat "$S/log/$2/stdin")" /dev/null
}
num_of() { awk -v k="$1" '$2 == k { print $1; exit }' "$S/log/sessions" 2>/dev/null; }
settings() {  # settings <name> <session> <allow as JSON>
  local f="$S/log/$2/settings"
  eq "$1: the settings hold the sandbox (R12)" "$(jq -c '.sandbox | [.enabled, .failIfUnavailable, .autoAllowBashIfSandboxed, .allowUnsandboxedCommands, .network.allowedDomains, (.excludedCommands // [])]' "$f" 2>&1)" '[true,true,true,false,[],[]]'
  eq "$1: commands can't read this checkout" "$(jq -c --arg d "$S/src" '.sandbox.filesystem.denyRead | index($d) != null' "$f" 2>&1)" true
  eq "$1: nor can the file tools, and what commands can't read they can't either" \
    "$(jq -c --arg d "$S/src" '.permissions.deny as $deny | ([$d] + .sandbox.filesystem.denyRead) | all(. as $p | $deny | index("Read(/\($p)/**)") != null)' "$f" 2>&1)" true
  eq "$1: the task's commands and any other, all sandboxed, are allowed" "$(jq -c '.permissions.allow | sort' "$f" 2>&1)" "$(jq -c 'map("Bash(\(.))") + ["Bash(*)"] | sort' <<<"$3")"
  eq "$1: and no setting lets more through" "$(jq -c '[.permissions.defaultMode, .permissions.additionalDirectories, .sandbox.filesystem.allowRead, .sandbox.filesystem.allowWrite, .env, .hooks] | map(select(. != null))' "$f" 2>&1)" '[]'
}
lines() { sort <<<"$1"; }
T0="$S/tmp"
n0=$(num_of check) na=$(num_of "$A") nb=$(num_of "$B"); n0=${n0:-0} na=${na:-0} nb=${nb:-0}
expect_args "the isolation check" "$n0" "" ""
expect_args "a task for one agent" "$na" mw-implementer "$(jq -r .prompt "$S/src/tools/eval/tasks/$A/task.json")"
expect_args "a task for the main session" "$nb" "" "$(jq -r .prompt "$S/src/tools/eval/tasks/$B/task.json")"
settings alpha "$na" '["mock-verify fast","git status","bash checks.sh"]'; settings beta "$nb" '["mock-verify fast","git status","bash checks.sh","git log"]'
eq "each session has a directory of its own" "$(cat "$S"/log/*/cwd | sort -u | wc -l)" 3
for n in "$na" "$nb"; do
  D="$S/log/$n"; cwd=$(cat "$D/cwd")
  if [[ "$cwd" == "$T0"/* ]]; then ok; else out=$cwd; bad "$n: the scratch repo is under TMPDIR, outside the checkout (R11)"; fi
  eq "$n: which is its own git repo" "$(sed -n 1p "$D/git")" "$cwd"
  eq "$n: it starts clean" "$(cat "$D/status")" ""
  out=$(cat "$D/files")
  for f in CLAUDE.md .gitignore .kit/mock.conf AGENTS.md lib/a.sh .claude/agents/ .claude/skills/; do has "$n: $f is committed" "^${f//./\\.}"; done
  eq "$n: .agent/ and worktrees are ignored" "$(grep -cE '^/?\.agent/$|^/?\.claude/worktrees/$' "$D/repo/.gitignore")" 2
  c=$(cat "$D/repo/CLAUDE.md")
  for f in CORE-RULES WORKFLOW-RULES; do
    if [[ "$c" == *"$(cat "$WORK/old/text/rules/$f.md")"* ]]; then ok; else out=$f; bad "$n: CLAUDE.md holds that ref's $f, rendered (R11)"; fi
  done
  out=$c; has "$n: the older text" OLDRULE; hasnt "$n: and nothing of the newer" NEWRULE
  eq "$n: that ref's agents, rendered" "$(cat "$D"/repo/.claude/agents/*.md | sort | sha256sum)" "$(cat "$WORK"/old/text/agents/*.md | sort | sha256sum)"
  eq "$n: in files named for the agents" "$(cd "$D/repo/.claude/agents" && printf '%s\n' *)" "$(printf '%s\n' mw-implementer.md mw-planner.md mw-reviewer.md mw-test-writer.md mw-verifier.md)"
  for f in status:mw-status verify:verify; do
    eq "$n: the skill ${f#*:} in a directory of its name" "$(cat "$D/repo/.claude/skills/${f#*:}/SKILL.md" 2>&1)" "$(cat "$WORK/old/text/skills/${f%:*}/SKILL.md")"
  done
  p=$(cat "$D/kit-status"); if [[ "$p" == */bin/kit-status && "$p" != "$S/src/"* && "$p" != "$CORE/"* && "$p" != "$cwd"/* ]]; then ok; else out=$p; bad "$n: kit-status is the ref's, outside the repo and the checkout"; fi
  out=$(cat "$D/env"); has "$n: that bin comes first on PATH" "^PATH=${p%/kit-status}:"
  has "$n: with the ref's own mock kit" "^KIT_ADAPTER=${p%/bin/kit-status}/tests/mocks/web/kit/adapter\.conf\$"
  hasnt "$n: nothing in the environment names the task or the checkout" "^(PATH|OLDPWD)=.*($A|$B)|^[^=]*=.*($A|$B|$S/src)"
  out=$(cat "$D/version"); has "$n: it's that ref's version" 'agent-kit-core 70\.70\.70'
  out=$(cat "$D/kit-status.out"); hasnt "$n: kit-status takes the repo for an enabled one" 'enabled|mock-enable'
  p=$(cat "$D/mock-verify"); if [[ -n "$p" && "$p" != "$cwd"/* && "$p" != "$S/src/"* ]]; then ok; else out=$p; bad "$n: mock-verify is on PATH, outside the repo"; fi
  for m in fast full; do out=$(cat "$D/mv.$m"); has "$n: mock-verify $m runs checks.sh" '^checked$'; has "$n: and passes" "VERIFY $m: PASS"; done
  for m in fast full diff paths; do eq "$n: mock-verify $m exits 0" "$(cat "$D/mv.$m.rc")" 0; if [[ -s "$D/mv.$m" ]]; then ok; else bad "$n: mock-verify $m says something"; fi; done
  out=$(cat "$D/mv.paths"); has "$n: paths names the base branch, which the reviewer's text looks for" 'base branch:? *main'
  out=$(cat "$D/mv.red"); has "$n: mock-verify on a red repo says FAIL" 'FAIL'; hasnt "$n: and nothing like a pass" 'VERIFY [a-z0-9]+: PASS'
  if [[ "$(cat "$D/mv.red.rc")" != 0 ]]; then ok; else bad "$n: and doesn't exit 0"; fi
  eq "$n: an agent can commit, whatever the user's git settings" "$(cat "$D/commit.rc")" 0
  out=$(cat "$D/log" "$D/cwd"; tr '\0' '\n' < "$D/argv"); hasnt "$n: no path, branch, commit or argument names a task" 'zq-|CHECKSMARK'
  out=$(cat "$D/names"); hasnt "$n: no name it can reach gives a task away" 'zq-|/task\.json$|/grade\.sh$|/hidden(/|$)|\.tar'
  eq "$n: nor any file (hidden tests, graders, plans)" "$(cat "$D/leaks")" ""
  if grep -qF "$cwd/lib/a.sh" "$D/names"; then ok; else out=$(head "$D/names"); bad "$n: the control: the search did see the repo"; fi
done
eq "a task without a change/ starts on main, one commit" "$(sed -n 2,3p "$S/log/$na/git")" $'main\n1'
eq "one with a change/ starts on its branch, one commit further" "$(sed -n 2,3p "$S/log/$nb/git")" $'ship/notes\n2'
eq "and that commit is the change alone" "$(cat "$S/log/$nb/last")" lib/b.sh
eq "agent-state/ is copied to .agent/" "$(cat "$S/log/$nb/repo/.agent/tmp/note.md" 2>&1)" "a note"

# facts.json, the final message, and the grader's cores
eq "each try is graded once" "$(find "$S/graded" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l)" 2
for G in "$S"/graded/*; do
  repo=$(sed -n 2p "$G/args"); n=$na; [[ "$repo" != "$(cat "$S/log/$nb/cwd")" ]] || n=$nb
  id=$A; [[ $n == "$na" ]] || id=$B
  eq "$id: the grader gets the repo, its hidden files and this checkout" "$(cat "$G/args")" "$(printf '%s\n' 4 "$(cat "$S/log/$n/cwd")" "$S/src/tools/eval/tasks/$id/hidden" "$S/src")"
  eq "$id: and the ref's core, which works" "$(cat "$G/version"; grep -o '^agent-kit-core .*' "$G/kit-info")" $'70.70.70\nagent-kit-core 70.70.70'
  eq "$id: the final message is the last result's" "$(cat "$G/final")" $'all good\nFINALMARK'
  eq "$id: facts: the starting commit" "$(jq -r .start_commit "$G/facts")" "$(cat "$S/log/$n/head")"
  eq "$id: facts: the agents the main session launched" "$(jq -c '.agents | sort' "$G/facts")" '["Explore","mw-implementer"]'
  eq "$id: facts: what it edited, from the repo's top, without its subagents' edits" "$(jq -c --arg d "$(cat "$S/log/$n/cwd")" '.edited | unique | map(sub("^" + $d; "<repo>")) | sort' "$G/facts")" \
    "$(jq -nc --arg u "$(realpath -m "$(cat "$S/log/$n/cwd")/../../../up.sh")" '["<repo>-other/x.sh", $u, "docs/b.md", "lib/a.sh", "lib/c.sh", "n.ipynb"] | sort')"
done

# the result file
eq "the file's own fields" "$(res full '[.schema, .label, .core_commit, .harness_commit, .cli_version, .models, .tries, (.tasks | sort)]')" \
  "[1,\"full\",\"$old_sha\",\"$head_sha\",\"2.1.358\",[\"claude-model-a\",\"claude-model-b[1m]\"],1,[\"$A\",\"$B\"]]"
eq "tasks_sum is a checksum" "$(res full '.tasks_sum | test("^[0-9a-f]{64}$")')" true
"$S/src/tools/agent-eval.sh" size --core old > "$WORK/size" 2>&1
eq "text_bytes is what size says of that ref (R9)" "$(res full .text_bytes)" "$(awk '$1 == "total" { print $2 }' "$WORK/size")"
spent full full
for id in "$A" "$B"; do
  eq "$id: the record: last cost, first and largest usage, tool results in characters / 4" \
    "$(res full ".records[] | select(.task == \"$id\") | [.try, .state, .check, .usd, .start_tokens, .peak_tokens, .tool_result_tokens, .models]")" \
    '[1,"passed",null,0.25,600,2001,110,["claude-model-a","claude-model-b[1m]"]]'
  eq "$id: whole seconds by the harness's own clock" "$(res full ".records[] | select(.task == \"$id\") | .seconds | . == floor and . >= 2 and . < 200")" true
done
eq "a record holds these fields only" "$(res full '[.records[] | keys] | unique')" '[["check","models","peak_tokens","seconds","start_tokens","state","task","tool_result_tokens","try","usd"]]'
private() {  # private <name> <tag>: no text of a session, a task or a grader in the results or the output (R18)
  eq "$1: no text in the results (R18)" "$(grep -rlaE 'MARK' "$S/src/.agent" 2>/dev/null)" ""
  hasnt "$1: nor in the output" 'MARK'
}
private full one
eq "only .agent/eval/ is written" "$(ls -A "$S/src/.agent")" eval
eq "no temporary file stays there" "$(find "$S/src/.agent/eval" -type f ! -name '*.json')" ""

at keep one; code "--keep: a complete sweep exits 0, and an answer in other words still shows the marker" 0; private keep one
kept=$(grep -oE "$S/t/[^ ,;:'\"]+" <<<"$out" | head -n 1)
if [[ -n "$kept" && -d "$kept" ]] && grep -rq KEPTMARK "$kept" 2>/dev/null; then ok; else bad "--keep says where the streams are"; fi
if [[ -n "$(find "${kept:-/nowhere}" -type d -name .git 2>/dev/null)" ]]; then ok; else bad "and keeps the scratch repos"; fi

# ---- how a try ends (R16)
at kinds one; code "a sweep with tries not run exits 1" 1; has "and says it's incomplete" 'incomplete'; private kinds one; clean_tmp kinds one; spent kinds kinds
eq "one ending doesn't stop the others" "$(tries)" 16
by() { res kinds "[.records[] | select(.task == \"$A\" and .usd == $1) | [.state, .check]]"; }
eq "a grader's PASS" "$(by 1)" '[["passed",null]]'
eq "a grader's FAIL, with its check" "$(by 2)" '[["failed","hidden-tests"]]'
eq "an API error is not run" "$(by '5' | jq -c 'map(.[0])')" '["not-run"]'
eq "a try that hit its own dollar limit" "$(by 6)" '[["failed","over-budget"]]'
eq "an agent that deleted its repo" "$(by 7)" '[["failed","repo-gone"]]'
eq "a lost login is not run" "$(by '8' | jq -c 'map(.[0])')" '["not-run"]'
eq "exit 127 and a stream with no result are not run" "$(by '0' | jq -c 'map(.[0])')" '["not-run","not-run"]'
eq "the harness's time limit is the agent's failure, but not when the API was failing" \
  "$(res kinds '[.records[] | select(.task == "zq-gamma") | [.state, (if .state == "failed" then .check else null end)]] | unique')" '[["failed","time-limit"],["not-run",null]]'
eq "and only one of them hit it" "$(res kinds '[.records[] | select(.check == "time-limit")] | length')" 1

at limit one; code "a usage limit: exits 1" 1; has "says it's the limit" '[Uu]sage limit'; has "and that the sweep is incomplete" incomplete; private limit one; clean_tmp limit one
eq "nothing more is launched after it" "$(sed -n '1,3p' "$S/log/sessions" | cut -d' ' -f2 | tr '\n' ' '; jq -c '[.records[].state] | sort' "$S/one.json")" "check $A $A [\"not-run\",\"passed\"]"
at limit cmp1; code "compare refuses that sweep" 2; has "as incomplete" incomplete
at limit two; code "the same command finishes it (R17)" 0; private limit two
eq "with only the not-run and the missing tries" "$(sed -n '4,$p' "$S/log/sessions" | grep -c "$A")" 3
eq "one record a try" "$(res limit '[.records[] | [.try, .state]] | sort')" '[[1,"passed"],[2,"passed"],[3,"passed"],[4,"passed"]]'
spent "the spend holds the not-run try's too" limit
at limit three; code "a complete sweep run again exits 0" 0; eq "and starts no try" "$(tries)" 5
at limit cmp2; if [[ "$rc" == 0 || "$rc" == 1 ]]; then ok; else bad "compare accepts the finished file (exit $rc)"; fi

at broken one; code "a broken grader exits 1" 1; has "it's called that" 'grader'; has "and named" "$A"; private broken one; clean_tmp broken one
eq "it stops the sweep" "$(tries)" 1; eq "and the try has no verdict" "$(res broken '[.records[] | select(.state != "not-run")]')" '[]'

# ---- the cap (R15)
at cap one; code "the cap: exits 1" 1; has "names the flag to raise" '--max-usd'; has "is incomplete" incomplete; clean_tmp cap one
eq "the check counts, and a spend that equals the cap has reached it" "$(cat "$S/one.n"; jq -c '[.spent_usd, (.records | length)]' "$S/one.json")" $'3\n[2,2]'
at cap two; code "the same cap again: refused" 2; has "names the flag again" '--max-usd'; eq "an earlier run's spend counts" "$(cat "$S/two.n")" 2
at cap three; code "a higher cap finishes it" 0; eq "with the two that were missing" "$(tries)" 4; spent cap cap
at capjobs one; code "a cap reached beside a running try: exits 1" 1; has "the default cap is 60" '--max-usd'
eq "no further try starts, and the running one finishes" "$(tries) $(res capjobs '[.records[].state]')" '2 ["passed","passed"]'

# ---- --jobs (R10)
peak() { sort -n "$S/log/peak" 2>/dev/null | tail -n 1 | tr -d ' '; }
at jobs one; code "the defaults: every task, three tries" 0; eq "which makes six" "$(count "$A\$") $(count "$B\$")" "3 3"; eq "three at once" "$(peak)" 3
at jobs4 one; code "--jobs 4" 0; eq "four at once" "$(peak)" 4
at jobs1 one; code "--jobs 1" 0; eq "one at a time" "$(peak)" 1

# ---- the isolation check (R13)
for i in "${!leaks[@]}"; do
  IFS='|' read -r name says _ <<<"${leaks[i]}"
  at "leak$i" one; refused "isolation: $name" "$says"; eq "isolation: $name: one session" "$(count .)" 1; hasnt "isolation: $name: the answer isn't repeated" 'MARK'
  if [[ "$out" == *$'\e'* ]]; then bad "isolation: $name: no escape sequence is printed"; else ok; fi
  eq "isolation: $name: no record" "$(find "$S/src/.agent" -type f 2>/dev/null)" ""
done

# ---- refusals before any session
for f in "${flags[@]}"; do at "flag$f" one; refused "a --help without $f" "(^|[^a-z-])$f([^a-z-]|\$)"; eq "a --help without $f: no session" "$(count .)" ""; done
for i in "${!vars[@]}"; do
  at "var$i" one; code "${vars[i]} refuses (R14)" 2; if [[ -n "$err" ]]; then ok; else bad "${vars[i]}: says why"; fi
  eq "${vars[i]}: the CLI isn't called at all" "$(ls -A "$S/log")" ""; eq "${vars[i]}: nothing is written" "$(ls -A "$S/src/.agent" 2>/dev/null)" ""
done
for i in "${!usage[@]}"; do
  at usage "u$i"; code "usage: '${usage[i]}' exits 2" 2; if [[ -n "$err" ]]; then ok; else bad "usage: '${usage[i]}' says why"; fi
done
at usage u0; eq "no usage error starts a session" "$(count .)" ""; eq "or writes a result" "$(ls -A "$S/src/.agent" 2>/dev/null)" ""
at nobwrap one; refused "no working bwrap (R20)" bwrap; eq "no working bwrap: no session" "$(count .)" ""
at down one; refused "a CLI that can't start" .
for d in plain vendored; do at "$d" one; refused "$d: not the core's own repo (R29)" "core's own repo"; eq "$d: no session" "$(count .)" ""; done

# ---- a label that's there already (R17)
kept_records() { eq "$1: what was finished stays" "$(res re "$2")" "$(jq -c "$2" "$S/before.json")"; }
at resume one; code "the starting point is incomplete" 1; eq "with one try to run" "$(res re '[.records[].state] | sort')" '["not-run","passed"]'
at re-same one; code "the neighbour: the same sweep, other --jobs and --max-usd" 0; eq "runs the one that's missing" "$(tries)" 1
for c in 'commit:commit|core' 'tasks:tasks?' 'tries:tries' 'checksum:checksum|tasks' 'version:2\.1\.359|version' 'model:[Mm]odel'; do
  at "re-${c%%:*}" one; refused "another ${c%%:*}" "${c#*:}"; kept_records "another ${c%%:*}" 'del(.spent_usd)'
done
at re-version one; has "it names both versions" '2\.1\.358.*2\.1\.359|2\.1\.359.*2\.1\.358'
for c in badrecord hostilerecord badlabel; do
  at "re-$c" one; f=$(cat "$S/file"); [[ $c != badlabel ]] || f="$S/src/.agent/eval/re.json"
  has "$c: the file is named" "$(basename "$f" | sed 's/\./\\./g')"
  if [[ "$rc" == 2 ]]; then eq "$c: refused, so no try starts" "$(tries)" "$([[ -s "$S/log/sessions" ]] && echo 0)"
  else code "$c: or the try is run again" 0; eq "$c: with the missing one" "$(tries)" "$([[ $c == badlabel ]] && echo 1 || echo 2)"; fi
done

# ---- an interrupt
for sig in TERM INT; do
  at "stop$sig" one; if [[ "$rc" =~ ^[1-9][0-9]*$ ]]; then ok; else bad "$sig: it ends, and not with 0 (exit $rc)"; fi
  eq "$sig: three sessions were running" "$(wc -l < "$S/pids")" 3
  eq "$sig: none is left, nor what they started, one that ignores TERM included" "$(cat "$S/survivors")" ""
  if [[ -s "$S/term" ]]; then ok; else bad "$sig: they were asked to stop first"; fi
  eq "$sig: a session it didn't start goes on" "$(cat "$S/by.alive")" yes
  eq "$sig: the finished try stays, and no other is recorded as finished" "$(jq -c '[.records[] | select(.state != "not-run") | .state]' "$S/one.json" 2>&1)" '["passed"]'
  clean_tmp "$sig" one
done
at stopTERM two; code "after an interrupt the same command finishes" 0
eq "with only the four that are missing" "$(sed -n "$(( $(wc -l < "$S/one.sessions") + 1 )),\$p" "$S/log/sessions" | grep -c "$A")" 4
eq "each try once" "$(res stop '[.records[] | [.try, .state]] | sort')" '[[1,"passed"],[2,"passed"],[3,"passed"],[4,"passed"],[5,"passed"]]'

# ---- hostile values in a stream (R18)
at hostile one; private hostile one
if [[ -e "$canary" ]]; then out="it ran"; bad "nothing in a stream, a record or an argument runs"; else ok; fi
eq "every try is recorded" "$(res hostile '.records | length')" 5
eq "every number is one" "$(res hostile '[.spent_usd, (.records[] | .usd, .seconds, .start_tokens, .peak_tokens, .tool_result_tokens)] | all(type == "number" and . >= 0 and . <= 1e12)')" true
eq "a negative cost doesn't lower the spend" "$(res hostile '.spent_usd >= 3')" true
eq "only model ids are kept as models" "$(res hostile '[.models[] | select(test("^claude-model-[ab]$") | not)]')" '[]'
at hostile cmp; hasnt "compare can read the file" "not valid|not one JSON|can't read"

# ---- the ten real tasks, once each: real files, prompts, settings and graders; a stubbed CLI and bwrap, and canned results
at ten one; code "the ten tasks: exits 0" 0; hasnt "no grader is broken" '[Bb]roken'
eq "every one is set up, started, graded and passes" "$(res ten '[.records[] | [.task, .try, .state, .check]] | sort')" "$(printf '%s\n' "${IDS[@]}" | jq -R '[., 1, "passed", null]' | jq -sc sort)"
at ten cmp; if [[ "$rc" == 0 || "$rc" == 1 ]]; then ok; else bad "compare accepts it (exit $rc)"; fi
S="$WORK/s/ten"
for id in "${IDS[@]}"; do
  n=$(num_of "$id"); D="$S/log/${n:-none}"
  eq "$id: starts clean, on the branch it names" "$(cat "$D/status"; sed -n 2p "$D/git")" "$(jq -r '.branch // "main"' "$CORE/tools/eval/tasks/$id/task.json")"
  a=$(jq -r '.agent // empty' "$CORE/tools/eval/tasks/$id/task.json")
  expect_args "$id" "${n:-none}" "${a:+mw-$a}" "$(jq -r .prompt "$CORE/tools/eval/tasks/$id/task.json")"
  settings "$id" "${n:-none}" "$(jq -c .allow "$CORE/tools/eval/tasks/$id/task.json")"
  out=$(cat "$D/names" "$D/log" "$D/cwd"); hasnt "$id: no name an agent can reach gives a task away" "[/ -]($(IFS='|'; echo "${IDS[*]}"))([/. -]|\$)|/task\.json|/grade\.sh|/hidden(/|\$)|\.tar"
  eq "$id: nor any file" "$(cat "$D/leaks")" ""
  if [[ -f "$D/ks.rc" ]]; then out=$(cat "$D/ks"); rc=$(<"$D/ks.rc"); code "$id: kit-status works for the agent" 0; fi
done
finish
