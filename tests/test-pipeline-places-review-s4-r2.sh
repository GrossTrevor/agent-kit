#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline-places T11 (R27-R31, D-10 A): S4 guard review round 2's findings, on scratch copies of both mocks under
# $WORK, with tests/lib.sh's HOME, the core by path, and no git history of this repo. claude is tests/stub-claude.sh
# and the kits' verify commands are stubs that pass. The cases come from round 2's repros (repro-specs-links.sh,
# repro-gitignore-inside.sh, repro-specs-edges.sh, render-c.sh, check-fixes.sh), copied, never called.
# "Follow the step" means: append every line kit-info specs-ignored printed for that repo to its .git/info/exclude,
# then ask again. Every kit-info case is a web-mock copy with SPECS_TRACKED=no, a repo on trunk.
# - R27 (the component walk): D (docs/specs -> ../private/specs) prints /docs/specs and /private/specs/; E (docs ->
#   real) prints /docs and /real/specs/; F (SPECS_DIR=link/../specs, link -> a/b) prints /link and /a/specs/; G (an
#   absolute SPECS_DIR through $WORK/alias -> the repo, docs/specs a link out of it) exits 1 printing /docs/specs only.
#   Each exits 1, and after the step exits 0 with git status --porcelain --untracked-files=all empty. G2 (the relative
#   form of G) is the control.
# - R28: a .gitignore inside docs/specs (* then !*.md; /* then !/demo/), no exclude line: exit 1, and after the step
#   exit 0 with nothing under docs/specs/ in git status. The other side: /docs/specs/ excluded with the directory
#   present is exit 0; SPECS_DIR not created yet prints /docs/specs/ (with its slash), and the step works.
# - R29: SPECS_DIR=:specs with specs/ excluded: exit 1 printing /:specs/, and after the step git sees nothing.
# - R31, finding 5 stays fail-closed: B2 (docs/sp[e]cs, with docs/specs/ excluded) and S (SPECS_DIR inside a
#   submodule) exit 1 before and after the step.
# - Controls, as at S4's merge: a linked worktree (W, exit 0), a .git file pointing nowhere (X, non-zero), ./my specs//
#   (T, /my specs/, works after the step) and . (R, exit 1).
# - R27 in hawthorne, on D's layout in one repo: preflight's FAIL line names both lines and the exclude file; init exits
#   2 with one numbered step whose block is one line, a single printf '%s\n' appending both lines to that exclude
#   file; the step list passes steps_lint; running the block leaves git status empty and init makes the run.
# - R27 in /ship: under SPECS_TRACKED=no, step 1 says to append every line specs-ignored prints.
# - R30, both mocks, none and caller, skills/ship and skills/hawthorne: the in-place check is one sentence (split at
#   ". " as tests/test-pipeline-places-review-r1.sh case 8 splits it) naming git status --porcelain, empty, HEAD,
#   test(<task>) (test(<id>) in ship) and the rendered implementer; it asks for that commit only when the test-writer
#   just ran, and names the task whose plan says its tests are committed and the resumed task, whose tests must be
#   committed at HEAD.
# - R31: SPECS_TRACKED=yes: every default render on both mocks matches tests/fixtures/render-0.4.0.sha256, and
#   preflight's and init's output on D's layout names no exclude file.
# - R31/R24: release-notes.md names R27-R30's fixes, and its Known limits names finding 5 (# SKIP without
#   $CORE/docs/specs).
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK" TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG GIT_LITERAL_PATHSPECS
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
NL=$'\n' TAB=$'\t'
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
hasE() { if grep -qiE -- "$2" <<<"$out"; then ok; else short "$1 (wanted /$2/, any case)"; fi; }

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

# ---- kit-info specs-ignored on scratch repos (a web-mock copy, SPECS_TRACKED=no) ------------------------------------
K_NO=$(mkkit web-no web SPECS_TRACKED=no)
mkrepo() {  # mkrepo <dir> [<SPECS_DIR>]: a repo on trunk, its kit config committed, .agent/ excluded
  new_git "$1" trunk; mkdir -p "$1/.kit"
  printf 'BASE_BRANCH=trunk\n' > "$1/.kit/mock.conf"
  [[ -z "${2:-}" ]] || printf 'SPECS_DIR=%s\n' "$2" >> "$1/.kit/mock.conf"
  printf '.agent/\n' > "$1/.git/info/exclude"; commit "$1" kit
}
err=""
si() {  # si <dir>: kit-info specs-ignored from <dir>; stdout in $out, stderr in $err, the exit in $rc
  out=$(cd "$1" && KIT_ADAPTER="$K_NO" "$KI" specs-ignored 2>"$WORK/si.err"); rc=$?
  err=$(cat "$WORK/si.err")
  if (( SHOW )); then printf '\n$ kit-info specs-ignored (in %s)\nstdout: %s\nstderr: %s\nexit %s\n' "$1" "$out" "$err" "$rc"; fi
  return 0
}
lines_for() {  # lines_for <repo>: the exclude lines $out names for <repo>, in the order printed
  local l
  while IFS= read -r l; do
    [[ "$l" == "$1$TAB"* ]] && printf '%s\n' "${l#"$1$TAB"}"
  done <<<"$out"
  return 0
}
want_lines() {  # want_lines <label> <repo> <line>...: $out is exactly <repo><tab><line> for each line, in any order
  local label=$1 r=$2 l got want o=$out; shift 2
  got=$(LC_ALL=C sort <<<"$out")
  want=$(for l in "$@"; do printf '%s\t%s\n' "$r" "$l"; done | LC_ALL=C sort)
  eq "$label" "$got" "$want"
  out=$o   # eq overwrites $out on a failure; follow reads what specs-ignored printed
}
follow() {  # follow <repo>: append every line specs-ignored printed for <repo> to its exclude file, then ask again
  local r=$1 ls ex
  ls=$(lines_for "$r")
  ex=$(git -C "$r" rev-parse --path-format=absolute --git-path info/exclude 2>/dev/null) || ex="$r/.git/info/exclude"
  [[ -z "$ls" ]] || printf '%s\n' "$ls" >> "$ex"
  si "$r"
}
gstat() { git -C "$1" status --porcelain --untracked-files=all 2>&1; }

# =====================================================================================================================
# R27: symlinks on the way, inside the repo (repro-specs-links.sh D, E, F, G; G2 the control)
# =====================================================================================================================
R="$WORK/d"; mkrepo "$R"; mkdir -p "$R/private/specs/demo" "$R/docs"
printf '# demo\n' > "$R/private/specs/demo/requirements.md"; ln -s ../private/specs "$R/docs/specs"
si "$R"
code "R27 D: docs/specs -> ../private/specs, not excluded: specs-ignored exits 1" 1
want_lines "R27 D: it prints /docs/specs (the link) and /private/specs/ (its target)" "$R" /docs/specs /private/specs/
follow "$R"
code "R27 D: after the step, specs-ignored exits 0" 0
eq "R27 D: after the step, git status shows nothing" "$(gstat "$R")" ""

R="$WORK/e"; mkrepo "$R"; mkdir -p "$R/real/specs/demo"
printf '# demo\n' > "$R/real/specs/demo/requirements.md"; ln -s real "$R/docs"
si "$R"
code "R27 E: docs -> real, SPECS_DIR=docs/specs: specs-ignored exits 1" 1
want_lines "R27 E: it prints /docs (the link) and /real/specs/" "$R" /docs /real/specs/
follow "$R"
code "R27 E: after the step, specs-ignored exits 0" 0
eq "R27 E: after the step, git status shows nothing" "$(gstat "$R")" ""

R="$WORK/f"; mkrepo "$R" 'link/../specs'; mkdir -p "$R/a/b" "$R/a/specs/demo"
printf '# demo\n' > "$R/a/specs/demo/requirements.md"; ln -s a/b "$R/link"
if [[ -f "$R/link/../specs/demo/requirements.md" ]]; then ok; else out=""; bad "fixture: R27 F: the kernel's link/../specs is a/specs"; fi
si "$R"
code "R27 F: SPECS_DIR=link/../specs, link -> a/b: specs-ignored exits 1" 1
want_lines "R27 F: it prints /link and /a/specs/ (where the kernel writes)" "$R" /link /a/specs/
follow "$R"
code "R27 F: after the step, specs-ignored exits 0" 0
eq "R27 F: after the step, git status shows nothing" "$(gstat "$R")" ""

R="$WORK/g"; ln -s "$R" "$WORK/alias"; mkrepo "$R" "$WORK/alias/docs/specs"; mkdir -p "$R/docs" "$WORK/outside/demo"
printf '# demo\n' > "$WORK/outside/demo/requirements.md"; ln -s "$WORK/outside" "$R/docs/specs"
si "$R"
code "R27 G: absolute SPECS_DIR through \$WORK/alias, docs/specs a link out of the repo: specs-ignored exits 1" 1
want_lines "R27 G: it prints /docs/specs only (the target is outside the repo)" "$R" /docs/specs
follow "$R"
code "R27 G: after the step, specs-ignored exits 0" 0
eq "R27 G: after the step, git status shows nothing" "$(gstat "$R")" ""

R="$WORK/g2"; mkrepo "$R"; mkdir -p "$R/docs" "$WORK/outside2/demo"
printf '# demo\n' > "$WORK/outside2/demo/requirements.md"; ln -s "$WORK/outside2" "$R/docs/specs"
si "$R"
code "R27 G2 (control): relative SPECS_DIR, docs/specs a link out of the repo: specs-ignored exits 1" 1
want_lines "R27 G2 (control): it prints /docs/specs" "$R" /docs/specs
follow "$R"
code "R27 G2 (control): after the step, specs-ignored exits 0" 0
eq "R27 G2 (control): after the step, git status shows nothing" "$(gstat "$R")" ""

# =====================================================================================================================
# R28: a .gitignore inside SPECS_DIR (repro-gitignore-inside.sh I1, I2), and the other side (check-fixes.sh 2a)
# =====================================================================================================================
n=0
for gi in '*|!*.md' '/*|!/demo/'; do
  n=$((n + 1)); R="$WORK/i$n"; mkrepo "$R"; mkdir -p "$R/docs/specs/demo"
  tr '|' '\n' <<<"$gi" > "$R/docs/specs/.gitignore"
  printf '# demo\n' > "$R/docs/specs/demo/requirements.md"; printf '# index\n' > "$R/docs/specs/index.md"
  out=$(gstat "$R")
  has "fixture: R28 I$n: git sees files under docs/specs/" 'docs/specs/'
  si "$R"
  code "R28 I$n: docs/specs/.gitignore is ${gi//|/ then }, no exclude line: specs-ignored exits 1" 1
  want_lines "R28 I$n: it prints /docs/specs/" "$R" /docs/specs/
  follow "$R"
  code "R28 I$n: after the step, specs-ignored exits 0" 0
  out=$(gstat "$R")
  hasnt "R28 I$n: after the step, git sees nothing under docs/specs/" 'docs/specs'
done

R="$WORK/x2a"; mkrepo "$R"; mkdir -p "$R/docs/specs/demo"; printf '# demo\n' > "$R/docs/specs/demo/requirements.md"
printf '/docs/specs/\n' >> "$R/.git/info/exclude"
si "$R"
code "R28 the other side: /docs/specs/ excluded, the directory present: specs-ignored exits 0" 0
eq "R28 the other side: and prints nothing" "$out" ""
eq "R28 the other side: git status shows nothing" "$(gstat "$R")" ""

R="$WORK/x2b"; mkrepo "$R"
si "$R"
code "R28: SPECS_DIR not created yet: specs-ignored exits 1" 1
want_lines "R28: SPECS_DIR not created yet: the line keeps its slash (/docs/specs/)" "$R" /docs/specs/
follow "$R"
code "R28: SPECS_DIR not created yet: after the step, specs-ignored exits 0" 0

# =====================================================================================================================
# R29: a name that check-ignore would read as pathspec magic (repro-specs-edges.sh P)
# =====================================================================================================================
R="$WORK/p"; mkrepo "$R" ':specs'; mkdir -p "$R/:specs/demo" "$R/specs"
printf '# demo\n' > "$R/:specs/demo/requirements.md"; printf 'specs/\n' >> "$R/.git/info/exclude"
si "$R"
code "R29 P: SPECS_DIR=:specs, with specs/ excluded: specs-ignored exits 1" 1
want_lines "R29 P: it prints /:specs/" "$R" /:specs/
follow "$R"
code "R29 P: after the step, specs-ignored exits 0" 0
eq "R29 P: after the step, git status shows nothing" "$(gstat "$R")" ""

# =====================================================================================================================
# R31, finding 5 stays fail-closed: a glob character (B2) and a SPECS_DIR inside a submodule (S)
# =====================================================================================================================
R="$WORK/b2"; mkrepo "$R" 'docs/sp[e]cs'; printf 'docs/specs/\n' >> "$R/.git/info/exclude"
mkdir -p "$R/docs/sp[e]cs/demo"; printf '# demo\n' > "$R/docs/sp[e]cs/demo/requirements.md"
si "$R"
code "R31 B2: SPECS_DIR=docs/sp[e]cs, with docs/specs/ excluded: specs-ignored exits 1" 1
follow "$R"
code "R31 B2: after the step, specs-ignored still exits 1 (fail-closed; a known limit)" 1

new_git "$WORK/subsrc" trunk
R="$WORK/s"; mkrepo "$R" 'sub/specs'
git -C "$R" -c protocol.file.allow=always submodule add -q "$WORK/subsrc" sub >/dev/null 2>&1; commit "$R" sub
if [[ -f "$R/sub/README.md" ]]; then ok; else out=$(gstat "$R"); bad "fixture: R31 S: the submodule is checked out at sub/"; fi
mkdir -p "$R/sub/specs/demo"; printf '# demo\n' > "$R/sub/specs/demo/requirements.md"
si "$R"
code "R31 S: SPECS_DIR=sub/specs inside a submodule: specs-ignored exits 1" 1
follow "$R"
code "R31 S: after the step, specs-ignored still exits 1 (fail-closed; a known limit)" 1

# =====================================================================================================================
# Controls, as at S4's merge (repro-specs-edges.sh W, X, T, R)
# =====================================================================================================================
R="$WORK/w"; mkrepo "$R"; printf 'docs/specs/\n' >> "$R/.git/info/exclude"
git -C "$R" worktree add -q "$WORK/w-wt" -b side >/dev/null 2>&1
if [[ -d "$WORK/w-wt/.kit" ]]; then ok; else out=""; bad "fixture: W: the linked worktree exists"; fi
mkdir -p "$WORK/w-wt/docs/specs/demo"; printf '# demo\n' > "$WORK/w-wt/docs/specs/demo/requirements.md"
si "$WORK/w-wt"
code "control W: a linked worktree, docs/specs/ excluded in the main checkout: specs-ignored exits 0" 0
eq "control W: git status in the worktree shows nothing" "$(gstat "$WORK/w-wt")" ""

R="$WORK/x"; mkdir -p "$R/.kit"; printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"; printf 'gitdir: /nonexistent\n' > "$R/.git"
si "$R"
if (( rc != 0 )); then ok; else bad "control X: a .git file pointing nowhere: specs-ignored exits non-zero (exit $rc)"; fi

R="$WORK/t"; mkrepo "$R" './my specs//'; mkdir -p "$R/my specs/demo"; printf '# demo\n' > "$R/my specs/demo/requirements.md"
si "$R"
code "control T: SPECS_DIR='./my specs//': specs-ignored exits 1" 1
want_lines "control T: it prints '/my specs/'" "$R" '/my specs/'
follow "$R"
code "control T: after the step, specs-ignored exits 0" 0
eq "control T: after the step, git status shows nothing" "$(gstat "$R")" ""

R="$WORK/r"; mkrepo "$R" '.'
si "$R"
code "control R: SPECS_DIR=. (the repo itself): specs-ignored exits 1" 1

# =====================================================================================================================
# R27 in hawthorne: preflight and init on D's layout, one repo
# =====================================================================================================================
hw_repo() {  # hw_repo <dir>: a web-mock repo on trunk with docs/specs -> ../private/specs (D's layout)
  new_git "$1" trunk; mkdir -p "$1/.kit" "$1/src"
  printf 'BASE_BRANCH=trunk\n' > "$1/.kit/mock.conf"; printf 'export const one = 1;\n' > "$1/src/app.js"
  printf '%s\n' "$BASEX" > "$1/.git/info/exclude"
  commit "$1" kit
  mkdir -p "$1/private/specs" "$1/docs"; ln -s ../private/specs "$1/docs/specs"
}
RH="$WORK/hw-no/webapp-d"; hw_repo "$RH"
EX="$RH/.git/info/exclude"
spec "$K_NO" "$RH" docs/specs dlink
out=$(gstat "$RH")
has "fixture: hawthorne D: git sees the link" '^\?\? docs/specs$'
has "fixture: hawthorne D: git sees the spec under private/specs/" '^\?\? private/specs/dlink/'

hw "$K_NO" "$RH" preflight dlink
code "hawthorne D: not excluded: preflight FAILs" 1
pf=$(grep '^FAIL' <<<"$out" | grep -F -- "$EX")
o=$out; out=$pf
if [[ -n "$pf" ]]; then ok; else out=$o; bad "hawthorne D: a FAIL line names the repo's exclude file ($EX)"; fi
has "hawthorne D: the FAIL line names /docs/specs (the link, no slash)" '(^|[^/[:alnum:]_.-])/docs/specs([^/[:alnum:]_.-]|$)'
hasF "hawthorne D: the FAIL line names /private/specs/ (the target)" '/private/specs/'
eq "hawthorne D: one FAIL line names the exclude file (both lines on it)" "$(grep -c . <<<"$pf")" 1
out=$o

# Both lines excluded by hand: preflight passes, so init only has the exclude check left.
printf '%s\n' "$BASEX" /docs/specs /private/specs/ > "$EX"
eq "fixture: hawthorne D: with both lines excluded, the tree is clean" "$(gstat "$RH")" ""
hw "$K_NO" "$RH" preflight dlink
code "hawthorne D: both lines excluded: preflight passes" 0

# The lines removed again: init stops with one step that appends both.
printf '%s\n' "$BASEX" > "$EX"
before=$(runs "$RH")
init "$K_NO" "$RH" dlink
printf '%s\n' "$out" > "$WORK/init-d.out"
code "hawthorne D: the lines removed again: init exits 2" 2
eq "hawthorne D: init made no run" "$(runs "$RH")" "$before"
k=$(step_lists "$WORK/init-d.out" "$WORK/init-d-steps")
eq "hawthorne D: init prints one step list" "$k" 1
o=$out
run steps_lint "$WORK/init-d-steps.1.md"
code "hawthorne D: init's step list passes steps_lint" 0
eq "hawthorne D: steps_lint prints nothing" "$out" ""
out=$(grep -c "^\*\*Step [0-9]* $D " "$WORK/init-d-steps.1.md" 2>/dev/null)
eq "hawthorne D: the step list has one numbered step (one repo)" "$out" 1
blk=$(blocks "$WORK/init-d-steps.1.md")
out=$blk
eq "hawthorne D: the step has one block" "$(grep -c . <<<"$blk")" 1
out=$blk
hasnt "hawthorne D: the block is one line" ' ;; '
hasF "hawthorne D: the block is a printf '%s\\n'" "printf '%s\\n' "
eq "hawthorne D: the block runs one printf" "$(grep -o 'printf' <<<"$blk" | grep -c .)" 1
out=$blk
hasF "hawthorne D: the block appends (>>)" '>>'
hasF "hawthorne D: the block names this repo's exclude file" "$EX"
hasF "hawthorne D: the block names /private/specs/" '/private/specs/'
out=$o
if [[ -n "$blk" && "$blk" != *' ;; '* ]]; then
  out=$(cd "$WORK/scratch" && bash -c "$blk" 2>&1); rc=$?
  code "hawthorne D: the step's block runs" 0
  out=$(tail -n +3 "$EX" | LC_ALL=C sort)
  eq "hawthorne D: the block appended exactly /docs/specs and /private/specs/" "$out" $'/docs/specs\n/private/specs/'
  out=$(head -n 2 "$EX")
  eq "hawthorne D: and kept what was there" "$out" "$BASEX"
  eq "hawthorne D: after the step, git status shows nothing" "$(gstat "$RH")" ""
  init "$K_NO" "$RH" dlink
  code "hawthorne D: after the step, init makes the run" 0
  eq "hawthorne D: after the step, there is one more run" "$(runs "$RH")" "$((before + 1))"
else
  bad "hawthorne D: a one-line block to run"
fi

# =====================================================================================================================
# R31: SPECS_TRACKED=yes on D's layout: nothing names an exclude file
# =====================================================================================================================
K_YES=$(mkkit web-yes web SPECS_TRACKED=yes)
RY="$WORK/hw-yes/webapp-d"; hw_repo "$RY"
spec "$K_YES" "$RY" docs/specs dlinkyes
hw "$K_YES" "$RY" preflight dlinkyes
hasnt "R31 yes: preflight on D's layout names no exclude file" 'exclude'
hasnt "R31 yes: preflight names no SPECS_TRACKED" 'SPECS_TRACKED'
init "$K_YES" "$RY" dlinkyes
hasnt "R31 yes: init on D's layout names no exclude file" 'exclude'
hasnt "R31 yes: init names no SPECS_TRACKED" 'SPECS_TRACKED'

# =====================================================================================================================
# Renders: R27 (ship step 1 under SPECS_TRACKED=no) and R30 (the in-place check), both mocks
# =====================================================================================================================
declare -A IM=([web]=mw-implementer [workspace]=ws-implementer)
declare -A TID=([ship]='test(<id>)' [hawthorne]='test(<task>)')
declare -A MODE=([default]="" [none]=AGENT_ISOLATION=none [caller]=AGENT_ISOLATION=caller [untracked]=SPECS_TRACKED=no)
RSRC=(skills/ship/SKILL.md skills/hawthorne/SKILL.md)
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
item() {  # item <file> <n>: numbered item <n> of a render (its line through the line before the next item)
  awk -v n="$2" '
    $0 ~ ("^" n "\\. ") { on = 1; print; next }
    on && $0 ~ /^[0-9]+\. / { exit }
    on && /^(#|---)/ { exit }
    on { print }' "$1"
}
added() { diff "$WORK/out/$1-default/$3" "$WORK/out/$1-$2/$3" | sed -n 's/^> //p'; }

for m in web workspace; do
  im=${IM[$m]}
  out=$(item "$WORK/out/$m-untracked/skills/ship/SKILL.md" 1 | flat)
  hasF "R27: $m untracked: ship's step 1 runs kit-info specs-ignored" 'kit-info specs-ignored'
  hasE "R27: $m untracked: ship's step 1 says to append every line it prints, not the one line" \
    '(every|each|all)( of the| the)? lines?|the lines it prints'

  for v in none caller; do
    for s in ship hawthorne; do
      tid=${TID[$s]} lab="R30: $m $v: $s"
      out=$(added "$m" "$v" "skills/$s/SKILL.md" | flat)
      sent=$(printf '%s\n' "${out//. /.$NL}" | grep -F -- 'git status --porcelain')
      out=$sent
      eq "$lab: one sentence of the in-place text names git status --porcelain" "$(grep -c . <<<"$sent")" 1
      out=$sent
      hasE "$lab: that sentence says it is empty" 'empty'
      hasF "$lab: that sentence names HEAD" 'HEAD'
      hasF "$lab: that sentence names $tid" "$tid"
      hasF "$lab: that sentence names the implementer ($im)" "$im"
      hasE "$lab: it asks for the $tid commit only when the test-writer just ran" 'just (ran|run)'
      hasE "$lab: it names the task whose plan says its tests are committed" 'plan(\.md)? says'
      hasE "$lab: it names the resumed task" 'resum'
      hasE "$lab: it asks that their tests be committed at HEAD" 'committed (at|in) HEAD'
    done
  done
done

# =====================================================================================================================
# R31: the defaults still render as 0.4.0 did (tests/fixtures/render-0.4.0.sha256, as test-pipeline-isolation.sh)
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
    code "R31 defaults: $m: kit-info render $s exits 0" 0
    [[ -f "$o" ]] || : > "$o"
    sum=$(norm "$o" | sha256sum) || exit 2
    printf '%s  %s/%s\n' "${sum%% *}" "$m" "$s" >> "$SUMS"
  done
done
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "R31 defaults: tests/fixtures/render-0.4.0.sha256 exists"
else
  want=$(grep -vE '^[[:space:]]*(#|$)' "$FIX")
  n=0
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    n=$((n + 1)); name=${line#*  }
    w=$(awk -v n="$name" 'substr($0, index($0, "  ") + 2) == n { print $1 }' <<<"$want")
    out="computed: $line"$'\n'"fixture:  ${w:-(none)}"
    if [[ -n "$w" && "$w" == "${line%%  *}" ]]; then ok; else bad "R31 defaults: $name renders byte for byte as 0.4.0 did (the fixture)"; fi
  done < "$SUMS"
  if (( n > 0 )); then ok; else out=""; bad "R31 defaults: sums were computed"; fi
fi

# =====================================================================================================================
# R31/R24: the release notes name R27-R30's fixes, and finding 5 under Known limits
# =====================================================================================================================
RN="$CORE/docs/specs/core-pipeline-places/release-notes.md"
if [[ ! -d "$CORE/docs/specs" ]]; then
  echo "# SKIP the release notes: $CORE/docs/specs is absent (a vendored core)"
else
  out=$(sed '/^## Known limits/,$d' "$RN" 2>&1 | flat)
  hasE "release notes: the CHANGELOG lines name R27's fix (symlinks on SPECS_DIR's path)" 'link'
  hasF "release notes: the CHANGELOG lines name R28's fix (a .gitignore inside SPECS_DIR)" '.gitignore'
  hasE "release notes: the CHANGELOG lines name R29's fix (a literal pathspec)" 'GIT_LITERAL_PATHSPECS|pathspec'
  hasE "release notes: the CHANGELOG lines name R30's fix (the in-place check and a resumed task)" 'resum'
  out=$(sed -n '/^## Known limits/,$p' "$RN" 2>&1 | flat)
  hasF "release notes: there is a Known limits section" 'Known limits'
  hasE "release notes: Known limits names finding 5's glob character" 'glob'
  hasE "release notes: Known limits names finding 5's SPECS_DIR inside a submodule" 'submodule'
fi

finish
