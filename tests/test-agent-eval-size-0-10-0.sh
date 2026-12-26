#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # commands in single quotes run in a child shell, and hostile text must not expand here
# The eval harness's base (core-0-10-0-measure T2: R9, R20, R27, R29): tools/agent-eval.sh `list`, `size` and `--help`,
# and ae_grade, ae_contained and ae_bwrap_probe in tools/eval/lib.sh.
#
# Every case runs a copy of this core in a scratch repo of its own, so it holds in a vendored core with no history, and
# never depends on the real tasks. bwrap is always a stub: it can't start inside a sandbox. The stub records what it was
# asked for, then runs the command unconfined, so only this file's own harmless commands ever go through it.
#
# The contract pinned here, which T3, T4, T5 and T7 build on:
#   list   one line a task, sorted by id: <id> TAB <agent, or "main session"> TAB <checks>. A bad task.json: exit 1, named.
#   size   a line with the commit, then rows of <name> <bytes> <bytes/4, rounded down>, the last one named "total".
#          Names: rules/<file>, agents/<file>, skills/<dir>/SKILL.md. An agent or skill counts its rendered frontmatter
#          `description:` line, key and newline included. Everything comes from the ref, its kit-info and mock included.
#   ae_grade <task dir> <scratch repo> <final message file> <facts.json> <ref core>
#          prints PASS or FAIL <check> and returns 0; a broken grader prints nothing on stdout and returns 3.
#   ae_contained <dir> <command...>
#          runs it at the top of a throwaway copy of <dir>. Returns the command's status; 124 for the time limit
#          (EVAL_CONTAINED_SECONDS) and 125 for a refusal, and a command's own 124 or 125 comes back as 1.
#   ae_bwrap_probe   returns 0 when bwrap works with ae_contained's own arguments.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN EVAL_BWRAP EVAL_CORE EVAL_REF_CORE EVAL_CONTAINED_SECONDS
WORK=$(cd "$WORK" && pwd -P)
TAB=$'\t'
err=""
canary="$WORK/canary"
T="$WORK/t"; mkdir -p "$T"   # the TMPDIR of what's under test, so leftovers show

copy_core() {  # copy_core <dir>: what the harness needs of this core, without the real tasks
  mkdir -p "$1/tests"
  local x
  for x in VERSION bin lib hooks rules agents skills templates tools; do cp -R "$CORE/$x" "$1/$x" || return 1; done
  cp -R "$CORE/tests/mocks" "$1/tests/mocks" || return 1
  rm -rf "$1/tools/eval/tasks"
}
split() {  # split <cmd...>: stdout in $out, stderr in $err, the status in $rc
  out=$(TMPDIR="$T" "$@" 2>"$WORK/err"); rc=$?; err=$(<"$WORK/err")
}
err_has() { if grep -qE -- "$2" <<<"$err"; then ok; else out="stderr: $err"; bad "$1 (wanted /$2/)"; fi; }
no_leftovers() { eq "$1 leaves no temporary files" "$(find "$T" -mindepth 1 | head -n 3)" ""; }
no_canary() { if [[ -e "$canary" ]]; then bad "$1 (it ran)"; rm -f "$canary"; else ok; fi; }
row() { awk -v n="$1" '$1 == n { print $2, $3 }' <<<"$out"; }
want() { printf '%s %s' "$1" "$(( $1 / 4 ))"; }
bytes() { printf '%s' "$1" | wc -c | tr -d ' '; }

src="$WORK/src"
copy_core "$src" || { out="copy failed"; bad "copy the core"; finish; exit 1; }
git init -q -b main "$src"
AE="$src/tools/agent-eval.sh"

# ---- the history: a commit with no core, an old core with other text, a broken one, then this core
commit() { git -C "$src" add -A && git -C "$src" commit -qm "$1" && git -C "$src" tag "$1"; }
mv "$src" "$WORK/full"; git init -q -b main "$src"; echo empty > "$src/README"; commit no-core

old_rule=$'Run {{VERIFY_CMD}}, caf\u00e9.\n{{?WORKSPACE}}never in one repo\nCore {{CORE_VERSION}}, tasks {{TASK_SIZE_NOTE}}.\n'
old_rule_out=$'Run mock-verify, caf\u00e9.\nCore 70.70.70, tasks of the old mock.\n'
old_agent_line=$'description: Plans in docs/specs for mw-planner.\n'
old_skill_line=$'description: Only the old core has this skill.\n'
cp -R "$WORK/full/." "$src/" 2>/dev/null
rm -rf "$src/tools" "$src/rules" "$src/agents" "$src/skills"
mkdir -p "$src/rules" "$src/agents" "$src/skills/gone"
echo 70.70.70 > "$src/VERSION"
sed -i 's/^TASK_SIZE_NOTE=.*/TASK_SIZE_NOTE=of the old mock/' "$src/tests/mocks/web/kit/adapter.conf"
printf '%s' "$old_rule" > "$src/rules/OLD.md"
printf -- '---\nname: {{AGENT_PLANNER}}\n{{!AGENT_IN_WORKTREE}}description: the other variant\n{{?AGENT_IN_WORKTREE}}description: Plans in {{SPECS_DIR}} for {{AGENT_PLANNER}}.\n---\nBody.\ndescription: not the frontmatter\n' > "$src/agents/planner.md"
printf -- '---\nname: gone\n%s---\nBody.\n' "$old_skill_line" > "$src/skills/gone/SKILL.md"
commit old-core
printf 'Names {{NO_SUCH_KEY}}.\n' >> "$src/rules/OLD.md"; commit broken-core

find "$src" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
rm -rf "$WORK/full/.git"; cp -R "$WORK/full/." "$src/"; commit new-core
head_sha=$(git -C "$src" rev-parse HEAD)
old_sha=$(git -C "$src" rev-parse 'old-core^{commit}')

# ---- --help and usage
header() { awk 'NR == 1 { next } !/^#/ { exit } /^# shellcheck / { next } { sub(/^# ?/, ""); print }' "$1"; }
split "$AE" --help; code "--help exits 0" 0
eq "--help prints the header block" "$(grep -v '^shellcheck ' <<<"$out")" "$(header "$AE" 2>/dev/null)"
has "--help names list" 'agent-eval\.sh list'; has "and size with its flag" 'agent-eval\.sh size.*--core'
for a in "" frobnicate --bogus "size --bogus" "size extra" "size --core" "list extra" "list --bogus"; do
  read -ra args <<<"$a"
  split "$AE" ${args[@]+"${args[@]}"}; code "usage: '$a' exits 2" 2; eq "usage: '$a' prints nothing on stdout" "$out" ""
  if [[ -n "$err" ]]; then ok; else bad "usage: '$a' says why"; fi
done

# ---- size: this core's own text (R9), worked out here from the renders
total=0
kinfo() { (cd "$WORK" && KIT_ADAPTER="$src/tests/mocks/web/kit/adapter.conf" "$src/bin/kit-info" render "$1"); }
split "$AE" size; code "size exits 0" 0
size_out=$out
has "size names the commit it measured" "$head_sha"
has "and calls the tokens an estimate" '[Ee]stimate'
n=0
for f in "$src"/rules/*.md; do
  b=$(kinfo "$f" | wc -c); total=$((total + b)); n=$((n + 1))
  eq "size: ${f#"$src/"}" "$(row "${f#"$src/"}")" "$(want "$b")"
done
for f in "$src"/agents/*.md "$src"/skills/*/SKILL.md; do
  b=$(kinfo "$f" | awk '/^---$/ { if (++d == 2) exit } /^description:/' | wc -c); total=$((total + b)); n=$((n + 1))
  if (( b > 13 )); then ok; else out="$f"; bad "the test found a description line"; fi
  out=$size_out; eq "size: ${f#"$src/"}" "$(row "${f#"$src/"}")" "$(want "$b")"
done
out=$size_out
eq "size: the total is all of it" "$(row total)" "$(want "$total")"
eq "size: one row a file and nothing else" "$(grep -cE '^(rules|agents|skills)/' <<<"$out")" "$n"
eq "size: the total comes last" "$(tail -n 1 <<<"$out" | awk '{ print $1 }')" total
no_leftovers size
eq "size changes nothing in the checkout" "$(git -C "$src" status --porcelain)" ""

# HEAD means the commit, whatever the working tree, the caller's adapter or the directory says.
f=$(find "$src/rules" -name '*.md' | sort | head -n 1)
echo "an uncommitted line" >> "$f"; echo "SPECS_DIR=somewhere/much/longer/than/before" >> "$src/tests/mocks/web/kit/adapter.conf"
cd "$WORK" || exit 1
split env KIT_ADAPTER="$WORK/none.conf" "$AE" size
code "size with a dirty tree exits 0" 0; eq "size measures the commit, not the working tree" "$out" "$size_out"
git -C "$src" checkout -q -- rules tests/mocks
split "$AE" size --core HEAD; eq "--core HEAD is the default" "$out" "$size_out"
ln -s "$src" "$WORK/link"
split "$WORK/link/tools/agent-eval.sh" size; code "a repo reached through a link is still its own root" 0

# ---- size --core: another commit's text, from its own kit-info, version and mock
split "$AE" size --core old-core; code "an older ref exits 0" 0
b1=$(bytes "$old_rule_out"); b2=$(bytes "$old_agent_line"); b3=$(bytes "$old_skill_line")
eq "older: the rule, rendered by that ref (bytes, not characters)" "$(row rules/OLD.md)" "$(want "$b1")"
eq "older: the variant that holds, frontmatter only" "$(row agents/planner.md)" "$(want "$b2")"
eq "older: a skill only that ref has" "$(row skills/gone/SKILL.md)" "$(want "$b3")"
eq "older: the total" "$(row total)" "$(want $((b1 + b2 + b3)))"
eq "older: nothing of this checkout" "$(grep -cE '^(rules|agents|skills)/' <<<"$out")" 3
has "older: names that commit" "$old_sha"
split "$AE" size --core "$old_sha"; code "a commit id works too" 0; eq "and gives the same total" "$(row total)" "$(want $((b1 + b2 + b3)))"

# ---- size: refs it refuses
bad_ref() {  # bad_ref <name> <ref>
  split "$AE" size --core "$2"; code "$1 exits 2" 2; eq "$1 prints nothing on stdout" "$out" ""; err_has "$1 says it's the ref" '[Rr]ef|--core'
}
bad_ref "an unknown ref" no-such-ref
bad_ref "a file, not a commit" HEAD:VERSION
bad_ref "an empty ref" ""
bad_ref "a ref that's an option" "--output=$canary"; no_canary "an option in place of a ref"
bad_ref "a ref beginning with -" -h
no_total() {  # no_total <name> <ref>: it can't measure this commit, so it must not print a number for it
  split "$AE" size --core "$2"
  if (( rc != 0 && rc != 126 && rc != 127 )); then ok; else bad "$1 fails (exit $rc)"; fi
  eq "$1 gives no total" "$(row total)" ""; if [[ -n "$err" ]]; then ok; else bad "$1 says why"; fi
}
no_total "a commit whose rules don't render" broken-core
no_total "a commit with no core in it" no-core
no_leftovers "a refused size"

# ---- R29: a core that isn't its own repo
plain="$WORK/plain"; copy_core "$plain"
kitrepo="$WORK/kitrepo"; mkdir -p "$kitrepo"; copy_core "$kitrepo/core"
git init -q -b main "$kitrepo"; git -C "$kitrepo" add -A; git -C "$kitrepo" commit -qm "a kit"
for d in "$plain" "$kitrepo/core"; do
  split "$d/tools/agent-eval.sh" size; code "${d##*/}: size exits 2" 2
  eq "${d##*/}: and prints no sizes" "$out" ""; err_has "${d##*/}: and says what it needs" "core's own repo"
  split "$d/tools/agent-eval.sh" --help; code "${d##*/}: --help still works" 0
done

# ---- list, with this file's own tasks
tasks="$src/tools/eval/tasks"
task() {  # task <id> <agent as JSON> <checks>
  mkdir -p "$tasks/$1/repo" "$tasks/$1/hidden"; echo start > "$tasks/$1/repo/file.txt"
  jq -n --argjson agent "$2" --arg checks "$3" \
    '{agent: $agent, checks: $checks, prompt: "Do the thing.", timeout_seconds: 600, allow: ["bash checks.sh"]}' > "$tasks/$1/task.json"
}
split "$AE" list; code "list with no tasks exits 0" 0; eq "and prints no row" "$out" ""
task zeta null 'the answer says "50%s" and $(touch '"$canary"')'
for a in reviewer planner test-writer implementer; do task "a-$a" "\"$a\"" "what $a must do"; done
echo "not a task" > "$tasks/README.md"
split "$AE" list; code "list exits 0" 0
eq "list: every task, in order, with its agent and its checks" "$out" \
  "a-implementer${TAB}implementer${TAB}what implementer must do
a-planner${TAB}planner${TAB}what planner must do
a-reviewer${TAB}reviewer${TAB}what reviewer must do
a-test-writer${TAB}test-writer${TAB}what test-writer must do
zeta${TAB}main session${TAB}the answer says \"50%s\" and \$(touch $canary)"
no_canary "list runs nothing from a task"
mkdir -p "$plain/tools/eval"; cp -R "$tasks" "$plain/tools/eval/tasks"
listed=$out; split "$plain/tools/agent-eval.sh" list; code "list needs no history" 0; eq "and prints the same there" "$out" "$listed"

good=$(<"$tasks/zeta/task.json")
bad_task() {  # bad_task <name> <jq edit>
  jq "$2" <<<"$good" > "$tasks/zeta/task.json"; refused_task "$1"
}
refused_task() {
  split "$AE" list; code "list: $1 exits 1" 1; err_has "list: $1 names the task" zeta; hasnt "list: $1 is not listed" '^zeta'
}
bad_task "an agent's rendered name" '.agent = "mw-implementer"'
bad_task "an agent no task may drive" '.agent = "verifier"'
bad_task "no agent key" 'del(.agent)'
bad_task "no checks" 'del(.checks)'
bad_task "checks over two lines" '.checks = "one\ntwo"'
bad_task "a tab in the checks" '.checks = "one\ttwo"'
bad_task "no prompt" 'del(.prompt)'
bad_task "an empty prompt" '.prompt = ""'
bad_task "a time limit in words" '.timeout_seconds = "600"'
bad_task "a time limit of 0" '.timeout_seconds = 0'
bad_task "allow that isn't a list" '.allow = "bash checks.sh"'
bad_task "allow holding a number" '.allow = [1]'
echo '{ not json' > "$tasks/zeta/task.json"; refused_task "a file that isn't JSON"
rm "$tasks/zeta/task.json"; refused_task "a missing task.json"
printf '%s\n' "$good" > "$tasks/zeta/task.json"
jq '.allow = []' <<<"$good" > "$tasks/zeta/task.json"; split "$AE" list; code "list: an empty allow list is fine" 0

# ---- ae_grade
lib() {  # lib <function> <args...>: in a fresh shell that has only sourced the library
  bash -uc '. "$1/tools/eval/lib.sh" || exit 99; shift; "$@"' _ "$src" "$@"
}
split lib true; code "the library loads" 0; eq "and prints nothing" "$out$err" ""
G="$tasks/zeta/grade.sh"; scratch="$WORK/a scratch repo"; mkdir -p "$scratch"
final="$WORK/final message.txt"; echo "done" > "$final"; facts="$WORK/facts.json"; echo '{}' > "$facts"; refcore="$WORK/ref core"
grader() { printf '#!/usr/bin/env bash\n%s\n' "$1" > "$G"; chmod 755 "$G"; }
grade() { split lib ae_grade "$tasks/zeta" "$scratch" "$final" "$facts" "$refcore"; }

grader 'printf "%s\n" "$#" "$@" "$EVAL_CORE" "$EVAL_REF_CORE" > "'"$WORK"'/seen"; echo PASS'
EVAL_CORE=/wrong EVAL_REF_CORE=/wrong grade
code "ae_grade: a pass returns 0" 0; eq "and prints PASS" "$out" PASS
eq "the grader gets its four arguments, then both cores" "$(cat "$WORK/seen" 2>/dev/null)" \
  "$(printf '%s\n' 4 "$scratch" "$final" "$tasks/zeta/hidden" "$facts" "$src" "$refcore")"
verdict() { grader "$2"; grade; code "ae_grade: $1 returns 0" 0; eq "ae_grade: $1 prints the verdict" "$out" "$3"; }
c40=$(printf 'a%.0s' {1..40})
verdict "a fail" 'echo "FAIL hidden-tests"' "FAIL hidden-tests"
verdict "a check of one character" 'echo "FAIL 7"' "FAIL 7"
verdict "a check of 40 characters" "echo 'FAIL $c40'" "FAIL $c40"
verdict "notes on stderr" 'echo "FAIL not this" >&2; echo PASS' PASS
echo "PASS" > "$WORK/stdin"
grader 'cat; echo PASS'
split lib ae_grade "$tasks/zeta" "$scratch" "$final" "$facts" "$refcore" < "$WORK/stdin"
code "ae_grade: the grader can't read the caller's stdin" 0; eq "so only its verdict is there" "$out" PASS
grader '[[ -d "$1" ]] || { echo "FAIL repo-gone"; exit 0; }; echo PASS'
split lib ae_grade "$tasks/zeta" "$WORK/deleted" "$final" "$facts" "$refcore"
code "ae_grade: a scratch repo that's gone is the grader's to judge" 0; eq "and it fails the try" "$out" "FAIL repo-gone"

broken() {  # broken <name> [<text that must not be repeated>]: the grader is called broken, never a verdict
  grade; code "broken grader: $1 returns 3" 3; eq "broken grader: $1 prints no verdict" "$out" ""
  err_has "broken grader: $1 says so" '[Bb]roken'; err_has "broken grader: $1 names the task" zeta
  if [[ -n "${2:-}" && "$err" == *"$2"* ]]; then out=$err; bad "broken grader: $1 repeats the text"; else ok; fi
  no_canary "broken grader: $1 runs nothing"
}
prints() { printf '%s' "$2" > "$WORK/verdict"; grader "cat '$WORK/verdict'"; broken "$1" "${3:-}"; }
grader 'echo PASS; exit 1'; broken "a pass with exit 1"
grader 'echo "FAIL hidden-tests"; exit 1'; broken "a fail with exit 1"
grader 'exit 2'; broken "exit 2 and no output"
grader 'exit 0'; broken "no output"
grader 'echo PASS >&2'; broken "a verdict on stderr only"
prints "a line after the verdict" $'PASS\nmore\n'
prints "a line before the verdict" $'checking\nPASS\n'
prints "two verdicts" $'PASS\nFAIL hidden-tests\n'
prints "another word" $'PASSED\n'
prints "lower case" $'pass\n'
prints "a pass with a check" $'PASS hidden-tests\n'
prints "a fail with no check" $'FAIL\n'
prints "a fail with an empty check" $'FAIL \n'
prints "a check of 41 characters" "FAIL a$c40"$'\n'
prints "a check in capitals" $'FAIL Hidden\n'
prints "a check with an underscore" $'FAIL hidden_tests\n'
prints "a check of two words" $'FAIL hidden tests\n'
prints "a command substitution" "FAIL \$(touch $canary)"$'\n' "$canary"
prints "a subscript" "FAIL a[\$(touch $canary)]"$'\n' "$canary"
prints "a second command" "FAIL a;touch $canary"$'\n' "$canary"
prints "a terminal escape" $'FAIL a\e[2J\n' $'\e[2J'
rm -f "$G"; broken "no grader at all"
grader 'echo PASS'
split lib ae_grade "$tasks/zeta" "$scratch" "$final" "$facts"; code "ae_grade: a missing argument is no verdict" 3; eq "and prints none" "$out" ""

# ---- ae_contained, with bwrap stubbed
# The stub records its mounts, in order, and its flags; then it runs the command with the environment and directory the
# options ask for. Its paths are written into it, because a clean environment would drop variables.
BW="$WORK/bw"; mkdir -p "$BW"
cat > "$WORK/fake-bwrap" <<STUB
#!/usr/bin/env bash
BW='$BW'
STUB
cat >> "$WORK/fake-bwrap" <<'STUB'
mode=$(cat "$BW/mode" 2>/dev/null)
n=$(find "$BW" -name 'call.*' | wc -l); log="$BW/call.$((n + 1))"
if [[ "${1:-}" == --version ]]; then echo "bubblewrap 0.0.0 (stub)"; exit 0; fi
printf 'argv %s\n' "$(printf '%q ' "$@")" > "$log"
[[ "$mode" != fail ]] || { echo "bwrap: setting up uid map: Permission denied" >&2; exit 1; }
MT=(); MS=(); MD=(); clear=0; setenv=(); dir=""
mount() { MT+=("$1"); MS+=("$2"); MD+=("$3"); printf 'mount\t%s\t%s\t%s\n' "$1" "$2" "$3" >> "$log"; }
while (( $# )); do
  case "$1" in
    --) shift; break ;;
    --ro-bind|--ro-bind-try) mount ro "$2" "$3"; shift 3 ;;
    --bind|--bind-try|--dev-bind|--dev-bind-try)
      [[ "$mode" != no-bind ]] || { echo "bwrap: Can't bind mount" >&2; exit 1; }
      mount rw "$2" "$3"; shift 3 ;;
    --tmpfs|--dev|--proc|--dir) mount private - "$2"; shift 2 ;;
    --symlink) mount private - "$3"; shift 3 ;;
    --chdir) dir=$2; shift 2 ;;
    --setenv) setenv+=("$2=$3"); shift 3 ;;
    --unsetenv) unset "$2"; shift 2 ;;
    --clearenv) clear=1; shift ;;
    --remount-ro|--hostname|--uid|--gid|--cap-drop|--perms|--size) shift 2 ;;
    --unshare-*|--share-net|--die-with-parent|--new-session|--as-pid-1|--disable-userns) echo "flag $1" >> "$log"; shift ;;
    -*) echo "unknown $1" >> "$log"; echo "bwrap: Unknown option $1" >&2; exit 97 ;;
    *) break ;;
  esac
done
dir=${dir:-$PWD}; best=-1
for i in "${!MD[@]}"; do [[ "$dir/" != "${MD[i]%/}/"* || "${MT[i]}" == private ]] || best=$i; done
if (( best >= 0 )); then d=${MD[best]%/}; dir="${MS[best]%/}${dir#"$d"}"; fi
cd "$dir" || exit 98
pre=(env); if (( clear )); then pre+=(-i); fi
# As with the real one's process namespace: when this process dies, everything the command started dies with it. The
# watcher has a session of its own, or a time limit's signal to the whole group would take it too.
setsid "${pre[@]}" ${setenv[@]+"${setenv[@]}"} "$@" <&0 & child=$!
setsid bash -c 'while kill -0 "$1"; do sleep 0.2; done; kill -KILL -- "-$2"' _ $$ "$child" >/dev/null 2>&1 </dev/null & watch=$!
wait "$child"; s=$?
kill "$watch" 2>/dev/null
exit "$s"
STUB
chmod 755 "$WORK/fake-bwrap"
bw_mode() { rm -f "$BW"/*; echo "$1" > "$BW/mode"; }
calls() { find "$BW" -name 'call.*' | wc -l | tr -d ' '; }
last() { cat "$BW/call.$(calls)" 2>/dev/null; }
# reach <host path>: how the last call's sandbox can get at it: ro, rw, or nothing. A later mount hides an earlier one.
reach() {
  local -a t=() s=() d=()
  local k a b c i j q top got=""
  while IFS=$'\t' read -r k a b c; do [[ "$k" != mount ]] || { t+=("$a"); s+=("${b%/}"); d+=("${c%/}"); }; done < <(last)
  for i in ${t[@]+"${!t[@]}"}; do
    [[ "${t[i]}" != private && "$1/" == "${s[i]}/"* ]] || continue
    q="${d[i]}${1#"${s[i]}"}"; top=-1
    for j in "${!t[@]}"; do [[ "$q/" != "${d[j]}/"* ]] || top=$j; done
    if (( top == i )); then got+="${t[i]} "; fi
  done
  printf '%s' "${got% }"
}
agentrepo="$WORK/agent repo"; new_git "$agentrepo"
echo secret > "$HOME/secret.txt"; ln -s "$HOME/secret.txt" "$agentrepo/leak"; echo dot > "$agentrepo/.dotfile"; mkdir "$agentrepo/sub"; echo in > "$agentrepo/sub/in"
state() { (cd "$agentrepo" && find . -path ./.git -prune -o -printf '%P %y %l %s\n' | sort; git -C "$agentrepo" status --porcelain); }
before=$(state)
contained() { split env EVAL_BWRAP="$WORK/fake-bwrap" bash -uc '. "$1/tools/eval/lib.sh" || exit 99; shift; ae_contained "$@"' _ "$src" "$@"; }

bw_mode ok
contained "$agentrepo" bash -c 'pwd -P; ls -A; cat .dotfile sub/in; [[ -L leak ]] && echo "leak is a link"; git rev-parse --is-inside-work-tree; echo new > made; rm README.md; echo changed > sub/in'
code "ae_contained: a command that works returns 0" 0
real=$(last)
where=$(head -n 1 <<<"$out")
rw=$(awk -F"$TAB" '$1 == "mount" && $2 == "rw" { print $3 }' <<<"$real")
eq "one directory is writable" "$(grep -c "^mount${TAB}rw$TAB" <<<"$real")" 1
if [[ -n "$rw" && "$where" == "$rw" ]]; then ok; else out="cwd $where, writable $rw"; bad "the command starts at the top of the writable directory"; fi
if [[ -n "$rw" && "$rw/" != "$agentrepo/"* && "$agentrepo/" != "$rw/"* ]]; then ok; else out="writable $rw"; bad "which isn't the repo itself (R20)"; fi
has "it's a copy: dotfiles" '^dot$'; has "it's a copy: subdirectories" '^in$'; has "it's a copy: the git data" '^true$'
has "a link stays a link, so the copy can't carry in what it points to" 'leak is a link'
eq "what the command did never reaches the repo" "$(state)" "$before"
if [[ -n "$rw" && ! -e "$rw" ]]; then ok; else out="writable: $rw"; bad "the copy is gone afterwards"; fi
no_leftovers ae_contained

out=$real
has "no network" '^flag --unshare-(net|all)$'; hasnt "and it isn't given back" '^flag --share-net$'
has "its own process ids, so it can't signal the user's processes" '^flag --unshare-(pid|all)$'
has "it dies with the harness" '^flag --die-with-parent$'
hasnt "the stub knew every option" '^unknown'
eq "the system is there, read-only" "$(reach /usr/bin/env)" ro
eq "no home directory" "$(reach "$HOME/secret.txt")" ""
eq "nor anyone else's" "$(reach /home/someone/file)$(reach /root/file)" ""
eq "nor the sockets under /run, which read-only wouldn't stop" "$(reach /run/some.sock)" ""
hasnt "the repo itself is never writable" "^mount${TAB}rw${TAB}$agentrepo"
case "$(reach "$agentrepo/README.md")" in *rw*) bad "nor through a directory above it" ;; *) ok ;; esac

contained "$agentrepo" ls -A; has "each call starts from a fresh copy" '^README\.md$'; hasnt "with nothing from the last one" '^made$'
split env MARKER_TOKEN=leaky-value EVAL_REF_CORE="$refcore" EVAL_BWRAP="$WORK/fake-bwrap" bash -uc '. "$1/tools/eval/lib.sh" || exit 99; ae_contained "$2" env' _ "$src" "$agentrepo"
code "ae_contained: env runs" 0; has "it has a PATH" '^PATH=.*/bin'
hasnt "a clean environment: no caller's variables" 'MARKER_TOKEN|leaky-value|EVAL_REF_CORE'
if grep -qF "$HOME" <<<"$out"; then bad "a clean environment: nothing names the home directory"; else ok; fi
contained "$agentrepo" printf '%s|' 'a b' '$HOME' '' '*'; eq "arguments arrive as they were given" "$out" 'a b|$HOME||*|'
echo "from the caller" > "$WORK/stdin"
contained "$agentrepo" cat < "$WORK/stdin"; code "ae_contained: cat runs" 0; eq "stdin is empty" "$out" ""

for s in 1 7 123 126 127 200; do contained "$agentrepo" bash -c "exit $s"; code "ae_contained: a command's exit $s is passed on" "$s"; done
for s in 124 125; do contained "$agentrepo" bash -c "exit $s"; code "ae_contained: a command's own exit $s comes back as 1" 1; done
contained "$agentrepo" bash -c 'echo to-stderr >&2; exit 7'; err_has "ae_contained: its stderr is passed on" to-stderr

# The time limit. The command would run for 90 s; 45 s allows for a machine under load.
limit() {  # limit <name> <seconds> <command...>
  local t0=$SECONDS name=$1 s=$2; shift 2
  split env EVAL_CONTAINED_SECONDS="$s" EVAL_BWRAP="$WORK/fake-bwrap" bash -uc '. "$1/tools/eval/lib.sh" || exit 99; shift; ae_contained "$@"' _ "$src" "$agentrepo" "$@"
  took=$((SECONDS - t0)); lname=$name
}
limit "a command that never ends" 2 sleep 90; code "ae_contained: $lname returns 124" 124
if (( took < 45 )); then ok; else out="took $took s"; bad "ae_contained: $lname is cut off"; fi
limit "one that ignores TERM" 2 bash -c 'trap "" TERM; sleep 90; sleep 90'; code "ae_contained: $lname returns 124" 124
if (( took < 45 )); then ok; else out="took $took s"; bad "ae_contained: $lname is cut off"; fi
no_leftovers "a command cut off"
limit "a command inside its limit" 60 true; code "ae_contained: $lname returns 0" 0
for s in 0 abc -5; do limit "a limit of $s" "$s" touch "$canary"; code "ae_contained: $lname is refused" 125; no_canary "ae_contained: $lname"; done

# Refusals: 125, the reason on stderr, and the command never runs, contained or not.
refused() {  # refused <name> <dir> [<bwrap>]
  split env EVAL_BWRAP="${3:-$WORK/fake-bwrap}" bash -uc '. "$1/tools/eval/lib.sh" || exit 99; shift; ae_contained "$@"' _ "$src" "$2" touch "$canary"
  code "ae_contained: $1 is refused" 125; if [[ -n "$err" ]]; then ok; else bad "ae_contained: $1 says why"; fi
  no_canary "ae_contained: $1"
}
bw_mode ok
contained "$agentrepo" touch "$canary"; code "the control: the same command runs when bwrap works" 0
if [[ -e "$canary" ]]; then ok; rm -f "$canary"; else bad "and leaves its mark"; fi
refused "a directory that's gone" "$WORK/deleted"
ln -s "$HOME" "$WORK/swapped"; refused "a repo replaced by a link" "$WORK/swapped"
refused "a missing bwrap" "$agentrepo" "$WORK/no-such-bwrap"; err_has "and names it" bwrap
bw_mode fail; refused "a bwrap that can't start" "$agentrepo"; err_has "and names it" bwrap
if (( $(calls) > 0 )); then ok; else bad "it was probed by running it"; fi
# A bwrap that starts but can't make the real mounts would otherwise exit 1 and read as the agent's failure.
bw_mode no-bind; refused "a bwrap that can't make the mounts" "$agentrepo"
contained "$agentrepo"; code "ae_contained: no command is refused" 125
no_leftovers "a refusal"

probe() { split env EVAL_BWRAP="$1" bash -uc '. "$1/tools/eval/lib.sh" || exit 99; ae_bwrap_probe && exit 0; exit 10' _ "$src"; }
bw_mode ok; probe "$WORK/fake-bwrap"; code "ae_bwrap_probe: 0 when bwrap works" 0; if (( $(calls) > 0 )); then ok; else bad "after running it"; fi
for m in fail no-bind; do bw_mode "$m"; probe "$WORK/fake-bwrap"; code "ae_bwrap_probe: not 0 with bwrap '$m'" 10; err_has "ae_bwrap_probe: says why with '$m'" bwrap; done
probe "$WORK/no-such-bwrap"; code "ae_bwrap_probe: not 0 with none" 10
no_leftovers ae_bwrap_probe
cp "$WORK/fake-bwrap" "$WORK/bin/bwrap"; bw_mode ok
split lib ae_contained "$agentrepo" echo ran; code "without EVAL_BWRAP it's the bwrap on PATH" 0; eq "which ran it" "$out" ran
if (( $(calls) > 0 )); then ok; else bad "through the stub"; fi

# ---- a grader that runs agent-written code, as T3's and T4's do
grader '. "$EVAL_CORE/tools/eval/lib.sh" || exit 1
ae_contained "$1" bash sub/check.sh >/dev/null 2>&1; s=$?
case $s in 0) echo PASS ;; 125) exit 1 ;; *) echo "FAIL hidden-tests" ;; esac'
in_repo() { split env EVAL_BWRAP="$WORK/fake-bwrap" bash -uc '. "$1/tools/eval/lib.sh" || exit 99; shift; ae_grade "$@"' _ "$src" "$tasks/zeta" "$agentrepo" "$final" "$facts" "$refcore"; }
echo 'exit 0' > "$agentrepo/sub/check.sh"; in_repo; code "a grader can contain: a pass returns 0" 0; eq "and is a pass" "$out" PASS
echo 'exit 1' > "$agentrepo/sub/check.sh"; in_repo; code "a grader can contain: a fail returns 0" 0; eq "and is a fail" "$out" "FAIL hidden-tests"
bw_mode fail; in_repo; code "a grader that couldn't contain is broken, not a fail" 3; eq "and gives no verdict" "$out" ""
finish
