#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-9-0-locked, review r2, finding 9 (B-136; R10, R14): in a workspace, a pin opens only the repo it names, also when
# a run writes the kit's marker file into a directory between the workspace root and a nested repo. That directory is
# then the nearest one holding the marker, and libs/api must not read as api.
# - Only api/tests/x.sh is pinned, and libs/ (or libs/deep/) gains a marker: libs/api/tests/x.sh stays blocked, as a locked
#   test that isn't pinned and never as a guard that can't run. So too from linked worktrees, when the marker is a link to
#   the workspace's own, and with a kit whose kit_config_file trusts only the workspace root's config.
# - The neighbours, right before the fix too: the pinned file opens with and without the marker, a pinned libs/api/tests/x.sh
#   opens without it, source passes, and outside a run the answer is 0.8.3's.
# - The web mock: in one repo, a pinned file opens and another stays blocked.
# The approved copy is built by hand under the throwaway HOME: nothing here starts a run. Synthetic data only; none of
# this repo's git history; no timing. SHOW=1 prints each answer.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW
# cfg_get lets an environment variable of a config key's name win: keep the caller's out of it.
unset PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER VERIFY_STAMP VERIFY_STAMP_TRUSTED KIT_NAME CORE_HOME
unset MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG GIT_DIR GIT_WORK_TREE
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" LC_ALL=C GIT_CEILING_DIRECTORIES="$WORK"
bail() { echo "Bail out! $*"; printf '%s\n' "$out" | head -n 20; exit 2; }

# ---- Asking the guard ------------------------------------------------------------------------------------------------
# AP: the approved copy the run names, or nothing outside a run. TRUST: MOCK_CONFIG_TRUST's file, or nothing. CWD: the session's.
AP="" TRUST="" CWD=""
approved() {  # approved <checkout>: $AP, as the launcher lays it out for this mock
  AP="$HOME/.local/state/$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER")/hawthorne/approved"
  AP+="/$(printf '%s' "$1" | sha256sum | cut -c1-16)/20261219T220000Z/settings.json"
  mkdir -p "${AP%/*}"; printf '{"synthetic": true}\n' > "$AP"
}
pin() { jq -nc --arg f "$1" '[{slug: "demo", file: $f, task: "T1", change: "one line"}]' > "${AP%/*}/pinned.json"; }  # pin <file>: that file only
guard() {  # guard <file>: an edit of it
  local -a e=(env)
  [[ -z "$AP" ]] || e+=("HAWTHORNE_APPROVED=$AP")
  [[ -z "$TRUST" ]] || e+=("MOCK_CONFIG_TRUST=$TRUST")
  jq -nc --arg f "$1" --arg d "$CWD" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $d,
    tool_input: {file_path: $f, old_string: "a", new_string: "b", replace_all: false}}' > "$WORK/payload"
  run "${e[@]}" "$CORE/hooks/kit-guard-tests.sh" < "$WORK/payload"
}
opens() { guard "$2"; eq "$1: passes, saying nothing" "exit $rc $out" "exit 0 "; }  # opens <label> <file>
blocks() {  # blocks <label> <file> [<rel>]: as a locked test: in a run one that isn't pinned, outside it 0.8.3's message
  local why="" rel=${3:-$X} unpinned="It isn't pinned for this run" hint="The user can allow it with: touch .agent/allow-test-edits"
  guard "$2"
  [[ "$rc" == 2 ]] || why+=" exit $rc, wanted 2;"
  [[ "$out" == "Blocked: $rel is an existing test on main."* ]] || why+=" the first line isn't a locked test's;"
  if [[ -n "$AP" ]]; then [[ "$out" == *"$unpinned"* && "$out" != *"$hint"* ]] || why+=" it doesn't say the test isn't pinned;"
  else [[ "$out" == *"$hint"* && "$out" != *"$unpinned"* ]] || why+=" it isn't the message of a session outside a run;"; fi
  [[ "$out" != *"can't run"* && "$out" != *"Nothing passes until"* ]] || why+=" it reads as a guard failure;"
  if [[ -z "$why" ]]; then ok; else bad "$1: is blocked:$why"; fi
}

# ==== The workspace ===================================================================================================
W="$WORK/c/ws" X=tests/x.sh CWD="$WORK/c/ws"
mkdir -p "$WORK/kits"; cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/kit" || bail "the workspace mock can't be copied"
export KIT_ADAPTER="$WORK/kits/kit/adapter.conf"
{ grep -v '^WORKSPACE_REPOS=' "$CORE/tests/mocks/workspace/kit/adapter.conf"
  printf 'WORKSPACE_REPOS=%s\n' '*' 'libs/*' 'libs/deep/*'; } > "$KIT_ADAPTER"
mkdir -p "$W/.wskit" "$W/.agent"; printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
out_of() { echo "$WORK/c/outside-${1//\//-}"; }  # out_of <repo>: its linked worktree outside the workspace
for r in api libs/api libs/deep/api; do
  new_git "$W/$r"; mkdir -p "$W/$r/tests" "$W/$r/lib"; echo a > "$W/$r/$X"; echo a > "$W/$r/lib/app.sh"
  git -C "$W/$r" add tests lib; git -C "$W/$r" commit -qm "the base's files" || bail "git commit in $r"
  run git -C "$W/$r" worktree add -q -b inside .claude/worktrees/wt; [[ "$rc" == 0 ]] || bail "git worktree add in $r"
  run git -C "$W/$r" worktree add -q -b outside "$(out_of "$r")"; [[ "$rc" == 0 ]] || bail "git worktree add outside $r"
done
approved "$W"; WS_AP=$AP
mark() { mkdir -p "$W/$1/.wskit"; printf '%s\n' BASE_BRANCH=main ${2:+"$2"} > "$W/$1/.wskit/kit.conf"; }  # mark <directory> [<line>]
unmark() { rm -rf "$W/libs/.wskit" "$W/libs/deep/.wskit"; }

neighbours() {  # neighbours <label>: api's pinned test opens wherever it is checked out, and source passes
  local r
  opens "$1: api/$X, pinned" "$W/api/$X"
  opens "$1: api/$X in a linked worktree inside the repo" "$W/api/.claude/worktrees/wt/$X"
  opens "$1: api/$X in a linked worktree outside the workspace" "$(out_of api)/$X"
  for r in libs/api libs/deep/api; do
    opens "$1: source in $r" "$W/$r/lib/app.sh"
    opens "$1: source in a linked worktree of $r" "$W/$r/.claude/worktrees/wt/lib/app.sh"
  done
}
not_pinned() {  # not_pinned <label> <repo>: its test stays blocked wherever it is checked out
  blocks "$1: $2/$X, not pinned" "$W/$2/$X"
  CWD="$W/$2"; blocks "$1: $2/$X, from that repo by a relative path" "$X"; CWD=$W
  blocks "$1: $2/$X in a linked worktree inside the repo" "$W/$2/.claude/worktrees/wt/$X"
  blocks "$1: $2/$X in a linked worktree outside the workspace" "$(out_of "$2")/$X"
}

pin "api/$X"
L="no marker below the root"
neighbours "$L"; not_pinned "$L" libs/api; not_pinned "$L" libs/deep/api
for r in libs/api libs/deep/api; do
  pin "$r/$X"; opens "$L: $r/$X, pinned itself" "$W/$r/$X"; blocks "$L: api/$X, with only $r's pinned" "$W/api/$X"
done
pin "api/$X"

mark libs; L="a marker in libs/"; neighbours "$L"; not_pinned "$L" libs/api; unmark
mark libs/deep; L="a marker in libs/deep/"; neighbours "$L"; not_pinned "$L" libs/deep/api; unmark
mark libs; mark libs/deep; L="a marker in libs/ and in libs/deep/"; not_pinned "$L" libs/api; not_pinned "$L" libs/deep/api; unmark
ln -s ../.wskit "$W/libs/.wskit"; L="libs/ links to the root's marker"; neighbours "$L"; not_pinned "$L" libs/api; unmark

# A kit that reads the root's config and no other: the marker's own PROTECTED_TESTS counts for nothing there.
TRUST="$WORK/trust"
printf '%s\t%s\t%s\t%s\n' config "$W/.wskit/kit.conf" 0 "$W/.wskit/kit.conf" '*' '*' 2 - > "$TRUST"
mark libs PROTECTED_TESTS=none
L="a marker in libs/, the root's config trusted only"; neighbours "$L"; not_pinned "$L" libs/api
AP=""; blocks "$L, outside a run: libs/api/$X" "$W/libs/api/$X"; AP=$WS_AP
unmark; TRUST=""

# Outside a run nothing is pinned, marker or not.
mark libs; AP=""; L="a marker in libs/, outside a run"
for r in api libs/api; do blocks "$L: $r/$X" "$W/$r/$X"; opens "$L: source in $r" "$W/$r/lib/app.sh"; done
unmark

# ==== One repo ========================================================================================================
R="$WORK/c/web" CWD="$WORK/c/web" L="the web mock"
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
new_git "$R"; mkdir -p "$R/.kit" "$R/unit"; printf 'BASE_BRANCH=main\n' > "$R/.kit/mock.conf"
echo a > "$R/unit/a.mockspec"; echo a > "$R/unit/b.mockspec"
git -C "$R" add .kit unit; git -C "$R" commit -qm "the base's files" || bail "git commit in the web mock"
approved "$R"; pin unit/a.mockspec
opens "$L: unit/a.mockspec, pinned" "$R/unit/a.mockspec"
blocks "$L: unit/b.mockspec, not pinned" "$R/unit/b.mockspec" unit/b.mockspec

cd "$CORE" || exit 2
finish
