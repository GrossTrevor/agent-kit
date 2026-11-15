#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal $ prompts, backticks and child-bash bodies
# lib/steps.sh (user-steps T1, R12-R15): every problem steps_lint names, word for word and with its line; --generated;
# ignored fences; steps_count; the emitters; what sourcing defines; and the R13 property over generated step lists.
# Synthetic data only. Needs no git history.
#
# The line a problem names is the line it's found on: the `---` for `no blank line before ---` and for `neither a block
# nor what to do`; the header for `no --- before step N`, `step N: expected step M` and `malformed step header`; the
# opening fence for `fence must be bash or text`; the closing fence for `empty block`; the body line for `more than one
# line`, `a $ prompt` and `a # comment`; the text line for `text after the block`. At the end of the input,
# `unclosed fence` names the fence's opening line and `no --- after the last step` the input's last line.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"

B='```'                 # a fence marker
D=$'\xe2\x80\x94'       # the em dash, U+2014, as bytes, so this file means the same under any locale
EN=$'\xe2\x80\x93'      # an en dash, U+2013, which a header must not use
F="$WORK/case.md"
put() { printf '%s\n' "$@" > "$F"; }
says() {  # says <name> <want> [<option>...]: steps_lint on $F prints exactly <want> and exits 1
  local name=$1 want=$2; shift 2
  run steps_lint "$@" "$F"; code "$name: exits 1" 1; eq "$name: prints '$want'" "$out" "$want"
}
clean() {  # clean <name> [<option>...]: steps_lint on $F prints nothing and exits 0
  local name=$1; shift
  run steps_lint "$@" "$F"; code "$name: exits 0" 0; eq "$name: prints nothing" "$out" ""
}
line_in() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line '$2')"; fi; }

# ---- Well-formed lists ------------------------------------------------------------------------------------------
put "Here's what's left, in order:" "" \
  "---" "" \
  "**Step 1 $D Push the ship branch** (expect: \`branch 'ship/x' set up to track 'origin/ship/x'\`)" \
  "${B}bash" "git push -u origin ship/x" "$B" "" \
  "---" "" \
  "**Step 2 $D Start the night** (in your own terminal)" \
  "It refuses inside Claude Code." \
  "${B}bash" "hawthorne start" "$B" "" \
  "---" "" \
  "**Step 3 $D Answer the open decisions** (optional: only to change a default)" \
  "${B}text" "/decide user-steps" "$B" "" \
  "---" "" \
  "**Step 4 $D Open the PR**" \
  "In the browser, open a PR from \`ship/x\` into \`main\`." "" \
  "---" "" \
  "One can be run here by typing \`! \` first."
clean "a chat list: bash, text and manual steps, prose, expect, optional and terminal notes"
clean "the same with --generated" --generated
run steps_lint - < "$F"; code "reads stdin for -: exits 0" 0; eq "reads stdin for -: prints nothing" "$out" ""
run steps_count "$F"; eq "steps_count counts its 4 headers" "$out" 4

# The rule's own example (design.md, "The rule").
put "---" "" "**Step 1 $D Push the ship branch** (expect: \`branch 'ship/x' set up to track 'origin/ship/x'\`)" \
  "${B}bash" "git push -u origin ship/x" "$B" "" "---"
clean "the rule's example"

# The morning report's example (design.md, "An example"): several lines a block, which only --generated allows.
put "### nightly" "Evidence: \`.agent/evidence/ship/nightly.md\`" "" \
  "---" "" \
  "**Step 1 $D Send ship/nightly for review**" \
  "${B}bash" "git switch ship/nightly" "git push -u origin ship/nightly" \
  "gh pr create --base main --head ship/nightly --title \"nightly\" --body-file .agent/evidence/ship/nightly.md" "$B" "" \
  "---" "" \
  "**Step 2 $D Record that the PR is open**" "${B}bash" "kit-status mark nightly pr-open" "$B" "" \
  "---" "" \
  "**Step 3 $D Once it's merged, record it**" "${B}bash" "kit-status mark nightly merged" "$B" "" \
  "---" "" \
  "**Step 4 $D Once it's deployed, record the stage** (optional: skip if you don't deploy this)" \
  "The kit doesn't know this repo's deploy command or stages: see the evidence file, and put the stage's name in place of \`<stage>\`." \
  "${B}bash" "kit-status mark nightly deployed <stage>" "$B" "" \
  "---"
clean "the report's example, with --generated" --generated
says "the report's example, without --generated" $'9: step 1: more than one line\n10: step 1: more than one line'
run steps_count "$F"; eq "steps_count on the report's example" "$out" 4

# ---- Every problem, word for word -------------------------------------------------------------------------------
put "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "---"
says "a --- straight after a block" "7: no blank line before ---"
put "Run these:" "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "" "---"
says "a --- straight after prose, before the list" "2: no blank line before ---"
put "---" "" "**Step 1 $D Open the PR**" "Open it in the browser." "---"
says "a --- straight after a manual step's prose" "5: no blank line before ---"

put "Run this:" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "" "---"
says "a header with prose above it, not ---" "3: no --- before step 1"
put "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "" "---"
says "a header on the first line" "1: no --- before step 1"

put "---" "" "**Step 2 $D Push it**" "${B}bash" "git push" "$B" "" "---"
says "numbering that starts at 2" "3: step 2: expected step 1"
put "---" "" "**Step 1 $D Switch**" "${B}bash" "git switch ship/x" "$B" "" \
  "---" "" "**Step 3 $D Push it**" "${B}bash" "git push" "$B" "" "---"
says "a skipped number" "10: step 3: expected step 2"
put "---" "" "**Step 1 $D Switch**" "${B}bash" "git switch ship/x" "$B" "" \
  "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "" "---"
says "a repeated number" "10: step 1: expected step 2"

for h in "**Step 1 - Push it**" "**Step 1 $EN Push it**" "**Step one $D Push it**" "**Step 0 $D Push it**" \
  "**Step 01 $D Push it**" "**Step 1 $D Push it" "**Step 1 $D **" "**Step 1 ${D}Push it**" "**Step 1 $D Push it**(expect: x)"; do
  put "---" "" "$h" "" "---"
  says "a malformed header, $h" "3: malformed step header"
  run steps_count "$F"; eq "steps_count doesn't count $h" "$out" 0
done

put "---" "" "**Step 1 $D Push it**" "${B}sh" "git push" "$B" "" "---"
says "a sh fence" "4: step 1: fence must be bash or text"
put "---" "" "**Step 1 $D Push it**" "$B" "git push" "$B" "" "---"
says "a fence with no language" "4: step 1: fence must be bash or text"
put "---" "" "**Step 1 $D Switch**" "${B}text" "/decide x" "$B" "" \
  "---" "" "**Step 2 $D Push it**" "From the repo root:" "${B}zsh" "git push" "$B" "" "---"
says "a zsh fence after prose, in step 2" "12: step 2: fence must be bash or text"

put "---" "" "**Step 1 $D Push it**" "${B}bash" "$B" "" "---"
says "an empty block" "5: step 1: empty block"

put "---" "" "**Step 1 $D Push it**" "${B}bash" "git switch ship/x" "git push" "$B" "" "---"
says "two lines in a block" "6: step 1: more than one line"
clean "two lines in a block, with --generated" --generated

put "---" "" "**Step 1 $D Push it**" "${B}bash" '$ git push' "$B" "" "---"
says "a \$ prompt" '5: step 1: a $ prompt'
says "a \$ prompt, with --generated" '5: step 1: a $ prompt' --generated
put "---" "" "**Step 1 $D Switch**" "${B}bash" "git switch ship/x" "$B" "" \
  "---" "" "**Step 2 $D Decide**" "${B}text" '$ /decide x' "$B" "" "---"
says "a \$ prompt in step 2's text block" '12: step 2: a $ prompt'

put "---" "" "**Step 1 $D Push it**" "${B}bash" "# push the branch" "$B" "" "---"
says "a # comment" "5: step 1: a # comment"
put "---" "" "**Step 1 $D Push it**" "${B}bash" "# push the branch" "git push -u origin ship/x" "# then switch back" "git switch main" "$B" "" "---"
clean "# lines and several lines, with --generated" --generated
put "---" "" "**Step 1 $D Push it**" "${B}bash" "# push the branch" '$ git push' "$B" "" "---"
says "--generated lets # through but still refuses \$" '6: step 1: a $ prompt' --generated

put "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "You should see the new branch." "" "---"
says "text after the block" "7: step 1: text after the block"

put "---" "" "**Step 1 $D Push it**" "" "---"
says "a step with neither a block nor prose" "5: step 1: neither a block nor what to do"

put "---" "" "**Step 1 $D Push it**" "${B}bash" "git push"
run steps_lint "$F"; code "an unclosed fence: exits 1" 1; line_in "an unclosed fence names its opening line" "4: unclosed fence"
run steps_lint --generated "$F"; code "an unclosed fence, with --generated: exits 1" 1
line_in "an unclosed fence, with --generated, names its opening line" "4: unclosed fence"

put "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B"
says "no --- after the last step's block" "6: no --- after the last step"
put "---" "" "**Step 1 $D Open the PR**" "Open it in the browser."
says "no --- after a manual last step" "4: no --- after the last step"
put "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" ""
says "no --- after the last step, ending on a blank line" "7: no --- after the last step"

# Output and exit: problems on stdout, one "<line>: <problem>" each.
put "Run this:" "**Step 1 $D Push it**" "${B}sh" "git push" "git switch main" "$B" "done" "---"
run steps_lint "$F"; code "several problems: exits 1" 1
hasnt "every line is <line>: <problem>" '^([^0-9]|[0-9]+[^0-9:]|[0-9]+:[^ ]|[0-9]+: $)'
has "several problems: the header" '^2: no --- before step 1$'
has "several problems: the fence" '^3: step 1: fence must be bash or text$'
has "several problems: the second line" '^5: step 1: more than one line$'
has "several problems: the text after" '^7: step 1: text after the block$'
has "several problems: the ---" '^8: no blank line before ---$'
got=$(steps_lint "$F" 2>/dev/null); eq "problems go to stdout" "$got" "$out"

# ---- Fences no header precedes are ignored ----------------------------------------------------------------------
put "Here's the log:" "$B" '$ hawthorne report' "# a comment" "a second line" "$B" "" "${B}json" '{"a": 1}' "$B" "" \
  "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "" "---" "" \
  "And after the list:" "${B}bash" '$ ls' "# x" "two" "$B"
clean "fences before the first header and after the last --- are ignored"
put "The format, for reference:" "" "${B}\`markdown" "---" "**Step 1 $D Push it**" "${B}bash" '$ git push' "# c" "$B" \
  "text after" "---" "${B}\`" "" \
  "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "" "---"
clean "a 4-backtick fence holding a step block is ignored, its \`\`\` lines don't close it, and its header doesn't count"

# ---- The em dash under any locale -------------------------------------------------------------------------------
all_locales=$(locale -a 2>/dev/null)
utf8=$(grep -m1 -iE '^(C|en_US)\.utf-?8$' <<<"$all_locales")
locales=(C POSIX); if [[ -n "$utf8" ]]; then locales+=("$utf8"); else echo "# no UTF-8 locale here: C and POSIX only"; fi
in_loc() { run env LC_ALL="$loc" bash --noprofile --norc -c '. "$1"; "${@:2}"' _ "$LIB" "$@"; }  # in_loc <cmd>...: under $loc
for loc in "${locales[@]}"; do
  put "---" "" "**Step 1 $D Café, then push** (expect: \`done\`)" "${B}bash" "git push" "$B" "" "---"
  in_loc steps_lint "$F"; code "LC_ALL=$loc: an em dash header passes: exits 0" 0; eq "LC_ALL=$loc: prints nothing" "$out" ""
  in_loc steps_count "$F"; eq "LC_ALL=$loc: steps_count sees it" "$out" 1
  for h in "**Step 1 $EN Push it**" "**Step 1 - Push it**"; do
    put "---" "" "$h" "" "---"
    in_loc steps_lint "$F"; code "LC_ALL=$loc: $h is refused" 1; eq "LC_ALL=$loc: $h is malformed" "$out" "3: malformed step header"
  done
done

# ---- steps_count ------------------------------------------------------------------------------------------------
put "No steps here." "" "---" ""
run steps_count "$F"; eq "steps_count with no headers" "$out" 0
put "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "" "---"
run steps_count "$F"; code "steps_count with one header: exits 0" 0; eq "steps_count with one header" "$out" 1
put "---" "" "**Step 1 $D A**" "${B}bash" "a" "$B" "" "---" "" "**Step 2 $D B**" "Do it by hand." "" \
  "---" "" "**Step 3 $D C**" "${B}text" "/c" "$B" "" "---"
run steps_count "$F"; code "steps_count with three headers: exits 0" 0; eq "steps_count with three headers" "$out" 3
run steps_count - < "$F"; eq "steps_count reads stdin for -" "$out" 3

# ---- The emitters -----------------------------------------------------------------------------------------------
printf '%s\n' "git switch ship/x" "# push it" "git push -u origin ship/x" > "$WORK/cmds"
printf '%s\n' "/decide x" > "$WORK/cmd-text"
{
  steps_reset
  steps_step 'Send ship/x for *review*' 'Evidence is attached.'
  steps_body bash < "$WORK/cmds"
  steps_step 'Pick the next spec'
  steps_body text < "$WORK/cmd-text"
  steps_step 'Open the PR in the browser' 'Open it from the branch page.' 'Then come back here.'
  steps_end
} > "$WORK/emit.md"
eq "the emitters keep STEPS_N in the caller's shell" "${STEPS_N:-unset}" 3
printf '%s\n' "" "---" "" "**Step 1 $D Send ship/x for review**" "Evidence is attached." \
  "${B}bash" "git switch ship/x" "# push it" "git push -u origin ship/x" "$B" \
  "" "---" "" "**Step 2 $D Pick the next spec**" "${B}text" "/decide x" "$B" \
  "" "---" "" "**Step 3 $D Open the PR in the browser**" "Open it from the branch page." "Then come back here." \
  "" "---" "" > "$WORK/emit-want.md"
if cmp -s "$WORK/emit.md" "$WORK/emit-want.md"; then ok
else out=$(diff "$WORK/emit-want.md" "$WORK/emit.md"); bad "the emitters print exactly the steps (steps_step strips *)"; fi
run steps_lint --generated "$WORK/emit.md"; code "the emitters' output passes --generated: exits 0" 0
eq "the emitters' output passes --generated: prints nothing" "$out" ""
run steps_lint "$WORK/emit.md"; code "without --generated, the emitted 3-line block is refused" 1
has "... naming its second line" '^8: step 1: more than one line$'
has "... and its # line" '^8: step 1: a # comment$'
run steps_count "$WORK/emit.md"; eq "steps_count on the emitters' output" "$out" 3

steps_step '**Fourth**' > "$WORK/emit2.md"
printf '%s\n' "" "---" "" "**Step 4 $D Fourth**" > "$WORK/emit2-want.md"
if cmp -s "$WORK/emit2.md" "$WORK/emit2-want.md"; then ok
else out=$(diff "$WORK/emit2-want.md" "$WORK/emit2.md"); bad "without steps_reset, the numbers run on, and * is stripped"; fi
steps_reset; eq "steps_reset sets STEPS_N to 0" "${STEPS_N:-unset}" 0
steps_step 'Again' > "$WORK/emit3.md"
got=$(sed -n 4p "$WORK/emit3.md"); eq "after steps_reset, the next step is 1" "$got" "**Step 1 $D Again**"

# ---- R15: what sourcing defines, and what calling leaves -----------------------------------------------------------
want_ere='^\*\*Step ([1-9][0-9]*) '"$D"' [^*]+\*\*( .*)?$'
eq "STEPS_HEADER_ERE is design.md's" "${STEPS_HEADER_ERE:-unset}" "$want_ere"
h="**Step 12 $D Push it** (expect: \`done\`)"
if [[ "$h" =~ $STEPS_HEADER_ERE ]] && [[ "${BASH_REMATCH[1]}" == 12 ]]; then ok; else out=$h; bad "STEPS_HEADER_ERE matches a header and captures its number"; fi

put "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "$B" "" "---"
printf 'git push\n' > "$WORK/cmd1"
run bash --noprofile --norc -c '
  set -euo pipefail
  v0="" v1="" v2="" f1="" want=""
  extra() {  # extra <before> <after> <label>: each name only in <after>, bar the ones lib/steps.sh may set
    LC_ALL=C comm -13 <(printf "%s\n" "$1") <(printf "%s\n" "$2") | while read -r v; do
      case $v in STEPS_N|STEPS_HEADER_ERE|BASH_REMATCH) ;; *) echo "$3: $v" ;; esac
    done
  }
  v0=$(compgen -v | LC_ALL=C sort)
  . "$1"
  v1=$(compgen -v | LC_ALL=C sort); f1=$(compgen -A function)
  extra "$v0" "$v1" "sourcing defines"
  if grep -qx STEPS_HEADER_ERE <<<"$v1"; then echo "STEPS_HEADER_ERE is set"; fi
  for want in steps_lint steps_count steps_reset steps_step steps_body steps_end; do
    grep -qx -- "$want" <<<"$f1" || echo "missing function: $want"
  done
  steps_reset
  { steps_step "Push it" "prose"; steps_body bash < "$3"; steps_end; } > /dev/null
  steps_lint "$2" > /dev/null; steps_lint --generated "$2" > /dev/null; steps_count "$2" > /dev/null
  v2=$(compgen -v | LC_ALL=C sort)
  extra "$v1" "$v2" "calling leaves"
  echo "STEPS_N=$STEPS_N"
' _ "$LIB" "$F" "$WORK/cmd1"
code "sources and runs under set -euo pipefail" 0
has "sourcing sets STEPS_HEADER_ERE" '^STEPS_HEADER_ERE is set$'
hasnt "sourcing defines no variable but STEPS_N and STEPS_HEADER_ERE" '^sourcing defines: '
hasnt "every documented function is defined" '^missing function: '
hasnt "calling the functions leaves no variable but STEPS_N" '^calling leaves: '
has "and STEPS_N counts the step" '^STEPS_N=1$'

# Bash, coreutils and awk only: a PATH holding nothing else gives the same results.
mkdir -p "$WORK/minbin"
ln -s "$(readlink -f "$(type -P awk)")" "$WORK/minbin/awk"
for c in cat head tail wc cut tr sort uniq echo printf test basename dirname mktemp rm mkdir ls tee paste seq expr env \
  true false comm fold od cksum date stat touch cp mv ln chmod readlink realpath pwd; do
  p=$(type -P "$c") && ln -s "$p" "$WORK/minbin/$c"
done
bash_bin=$(type -P bash)
probe='. "$1"; steps_lint "$2"; echo "rc=$?"; steps_lint --generated "$2"; echo "rc=$?"; steps_count "$2"
  steps_reset; steps_step "Push it" "prose"; steps_body bash < "$3"; steps_end'
put "---" "" "**Step 1 $D Push it**" "${B}bash" "git push" "git switch main" "$B" "Then:" "" "---"
run "$bash_bin" --noprofile --norc -c "$probe" _ "$LIB" "$F" "$WORK/cmd1"; full=$out
run env PATH="$WORK/minbin" "$bash_bin" --noprofile --norc -c "$probe" _ "$LIB" "$F" "$WORK/cmd1"
hasnt "with only coreutils and awk on PATH, nothing is missing" 'command not found|No such file'
eq "with only coreutils and awk on PATH, the same output" "$out" "$full"

# ---- R13: the property --------------------------------------------------------------------------------------------
TITLES=("Push the ship branch" "Record that the PR is open" "Go to repo-a" "Merge it into main" "Read the change"
  "Café menu, then the review" "Start the night")
NOTES=("" "" " (expect: \`branch 'ship/x' set up to track 'origin/ship/x'\`)" " (optional: skip if you don't deploy this)"
  " (in your own terminal)" " (optional: once it's merged) (in your own terminal)")
CMDS_BASH=("git push -u origin ship/nightly" "kit-status mark nightly merged" "cd ~/src/repo-a"
  "bash ~/src/repo-a/.agent/actions/01-ship.sh" "git diff main...ship/nightly" "git switch main")
CMDS_TEXT=("/decide user-steps" "/hawthorne report" "/moab checkin night-2")
PROSE=("This records the merge." "Run it from the repo root." "The kit doesn't know this repo's deploy command: see the evidence file."
  "Open a PR in the browser, from \`ship/x\` into \`main\`." "It refuses inside Claude Code, so use your own terminal.")
MUTATIONS=(blank second prompt skip unclosed final)

gen() {  # gen: a random well-formed list in L; S_* hold each step's 0-based line indexes, DASH every --- line
  local n i p kinds=() fenced=0 kind title note
  L=() S_N=0 S_TITLE=() S_NOTE=() S_HDR=() S_OPEN=() S_BODY=() S_CLOSE=() DASH=() FENCED=()
  n=$((RANDOM % 9 + 1))
  for ((i = 1; i <= n; i++)); do kinds[i]=$((RANDOM % 3)); (( kinds[i] < 2 )) && fenced=1; done  # 0 bash, 1 text, 2 manual
  (( fenced )) || kinds[RANDOM % n + 1]=0
  if (( RANDOM % 2 )); then L+=("Here's what's left, in order:" ""); fi
  for ((i = 1; i <= n; i++)); do
    kind=${kinds[i]} title=${TITLES[RANDOM % ${#TITLES[@]}]} note=${NOTES[RANDOM % ${#NOTES[@]}]}
    DASH+=("${#L[@]}"); L+=("---" "")
    S_HDR[i]=${#L[@]} S_TITLE[i]=$title S_NOTE[i]=$note
    L+=("**Step $i $D $title**$note")
    if (( kind == 2 )); then p=$((RANDOM % 2 + 1)); else p=$((RANDOM % 3)); fi
    for ((; p > 0; p--)); do L+=("${PROSE[RANDOM % ${#PROSE[@]}]}"); done
    if (( kind < 2 )); then
      FENCED+=("$i"); S_OPEN[i]=${#L[@]}
      if (( kind == 0 )); then L+=("${B}bash" "${CMDS_BASH[RANDOM % ${#CMDS_BASH[@]}]}")
      else L+=("${B}text" "${CMDS_TEXT[RANDOM % ${#CMDS_TEXT[@]}]}"); fi
      S_BODY[i]=$(( ${#L[@]} - 1 )) S_CLOSE[i]=${#L[@]}; L+=("$B")
    fi
    L+=("")
  done
  DASH+=("${#L[@]}"); L+=("---")
  if (( RANDOM % 2 )); then L+=("" "That's all for tonight."); fi
  S_N=$n
}

mutate() {  # mutate <kind>: M is L with one mutation of that kind, WANT the line steps_lint must print for it
  local d k b c i cands=()
  M=("${L[@]}")
  case $1 in
    blank)  # drop the blank line before a ---
      for d in "${DASH[@]}"; do (( d > 0 )) && cands+=("$d"); done
      d=${cands[RANDOM % ${#cands[@]}]}
      M=("${L[@]:0:d-1}" "${L[@]:d}"); WANT="$d: no blank line before ---" ;;
    second)  # a second body line
      k=${FENCED[RANDOM % ${#FENCED[@]}]} b=${S_BODY[k]}
      M=("${L[@]:0:b+1}" "echo a second line" "${L[@]:b+1}"); WANT="$((b + 2)): step $k: more than one line" ;;
    prompt)  # a $ prompt on the body line
      k=${FENCED[RANDOM % ${#FENCED[@]}]} b=${S_BODY[k]}
      M[b]="\$ ${L[b]}"; WANT="$((b + 1)): step $k: a \$ prompt" ;;
    skip)  # a gap in the numbers at step k: k and every later step move up by one
      k=$((RANDOM % S_N + 1))
      for ((i = k; i <= S_N; i++)); do M[S_HDR[i]]="**Step $((i + 1)) $D ${S_TITLE[i]}**${S_NOTE[i]}"; done
      WANT="$((S_HDR[k] + 1)): step $((k + 1)): expected step $k" ;;
    unclosed)  # drop the last block's closing fence
      k=${FENCED[${#FENCED[@]} - 1]} c=${S_CLOSE[k]}
      M=("${L[@]:0:c}" "${L[@]:c+1}"); WANT="$((S_OPEN[k] + 1)): unclosed fence" ;;
    final)  # drop the --- after the last step
      d=${DASH[${#DASH[@]} - 1]}
      M=("${L[@]:0:d}" "${L[@]:d+1}"); WANT="${#M[@]}: no --- after the last step" ;;
  esac
}

corpus() {  # corpus <dir>: RANDOM=13, then 200 lists and six mutations of each, as files; no subshells, so no reseeding
  local t m
  mkdir -p "$1"; RANDOM=13
  for ((t = 1; t <= 200; t++)); do
    gen; printf '%s\n' "${L[@]}" > "$1/$t.md"; printf '%s\n' "$S_N" > "$1/$t.n"
    for m in "${MUTATIONS[@]}"; do mutate "$m"; printf '%s\n' "${M[@]}" > "$1/$t.$m.md"; printf '%s\n' "$WANT" > "$1/$t.$m.want"; done
  done
}
corpus "$WORK/prop"; corpus "$WORK/prop2"
if diff -rq "$WORK/prop" "$WORK/prop2" > /dev/null; then ok; else out=""; bad "R13: the generated lists are the same every time"; fi

declare -A nfail=() first=()
note_fail() {  # note_fail <kind> <file> <wanted>
  nfail[$1]=$(( ${nfail[$1]:-0} + 1 ))
  [[ -n "${first[$1]:-}" ]] || first[$1]="$2: wanted '$3', exit 1; got exit $rc:"$'\n'"$out"$'\n'"--- input:"$'\n'"$(cat -n "$2")"
}
for ((t = 1; t <= 200; t++)); do
  f="$WORK/prop/$t.md"
  run steps_lint "$f"; if (( rc != 0 )) || [[ -n "$out" ]]; then note_fail well-formed "$f" "nothing, exit 0"; fi
  run steps_lint --generated "$f"; if (( rc != 0 )) || [[ -n "$out" ]]; then note_fail well-formed-generated "$f" "nothing, exit 0"; fi
  run steps_count "$f"; n=$(cat "$WORK/prop/$t.n"); [[ "$out" == "$n" ]] || note_fail count "$f" "$n"
  for m in "${MUTATIONS[@]}"; do
    f="$WORK/prop/$t.$m.md" want=$(cat "$WORK/prop/$t.$m.want")
    run steps_lint "$f"
    if (( rc == 1 )) && grep -qxF -- "$want" <<<"$out"; then :; else note_fail "$m" "$f" "$want"; fi
  done
done
for k in well-formed well-formed-generated count "${MUTATIONS[@]}"; do
  if (( ${nfail[$k]:-0} == 0 )); then ok; else out=${first[$k]}; bad "R13 $k: wrong on ${nfail[$k]} of 200 lists (the first is below)"; fi
done

finish
