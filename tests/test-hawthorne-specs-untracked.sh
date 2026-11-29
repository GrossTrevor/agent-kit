#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks and regexes
# core-pipeline-places T7 (R12, R13, R25, R26; D-1 A, D-4 A): hawthorne preflight and init with personal specs.
# claude is tests/stub-claude.sh (as tests/test-contract.sh installs it; preflight only asks it for --help), and the
# kits' verify commands are stubs that pass. On scratch copies of both mocks under $WORK, with tests/lib.sh's HOME,
# the core by path, and no git history of this repo.
# - R13: a workspace (the workspace mock) whose root isn't a git repo, with the spec and plan only on disk at the root:
#   preflight passes and finds the spec approved with its plan, and init makes a run with its task, under
#   SPECS_TRACKED=yes and under no.
# - R12, one repo (the web mock), SPECS_TRACKED=no, the spec only on disk under docs/specs/:
#     - not excluded: preflight FAILs with a line naming docs/specs/ and .git/info/exclude, before its clean-tree line;
#     - with docs/specs/ in .git/info/exclude, preflight passes;
#     - with the line removed again, init exits 2, makes no run, and prints a step list that steps_lint passes; one
#       step's block is a single line appending to that repo's .git/info/exclude (D-4 A);
#     - running that block (from another directory) makes git ignore docs/specs/, and init then makes the run.
# - R12/R13, SPECS_TRACKED=yes, one repo: with the spec committed, preflight's and init's output is the same whether
#   or not docs/specs/ is excluded (run ids aside); with an untracked spec that isn't ignored, preflight's FAILs are
#   only 0.4.0's (the dirty tree, and verify not run), and nothing names an exclude file.
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/scratch"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
spec() {  # spec <adapter> <kit root> <specs dir> <slug>: requirements and a one-task plan on disk, approved
  local a=$1 root=$2 dir=$3 slug=$4
  mkdir -p "$root/$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$root/$dir/$slug/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$root/$dir/$slug/plan.md"
  (cd "$root" && KIT_ADAPTER="$a" "$KS" init "$slug" >/dev/null 2>&1 && KIT_ADAPTER="$a" "$KS" sync "$slug" >/dev/null 2>&1 \
    && KIT_ADAPTER="$a" "$KS" set "$slug" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $slug in $root"; bad "fixture: the $slug spec is set up and approved"; }
}
NOW=1893456000
hw() {  # hw <adapter> <dir> <args...>: hawthorne from <dir>, stdout and stderr in $out, the exit in $rc
  local a=$1 d=$2; shift 2
  NOW=$((NOW + 60))
  out=$(cd "$d" && env KIT_ADAPTER="$a" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$d" "$out" "$rc"; fi
  return 0
}
init() { hw "$1" "$2" init "$3" --budget 1h --delegation-file "$WORK/deleg.md"; }
runs() { local n=0 f; for f in "$1"/.agent/hawthorne/run-*.json; do [[ -f "$f" ]] && n=$((n + 1)); done; echo "$n"; }
current_json() { printf '%s/.agent/hawthorne/run-%s.json' "$1" "$(cat "$1/.agent/hawthorne/current" 2>/dev/null)"; }
# step_lists <file> <prefix>: each step list in <file> to <prefix>.<n>.md; prints how many (as test-steps-docs.sh)
step_lists() {
  LC_ALL=C S1="**Step 1 $D " awk -v pre="$2" '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
    function ticks(s,   n) { s = trim(s); n = 0; while (substr(s, n + 1, 1) == "`") n++; return n }
    { L[NR] = $0 }
    END {
      s1 = ENVIRON["S1"]; n = 0
      for (i = 1; i <= NR; i++) {
        if (index(trim(L[i]), s1) != 1) continue
        ind = substr(L[i], 1, index(L[i], "*") - 1)
        start = i
        for (j = i - 1; j >= 1; j--) { if (trim(L[j]) == "") continue; if (trim(L[j]) == "---") start = j; break }
        last = NR; m = 0
        for (j = i + 1; j <= NR; j++) {
          t = trim(L[j]); f = ticks(L[j])
          if (m) { if (f >= m && f == length(t)) m = 0; continue }
          if (f >= 3) { m = f; continue }
          if (L[j] ~ /^#+ /) { last = j - 1; break }
          if (t == "---") {
            for (k = j + 1; k <= NR && trim(L[k]) == ""; k++) ;
            if (k > NR || index(trim(L[k]), "**Step ") != 1) { last = j; break }
          }
        }
        n++; f = pre "." n ".md"
        for (j = start; j <= last; j++) {
          l = L[j]; if (ind != "" && index(l, ind) == 1) l = substr(l, length(ind) + 1)
          print l > f
        }
        close(f); i = last
      }
      print n
    }' "$1"
}
# blocks <file>: each fenced block's body in <file>, one block a line (a block of several lines is joined by " ;; ")
blocks() {
  awk '
    function ticks(s,   n) { n = 0; while (substr(s, n + 1, 1) == "`") n++; return n }
    { t = $0; sub(/^[ \t]+/, "", t); sub(/[ \t\r]+$/, "", t) }
    m == 0 && ticks(t) >= 3 { m = ticks(t); b = ""; nb = 0; next }
    m > 0 && ticks(t) >= m && ticks(t) == length(t) { print b; m = 0; next }
    m > 0 { b = (nb++ ? b " ;; " : "") $0 }' "$1"
}
line_of() { grep -nE -- "$1" <<<"$out" | head -n1 | cut -d: -f1; }  # line_of <ERE>: the first line of $out matching it

# =====================================================================================================================
# R13: a workspace whose root isn't a git repo; the spec and plan only on disk at its root
# =====================================================================================================================
for v in yes no; do
  K=$(mkkit "ws-$v" workspace "SPECS_TRACKED=$v")
  W="$WORK/ws-$v/root"
  mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
  for p in pkga pkgb; do new_git "$W/src/$p" trunk; printf '.claude/worktrees/\n' > "$W/src/$p/.git/info/exclude"; done
  if git -C "$W" rev-parse --show-toplevel >/dev/null 2>&1; then
    echo "# SKIP R13 ($v): $W is inside a git repo on this machine"; continue
  fi
  spec "$K" "$W" specs "r13ws$v"
  out=$(git -C "$W/src/pkga" status --porcelain --untracked-files=all; git -C "$W/src/pkgb" status --porcelain --untracked-files=all)
  eq "fixture: R13 $v: both repos are clean (the spec is outside them)" "$out" ""
  hw "$K" "$W" preflight "r13ws$v"
  code "R13: workspace, SPECS_TRACKED=$v: preflight passes" 0
  has "R13: workspace, $v: preflight finds the spec approved" "^ok +r13ws$v is approved"
  has "R13: workspace, $v: preflight finds its plan" "^ok +r13ws$v has a plan with 1 tasks"
  hasnt "R13: workspace, $v: no FAIL line" '^FAIL'
  has "R13: workspace, $v: preflight: PASS" '^preflight: PASS'
  init "$K" "$W" "r13ws$v"
  code "R13: workspace, $v: init makes the run" 0
  has "R13: workspace, $v: init counts the plan's task" '1 tasks'
  j=$(current_json "$W")
  out=$(jq -r '[.specs[].slug, (.tasks[] | "\(.slug)/\(.id)")] | join(" ")' "$j" 2>&1)
  eq "R13: workspace, $v: the run holds the spec and its task" "$out" "r13ws$v r13ws$v/T1"
done

# =====================================================================================================================
# R12: one repo (the web mock), SPECS_TRACKED=no, the spec only on disk
# =====================================================================================================================
K_NO=$(mkkit web-no web SPECS_TRACKED=no)
RN="$WORK/web-no/webapp-r12"
new_git "$RN" trunk; mkdir -p "$RN/.kit" "$RN/src"
printf 'BASE_BRANCH=trunk\n' > "$RN/.kit/mock.conf"; printf 'export const one = 1;\n' > "$RN/src/app.js"
EX="$RN/.git/info/exclude" BASEX=$'.agent/\n.claude/worktrees/'
printf '%s\n' "$BASEX" > "$EX"
commit "$RN" kit
spec "$K_NO" "$RN" docs/specs r12web
out=$(git -C "$RN" status --porcelain --untracked-files=all)
has "fixture: R12: the spec is untracked and git can see it" '^\?\? docs/specs/r12web/'

# Not excluded: preflight FAILs, naming the exclude step, before its clean-tree line.
hw "$K_NO" "$RN" preflight r12web
code "R12: SPECS_TRACKED=no, docs/specs/ not ignored: preflight FAILs" 1
has "R12: preflight has a FAIL line naming docs/specs/ and .git/info/exclude" '^FAIL .*docs/specs/.*\.git/info/exclude|^FAIL .*\.git/info/exclude.*docs/specs/'
has "R12: preflight: FAIL" '^preflight: FAIL'
xl=$(line_of '^FAIL .*\.git/info/exclude') tl=$(line_of 'working tree')
if [[ -n "$xl" && -n "$tl" ]] && (( xl < tl )); then ok; else bad "R12: the exclude FAIL comes before the clean-tree line (lines ${xl:-none} and ${tl:-none})"; fi
if [[ -f "$RN/.agent/hawthorne/preflight-ok" ]]; then bad "R12: a failed preflight leaves no preflight-ok"; else ok; fi

# Excluded: preflight passes.
printf '%s\ndocs/specs/\n' "$BASEX" > "$EX"
out=$(git -C "$RN" status --porcelain --untracked-files=all)
eq "fixture: R12: with docs/specs/ excluded, the tree is clean" "$out" ""
hw "$K_NO" "$RN" preflight r12web
code "R12: docs/specs/ in .git/info/exclude: preflight passes" 0
hasnt "R12: excluded: no FAIL line" '^FAIL'
has "R12: excluded: preflight: PASS" '^preflight: PASS'

# The line removed again: init stops with the step, and makes no run.
printf '%s\n' "$BASEX" > "$EX"
before=$(runs "$RN")
init "$K_NO" "$RN" r12web
printf '%s\n' "$out" > "$WORK/init.out"
code "R12: the line removed again: init exits 2" 2
eq "R12: init made no run" "$(runs "$RN")" "$before"
out=$(cat "$WORK/init.out")
k=$(step_lists "$WORK/init.out" "$WORK/init-steps")
if (( k >= 1 )); then ok; else bad "R12: init prints a numbered step (a Step 1 after ---)"; fi
blk=""
for (( i = 1; i <= k; i++ )); do
  o=$out
  run steps_lint "$WORK/init-steps.$i.md"
  code "R12: init's step list $i passes steps_lint" 0
  eq "R12: steps_lint prints nothing for init's step list $i" "$out" ""
  out=$o
  b=$(blocks "$WORK/init-steps.$i.md" | grep -F '.git/info/exclude' | head -n1)
  [[ -n "$blk" ]] || blk=$b
done
out=$blk
if [[ -n "$blk" ]]; then ok; else out=$(cat "$WORK/init.out"); bad "R12: a step's block names .git/info/exclude"; fi
hasnt "R12: the block is one line" ' ;; '
has "R12: the block appends (>>)" '>>'
has "R12: the block appends docs/specs/" 'docs/specs/'
if grep -qF -- "$RN/.git/info/exclude" <<<"$blk"; then ok; else bad "R12: the block names this repo's exclude file ($RN/.git/info/exclude)"; fi

# Running the block (from another directory) makes git ignore the specs, and init goes on.
if [[ -n "$blk" ]]; then
  out=$(cd "$WORK/scratch" && bash -c "$blk" 2>&1); rc=$?
  code "R12: the step's block runs" 0
  out=$(cat "$EX")
  has "R12: the block added docs/specs/ to the exclude file" '^/?docs/specs/?$'
  has "R12: and kept what was there" '^\.agent/$'
  if git -C "$RN" check-ignore -q docs/specs/; then ok; else out=$(cat "$EX"); bad "R12: git now ignores docs/specs/"; fi
  init "$K_NO" "$RN" r12web
  code "R12: after the step, init makes the run" 0
  has "R12: after the step, init counts the plan's task" '1 tasks'
  eq "R12: after the step, there is one more run" "$(runs "$RN")" "$((before + 1))"
fi

# =====================================================================================================================
# SPECS_TRACKED=yes: nothing changes when git can see the specs
# =====================================================================================================================
K_YES=$(mkkit web-yes web SPECS_TRACKED=yes)
RY="$WORK/web-yes/webapp-yes"
new_git "$RY" trunk; mkdir -p "$RY/.kit" "$RY/src"
printf 'BASE_BRANCH=trunk\n' > "$RY/.kit/mock.conf"; printf 'export const one = 1;\n' > "$RY/src/app.js"
EY="$RY/.git/info/exclude"
printf '%s\n' "$BASEX" > "$EY"
commit "$RY" kit
spec "$K_YES" "$RY" docs/specs ryweb
commit "$RY" "spec ryweb"
ids() { sed -E 's/run [0-9]{8}T[0-9]{6}Z/run <id>/; s/run-[0-9]{8}T[0-9]{6}Z/run-<id>/' <<<"$out"; }
declare -A PF=() IN=() PRC=() IRC=()
for c in seen excluded; do
  if [[ "$c" == excluded ]]; then printf '%s\ndocs/specs/\n' "$BASEX" > "$EY"; else printf '%s\n' "$BASEX" > "$EY"; fi
  hw "$K_YES" "$RY" preflight ryweb; PF[$c]=$out; PRC[$c]=$rc
  init "$K_YES" "$RY" ryweb; IN[$c]=$(ids); IRC[$c]=$rc
done
rc=${PRC[seen]}; out=${PF[seen]}
code "yes: the spec committed, docs/specs/ not ignored: preflight passes" 0
hasnt "yes: not ignored: no line names an exclude file" 'exclude'
rc=${IRC[seen]}; out=${IN[seen]}
code "yes: the spec committed, docs/specs/ not ignored: init makes the run" 0
eq "yes: preflight's output is the same whether docs/specs/ is ignored or not" "${PF[seen]}" "${PF[excluded]}"
eq "yes: preflight's exit is the same either way" "${PRC[seen]}" "${PRC[excluded]}"
eq "yes: init's output is the same either way (run ids aside)" "${IN[seen]}" "${IN[excluded]}"
eq "yes: init's exit is the same either way" "${IRC[seen]}" "${IRC[excluded]}"

# An untracked spec git can see: preflight FAILs only as 0.4.0 does (the dirty tree, so verify isn't run).
printf '%s\n' "$BASEX" > "$EY"
spec "$K_YES" "$RY" docs/specs rylocal
hw "$K_YES" "$RY" preflight rylocal
code "yes: an untracked spec git can see: preflight FAILs (the tree isn't clean)" 1
has "yes: untracked: the clean-tree FAIL names the spec" "^FAIL +working tree isn't clean: .*docs/specs/rylocal/"
hasnt "yes: untracked: no line names an exclude file" 'exclude'
hasnt "yes: untracked: no line names SPECS_TRACKED" 'SPECS_TRACKED'
out=$(grep '^FAIL' <<<"$out" | grep -vE "^FAIL +(working tree isn't clean: |mock-verify fast not run: )")
eq "yes: untracked: the only FAILs are the dirty tree and verify not run" "$out" ""

finish
