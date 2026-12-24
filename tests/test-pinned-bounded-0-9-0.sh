#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq programs, a child shell's code and file names with a $ in them
# core-0-9-0-fixes T3 (B-51; R12 to R15): a `## Pinned locked edits` row whose change starts `sum lines:` lets a run
# change only the sums of the sources it names, on the lines the run's base branch already has.
# - R12: pp_table refuses a bad source list, naming the row.
# - R13: Write, Edit and MultiEdit pass hooks/kit-guard-tests.sh only when the file they would leave differs from the
#   file on the base in those sums alone. The base is the base branch, never HEAD or the file on disk.
# - R14: whatever the guard can't work out is refused.
# - R15: a bounded row beats a whole-file row for the same file, and two bounded rows add up.
# Green before the change, pinned: a whole-file row opens its file whole, and a bounded row unlocks no other file.
# Every payload is built in jq from the base's own text ($b), so a final newline or a NUL reaches the guard as sent.
# Both mock kits, as two parallel groups. A group that dies counts as a failure. Synthetic data only; none of this
# repo's git history; no timing. SEED and CASES (BOUND_SEED, BOUND_CASES) drive the generated cases. SHOW=1 prints
# each answer.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW KIT_ADAPTER CORE_HOME GIT_DIR GIT_WORK_TREE
unset PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER VERIFY_STAMP VERIFY_STAMP_TRUSTED KIT_NAME BASE_BRANCH
unset MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" LC_ALL=C GIT_CEILING_DIRECTORIES="$WORK"
SEED=${BOUND_SEED:-20261223} CASES=${BOUND_CASES:-60}
ONE_MIB=1048576
NOT_PINNED="It isn't pinned for this run"
SUMS=tests/fixtures/sums.sha256
HOOK="$CORE/hooks/kit-guard-tests.sh"
cd "$WORK" || exit 2

# ---- The fixture -----------------------------------------------------------------------------------------------------
# s("a") is a sum of 64 a's. The number in the comment is the line's.
PRELUDE='
def s($c): $c * 64;
def lines: split("\n");
def at($n; f): lines | .[$n - 1] |= f | join("\n");
def sum($n; $c): at($n; s($c) + .[64:]);
def ln($n): lines[$n - 1];
def edit($o; $n): {old_string: $o, new_string: $n};
def all($o; $n): edit($o; $n) + {replace_all: true};
'
FIXTURE='[
  "# Synthetic sums, one a source and mock (\u00e9, two bytes). tag",
  "# agents/reviewer.md has a line for each mock.",
  s("1") + "  web/agents/reviewer.md",                 # 3   named
  s("2") + "  web/skills/decide/SKILL.md",             # 4   named
  s("3") + "  web/agents/planner.md",                  # 5   not named
  s("4") + "  workspace/agents/reviewer.md",           # 6   named
  s("5") + "  workspace/skills/decide/SKILL.md",       # 7   named
  s("6") + "  workspace/agents/planner.md",            # 8   not named
  "",                                                  # 9
  "# near misses",                                     # 10
  s("7") + "  agents/reviewer.md",                     # 11  named: the whole name is the source
  s("8") + "  web/xagents/reviewer.md",                # 12  no / before the source
  s("9") + "  web/agents/reviewer.md/more",            # 13
  s("a") + "  web/agents/reviewerXmd",                 # 14  . is not any character
  s("b") + "  xagents/reviewer.md",                    # 15  no / before the source
  ("c" * 63) + "  web/agents/reviewer.md",             # 16  63 digits
  s("1") + "  web/agents/twin.md",                     # 17  not named, line 3s sum
  s("d") + "  web/agents/early.md",                    # 18  not named
  s("d") + "  web/agents/late.md",                     # 19  named, line 18s sum
  s("e") + "  web/agents/a+b(1)&$x\\1.md",             # 20  named
  s("f") + "  web/agents/aab1&$x\\1.md",               # 21  what 20 matches as a pattern
  ("12" * 32) + "  web/agents/with space.md",          # 22  named
  ("34" * 32) + " *web/agents/reviewer.md",            # 23  one space and a *
  ("56" * 32) + "  web/agents/Reviewer.md",            # 24
  ("78" * 32) + "  web/agents/any*.md"                 # 25
] | join("\n") + "\n"'
SOURCES='sum lines: agents/reviewer.md, skills/decide/SKILL.md, agents/late.md, agents/a+b(1)&$x\1.md, agents/with space.md'
B="$WORK/base.sha256"
jq -nj "$PRELUDE $FIXTURE" >"$B" || exit 2
eq "the fixture has 25 lines" "$(($(wc -l <"$B")))" 25
NOFINAL="$WORK/nofinal"; head -c -1 "$B" >"$NOFINAL"
sized() {  # sized <bytes> <file>: a sum file of exactly that size, with web/agents/reviewer.md on line 1
  jq -nj --argjson n "$1" "$PRELUDE"' (s("1") + "  web/agents/reviewer.md\n") as $h
    | ([range(0; ($n - 300) / 90 | floor) | s("2") + "  web/gen/" + tostring + ".md\n"] | join("")) as $m
    | $h + $m + "# " + ("p" * ($n - 3 - ($h + $m | length))) + "\n"' >"$2"
}
sized "$ONE_MIB" "$WORK/exact"; sized "$((ONE_MIB + 1))" "$WORK/over"; sized 200000 "$WORK/mid"
eq "the fixture of 1 MiB" "$(($(wc -c <"$WORK/exact")))" "$ONE_MIB"
eq "the fixture one byte over" "$(($(wc -c <"$WORK/over")))" "$((ONE_MIB + 1))"

# ---- Driving the guard -----------------------------------------------------------------------------------------------
# Globals of a group: TAG, R (the repo), PX (what plan.md puts before R's paths), A (KIT_ADAPTER), KN, IMPL, APD, G (the
# group's scratch directory). For one edit: FILE (file_path), AGENT, PCWD, HA (HAWTHORNE_APPROVED), GUARD, TEXT (the file $b holds).
AGENT="" HA="" GUARD=$HOOK TEXT=$B
HENV=()
feed() {  # feed <payload file>: stderr in $out, stdout in $sout, the exit in $rc
  local -a e=(env ${HENV[@]+"${HENV[@]}"} "KIT_ADAPTER=$A")
  [[ -z "$HA" ]] || e+=("HAWTHORNE_APPROVED=$HA")
  ( cd "$PCWD" && "${e[@]}" "$GUARD" <"$1" >"$G/hook.out" 2>"$G/hook.err" ); rc=$?
  out=$(<"$G/hook.err"); sout=$(<"$G/hook.out")
}
payload() {  # payload <tool> <jq for tool_input, without file_path>: into $G/payload
  jq -nc --rawfile b "$TEXT" --arg tool "$1" --arg f "$FILE" --arg cwd "$PCWD" --arg a "$AGENT" "$PRELUDE"'
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default", hook_event_name: "PreToolUse", tool_name: $tool,
     tool_input: ({file_path: $f} + ('"$2"'))} + (if $a == "" then {} else {agent_id: "a1", agent_type: $a} end)' >"$G/payload" \
    || { echo "Bail out! this payload isn't jq: $2"; exit 2; }
}
# judge <want> <label>: ok: exit 0 and nothing said. no: exit 2 and a message that is a refusal of this rule, not a crash
# or "isn't pinned". no@<n>@<text>: that, and it names line n, by number or by what the line says.
judge() {
  local want=$1 why="" n text
  if [[ "$want" == ok ]]; then
    [[ "$rc" == 0 ]] || why+=" exit $rc, wanted 0;"
    [[ -z "$out$sout" ]] || why+=" it printed something;"
  else
    [[ "$rc" == 2 ]] || why+=" exit $rc, wanted 2;"
    [[ -z "$sout" ]] || why+=" it printed on stdout;"
    [[ -n "$out" ]] || why+=" it gave no message;"
    [[ "$out" != *"$NOT_PINNED"* ]] || why+=" it says the file isn't pinned;"
    [[ "$out" != *allow-test-edits* ]] || why+=" it offers the override;"
    [[ "$out" != *"failed (exit"* && ! "$out" =~ (^|$'\n')(jq|git|fatal|stat|cat):\  && ! "$out" =~ \.sh:\ line\ [0-9]+: ]] \
      || why+=" a crash or a tool's error leaked into it;"
    if [[ "$want" == no@* ]]; then
      IFS=@ read -r _ n text <<<"$want"
      [[ "$out" =~ [Ll]ine\ $n([^0-9]|$) || "$out" == *"$text"* ]] || why+=" it doesn't name line $n ($text);"
    fi
  fi
  if (( SHOW )); then printf '\n[%s] %s: exit %s\n%s\n' "$TAG" "$2" "$rc" "$out"; fi
  if [[ -z "$why" ]]; then ok; else out="$(head -c 600 <<<"$out")"$'\n'"stdout: $sout"; bad "$TAG $2:$why"; fi
}
try() { payload "$3" "$4"; feed "$G/payload"; judge "$1" "$2"; }  # try <want> <label> <tool> <jq for tool_input>
w() { try "$1" "$2" Write "{content: (\$b | $3)}"; }              # w <want> <label> <jq over the base's text>
e() { try "$1" "$2" Edit "$3"; }
m() { try "$1" "$2" MultiEdit "{edits: ($3)}"; }

pins() {  # pins [<file> <change>]...: the run's approved copy with these rows, and HA naming it
  mkdir -p "$APD"; printf '{"synthetic": true}\n' >"$APD/settings.json"
  jq -nc '$ARGS.positional as $p | [range(0; $p | length; 2) | {slug: "demo", file: $p[.], task: "T\(. / 2 + 2)", change: $p[. + 1]}]' \
    --args "$@" >"$APD/pinned.json"
  HA="$APD/settings.json"
}
disk() {  # disk <jq over the base's text>: the fixture on disk
  rm -rf "${R:?}/$SUMS"; jq -nj --rawfile b "$B" "$PRELUDE \$b | $1" >"$R/$SUMS"
}
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
seed() {  # seed <repo>: the locked files on main, then a branch
  new_git "$1" main; mkdir -p "$1/tests/fixtures" "$1/src" "$1/agents"
  cp "$B" "$1/$SUMS"; cp "$B" "$1/tests/fixtures/other.sha256"; printf 'a\n' >"$1/tests/other.sh"; printf 'a\n' >"$1/src/app.js"
  ln -s fixtures/sums.sha256 "$1/tests/link.sha256"
  [[ -z "${CONF:-}" ]] || { mkdir -p "$1/${CONF%/*}"; printf 'BASE_BRANCH=main\n' >"$1/$CONF"; }
}

# ---- Generated edits (R13) -------------------------------------------------------------------------------------------
LCG=0 RND=0
rnd() { LCG=$(( (LCG * 1103515245 + 12345) % 2147483648 )); RND=$(( (LCG >> 12) % $1 )); }
generated() {  # any number of named sums changed, and in half the cases one more change that isn't a named sum
  local -a named=(3 4 6 7 11 19 20 22) other=(1 2 5 8 9 10 12 13 14 15 16 17 18 21 23 24 25)
  local n i f want x k bad_n=0 ok_n=0 no_n=0 why=""
  LCG=$SEED
  for (( n = 1; n <= CASES; n++ )); do
    f=. want=0
    rnd 4; for (( i = 0; i <= RND; i++ )); do x=$RND; rnd ${#named[@]}; k=${named[RND]}; rnd 10; f+=" | sum($k; \"$RND\")"; RND=$x; done
    rnd 2
    if (( RND )); then
      want=2; rnd ${#other[@]}; k=${other[RND]}; rnd ${#named[@]}; x=${named[RND]}; rnd 9
      case "$RND" in
        0) f+=" | at($k; . + \" \")" ;;
        1) f+=" | at($x; .[:-1])" ;;
        2) f+=" | at($k; \"z\" + .[1:])" ;;
        3) f+=" | at($x; .[:63] + \"g\" + .[64:])" ;;
        4) f+=" | lines | del(.[$k - 1]) | join(\"\n\")" ;;
        5) f+=" | lines | .[$k - 1:$k - 1] = [.[$x - 1]] | join(\"\n\")" ;;
        6) f+=" | lines | [.[$x - 1], .[$k - 1]] as [\$p, \$q] | .[$x - 1] = \$q | .[$k - 1] = \$p | join(\"\n\")" ;;
        7) f+=" | . + \"\n\"" ;;
        8) f+=" | at($x; .[:64] + \" \" + .[66:])" ;;
      esac
    fi
    payload Write "{content: (\$b | ${f//$'\n'/\\n})}"; feed "$G/payload"
    if (( want )); then no_n=$((no_n + 1)); else ok_n=$((ok_n + 1)); fi
    if [[ "$rc" != "$want" ]]; then bad_n=$((bad_n + 1)); (( bad_n > 3 )) || why+="case $n: exit $rc, wanted $want: $f"$'\n'; fi
  done
  echo "# $TAG R13: seed $SEED, $CASES generated files, $ok_n to allow, $no_n to refuse"
  out="seed $SEED, $bad_n of $CASES wrong"$'\n'"$why"
  if (( bad_n == 0 )); then ok; else bad "$TAG R13: generated files are allowed exactly when only named sums changed"; fi
  if (( ok_n >= 10 && no_n >= 10 )); then ok; else bad "$TAG R13: both answers were asked for at least 10 times"; fi
}

# ---- The guard's cases, run once a mock ------------------------------------------------------------------------------
suite() {
  local c t x wt="$R/.claude/worktrees/wt" big
  PCWD=$R FILE="$R/$SUMS" APD="$HOME/.local/state/$KN/hawthorne/approved/0123456789abcdef/run-20261223T220000Z"
  pins "$PX$SUMS" "$SOURCES"

  # R13: what passes.
  w ok "R13: Write with a named sum changed" 'sum(3; "0")'
  w ok "R13: Write with the other mock's sum changed" 'sum(6; "0")'
  w ok "R13: Write with every named sum changed" 'sum(3; "0") | sum(4; "0") | sum(6; "0") | sum(7; "0") | sum(11; "0") | sum(19; "0") | sum(20; "0") | sum(22; "0")'
  w ok "R13: Write of the base's own text" .
  e ok "R13: Edit of a named sum" 'edit(s("1"); s("0"))'
  e ok "R13: Edit of the other mock's sum" 'edit(s("4"); s("0"))'
  e ok "R13: Edit of part of a sum" 'edit("1  web/agents/reviewer.md\n"; "0  web/agents/reviewer.md\n")'
  e ok "R13: Edit over two named lines" '($b | lines[2:4] | join("\n")) as $o | edit($o; $o | gsub("[12]"; "0"))'
  e ok "R13: Edit with replace_all, where every match is a named sum" 'all("2" * 60; "0" * 60)'
  m ok "R13: MultiEdit of both mocks' sums" '[edit(s("1"); s("0")), edit(s("4"); s("0"))]'
  w ok "R13: a name that is the source itself" 'sum(11; "0")'
  w ok "R13: a source with a space in it" 'sum(22; "0")'

  # R13: what doesn't, each beside a case above.
  w no@5@web/agents/planner.md "R13: Write with another source's sum changed" 'sum(5; "0")'
  e no@8@workspace/agents/planner.md "R13: Edit of another source's sum" 'edit(s("6"); s("0"))'
  w no@5@web/agents/planner.md "R13: a named sum and another's" 'sum(3; "0") | sum(5; "0")'
  w no@5@web/agents/planner.md "R13: two lines that may not change: the first is named" 'sum(5; "0") | sum(8; "0")'
  if [[ "$out" != *workspace/agents/planner.md* && ! "$out" =~ [Ll]ine\ 8([^0-9]|$) ]]; then ok; else bad "$TAG R13: and the second isn't"; fi
  w no@2@"has a line for each mock" "R13: a comment changed" 'at(2; . + ".")'
  w no@1@Synthetic "R13: the first line changed" 'at(1; "#" + .)'
  w no@9@blank "R13: a space on the blank line" 'at(9; " ")'
  w no "R13: a line added in the middle" 'lines | .[4:4] = [s("0") + "  web/agents/reviewer.md"] | join("\n")'
  w no "R13: a line added at the end" '. + s("0") + "  web/agents/reviewer.md\n"'
  w no "R13: a named line removed" 'lines | del(.[2]) | join("\n")'
  w no "R13: the last line removed" 'lines | del(.[24]) | join("\n")'
  w no "R13: one line removed and another added" 'lines | del(.[2]) | .[4:4] = ["# more"] | join("\n")'
  w no@3@web/agents/reviewer.md "R13: two named lines swapped" 'lines | [.[2], .[3]] as [$p, $q] | .[2] = $q | .[3] = $p | join("\n")'
  w no@3@web/agents/reviewer.md "R13: a named source's name changed to another named one" 'at(3; s("0") + "  workspace/agents/reviewer.md")'
  w no@3@web/agents/reviewer.md "R13: a name changed and its sum kept" 'at(3; . + "x")'
  w no@3@web/agents/reviewer.md "R13: a sum line turned into a comment" 'at(3; "# " + .)'
  w no "R13: the final newline removed" '.[:-1]'
  w no "R13: a second final newline" '. + "\n"'
  w no "R13: a named sum changed and the final newline removed" 'sum(3; "0") | .[:-1]'
  w no "R13: an empty file" '""'
  w no "R13: only a newline" '"\n"'
  w no "R13: CRLF on every line" 'gsub("\n"; "\r\n")'
  w no@3@web/agents/reviewer.md "R13: CR on a named line" 'sum(3; "0") | at(3; . + "\r")'
  w no@3@web/agents/reviewer.md "R13: 63 digits on a named line" 'at(3; .[1:])'
  w no@3@web/agents/reviewer.md "R13: 65 digits on a named line" 'at(3; "1" + .)'
  w no@3@web/agents/reviewer.md "R13: an uppercase digit on a named line" 'at(3; "A" + .[1:])'
  HENV=(LC_ALL=en_US.UTF-8); w no "R13: an uppercase digit, in a locale that may sort it among a-f" 'at(3; "B" + .[1:])'; HENV=()
  w no@3@web/agents/reviewer.md "R13: a digit past f on a named line" 'at(3; "g" + .[1:])'
  w no@3@web/agents/reviewer.md "R13: a third space before the name" 'at(3; s("0") + "   web/agents/reviewer.md")'
  w no@3@web/agents/reviewer.md "R13: a tab before the name" 'at(3; s("0") + "\tweb/agents/reviewer.md")'
  w no@3@web/agents/reviewer.md "R13: a space after the name" 'at(3; s("0") + "  web/agents/reviewer.md ")'
  w no@16@web/agents/reviewer.md "R13: a base line of 63 digits isn't a sum line" 'sum(16; "0") | at(16; .[:64] + "  web/agents/reviewer.md")'
  while read -r x c t; do w "no@$x@$c" "R13: $t" "at($x; s(\"0\") + .[64:])"; done <<'NEAR'
12 web/xagents/reviewer.md web/xagents/reviewer.md isn't agents/reviewer.md
13 web/agents/reviewer.md/more web/agents/reviewer.md/more isn't either
14 web/agents/reviewerXmd nor web/agents/reviewerXmd
21 web/agents/aab1 a source's + ( ) & $ and backslash are no pattern
23 *web/agents/reviewer.md one space and a * before the name
24 web/agents/Reviewer.md a name in another case
NEAR
  w no@15@xagents/ "R13: xagents/reviewer.md isn't agents/reviewer.md" 'sum(15; "0")'
  w ok "R13: a source with + ( ) & \$ and a backslash is its own line" 'sum(20; "0")'
  pins "$PX$SUMS" 'sum lines: agents/any?.md, agents/*.md, agents/r[e]viewer.md, .*, *'
  w no "R13: a glob or a regex as a source matches no name" 'sum(3; "0")'
  pins "$PX$SUMS" 'sum lines:agents/reviewer.md'
  w ok "R13: no space after sum lines:" 'sum(3; "0")'
  w no@4@web/skills/decide/SKILL.md "R13: no space after sum lines:, a source it doesn't name" 'sum(4; "0")'
  pins "$PX$SUMS" 'sum lines: reviewer.md, web/agents/planner.md'
  w ok "R13: a source that is the last part of a name" 'sum(3; "0") | sum(5; "0")'
  w no@4@web/skills/decide/SKILL.md "R13: that row, another line" 'sum(4; "0")'

  # A base with no final newline.
  pins "$PX$SUMS" "$SOURCES" "${PX}tests/fixtures/nofinal.sha256" "$SOURCES"
  FILE="$R/tests/fixtures/nofinal.sha256" TEXT=$NOFINAL
  w ok "R13: no final newline on the base, and none after" 'sum(3; "0")'
  e ok "R13: no final newline on the base, by Edit" 'edit(s("1"); s("0"))'
  w no "R13: no final newline on the base, one added" 'sum(3; "0") | . + "\n"'
  FILE="$R/$SUMS" TEXT=$B
  pins "$PX$SUMS" "$SOURCES"

  # Which text an Edit replaces.
  e ok "R13: old_string twice: the first, a named line, is replaced" 'edit(s("1"); s("0")) + {replace_all: false}'
  e no@18@web/agents/early.md "R13: old_string twice: the first, not named, is replaced" 'edit(s("d"); s("0")) + {replace_all: false}'
  e ok "R13: and with the name in it, only the named line" 'edit(s("d") + "  web/agents/late.md"; s("0") + "  web/agents/late.md")'
  e no@17@web/agents/twin.md "R13: replace_all reaches a line that isn't named" 'all(s("1"); s("0"))'
  e no "R13: replace_all as the text true is no licence" 'edit(s("1"); s("0")) + {replace_all: "true"}'
  e ok "R13: + ( ) & \$ and a backslash in old_string and new_string are literal" '($b | ln(20)) as $o | edit($o; s("0") + $o[64:])'
  e no@21@web/agents/aab1 "R13: the line those match as a pattern" '($b | ln(21)) as $o | edit($o; s("0") + $o[64:])'
  e no "R13: & in new_string isn't old_string" 'edit(s("1"); "&")'
  e no "R14: a regex as old_string is not found" 'edit("[0-9]{64}  web/agents/reviewer.md"; s("0") + "  web/agents/reviewer.md")'
  e no "R14: a glob as old_string is not found" 'edit("*  web/agents/reviewer.md"; s("0") + "  web/agents/reviewer.md")'
  e no "R14: an escaped old_string is not found" 'edit("web/agents/reviewer\\.md"; "web/agents/reviewer.md")'
  e no@2@"for each mock" "R13: Edit that removes a comment" 'edit(($b | ln(2)); "")'
  e no "R13: Edit that joins two lines" 'edit("web/agents/reviewer.md\n"; "web/agents/reviewer.md")'
  e no "R13: Edit that adds a line" 'edit(s("1"); "# more\n" + s("0"))'

  # MultiEdit, in order.
  m no@5@web/agents/planner.md "R13: MultiEdit whose second edit isn't allowed" '[edit(s("1"); s("0")), edit(s("3"); s("0"))]'
  m no@5@web/agents/planner.md "R13: MultiEdit whose first edit isn't allowed" '[edit(s("3"); s("0")), edit(s("1"); s("0"))]'
  m ok "R13: MultiEdit whose second edit matches only what the first wrote" '[edit(s("1"); s("0")), edit("0" * 60; "9" * 60)]'
  m no "R14: the same two in the other order" '[edit("0" * 60; "9" * 60), edit(s("1"); s("0"))]'
  m ok "R13: MultiEdit is judged by what it leaves, not by each step" \
    '[edit("tag"; "tag tag"), edit("tag tag"; "tag"), all("  workspace/"; "  workspace/ workspace/"), all("  workspace/ workspace/"; "  workspace/"), edit(s("1"); s("0"))]'
  m no "R14: MultiEdit whose second edit isn't found" '[edit(s("1"); s("0")), edit("absent"; "x")]'
  m no "R14: MultiEdit with an empty old_string second" '[edit(s("1"); s("0")), edit(""; "x")]'
  m no@17@twin "R13: replace_all inside a MultiEdit" '[edit(s("2"); s("0")), all(s("1"); s("0"))]'
  for x in '[]' null '{}' '"text"' 7 '[null]' '["text"]' '[[]]' '[edit(s("1"); s("0")), null]' '[edit(s("1"); s("0")), {}]' \
    '[edit(s("1"); s("0")), {old_string: "tag"}]' '{a: edit(s("1"); s("0"))}'; do
    m no "R14: MultiEdit with edits $x" "$x"
  done
  try no "R14: MultiEdit without edits" MultiEdit '{}'

  # R14: tool input that can't be read, beside the Write and Edit above.
  for x in '{}' '{content: null}' '{content: 7}' '{content: [$b]}' '{content: {text: $b}}' '{content: true}'; do
    try no "R14: Write with ${x//\$b/the text}" Write "$x"
  done
  for x in '{}' '{old_string: s("1")}' '{new_string: s("0")}' 'edit(""; s("0"))' 'edit(null; s("0"))' 'edit(s("1"); null)' \
    'edit(1; s("0"))' 'edit(s("1"); 0)' 'edit([s("1")]; [s("0")])' 'edit(s("0"); s("9"))' 'edit("absent"; "x") + {replace_all: true}'; do
    e no "R14: Edit with $x" "$x"
  done
  try no "R14: a tool the guard doesn't know" Rewrite '{content: $b}'
  try no "R13: Edit is judged as an Edit, whatever content it carries" Edit 'edit(s("3"); s("0")) + {content: $b}'
  try no "R13: Write is judged as a Write, whatever old_string it carries" Write 'edit(s("1"); s("0")) + {content: ($b | sum(5; "0"))}'
  w no "R14: a NUL in a comment" 'at(2; .[:5] + "\u0000" + .[5:])'
  w no "R14: a NUL in a named sum" 'at(3; s("0") + "\u0000" + .[64:])'
  w no "R14: a NUL at the end" '. + "\u0000"'
  e no "R14: a NUL in new_string" 'edit(s("1"); s("0") + "\u0000")'
  m no "R14: a NUL in a MultiEdit" '[edit(s("1"); s("0")), edit("tag"; "tag\u0000")]'

  # The base is what counts, not the file on disk or HEAD.
  disk 'sum(5; "0")'
  e no@5@web/agents/planner.md "R13: another source's sum already changed on disk: an Edit of a named one" 'edit(s("1"); s("0"))'
  m no@5@web/agents/planner.md "R13: and a MultiEdit" '[edit(s("1"); s("0"))]'
  e ok "R13: and the Edit that puts it back" 'edit(s("0"); s("3"))'
  w ok "R13: and a Write, which replaces the file" 'sum(3; "0")'
  disk 'at(2; . + "\u0000")'
  e no "R14: a NUL in the file on disk" 'edit(s("1"); s("0"))'
  disk 'sum(4; "0")'
  e ok "R13: a named sum already changed on disk: an Edit of another" 'edit(s("1"); s("0"))'
  disk '. + "# more\n"'
  e no "R13: a line already added on disk" 'edit(s("1"); s("0"))'
  for c in "" "$IMPL"; do
    AGENT=$c x=${c:-the session}
    disk 'sum(5; "0")'; [[ -n "$c" ]] || commit "$R" "a change that isn't allowed"
    e no@5@web/agents/planner.md "R13: another source's sum already changed at HEAD: an Edit of a named one by $x" 'edit(s("1"); s("0"))'
    w no@5@web/agents/planner.md "R13: a Write that keeps HEAD's change, by $x" 'sum(5; "0") | sum(3; "0")'
    w ok "R13: a Write from the base's text, by $x" 'sum(3; "0")'
  done
  AGENT=""; disk 'sum(4; "0")'; commit "$R" "a change that is allowed"
  for c in "" "$IMPL"; do
    AGENT=$c; e ok "R13: a named sum already changed at HEAD: an Edit of another by ${c:-the session}" 'edit(s("1"); s("0"))'
  done
  AGENT=$IMPL FILE="$R/tests/branch.sha256"; pins "$PX$SUMS" "$SOURCES" "${PX}tests/branch.sha256" "$SOURCES"
  e no "R14: $IMPL, a file at HEAD that the base doesn't have" 'edit(s("1"); s("0"))'
  pins "${PX}tests/branch.sha256" "the whole file"
  e ok "R15: $IMPL, the same file by a whole-file row" 'edit(s("1"); s("0"))'
  AGENT="" FILE="$R/$SUMS"; pins "$PX$SUMS" "$SOURCES"; disk .

  # A linked worktree has its own copy; the same row covers it.
  cp "$B" "$wt/$SUMS"; disk 'sum(5; "0")'; FILE="$wt/$SUMS" PCWD=$wt
  e ok "R13: in a linked worktree, whatever the main checkout's copy holds" 'edit(s("1"); s("0"))'
  e no@5@web/agents/planner.md "R13: in a linked worktree, another source's sum" 'edit(s("3"); s("0"))'
  PCWD=$R FILE="$R/$SUMS"; disk .

  # Other ways to name the file.
  FILE=$SUMS; e ok "R13: a relative file_path" 'edit(s("1"); s("0"))'
  e no@5@web/agents/planner.md "R13: a relative file_path, another source's sum" 'edit(s("3"); s("0"))'
  FILE="$R/tests/link.sha256"; e ok "R13: through a link to the pinned file" 'edit(s("1"); s("0"))'
  e no@5@web/agents/planner.md "R13: through a link, another source's sum" 'edit(s("3"); s("0"))'
  FILE="$R/$SUMS"

  # R14: the file on disk.
  rm -f "$R/$SUMS"; e no "R14: Edit of a file missing on disk" 'edit(s("1"); s("0"))'
  mkdir "$R/$SUMS"; e no "R14: Edit where a directory is" 'edit(s("1"); s("0"))'
  disk .; chmod 000 "$R/$SUMS"
  if [[ ! -r "$R/$SUMS" ]]; then e no "R14: Edit of a file that can't be read" 'edit(s("1"); s("0"))'; fi  # root reads it anyway
  disk .; e ok "R14: the neighbour: the file is back" 'edit(s("1"); s("0"))'
  rm -f "$R/$SUMS"; ln -s other.sha256 "$R/$SUMS"
  payload Edit 'edit(s("1"); s("0"))'; feed "$G/payload"
  if [[ "$rc" == 2 && "$out" == *"tests/fixtures/other.sha256"* ]]; then ok; else bad "$TAG R13: a link where the pinned file was opens no other locked file (exit $rc)"; fi
  disk .

  # R14: sizes. Each file is on the base and on disk alike, and the edit itself is one a small file would pass.
  x="${PX}tests/fixtures"; pins "$PX$SUMS" "$SOURCES" "$x/exact" "$SOURCES" "$x/over" "$SOURCES" "$x/mid" "$SOURCES"
  FILE="$R/tests/fixtures/exact"; e ok "R14: a file of exactly 1 MiB" 'edit(s("1"); s("0"))'
  FILE="$R/tests/fixtures/over"; e no "R14: a file one byte over 1 MiB, by Edit" 'edit(s("1"); s("0"))'
  TEXT="$WORK/over"; w no "R14: a file one byte over 1 MiB, by Write" 'at(1; s("0") + .[64:])'
  FILE="$R/tests/fixtures/mid" TEXT="$WORK/mid"; w ok "R14: a Write of 200 kB" 'at(1; s("0") + .[64:])'
  e ok "R14: an Edit in 200 kB" 'edit(s("1"); s("0"))'
  # With no file allowed to grow, bash can't make the temp file a here-string this long needs.
  payload Edit 'edit(s("1") + "  web/agents/reviewer.md\n" + s("2"); s("1") + "  web/agents/reviewer.md\n" + s("0"))'
  feed "$G/payload"; judge no@2@web/gen/0.md "R13: another source's sum in 200 kB"
  out=$(trap '' XFSZ; ulimit -f 0; cd "$R" && env "KIT_ADAPTER=$A" "HAWTHORNE_APPROVED=$HA" "$GUARD" <"$G/payload" 2>&1); rc=$?
  code "$TAG R14: the same, with no temp file possible" 2
  FILE="$R/$SUMS" TEXT=$B
  m no "R14: a payload over 1 MiB, though what it leaves is allowed" \
    '("y" * 1100000) as $y | [edit("tag"; $y), edit($y; "tag"), edit(s("1"); s("0"))]'
  m ok "R14: the neighbour: the same edits, small" '("y" * 1100) as $y | [edit("tag"; $y), edit($y; "tag"), edit(s("1"); s("0"))]'
  for big in 1100000 1100; do
    disk "at(1; . + (\"~\" * $big))"; t=no; (( big > ONE_MIB )) || t=ok
    m "$t" "R14: $big bytes more on disk than on the base, all removed by the edit" '[all("~"; ""), edit(s("1"); s("0"))]'
  done
  disk .

  # R14: the base.
  FILE="$RDEL/$SUMS" PCWD=$RDEL; pins "$PXDEL$SUMS" "$SOURCES" "$PXBAD$SUMS" "$SOURCES"
  e ok "R14: the neighbour: a repo with its base branch" 'edit(s("1"); s("0"))'
  git -C "$RDEL" branch -q -D main
  for AGENT in "" "$IMPL"; do e no "R14: the base branch is gone, and HEAD is no substitute, for ${AGENT:-the session}" 'edit(s("1"); s("0"))'; done
  AGENT=""
  FILE="$RBAD/$SUMS" PCWD=$RBAD
  e ok "R14: the neighbour: a base whose file reads" 'edit(s("1"); s("0"))'
  x=$(git -C "$RBAD" rev-parse "main:$SUMS"); x="$RBAD/.git/objects/${x:0:2}/${x:2}"; chmod u+w "$x"; printf 'broken' >"$x"
  e no "R14: the base's copy can't be read" 'edit(s("1"); s("0"))'
  w no "R14: the base's copy can't be read, by Write" 'sum(3; "0")'
  FILE="$R/$SUMS" PCWD=$R

  # R15: more than one row for the file.
  pins "$PX$SUMS" "the whole file" "$PX$SUMS" "$SOURCES"
  w no@5@web/agents/planner.md "R15: a whole-file row, then a bounded one: bounded" 'sum(5; "0")'
  w ok "R15: a whole-file row, then a bounded one: a named sum" 'sum(3; "0")'
  pins "$PX$SUMS" "$SOURCES" "$PX$SUMS" "the whole file"
  w no@5@web/agents/planner.md "R15: a bounded row, then a whole-file one: bounded" 'sum(5; "0")'
  w ok "R15: a bounded row, then a whole-file one: a named sum" 'sum(3; "0")'
  pins "$PX$SUMS" "sum lines: agents/reviewer.md" "$PX$SUMS" "sum lines: agents/planner.md"
  w ok "R15: two bounded rows add up" 'sum(3; "0") | sum(5; "0") | sum(8; "0")'
  w no@4@web/skills/decide/SKILL.md "R15: two bounded rows, a source neither names" 'sum(3; "0") | sum(4; "0")'
  pins "$PX$SUMS" "sum lines: agents/reviewer.md" "${PX}tests/fixtures/other.sha256" "sum lines: agents/planner.md"
  w no@5@web/agents/planner.md "R15: another file's sources don't count for this one" 'sum(5; "0")'
  FILE="$R/tests/fixtures/other.sha256"
  w ok "R15: they count for their own" 'sum(5; "0")'
  w no@3@web/agents/reviewer.md "R15: and this one's don't count there" 'sum(3; "0")'
  FILE="$R/$SUMS"
  for x in 'sum lines:' 'sum lines:   ' 'sum lines: , ,'; do
    pins "$PX$SUMS" "$x"; w no "R13: '$x' names no source, so no line may change" 'sum(3; "0")'
  done

  # Green before the change: whole-file rows, and files no row opens.
  for x in "the whole file" "sums, not sum lines: agents/reviewer.md" "sum lines of agents/reviewer.md" "Sum lines: agents/reviewer.md"; do
    pins "$PX$SUMS" "$x" "${PX}tests/fixtures/other.sha256" "$SOURCES"
    w ok "R15: a whole-file row ($x) opens the whole file" 'sum(5; "0") | at(2; "# other") | . + "more\n"'
  done
  try ok "R15: a whole-file row reads no tool input" Edit 'edit(""; "x")'
  pins "$PX$SUMS" "sum lines: tests/other.sh, agents/reviewer.md"
  FILE="$R/tests/other.sh"; payload Edit 'edit("a"; "b")'; feed "$G/payload"
  if [[ "$rc" == 2 && "$out" == *"$NOT_PINNED"* ]]; then ok; else bad "$TAG R13: a source that is a locked test isn't opened by naming it (exit $rc)"; fi
  FILE="$R/tests/fixtures/other.sha256"; payload Write '{content: ($b | sum(3; "0"))}'; feed "$G/payload"
  if [[ "$rc" == 2 && "$out" == *"$NOT_PINNED"* ]]; then ok; else bad "$TAG R13: a bounded row opens no other file (exit $rc)"; fi
  FILE="$R/src/app.js"; e ok "R13: source passes" 'edit("a"; "b")'
  FILE="$R/$SUMS"
  if [[ -n "$PX" ]]; then
    for x in "$SUMS" "a/$SUMS" "src/b/$SUMS"; do
      pins "$x" "$SOURCES"; payload Write '{content: ($b | sum(3; "0"))}'; feed "$G/payload"
      if [[ "$rc" == 2 && "$out" == *"$NOT_PINNED"* ]]; then ok; else bad "$TAG R13: a row for $x isn't src/a's file (exit $rc)"; fi
    done
  fi
  pins "$PX$SUMS" "$SOURCES"; HA=""; payload Write '{content: ($b | sum(3; "0"))}'; feed "$G/payload"
  if [[ "$rc" == 2 && "$out" == *"existing test on main"* ]]; then ok; else bad "$TAG R13: outside a run the row counts for nothing (exit $rc)"; fi

  # A reader that fails, or isn't there, refuses: never "not bounded".
  pins "$PX$SUMS" "$SOURCES"
  mkdir -p "$G/core"; cp -R "$CORE/hooks" "$CORE/lib" "$CORE/VERSION" "$G/core/"; GUARD="$G/core/hooks/kit-guard-tests.sh"
  w ok "R14: the neighbour: a copy of the core" 'sum(3; "0")'
  for x in 'pp_pinned_bound() { return 1; }' 'pp_pinned_bound() { return 3; }' 'unset -f pp_pinned_bound'; do
    cp "$CORE/lib/plan-pins.sh" "$G/core/lib/plan-pins.sh"; printf '\n%s\n' "$x" >>"$G/core/lib/plan-pins.sh"
    payload Write '{content: ($b | sum(3; "0"))}'; feed "$G/payload"; code "$TAG R14: the guard with $x" 2
  done
  GUARD=$HOOK

  library
  generated
}

# ---- lib/plan-pins.sh ------------------------------------------------------------------------------------------------
lib_call() {  # lib_call <function> [<argument>]: stdin to it; stdout in $sout, stderr in $out, the exit in $rc (9: not there)
  env "KIT_ADAPTER=$A" "CORE_HOME=$CORE" ${HA:+"HAWTHORNE_APPROVED=$HA"} bash -c 'set -uo pipefail
    . "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/plan-pins.sh" || exit 9
    declare -F "$1" >/dev/null || exit 9
    "$@"' _ "$@" >"$G/lib.out" 2>"$G/lib.err"; rc=$?
  out=$(<"$G/lib.err"); sout=$(<"$G/lib.out")
}
table() {  # table <row>...: pp_table over a plan with these rows
  { printf '# Plan\n\n## Pinned locked edits\n\n| file | task | change |\n|---|---|---|\n'; printf '%s\n' "$@"
    printf '\n## Task index\n\n| id | size |\n|---|---|\n| T2 | S |\n| T3 | S |\n'; } >"$G/plan.md"
  lib_call pp_table <"$G/plan.md"
}
library() {
  local row why x name list pre='plan.md ## Pinned locked edits: ' f="$PX$SUMS"
  # R12: a good list passes, as it is written.
  for x in 'sum lines: agents/reviewer.md' 'sum lines:agents/reviewer.md' 'sum lines: agents/reviewer.md, skills/decide/SKILL.md' \
    'sum lines:  agents/reviewer.md  ,skills/decide/SKILL.md' "$SOURCES" 'sum lines: agents/.hidden.md'; do
    table "| \`$f\` | T2 | $x |"; eq "$TAG R12: '$x' passes" "$rc:$sout" "0:$f"$'\t'"T2"$'\t'"$x"
  done
  for x in 'the glob a* and /abs and a/../b' 'sums, not sum lines: /abs, a*' 'sum lines of /abs' 'Sum lines: a*'; do
    table "| \`$f\` | T2 | $x |"; eq "$TAG R12: '$x' is a whole-file row" "$rc:$sout" "0:$f"$'\t'"T2"$'\t'"$x"
  done
  while IFS='|' read -r name why list; do
    row="| \`$f\` | T2 | sum lines:${list//TAB/$'\t'} |"; row=${row//BEL/$'\a'}
    table "| \`tests/good.sh\` | T3 | fine |" "$row"
    x=${out#"$pre"}; x=${x%%" in the row: "*}
    if [[ "$rc" == 1 && "$out" == "$pre"*" in the row: | \`$f\` | T2 | sum lines:"* && "$x" =~ $why ]]; then ok
    else bad "$TAG R12: $name is refused, naming the row (exit $rc, wanted 1 and /$why/)"; fi
  done <<'LISTS'
an empty list|empty|
a list of spaces|empty|   
an empty entry in the middle|empty| agents/a.md, , agents/b.md
an empty entry first|empty| , agents/a.md
an empty entry last|empty| agents/a.md,
two commas together|empty| agents/a.md,,agents/b.md
an absolute source|absolute| /abs
an absolute source second|absolute| agents/a.md, /abs/b.md
a source holding ..|\.\.| a/../b
a source holding .. second|\.\.| agents/a.md, ../b.md
a * in a source|glob| a*
a ? in a source|glob| agents/a.md, a?.md
a [ in a source|glob| agents/[a].md
a control character in a source|control| agents/aBEL.md
a tab inside a source|control| agents/aTABb.md
LISTS
  # R15: a file pinned both ways is bounded, for one task as for two. pp_table drops a second row for the same file and
  # task, so the bounded one must survive that, or the plan be refused.
  for x in "the whole file|sum lines: agents/a.md" "sum lines: agents/a.md|the whole file"; do
    for name in T2 T3; do
      table "| \`$f\` | T2 | ${x%%|*} |" "| \`$f\` | $name | ${x#*|} |"
      if [[ "$rc" == 1 || $'\n'"$sout"$'\n' == *$'\t'"sum lines: agents/a.md"$'\n'* ]]; then ok
      else out="exit $rc"$'\n'"$sout"; bad "$TAG R15: '${x%%|*}' for T2 then '${x#*|}' for $name keeps the bounded row"; fi
    done
  done

  # pp_pinned_bound: the sources, nothing for a file that isn't bounded, and 1 for what can't be read.
  bound() { HA=${2:-$HA}; lib_call pp_pinned_bound "$f" </dev/null; eq "$TAG pp_pinned_bound: $1" "$rc:$sout" "$3"; }
  pins "$f" 'sum lines:  agents/a b.md ,agents/c\d.md' "${PX}tests/other.sh" "sum lines: agents/z.md"
  bound "a source a line, trimmed" "" $'0:agents/a b.md\nagents/c\\d.md'
  pins "$f" "the whole file" "$f" "sum lines: a.md" "$f" "sum lines: b.md"; bound "every bounded row's" "" $'0:a.md\nb.md'
  pins "$f" "the whole file"; bound "a whole-file row" "" "0:"
  pins "${PX}tests/other.sh" "sum lines: a.md"; bound "no row for the file" "" "0:"
  pins "$f" "sum lines: a.md"; printf '{"file": ' >"$APD/pinned.json"; bound "a pinned.json that isn't JSON" "" "1:"
  jq -nc --arg f "$f" '{file: $f, change: "sum lines: a.md"}' >"$APD/pinned.json"; bound "a pinned.json that is one object" "" "1:"
  jq -nc --arg f "$f" --arg p "$(printf '%0100d' 0)" '[{file: $f, change: "sum lines: a.md"}, {file: ($p * 11000), change: "x"}]' >"$APD/pinned.json"
  bound "a pinned.json over 1 MiB" "" "1:"
  pins "$f" "sum lines: a.md"; mv "$APD/pinned.json" "$APD/real.json"; ln -s real.json "$APD/pinned.json"; bound "a pinned.json that is a link" "" "1:"
  rm -f "$APD/pinned.json"; bound "no pinned.json" "" "1:"
  pins "$f" "sum lines: a.md"; bound "the control: it reads again" "" "0:a.md"
  bound "a relative approved copy" "settings.json" "1:"
  mkdir -p "$G/outside"; cp "$APD/"*.json "$G/outside/"; bound "an approved copy outside the approved directory" "$G/outside/settings.json" "1:"
  pins "$f" "$SOURCES"
}

# ---- The mocks -------------------------------------------------------------------------------------------------------
trees() {  # trees: R with its branch, big files and a worktree; RDEL and RBAD, whose bases the cases break
  local r
  for r in "$R" "$RDEL" "$RBAD"; do seed "$r"; done
  cp "$WORK/exact" "$WORK/over" "$WORK/mid" "$R/tests/fixtures/"; cp "$NOFINAL" "$R/tests/fixtures/nofinal.sha256"
  for r in "$R" "$RDEL" "$RBAD"; do commit "$r" base; git -C "$r" checkout -q -b topic; done
  cp "$B" "$R/tests/branch.sha256"; commit "$R" "a file the base doesn't have"
  git -C "$R" worktree add -q -b wt "$R/.claude/worktrees/wt" topic
  printf '.claude/\n' >>"$R/.git/info/exclude"
}
web() {
  TAG=web KN=mock-web-kit IMPL=mw-implementer CONF=.kit/mock.conf PX="" PXDEL="" PXBAD=""
  cp -R "$CORE/tests/mocks/web/kit" "$G/kit" || return 1
  A="$G/kit/adapter.conf" R="$G/repo" RDEL="$G/del" RBAD="$G/bad"
  trees; suite
}
ws() {
  TAG=ws KN=mock-workspace-kit IMPL=ws-implementer CONF="" PX=src/a/ PXDEL=src/del/ PXBAD=src/bad/
  cp -R "$CORE/tests/mocks/workspace/kit" "$G/kit" || return 1
  mkdir -p "$G/ws/.wskit"; printf 'BASE_BRANCH=main\n' >"$G/ws/.wskit/kit.conf"
  A="$G/kit/adapter.conf" R="$G/ws/src/a" RDEL="$G/ws/src/del" RBAD="$G/ws/src/bad"
  trees; suite
}
group() { G="$WORK/g-$1"; mkdir -p "$G"; pass=0 fail=0; "$1"; printf '%s %s\n' "$pass" "$fail" >"$G/counts"; }

pids=()
for g in web ws; do ( group "$g" ) >"$WORK/$g.log" 2>&1 & pids+=("$!"); done
for p in "${pids[@]}"; do wait "$p"; done
for g in web ws; do
  cat "$WORK/$g.log"
  # A group writes its counts last, so one that died has none.
  if read -r p f 2>/dev/null <"$WORK/g-$g/counts" && [[ "$p" =~ ^[0-9]+$ && "$f" =~ ^[0-9]+$ ]] && (( p + f > 200 )); then
    echo "# $g: $p passed, $f failed"; pass=$((pass + p)) fail=$((fail + f))
  else out=$(tail -n 5 "$WORK/$g.log"); bad "the $g group ran to its end"; fi
done
chmod -R u+rwX "$WORK" 2>/dev/null
finish
