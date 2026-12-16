#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, awk and Markdown backticks
# core-0-8-2 T2 (K-19, B-133; R4(c), R8; D-5 A): a patch id, verbatim or not, ignores line numbers, so `git cherry` and
# the exact comparison both match when the start has the branch's lines in another, identical block. `git_holds` therefore
# also wants, in test (c), one commit in <ref>..<start> whose tree stays as it is when <ref> is merged into it.
# The rest of git_holds is in tests/test-git-holds-0-8-2.sh. Each fixture is first checked with plain git: that the
# branch isn't an ancestor, that merging it into the start would change the start, and that every patch id matches.
# - Not held: the branch's step in job one of a CI file, the start's in job two; the same beside a commit that was truly
#   rebased, in either order; and neither, whichever git command fails.
# - Held: a rebase whose lines the start changed again later, with unrelated commits before, between and after the picks.
#   Not held when the new check's merge-tree fails.
# - `hawthorne init` (web mock) refuses the misplaced change: exit 2, naming it, and no file written.
# Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
bail() { echo "Bail out! $*"; exit 2; }
KW="$CORE/tests/mocks/web/kit/adapter.conf"

# ---- Asking git_holds, and a git that fails (as in tests/test-git-holds-0-8-2.sh) ---------------------------------------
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
ask() {  # ask [<subcommands that fail> <silent|late>]: $res, git_holds on $R's trunk and br
  res=$(cd "$WORK" && PATH="$WORK/stub-git:$PATH" STUB_GIT_FAIL="${1:-none}" STUB_GIT_MODE="${2:-silent}" KIT_ADAPTER="$KW" \
    bash "$WORK/ask.sh" "$CORE" "$R" trunk br 2>&1)
}

# ---- Fixtures ----------------------------------------------------------------------------------------------------------
g() { "$REAL_GIT" -C "$R" "$@" >/dev/null 2>&1 || bail "git $* in $R"; }
save() { g add -A; g commit -q -m "$1"; }  # save <subject>
setl() {  # setl <file> <n> <text>: line n of the file in $R
  awk -v n="$2" -v t="$3" 'NR == n { print t; next } 1' "$R/$1" > "$WORK/edit" || bail "setl $1"
  cat "$WORK/edit" > "$R/$1" || bail "setl $1"
}
step() {  # step <job number>: adds `- test` after that job's install step
  awk -v j="$1" '{ print } /- install/ && ++n == j { print "    - test" }' "$R/ci.yml" > "$WORK/edit" || bail "step $1"
  cat "$WORK/edit" > "$R/ci.yml" || bail "step $1"
}
code_files() {  # ci.yml, two jobs with the same steps, and two files of 30 lines, committed in $R
  local i f
  for i in 1 2; do printf 'job:\n  steps:\n    - checkout\n    - fetch\n    - install\n    - build\n    - lint\n    - upload\n\n'; done > "$R/ci.yml"
  for f in f1 f2; do for (( i = 1; i <= 30; i++ )); do printf '%s line %s\n' "$f" "$i"; done > "$R/$f"; done
  save "code"
}
new_git "$WORK/base" trunk; R="$WORK/base"; code_files
fresh() { R="$WORK/$1"; cp -a "$WORK/base" "$R" || bail "can't copy the base repo"; }
unrelated() { setl f2 "$1" "unrelated at $1"; save "unrelated"; }  # unrelated <line of f2>
ids() { "$REAL_GIT" -C "$R" log -p --format=%H "$1" | "$REAL_GIT" patch-id --verbatim | cut -d' ' -f1 | sort -u; }
tree_kept() {  # tree_kept <commit> <ref>: merging the ref into the commit would leave its tree as it is
  local t; t=$("$REAL_GIT" -C "$R" merge-tree --write-tree "$1" "$2" 2>/dev/null) || return 1
  [[ "$t" == "$("$REAL_GIT" -C "$R" rev-parse "$1^{tree}")" ]]
}
fixture() {  # fixture <name> <ref> <0|1: does some commit of the start keep its tree>: only (c) could match, and its patch ids do
  local c s list some=0 missing
  "$REAL_GIT" -C "$R" merge-base --is-ancestor "$2" trunk && bail "$1: the branch is an ancestor"
  tree_kept trunk "$2" && bail "$1: test (b) sees it"
  c=$("$REAL_GIT" -C "$R" cherry trunk "$2") || bail "$1: git cherry"
  [[ -n "$c" && "$c" != *+\ * ]] || bail "$1: git cherry should mark every commit '-': $c"
  missing=$(comm -23 <(ids "trunk..$2") <(ids "$2..trunk"))
  [[ -n "$(ids "trunk..$2")" && -z "$missing" ]] || bail "$1: every exact patch should be the start's too"
  list=$("$REAL_GIT" -C "$R" rev-list "$2..trunk") || bail "$1: git rev-list"
  for s in $list; do if tree_kept "$s" "$2"; then some=1; fi; done
  [[ "$some" == "$3" ]] || bail "$1: a commit of the start that already holds the branch: $some, wanted $3"
}

# ---- Not held: the right lines in the wrong place --------------------------------------------------------------------------
fresh other-block; g switch -q -c br; step 1; save "feat: test in job one"
g switch -q trunk; unrelated 9; step 2; save "test in job two"; unrelated 20
fixture other-block br 0
ask; eq "D-5: the same step, in job one on the branch and in job two on the start" "$res" "not held"

fresh beside; g switch -q -c br; setl f1 5 "truly rebased"; save "feat: f1"; step 1; save "feat: test in job one"
g switch -q trunk; unrelated 9; g cherry-pick br~1; step 2; save "test in job two"; unrelated 20
fixture beside br 0
ask; eq "D-5: the first of two commits rebased, the second only in the other block" "$res" "not held"

fresh beside2; g switch -q -c br; step 1; save "feat: test in job one"; setl f1 5 "truly rebased"; save "feat: f1"
g switch -q trunk; unrelated 9; step 2; save "test in job two"; g cherry-pick br; unrelated 20
fixture beside2 br 0
ask; eq "D-5: the second of two commits rebased, the first only in the other block" "$res" "not held"

# ---- Held: a real rebase, its lines changed again since --------------------------------------------------------------------
fresh rebase; g switch -q -c br; step 1; save "feat: test in job one"; setl f1 5 "the branch's line"; save "feat: f1"
g switch -q trunk; unrelated 9; g cherry-pick br~1; unrelated 14; g cherry-pick br; g branch picked
setl f1 5 "changed again since"; save "the same line again"; fixture rebase br 1
ask; eq "R4(c): a rebase whose lines the start changed again later" "$res" held
unrelated 20; unrelated 25; fixture rebase br 1
ask; eq "R4(c): the same, with unrelated commits between and after the picked ones" "$res" held

# ---- Git failing -------------------------------------------------------------------------------------------------------------
for mode in silent late; do
  ask merge-tree "$mode"; eq "D-5: merge-tree fails ($mode): the rebase isn't held" "$res" "not held"
done
for name in other-block beside; do
  R="$WORK/$name"; wrong=""
  for c in merge-base merge-tree rev-list cherry patch-id rev-parse log show "merge-tree rev-parse" "rev-list log" ALL; do
    for mode in silent late; do
      ask "$c" "$mode"; [[ "$res" == "not held" ]] || wrong+="[$c, $mode: $res] "
    done
  done
  eq "D-5 ($name): not held whichever git command fails" "$wrong" ""
done

# ---- hawthorne init, web mock --------------------------------------------------------------------------------------------------
SLUG=place-demo
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nNaming.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
kit() {  # kit <bin> <args...>: a core command in $R; output in $out, exit in $rc
  local b=$1; shift
  out=$(cd "$R" && KIT_ADAPTER="$KW" HAWTHORNE_NOW=1893456000 "$CORE/bin/$b" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s %s\n%s\nexit %s\n' "$b" "$*" "$out" "$rc"; fi
  return 0
}
need() { kit "$@"; [[ "$rc" == 0 ]] || bail "$*: $out"; }
tree() {  # every file but git's object store, with its hash
  (cd "$R" && find . -path ./.git/objects -prune -o -type f -print0 | sort -z | xargs -0 sha256sum) || echo "can't read $R"
}
fresh init; mkdir -p "$R/.kit" "$R/docs/specs/$SLUG"
printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"; printf '.agent/\n' > "$R/.git/info/exclude"
printf '# %s\n\nSomething small.\n' "$SLUG" > "$R/docs/specs/$SLUG/requirements.md"
{ printf '# Plan\n\n## Tasks\n### T1\n- goal: part one\n- verify: `true`\n### T2\n- goal: part two\n- verify: `true`\n### T3\n- goal: part three\n- verify: `true`\n'
  printf '\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
  printf '| T1 | S | - | - | part one |\n| T2 | S | - | - | part two |\n| T3 | S | - | - | part three |\n'
} > "$R/docs/specs/$SLUG/plan.md"
save "kit and spec"
# T1 landed in the other block only. T2 was truly rebased, and its line changed again since: it isn't named.
g switch -q -c task/T1; step 1; save "feat(T1): test in job one"
g switch -q -c task/T2 trunk; setl f1 5 "T2's line"; save "feat(T2): f1"
g switch -q trunk; unrelated 9; step 2; save "test in job two"; g cherry-pick task/T2; setl f1 5 "changed again since"; save "the same line again"
fixture "init, T1" task/T1 0; fixture "init, T2" task/T2 1
need kit-status init "$SLUG"; need kit-status sync "$SLUG"; need kit-status set "$SLUG" phase approved
for t in T1 T2; do need kit-status set "$SLUG" task "$t" start; need kit-status set "$SLUG" task "$t" "done" --branch "task/$t"; done
need hawthorne preflight "$SLUG"
before=$(tree); kit hawthorne init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; after=$(tree)
code "D-5 (init): a done task whose step landed in the other job: init refuses (exit 2)" 2
eq "D-5 (init): it names T1, and not T2, which was rebased" "$(grep -E "^  $SLUG T[0-9]+: branch " <<<"$out")" "  $SLUG T1: branch task/T1 is not in the base trunk"
eq "D-5 (init): no file written" "$after" "$before"

finish
