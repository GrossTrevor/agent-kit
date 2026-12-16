#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and awk
# core-0-8-2 T2 (K-19, B-133; R4, R7, R8; D-3 A): `git_holds <repo> <start> <ref>` in lib/common.sh returns 0 when
# <start> holds everything <ref> has, by one of three tests: (a) <ref> is an ancestor; (b) merging <ref> into <start>
# would leave its tree as it is; (c) no merge commits in <start>..<ref>, `git cherry` lists at least one commit and marks
# none `+`, and every one's exact patch (`git patch-id --verbatim`) is that of a commit the start has. A git failure
# makes its test false. Calling unmerged work merged is the dangerous error, so most cases here are "not held".
# The function runs in a child bash with the bins' options; a missing function is neither held nor not held.
# Each fixture is first checked with plain git to be one that only the named test can see.
# - Held: an ancestor, a squash of several commits, a rebase, a cherry-pick, each also after later unrelated commits; a
#   squash of a branch that holds a merge commit (b alone); a rebase whose lines changed again since (c alone); the ref
#   and the start given as a name, a full ref or a sha.
# - Not held: unmerged work; one commit of two picked; a merge commit that resolved a conflict, or added a file, whose
#   other commits were all picked; the same line inside and outside an `if` (D-3); the same patch but for the file mode,
#   white space in the file's name or the last newline; a binary file; missing refs; an unrelated history; no repo.
# - Git failing, through a PATH stub that fails silently or after its output: the one test that sees the branch is
#   false; and no failure of any git command turns a "not held" into "held".
# - Nothing but loose objects changes in the repo.
# - [PROPERTY] R8: generated branches, integrated whole (held) or with one commit left out or altered (not held).
#   SEED=<n> repeats a run, ITER=<n> sets the count.
# - R7, on both mocks' adapters with a campaign.json set up by hand: `moab status` marks a squashed stage merged without
#   --merged, only when every repo's tip is held; --merged still works, also on a stage seen as merged.
# Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-16T09:00:00Z MOAB_NOW=1797411600  # 2026-12-16T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
bail() { echo "Bail out! $*"; exit 2; }
KW="$CORE/tests/mocks/web/kit/adapter.conf" KSP="$CORE/tests/mocks/workspace/kit/adapter.conf"

# ---- Asking git_holds, and a git that fails ------------------------------------------------------------------------
cat > "$WORK/ask.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
core=$1; shift
. "$core/lib/adapter.sh" && . "$core/lib/common.sh" || { echo "can't load the core"; exit 0; }
declare -F git_holds >/dev/null || { echo "git_holds isn't defined in lib/common.sh"; exit 0; }
if git_holds "$@" >/dev/null 2>&1; then echo held; else echo "not held"; fi
EOF
REAL_GIT=$(command -v git) || bail "no git"
export REAL_GIT
mkdir -p "$WORK/stub-git"
# STUB_GIT_FAIL: the subcommands that fail ("ALL" for every one). STUB_GIT_MODE: silent, or late (its whole output, then 128).
cat > "$WORK/stub-git/git" <<'EOF'
#!/usr/bin/env bash
sub=""; skip=0
for a in "$@"; do
  if (( skip )); then skip=0; continue; fi
  case "$a" in -C|-c|--git-dir|--work-tree) skip=1 ;; -*) ;; *) sub=$a; break ;; esac
done
case " ${STUB_GIT_FAIL:-} " in
  *" $sub "*|*" ALL "*) if [[ "${STUB_GIT_MODE:-silent}" == late ]]; then "$REAL_GIT" "$@"; fi; exit 128 ;;
esac
exec "$REAL_GIT" "$@"
EOF
chmod +x "$WORK/stub-git/git"
ask() { res=$(cd "$WORK" && KIT_ADAPTER="$KW" bash "$WORK/ask.sh" "$CORE" "$@" 2>&1); }  # ask <repo> <start> <ref>: $res
ask_failing() {  # ask_failing <subcommands> <silent|late> <repo> <start> <ref>
  local f=$1 m=$2; shift 2
  res=$(cd "$WORK" && PATH="$WORK/stub-git:$PATH" STUB_GIT_FAIL="$f" STUB_GIT_MODE="$m" KIT_ADAPTER="$KW" bash "$WORK/ask.sh" "$CORE" "$@" 2>&1)
}
held() { ask "$2" "$3" "$4"; eq "$1" "$res" held; }          # held <label> <repo> <start> <ref>
nothold() { ask "$2" "$3" "$4"; eq "$1" "$res" "not held"; }  # nothold <label> <repo> <start> <ref>

# ---- Fixtures: one scratch repo each, on trunk, the branch `br` --------------------------------------------------------
REPOS="$WORK/my repos"  # a space in the path
mkdir -p "$REPOS"
g() { "$REAL_GIT" -C "$R" "$@" >/dev/null 2>&1 || bail "git $* in $R"; }
save() { g add -A; g commit -q -m "$1"; }                    # save <subject>
setl() {  # setl <file> <n> <text>: line n of the file in $R
  awk -v n="$2" -v t="$3" 'NR == n { print t; next } 1' "$R/$1" > "$WORK/setl" || bail "setl $1"
  cat "$WORK/setl" > "$R/$1" || bail "setl $1"
}
lines() { local i; for (( i = 1; i <= 30; i++ )); do printf '%s line %s\n' "$1" "$i"; done; }
new_git "$REPOS/base" trunk; R="$REPOS/base"
for n in 1 2 3 4; do lines "file$n" > "$R/f$n"; done
save "files"
fresh() { R="$REPOS/$1"; cp -a "$REPOS/base" "$R" || bail "can't copy the base repo"; }
two() {  # br: two commits on the same lines of f1, and a new file in the second
  g switch -q -c br
  setl f1 5 "first version"; save "feat: one"
  setl f1 5 "second version"; printf 'new\n' > "$R/new.txt"; save "feat: two"
  g switch -q trunk
}
later() { setl f3 20 "later, unrelated"; save "unrelated"; printf 'more\n' > "$R/more.txt"; save "unrelated too"; }
squash() { g merge -q --squash br; g commit -q -m "squash of br"; }
pick() { g cherry-pick "$@"; }

# What each test says, with plain git, so that a fixture is proved to be what its label claims.
is_a() { "$REAL_GIT" -C "$R" merge-base --is-ancestor br trunk 2>/dev/null; }
is_b() {
  local t; t=$("$REAL_GIT" -C "$R" merge-tree --write-tree trunk br 2>/dev/null) || return 1
  [[ "$t" == "$("$REAL_GIT" -C "$R" rev-parse 'trunk^{tree}')" ]]
}
is_cherry() {  # `git cherry` lists commits and marks none "+"
  local c; c=$("$REAL_GIT" -C "$R" cherry trunk br 2>/dev/null) || return 1
  [[ -n "$c" && "$c" != *+\ * ]]
}
fixture() {  # fixture <name> <a|-> <b|-> <cherry|->: which of them hold
  local got=""
  if is_a; then got+=a; else got+=-; fi
  if is_b; then got+=" b"; else got+=" -"; fi
  if is_cherry; then got+=" cherry"; else got+=" -"; fi
  [[ "$got" == "$2 $3 $4" ]] || bail "the fixture $1 should be '$2 $3 $4' to plain git, and is '$got'"
}

# ---- Held ------------------------------------------------------------------------------------------------------------
fresh ancestor; two; g merge -q --no-ff --no-edit br; fixture ancestor a b -
held "R4(a): an ancestor" "$R" trunk br
later; held "R4(a): an ancestor, after later unrelated commits" "$R" trunk br
fresh same; g branch br
held "R4(a): a branch at the start itself" "$R" trunk br

fresh squash; two; setl f4 2 "the base moved"; save "base moved"; squash; fixture squash - b -
held "R4(b): a squash of several commits" "$R" trunk br
later; held "R4(b): a squash, after later unrelated commits" "$R" trunk br
sha=$("$REAL_GIT" -C "$R" rev-parse br)
held "R4: the ref as a full ref" "$R" trunk refs/heads/br
held "R4: the ref as a sha, as Moab's recorded tips are" "$R" refs/heads/trunk "$sha"
g update-ref refs/remotes/origin/trunk trunk
held "R4: the start as origin/<base>, as base_ref may give it" "$R" origin/trunk refs/heads/br

fresh rebase; two; setl f4 2 "the base moved"; save "base moved"; pick br~1 br; fixture rebase - b cherry
held "R4: a rebase" "$R" trunk br
later; held "R4: a rebase, after later unrelated commits" "$R" trunk br

fresh one-pick; g switch -q -c br; setl f1 5 "only version"; save "feat: one"; g switch -q trunk
setl f4 2 "the base moved"; save "base moved"; pick br; fixture one-pick - b cherry
held "R4: a cherry-pick" "$R" trunk br
later; held "R4: a cherry-pick, after later unrelated commits" "$R" trunk br

# A branch holding a merge commit, as a stage branch does: (c) never applies, (b) still sees the squash.
fresh squash-merges; g switch -q -c side; setl f2 5 "side work"; save "feat: side"
g switch -q trunk; two; g switch -q br; g merge -q --no-ff --no-edit side; g switch -q trunk
setl f4 2 "the base moved"; save "base moved"; squash; fixture squash-merges - b -
held "R4(b): a squash of a branch that holds a merge commit" "$R" trunk br

fresh rebase-changed; two; setl f4 2 "the base moved"; save "base moved"; pick br~1 br
setl f1 5 "changed again since"; save "changes the same line"; fixture rebase-changed - - cherry
held "R4(c): a rebase whose lines the start changed again later" "$R" trunk br
later; held "R4(c): the same, after later unrelated commits" "$R" trunk br
C_ONLY=$R B_ONLY="$REPOS/squash"

# ---- Not held --------------------------------------------------------------------------------------------------------
NOT=()  # the fixtures the failing-git matrix runs over
fresh unmerged; two; later; fixture unmerged - - -
nothold "R4: unmerged work" "$R" trunk br; NOT+=("$R")
nothold "R4: unmerged work, the ref as a full ref" "$R" trunk refs/heads/br

fresh half; g switch -q -c br; setl f1 5 "one"; save "feat: one"; setl f2 5 "two"; save "feat: two"; g switch -q trunk
setl f4 2 "the base moved"; save "base moved"; pick br~1; fixture half - - -
nothold "R4: the first of two commits was picked" "$R" trunk br; NOT+=("$R")
fresh half2; g switch -q -c br; setl f1 5 "one"; save "feat: one"; setl f2 5 "two"; save "feat: two"; g switch -q trunk
setl f4 2 "the base moved"; save "base moved"; pick br; fixture half2 - - -
nothold "R4: the second of two commits was picked" "$R" trunk br

# br merged a side branch and resolved a conflict on line 5. The start has both commits' patches, from two branches of
# its own, and another resolution. `git cherry` leaves the merge commit out and marks both others "-".
fresh conflict; g switch -q -c side; setl f1 5 "side's"; save "feat: side"
g switch -q -c br trunk; setl f1 5 "br's"; save "feat: br"
"$REAL_GIT" -C "$R" merge -q --no-ff --no-edit side >/dev/null 2>&1 && bail "the merge should conflict"
lines file1 > "$R/f1"; setl f1 5 "br's resolution"; save "merge side"
g switch -q trunk; setl f4 2 "the base moved"; save "base moved"
g switch -q -c other-side; pick side; g switch -q trunk; pick br~1
"$REAL_GIT" -C "$R" merge -q --no-ff --no-edit other-side >/dev/null 2>&1 && bail "the start's merge should conflict"
lines file1 > "$R/f1"; setl f1 5 "the start's resolution"; save "merge other-side"
fixture conflict - - cherry
nothold "R4(c): a branch whose merge commit resolved a conflict the start resolved otherwise" "$R" trunk br; NOT+=("$R")

fresh glue; g switch -q -c side; setl f2 5 "side work"; save "feat: side"
g switch -q -c br trunk; setl f1 5 "br work"; save "feat: br"
g merge -q --no-ff --no-commit side; printf 'only in the merge commit\n' > "$R/glue.txt"; save "merge side, with glue"
g switch -q trunk; setl f4 2 "the base moved"; save "base moved"; pick side br~1; fixture glue - - cherry
nothold "R4(c): a branch whose merge commit added a file the start lacks" "$R" trunk br; NOT+=("$R")

py() { printf 'def main(a):\n    prepare()\n    if a:\n        check()\n%sgo()\n' "$1" > "$R/app.py"; }  # py <indent of go()>
fresh indent; printf 'def main(a):\n    prepare()\n    if a:\n        check()\n' > "$R/app.py"; save "app"
g switch -q -c br; py "        "; save "feat: go when a"; g switch -q trunk; py "    "; save "go always"
fixture indent - - cherry
nothold "D-3: the same added line, inside the if on the branch and outside it on the start" "$R" trunk br; NOT+=("$R")
INDENT=$R
# The same, beside a commit the start holds exactly.
fresh indent2; printf 'def main(a):\n    prepare()\n    if a:\n        check()\n' > "$R/app.py"; save "app"
g switch -q -c br; setl f1 5 "exact"; save "feat: exact"; py "        "; save "feat: go when a"; g switch -q trunk
setl f4 2 "the base moved"; save "base moved"; pick br~1; py "    "; save "go always"
fixture indent2 - - cherry
nothold "D-3: one commit held exactly, the other only but for its indentation" "$R" trunk br

fresh mode; g switch -q -c br; setl f1 5 "edited"; chmod +x "$R/f1"; save "feat: edit, and make it executable"
g switch -q trunk; setl f1 5 "edited"; save "the edit alone"
nothold "R8: the start has the edit but not the file's new mode" "$R" trunk br
fresh name; g switch -q -c br; printf 'same\n' > "$R/one two.txt"; save "feat: one two"; g switch -q trunk
printf 'same\n' > "$R/onetwo.txt"; save "onetwo"; fixture name - - cherry
nothold "D-3: the same new file but for white space in its name" "$R" trunk br
fresh newline; g switch -q -c br; printf 'same' > "$R/n.txt"; save "feat: n"; g switch -q trunk
printf 'same\n' > "$R/n.txt"; save "n"; fixture newline - - cherry
nothold "D-3: the same new file but for its last newline" "$R" trunk br
fresh binary; printf 'a\0b' > "$R/bin"; save "bin"; g switch -q -c br; printf 'a\0c' > "$R/bin"; save "feat: bin"
g switch -q trunk; printf 'a\0d' > "$R/bin"; save "bin, otherwise"
nothold "R8: a binary file changed otherwise on the start" "$R" trunk br

fresh refs; two; later
nothold "R4: a branch that doesn't exist" "$R" trunk refs/heads/gone
nothold "R4: a start that doesn't exist" "$R" gone br
nothold "R4: an empty ref" "$R" trunk ""
nothold "R4: an empty start" "$R" "" br
nothold "R4: a directory that isn't a repo" "$WORK/bin" trunk br
nothold "R4: a repo that doesn't exist" "$REPOS/gone" trunk br
fresh unrelated; g switch -q --orphan br; printf 'alone\n' > "$R/alone.txt"; save "another history"; g switch -q trunk
nothold "R4: an unrelated history" "$R" trunk br; NOT+=("$R")

# A user's colour setting mustn't empty the patch ids: none to compare isn't "all of them are held".
res=$(cd "$WORK" && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=color.ui GIT_CONFIG_VALUE_0=always KIT_ADAPTER="$KW" bash "$WORK/ask.sh" "$CORE" "$INDENT" trunk br 2>&1)
eq "D-3: the indentation case with color.ui=always" "$res" "not held"

# ---- Git failing -----------------------------------------------------------------------------------------------------
ask_failing "none" silent "$B_ONLY" trunk br; eq "control: the stub that fails nothing, a squash" "$res" held
ask_failing "none" silent "$C_ONLY" trunk br; eq "control: the stub that fails nothing, a rebase (c)" "$res" held
for mode in silent late; do
  # An ancestor has no commits of its own, so with (a) and (b) failing, (c) has none to list.
  ask_failing "merge-base merge-tree" "$mode" "$REPOS/ancestor" trunk br
  eq "R4: (a) and (b) fail ($mode): an ancestor isn't held, (c) having no commit to list" "$res" "not held"
  ask_failing "merge-tree" "$mode" "$B_ONLY" trunk br
  eq "R4(b): merge-tree fails ($mode): a squash isn't held" "$res" "not held"
  for c in rev-list cherry patch-id "log show diff-tree diff format-patch"; do
    ask_failing "$c" "$mode" "$C_ONLY" trunk br
    eq "R4(c): $c fails ($mode): a rebase only (c) can see isn't held" "$res" "not held"
  done
done
for R in "${NOT[@]}"; do
  wrong=""
  for c in merge-base merge-tree rev-list cherry patch-id rev-parse log show diff-tree "merge-tree rev-parse" "rev-list cherry" ALL; do
    for mode in silent late; do
      ask_failing "$c" "$mode" "$R" trunk br
      [[ "$res" == "not held" ]] || wrong+="[$c, $mode: $res] "
    done
  done
  eq "R4: ${R##*/}: not held whichever git command fails" "$wrong" ""
done

# ---- Nothing in the repo changes but loose objects ---------------------------------------------------------------------
state() {  # every file of $1 but its object store, with its hash, mode and time
  (cd "$1" && find . -path ./.git/objects -prune -o -type f -print0 | sort -z | xargs -0 sh -c 'sha256sum "$@"; stat -c "%n %a %Y" "$@"' _) || echo "can't read $1"
}
for f in squash rebase-changed unmerged conflict; do
  R="$REPOS/$f"; printf 'untracked\n' > "$R/untracked.txt"; setl f2 9 "uncommitted"; setl f3 9 "staged"; g add f3
  before=$(state "$R"); ask "$R" trunk br; after=$(state "$R")
  case "$res" in held|"not held") eq "R4 ($f): no ref, index or work-tree file changes" "$after" "$before" ;; *) out=$res; bad "R4 ($f): no ref, index or work-tree file changes" ;; esac
done

# ---- [PROPERTY] R8 -----------------------------------------------------------------------------------------------------
# A branch of one to three commits (an edit, an edit with a mode change, an indented line, a new file), on one file or on
# one each. `whole` ways bring all of it to trunk: held. `short` ways leave one commit out or bring it altered: not held.
# Unrelated commits come before and after; for a rebase and the short ways, the same lines may change again later. No
# reverts (plan, Settled); every text is unique, so no two patches are alike by accident.
SEED=${SEED:-$RANDOM} ITER=${ITER:-60} TOKEN=0
echo "# property seed $SEED ($ITER branches; SEED=$SEED repeats it)"
RANDOM=$SEED
rnd() { REPLY=$(( RANDOM % $1 )); }  # rnd <n>: REPLY, 0 to n-1 (never in a subshell, which would repeat the sequence)
tok() { TOKEN=$((TOKEN + 1)); }
noise() { local f; rnd 4; f=f$((REPLY + 1)); rnd 3; tok; setl "$f" $((24 + REPLY)) "noise $TOKEN"; save "noise"; }
work() {  # work <n> <file>: the branch's nth commit
  rnd 4; tok; KIND=$REPLY
  case "$KIND" in
    0) setl "$2" $((5 + $1)) "work $TOKEN" ;;
    1) setl "$2" $((5 + $1)) "work $TOKEN"; chmod +x "$R/$2" ;;
    2) setl "$2" $((5 + $1)) "        work($TOKEN)" ;;
    3) printf '    new %s\n' "$TOKEN" > "$R/new-$TOKEN.txt" ;;
  esac
  save "feat: $1"; DESC+=" kind$KIND:$2"
}
alter() {  # the last picked commit, amended to another: white space changed, or the content changed
  local f; f=$("$REAL_GIT" -C "$R" diff-tree --no-commit-id --name-only -r HEAD | head -n 1)
  rnd 2
  if (( REPLY )); then sed 's/^        work(/    work(/; s/^    new /  new /; s/^work /  work /' "$R/$f" > "$WORK/alt"; DESC+=" white-space"
  else sed 's/work(\([0-9]*\))/work(\1, x)/; s/new \([0-9]*\)$/new \1 x/; s/work \([0-9]*\)$/work \1 x/' "$R/$f" > "$WORK/alt"; DESC+=" content"; fi
  cmp -s "$WORK/alt" "$R/$f" && bail "alter changed nothing ($DESC)"
  cat "$WORK/alt" > "$R/$f"; g add -A; g commit -q --amend --no-edit
}
again() {  # the start changes every line the branch may have touched, half the time
  local n; rnd 2; (( REPLY )) || return 0
  DESC+=" changed-again"
  for n in 5 6 7; do tok; setl f1 "$n" "again $TOKEN"; done; save "the same lines again"
}
WAYS=(merge squash squash-merges rebase pick-one-by-one unmerged short-pick short-squash altered)
declare -A SEEN=()
wrong="" count=0
for (( i = 0; i < ITER; i++ )); do
  way=${WAYS[$(( i % ${#WAYS[@]} ))]}; DESC="$i $way:"; SEEN[$way]=1
  fresh "p$i"; mapfile -t old < <("$REAL_GIT" -C "$R" rev-parse trunk)
  rnd 3; k=$((REPLY + 1)); rnd 2; spread=$REPLY
  [[ "$way" != short-* || "$k" != 1 ]] || k=2
  g switch -q -c br
  for (( n = 0; n < k; n++ )); do if (( spread )); then work "$n" "f$((n + 1))"; else work "$n" f1; fi; done
  mapfile -t commits < <("$REAL_GIT" -C "$R" rev-list --reverse "${old[0]}..br")
  (( ${#commits[@]} == k )) || bail "the branch should have $k commits ($DESC)"
  g switch -q trunk; noise
  if [[ "$way" == squash-merges ]]; then g switch -q br; g merge -q --no-ff --no-edit trunk; g switch -q trunk; noise; fi
  want=held
  case "$way" in
    merge) g merge -q --no-ff --no-edit br; again ;;
    squash|squash-merges) squash ;;
    rebase) pick "${commits[@]}"; again ;;
    pick-one-by-one) for c in "${commits[@]}"; do pick "$c"; noise; done; again ;;
    unmerged) want="not held"; noise; again ;;
    short-pick|short-squash)  # on one file, only the last commit can go without a conflict
      want="not held"; drop=$((k - 1))
      if (( spread )); then rnd "$k"; drop=$REPLY; fi
      DESC+=" without $drop"
      for (( n = 0; n < k; n++ )); do (( n == drop )) || pick "${commits[$n]}"; done
      if [[ "$way" == short-squash ]]; then g reset -q --soft "HEAD~$((k - 1))"; g commit -q -m "a squash, one commit short"; fi
      again ;;
    altered) want="not held"; pick "${commits[@]}"; alter; again ;;
  esac
  rnd 3; more=$REPLY
  for (( n = 0; n < more; n++ )); do noise; done
  ask "$R" trunk br; count=$((count + 1))
  [[ "$res" == "$want" ]] || wrong+="[$DESC: $res, wanted $want] "
  [[ -n "${KEEP:-}" ]] || rm -rf "$R"
done
eq "R8 [PROPERTY] (seed $SEED): $ITER branches, held only when the start has every commit's work" "$wrong" ""
eq "R8 [PROPERTY]: every branch was asked about" "$count" "$ITER"
(( ITER < ${#WAYS[@]} )) || eq "R8 [PROPERTY]: every way to integrate was generated" "${#SEEN[@]}" "${#WAYS[@]}"

# ---- R7: Moab's merge detection ----------------------------------------------------------------------------------------
C=camp
campaign_md() {  # campaign_md <file> <verify command>: two stages, as /moab plan would leave it
  cat > "$1" <<EOF
# Campaign: Squash demo

## Goal
The demo is done, in two nights.

## Definition of done
- $2 passes on the base with alpha merged.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 3
- Hours a night: 2
- USD a night: 3
- USD total: 10

## Stages

### S1: Groundwork
- Covers: alpha: T1
- Depends on: none
- Exit criteria:
  - T1 is done

### S2: The rest
- Covers: alpha: T2
- Depends on: S1
- Exit criteria:
  - T2 is done

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the review.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
}
mb() {  # mb <args...>: moab in $P with $A; output in $out, exit in $rc
  out=$(cd "$P" && KIT_ADAPTER="$A" "$CORE/bin/moab" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ moab %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
field() { jq -r "$1" "$P/.agent/moab/$C/campaign.json" 2>&1; }
camp() {  # camp <mock> <case>: P, A; a fresh kit root with a campaign whose stages are pending
  P="$REPOS/m-$1-$2"
  if [[ "$1" == web ]]; then
    A=$KW; cp -a "$REPOS/base" "$P"; mkdir -p "$P/.kit" "$P/docs/specs/$C"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf '.agent/\n' > "$P/.git/info/exclude"
    campaign_md "$P/docs/specs/$C/campaign.md" "mock-verify fast"
    R=$P; save "kit and campaign"
  else
    A=$KSP; mkdir -p "$P/.wskit" "$P/src" "$P/specs/$C"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    cp -a "$REPOS/base" "$P/src/pkga"; cp -a "$REPOS/base" "$P/src/pkgb"
    campaign_md "$P/specs/$C/campaign.md" "ws-verify quick"
  fi
  mb init "$C"; [[ "$rc" == 0 ]] || bail "moab init ($1 $2): $out"
}
finished() {  # finished <repo label>...: S1 finished an hour ago, with the tip of `br` recorded in each of those repos
  local tips='[]' r sha d
  for r in "$@"; do
    d=$P; [[ "$r" == . ]] || d="$P/$r"
    sha=$("$REAL_GIT" -C "$d" rev-parse --verify -q refs/heads/br) || bail "no br in $d"
    tips=$(jq -c --arg r "$r" --arg s "$sha" '. + [{repo: $r, branch: "br", sha: $s}]' <<<"$tips")
  done
  jq --argjson t "$tips" --argjson n "$MOAB_NOW" '.stages[0] |= (.status = "finished" | .run = "none" | .branches = [{slug: "alpha", branch: "br"}]
      | .started_at = ($n - 7200) | .finished_at = ($n - 3600) | .tips = $t
      | .outcome = {stop_reason: "all-done", total: 1, done: 1, parked: 0, decisions: [], spent_usd: 0, used_seconds: 60, report: "none.md"})' \
    "$P/.agent/moab/$C/campaign.json" > "$WORK/campaign.json" || bail "can't finish S1 ($P)"
  cat "$WORK/campaign.json" > "$P/.agent/moab/$C/campaign.json" || bail "can't finish S1 ($P)"
}
status() { mb status "$C"; code "$1: moab status exits 0" 0; }
record() {  # record <label>: the check-in's verdict with --merged S1
  mb checkin "$C" --record --verdict on-track --why "a synthetic morning" --merged S1
  code "$1: --merged S1 is accepted" 0
  eq "$1: and S1 is merged" "$(field '.stages[0].merged_at')" "$MOAB_NOW"
}

camp web unmerged; two; later; finished .; status "R7 (web)"
eq "R7 (web): an unmerged stage stays unmerged" "$(field '.stages[0].merged_at')" null
camp web squash; two; later; squash; finished .; g branch -D br; status "R7 (web)"
eq "R7 (web): a squashed stage is merged without --merged, its branch deleted" "$(field '.stages[0].merged_at')" "$MOAB_NOW"
eq "R7 (web): the stage that hasn't finished isn't" "$(field '.stages[1].merged_at')" null
record "R7 (web): a stage already seen as merged"
camp web rebase; two; later; pick br~1 br; setl f1 5 "changed again since"; save "the same line again"; finished .; status "R7 (web)"
eq "R7 (web): a rebased stage whose lines changed since is merged" "$(field '.stages[0].merged_at')" "$MOAB_NOW"
camp web missed; two; later; squash; setl f1 5 "changed again since"; save "the same line again"; finished .; status "R7 (web)"
eq "R7 (web): a squashed stage whose lines changed since isn't seen" "$(field '.stages[0].merged_at')" null
record "R7 (web): a stage Moab can't see"
camp web git-fails; two; later; squash; finished .
PATH="$WORK/stub-git:$PATH" STUB_GIT_FAIL=merge-tree mb status "$C"
eq "R7 (web): with merge-tree failing, a squashed stage stays unmerged" "$(field '.stages[0].merged_at')" null

camp workspace both
for r in pkga pkgb; do R="$P/src/$r"; two; later; done
finished src/pkga src/pkgb; status "R7 (workspace)"
eq "R7 (workspace): no repo has the stage" "$(field '.stages[0].merged_at')" null
R="$P/src/pkga"; squash; status "R7 (workspace)"
eq "R7 (workspace): squashed in pkga, not in pkgb: not merged" "$(field '.stages[0].merged_at')" null
R="$P/src/pkgb"; pick br~1; status "R7 (workspace)"
eq "R7 (workspace): squashed in pkga, half picked in pkgb: not merged" "$(field '.stages[0].merged_at')" null
pick br; status "R7 (workspace)"
eq "R7 (workspace): squashed in pkga and rebased in pkgb: merged" "$(field '.stages[0].merged_at')" "$MOAB_NOW"

finish
