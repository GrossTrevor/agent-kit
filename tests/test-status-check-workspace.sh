#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes
# core-status-people T6 (R6-R8, R19, R20): kit-status --check in a workspace, with CHECK_WORKSPACE_REPOS. On scratch
# copies of the workspace mock (specs/ at a root outside any repo, three repos src/pkga, src/pkgb and src/pkgc, each on
# branch trunk, the ship branch feature/<slug>), and one copy of the web mock, with KIT_STATUS_NOW and git's dates fixed:
# - R6: with CHECK_WORKSPACE_REPOS unset or off, --check and --check <slug> on the fixture's workspace are byte for
#   byte tests/fixtures/status-check-ws-0.4.0.txt, which holds the "git checks not run" note.
# - R7, with on (kc_multi): the file checks run once, at the root; the git checks run in each repo kc_repos lists. A
#   task is done when its commits are in any repo (feat(T1) only in src/pkga and feat(T2) only in src/pkgb: no
#   MISMATCH). A task marked done with no commit anywhere is a MISMATCH naming it. The plan names files in src/pkga/
#   and src/pkgb/, so the ship branch is wanted in both: present in src/pkga only, it is one MISMATCH naming both
#   repos and the branch. src/pkgc, which the plan never names, is never wanted. A missing requirements.md at a phase
#   that needs it is one MISMATCH, not one per repo. There is no "git checks not run" note.
# - R8, with on: a spec with plan.md and no status file is a MISMATCH and --check exits 1; with off it is the note.
#   The same in a single repo (the web mock with CHECK_WORKSPACE_REPOS=on appended; the default gives the note).
# - With on and no spec at all, --check at the workspace root exits 0.
# Not here, on purpose: the workspace mock as committed setting CHECK_WORKSPACE_REPOS=on (plan.md T6's first case). As
# committed, the locked tests/test-status-answer-label.sh compares the committed workspace mock's --check with its
# fixture, note included, so the mock line would fail it. See docs/proposals/core-status-people-T6-tests.md.
# The fixture is made by this file: `bash tests/test-status-check-workspace.sh --render` prints it, from the code as it
# was when T6 started (0.4.0 with core-pipeline-places T11 and core-status-people T2 and T4). It reads no docs/specs/ of
# the core. Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git and kit-status print physical paths
COREP=$(cd "$CORE" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-11-20T09:00:00Z
export GIT_AUTHOR_DATE=2026-11-18T08:00:00Z GIT_COMMITTER_DATE=2026-11-18T08:00:00Z
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
KS="$CORE/bin/kit-status"
KI="$CORE/bin/kit-info"
FIX="$CORE/tests/fixtures/status-check-ws-0.4.0.txt"
SLUG=ws-demo
LATER=ws-later
B="feature/$SLUG"
NOTE_RE='git checks not run'
RENDER=0; [[ "${1:-}" == --render ]] && RENDER=1

# ---- Scratch kits and places ----------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock> [<line>...]: a copy of a mock's kit with no CHECK_WORKSPACE_REPOS line, then the lines
  local d="$WORK/kits/$1" m=$2 a; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  a="$d/kit/adapter.conf"
  grep -v '^CHECK_WORKSPACE_REPOS=' "$a" > "$a.new"; mv "$a.new" "$a"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$a"
  printf '%s\n' "$a"
}
WS_UNSET=$(mkkit ws-unset workspace)
WS_OFF=$(mkkit ws-off workspace CHECK_WORKSPACE_REPOS=off)
WS_ON=$(mkkit ws-on workspace CHECK_WORKSPACE_REPOS=on)
WEB_ON=$(mkkit web-on web CHECK_WORKSPACE_REPOS=on)
WEB_COMMITTED="$CORE/tests/mocks/web/kit/adapter.conf"

ws_place() {  # ws_place <root>: a workspace root (the mock's marker, base trunk) holding three repos on trunk
  local r=$1 p
  mkdir -p "$r/.wskit" "$r/src"; printf 'BASE_BRANCH=trunk\n' > "$r/.wskit/kit.conf"
  for p in pkga pkgb pkgc; do new_git "$r/src/$p" trunk; done
}
web_place() {  # web_place <root>: a web-mock repo on trunk
  local r=$1
  new_git "$r" trunk; mkdir -p "$r/.kit"; printf 'BASE_BRANCH=trunk\n' > "$r/.kit/mock.conf"
  printf '.agent/\n' >> "$r/.git/info/exclude"; git -C "$r" add .kit; git -C "$r" commit -qm kit
}
demo_plan() {  # the plan of ws-demo: its tasks own files in src/pkga/ and src/pkgb/, never src/pkgc/
  printf '%s\n' '# Plan' '' 'Synthetic. The tasks touch two of the workspace'"'"'s three repos.' '' \
    '### T1: the synthetic reader' '- owns: `src/pkga/lib/reader.sh`' '' \
    '### T2: the synthetic writer' '- owns: `src/pkgb/lib/writer.sh`' '' \
    '### T3: the synthetic flag' '- owns: `src/pkga/lib/flag.sh`' '' \
    '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | read the synthetic input |' '| T2 | M | - | - | write the synthetic output |' \
    '| T3 | S | - | - | keep the synthetic flag |'
}
later_plan() {  # a spec planned but never tracked: plan.md, no status file
  printf '%s\n' '# Plan' '' 'Synthetic. Planned, never tracked.' '' \
    '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | a later synthetic task |'
}
ks() {  # ks <adapter> <root> <args...>: kit-status there; stdout and stderr in $out, the exit in $rc
  local a=$1 r=$2; shift 2
  out=$(cd "$r" && KIT_ADAPTER="$a" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\nexit %s\n' "$*" "$r" "$out" "$rc"; fi
  return 0
}
setup_ok=1
st() {  # st <root> <args...>: a status write for the setup, with the unset kit (the status file doesn't depend on it)
  local r=$1; shift
  if ! (cd "$r" && KIT_ADAPTER="$WS_UNSET" "$KS" "$@" >/dev/null 2>&1); then
    setup_ok=0; out="kit-status $* in $r"; bad "setup: kit-status $* works"
  fi
}
demo_spec() {  # demo_spec <root> <with requirements.md: 0|1>: ws-demo's files, init, sync, phase in-progress
  local r=$1 d="$1/specs/$SLUG"
  mkdir -p "$d"
  (( $2 )) && printf '# %s\n\nSynthetic.\n' "$SLUG" > "$d/requirements.md"
  demo_plan > "$d/plan.md"
  st "$r" init "$SLUG"; st "$r" sync "$SLUG"; st "$r" set "$SLUG" phase in-progress
}
later_spec() { mkdir -p "$1/specs/$LATER"; later_plan > "$1/specs/$LATER/plan.md"; }  # later_spec <root>
NCOMMIT=0
ship_commit() {  # ship_commit <repo> <subject>: a commit with that subject on feature/ws-demo, made from trunk if new
  local r=$1
  NCOMMIT=$((NCOMMIT + 1))
  git -C "$r" rev-parse --verify -q "refs/heads/$B" >/dev/null || git -C "$r" branch "$B" trunk
  git -C "$r" checkout -q "$B" || { setup_ok=0; out="checkout $B in $r"; bad "setup: the ship branch is checked out"; return 0; }
  mkdir -p "$r/lib"; printf 'work %s\n' "$NCOMMIT" > "$r/lib/work-$NCOMMIT.sh"
  git -C "$r" add lib; git -C "$r" commit -qm "$2" || { setup_ok=0; out="commit '$2' in $r"; bad "setup: the commit is made"; }
  git -C "$r" checkout -q trunk
}
ship_branch() { git -C "$1" branch "$B" trunk || { setup_ok=0; out="branch $B in $1"; bad "setup: the branch is made"; }; }  # ship_branch <repo>
# norm <file> <root>: the file with the scratch root, $WORK and the core's path replaced by fixed words. Literal.
norm() {
  N_R=$2 N_W=$WORK N_C=$CORE N_CP=$COREP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    { print rep(rep(rep(rep($0, ENVIRON["N_R"], "@ROOT@"), ENVIRON["N_W"], "@WORK@"), ENVIRON["N_CP"], "@CORE@"), ENVIRON["N_C"], "@CORE@") }' "$1"
}
nmis() { local n; n=$(grep -c '^MISMATCH' <<<"$out"); printf '%s' "${n:-0}"; }  # MISMATCH lines in $out
mis_with() {  # mis_with <word>...: the MISMATCH lines of $out holding every word, literally
  awk -v w="$*" 'BEGIN { n = split(w, ws, " ") } /^MISMATCH/ { k = 1; for (i = 1; i <= n; i++) if (!index($0, ws[i])) k = 0; if (k) print }' <<<"$out"
}

# ---- The fixture's workspace --------------------------------------------------------------------------------------
# fix_ws <root>: ws-demo at phase in-progress, its plan touching src/pkga and src/pkgb. T1 is done, with feat(T1) on
# feature/ws-demo in src/pkga; T2 is marked done with no commit anywhere; T3 is pending. The ship branch is in
# src/pkga only. ws-later has plan.md and no status file. With off, none of the git side is checked.
fix_ws() {
  local r=$1
  ws_place "$r"; demo_spec "$r" 1; later_spec "$r"
  ship_commit "$r/src/pkga" 'feat(T1): read the synthetic input'
  st "$r" set "$SLUG" task T1 'done'; st "$r" set "$SLUG" task T2 'done'
}
# scenario <section> <adapter> <root>: "@@ <section>/<key> exit=<n> $ <command>", then its stdout and stderr, paths fixed
scenario() {
  local sec=$1 a=$2 r=$3 f="$WORK/scenario.raw" o
  one() {  # one <key> <args...>
    local k=$1; shift
    (cd "$r" && KIT_ADAPTER="$a" "$KS" "$@") > "$f" 2>&1; o=$?
    printf '@@ %s/%s exit=%s $ kit-status %s\n' "$sec" "$k" "$o" "$*"
    norm "$f" "$r"
  }
  one check-all --check
  one check-slug --check "$SLUG"
}
header() {
  cat <<'EOF'
kit-status --check in a multi-repo workspace as 0.4.0 prints it (core-status-people R6: CHECK_WORKSPACE_REPOS unset or
off), read by tests/test-status-check-workspace.sh (T6). Lines before the first "@@ " line are commentary. Each
"@@ off/<output> exit=<n> $ <command>" line starts one output, which runs, stdout then stderr, to the next "@@ " line,
byte for byte. How it is made: a scratch copy of the workspace mock with no CHECK_WORKSPACE_REPOS line, on a scratch
workspace (specs/ at the root, three repos src/pkga, src/pkgb and src/pkgc on branch trunk). The spec ws-demo has
requirements.md and a plan whose tasks own files in src/pkga/ and src/pkgb/; it is init'ed, synced and set in-progress,
with T1 done (feat(T1) on feature/ws-demo in src/pkga, the only repo with that branch), T2 marked done with no commit,
and T3 pending. The spec ws-later has plan.md and no status file. KIT_STATUS_NOW=2026-11-20T09:00:00Z and git's dates
are fixed, and each command runs from the root. The scratch root is written @ROOT@, the test's temporary directory
@WORK@ and the core's directory @CORE@.
Regenerate, from the repo root: bash tests/test-status-check-workspace.sh --render > tests/fixtures/status-check-ws-0.4.0.txt
Taken from the code as it was when core-status-people T6 started. A later spec that changes one of these outputs on
purpose updates this file in the same commit. Synthetic data only.
EOF
}
if (( RENDER )); then
  fix_ws "$WORK/render"
  (( setup_ok )) || { echo "Bail out! the fixture's workspace couldn't be set up" >&2; exit 2; }
  header; scenario off "$WS_UNSET" "$WORK/render"
  if [[ -n "${KEEP:-}" ]]; then echo "kept $WORK" >&2; else rm -rf "$WORK"; fi
  exit 0
fi

# ================================================================================================================
# R6: unset or off is 0.4.0, byte for byte
# ================================================================================================================
fsec() {  # fsec <file> <key>: that section of a rendered file, marker line included, exactly
  awk -v k="$2" '/^@@ / { on = ($2 == k) } on' "$1"
}
out=$(grep -c '^CHECK_WORKSPACE_REPOS=' "$WS_UNSET"); eq "setup: the unset copy has no CHECK_WORKSPACE_REPOS line" "$out" 0
run env KIT_ADAPTER="$WS_ON" "$KI" get CHECK_WORKSPACE_REPOS; eq "setup: the on copy reads back on" "$out" on
run env KIT_ADAPTER="$WEB_ON" "$KI" get CHECK_WORKSPACE_REPOS; eq "setup: the web on copy reads back on" "$out" on
F="$WORK/fix"; fix_ws "$F"
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "tests/fixtures/status-check-ws-0.4.0.txt exists"
elif (( setup_ok )); then
  for v in unset:"$WS_UNSET" off:"$WS_OFF"; do
    lab=${v%%:*}; a=${v#*:}
    scenario off "$a" "$F" > "$WORK/live-$lab.txt"
    for k in check-all check-slug; do
      fsec "$FIX" "off/$k" > "$WORK/want.txt"; fsec "$WORK/live-$lab.txt" "off/$k" > "$WORK/got.txt"
      if [[ ! -s "$WORK/want.txt" ]]; then out="no @@ off/$k section in $FIX"; bad "R6 ($lab): the fixture has off/$k"; continue; fi
      if cmp -s "$WORK/want.txt" "$WORK/got.txt"; then ok
      else out=$(diff "$WORK/want.txt" "$WORK/got.txt"); bad "R6 ($lab): $k is byte for byte the fixture (0.4.0's output)"; fi
    done
  done
  out=$(fsec "$FIX" off/check-all); has "R6: the fixture's --check has the git-checks note" "^note      repo: $NOTE_RE"
  has "R8 (off): the fixture's --check notes ws-later" '^note      repo: ws-later has a spec but no status file'
  hasnt "R6: the fixture's --check has no MISMATCH" '^MISMATCH'
  out=$(fsec "$FIX" off/check-slug); has "R6: the fixture's --check ws-demo has the git-checks note" "^note      repo: $NOTE_RE"
fi

# ================================================================================================================
# R7, R8: on, on the fixture's workspace
# ================================================================================================================
if (( setup_ok )); then
  L="R7 (on, the fixture's workspace)"
  ks "$WS_ON" "$F" --check "$SLUG"
  code "$L: --check $SLUG exits 1" 1
  hasnt "$L: no git-checks note" "$NOTE_RE"
  if [[ -n "$(mis_with T2)" ]]; then ok; else bad "$L: T2, done with no commit in any repo, is a MISMATCH naming it"; fi
  if [[ -n "$(mis_with pkga pkgb "$B")" ]]; then ok; else bad "$L: the branch only in src/pkga is a MISMATCH naming src/pkga, src/pkgb and $B"; fi
  eq "$L: two MISMATCHes, no more" "$(nmis)" 2
  hasnt "$L: T1, with feat(T1) in src/pkga, is no MISMATCH" '^MISMATCH .*\bT1\b'
  ks "$WS_ON" "$F" --check
  code "R8 (on, the fixture's workspace): --check exits 1" 1
  has "R8 (on): ws-later, with plan.md and no status file, is a MISMATCH" "^MISMATCH .*$LATER"
  hasnt "R8 (on): and no longer the note" "^note .*$LATER has a spec but no status file"
  eq "R7, R8 (on): three MISMATCHes, no more" "$(nmis)" 3
  hasnt "R7 (on): no git-checks note" "$NOTE_RE"
fi

# ================================================================================================================
# R7, with on: a task's commits in any repo; a task done with none; src/pkgc never wanted
# ================================================================================================================
R="$WORK/found"; setup_ok=1
ws_place "$R"; demo_spec "$R" 1
ship_commit "$R/src/pkga" 'feat(T1): read the synthetic input'
ship_commit "$R/src/pkgb" 'feat(T2): write the synthetic output'
st "$R" set "$SLUG" task T1 'done'; st "$R" set "$SLUG" task T2 'done'
if (( setup_ok )); then
  L="R7 (on, feat(T1) only in src/pkga, feat(T2) only in src/pkgb)"
  ks "$WS_ON" "$R" --check "$SLUG"
  code "$L: --check $SLUG exits 0" 0
  hasnt "$L: both tasks are found done: no MISMATCH" '^MISMATCH'
  hasnt "$L: no git-checks note" "$NOTE_RE"
  ks "$WS_ON" "$R" --check
  code "$L: --check exits 0 (the branch is in both repos the plan names; src/pkgc isn't wanted)" 0
  hasnt "$L: --check has no MISMATCH" '^MISMATCH'
  hasnt "$L: --check has no git-checks note" "$NOTE_RE"
  ks "$WS_OFF" "$R" --check
  has "R6 (off): the same workspace still has the git-checks note" "^note      repo: $NOTE_RE"

  st "$R" set "$SLUG" task T3 'done'
  L="R7 (on, T3 marked done with no commit in any repo)"
  ks "$WS_ON" "$R" --check "$SLUG"
  code "$L: --check $SLUG exits 1" 1
  n=$(mis_with T3 | grep -c .)
  eq "$L: a MISMATCH names T3" "$n" 1
  eq "$L: one MISMATCH, no more" "$(nmis)" 1
  hasnt "$L: T1 and T2 are still found done" '^MISMATCH .*\bT[12]\b'
  ks "$WS_OFF" "$R" --check "$SLUG"
  code "R6 (off): T3 isn't checked, as in 0.4.0" 0
fi

# ================================================================================================================
# R7, with on: the ship branch in one repo the plan touches and not in another
# ================================================================================================================
R="$WORK/branch"; setup_ok=1
ws_place "$R"; demo_spec "$R" 1
ship_commit "$R/src/pkga" 'feat(T1): read the synthetic input'
st "$R" set "$SLUG" task T1 'done'
if (( setup_ok )); then
  L="R7 (on, $B only in src/pkga; the plan names src/pkga/ and src/pkgb/)"
  ks "$WS_ON" "$R" --check "$SLUG"
  code "$L: --check $SLUG exits 1" 1
  n=$(mis_with pkga pkgb "$B" | grep -c .)
  eq "$L: one MISMATCH names src/pkga, src/pkgb and $B" "$n" 1
  eq "$L: one MISMATCH, no more" "$(nmis)" 1
  hasnt "$L: src/pkgc, which the plan never names, isn't asked for the branch" '^MISMATCH .*pkgc'
  hasnt "$L: no git-checks note" "$NOTE_RE"
fi

# ================================================================================================================
# R7, with on: the file checks run once, at the root
# ================================================================================================================
R="$WORK/noreq"; setup_ok=1
ws_place "$R"; demo_spec "$R" 0
ship_branch "$R/src/pkga"; ship_branch "$R/src/pkgb"
if (( setup_ok )); then
  L="R7 (on, phase in-progress, no requirements.md)"
  ks "$WS_ON" "$R" --check "$SLUG"
  code "$L: --check $SLUG exits 1" 1
  n=$(mis_with requirements.md | grep -c .)
  eq "$L: the missing requirements.md is one MISMATCH, not one per repo" "$n" 1
  eq "$L: one MISMATCH, no more" "$(nmis)" 1
  hasnt "$L: no git-checks note" "$NOTE_RE"
fi

# ================================================================================================================
# R8: plan.md without a status file, in a workspace and in a single repo
# ================================================================================================================
R="$WORK/later"; ws_place "$R"; later_spec "$R"
ks "$WS_ON" "$R" --check
code "R8 (workspace, on): --check exits 1" 1
has "R8 (workspace, on): ws-later is a MISMATCH" "^MISMATCH .*$LATER"
eq "R8 (workspace, on): one MISMATCH, no more" "$(nmis)" 1
hasnt "R8 (workspace, on): not the note" "^note .*$LATER has a spec but no status file"
for v in unset:"$WS_UNSET" off:"$WS_OFF"; do
  lab=${v%%:*}; a=${v#*:}
  ks "$a" "$R" --check
  code "R8 (workspace, $lab): --check exits 0" 0
  has "R8 (workspace, $lab): ws-later is the note, as in 0.4.0" "^note      repo: $LATER has a spec but no status file \\(kit-status init $LATER && kit-status sync $LATER\\)$"
  hasnt "R8 (workspace, $lab): no MISMATCH" '^MISMATCH'
done

R="$WORK/web"; web_place "$R"; mkdir -p "$R/docs/specs/web-later"; later_plan > "$R/docs/specs/web-later/plan.md"
ks "$WEB_ON" "$R" --check
code "R8 (single repo, on): --check exits 1" 1
has "R8 (single repo, on): web-later is a MISMATCH" '^MISMATCH .*web-later'
eq "R8 (single repo, on): one MISMATCH, no more" "$(nmis)" 1
hasnt "R8 (single repo, on): not the note" '^note .*web-later has a spec but no status file'
ks "$WEB_COMMITTED" "$R" --check
code "R8 (single repo, the default): --check exits 0" 0
has "R8 (single repo, the default): web-later is the note" '^note      repo: web-later has a spec but no status file'
hasnt "R8 (single repo, the default): no MISMATCH" '^MISMATCH'

# ================================================================================================================
# On, with no spec at all
# ================================================================================================================
R="$WORK/empty"; ws_place "$R"
ks "$WS_ON" "$R" --check
code "on, no spec at all: --check at the workspace root exits 0" 0
hasnt "on, no spec at all: no MISMATCH" '^MISMATCH'

finish
