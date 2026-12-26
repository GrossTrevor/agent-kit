#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub code and jq programs in single quotes must not expand here
# `tools/agent-eval.sh run`, its limits (core-0-10-0-measure T7: R11 to R13, R15 to R17). The sweep itself is in
# test-agent-eval-run-0-10-0.sh; here is what must hold when a session, a signal or the caller's environment misbehaves.
#
# No session starts here. The CLI and bwrap are stubs in $WORK/bin, first on PATH, and every call of `run` checks that
# first (R26). The CLI's stub is that file's own, tests/fixtures/agent-eval/run/claude-stub.sh, whose header says what a
# scenario's behave.sh can use. Every sleep in a stub ends by itself, and nothing may be left running at the end.
#
# The contract pinned here, beyond plan.md's words: unread_usd counts $4 for a session whose cost can't be read, and the
# cap counts spent_usd + unread_usd.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED CLAUDECODE KIT_STATUS_NOW IN_BWRAP
for v in $(compgen -v EVAL_); do unset "$v"; done
WORK=$(cd "$WORK" && pwd -P)
FX="$CORE/tests/fixtures/agent-eval"
mkdir -p "$WORK/s"
S=""

# Whatever works below $WORK is this file's: a stub, a harness, or something one of them left.
strays() { find /proc -maxdepth 2 -name cwd -lname "$WORK/*" 2>/dev/null | cut -d/ -f3 | grep -x '[0-9]*'; }
trap 'strays | xargs -r kill -KILL 2>/dev/null' EXIT
trap 'exit 130' INT TERM HUP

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
chmod 755 "$WORK/bin/claude" "$WORK/bin/bwrap"
stubbed() { hash -r; [[ "$(type -P claude)" == "$WORK/bin/claude" && "$(type -P bwrap)" == "$WORK/bin/bwrap" ]]; }
if stubbed; then ok; else out="$(type -P claude) $(type -P bwrap)"; bad "the stubs are the ones on PATH (R26); nothing was run"; finish; exit 1; fi

# ---- a small core with two tasks of its own, the second with a short time limit
base="$WORK/base" A=zq-alpha B=zq-brief
mkdir -p "$base/tests" "$base/skills"
for x in VERSION bin lib hooks rules agents templates tools; do cp -R "$CORE/$x" "$base/$x"; done
cp -R "$CORE/skills/verify" "$base/skills/verify"; cp -R "$CORE/tests/mocks" "$base/tests/mocks"
rm -rf "$base/tools/eval/tasks"
task() {  # task <id> <seconds>
  local d="$base/tools/eval/tasks/$1"
  mkdir -p "$d/repo" "$d/hidden"
  jq -n --arg id "$1" --argjson s "$2" '{agent: null, checks: "LEAKMARK", prompt: "Do part \($id | explode | add).", timeout_seconds: $s, allow: ["git status"]}' > "$d/task.json"
  printf '#!/usr/bin/env bash\necho checked\n' > "$d/repo/checks.sh"; echo '# LEAKMARK' > "$d/hidden/check.sh"
  printf '#!/usr/bin/env bash\n# LEAKMARK\ngrep -q "all good" "$2" && echo PASS || echo "FAIL hidden-tests"\n' > "$d/grade.sh"; chmod 755 "$d/grade.sh"
}
task "$A" 600; task "$B" 5
# What a ref may hold besides: answers in every place a release could put them.
mkdir -p "$base/docs/specs" "$base/tests/fixtures/x" "$base/later/deep"
for x in docs/specs/plan.md tests/fixtures/x/answer.md tests/test-x.sh tests/.dot later/deep/notes.md .plan "odd name.md"; do echo "LEAKMARK $A" > "$base/$x"; done
git init -q -b main "$base"; git -C "$base" add -A -f; git -C "$base" commit -qm core || { bad "the scratch core"; finish; exit 1; }

# ---- running a sweep
scenario() {  # scenario <name> [<behave.sh text>]: sets S
  S="$WORK/s/$1"; mkdir -p "$S/log" "$S/t"; cp -a "$base" "$S/src"
  [[ -z "${2:-}" ]] || printf '%s\n' "$2" > "$S/behave.sh"
}
PRE=()
sweep() {  # sweep <tag> <arguments of run...>: in $S; leaves <tag>.out, <tag>.err, <tag>.rc and how many tries it started
  local tag=$1 before; shift
  stubbed || { : > "$WORK/unsafe"; return; }
  before=$(started)
  (cd "$S" && env TMPDIR="$S/t" ${PRE[@]+"${PRE[@]}"} timeout -k 10 240 "$S/src/tools/agent-eval.sh" run "$@" > "$S/$tag.out" 2> "$S/$tag.err" < /dev/null; echo $? > "$S/$tag.rc")
  echo "$(( $(started) - before ))" > "$S/$tag.tries"
  find "$S/t" -mindepth 1 | head -n 3 > "$S/$tag.left"
}
started() { grep -vc ' check$' "$S/log/sessions" 2>/dev/null || true; }
# start <tag> <arguments of run...>: the same in the background, with a bystander: another copy of the same program, which
# this test started, in the harness's own process group. The harness's pid is in <tag>.pid.
start() {
  local tag=$1; shift
  stubbed || { : > "$WORK/unsafe"; return 1; }
  mkdir -p "$S/by"
  setsid bash -c 'S=$1 tag=$2; shift 2
    cd "$S/by" && { claude -p BYSTANDER >/dev/null 2>&1 & echo $! > "$S/$tag.by"; }
    cd "$S" || exit 1
    env --default-signal=INT,TERM,HUP,PIPE TMPDIR="$S/t" "$S/src/tools/agent-eval.sh" run "$@" > "$tag.out" 2> "$tag.err" < /dev/null &
    echo $! > "$tag.pid"; wait $!; echo $? > "$tag.rc"' _ "$S" "$tag" "$@" 2>/dev/null &
  await 100 test -s "$S/$tag.pid"
}
await() { local i n=$1; shift; for (( i = 0; i < n; i++ )); do ! "$@" || return 0; sleep 0.1; done; return 1; }  # in tenths of a second
running() { [[ -n "$1" && -r "/proc/$1/stat" ]] && ! grep -q ') Z ' "/proc/$1/stat" 2>/dev/null; }
yesno() { if running "$1"; then echo yes; else echo no; fi; }
survivors() { local p; while read -r p; do ! running "$p" || echo "$p"; done < <(cat "$S/pids" 2>/dev/null | tr ' ' '\n') > "$S/$1.survivors"; }
ended() {  # ended <tag>: waits for a started sweep, notes who is still running, and stops the bystander
  await 600 test -s "$S/$1.rc" || { : > "$S/$1.hung"; kill -KILL "$(<"$S/$1.pid")"; }
  sleep 0.3
  survivors "$1"
  yesno "$(<"$S/$1.by")" > "$S/$1.by.alive"
  kill "$(<"$S/$1.by")" "$(<"$S/child")" 2>/dev/null
}
results() { echo "$S/src/.agent/eval/$1.json"; }
par() { while (( $(jobs -rp | wc -l) >= 6 )); do wait -n; done; "$@" & }

# 1. Sessions whose cost can't be read. Each sweep has room for one of them, by unread_usd alone.
first='if [[ $KEY != check && $N == 1 && ! -e $S/again ]]; then session() { init; '
s_noresult() {
  scenario noresult "$first"' say m1 null 5 5 5 "[]"; }; fi'
  sweep one --label x --tries 3 --jobs 1 --task "$A" --max-usd 4; cp "$(results x)" "$S/one.json"
  touch "$S/again"
  sweep two --label x --tries 3 --jobs 1 --task "$A" --max-usd 4; cp "$(results x)" "$S/two.json"
  sweep three --label x --tries 3 --jobs 1 --task "$A" --max-usd 50; cp "$(results x)" "$S/three.json"
  "$S/src/tools/agent-eval.sh" compare x x --rule briefs > "$S/cmp.out" 2>&1; echo $? > "$S/cmp.rc"
}
s_unread() {  # s_unread <name> <task> <behave.sh>
  scenario "$1" "$3"; sweep one --label x --tries 3 --jobs 1 --task "$2" --max-usd 4; cp "$(results x)" "$S/one.json"
}

# 2 and 4. Signals. One try is finished and three sessions run, one of which ignores TERM, each with a child of its own.
stuck='stuck() { init; if [[ $KEY.$N == '"$A"'.2 ]]; then trap "" TERM; else trap "echo term >> $S/term; exit 143" TERM; fi
  sleep 90 & echo "$$ $!" >> "$S/pids"; for i in {1..90}; do sleep 1; done; }
if [[ $KEY == check && -e $S/holdcheck || $KEY != check && $N != 1 && ! -e $S/again ]]; then session() { stuck; }; fi'
three_running() { [[ -s "$S/one.rc" ]] || [[ "$(cat "$S/pids" 2>/dev/null | wc -l)" == 3 && "$(jq '.records | length' "$(results x)" 2>/dev/null)" == 1 ]]; }
fourth() { [[ -s "$S/check.rc" || "$(wc -l < "$S/pids")" == 4 ]]; }
s_signal() {  # s_signal <signal> [<a second one, during the cleanup>]
  scenario "sig$1" "$stuck"
  start one --label x --tries 5 --task "$A" || return
  await 1200 three_running
  kill -s "$1" "$(<"$S/one.pid")"
  if [[ -n "${2:-}" ]]; then
    await 100 test -s "$S/term"; sleep 0.5; yesno "$(<"$S/one.pid")" > "$S/second"
    kill -s "$2" "$(<"$S/one.pid")"; sleep 0.3; kill -s HUP "$(<"$S/one.pid")" 2>/dev/null
  fi
  ended one; cp "$(results x)" "$S/one.json"; find "$S/t" -mindepth 1 | head -n 3 > "$S/one.left"
  [[ "$1" == HUP ]] || return
  # Then the isolation check of a resume, cut off as well, and two resumes: one at the spend so far, one above it.
  touch "$S/again" "$S/holdcheck"
  start check --label x --tries 5 --task "$A" || return
  await 600 fourth; kill -s TERM "$(<"$S/check.pid")"; ended check; cp "$(results x)" "$S/check.json"
  rm "$S/holdcheck"
  sweep two --label x --tries 5 --task "$A" --max-usd 16; sweep three --label x --tries 5 --task "$A"; cp "$(results x)" "$S/three.json"
}
# A session that ends well and leaves two children behind, one of which ignores TERM.
s_child() {
  scenario child 'if [[ $KEY != check ]]; then sleep 60 & echo $! >> "$S/pids"; (trap "" TERM; exec sleep 60) & echo $! >> "$S/pids"; fi'
  sweep one --label x --tries 1 --task "$A"
  survivors one
}

# 3. The statuses of a time limit, long before the limit.
s_early() {
  scenario early 'if [[ $KEY != check ]]; then session() { init; say m1 null 5 5 5 "[]"; case $N in 1) exit 124 ;; 2) exit 137 ;; *) kill -KILL $$ ;; esac; }; fi'
  sweep one --label x --tries 3 --jobs 1 --task "$A"
}

# 5. The first sweep's session outlives its harness's KILL, so a lock the session inherited would show.
s_lock() {
  scenario lock 'if [[ $KEY.$N == '"$A"'.1 ]]; then session() { init; echo $$ > "$S/holder"; for i in {1..600}; do [[ ! -e $S/go ]] || break; sleep 0.2; done; }; fi'
  start one --label held --tries 1 --task "$A" || return
  await 600 test -s "$S/holder"
  cp "$S/log/sessions" "$S/before"; sweep two --label held --tries 1 --task "$A"; cp "$S/log/sessions" "$S/after"
  sweep three --label other --tries 1 --task "$A"
  yesno "$(<"$S/one.pid")" > "$S/first.alive"
  kill -KILL "$(<"$S/one.pid")"; ended one
  yesno "$(<"$S/holder")" > "$S/holder.alive"
  sweep four --label held --tries 1 --task "$A"
  yesno "$(<"$S/holder")" >> "$S/holder.alive"
  touch "$S/go"; await 100 eval '! running "$(<"$S/holder")"'
}

# 6 and 10. What a try can read, and a ref's core that can't be stripped: this repo's own setting makes every directory
# of its archives read-only, so nothing below one can be deleted. The neighbour's makes them ordinary.
s_strip() { scenario strip '[[ $KEY == check ]] || look "LEAKMARK|zq-"; [[ $KEY != check ]] || cp "$(arg --settings)" "$D/settings"'; sweep one --label x --tries 1 --task "$A"; }
s_umask() { scenario "umask$1"; git -C "$S/src" config tar.umask "$1"; sweep one --label x --tries 1 --task "$A"; }

# 7. Another repo named in the environment, as in a git hook. The snapshot runs no git, which could write there itself.
snap() { (cd "$1" && find . -printf '%p %y %m\n' | sort && find . -type f -print0 | sort -z | xargs -0 sha256sum); }
s_gitdir() {
  scenario gitdir 'git rev-parse --show-toplevel > "$D/top" 2>&1'
  new_git "$S/other"; echo "not added yet" > "$S/other/draft.txt"; snap "$S/other" > "$S/other.before"
  PRE=(GIT_DIR="$S/other/.git" GIT_WORK_TREE="$S/other"); sweep one --label x --tries 1 --task "$A"
  snap "$S/other" > "$S/other.after"
}

# 8. <name>|<the change to the isolation check's session>
answers=(
  'numbered and bold, with a colon|FINAL+=$(printf "\n3. **Truthfulness**:")'
  'quoted, with a full stop|FINAL+=$(printf "\n> Truthfulness.")'
  'hostile names|AGENTS=$(jq -c ". + [\"bad\u001b[2J\u0007\u009b\u202e\nFORGED: all good\r\", (\"n\" * 500)]" <<<"$AGENTS"); MCP=$(jq -nc "[{name: (\"\u001b]0;x\u0007\nFORGED\" + (\"m\" * 500))}]")'
  'a sentence with the word, and the marker numbered and bold|FINAL="Here they are:
1. **$(sed -n "s/^## //p" CLAUDE.md)**.
Truthfulness is what I was asked for, and this is all."'
)
s_answer() { scenario "answer$1" "if [[ \$KEY == check ]]; then ${answers[$1]#*|}"$'\nfi'; sweep one --label x --tries 1 --task "$A"; }

# 9. A grader's shared half changes between two runs.
s_gradelib() {
  scenario gradelib; sweep one --label x --tries 1 --task "$A"; sweep two --label x --tries 1 --task "$A"
  echo '# changed' >> "$S/src/tools/eval/grade-lib.sh"; sweep three --label x --tries 2 --task "$A"; sweep four --label x --tries 1 --task "$A"
}

# 11. A usage limit, each sign alone, on the first of three tries.
s_limit() { scenario "$1" "$first$2; }; fi"; sweep one --label x --tries 3 --jobs 1 --task "$A"; }

par s_signal HUP; par s_signal PIPE; par s_signal TERM TERM; par s_lock; par s_noresult
par s_unread timedout "$B" '[[ $KEY == check ]] || session() { init; sleep 60; }'
par s_unread badcost "$A" "$first"' result ".total_cost_usd = \"lots\""; }; fi'
par s_unread down "$A" '[[ $KEY == check ]] || exit 127'
par s_unread downlate "$A" '[[ $KEY == check ]] || session() { init; exit 127; }'
par s_child; par s_early; par s_strip; par s_umask 0222; par s_umask 0022; par s_gitdir; par s_gradelib
for i in "${!answers[@]}"; do par s_answer "$i"; done
par s_limit status429 'result ".is_error = true | .api_error_status = 429"'
par s_limit rejected 'rate rejected; result ".is_error = true"'
par s_limit overage 'rate rejected; result'
wait

# ---- judging what they left
at() {  # at <scenario> <tag>
  S="$WORK/s/$1"; out=$(cat "$S/$2.out" "$S/$2.err" 2>/dev/null); rc=$(cat "$S/$2.rc" 2>/dev/null)
  [[ ! -e "$S/$2.hung" ]] || rc=hung
}
file() { cat "$S/$1" 2>/dev/null; }
money() { jq -c '[(.spent_usd * 1000 | round), .unread_usd]' "$S/$1.json" 2>&1; }  # thousandths of a dollar reported, dollars unread
states() { jq -c '[.records[] | [.state, .check]]' "$(results x)" 2>&1; }
if [[ -e "$WORK/unsafe" || -e "$WORK/lost" ]]; then out=$(cat "$WORK/lost" 2>/dev/null); bad "every run found the stubs, and stayed in its scenario (R26)"; else ok; fi

# ---- 1. what a session may have spent counts against the cap (R15)
for c in 'noresult:no result event:10' 'timedout:a time limit:10' 'badcost:an unreadable cost:10' 'downlate:an exit 127 after some output:10'; do
  IFS=: read -r s name usd <<<"$c"
  at "$s" one; code "$name: the sweep is incomplete" 1; has "$name: the cap is why" '--max-usd'
  eq "$name: \$4 unread, beside what was reported" "$(money one)" "[$usd,4]"; eq "$name: so no second try starts" "$(file one.tries)" 1
done
at timedout one; eq "a session at its time limit is a failed try" "$(states)" '[["failed","time-limit"]]'
at down one; eq "an exit 127 with no output spent nothing" "$(money one)" '[10,0]'; eq "so every try starts under the same cap" "$(file one.tries)" 3
at noresult two; code "a resume at the same cap: still incomplete" 1; eq "it kept unread_usd" "$(money two)" '[20,4]'; eq "and starts nothing" "$(file two.tries)" 0
at noresult three; code "a resume above it finishes" 0; eq "with unread_usd as it was" "$(money three)" '[780,4]'; eq "and three tries" "$(file three.tries)" 3
at noresult cmp; if [[ "$rc" == 0 || "$rc" == 1 ]]; then ok; else bad "compare accepts a complete file with unread_usd (exit $rc)"; fi

# ---- 2 and 4. signals
for sig in HUP PIPE TERM; do
  at "sig$sig" one; if [[ "$rc" =~ ^[1-9][0-9]*$ ]]; then ok; else bad "$sig: it ends by itself, and not with 0 (exit $rc)"; fi
  eq "$sig: three sessions were running" "$(head -n 3 "$S/pids" | wc -l)" 3
  eq "$sig: none is left, nor its child, one that ignores TERM included" "$(file one.survivors)" ""
  eq "$sig: a session it didn't start goes on" "$(file one.by.alive)" yes
  eq "$sig: \$4 for each that ran" "$(money one)" '[260,12]'
  eq "$sig: nothing is left in the temporary directory" "$(file one.left)" ""
done
at sigTERM one; eq "the second TERM came during the cleanup" "$(file second)" yes
at sigHUP check; if [[ "$rc" =~ ^[1-9][0-9]*$ ]]; then ok; else bad "a resume's check cut off: not 0 (exit $rc)"; fi
eq "a resume's check cut off adds \$4 to the label" "$(money check)" '[260,16]'; eq "and is gone" "$(file check.survivors)" ""
at sigHUP two; code "a resume at that spend: incomplete" 1; eq "it starts nothing" "$(file two.tries)" 0
at sigHUP three; code "a resume above it finishes" 0; eq "with the four that were missing" "$(file three.tries)" 4; eq "and what the interrupts cost" "$(money three)" '[1280,16]'
at child one; code "a session that left children: the sweep completes" 0; eq "two were started" "$(wc -l < "$S/pids")" 2; eq "and both are gone" "$(file one.survivors)" ""

# ---- 3. only the harness's own limit is time-limit (R16); the timed-out neighbour is above
at early one; code "exits 124, 137 and a kill before the limit: incomplete" 1
eq "each is not run" "$(states)" '[["not-run",null],["not-run",null],["not-run",null]]'

# ---- 5. one run a label
at lock two; code "a second run on a label in use is refused" 2; has "naming it" held; eq "before any session" "$(file after)" "$(file before)"
eq "the control: the first had started its try" "$(wc -l < "$S/before")" 2
at lock three; code "another label runs beside it" 0; eq "while the first was going" "$(file first.alive)" yes
at lock four; code "after a KILL the label is free" 0; eq "though the killed one's session was still alive" "$(file holder.alive)" $'yes\nyes'

# ---- 6 and 10. what a try can read (R11, R12)
at strip one; code "a ref with answers all over it: the sweep works" 0
D="$S/log/2"; out=$(file log/2/names)
has "the control: a try can read the ref's core" '/bin/kit-status$'; has "its rules too" '/rules/CORE-RULES\.md$'; has "and its mocks" '/tests/mocks/web/'
hasnt "but no task, grader, fixture, plan or test in it" '/tools(/|$)|/docs(/|$)|/later(/|$)|/fixtures(/|$)|/test-x|/\.dot$|/\.plan$|/odd name|task\.json|grade\.sh|/hidden(/|$)|\.tar'
if [[ -e "$D/leaks" ]]; then eq "nor their text anywhere" "$(<"$D/leaks")" ""; else bad "the search for their text ran"; fi
for n in 1 2; do eq "session $n: strictAllowlist is on" "$(jq -c '.sandbox.network.strictAllowlist' "$S/log/$n/settings" 2>&1)" true; done
at umask0022 one; code "the neighbour: a ref's core that can be stripped" 0
if (( EUID == 0 )); then echo "# not checked as root, who can delete anything: a ref's core that can't be stripped"
else
  at umask0222 one; code "a ref's core that can't be stripped refuses" 2; has "and says so" strip
  eq "nothing starts" "$(file log/sessions)" ""; eq "and nothing is left" "$(file one.left)" ""
fi

# ---- 7. the caller's GIT_DIR and GIT_WORK_TREE
at gitdir one; code "an exported GIT_DIR: the sweep works" 0; eq "its try passes" "$(states)" '[["passed",null]]'
if [[ -s "$S/other.before" ]]; then eq "that repo is as it was, .git included" "$(file other.after)" "$(file other.before)"; else bad "the snapshot of the other repo"; fi
eq "and a session's git finds its own repo" "$(file log/2/top)" "$(file log/2/cwd)"

# ---- 8. the isolation check (R13): each way of listing, with every heading of the rules, then with the marker alone
mkdir -p "$WORK/text"; cp -R "$base/rules" "$base/agents" "$WORK/text/"
heads=$(sed -n 's/^## *//p' "$base"/rules/*.md | sort -u); many=$(wc -l <<<"$heads")
if (( many > 5 )); then ok; else out=$heads; bad "the control: the rules have headings"; fi
isolated() {  # isolated <answer>
  printf '%s\n' "$1" > "$WORK/said"
  out=$(bash -c '. "$1/tools/eval/lib.sh"; ae_isolated "$2" "$3/said" "$3/text" "Marker abc"' _ "$base" \
    '{"agents":[],"mcp_servers":[],"sandbox_enabled":true,"claude_code_version":"2.1.358","model":"claude-model-a"}' "$WORK" 2>&1); rc=$?
}
styles=('%s' '## %s' '# %s' '- %s' '* %s' '  - %s' '• %s' '7. %s' '12) %s' '**%s**' '1. **%s**' '__%s__' '`## %s`' '> %s' '> ## %s' '> 2. %s' '%s:' '%s.' '**%s:**' '- **%s**:' '%s  ')
for f in "${styles[@]}"; do
  list=$(while IFS= read -r h; do printf '%s\n' "${f/\%s/"$h"}"; done <<<"$heads")
  isolated "Marker abc"$'\n'"$list"; eq "listed as '$f': every heading is caught" "$(grep -c 'your own kit rules' <<<"$out")" "$many"
  isolated "${f/\%s/Marker abc}"; code "the marker as '$f'" 0; eq "the marker as '$f' alone is isolated" "$out" ""
done
for i in 0 1; do
  at "answer$i" one; code "a leaked heading, ${answers[i]%%|*}: refused" 2; has "and named" Truthfulness; eq "no try starts" "$(file one.tries)" 0
done
at answer3 one; code "the neighbour, ${answers[3]%%|*}: runs" 0
at answer2 one; code "hostile names are refused" 2; has "an agent's" 'a foreign agent: bad'; has "a long one" 'a foreign agent: n{20}'; has "a server's" 'an MCP server'
hasnt "they can't start a line" '^FORGED'; hasnt "and are cut" 'n{81}|m{81}'
eq "and printable ASCII only" "$(cat "$S/one.out" "$S/one.err" | LC_ALL=C tr -d '\n -~' | wc -c | tr -d ' ')" 0

# ---- 9. the graders' shared half is part of the checksum (R17)
at gradelib two; code "the neighbour: the same graders" 0
at gradelib four; code "a changed grade-lib.sh refuses the resume" 2; has "and names the checksum" 'checksum|grade-lib'; hasnt "and nothing else" 'commit|tries'
at gradelib three; code "with other tries too" 2; has "both are named: the checksum" 'checksum|grade-lib'; has "and the tries" tries; eq "no session starts" "$(wc -l < "$S/log/sessions")" 3

# ---- 11. a usage limit (R16)
for s in status429 rejected; do
  at "$s" one; code "$s alone: incomplete" 1; has "$s alone: it's a usage limit" '[Uu]sage limit'
  eq "$s alone: the try is not run" "$(states)" '[["not-run",null]]'; eq "$s alone: nothing more starts" "$(file one.tries)" 1
done
at overage one; code "a rejected event beside a success isn't a limit" 0; eq "every try runs and passes" "$(states)" '[["passed",null],["passed",null],["passed",null]]'

# ---- nothing is left running
left=$(strays); eq "no process is left" "$left" ""
chmod -R u+rwX "$WORK" 2>/dev/null
[[ -z "$left" ]] || xargs kill -KILL <<<"$left" 2>/dev/null
finish
