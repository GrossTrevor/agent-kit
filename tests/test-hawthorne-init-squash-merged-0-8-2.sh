#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and Markdown backticks
# core-0-8-2 T2 (K-19, B-133; R5, R6, R8, R9; D-3 A): `hawthorne init`'s check on done tasks counts a squashed or rebased
# branch as merged, and with --campaign <c>/<s> also one held by a recorded tip of a stage of that campaign that merged.
# On scratch copies of both mocks, under tests/lib.sh's HOME, the core by path. The spec has T1 to T6 done, each with its
# branch task/T<n> recorded, and T7 pending; a case makes only the branches it needs (a branch that's gone counts as
# merged, as in 0.8.1). In the workspace mock the branches are in src/pkga unless a case says otherwise. Preflight passes
# on the base before init. A refusal is exit 2, names exactly the branches that aren't held, and changes no file.
# - R5: a squash, a rebase, and a rebase whose lines changed since pass init; so does a squash into the existing ship
#   branch or into --from. Refused: one commit of two picked; D-3's indentation; a squash only in the base, or only in
#   --from, when the existing ship branch lacks it; and in the workspace, a branch squashed in one of its two repos.
# - R6: T2 changed T1's lines and their stage was squashed, so git can't see T1. Refused without --campaign; passes with
#   it, the stage's branch deleted, from the base, and from a ship branch or --from that contains the base's tip. Refused
#   when one condition fails: the stage isn't merged; the tip is another repo's, or doesn't hold the branch; only an
#   unmerged stage's tip holds it; the start lacks the base's tip; campaign.json is missing or damaged, or it's another
#   campaign's; git fails.
# - R9: the refusal is 0.8.1's text and one more line.
# - [PROPERTY] R8: six branches in a mix of states, at least one not held. SEED=<n> repeats a run, ITER=<n> sets the count.
# Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=squash-demo
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help), the kits' verify commands, and a git that fails -------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/stub-git"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
REAL_GIT=$(command -v git) || bail "no git"
export REAL_GIT
cat > "$WORK/stub-git/git" <<'EOF'
#!/usr/bin/env bash
case " $* " in *" merge-base "*) exit 128 ;; esac
exec "$REAL_GIT" "$@"
EOF
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify" "$WORK/stub-git/git"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
KW="$CORE/tests/mocks/web/kit/adapter.conf" KSP="$CORE/tests/mocks/workspace/kit/adapter.conf"

NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
g() { "$REAL_GIT" -C "$R" "$@" >/dev/null 2>&1 || bail "git $* in $R"; }
at() { "$REAL_GIT" -C "$R" rev-parse --verify -q "$1^{commit}" || bail "no $1 in $R"; }  # at <ref>: its sha
save() { g add -A; g commit -q -m "$1"; }  # save <subject>
setl() {  # setl <file> <n> <text>: line n of the file in $R
  awk -v n="$2" -v t="$3" 'NR == n { print t; next } 1' "$R/$1" > "$WORK/setl" || bail "setl $1"
  cat "$WORK/setl" > "$R/$1" || bail "setl $1"
}

# ---- Templates -------------------------------------------------------------------------------------------------------
spec_files() {  # spec_files <specs dir>
  local t
  mkdir -p "$1/$SLUG"; printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  { printf '# Plan\n\n## Tasks\n'
    for t in 1 2 3 4 5 6 7; do printf '### T%s\n- goal: part %s\n- verify: `true`\n' "$t" "$t"; done
    printf '\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for t in 1 2 3 4 5 6 7; do printf '| T%s | S | - | - | part %s |\n' "$t" "$t"; done
  } > "$1/$SLUG/plan.md"
}
code_files() {  # f1 to f6, 30 lines each, and app.py, committed in $R
  local n i
  for n in 1 2 3 4 5 6; do for (( i = 1; i <= 30; i++ )); do printf 'file%s line %s\n' "$n" "$i"; done > "$R/f$n"; done
  printf 'def main(a):\n    prepare()\n    if a:\n        check()\n' > "$R/app.py"
  save "code"
}
tpl() {  # tpl <mock>: M, P, A, SHIP, OTHER (a repo that isn't task/T1's), IN (the suffix of a refusal), NAME (its label)
  local r t
  M=$1
  if [[ "$M" == web ]]; then
    P="$WORK/tpl/web" A=$KW SHIP="ship/$SLUG" IN="" NAME=. OTHER=src/other REL=""
    R=$P; new_git "$P" trunk; mkdir -p "$P/.kit"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    spec_files "$P/docs/specs"; code_files
  else
    P="$WORK/tpl/ws" A=$KSP SHIP="feature/$SLUG" IN=" of src/pkga" NAME=src/pkga OTHER=src/pkgb REL=/src/pkga
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do
      R="$P/src/$r"; new_git "$R" trunk; printf '.claude/worktrees/\n' > "$R/.git/info/exclude"; code_files
    done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
    spec_files "$P/specs"
  fi
  ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  for t in 1 2 3 4 5 6; do ks set "$SLUG" task "T$t" start; ks set "$SLUG" task "T$t" "done" --branch "task/T$t"; done
  t=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$SLUG" --json 2>/dev/null | jq -r '[.tasks[] | select(.eff == "done") | "\(.id)=\(.branch)"] | join(" ")')
  [[ "$t" == "T1=task/T1 T2=task/T2 T3=task/T3 T4=task/T4 T5=task/T5 T6=task/T6" ]] || bail "T1 to T6 should be done on their branches ($M): $t"
  TPL=$P
}
use() {  # use <case>: a fresh copy of the template; P, R and CASE
  CASE=$1 P="$WORK/c/$M-$1"; mkdir -p "$WORK/c"; cp -a "$TPL" "$P" || bail "can't copy $TPL"
  R="$P$REL"
}
ready() { hw preflight "$SLUG"; [[ "$rc" == 0 ]] || bail "preflight fails ($M $CASE): $out"; }

# ---- What init does --------------------------------------------------------------------------------------------------
init() { hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" "$@"; }
passes() {  # passes <label> [init flags...]: exit 0, and the run has T7 alone, pending; the run is then removed
  local L=$1 j; shift
  init "$@"; code "$L: init passes" 0
  j="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"
  eq "$L: the run has T7 alone" "$(jq -c '[.tasks[] | [.id, .status, .deps]]' "$j" 2>&1)" '[["T7","pending",[]]]'
  find "$P/.agent/hawthorne" -maxdepth 1 \( -name 'run-*' -o -name current \) -exec rm -f {} +
}
tree() {  # every file of $P but git's object stores, with its hash
  (cd "$P" && find . -path '*/.git/objects' -prune -o -type f -print0 | sort -z | xargs -0 sha256sum) || echo "can't read $P"
}
no_run() {  # no_run: what a run would have left
  find "$P/.agent/hawthorne" -maxdepth 1 \( -name 'run-*' -o -name current \) -print 2>/dev/null
}
line() { printf '  %s T%s: branch task/T%s is not in %s%s\n' "$SLUG" "$1" "$1" "$2" "${3-$IN}"; }  # line <n> <start> [<suffix>]
refusals() { grep -E "^  $SLUG T[0-9]+: branch " <<<"$out" | sort; }
refuses() {  # refuses <label> <the refusal lines wanted> [init flags...]: exit 2, those lines and no others, nothing written
  local L=$1 want=$2 before after; shift 2
  before=$(tree); init "$@"; after=$(tree)
  code "$L: init refuses (exit 2)" 2
  eq "$L: it names the branches that aren't held, and no others" "$(refusals)" "$want"
  eq "$L: no run file or current" "$(no_run)" ""
  eq "$L: no file written" "$after" "$before"
}

# ---- Branches --------------------------------------------------------------------------------------------------------
two() {  # two <n>: task/T<n> from trunk, two commits on the same line of f<n>, a new file in the second
  g switch -q -c "task/T$1" trunk
  setl "f$1" 5 "T$1, first version"; save "feat(T$1): one"
  setl "f$1" 5 "T$1, second version"; printf 'T%s\n' "$1" > "$R/new-T$1.txt"; save "feat(T$1): two"
  g switch -q trunk
}
moved() { setl f6 28 "the base moved"; save "unrelated"; }
squash() { g merge -q --squash "$1"; g commit -q -m "squash of $1"; }
BASE="the base trunk"

# ---- R6's record -------------------------------------------------------------------------------------------------------
CJ=.agent/moab/camp/campaign.json
tip() { jq -cn --arg r "$1" --argjson s "$2" '[{repo: $r, branch: "stage-one", sha: $s}]'; }  # tip <repo label> <sha as JSON>
record() {  # record <S1's merged_at as JSON> <S1's tips> [<S2's tips>]: the campaign; S2 is tonight's stage
  mkdir -p "$P/${CJ%/*}"; rm -rf "${P:?}/$CJ"
  jq -n --argjson m "$1" --argjson t "$2" --argjson u "${3:-[]}" '
    {schema: 1, name: "camp", title: "Camp", status: "approved", budget: {days: 3}, options: {unattended_nights: 1},
     stages: [{id: "S1", title: "One", covers: [], deps: [], exit: [], status: "finished", run: "none", from: null,
               branches: [{slug: "squash-demo", branch: "stage-one"}], finished_at: 1893450000, merged_at: $m, tips: $t},
              {id: "S2", title: "Two", covers: [], deps: ["S1"], exit: [], status: (if $u == [] then "pending" else "finished" end),
               run: null, from: null, branches: [], finished_at: null, merged_at: null, tips: $u}],
     checkins: [], preflight: [], log: []}' > "$P/$CJ" || bail "can't write the campaign's record"
}
damage() {  # damage <jq filter>: a good record through the filter
  record "$MERGED" "$GOOD"; jq "$1" "$P/$CJ" > "$WORK/damaged" || bail "damage $1"; cat "$WORK/damaged" > "$P/$CJ"
}
MERGED=1893452400
T1BASE="" GOOD=""

examples() {
  local L sha other v
  # ---- R5: git alone ---------------------------------------------------------------------------------------------------
  use squash; two 1; two 2; moved; squash task/T1; g cherry-pick task/T2~1 task/T2; moved2; ready
  passes "R5 ($M): T1 squashed and T2 rebased onto the base"
  use changed; two 1; moved; g cherry-pick task/T1~1 task/T1; setl f1 5 "changed again since"; save "the same line again"; ready
  passes "R5 ($M): T1 rebased, and its lines changed again since"

  use half; two 1; two 2; moved; squash task/T2; g cherry-pick task/T1~1; ready
  refuses "R8 ($M): only the first of T1's two commits was picked; T2 was squashed" "$(line 1 "$BASE")"
  use indent
  g switch -q -c task/T1; printf '        go()\n' >> "$R/app.py"; save "feat(T1): go when a"; g switch -q trunk
  printf '    go()\n' >> "$R/app.py"; save "go always"; ready
  refuses "D-3 ($M): T1's line is in the base, outside the if" "$(line 1 "$BASE")"

  # The start: the existing ship branch, else --from, else the base.
  use start; two 1; moved; g switch -q -c stage-one; squash task/T1; g switch -q trunk; ready
  passes "R5 ($M): --from a branch T1 was squashed into" --from "$SLUG=stage-one"
  refuses "R5 ($M): T1 squashed into another branch, not the base" "$(line 1 "$BASE")"
  g branch "$SHIP" trunk
  refuses "R5 ($M): squashed into --from, but the existing ship branch lacks it" "$(line 1 "its ship branch $SHIP")" --from "$SLUG=stage-one"
  g branch -f "$SHIP" stage-one
  passes "R5 ($M): T1 squashed into the existing ship branch"
  g branch -f "$SHIP" trunk; squash task/T1; ready
  refuses "R5 ($M): squashed into the base, but the existing ship branch lacks it" "$(line 1 "its ship branch $SHIP")"

  if [[ "$M" == ws ]]; then
    use two-repos; two 1; R="$P/src/pkgb"; two 1; moved
    R="$P/src/pkga"; squash task/T1; ready
    refuses "R5 (ws): T1 is in both repos and squashed in pkga alone" "$(line 1 "$BASE" " of src/pkgb")"
    R="$P/src/pkgb"; squash task/T1; ready
    passes "R5 (ws): T1 squashed in both repos"
  fi

  # ---- R9 --------------------------------------------------------------------------------------------------------------
  use text; two 1; two 2; ready
  init; code "R9 ($M): init refuses (exit 2)" 2
  local want extra
  want="hawthorne: $SLUG has a done task whose branch isn't merged into where this run starts, so a new ship branch would lack its code:
$(line 1 "$BASE")
$(line 2 "$BASE")
Either merge the branch into the start (git merge <branch>), or start the run on a branch that holds it: hawthorne init $SLUG --from <a branch that holds it>"
  extra=$(grep -vxF -- "$want" <<<"$out")
  eq "R9 ($M): 0.8.1's text is there, whole and in order" "$(grep -xF -- "$want" <<<"$out")" "$want"
  eq "R9 ($M): and one line more" "$(grep -c . <<<"$extra")" 1
  out=$extra
  has "R9 ($M): that line is about a squash merge" '[Ss]quash'
  has "R9 ($M): whose code changed again since" 'chang'
  has "R9 ($M): and says to rename or delete the branch" '(renam.*delet|delet.*renam)'

  # ---- R6: the campaign's record ------------------------------------------------------------------------------------------
  # Stage S1 held T1, and T2, which changed T1's lines. It was squashed: the base never had T1's version.
  use record; two 1; other=$(at trunk)
  g switch -q -c task/T2 task/T1; setl f1 5 "T2 changed it"; save "feat(T2): change T1's line"
  g switch -q -c stage-one trunk; g merge -q --no-ff --no-edit task/T1; g merge -q --no-ff --no-edit task/T2
  sha=$(at stage-one); g switch -q trunk; moved; g branch before-squash; squash stage-one; g branch at-squash
  setl f5 28 "and moved again"; save "unrelated, after the squash"; g branch -D stage-one; ready
  T1BASE=$(line 1 "$BASE") GOOD=$(tip "$NAME" "\"$sha\"") L="R6 ($M)"

  record "$MERGED" "$GOOD"
  refuses "$L: without --campaign" "$T1BASE"
  passes "$L: the stage merged and its tip holds T1" --campaign camp/S2
  record "$MERGED" "$(jq -c --argjson g "$GOOD" '. + $g' <<<"$(tip "$OTHER" "\"$other\"")")"
  passes "$L: a second recorded tip holds T1" --campaign camp/S2

  record null "$GOOD"; refuses "$L: the stage isn't merged" "$T1BASE" --campaign camp/S2
  damage 'del(.stages[0].merged_at)'; refuses "$L: the stage has no merged_at" "$T1BASE" --campaign camp/S2
  record "$MERGED" "$(tip "$OTHER" "\"$sha\"")"; refuses "$L: the tip is another repo's" "$T1BASE" --campaign camp/S2
  record "$MERGED" "$(tip "$NAME" "\"$other\"")"; refuses "$L: the merged stage's tip doesn't hold T1" "$T1BASE" --campaign camp/S2
  record "$MERGED" "$(tip "$NAME" "\"$other\"")" "$GOOD"
  refuses "$L: the tip that holds T1 is a stage's that isn't merged" "$T1BASE" --campaign camp/S2
  record "$MERGED" "$(tip "$NAME" '"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"')"
  refuses "$L: the tip's sha isn't in the repo" "$T1BASE" --campaign camp/S2

  record "$MERGED" "$GOOD"
  refuses "$L: another campaign's record" "$T1BASE" --campaign other/S2
  g branch "$SHIP" trunk; passes "$L: the ship branch contains the base's tip" --campaign camp/S2
  g branch -f "$SHIP" before-squash
  refuses "$L: the ship branch was cut before the squash" "$(line 1 "its ship branch $SHIP")"$'\n'"$(line 2 "its ship branch $SHIP")" --campaign camp/S2
  g branch -f "$SHIP" at-squash
  refuses "$L: the ship branch has the squash, but not the base's tip" "$(line 1 "its ship branch $SHIP")" --campaign camp/S2
  g branch -D "$SHIP"
  passes "$L: --from a branch that contains the base's tip" --campaign camp/S2 --from "$SLUG=trunk"
  refuses "$L: --from a branch cut before the squash" "$(line 1 "--from before-squash")"$'\n'"$(line 2 "--from before-squash")" --campaign camp/S2 --from "$SLUG=before-squash"
  # With merge-base failing, the record proves nothing; T2 is still seen by merging it.
  PATH="$WORK/stub-git:$PATH" refuses "$L: git merge-base fails" "$T1BASE" --campaign camp/S2

  rm -f "${P:?}/$CJ"; refuses "$L: campaign.json is missing" "$T1BASE" --campaign camp/S2
  mkdir -p "$P/$CJ"; refuses "$L: campaign.json is a directory" "$T1BASE" --campaign camp/S2
  record "$MERGED" "$GOOD"; head -c 400 "$P/$CJ" > "$WORK/damaged"; cat "$WORK/damaged" > "$P/$CJ"
  refuses "$L: campaign.json is cut off" "$T1BASE" --campaign camp/S2
  record "$MERGED" "$GOOD"; printf '{"stages": [\n' >> "$P/$CJ"
  refuses "$L: campaign.json has a broken end after a whole record" "$T1BASE" --campaign camp/S2
  # The rest reads the file alone, whatever the mock.
  [[ "$M" == web ]] || return 0
  : > "$P/$CJ"; refuses "$L: campaign.json is empty" "$T1BASE" --campaign camp/S2
  for v in '.stages[0].tips = []' '.stages[0].tips[0].sha = ""' '.stages[0].tips[0].sha = null' '.stages = "none"' '.stages[0].tips = null' '.stages[0].tips = "none"' '.stages[0].tips = [null]' '[.]'; do
    damage "$v"; refuses "$L: campaign.json holds the wrong shape ($v)" "$T1BASE" --campaign camp/S2
  done
}
moved2() { setl f5 28 "the base moved again"; save "unrelated too"; }

# ---- [PROPERTY] R8 -----------------------------------------------------------------------------------------------------
# T1 to T6 each get a branch on a file of their own, in a random repo (the workspace) and a random state. `staged` ones
# were changed again inside a stage that was squashed: held only by the campaign's record, when the stage is merged and
# --campaign is given. At least one branch is in a state the start can't hold. No reverts (plan, Settled).
SEED=${SEED:-$RANDOM} ITER=${ITER:-6}
echo "# property seed $SEED ($ITER mixes on each mock; SEED=$SEED repeats them)"
rnd() { REPLY=$(( RANDOM % $1 )); }  # rnd <n>: REPLY, 0 to n-1 (never in a subshell, which would repeat the sequence)
HELD=(merged squashed rebased changed gone) LOST=(unmerged short indented) ALLWAYS=(merged squashed rebased changed gone staged staged unmerged short indented)
in_repo() { if [[ "$M" == ws ]]; then R="$P/src/${WHERE[$1]}"; fi; }  # in_repo <n>: R, T<n>'s repo
mix() {  # mix <i>: one property case
  local n way forced merged_at camp start rec="[]" want="" r held L from tipj
  local -A WAY=() WHERE=()
  local -a flags=() repos=(.)
  use "mix$1"; [[ "$M" == web ]] || repos=(pkga pkgb)
  rnd 6; forced=$((REPLY + 1))
  L=""
  for n in 1 2 3 4 5 6; do
    rnd "${#ALLWAYS[@]}"; way=${ALLWAYS[$REPLY]}
    if (( n == forced )); then rnd "${#LOST[@]}"; way=${LOST[$REPLY]}; fi
    rnd 2; WHERE[$n]=${repos[$((REPLY % ${#repos[@]}))]}; WAY[$n]=$way; L+=" T$n=$way"
    [[ "$M" == web ]] || L+="@${WHERE[$n]}"
  done
  for n in 1 2 3 4 5 6; do
    in_repo "$n"; way=${WAY[$n]}
    if [[ "$way" == indented ]]; then
      g switch -q -c "task/T$n" trunk; setl "f$n" 5 "        go(T$n)"; save "feat(T$n): inside"; g switch -q trunk
    else two "$n"; fi
  done
  for r in "${repos[@]}"; do
    [[ "$M" == web ]] || R="$P/src/$r"
    moved; g switch -q -c stage-one trunk
  done
  for n in 1 2 3 4 5 6; do  # the stage first: it holds its branches, and changed their lines
    in_repo "$n"; [[ "${WAY[$n]}" == staged ]] || continue
    g merge -q --no-ff --no-edit "task/T$n"; setl "f$n" 5 "the stage changed T$n's line"; save "stage: change T$n"
  done
  for r in "${repos[@]}"; do
    [[ "$M" == web ]] || R="$P/src/$r"
    tipj=$(tip "$([[ "$M" == web ]] && echo . || echo "src/$r")" "\"$(at stage-one)\""); rec=$(jq -c --argjson t "$tipj" '. + $t' <<<"$rec")
    g switch -q trunk
    if [[ -n "$("$REAL_GIT" -C "$R" rev-list trunk..stage-one)" ]]; then squash stage-one; fi
  done
  for n in 1 2 3 4 5 6; do
    in_repo "$n"
    case "${WAY[$n]}" in
      merged) g merge -q --no-ff --no-edit "task/T$n" ;;
      squashed) squash "task/T$n" ;;
      rebased) g cherry-pick "task/T$n~1" "task/T$n" ;;
      changed) g cherry-pick "task/T$n~1" "task/T$n"; setl "f$n" 5 "changed again since T$n"; save "T$n's line again" ;;
      gone) g branch -D "task/T$n" ;;
      short) g cherry-pick "task/T$n~1" ;;
      indented) setl "f$n" 5 "    go(T$n)"; save "outside" ;;
    esac
  done
  rnd 3; case "$REPLY" in 0) merged_at=null ;; *) merged_at=$MERGED ;; esac
  rnd 4; camp=1; if (( REPLY == 0 )); then camp=0; else flags+=(--campaign camp/S2); fi
  record "$merged_at" "$rec"
  rnd 3; start=$BASE from=$REPLY
  for r in "${repos[@]}"; do
    [[ "$M" == web ]] || R="$P/src/$r"
    case "$from" in 1) g branch "$SHIP" trunk ;; 2) g branch from-here trunk ;; esac
  done
  case "$from" in 1) start="its ship branch $SHIP" ;; 2) start="--from from-here"; flags+=(--from "$SLUG=from-here") ;; esac
  for n in 1 2 3 4 5 6; do
    held=0
    for way in "${HELD[@]}"; do [[ "${WAY[$n]}" != "$way" ]] || held=1; done
    if [[ "${WAY[$n]}" == staged && "$merged_at" != null ]] && (( camp )); then held=1; fi
    if (( ! held )); then
      if [[ "$M" == web ]]; then want+="$(line "$n" "$start")"$'\n'; else want+="$(line "$n" "$start" " of src/${WHERE[$n]}")"$'\n'; fi
    fi
  done
  ready
  refuses "R8 [PROPERTY] ($M, seed $SEED, mix $1:$L; merged_at $merged_at, campaign $camp, from $start)" "${want%$'\n'}" ${flags[@]+"${flags[@]}"}
  [[ -n "${KEEP:-}" ]] || rm -rf "$P"
}

for m in web ws; do
  tpl "$m"
  examples
  RANDOM=$SEED
  for (( i = 0; i < ITER; i++ )); do mix "$i"; done
done

finish
