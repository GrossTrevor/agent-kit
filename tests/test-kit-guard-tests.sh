#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters
# core-hooks T5 (R3, R18-R25, R33, R34, R38): the test guard, hooks/kit-guard-tests.sh, driven as Claude Code drives
# a PreToolUse hook: a JSON payload on stdin (built with jq -n), then its exit code (0 lets the edit go ahead, 2 blocks
# it), its stderr, and its stdout (only a vendored path prints JSON: the web kit's `ask`, pinned here byte for byte
# from guard-tests.sh:18-21; the test never runs the web kit).
# On both mocks (tests/mocks/web, tests/mocks/workspace), tasks.md T5's list:
# - a protected test on the base blocks for Write, Edit and MultiEdit, with the web kit's message; a new one, or one
#   committed only on the branch, is allowed (R18, R19); a relative file_path is resolved against cwd;
# - the built-in globs and the mock's PROTECTED_TEST_GLOBS entry block, the other mock's entry doesn't; a repo's
#   PROTECTED_TESTS replaces both (R21);
# - agent_type equal to the mock's AGENT_IMPLEMENTER is blocked on a file committed at HEAD; another agent type, the
#   web kit's hard-coded name, and an uncommitted new file are allowed (R20);
# - .agent/allow-test-edits allows the edit: the repo's, a worktree's main checkout's, the workspace root's (R23);
# - a vendored path gives `ask`, before any test check, and still does with the override file (R22, R23);
# - with no base branch, HEAD is protected and the message names BASE_BRANCH and the mock's config file (R24);
# - a path outside any repo, or in a repo the kit isn't on in, is allowed;
# - workspace repos and worktrees: paths relative to the edited file's repo, config from the workspace root (R25);
# - a payload that isn't JSON blocks, one with no file_path (Bash, NotebookEdit's notebook_path) passes (R34);
# - jq or git missing, no adapter, a bad adapter line, a library that won't load and a bash error inside the hook all
#   turn the allowed case into a block, with a message ending in kit-info health (R33, R38).
# Synthetic data only; every tree is built under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
HOOK="$CORE/hooks/kit-guard-tests.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
# cfg_get lets an environment variable of a config key's name win: keep the caller's out of it.
unset PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER
cd "$WORK" || exit 2

if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else out="$HOOK"; bad "hooks/kit-guard-tests.sh exists and is executable"; fi

# ---- Driving the hook ----------------------------------------------------------------------------------------------
# Globals: A (KIT_ADAPTER), H (the hook script), HENV (extra environment), PCWD (the payload's cwd), TOOL (tool_name).
A="$WEB_A" H="$HOOK" PCWD="$WORK" TOOL=Edit hrc=0 sout=""
HENV=()
# hook <dir> <raw stdin>: run the hook from <dir>; stderr in $out, stdout in $sout (and $WORK/hook.out), exit in $hrc.
hook() {
  ( cd "$1" && printf '%s' "$2" | env KIT_ADAPTER="$A" "${HENV[@]}" "$H" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ hook <<< %s\nexit %s\n%s\n%s\n' "$2" "$hrc" "$out" "$sout"; fi
  return 0
}
# payload <tool> <path> [agent_type] [cwd]: the tool_input shape each tool sends.
payload() {
  jq -n --arg t "$1" --arg f "$2" --arg a "${3:-}" --arg cwd "${4:-$PCWD}" '
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: $t,
     tool_input: (if $t == "Write" then {file_path: $f, content: "synthetic\n"}
       elif $t == "Edit" then {file_path: $f, old_string: "a", new_string: "b", replace_all: false}
       elif $t == "MultiEdit" then {file_path: $f, edits: [{old_string: "a", new_string: "b"}, {old_string: "c", new_string: "d"}]}
       elif $t == "NotebookEdit" then {notebook_path: $f, cell_id: "c1", new_source: "x = 1", edit_mode: "replace"}
       else {command: $f, description: "synthetic"} end)}
    + (if $a == "" then {} else {agent_id: "a1", agent_type: $a} end)'
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
want() {  # want <label> <exit code> <path> [agent_type]
  hook "$PCWD" "$(payload "$TOOL" "$3" "${4:-}")"; hcode "$1" "$2"
}
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntf() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not contain: $2)"; else ok; fi; }
no_stdout() { if [[ -z "$sout" ]]; then ok; else out="stdout: $sout"; bad "$1: nothing on stdout"; fi; }
ends_health() {  # the refusal names its cause and ends with kit-info health (R33)
  local last=${out##*$'\n'}
  if [[ "$last" == *"kit-info health" ]]; then ok; else bad "$1: the message ends with kit-info health"; fi
}
# asks <label> <path> <rel> [agent_type]: exit 0 and exactly the web kit's ask JSON (guard-tests.sh:18-21), pinned.
asks() {
  hook "$PCWD" "$(payload "$TOOL" "$2" "${4:-}")"
  jq -n --arg r "$3 is vendored third-party code (VENDORED_PATHS). Changes belong upstream. Approve only if the user wants a local patch." \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "ask", permissionDecisionReason: $r}}' >"$WORK/ask.want"
  hcode "$1: exit 0 with the ask" 0
  if cmp -s "$WORK/ask.want" "$WORK/hook.out"; then ok; else out="stdout: $sout"; bad "$1: the ask JSON is the web kit's, byte for byte"; fi
}
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
# seed <repo>: the files every mock's repo has on its base branch, then a branch <br> with one test the test-writer
# committed (src/b.test.js), not on the base.
seed() {
  local r=$1 br=$2 f
  for f in src/app.js src/a.test.js tests/run.sh src/__snapshots__/a.snap formal/m.cfg test_x.py src/x.mockspec \
           lib/checks/a.t spec/a_spec.rb vendor/lib/v.js vendor/lib/v.test.js; do
    mkdir -p "$r/$(dirname "$f")"; printf 'a c synthetic %s\n' "$f" >"$r/$f"
  done
  commit "$r" base
  git -C "$r" checkout -q -b "$br"
  printf 'a c new test\n' >"$r/src/b.test.js"; commit "$r" "test-writer's test"
}

# ---- The cases every mock shares ------------------------------------------------------------------------------------
# common <tag>: needs A, PCWD, R (the repo), CFGF (the config file), CFGTXT (its content), KFILE (matches this mock's
# PROTECTED_TEST_GLOBS), KOTHER (matches only the other mock's), IMPL, OTHER (another agent type), ALLOWS (the dirs
# whose .agent/allow-test-edits allows edits in R).
common() {
  local tag=$1 t f d
  for t in Write Edit MultiEdit; do
    TOOL=$t; want "$tag R18: $t of a test on the base blocks" 2 "$R/src/a.test.js"
  done
  TOOL=Edit
  hasf "$tag R18: the message names the file" "Blocked: src/a.test.js is an existing test on main."
  hasf "$tag R18: says to change the code, not the test" "change the code, not the test"
  hasf "$tag R18: names the user's override" "touch .agent/allow-test-edits"
  no_stdout "$tag R18: a block prints no JSON"
  for f in tests/run.sh src/__snapshots__/a.snap formal/m.cfg test_x.py; do
    want "$tag R21: the built-in glob protects $f" 2 "$R/$f"
  done
  want "$tag R21: the mock's PROTECTED_TEST_GLOBS entry protects $KFILE" 2 "$R/$KFILE"
  want "$tag R21: the other mock's PROTECTED_TEST_GLOBS entry ($KOTHER) doesn't" 0 "$R/$KOTHER"
  want "$tag R21: source on the base isn't a test" 0 "$R/src/app.js"
  no_stdout "$tag: a pass prints no JSON"
  want "$tag R21: spec/a_spec.rb isn't protected by default" 0 "$R/spec/a_spec.rb"
  TOOL=Write; want "$tag R19: a new test is allowed" 0 "$R/src/new.test.js"; TOOL=Edit
  want "$tag R19: a test committed only on the branch is allowed (main session)" 0 "$R/src/b.test.js"
  hook "$R" "$(payload Edit src/a.test.js "" "$R")"; hcode "$tag: a relative file_path is resolved against cwd" 2

  # R20, keyed on the mock's AGENT_IMPLEMENTER.
  want "$tag R20: $IMPL can't edit a test committed at HEAD" 2 "$R/src/b.test.js" "$IMPL"
  hasf "$tag R20: the message names the file and HEAD" "Blocked: src/b.test.js is an existing test on HEAD"
  want "$tag R20: $OTHER can" 0 "$R/src/b.test.js" "$OTHER"
  want "$tag R20: the web kit's hard-coded web-implementer isn't special" 0 "$R/src/b.test.js" web-implementer
  want "$tag R20: $IMPL can't edit a test on the base either" 2 "$R/src/a.test.js" "$IMPL"
  want "$tag R20: $IMPL can edit source committed at HEAD" 0 "$R/src/app.js" "$IMPL"
  printf 'a c\n' >"$R/src/c.test.js"
  want "$tag R20: $IMPL can edit an uncommitted new test" 0 "$R/src/c.test.js" "$IMPL"
  TOOL=Write; want "$tag R20: $IMPL can write a test that doesn't exist yet" 0 "$R/src/d.test.js" "$IMPL"; TOOL=Edit
  rm -f "$R/src/c.test.js"

  # R34: other tools' payloads.
  hook "$PCWD" "$(payload Bash 'echo hi > src/a.test.js')"; hcode "$tag R34: a payload with no file_path (Bash) passes" 0
  hook "$PCWD" "$(payload NotebookEdit "$R/src/a.test.js")"; hcode "$tag R34: NotebookEdit's notebook_path isn't a file_path (outside the matcher, as the web kit)" 0
  hook "$PCWD" 'not json at all'; hcode "$tag R34: a payload that isn't JSON blocks" 2
  hook "$PCWD" '{"tool_name":"Edit","tool_input":{"file_path":'; hcode "$tag R34: truncated JSON blocks" 2

  # R22: vendored paths ask, before any test check, whoever edits.
  asks "$tag R22: a vendored path" "$R/vendor/lib/v.js" vendor/lib/v.js
  asks "$tag R22: a vendored test asks rather than blocks" "$R/vendor/lib/v.test.js" vendor/lib/v.test.js
  asks "$tag R22: $IMPL editing a vendored test asks too" "$R/vendor/lib/v.test.js" vendor/lib/v.test.js "$IMPL"
  TOOL=Write; asks "$tag R22: a new file under a vendored path" "$R/vendor/lib/new.js" vendor/lib/new.js; TOOL=Edit

  # R21: a repo's PROTECTED_TESTS replaces the built-in and the kit's globs.
  printf '%s\nPROTECTED_TESTS=spec/*\n' "$CFGTXT" >"$CFGF"
  want "$tag R21: PROTECTED_TESTS protects spec/a_spec.rb" 2 "$R/spec/a_spec.rb"
  want "$tag R21: PROTECTED_TESTS replaces the built-in globs" 0 "$R/src/a.test.js"
  want "$tag R21: and the kit's PROTECTED_TEST_GLOBS" 0 "$R/$KFILE"
  printf '%s\n' "$CFGTXT" >"$CFGF"
  want "$tag R21: without PROTECTED_TESTS the built-ins are back" 2 "$R/src/a.test.js"

  # R23: the override file, in each place it counts.
  for d in "${ALLOWS[@]}"; do
    mkdir -p "$d/.agent"; : >"$d/.agent/allow-test-edits"
    want "$tag R23: $d/.agent/allow-test-edits allows a test on the base" 0 "$R/src/a.test.js"
    want "$tag R23: and $IMPL's edit of a test at HEAD" 0 "$R/src/b.test.js" "$IMPL"
    asks "$tag R23: a vendored path still asks with $d's override" "$R/vendor/lib/v.test.js" vendor/lib/v.test.js
    rm -f "$d/.agent/allow-test-edits"
  done
  want "$tag R23: with the override gone it blocks again" 2 "$R/src/a.test.js"
}

# ---- Can't run: every cause turns the allowed case into a block (R33, R38) ----------------------------------------
NOJQ="$WORK/path-nojq" NOGIT="$WORK/path-nogit"
mkpath() {  # mkpath <dir> <tool>: a PATH directory of symlinks to everything on PATH but <tool>
  local d f n; local -a ds fs; local -A seen=()
  mkdir -p "$1"; IFS=: read -ra ds <<<"$PATH"
  for d in "${ds[@]}"; do
    [[ -d "$d" ]] || continue
    fs=()
    for f in "$d"/*; do
      n=${f##*/}
      [[ "$n" == "$2" || -n "${seen[$n]:-}" || -d "$f" || ! -x "$f" ]] && continue
      seen[$n]=1; fs+=("$f")
    done
    (( ${#fs[@]} == 0 )) || ln -s -t "$1" "${fs[@]}"
  done
}
mkpath "$NOJQ" jq; mkpath "$NOGIT" git
run env PATH="$NOJQ" bash -c 'command -v jq || echo none'; eq "jq is hidden in the jq-less PATH" "$out" none
run env PATH="$NOGIT" bash -c 'command -v git || echo none'; eq "git is hidden in the git-less PATH" "$out" none
run env PATH="$NOJQ" bash -c 'command -v git >/dev/null && command -v realpath >/dev/null && echo yes'; eq "the jq-less PATH keeps git and coreutils" "$out" yes
# Three copies of the core, each broken one way: a library that won't load, and two bash errors inside the hook.
for c in nolib exit3 unbound; do mkdir -p "$WORK/core-$c"; cp -r "$CORE/hooks" "$CORE/lib" "$WORK/core-$c/"; done
rm -f "$WORK/core-nolib/lib/kit-common.sh"
printf '\nkit_scope() { exit 3; }\n' >>"$WORK/core-exit3/lib/kit-common.sh"
printf '\nkit_scope() { : "$T5_NEVER_SET_ANYWHERE"; }\n' >>"$WORK/core-unbound/lib/kit-common.sh"
mkdir -p "$WORK/kits/badline/kit" "$WORK/nowhere"

# cant_run <tag> <allowed path>: <allowed path> is a new file in a kit-enabled repo, which passes as it is.
cant_run() {
  local tag=$1 f=$2 good=$A bl="$WORK/kits/badline/kit/adapter.conf" p po
  cp "$A" "$bl"; printf 'this line is not KEY=value\n' >>"$bl"
  p=$(payload Write "$f") po=$(payload Write "$WORK/nowhere/x.js" "" "$WORK/nowhere")
  hook "$PCWD" "$p"; hcode "$tag R38: the allowed case passes as it is" 0
  HENV=(PATH="$NOJQ"); hook "$PCWD" "$p"; hcode "$tag R33: jq missing blocks" 2
  hasf "$tag: the jq refusal names jq" "jq"; ends_health "$tag: jq missing"
  hook "$WORK/nowhere" "$po"; hcode "$tag R33: jq missing blocks every edit, outside a repo too" 2
  HENV=(PATH="$NOGIT"); hook "$PCWD" "$p"; hcode "$tag R33: git missing blocks" 2
  hasf "$tag: the git refusal names git" "git"; ends_health "$tag: git missing"
  HENV=()
  A="$WORK/none/adapter.conf"; hook "$PCWD" "$p"; hcode "$tag R33: no adapter blocks" 2
  hasf "$tag: the refusal names the adapter" "adapter"; ends_health "$tag: no adapter"
  A=$bl; hook "$PCWD" "$p"; hcode "$tag R33: a bad adapter line blocks" 2
  hasf "$tag: the refusal quotes the bad line" "this line is not KEY=value"; ends_health "$tag: bad adapter line"
  A=$good
  H="$WORK/core-nolib/hooks/kit-guard-tests.sh"; hook "$PCWD" "$p"; hcode "$tag R33: a library that won't load blocks" 2
  hasf "$tag: the refusal names the library" "kit-common.sh"; ends_health "$tag: library missing"
  H="$WORK/core-exit3/hooks/kit-guard-tests.sh"; hook "$PCWD" "$p"; hcode "$tag R33: a bash error (exit 3) inside the hook blocks" 2
  hasf "$tag: the trap names the exit code" "exit 3"; ends_health "$tag: exit 3"
  H="$WORK/core-unbound/hooks/kit-guard-tests.sh"; hook "$PCWD" "$p"; hcode "$tag R33: an unbound variable inside the hook blocks" 2
  ends_health "$tag: unbound variable"
  H=$HOOK
  hook "$PCWD" "$p"; hcode "$tag R38: and the allowed case passes again" 0
}

# ==== The web mock: one repo ========================================================================================
REPO="$WORK/web/repo" PLAIN="$WORK/web/plain"
new_git "$REPO" main
mkdir -p "$REPO/.kit"; CFGTXT=$'BASE_BRANCH=main\nVENDORED_PATHS=vendor/lib/'
printf '%s\n' "$CFGTXT" >"$REPO/.kit/mock.conf"
seed "$REPO" ship/x
A="$WEB_A" PCWD="$REPO" R="$REPO" CFGF="$REPO/.kit/mock.conf" KFILE=src/x.mockspec KOTHER=lib/checks/a.t
IMPL=mw-implementer OTHER=mw-test-writer ALLOWS=("$REPO")
common web

# Outside the kit.
new_git "$PLAIN" main; mkdir -p "$PLAIN/tests"; echo 'a' >"$PLAIN/tests/x.sh"; commit "$PLAIN" t
mkdir -p "$WORK/nowhere/tests"; echo 'a' >"$WORK/nowhere/tests/x.sh"
hook "$WORK/nowhere" "$(payload Edit "$WORK/nowhere/tests/x.sh" "" "$WORK/nowhere")"; hcode "web: a path outside any repo passes" 0
hook "$PLAIN" "$(payload Edit "$PLAIN/tests/x.sh" mw-implementer "$PLAIN")"; hcode "web: a test in a repo the kit isn't on in passes" 0
hook "$REPO" "$(payload Edit "$PLAIN/tests/x.sh" "" "$REPO")"; hcode "web: the edited file's repo decides, not cwd's" 0

# A linked worktree: its own HEAD, the main checkout's override.
WT="$WORK/web/wt"; git -C "$REPO" worktree add -q -b ship/wt "$WT" ship/x
printf 'a c wt test\n' >"$WT/src/w.test.js"; commit "$WT" "test-writer's worktree test"
PCWD="$WT"
want "web worktree R18: a test on the base blocks" 2 "$WT/src/a.test.js"
hasf "web worktree: the message names the file relative to the worktree" "Blocked: src/a.test.js is an existing test on main."
want "web worktree R20: $IMPL can't edit the test-writer's test" 2 "$WT/src/w.test.js" "$IMPL"
want "web worktree R19: another agent can" 0 "$WT/src/w.test.js" "$OTHER"
asks "web worktree R22: a vendored path asks" "$WT/vendor/lib/v.js" vendor/lib/v.js
mkdir -p "$REPO/.agent"; : >"$REPO/.agent/allow-test-edits"
want "web worktree R23: the main checkout's override allows it" 0 "$WT/src/a.test.js"
rm -f "$REPO/.agent/allow-test-edits"

# R24: no base branch (no BASE_BRANCH, no main, master or origin/HEAD): HEAD is protected.
NB="$WORK/web/nobase"
new_git "$NB" trunk; mkdir -p "$NB/.kit" "$NB/tests"; printf '# synthetic\n' >"$NB/.kit/mock.conf"
echo 'a' >"$NB/tests/t.sh"; commit "$NB" t
PCWD="$NB"
want "web R24: with no base, a test in HEAD blocks" 2 "$NB/tests/t.sh"
hasf "web R24: the message names the file and HEAD" "Blocked: tests/t.sh is an existing test on HEAD"
hasf "web R24: names BASE_BRANCH" "BASE_BRANCH"
hasf "web R24: names the mock's config file" ".kit/mock.conf"
TOOL=Write; want "web R24: a new test is still allowed" 0 "$NB/tests/new.sh"; TOOL=Edit

PCWD="$REPO"
cant_run web "$REPO/src/fresh.js"

# ==== The workspace mock: several repos under src/, config at the workspace root ===================================
W="$WORK/ws"
mkdir -p "$W/.wskit"; CFGTXT=$'BASE_BRANCH=main\nVENDORED_PATHS=vendor/lib'
printf '%s\n' "$CFGTXT" >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; seed "$W/src/a" feature/x
new_git "$W/src/b" main
A="$WS_A" PCWD="$W" R="$W/src/a" CFGF="$W/.wskit/kit.conf" KFILE=lib/checks/a.t KOTHER=src/x.mockspec
IMPL=ws-implementer OTHER=ws-planner ALLOWS=("$W/src/a" "$W")
common ws
want "ws R25: the message's path is relative to the repo" 2 "$W/src/a/src/a.test.js"
hasntf "ws R25: not to the workspace root" "src/a/src/a.test.js"
asks "ws R25: the vendored path is relative to the repo" "$W/src/a/vendor/lib/v.js" vendor/lib/v.js
hook "$W/src/b" "$(payload Edit "$W/src/a/src/a.test.js" "" "$W/src/b")"; hcode "ws R25: from another repo's cwd, the edited file's repo decides" 2
hook "$PLAIN" "$(payload Edit "$PLAIN/tests/x.sh" ws-implementer "$PLAIN")"; hcode "ws: a repo outside the workspace passes" 0
hook "$WORK/nowhere" "$(payload Edit "$WORK/nowhere/tests/x.sh" "" "$WORK/nowhere")"; hcode "ws: a path outside any repo passes" 0
mkdir -p "$W/notes/tests"; echo 'a' >"$W/notes/tests/x.sh"
hook "$W" "$(payload Edit "$W/notes/tests/x.sh")"; hcode "ws: a file in the workspace but in no repo passes" 0

# A workspace repo's worktree: its own HEAD; config, vendored paths and the override from the workspace root.
WWT="$W/src/a/.claude/worktrees/wt"; git -C "$W/src/a" worktree add -q -b feature/wt "$WWT" feature/x
printf 'a c wt test\n' >"$WWT/src/w.test.js"; commit "$WWT" "test-writer's worktree test"
PCWD="$WWT"
want "ws worktree R18: a test on the base blocks" 2 "$WWT/src/a.test.js"
hasf "ws worktree: the message names the file relative to the worktree" "Blocked: src/a.test.js is an existing test on main."
want "ws worktree R20: $IMPL can't edit the test-writer's test" 2 "$WWT/src/w.test.js" "$IMPL"
want "ws worktree R19: another agent can" 0 "$WWT/src/w.test.js" "$OTHER"
want "ws worktree R21: the mock's PROTECTED_TEST_GLOBS entry protects" 2 "$WWT/$KFILE"
asks "ws worktree R25: VENDORED_PATHS comes from the workspace root" "$WWT/vendor/lib/v.js" vendor/lib/v.js
mkdir -p "$W/.agent"; : >"$W/.agent/allow-test-edits"
want "ws worktree R23: the workspace root's override allows it" 0 "$WWT/src/a.test.js"
rm -f "$W/.agent/allow-test-edits"
printf '%s\nPROTECTED_TESTS=spec/*\n' "$CFGTXT" >"$CFGF"
want "ws worktree R25: PROTECTED_TESTS comes from the workspace root" 0 "$WWT/src/a.test.js"
printf '%s\n' "$CFGTXT" >"$CFGF"

# R24 in a workspace: the repo has no base, so HEAD is protected; the message names the workspace's config file.
W2="$WORK/ws2"
mkdir -p "$W2/.wskit"; printf '# synthetic\n' >"$W2/.wskit/kit.conf"
new_git "$W2/src/a" trunk; mkdir -p "$W2/src/a/tests"; echo 'a' >"$W2/src/a/tests/t.sh"; commit "$W2/src/a" t
PCWD="$W2"
want "ws R24: with no base, a test in HEAD blocks" 2 "$W2/src/a/tests/t.sh"
hasf "ws R24: the message names the file and HEAD" "Blocked: tests/t.sh is an existing test on HEAD"
hasf "ws R24: names BASE_BRANCH" "BASE_BRANCH"
hasf "ws R24: names the mock's config file" ".wskit/kit.conf"
TOOL=Write; want "ws R24: a new test is still allowed" 0 "$W2/src/a/tests/new.sh"; TOOL=Edit

PCWD="$W"
cant_run ws "$W/src/a/src/fresh.js"

finish
