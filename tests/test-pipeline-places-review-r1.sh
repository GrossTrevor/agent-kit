#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline-places, review round 1 (R4, R5, R7, R11, R12, R16, R19, R20, R24; D-1 A, D-4 A): the review's confirmed
# findings, on scratch copies of both mocks under $WORK, with tests/lib.sh's HOME, the core by path, and no git history
# of this repo. claude is tests/stub-claude.sh and the kits' verify commands are stubs that pass.
# 1. R12, the exclude line is repo-relative: in a workspace whose SPECS_DIR is inside a member repo (src/pkga/specs),
#    kit-info specs-ignored prints that repo with the line git needs there (specs/, not src/pkga/specs/), preflight's
#    FAIL says to add it, and init's step appends it to that repo's exclude file; running the step makes git ignore
#    the specs there, specs-ignored exit 0 and init go on. The ship render's step 1 no longer says to append
#    <SPECS_DIR>/ itself, which is the wrong line in that layout.
# 2. R12, preflight then init: preflight FAILs on unignored specs, and the user gets the numbered step without first
#    passing preflight: from preflight itself, or from a command its FAIL line names, before init's preflight check.
#    Running the step lets preflight pass, and init then makes the run.
# 3. R11: under SPECS_TRACKED=no, the hawthorne render's task step 3 tells the lead to give the agents the spec's
#    absolute path in the main checkout.
# 4. R12, a SPECS_DIR that is a symlink inside the repo pointing outside it: not excluded, specs-ignored exits 1 and
#    preflight FAILs naming the exclude file (no "ok ... ignores" line); a directory pattern (docs/specs/) doesn't
#    ignore a link, so it is still 1; the link itself excluded is 0 and preflight passes; init's step excludes it.
# 5. R16/R19: a HANDOFF_TEMPLATE that exists but can't be read: kit-status handoff exits 2 naming HANDOFF_TEMPLATE,
#    and health FAILs it (# SKIP where chmod 000 still leaves it readable, as for root).
# 6. R5: under caller, the ship render's step 4 (interface tasks) names kit-info isolation before its spawns.
# 7. Under none and caller, the implementer render doesn't say it can't write status or decisions "from a worktree";
#    it still says the lead does.
# 8. R4/R7: in place (none: ship and hawthorne; caller: ship and hawthorne), before the implementer starts the lead
#    checks git status --porcelain is empty and HEAD is the test-writer's test(<id>) commit.
# 9. ADAPTER.md doesn't say kit-info specs-ignored reads SPECS_TRACKED.
# 10. R24: release-notes.md's Known limits names the three worktree reasons the none render keeps (# SKIP without
#    $CORE/docs/specs).
# And the defaults still render byte for byte as tests/fixtures/render-0.4.0.sha256 says, on both mocks (as
# tests/test-pipeline-isolation.sh computes it).
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG ISO_RC ISO_OUT ISO_KILL ISO_LOG
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
NL=$'\n'
CP=$(cd "$CORE" && pwd -P) || exit 2

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/scratch" "$WORK/out"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
short() { local o=$out; out="${o:0:600}..."; bad "$1"; out=$o; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else short "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qiF -- "$2" <<<"$out"; then short "$1 (must not hold '$2', any case)"; else ok; fi; }
hasE() { if grep -qiE -- "$2" <<<"$out"; then ok; else short "$1 (wanted /$2/, any case)"; fi; }
hasntE() { if grep -qiE -- "$2" <<<"$out"; then short "$1 (must not match /$2/, any case)"; else ok; fi; }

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
web_repo() {  # web_repo <dir>: a web-mock repo on trunk, its kit config committed, .agent/ and worktrees excluded
  new_git "$1" trunk; mkdir -p "$1/.kit" "$1/src"
  printf 'BASE_BRANCH=trunk\n' > "$1/.kit/mock.conf"; printf 'export const one = 1;\n' > "$1/src/app.js"
  printf '%s\n' "$BASEX" > "$1/.git/info/exclude"
  commit "$1" kit
}
BASEX=$'.agent/\n.claude/worktrees/'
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
err=""
si() {  # si <adapter> <cwd> [<dir>]: kit-info specs-ignored; stdout in $out, stderr in $err, the exit in $rc
  local a=$1 d=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KI" specs-ignored "$@" 2>"$WORK/si.err"); rc=$?
  err=$(cat "$WORK/si.err")
  if (( SHOW )); then printf '\n$ kit-info specs-ignored %s (in %s)\nstdout: %s\nstderr: %s\nexit %s\n' "$*" "$d" "$out" "$err" "$rc"; fi
}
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
# exclude_block <label> <file> <exclude file>: the steps in <file> pass steps_lint, and one step's block is a single
# line appending to <exclude file>. Sets $blk to that block ("" when there is none).
blk=""
exclude_block() {
  local label=$1 f=$2 xf=$3 k i b o
  blk=""
  k=$(step_lists "$f" "$f-steps")
  if (( k >= 1 )); then ok; else out=$(cat "$f"); bad "$label: prints a numbered step (a Step 1 after ---)"; return 0; fi
  for (( i = 1; i <= k; i++ )); do
    o=$out
    run steps_lint "$f-steps.$i.md"
    code "$label: step list $i passes steps_lint" 0
    eq "$label: steps_lint prints nothing for step list $i" "$out" ""
    out=$o
    b=$(blocks "$f-steps.$i.md" | grep -F -- "$xf" | head -n1)
    [[ -n "$blk" ]] || blk=$b
  done
  out=$blk
  if [[ -n "$blk" ]]; then ok; else out=$(cat "$f"); bad "$label: a step's block names the exclude file $xf"; return 0; fi
  hasntF "$label: the block is one line" ' ;; '
  hasF "$label: the block appends (>>)" '>>'
}
line_of() { grep -nE -- "$1" <<<"$out" | head -n1 | cut -d: -f1; }

# =====================================================================================================================
# 1. R12: a workspace whose SPECS_DIR is inside a member repo (src/pkga/specs): the exclude line is repo-relative
# =====================================================================================================================
K1=$(mkkit ws-in workspace SPECS_TRACKED=no SPECS_DIR=src/pkga/specs)
W1="$WORK/ws-in/root"
mkdir -p "$W1/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W1/.wskit/kit.conf"
for p in pkga pkgb; do new_git "$W1/src/$p" trunk; printf '.claude/worktrees/\n' > "$W1/src/$p/.git/info/exclude"; done
XA="$W1/src/pkga/.git/info/exclude"
if git -C "$W1" rev-parse --show-toplevel >/dev/null 2>&1; then
  echo "# SKIP case 1: $W1 is inside a git repo on this machine"
else
  spec "$K1" "$W1" src/pkga/specs r1ws
  out=$(git -C "$W1/src/pkga" status --porcelain --untracked-files=all)
  has "fixture 1: git sees the spec inside src/pkga" '^\?\? specs/r1ws/'

  # kit-info specs-ignored names src/pkga, with the line git needs there.
  si "$K1" "$W1"
  code "1: specs-ignored, SPECS_DIR inside src/pkga, not excluded: exit 1" 1
  line=$(grep -F -- "$W1/src/pkga" <<<"$out" | head -n1)
  out=$line
  if [[ -n "$line" ]]; then ok; else out="stdout: $(cat "$WORK/si.err")"; bad "1: specs-ignored prints a line for src/pkga"; fi
  # shellcheck disable=SC2086  # split the line into words on purpose
  set -- $line
  pat=""
  for w in "$@"; do [[ "$w" =~ ^/?specs/?$ ]] && pat=$w; done
  if [[ -n "$pat" ]]; then ok; else bad "1: specs-ignored's src/pkga line holds the repo-relative exclude line (specs/ or /specs/), not the workspace-relative src/pkga/specs/"; fi
  hasntE "1: specs-ignored's src/pkga line has no workspace-relative exclude line" '(^|[[:space:]])/?src/pkga/specs/?([[:space:]]|$)'
  if [[ -n "$pat" ]]; then
    cp "$XA" "$WORK/xa.saved"
    printf '%s\n' "$pat" >> "$XA"
    si "$K1" "$W1"
    code "1: with the line specs-ignored printed appended to src/pkga's exclude file, specs-ignored exits 0" 0
    cp "$WORK/xa.saved" "$XA"
  fi

  # preflight's FAIL says to add the repo-relative line to src/pkga's exclude file.
  hw "$K1" "$W1" preflight r1ws
  code "1: preflight FAILs while git can see the specs in src/pkga" 1
  fl=$(grep -E '^FAIL .*info/exclude' <<<"$out")
  out=$fl
  if [[ -n "$fl" ]]; then ok; else bad "1: preflight has a FAIL line naming an exclude file"; fi
  hasF "1: preflight's FAIL names src/pkga's exclude file" "$XA"
  hasE "1: preflight's FAIL says to add the repo-relative line (specs/ or /specs/)" "(add|append)[a-z]* '?/?specs/?'? to "
  hasntE "1: preflight's FAIL doesn't say to add the workspace-relative src/pkga/specs/" "(add|append)[a-z]* '?/?src/pkga/specs"
  hasntF "1: preflight names no exclude file for src/pkgb" "$W1/src/pkgb/.git/info/exclude"

  # With the right line by hand, preflight passes; with it gone again, init's step puts it back.
  printf '.claude/worktrees/\nspecs/\n' > "$XA"
  hw "$K1" "$W1" preflight r1ws
  code "1: with specs/ in src/pkga's exclude file, preflight passes" 0
  printf '.claude/worktrees/\n' > "$XA"
  before=$(runs "$W1")
  init "$K1" "$W1" r1ws
  printf '%s\n' "$out" > "$WORK/init1.out"
  code "1: the line removed again: init exits 2" 2
  eq "1: init made no run" "$(runs "$W1")" "$before"
  exclude_block "1: init's step" "$WORK/init1.out" "$XA"
  out=$blk
  hasntF "1: init's block doesn't append the workspace-relative src/pkga/specs" 'src/pkga/specs'
  hasE "1: init's block appends specs/ (repo-relative)" "(^|[^a-z/])/?specs/?([^a-z/]|$)"
  if [[ -n "$blk" ]]; then
    out=$(cd "$WORK/scratch" && bash -c "$blk" 2>&1); rc=$?
    code "1: init's block runs" 0
    if git -C "$W1/src/pkga" check-ignore -q specs/; then ok; else out=$(cat "$XA"); bad "1: after init's step, git ignores specs/ in src/pkga"; fi
    out=$(git -C "$W1/src/pkga" status --porcelain --untracked-files=all)
    eq "1: after init's step, src/pkga's tree is clean" "$out" ""
    si "$K1" "$W1"
    code "1: after init's step, specs-ignored exits 0" 0
    init "$K1" "$W1" r1ws
    code "1: after init's step, init makes the run" 0
    eq "1: after init's step, there is one more run" "$(runs "$W1")" "$((before + 1))"
  fi
fi

# =====================================================================================================================
# 2. R12: preflight first, then the step, without having to pass preflight
# =====================================================================================================================
K2=$(mkkit web-pf web SPECS_TRACKED=no)
R2="$WORK/web-pf/webapp-pf"
web_repo "$R2"
X2="$R2/.git/info/exclude"
spec "$K2" "$R2" docs/specs r2web
hw "$K2" "$R2" preflight r2web
printf '%s\n' "$out" > "$WORK/pf2.out"
code "2: preflight FAILs while git can see docs/specs/" 1
fl=$(grep -E '^FAIL .*info/exclude' <<<"$out")
if [[ -f "$R2/.agent/hawthorne/preflight-ok" ]]; then bad "2: a failed preflight leaves no preflight-ok"; else ok; fi
k=$(step_lists "$WORK/pf2.out" "$WORK/pf2.out-probe")
before=$(runs "$R2")
if (( k >= 1 )); then
  # Preflight gives the step itself.
  exclude_block "2: preflight's own step" "$WORK/pf2.out" "$X2"
else
  # Preflight names the command that gives it: hawthorne init, which must print it before its preflight check.
  out=$fl
  hasF "2: preflight's FAIL names the command that prints the step (hawthorne init)" 'hawthorne init'
  init "$K2" "$R2" r2web
  printf '%s\n' "$out" > "$WORK/init2.out"
  code "2: init before preflight has passed: exits 2 with the step (not the preflight refusal)" 2
  hasntE "2: init gives the step before sending the user back to preflight" "hasn.t passed preflight|hasn.t been through preflight"
  eq "2: init made no run" "$(runs "$R2")" "$before"
  exclude_block "2: init's step, before preflight has passed" "$WORK/init2.out" "$X2"
fi
if [[ -n "$blk" ]]; then
  out=$(cd "$WORK/scratch" && bash -c "$blk" 2>&1); rc=$?
  code "2: the step's block runs" 0
  if git -C "$R2" check-ignore -q docs/specs/; then ok; else out=$(cat "$X2"); bad "2: after the step, git ignores docs/specs/"; fi
  hw "$K2" "$R2" preflight r2web
  code "2: after the step, preflight passes" 0
  has "2: after the step, preflight: PASS" '^preflight: PASS'
  init "$K2" "$R2" r2web
  code "2: then init makes the run" 0
  eq "2: then there is one more run" "$(runs "$R2")" "$((before + 1))"
fi

# =====================================================================================================================
# 4. R12: SPECS_DIR is a symlink inside the repo, pointing outside it
# =====================================================================================================================
K4=$(mkkit web-link web SPECS_TRACKED=no)
R4="$WORK/web-link/webapp-link"
web_repo "$R4"
X4="$R4/.git/info/exclude"
mkdir -p "$WORK/elsewhere" "$R4/docs"
ln -s "$WORK/elsewhere" "$R4/docs/specs"
spec "$K4" "$R4" docs/specs r4web
out=$(git -C "$R4" status --porcelain --untracked-files=all)
has "fixture 4: git sees the link docs/specs" '^\?\? docs/specs$'
si "$K4" "$R4"
code "4: specs-ignored, docs/specs a link out of the repo, not excluded: exit 1" 1
has "4: specs-ignored names the repo" 'webapp-link'
hw "$K4" "$R4" preflight r4web
code "4: preflight FAILs" 1
hasntE "4: preflight doesn't say git ignores the specs" '^ok .*ignores'
has "4: preflight has a FAIL naming the exclude file" '^FAIL .*\.git/info/exclude'
xl=$(line_of '^FAIL .*\.git/info/exclude') tl=$(line_of 'working tree')
if [[ -n "$xl" && -n "$tl" ]] && (( xl < tl )); then ok; else bad "4: the exclude FAIL comes before the clean-tree line (lines ${xl:-none} and ${tl:-none})"; fi
# A directory pattern never matches a link: git still sees it.
printf '%s\ndocs/specs/\n' "$BASEX" > "$X4"
out=$(git -C "$R4" status --porcelain --untracked-files=all)
has "fixture 4: with docs/specs/ excluded, git still sees the link" '^\?\? docs/specs$'
si "$K4" "$R4"
code "4: with only the directory pattern docs/specs/ excluded, specs-ignored still exits 1" 1
# The link itself excluded.
printf '%s\n/docs/specs\n' "$BASEX" > "$X4"
out=$(git -C "$R4" status --porcelain --untracked-files=all)
eq "fixture 4: with /docs/specs excluded, the tree is clean" "$out" ""
si "$K4" "$R4"
code "4: with the link itself (/docs/specs) excluded, specs-ignored exits 0" 0
hw "$K4" "$R4" preflight r4web
code "4: with the link excluded, preflight passes" 0
# Removed again: init's step excludes the link.
printf '%s\n' "$BASEX" > "$X4"
before=$(runs "$R4")
init "$K4" "$R4" r4web
printf '%s\n' "$out" > "$WORK/init4.out"
code "4: the link not excluded again: init exits 2" 2
exclude_block "4: init's step for a link" "$WORK/init4.out" "$X4"
if [[ -n "$blk" ]]; then
  out=$(cd "$WORK/scratch" && bash -c "$blk" 2>&1); rc=$?
  code "4: init's block runs" 0
  out=$(git -C "$R4" status --porcelain --untracked-files=all)
  eq "4: after init's step, git no longer sees the link" "$out" ""
  si "$K4" "$R4"
  code "4: after init's step, specs-ignored exits 0" 0
  init "$K4" "$R4" r4web
  code "4: after init's step, init makes the run" 0
fi

# =====================================================================================================================
# 5. R16/R19: a HANDOFF_TEMPLATE that exists but can't be read
# =====================================================================================================================
K5=$(mkkit web-ho web 'HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt')
T5="${K5%/*}/handoff.txt"
R5="$WORK/web-ho/webapp-ho"
web_repo "$R5"
spec "$K5" "$R5" docs/specs r5web
git -C "$R5" branch ship/r5web
health() {  # health <adapter>: kit-info health --no-verify from a scratch directory outside any repo
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$1" "$KI" health --no-verify 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health (%s)\n%s\n' "$1" "$out"; fi
}
out=$(cd "$R5" && KIT_ADAPTER="$K5" "$KS" handoff r5web 2>&1); rc=$?
code "5: control: a readable template: kit-status handoff exits 0" 0
has "5: control: it prints Step 1" "^\*\*Step 1 $D "
health "$K5"
has "5: control: health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
hasnt "5: control: no FAIL names HANDOFF_TEMPLATE for a readable template" '^FAIL .*HANDOFF_TEMPLATE'
chmod 000 "$T5"
if [[ -r "$T5" ]]; then
  echo "# SKIP case 5: chmod 000 leaves $T5 readable here (root?)"
else
  out=$(cd "$R5" && KIT_ADAPTER="$K5" "$KS" handoff r5web 2>&1); rc=$?
  code "5: an unreadable template: kit-status handoff exits 2" 2
  has "5: an unreadable template: the message names HANDOFF_TEMPLATE" 'HANDOFF_TEMPLATE'
  hasnt "5: an unreadable template: no step is printed" '^\*\*Step '
  health "$K5"
  has "5: health ran its adapter checks (unreadable template)" '^(PASS|WARN|FAIL) adapter '
  has "5: health FAILs an unreadable HANDOFF_TEMPLATE" '^FAIL [^ ]+ .*HANDOFF_TEMPLATE'
  code "5: health exits 1 for an unreadable HANDOFF_TEMPLATE" 1
fi
chmod 644 "$T5"

# =====================================================================================================================
# Renders: 1 (ship step 1), 3, 6, 7, 8, on scratch copies of both mocks
# =====================================================================================================================
declare -A SD=([web]=docs/specs [workspace]=specs)
declare -A IM=([web]=mw-implementer [workspace]=ws-implementer)
declare -A MODE=([default]="" [none]=AGENT_ISOLATION=none [caller]=AGENT_ISOLATION=caller [untracked]=SPECS_TRACKED=no)
RSRC=(skills/ship/SKILL.md skills/hawthorne/SKILL.md agents/implementer.md)
for m in web workspace; do
  for v in default none caller untracked; do
    if [[ -n "${MODE[$v]}" ]]; then a=$(mkkit "r-$m-$v" "$m" "${MODE[$v]}"); else a=$(mkkit "r-$m-$v" "$m"); fi
    for s in "${RSRC[@]}"; do
      o="$WORK/out/$m-$v/$s"; mkdir -p "${o%/*}"
      out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$KI" render "$CORE/$s" "$o" 2>&1); rc=$?
      code "render: $m $v: kit-info render $s exits 0" 0
      [[ -f "$o" ]] || : > "$o"
    done
  done
done
# item <file> <n> [<ERE the next item starts with>]: numbered item <n> of a render (its line through the line before
# the next item), where items are lines starting "<n>. ".
item() {
  awk -v n="$2" '
    $0 ~ ("^" n "\\. ") { on = 1; print; next }
    on && $0 ~ /^[0-9]+\. / { exit }
    on && /^(#|---)/ { exit }
    on { print }' "$1"
}
# task_item <file> <n>: item <n> of the hawthorne render's task loop (after "### The loop")
task_item() { sed -n '/^### The loop/,$p' "$1" > "$WORK/loop.md"; item "$WORK/loop.md" "$2"; }
# added <mock> <mode> <source>: the lines of the <mode> render that the default render of the same mock lacks
added() {
  diff "$WORK/out/$1-default/$3" "$WORK/out/$1-$2/$3" | sed -n 's/^> //p'
}

for m in web workspace; do
  sd=${SD[$m]} im=${IM[$m]}
  # 1 (ship): under SPECS_TRACKED=no, step 1 doesn't say to append <SPECS_DIR>/ itself.
  out=$(item "$WORK/out/$m-untracked/skills/ship/SKILL.md" 1 | flat)
  if [[ -n "$out" ]]; then ok; else bad "1: $m untracked: the ship render has a step 1"; fi
  hasF "1: $m untracked: ship's step 1 still runs kit-info specs-ignored" 'kit-info specs-ignored'
  hasF "1: $m untracked: ship's step 1 still names .git/info/exclude" '.git/info/exclude'
  hasntE "1: $m untracked: ship's step 1 doesn't say to append \`$sd/\` (the line is repo-relative: the one specs-ignored prints)" "append[a-z]* \`$sd/\`"

  # 3. R11: hawthorne's task step 3 gives the agents the spec's absolute path, under SPECS_TRACKED=no.
  out=$(task_item "$WORK/out/$m-untracked/skills/hawthorne/SKILL.md" 3 | flat)
  if [[ -n "$out" ]]; then ok; else bad "3: $m untracked: the hawthorne render's task loop has a step 3"; fi
  hasF "3: $m untracked: hawthorne's task step 3 names the spec's absolute path" 'absolute path'
  hasF "3: $m untracked: hawthorne's task step 3 names the main checkout" 'main checkout'
  hasF "3: $m untracked: hawthorne's task step 3 names $sd/" "$sd/"
  out=$(task_item "$WORK/out/$m-default/skills/hawthorne/SKILL.md" 3 | flat)
  hasntF "3: $m default: control: hawthorne's task step 3 has no absolute-path line" 'absolute path'

  # 6. R5: under caller, ship's step 4 (interface tasks) names kit-info isolation before its spawns.
  out=$(item "$WORK/out/$m-caller/skills/ship/SKILL.md" 4 | flat)
  hasF "6: $m caller: ship's step 4 is the interface tasks" 'Interface tasks'
  hasF "6: $m caller: ship's step 4 names kit-info isolation" 'kit-info isolation'
  out=$(item "$WORK/out/$m-default/skills/ship/SKILL.md" 4 | flat)
  hasntF "6: $m default: control: ship's step 4 doesn't name kit-info isolation" 'kit-info isolation'

  # 7. The implementer, in place: no "can't write status or decisions from a worktree".
  out=$(flat < "$WORK/out/$m-default/agents/implementer.md")
  hasE "7: $m default: control: the implementer says it can't write status from a worktree" "can.t write status or decisions from a worktree"
  for v in none caller; do
    out=$(flat < "$WORK/out/$m-$v/agents/implementer.md")
    hasntE "7: $m $v: the implementer doesn't say it can't write status or decisions from a worktree" "can.t write status or decisions from a worktree"
    hasE "7: $m $v: the implementer still says status and decisions are the lead's" "status or decisions[^.]{0,60}the lead does"
  done

  # 8. R4/R7: in place, before the implementer starts, the lead checks the tree is clean and HEAD is test(<id>).
  for v in none caller; do
    for s in ship hawthorne; do
      out=$(added "$m" "$v" "skills/$s/SKILL.md" | flat)
      sent=$(printf '%s\n' "${out//. /.$NL}" | grep -F -- 'git status --porcelain' | grep -E 'HEAD' \
        | grep -E 'test\(<[a-z-]+>\)' | grep -F -- "$im" | grep -iE 'empty|nothing|clean')
      if [[ -n "$sent" ]]; then ok
      else short "8: $m $v: $s's in-place text has the lead check, before $im starts, that git status --porcelain is empty and HEAD is the test(<id>) commit"; fi
    done
  done
done

# =====================================================================================================================
# 9. ADAPTER.md: kit-info specs-ignored doesn't read SPECS_TRACKED
# =====================================================================================================================
out=$(flat < "$CORE/ADAPTER.md")
hasF "9: ADAPTER.md documents kit-info specs-ignored" 'kit-info specs-ignored'
hasntE "9: ADAPTER.md doesn't say kit-info specs-ignored reads SPECS_TRACKED" 'specs-ignored( \[<dir>\])?` reads `SPECS_TRACKED'

# =====================================================================================================================
# 10. R24: release notes' Known limits names the none render's three worktree reasons
# =====================================================================================================================
RN="$CORE/docs/specs/core-pipeline-places/release-notes.md"
if [[ ! -d "$CORE/docs/specs" ]]; then
  echo "# SKIP case 10: $CORE/docs/specs is absent (a vendored core)"
else
  out=$(sed -n '/^## Known limits/,$p' "$RN" 2>&1 | flat)
  hasF "10: release-notes.md has a Known limits section" 'Known limits'
  for p in 'worktrees are made from commits' 'Before any worktree starts' 'worktrees only see commits'; do
    hasF "10: Known limits names the none render's \"$p\"" "$p"
  done
  # The three are really in the none render (so the limit is real).
  for m in web workspace; do
    out=$(flat < "$WORK/out/$m-none/skills/ship/SKILL.md")
    hasF "10: $m none: control: ship keeps 'worktrees are made from commits'" 'worktrees are made from commits'
    hasF "10: $m none: control: ship keeps 'Before any worktree starts'" 'Before any worktree starts'
    out=$(flat < "$WORK/out/$m-none/skills/hawthorne/SKILL.md")
    hasF "10: $m none: control: hawthorne keeps 'worktrees only see commits'" 'worktrees only see commits'
  done
fi

# =====================================================================================================================
# The defaults still render as 0.4.0 did (tests/fixtures/render-0.4.0.sha256, computed as test-pipeline-isolation.sh)
# =====================================================================================================================
FIX="$CORE/tests/fixtures/render-0.4.0.sha256"
# norm <file>: the file with $WORK and $CORE replaced by @WORK@ and @CORE@, each in both spellings, the longer first.
norm() {
  N_W=$WORK N_WP=$WORK N_C=$CORE N_CP=$CP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    function both(s, a, b, t) { if (length(a) >= length(b)) return rep(rep(s, a, t), b, t); return rep(rep(s, b, t), a, t) }
    { s = $0
      if (length(ENVIRON["N_W"]) >= length(ENVIRON["N_C"])) { s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@"); s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@") }
      else { s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@"); s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@") }
      print s }' "$1"
}
SOURCES=()
for f in "$CORE"/agents/*.md "$CORE"/skills/*/SKILL.md; do [[ -f "$f" ]] && SOURCES+=("${f#"$CORE/"}"); done
SUMS="$WORK/sums"; : > "$SUMS"
for m in web workspace; do
  d="$WORK/copy-$m"
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || exit 2
  for s in "${SOURCES[@]}"; do
    o="$WORK/out/fx-$m/$s"; mkdir -p "${o%/*}"
    out=$(cd "$WORK/scratch" && KIT_ADAPTER="$d/kit/adapter.conf" "$KI" render "$CORE/$s" "$o" 2>&1); rc=$?
    code "defaults: $m: kit-info render $s exits 0" 0
    [[ -f "$o" ]] || : > "$o"
    sum=$(norm "$o" | sha256sum) || exit 2
    printf '%s  %s/%s\n' "${sum%% *}" "$m" "$s" >> "$SUMS"
  done
done
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "defaults: tests/fixtures/render-0.4.0.sha256 exists"
else
  want=$(grep -vE '^[[:space:]]*(#|$)' "$FIX")
  n=0
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    n=$((n + 1)); name=${line#*  }
    w=$(awk -v n="$name" 'substr($0, index($0, "  ") + 2) == n { print $1 }' <<<"$want")
    out="computed: $line"$'\n'"fixture:  ${w:-(none)}"
    if [[ -n "$w" && "$w" == "${line%%  *}" ]]; then ok; else bad "defaults: $name renders byte for byte as 0.4.0 did (the fixture)"; fi
  done < "$SUMS"
  if (( n > 0 )); then ok; else out=""; bad "defaults: sums were computed"; fi
fi

finish
