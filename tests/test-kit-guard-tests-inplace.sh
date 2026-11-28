#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters
# core-pipeline-places T3 (R7, R25): the HEAD-lock probe. An implementer working in the main checkout (no worktree
# anywhere) is refused an edit of a test committed at HEAD exactly as one in a worktree is, and the protected-test and
# base-branch rules hold there unchanged. hooks/kit-guard-tests.sh is fed Edit payloads, as Claude Code sends them.
# On scratch copies of both mocks (the workspace mock: a scratch workspace with a repo under src/), design §1's cases:
# - the base (trunk, named in BASE_BRANCH; never a branch named main) has tests/old.test.js; the branch <prefix>x
#   (BRANCH_PREFIX from the kit) adds tests/new.test.js, the test-writer's commit, and is checked out in place;
# - with cwd the main checkout and no worktree anywhere:
#   - an Edit of tests/new.test.js with agent_type the kit's AGENT_IMPLEMENTER: exit 2, "committed by the test-writer";
#   - the same Edit with no agent_type: allowed (the test-writer's own follow-up);
#   - an Edit of tests/old.test.js by either: exit 2, naming the base;
#   - an uncommitted new tests/third.test.js by the implementer: allowed;
# - the same cases from a `git worktree add` copy give the same exits and byte-for-byte the same stderr;
# - .agent/allow-test-edits in the main checkout allows them in both places, as today, and they block again once it's
#   gone. In the workspace that is the workspace root's file (kc_main is the root there); the repo's own file allows
#   the in-place cases.
# Synthetic data only; every tree is built under $WORK. Needs no git history of this repo. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
HOOK="$CORE/hooks/kit-guard-tests.sh" KI="$CORE/bin/kit-info"
# cfg_get lets an environment variable of a config key's name win: keep the caller's out of it.
unset PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER BRANCH_PREFIX
cd "$WORK" || exit 2

if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else out="$HOOK"; bad "hooks/kit-guard-tests.sh exists and is executable"; fi

# ---- Driving the hook ----------------------------------------------------------------------------------------------
A="" IMPL="" hrc=0
hook() {  # hook <cwd> <file> [agent_type]: an Edit payload, run from <cwd>; stderr in $out, the exit in $hrc
  local p
  p=$(jq -n --arg f "$2" --arg a "${3:-}" --arg cwd "$1" '
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Edit",
     tool_input: {file_path: $f, old_string: "a", new_string: "b", replace_all: false}}
    + (if $a == "" then {} else {agent_id: "a1", agent_type: $a} end)') || { hrc=99; out="jq couldn't build the payload"; return 0; }
  ( cd "$1" && printf '%s' "$p" | env KIT_ADAPTER="$A" "$HOOK" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err")
  if (( SHOW )); then printf '\n$ hook %s %s [%s]\nexit %s\n%s\n' "$1" "$2" "${3:-}" "$hrc" "$out"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntf() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not contain: $2)"; else ok; fi; }
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
key() {  # key <KEY>: the kit's value for KEY, through kit-info; in $out
  out=$(env KIT_ADAPTER="$A" "$KI" get "$1" 2>&1) || { out="kit-info get $1 failed: $out"; return 1; }
}

# The cases, by name: who edits (impl: the kit's implementer, none: no agent_type) and which test.
CASES=(impl-new none-new impl-old none-old impl-third)
declare -A WANT=([impl-new]=2 [none-new]=0 [impl-old]=2 [none-old]=2 [impl-third]=0)
declare -A CODE=() ERR=()
run_case() {  # run_case <root> <case>: the case's Edit, with cwd <root>
  local who="" f
  [[ "$2" == impl-* ]] && who=$IMPL
  f=${2#*-}
  hook "$1" "$1/tests/$f.test.js" "$who"
}
cases() {  # cases <tag> <place> <root>: every case from <root>; exits and stderr kept in CODE and ERR under <place>
  local tag=$1 place=$2 r=$3 c
  printf 'a c synthetic third\n' >"$r/tests/third.test.js"
  run git -C "$r" status --porcelain --untracked-files=all -- tests/third.test.js
  eq "$tag $place: tests/third.test.js is new and uncommitted" "$out" "?? tests/third.test.js"
  for c in "${CASES[@]}"; do
    run_case "$r" "$c"
    hcode "$tag $place R7: $c" "${WANT[$c]}"
    CODE[$tag/$place/$c]=$hrc ERR[$tag/$place/$c]=$out
  done
  run_case "$r" impl-new
  hasf "$tag $place R7: the implementer's refusal says the test-writer committed it" "committed by the test-writer"
  hasf "$tag $place R7: and names the file and HEAD" \
    "Blocked: tests/new.test.js is an existing test on HEAD (committed by the test-writer)."
  hasf "$tag $place R7: and names the user's override" "touch .agent/allow-test-edits"
  # The implementer's refusal of a base test names HEAD (old.test.js is at HEAD too: kit-guard-tests.sh:73-74).
  run_case "$r" impl-old
  hasf "$tag $place R7: the implementer's refusal of a base test names the file" \
    "Blocked: tests/old.test.js is an existing test on"
  run_case "$r" none-old
  hasf "$tag $place R7: a test on the base names the base, with no agent_type" \
    "Blocked: tests/old.test.js is an existing test on trunk."
  for c in none-new impl-third; do
    run_case "$r" "$c"; eq "$tag $place R7: $c prints nothing on stderr" "$out" ""
  done
}

# probe <tag> <repo> <worktree dir> <override dir>: A is the mock's adapter; <repo> is seeded and checked out on
# <prefix>x. <override dir> is where the main checkout's .agent/allow-test-edits sits for both places today: the repo
# (repo mode: kc_main maps a worktree to it), or the workspace root (workspace mode: kc_main is the root itself, so a
# worktree's override is the workspace root's, as tests/test-kit-guard-tests.sh pins).
probe() {
  local tag=$1 r=$2 wt=$3 od=$4 n c
  run git -C "$r" worktree list --porcelain; n=$(grep -c '^worktree ' <<<"$out")
  eq "$tag: no worktree anywhere for the main-checkout cases" "$n" 1
  cases "$tag" main "$r"

  git -C "$r" worktree add -q -b "${PFX}wt" "$wt" "${PFX}x"; rc=$?
  out="git worktree add failed"; code "$tag: git worktree add makes the worktree copy" 0
  run git -C "$wt" rev-parse --git-dir; hasf "$tag: the copy is a linked worktree" "/worktrees/"
  cases "$tag" worktree "$wt"
  for c in "${CASES[@]}"; do
    eq "$tag R7: $c gives the same exit in the main checkout as in a worktree" \
      "${CODE[$tag/main/$c]}" "${CODE[$tag/worktree/$c]}"
    eq "$tag R7: $c gives the same stderr in the main checkout as in a worktree" \
      "${ERR[$tag/main/$c]}" "${ERR[$tag/worktree/$c]}"
  done

  mkdir -p "$od/.agent"; : >"$od/.agent/allow-test-edits"
  for c in "${CASES[@]}"; do
    run_case "$r" "$c"; hcode "$tag main R23: $od/.agent/allow-test-edits allows $c" 0
    run_case "$wt" "$c"; hcode "$tag worktree R23: $od/.agent/allow-test-edits allows $c" 0
  done
  rm -f "$od/.agent/allow-test-edits"
  # The repo's own override allows the in-place cases (in repo mode that's the same file as above).
  mkdir -p "$r/.agent"; : >"$r/.agent/allow-test-edits"
  for c in "${CASES[@]}"; do
    run_case "$r" "$c"; hcode "$tag main R23: the repo's .agent/allow-test-edits allows $c in place" 0
  done
  rm -f "$r/.agent/allow-test-edits"
  for c in impl-new impl-old none-old; do
    run_case "$r" "$c"; hcode "$tag main: with the override gone, $c blocks again" 2
    run_case "$wt" "$c"; hcode "$tag worktree: with the override gone, $c blocks again" 2
  done
}

# seed <repo> <mock tag>: the base (trunk) has tests/old.test.js; <prefix>x adds tests/new.test.js and stays checked
# out, as in place. Asserts the setup the cases rely on.
seed() {
  local r=$1 tag=$2
  mkdir -p "$r/tests"; printf 'a c synthetic old\n' >"$r/tests/old.test.js"; commit "$r" base
  git -C "$r" checkout -q -b "${PFX}x"
  printf 'a c synthetic new\n' >"$r/tests/new.test.js"; commit "$r" "test-writer's test"
  run git -C "$r" symbolic-ref --short HEAD; eq "$tag: the main checkout is on ${PFX}x" "$out" "${PFX}x"
  run git -C "$r" branch --list main; eq "$tag: there's no branch named main" "$out" ""
  run git -C "$r" cat-file -e trunk:tests/old.test.js; code "$tag: tests/old.test.js is on the base" 0
  run git -C "$r" cat-file -e trunk:tests/new.test.js
  if (( rc != 0 )); then ok; else bad "$tag: tests/new.test.js isn't on the base"; fi
  run git -C "$r" cat-file -e HEAD:tests/new.test.js; code "$tag: tests/new.test.js is committed at HEAD" 0
}

# mock_keys <tag> <implementer> <prefix>: the rendered names, from kit-info, are the mock's.
mock_keys() {
  key AGENT_IMPLEMENTER; IMPL=$out; eq "$1: AGENT_IMPLEMENTER is the mock's" "$IMPL" "$2"
  key BRANCH_PREFIX; PFX=$out; eq "$1: BRANCH_PREFIX is the mock's" "$PFX" "$3"
}

# ==== The web mock: one repo, config in it ==========================================================================
A="$CORE/tests/mocks/web/kit/adapter.conf"
mock_keys web mw-implementer ship/
R="$WORK/web/repo"
new_git "$R" trunk; mkdir -p "$R/.kit"; printf 'BASE_BRANCH=trunk\n' >"$R/.kit/mock.conf"
seed "$R" web
probe web "$R" "$WORK/web/wt" "$R"

# ==== The workspace mock: a repo under src/, config at the workspace root ===========================================
A="$CORE/tests/mocks/workspace/kit/adapter.conf"
mock_keys ws ws-implementer feature/
W="$WORK/ws"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' >"$W/.wskit/kit.conf"
R="$W/src/a"
new_git "$R" trunk
seed "$R" ws
probe ws "$R" "$R/.claude/worktrees/wt" "$W"

finish
