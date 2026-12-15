#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks
# core-0-8-1 T1 (K-12, B-85; R1-R4): kit-status --check takes a spec's ship branch from the newest Hawthorne run file
# naming it when <BRANCH_PREFIX><slug> doesn't exist. On scratch places for each mock (mocks/web, one repo with prefix
# ship/; mocks/workspace with CHECK_WORKSPACE_REPOS=on, repos src/pkga and src/pkgb with prefix feature/), the spec
# demo (T1 owns a file in the first repo, T2 in the second) and synthetic run files under .agent/hawthorne/, written as
# lib/hawthorne/run.sh writes them (.created, .specs[].slug, .specs[].ship). The stage branch is <prefix>c-s2-demo.
# - R1: with no <prefix>demo and a run file naming demo, the phase checks pass on the stage branch (no "doesn't exist");
#   of two run files naming it the newer .created wins, whatever their names' order; a damaged run file (not JSON)
#   and a run-*.md beside it are skipped, and --check doesn't fail on them; <prefix>demo existing wins over a run file.
# - R2: feat(T1) on the stage branch is T1's evidence; the messages naming the branch (no commit named '(T2)' exists
#   on …, commits that aren't on the base, already on the base, is gone, the workspace's branch check) name it.
# - R3: REVIEW_PATHS and EVIDENCE_PATHS have {branch} filled with the stage branch, and with EVIDENCE_DOCUMENTED set
#   there is no "evidence is at" note then. Control: with <prefix>demo the note is given, as in 0.8.0.
# - [PROPERTY] R4: for a spec no run file names, over a seeded random walk of phases, ship branch states, task states,
#   review and evidence files and kits, `--check demo`, `--check`, `kit-status demo` and `decision list demo` are byte
#   for byte the same with the run files (other slugs, a slug containing demo, a damaged file, a run-*.md) and with no
#   .agent/hawthorne/ at all. And for a spec a run names, `kit-status <slug>`, `--json` and its decision log (which a
#   stage branch changes) read as with no run files.
# R1-R3 fail before T1's code (0.8.0 reads only <prefix><slug>); R4 passes before and after. RUN_SHIP_SEED=<n> replays
# another walk, RUN_SHIP_STEPS=<n> changes its length. Synthetic data only. SHOW=1 prints each command's output,
# KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-11-20T09:00:00Z
# Commits come after the status files' .created, so a `git log --since=<created>` reading sees them.
export GIT_AUTHOR_DATE=2026-11-20T09:30:00Z GIT_COMMITTER_DATE=2026-11-20T09:30:00Z
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
unset EVIDENCE_DOCUMENTED REVIEW_PATHS EVIDENCE_PATHS BRANCH_PREFIX
KS="$CORE/bin/kit-status"
SEED=${RUN_SHIP_SEED:-8081}
STEPS=${RUN_SHIP_STEPS:-16}
[[ "$SEED" =~ ^[0-9]+$ && "$STEPS" =~ ^[0-9]+$ ]] || { echo "Bail out! RUN_SHIP_SEED and RUN_SHIP_STEPS are whole numbers" >&2; exit 2; }
DOC='docs/evidence/{slug}.md'

mkkit() {  # mkkit <name> <mock> [<line>...]: a copy of a mock's kit with no CHECK_WORKSPACE_REPOS line, then the lines
  local d="$WORK/kits/$1" m=$2 a; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  a="$d/kit/adapter.conf"
  grep -v -e '^CHECK_WORKSPACE_REPOS=' -e '^EVIDENCE_DOCUMENTED=' "$a" > "$a.new"; mv "$a.new" "$a"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$a"
  printf '%s\n' "$a"
}
WEB_KIT=$(mkkit web web)
WEB_DOC=$(mkkit web-doc web "EVIDENCE_DOCUMENTED=$DOC")
WS_KIT=$(mkkit ws workspace CHECK_WORKSPACE_REPOS=on)
WS_DOC=$(mkkit ws-doc workspace CHECK_WORKSPACE_REPOS=on "EVIDENCE_DOCUMENTED=$DOC")

# ---- Places ---------------------------------------------------------------------------------------------------------
M="" ROOT="" KA="" KD="" PREFIX="" SPECS="" RT1="" RT2="" S="" B="" setup_ok=1 NCOMMIT=0
declare -a REPOS=()
setup_bad() { setup_ok=0; out="$*"; bad "setup: $*"; }
plan_of() {  # plan_of <path of T1's file> <path of T2's file>
  printf '%s\n' '# Plan' '' 'Synthetic.' '' '### T1: the synthetic reader' "- owns: \`$1\`" '' \
    '### T2: the synthetic writer' "- owns: \`$2\`" '' '## Task index' '| id | size | deps | milestones | goal |' \
    '|---|---|---|---|---|' '| T1 | S | - | - | read the synthetic input |' '| T2 | S | - | - | write the synthetic output |'
}
ks() {  # ks <args...>: kit-status in $ROOT with $KA; stdout and stderr in $out, the exit in $rc
  out=$(cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (%s)\n%s\nexit %s\n' "$*" "$ROOT" "$out" "$rc"; fi
  return 0
}
st() {  # st <args...>: a kit-status write the setup needs
  (cd "$ROOT" && KIT_ADAPTER="$KA" "$KS" "$@" >/dev/null 2>&1) || setup_bad "kit-status $* in $ROOT"
}
spec_files() {  # spec_files <slug>: requirements.md and plan.md, init and sync
  local d="$ROOT/$SPECS/$1"
  mkdir -p "$d"; printf '# %s\n\nSynthetic.\n' "$1" > "$d/requirements.md"
  if [[ "$M" == web ]]; then plan_of lib/reader.sh lib/writer.sh > "$d/plan.md"
  else plan_of src/pkga/lib/reader.sh src/pkgb/lib/writer.sh > "$d/plan.md"; fi
  st init "$1"; st sync "$1"
}
place() {  # place <mock> <name>: a fresh place with the spec demo, init'ed and synced
  M=$1; ROOT="$WORK/$1-$2"
  if [[ "$M" == web ]]; then
    KA=$WEB_KIT KD=$WEB_DOC PREFIX=ship/ SPECS=docs/specs
    new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
    printf '.agent/\n' >> "$ROOT/.git/info/exclude"; git -C "$ROOT" add .kit; git -C "$ROOT" commit -qm kit
    REPOS=("$ROOT"); RT1=$ROOT RT2=$ROOT
  else
    KA=$WS_KIT KD=$WS_DOC PREFIX=feature/ SPECS=specs
    mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
    new_git "$ROOT/src/pkga"; new_git "$ROOT/src/pkgb"
    REPOS=("$ROOT/src/pkga" "$ROOT/src/pkgb"); RT1=$ROOT/src/pkga RT2=$ROOT/src/pkgb
  fi
  S="${PREFIX}c-s2-demo" B="${PREFIX}demo"
  spec_files demo
  # A web spec is committed, as a planned spec is; a workspace's specs are outside every repo.
  if [[ "$M" == web ]]; then git -C "$ROOT" add docs; git -C "$ROOT" commit -qm 'docs(demo): spec and plan' || setup_bad "commit the spec"; fi
}
commit_on() {  # commit_on <repo> <branch> <subject>: a commit on <branch>, cut from main when it doesn't exist
  local r=$1 b=$2
  NCOMMIT=$((NCOMMIT + 1))
  git -C "$r" rev-parse --verify -q "refs/heads/$b" >/dev/null || git -C "$r" branch "$b" main || { setup_bad "branch $b in $r"; return 0; }
  git -C "$r" checkout -q "$b" || { setup_bad "checkout $b in $r"; return 0; }
  mkdir -p "$r/lib"; printf 'work %s\n' "$NCOMMIT" > "$r/lib/work-$NCOMMIT.sh"
  git -C "$r" add lib; git -C "$r" commit -qm "$3" || setup_bad "commit '$3' on $b in $r"
  git -C "$r" checkout -q main || setup_bad "checkout main in $r"
}
work_on() {  # work_on <branch> <task ids...>: feat(<id>) on <branch>, T1's in its repo and T2's in its
  local b=$1 id; shift
  for id in "$@"; do
    if [[ "$id" == T1 ]]; then commit_on "$RT1" "$b" "feat(T1): read the synthetic input"
    else commit_on "$RT2" "$b" "feat(T2): write the synthetic output"; fi
  done
}
branch_at() {  # branch_at <branch> <ref>: in every repo
  local r; for r in "${REPOS[@]}"; do git -C "$r" branch -f "$1" "$2" || setup_bad "branch $1 at $2 in $r"; done
}
del_branch() {  # del_branch <branch>: from every repo that has it
  local r; for r in "${REPOS[@]}"; do
    git -C "$r" rev-parse --verify -q "refs/heads/$1" >/dev/null || continue
    git -C "$r" branch -qD "$1" || setup_bad "delete $1 in $r"
  done
}
runfile() {  # runfile <id> <created> <slug>=<ship>...: .agent/hawthorne/run-<id>.json, as hawthorne init writes it
  local id=$1 at=$2 specs='[]' p; shift 2
  for p in "$@"; do
    specs=$(jq -c --arg s "${p%%=*}" --arg b "${p#*=}" '. + [{slug: $s, title: "Synthetic \($s)", ship: $b, from: null,
      scoped: false, finished: false, verify_line: null, evidence: null, level: null, change_report: null, partial: false}]' <<<"$specs")
  done
  mkdir -p "$ROOT/.agent/hawthorne"
  jq -n --arg id "$id" --arg at "$at" --argjson specs "$specs" '{schema: 1, id: $id, created: $at, base: "main",
    base_sha: null, refs_sha: null, approved: null, campaign: null, budget_seconds: 28800, used_seconds: 0, retries: 2,
    specs: $specs, tasks: [], decisions: [], stop_reason: null, log: [{at: $at, text: "run created"}]}' \
    > "$ROOT/.agent/hawthorne/run-$id.json" || setup_bad "write run-$id.json"
}
verdicts() {  # verdicts <branch>: an approving review and READY evidence where REVIEW_PATHS and EVIDENCE_PATHS put them
  mkdir -p "$(dirname "$ROOT/.agent/review/$1.md")" "$(dirname "$ROOT/.agent/evidence/$1.md")"
  printf 'approve\n\nSynthetic review.\n' > "$ROOT/.agent/review/$1.md"
  printf 'READY\n\nSynthetic evidence.\n' > "$ROOT/.agent/evidence/$1.md"
}
links() {  # links: the review and evidence links set to files the paths don't name, so only R2 is read
  mkdir -p "$ROOT/.agent/linked"
  printf 'approve\n' > "$ROOT/.agent/linked/review.md"; printf 'READY\n' > "$ROOT/.agent/linked/evidence.md"
  st set demo link review .agent/linked/review.md; st set demo link evidence .agent/linked/evidence.md
}
nmis() { local n; n=$(grep -c '^MISMATCH' <<<"$out"); printf '%s' "${n:-0}"; }
lit() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }  # lit <label> <text>
nolit() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }

for MOCK in web workspace; do
  # ==============================================================================================================
  # R1, R2: the stage branch from a run file, phase review, both tasks' commits on it
  # ==============================================================================================================
  setup_ok=1; place "$MOCK" stage
  work_on "$S" T1 T2
  st set demo task T1 'done'; st set demo task T2 'done'; st mark demo phase review
  runfile 20261115T080000Z 2026-11-15T08:00:00Z other=ship/c-s2-other demo="$S"
  if (( setup_ok )); then
    L="$M R1 (no $B, a run names $S)"
    ks --check demo
    code "$L: --check demo exits 0" 0
    nolit "$L: no \"doesn't exist\" for $B" "$B doesn't exist"
    hasnt "$L: no MISMATCH (T1 and T2 found on $S)" '^MISMATCH'
    ks --check
    code "$L: --check exits 0" 0

    # The newer .created wins, whatever the names' order: the older run's name sorts after the newer's.
    runfile 20261119T080000Z 2026-11-10T08:00:00Z demo="${PREFIX}c-s1-demo"
    ks --check demo
    code "$M R1 (an older run, by .created, names ${PREFIX}c-s1-demo): --check demo exits 0" 0
    nolit "$M R1 (an older run): ${PREFIX}c-s1-demo isn't used" "c-s1-demo"
    runfile 20261118T080000Z 2026-11-18T08:00:00Z demo="${PREFIX}c-s3-demo"
    ks --check demo
    code "$M R1 (a newer run names ${PREFIX}c-s3-demo, which doesn't exist): --check demo exits 1" 1
    lit "$M R1 (a newer run): its branch is the one checked" "phase is review, but ${PREFIX}c-s3-demo doesn't exist"
    nolit "$M R1 (a newer run): not $B" "$B doesn't exist"
    rm -f "$ROOT/.agent/hawthorne/run-20261118T080000Z.json"

    # A damaged run file, named newest, and a run's .md beside it: skipped.
    printf '{ "schema": 1, "specs": [ {"slug": "demo", "ship": \n' > "$ROOT/.agent/hawthorne/run-20261120T080000Z.json"
    printf '# Hawthorne run\n\nspecs: demo (%s)\n' "${PREFIX}c-s9-demo" > "$ROOT/.agent/hawthorne/run-20261115T080000Z.md"
    ks --check demo
    code "$M R1 (a damaged run file): --check demo exits 0" 0
    hasnt "$M R1 (a damaged run file): no MISMATCH" '^MISMATCH'
    hasnt "$M R1 (a damaged run file): no jq error" 'jq: |parse error'
    nolit "$M R1 (a damaged run file): the .md isn't read" "c-s9-demo"
    mv "$ROOT/.agent/hawthorne/run-20261115T080000Z.json" "$WORK/aside-$M.json"
    mv "$ROOT/.agent/hawthorne/run-20261119T080000Z.json" "$WORK/aside-old-$M.json"
    ks --check demo
    code "$M R1 (only a damaged run file names demo): --check demo exits 1, as 0.8.0" 1
    lit "$M R1 (only a damaged run file): $B is the branch, as 0.8.0" "phase is review, but $B doesn't exist"
    hasnt "$M R1 (only a damaged run file): no jq error" 'jq: |parse error'
    rm -f "$ROOT/.agent/hawthorne/run-20261120T080000Z.json" "$ROOT/.agent/hawthorne/run-20261115T080000Z.md"
    mv "$WORK/aside-$M.json" "$ROOT/.agent/hawthorne/run-20261115T080000Z.json"
    rm -f "$WORK/aside-old-$M.json"

    # R2: merged with the stage branch's commits not on the base, then the stage branch deleted.
    links; st mark demo merged
    ks --check demo
    code "$M R2 (merged, $S ahead of the base): --check demo exits 1" 1
    has "$M R2 (merged): the commits message names $S" "^MISMATCH  demo: marked merged, but $S has 2 commits that aren't on the base branch"
    nolit "$M R2 (merged): no \"is gone\" for $B" "$B is gone"
    del_branch "$S"
    ks --check demo
    code "$M R2 ($S deleted after the merge): --check demo exits 0" 0
    lit "$M R2 ($S deleted): the note names $S" "note      demo: $S is gone, so the merge can't be confirmed from git"
    nolit "$M R2 ($S deleted): not $B" "$B is gone"
  fi

  # ==============================================================================================================
  # R1: <prefix>demo existing wins over a run file
  # ==============================================================================================================
  setup_ok=1; place "$MOCK" own
  work_on "$B" T1 T2
  st set demo task T1 'done'; st set demo task T2 'done'; st mark demo phase review
  runfile 20261115T080000Z 2026-11-15T08:00:00Z demo="$S"
  if (( setup_ok )); then
    ks --check demo
    code "$M R1 ($B exists, a run names $S, which doesn't): --check demo exits 0" 0
    nolit "$M R1 ($B exists): $S isn't used" "$S"
  fi

  # ==============================================================================================================
  # R2: task evidence on the stage branch, and the task messages name it
  # ==============================================================================================================
  setup_ok=1; place "$MOCK" tasks
  work_on "$S" T1
  st set demo task T1 'done'; st set demo task T2 'done'
  runfile 20261115T080000Z 2026-11-15T08:00:00Z demo="$S"
  if (( setup_ok )); then
    L="$M R2 (in-progress, feat(T1) on $S, T2 done with no commit)"
    ks --check demo
    code "$L: --check demo exits 1" 1
    hasnt "$L: T1 is found done" '^MISMATCH  demo: T1 '
    lit "$L: T2's message names $S" "MISMATCH  demo: T2 marked done, but no branch was recorded and no commit named '(T2)' exists on $S"
    nolit "$L: not $B" "exists on $B"
    if [[ "$M" == web ]]; then
      eq "$L: one MISMATCH, no more" "$(nmis)" 1
    else
      lit "$L: the workspace's branch check names $S" "MISMATCH  demo: $S is in src/pkga but not in src/pkgb, which the plan also touches"
      eq "$L: two MISMATCHes, no more" "$(nmis)" 2
    fi
  fi

  # ==============================================================================================================
  # R2: handoff with the stage branch already on the base
  # ==============================================================================================================
  setup_ok=1; place "$MOCK" base
  work_on main T1 T2
  branch_at "$S" main
  st set demo task T1 'done'; st set demo task T2 'done'; links; st mark demo phase handoff
  runfile 20261115T080000Z 2026-11-15T08:00:00Z demo="$S"
  if (( setup_ok )); then
    L="$M R2 (handoff, $S on the base)"
    ks --check demo
    code "$L: --check demo exits 1" 1
    lit "$L: the message names $S" "MISMATCH  demo: phase is handoff, but $S is already on the base branch. If it merged: kit-status mark demo merged"
    nolit "$L: no \"doesn't exist\"" "doesn't exist"
    eq "$L: one MISMATCH, no more" "$(nmis)" 1
  fi

  # ==============================================================================================================
  # R3: {branch} is the stage branch; no "evidence is at" note
  # ==============================================================================================================
  setup_ok=1; place "$MOCK" paths
  work_on "$S" T1 T2
  st set demo task T1 'done'; st set demo task T2 'done'; st mark demo phase verified
  verdicts "$S"
  runfile 20261115T080000Z 2026-11-15T08:00:00Z demo="$S"
  if (( setup_ok )); then
    for kv in plain:"$KA" documented:"$KD"; do
      L="$M R3 (verified, the review and evidence at $S's paths, ${kv%%:*} kit)"
      KA0=$KA; KA=${kv#*:}; ks --check demo; KA=$KA0
      code "$L: --check demo exits 0" 0
      hasnt "$L: no MISMATCH" '^MISMATCH'
      nolit "$L: the review file is found" "review file"
      nolit "$L: the evidence file is found" "evidence file"
      nolit "$L: no \"evidence is at\" note" "evidence is at"
    done
    # Control (R4): with <prefix>demo, and the files at its paths, the documented kit's note is 0.8.0's.
    rm -rf "$ROOT/.agent/hawthorne"
    for r in "${REPOS[@]}"; do git -C "$r" branch -qm "$S" "$B" || setup_bad "rename $S in $r"; done
    verdicts "$B"
    KA0=$KA; KA=$KD; ks --check demo; KA=$KA0
    code "$M R3 control ($B, no run file, documented kit): --check demo exits 0" 0
    lit "$M R3 control: the note is given, as 0.8.0" "note      demo: evidence is at .agent/evidence/$B.md;"
  fi
done

# ==================================================================================================================
# [PROPERTY] R4: a spec no run file names reads as with no .agent/hawthorne/ at all
# ==================================================================================================================
noise() {  # run files that never name demo: other slugs, one containing demo, a stage branch, a damaged file, a .md
  runfile 20261110T080000Z 2026-11-10T08:00:00Z demo-two="$S" xdemo="${PREFIX}c-s1-xdemo"
  runfile 20261112T080000Z 2026-11-12T08:00:00Z
  runfile 20261114T080000Z 2026-11-14T08:00:00Z other="${PREFIX}demo-two"
  printf 'not json: demo %s\n' "$S" > "$ROOT/.agent/hawthorne/run-20261116T080000Z.json"
  printf '# Hawthorne run\n\nspecs: demo (%s)\n' "$S" > "$ROOT/.agent/hawthorne/run-20261114T080000Z.md"
}
PHASES=(planned in-progress review verified handoff pr-open merged deployed closed)
walk() {  # walk <mock>: STEPS seeded steps; each compares four outputs with and without .agent/hawthorne/
  local i ph sh t1 fl kit desc c a b ra rb
  setup_ok=1; place "$1" prop
  work_on "$S" T1 T2
  work_on keep/ahead T1 T2
  noise
  (( setup_ok )) || return 0
  RANDOM=$SEED
  for (( i = 1; i <= STEPS; i++ )); do
    ph=${PHASES[RANDOM % ${#PHASES[@]}]}; sh=$((RANDOM % 4)); t1=$((RANDOM % 2)); fl=$((RANDOM % 3)); kit=$((RANDOM % 2))
    desc="seed $SEED step $i: phase $ph, $B $(case $sh in 0) echo absent;; 1) echo 'on the base';; 2) echo ahead;; *) echo 'in the first repo only';; esac), T1 $( ((t1)) && echo 'done' || echo pending), files $fl, kit $kit"
    st mark demo phase "$ph"
    if (( t1 )); then st set demo task T1 'done'; else st set demo task T1 reset; fi
    del_branch "$B"
    case $sh in
      1) branch_at "$B" main ;;
      2) branch_at "$B" keep/ahead ;;
      3) git -C "${REPOS[0]}" branch -f "$B" keep/ahead || setup_bad "branch $B" ;;
    esac
    rm -rf "$ROOT/.agent/review" "$ROOT/.agent/evidence"
    (( fl == 1 )) && verdicts "$B"
    (( fl == 2 )) && { verdicts "$B"; printf 'fix-needed\n' > "$ROOT/.agent/review/$B.md"; printf 'NOT READY\n' > "$ROOT/.agent/evidence/$B.md"; }
    (( setup_ok )) || { bad "R4 [PROPERTY] $M: the walk's setup failed at $desc"; return 0; }
    KA0=$KA; (( kit )) && KA=$KD
    for c in '--check demo' '--check' 'demo' 'decision list demo'; do
      # shellcheck disable=SC2086  # $c is the command's words
      { mv "$ROOT/.agent/hawthorne" "$WORK/hw-aside"; ks $c; a=$out; ra=$rc; mv "$WORK/hw-aside" "$ROOT/.agent/hawthorne"; }
      # shellcheck disable=SC2086
      ks $c; b=$out; rb=$rc
      if [[ "$c" == --check* && "$b" != *'CHECK: '* ]]; then
        KA=$KA0; out="$desc"$'\n'"$b"; bad "R4 [PROPERTY] $M: kit-status $c ran its checks"; return 0
      fi
      if [[ "$a" != "$b" || "$ra" != "$rb" ]]; then
        KA=$KA0
        out="$desc"$'\n'"without run files (exit $ra):"$'\n'"$a"$'\n'"with them (exit $rb):"$'\n'"$b"
        bad "R4 [PROPERTY] $M: kit-status $c is byte for byte the same with and without the run files"; return 0
      fi
    done
    KA=$KA0
  done
  ok
}
for MOCK in web workspace; do walk "$MOCK"; done

# R4: a spec a run names prints, outside --check, as with no run files; its decision log stays on main's copy.
setup_ok=1; place web named
cat > "$WORK/brief.md" <<'EOF'
### D-0: Which synthetic reader comes first?  [blocks: T1]  [reversible: yes]
**Why it matters now:** a synthetic fixture needs an answer before its tasks start.
**Context:** a scratch spec in a test (synthetic).
**Options:**
  A. the first option — cheap, nothing ruled out
  B. the second option — dearer, nothing ruled out
**Recommendation:** A because it is cheaper. Confidence: high.
  What would change it: a cost we didn't know. If it turns out wrong: answer again with a new entry.
**Timeline impact:** none.
EOF
st decision add demo --file "$WORK/brief.md" --by test-writer
git -C "$ROOT" add docs; git -C "$ROOT" commit -qm 'docs(demo): D-1' || setup_bad "commit D-1"
git -C "$ROOT" checkout -q -b "$S" || setup_bad "checkout -b $S"
sed 's/^### D-0: Which synthetic reader/### D-2: Which synthetic writer/' "$WORK/brief.md" >> "$ROOT/docs/specs/demo/decisions.md"
git -C "$ROOT" add docs; git -C "$ROOT" commit -qm 'docs(demo): D-2 on the stage branch' || setup_bad "commit D-2"
git -C "$ROOT" checkout -q main || setup_bad "checkout main"
work_on "$S" T1
st set demo task T1 'done'; st mark demo phase review; verdicts "$S"
if (( setup_ok )); then
  for c in 'demo' 'demo --json' 'demo --line' '' 'decision list demo' 'decision show demo D-1'; do
    # shellcheck disable=SC2086
    ks $c; a=$out; ra=$rc
    runfile 20261115T080000Z 2026-11-15T08:00:00Z demo="$S"
    # shellcheck disable=SC2086
    ks $c; b=$out; rb=$rc
    rm -rf "$ROOT/.agent/hawthorne"
    if [[ "$a" == "$b" && "$ra" == "$rb" ]]; then ok
    else out="without (exit $ra):"$'\n'"$a"$'\n'"with (exit $rb):"$'\n'"$b"; bad "R4 (a run names demo): kit-status $c reads as with no run file"; fi
  done
  ks decision list demo
  lit "R4 (a run names demo): setup: main's decision log lists D-1" "D-1"
  out=$(git -C "$ROOT" show "$S:docs/specs/demo/decisions.md" 2>&1)
  lit "R4 (a run names demo): setup: $S's decision log has D-2" "### D-2:"
  ks decision list demo
  nolit "R4 (a run names demo): the decision log isn't read from $S" "D-2"
fi

finish
