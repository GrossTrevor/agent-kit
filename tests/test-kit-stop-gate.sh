#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-hooks T4 (R3-R14, R33, R38): the Stop gate, hooks/kit-require-verify.sh, driven as Claude Code drives it: a
# JSON payload on stdin (built with jq -n), then its exit code (0 lets the turn end, 2 blocks it), its stderr, and its
# stdout (the gate prints no JSON).
# - The web kit's scripts/test-require-verify.sh, cases 1-16 and its two properties (R9 and R10 here) with RANDOM=42,
#   ported onto the web mock and onto a copy of the workspace mock with VERIFY_STAMP=.agent/ws-stamp appended. Their
#   expected exit codes are the web kit's answers, pinned here (R3): the test never runs the web kit.
# - tasks.md T4's list on both mocks: Stop with a running background subagent passes and SubagentStop with one still
#   blocks; a background shell running the mock's VERIFY_CMD passes (and VERIFY_BIN's, when it differs); a linked
#   worktree has its own stamp (a repo's worktree, and a workspace repo's worktree, whose config still comes from the
#   workspace root); the workspace mock as it stands (no VERIFY_STAMP) passes; stop_hook_active and
#   AGENT_SKIP_VERIFY_GATE=1 pass with jq hidden; jq or git missing, no adapter, a bad adapter line, a library that
#   won't load and a forced bash error all turn the allowed case into a block (R38), with a message ending in
#   kit-info health; the message names the mock's verify command and modes, and at most five changed files.
# Synthetic data only; every tree is built under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
HOOK="$CORE/hooks/kit-require-verify.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP
cd "$WORK" || exit 2

# A copy of the workspace mock with VERIFY_STAMP set: the locked mock itself keeps the gate off (D-11: A).
mkdir -p "$WORK/kits/ws-stamp"; cp -r "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-stamp/"
WSS_A="$WORK/kits/ws-stamp/kit/adapter.conf"
printf 'VERIFY_STAMP=.agent/ws-stamp\n' >> "$WSS_A"

if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else out="$HOOK"; bad "hooks/kit-require-verify.sh exists and is executable"; fi

# ---- Driving the hook ----------------------------------------------------------------------------------------------
# Globals each section sets: A (KIT_ADAPTER), H (the hook script), HENV (extra environment), PCWD (the payload's cwd),
# IMPL (the mock's AGENT_IMPLEMENTER), MSG (last_assistant_message).
A="$WEB_A" H="$HOOK" PCWD="$WORK" IMPL=mw-implementer MSG=x picked="" hrc=0 sout=""
HENV=()
# hook <dir> <raw stdin>: run the hook from <dir> (its cwd fallback); stderr in $out, stdout in $sout, exit in $hrc.
hook() {
  ( cd "$1" && printf '%s' "$2" | env KIT_ADAPTER="$A" "${HENV[@]}" "$H" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ hook <<< %s\nexit %s\n%s\n' "$2" "$hrc" "$out"; fi
  return 0
}
# payload <event> <background_tasks JSON, or "absent"> [stop_hook_active] [cwd]
payload() {
  jq -n --arg e "$1" --arg t "$2" --argjson a "${3:-false}" --arg cwd "${4:-$PCWD}" --arg impl "$IMPL" --arg m "$MSG" '
    {hook_event_name: $e, stop_hook_active: $a, cwd: $cwd, session_id: "test", last_assistant_message: $m}
    + (if $t == "absent" then {} else {background_tasks: ($t | fromjson)} end)
    + (if $e == "SubagentStop" then {agent_id: "a1", agent_type: $impl, agent_transcript_path: ""} else {} end)'
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
want() {  # want <label> <exit code> <event> <background_tasks> [stop_hook_active]
  hook "$PCWD" "$(payload "$3" "$4" "${5:-false}")"; hcode "$1" "$2"
}
task() {  # task <type> <status> [command]: one background_tasks entry
  jq -n --arg t "$1" --arg s "$2" --arg c "${3:-}" --arg impl "$IMPL" '
    {id: "t1", type: $t, status: $s, description: "synthetic"}
    + (if $t == "shell" then {command: $c} elif $t == "subagent" then {agent_type: $impl} else {} end)'
}
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
no_stdout() { if [[ -z "$sout" ]]; then ok; else out="stdout: $sout"; bad "$1: nothing on stdout (the gate prints no JSON)"; fi; }
ends_health() {  # the refusal names its cause and ends with kit-info health (R33)
  local last=${out##*$'\n'}
  if [[ "$last" == *"kit-info health" ]]; then ok; else bad "$1: the message ends with kit-info health"; fi
}
# stamp <dir>: write the verify stamp for <dir>'s checkout through the interface core-verify uses (kit_stamp_write).
stamp() {
  KIT_ADAPTER="$A" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" && kit_stamp_write "$2"' _ "$CORE" "$1" \
    || { out="kit_stamp_write $1 failed"; bad "the stamp is written for $1"; }
}
g() { git -C "$CREPO" "$@"; }
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }

# ---- The web kit's cases 1-16 and its properties, on one mock ------------------------------------------------------
# port <tag>: needs A, PCWD (the checkout root), CREPO (the repo the change is in, on its base branch with the change
# committed on $BR), CFILE (the changed file as the message names it), VCMD, FAST, IMPL and PLAIN (a git repo the kit
# isn't on in). Leaves CREPO on $BR, changed, with no stamp.
port() {
  local tag=$1 stampf
  stampf=$(KIT_ADAPTER="$A" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" && kit_stamp_file "$2"' _ "$CORE" "$PCWD")
  g checkout -q "$BASE"
  want "$tag 1. unchanged vs. base passes" 0 Stop absent
  no_stdout "$tag 1"
  g checkout -q "$BR"
  want "$tag 2. changed with no stamp blocks" 2 Stop absent
  hasf "$tag 2. the block names the changed file" "  - $CFILE"
  no_stdout "$tag 2"
  stamp "$PCWD"
  want "$tag 3. changed with a matching stamp passes" 0 Stop absent
  if [[ -n "$stampf" ]]; then rm -f "$stampf"; else bad "$tag: kit_stamp_file names the stamp"; fi
  want "$tag 4. empty background_tasks blocks" 2 Stop '[]'

  want "$tag 5. Stop with a running subagent passes" 0 Stop "[$(task subagent running)]"
  want "$tag 6. pending subagent passes" 0 Stop "[$(task subagent pending)]"
  want "$tag 7a. running workflow passes" 0 Stop "[$(task workflow running)]"
  want "$tag 7b. running teammate passes" 0 Stop "[$(task teammate running)]"
  want "$tag 8. a background $VCMD $FAST passes" 0 Stop "[$(task shell running "$VCMD $FAST")]"
  want "$tag 8b. exempt task among others passes" 0 Stop "[$(task monitor running),$(task subagent running)]"
  want "$tag 9. background dev server blocks" 2 Stop "[$(task shell running 'pnpm dev')]"
  want "$tag 10. running monitor blocks" 2 Stop "[$(task monitor running)]"
  want "$tag 11. completed subagent blocks" 2 Stop "[$(task subagent completed)]"
  want "$tag 12. background_tasks not an array blocks" 2 Stop '"x"'
  want "$tag 13. SubagentStop with a running subagent still blocks" 2 SubagentStop "[$(task subagent running)]"
  want "$tag 14. stop_hook_active passes" 0 Stop "[$(task subagent running)]" true
  hook "$PCWD" 'not json at all'
  hcode "$tag 15. input that isn't JSON blocks (decided on the tree, cwd from PWD)" 2
  hook "$PLAIN" "$(payload Stop "[$(task subagent running)]" false "$PLAIN")"
  hcode "$tag 16. a repo that isn't kit-enabled passes" 0

  # Properties, over generated task lists (fixed seed).
  # R9: SubagentStop decides as it would with no background_tasks at all, whatever the list holds.
  # R10: Stop with only non-exempt entries decides as it would with no background_tasks.
  local types=(subagent workflow teammate shell monitor "cloud session" dream "MCP task")
  local statuses=(running pending completed failed killed)
  local commands=("$VCMD $FAST" "pnpm dev" "npm test" "lib/verify full")
  local base_stop base_sub r9_bad=0 r10_bad=0 runs=0 n i ty st cm tasks
  local -a list keep
  hook "$PCWD" "$(payload Stop absent)"; base_stop=$hrc
  hook "$PCWD" "$(payload SubagentStop absent)"; base_sub=$hrc
  RANDOM=42
  for _ in $(seq 40); do
    list=() keep=() n=$((RANDOM % 4))
    for (( i = 0; i < n; i++ )); do
      pick "${types[@]}"; ty=$picked; pick "${statuses[@]}"; st=$picked; pick "${commands[@]}"; cm=$picked
      list+=("$(task "$ty" "$st" "$cm")")
      exempt "$ty" "$st" "$cm" || keep+=("${list[-1]}")
    done
    tasks="[$(IFS=,; echo "${list[*]}")]"
    hook "$PCWD" "$(payload SubagentStop "$tasks")"
    [[ "$hrc" == "$base_sub" ]] || { r9_bad=$((r9_bad + 1)); out="SubagentStop $tasks → $hrc"; }
    tasks="[$(IFS=,; echo "${keep[*]}")]"; runs=$((runs + 1))
    hook "$PCWD" "$(payload Stop "$tasks")"
    [[ "$hrc" == "$base_stop" ]] || { r10_bad=$((r10_bad + 1)); out="Stop $tasks → $hrc"; }
  done
  eq "$tag: the properties start from a blocked tree (Stop)" "$base_stop" 2
  eq "$tag: the properties start from a blocked tree (SubagentStop)" "$base_sub" 2
  if (( r9_bad == 0 )); then ok; else bad "$tag R9. SubagentStop ignores background_tasks ($r9_bad of 40 differ)"; fi
  if (( r10_bad == 0 )); then ok; else bad "$tag R10. non-exempt tasks change nothing ($r10_bad of $runs differ)"; fi
}
pick() { local a=("$@"); picked=${a[RANDOM % $#]}; }  # pick <value>...: one at random, in $picked (no subshell, so the seed holds)
exempt() {  # exempt <type> <status> <command>: what the design exempts (R8)
  [[ "$2" == running || "$2" == pending ]] || return 1
  case $1 in subagent | workflow | teammate) return 0 ;; shell) [[ "$3" == *"$VCMD"* ]] ;; *) return 1 ;; esac
}

# cant_run <tag> <allowed-case dir>: each can't-run cause turns the allowed case (exit 0) into a block (R33, R38),
# while stop_hook_active (R6) and AGENT_SKIP_VERIFY_GATE=1 (R7, checked before the preamble) still pass.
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
run env PATH="$NOJQ" bash -c 'command -v git >/dev/null && command -v sha256sum >/dev/null && echo yes'; eq "the jq-less PATH keeps git and coreutils" "$out" yes
# Three copies of the core, each broken one way: a library that won't load, and two bash errors inside the hook.
for c in nolib exit3 unbound; do mkdir -p "$WORK/core-$c"; cp -r "$CORE/hooks" "$CORE/lib" "$WORK/core-$c/"; done
rm -f "$WORK/core-nolib/lib/kit-common.sh"
printf '\nkit_scope() { exit 3; }\n' >> "$WORK/core-exit3/lib/kit-common.sh"
printf '\nkit_scope() { : "$T4_NEVER_SET_ANYWHERE"; }\n' >> "$WORK/core-unbound/lib/kit-common.sh"
mkdir -p "$WORK/kits/badline/kit"

cant_run() {
  local tag=$1 dir=$2 good=$A bl="$WORK/kits/badline/kit/adapter.conf" p
  cp "$A" "$bl"; printf 'this line is not KEY=value\n' >> "$bl"
  p=$(payload Stop absent false "$dir")
  hook "$dir" "$p"; hcode "$tag R38: the allowed case passes as it is" 0
  HENV=(PATH="$NOJQ"); hook "$dir" "$p"; hcode "$tag R33: jq missing blocks" 2
  hasf "$tag: the jq refusal names jq" "jq"; ends_health "$tag: jq missing"
  hook "$dir" "$(payload Stop absent true "$dir")"; hcode "$tag R6: stop_hook_active passes with jq hidden" 0
  hook "$dir" "$(jq -c . <<<"$(payload Stop absent true "$dir")")"; hcode "$tag R6: compact stop_hook_active:true passes with jq hidden" 0
  MSG='I read "stop_hook_active": true in a log'
  hook "$dir" "$(payload Stop absent false "$dir")"; hcode "$tag R6: stop_hook_active quoted inside a message doesn't pass with jq hidden" 2
  MSG=x
  HENV=(PATH="$NOJQ" AGENT_SKIP_VERIFY_GATE=1); hook "$dir" "$p"; hcode "$tag R7: AGENT_SKIP_VERIFY_GATE=1 passes with jq hidden" 0
  HENV=(PATH="$NOGIT"); hook "$dir" "$p"; hcode "$tag R33: git missing blocks" 2
  hasf "$tag: the git refusal names git" "git"; ends_health "$tag: git missing"
  hook "$dir" "$(payload Stop absent true "$dir")"; hcode "$tag R6: stop_hook_active passes with git hidden" 0
  HENV=()
  A="$WORK/none/adapter.conf"; hook "$dir" "$p"; hcode "$tag R33: no adapter blocks" 2
  hasf "$tag: the refusal names the adapter" "adapter"; ends_health "$tag: no adapter"
  hook "$dir" "$(payload Stop absent true "$dir")"; hcode "$tag R6: stop_hook_active passes with no adapter" 0
  HENV=(AGENT_SKIP_VERIFY_GATE=1); hook "$dir" "$p"; hcode "$tag R7: AGENT_SKIP_VERIFY_GATE=1 passes with no adapter" 0
  HENV=()
  A=$bl; hook "$dir" "$p"; hcode "$tag R33: a bad adapter line blocks" 2
  hasf "$tag: the refusal quotes the bad line" "this line is not KEY=value"; ends_health "$tag: bad adapter line"
  A=$good
  H="$WORK/core-nolib/hooks/kit-require-verify.sh"; hook "$dir" "$p"; hcode "$tag R33: a library that won't load blocks" 2
  hasf "$tag: the refusal names the library" "kit-common.sh"; ends_health "$tag: library missing"
  H="$WORK/core-exit3/hooks/kit-require-verify.sh"; hook "$dir" "$p"; hcode "$tag R33: a bash error (exit 3) inside the hook blocks" 2
  hasf "$tag: the trap names the exit code" "exit 3"; ends_health "$tag: exit 3"
  H="$WORK/core-unbound/hooks/kit-require-verify.sh"; hook "$dir" "$p"; hcode "$tag R33: an unbound variable inside the hook blocks" 2
  ends_health "$tag: unbound variable"
  H=$HOOK
}

# ==== The web mock: one repo =======================================================================================
REPO="$WORK/web/repo" PLAIN="$WORK/web/plain"
mkdir -p "$REPO/.kit" "$REPO/src" "$PLAIN"
git init -q -b main "$REPO"
printf 'BASE_BRANCH=main\n' > "$REPO/.kit/mock.conf"
echo 'export const a = 1;' > "$REPO/src/app.js"
commit "$REPO" base
git -C "$REPO" checkout -q -b ship/x
echo 'export const a = 2;' > "$REPO/src/app.js"
commit "$REPO" change
git init -q -b main "$PLAIN"; echo x > "$PLAIN/f.js"
A="$WEB_A" PCWD="$REPO" CREPO="$REPO" BASE=main BR=ship/x CFILE=src/app.js VCMD=mock-verify FAST=fast IMPL=mw-implementer
port web

# R4: the message, with the web mock's names (RISK_REPORT_CMD set).
want "web: changed, no stamp blocks" 2 Stop absent
hasf "web: the message's first line" "Source changed since the last passing mock-verify run in $REPO, so this work isn't done yet."
hasf "web: the message lists the changed files" "Changed (first 5):"
hasf "web: the message names VERIFY_CMD, both modes and RISK_REPORT_CMD" "Run: mock-verify fast   (mock-verify full and mock-verify diff before review)."
hasf "web: the message's last line" "Fix failures and paste the final summary. If verify itself is broken, say so instead of retrying."
hasnt "web: no kit name of the web kit's own in the message" 'agent-verify'
for i in 1 2 3 4 5 6 7; do echo "n$i" > "$REPO/src/n$i.js"; done
want "web: seven changed files block" 2 Stop absent
n=$(grep -c '^  - ' <<<"$out"); eq "web: the message names at most five changed files" "$n" 5
rm -f "$REPO"/src/n?.js
# R4/R5: uncommitted changes count; changes only to excluded paths don't.
git -C "$REPO" checkout -q main
echo 'new' > "$REPO/src/new.js"
want "web: an untracked source file on the base blocks" 2 Stop absent
hasf "web: and the message names it" "  - src/new.js"
rm -f "$REPO/src/new.js"; mkdir -p "$REPO/docs"; echo 'notes' > "$REPO/docs/notes.txt"; echo '# x' > "$REPO/NOTES.md"
want "web: changes only to FINGERPRINT_EXCLUDE paths pass" 0 Stop absent
rm -rf "$REPO/docs" "$REPO/NOTES.md"
git -C "$REPO" checkout -q ship/x
# R5: a stamp for a different tree doesn't count.
stamp "$REPO"; echo 'export const a = 3;' > "$REPO/src/app.js"
want "web: a change after the stamp blocks again" 2 Stop absent
git -C "$REPO" checkout -q -- src/app.js
want "web: undoing the change makes the stamp match again" 0 Stop absent
rm -f "$REPO/.agent/verify-stamp"
# Step 4: cwd comes from the payload; $PWD only when it has none.
hook "$PLAIN" "$(payload Stop absent false "$REPO")"; hcode "web: the payload's cwd wins over \$PWD (changed repo, run from elsewhere)" 2
hook "$REPO" "$(payload Stop absent false "$PLAIN")"; hcode "web: the payload's cwd wins over \$PWD (plain repo, run from the changed one)" 0
mkdir -p "$WORK/web/norepo"
hook "$WORK/web/norepo" "$(payload Stop absent false "$WORK/web/norepo")"; hcode "web R12: a directory outside any repo passes" 0
hook "$REPO" "$(payload Stop absent false "$REPO/src")"; hcode "web: a cwd below the root is the same checkout" 2
# R8: unknown fields and a missing command don't exempt.
want "web R11: a shell with no command blocks" 2 Stop '[{"id":"t1","type":"shell","status":"running"}]'
want "web R11: a subagent with no status blocks" 2 Stop '[{"id":"t1","type":"subagent"}]'
want "web R11: background_tasks null blocks" 2 Stop 'null'
want "web R11: background_tasks an object blocks" 2 Stop '{"type":"subagent","status":"running"}'
want "web R8: an event other than Stop gets no exemption" 2 Notification "[$(task subagent running)]"
# R8: VERIFY_BIN, when it differs from VERIFY_CMD, exempts too.
mkdir -p "$WORK/kits/vbin/kit"; cp "$WEB_A" "$WORK/kits/vbin/kit/adapter.conf"
printf 'VERIFY_BIN=mockv-run\n' >> "$WORK/kits/vbin/kit/adapter.conf"
A="$WORK/kits/vbin/kit/adapter.conf"
want "web R8: a background VERIFY_BIN run passes when VERIFY_BIN differs" 0 Stop "[$(task shell running 'mockv-run fast')]"
want "web R8: and VERIFY_CMD's still passes" 0 Stop "[$(task shell running 'mock-verify fast')]"
want "web R8: another shell still blocks" 2 Stop "[$(task shell running 'npm test')]"
want "web R8: a VERIFY_BIN run under SubagentStop still blocks" 2 SubagentStop "[$(task shell running 'mockv-run fast')]"
A="$WEB_A"
# R14: VERIFY_STAMP empty turns the gate off (D-11: A).
mkdir -p "$WORK/kits/nostamp/kit"; cp "$WEB_A" "$WORK/kits/nostamp/kit/adapter.conf"
printf 'VERIFY_STAMP=\n' >> "$WORK/kits/nostamp/kit/adapter.conf"
A="$WORK/kits/nostamp/kit/adapter.conf"
want "web R14: VERIFY_STAMP empty: changed with no stamp passes (the gate is off)" 0 Stop absent
want "web R14: and SubagentStop passes too" 0 SubagentStop absent
out=$(find "$REPO" -path "$REPO/.git" -prune -o -type f -name '*stamp*' -print); eq "web R14: the gate wrote no stamp" "$out" ""
A="$WEB_A"
# R7: the escape hatch, with everything working.
HENV=(AGENT_SKIP_VERIFY_GATE=1); want "web R7: AGENT_SKIP_VERIFY_GATE=1 passes a changed tree" 0 Stop absent
want "web R7: and a SubagentStop" 0 SubagentStop "[$(task subagent running)]"
HENV=(AGENT_SKIP_VERIFY_GATE=true); want "web R7: AGENT_SKIP_VERIFY_GATE other than 1 changes nothing" 2 Stop absent
HENV=(AGENT_SKIP_VERIFY_GATE=0); want "web R7: AGENT_SKIP_VERIFY_GATE=0 changes nothing" 2 Stop absent; HENV=()
# A linked worktree is its own checkout, with its own stamp (R13, R15).
stamp "$REPO"
want "web: the main checkout's stamp passes there" 0 Stop absent
WT="$WORK/web/wt"; git -C "$REPO" worktree add -q -b ship/wt "$WT" ship/x
PCWD="$WT"
want "web: a linked worktree of the same tree, with no stamp of its own, blocks" 2 Stop absent
hasf "web: the worktree's message names the worktree" "run in $WT,"
stamp "$WT"
want "web: the worktree's own stamp passes there" 0 Stop absent
echo 'export const b = 1;' > "$WT/src/wt.js"
want "web: a change in the worktree blocks it" 2 Stop absent
hasf "web: and names the worktree's file" "  - src/wt.js"
PCWD="$REPO"
want "web: the main checkout still passes" 0 Stop absent
cant_run web "$REPO"
rm -f "$REPO/.agent/verify-stamp"

# ==== The workspace mock, with VERIFY_STAMP set: several repos under src/ ==========================================
W="$WORK/ws/root" PLAIN="$WORK/ws/plain"
mkdir -p "$W/.wskit" "$PLAIN"; printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
new_git "$W/src/a"; new_git "$W/src/b"
mkdir -p "$W/src/a/src"; echo 'export const a = 1;' > "$W/src/a/src/app.js"; commit "$W/src/a" base
git -C "$W/src/a" checkout -q -b feature/x
echo 'export const a = 2;' > "$W/src/a/src/app.js"; commit "$W/src/a" change
git -C "$W/src/a" checkout -q main
git init -q -b main "$PLAIN"; echo x > "$PLAIN/f.js"
A="$WSS_A" PCWD="$W" CREPO="$W/src/a" BASE=main BR=feature/x CFILE=src/a/src/app.js VCMD=ws-verify FAST=quick IMPL=ws-implementer
port ws

# R4: the message, with the workspace mock's names (no RISK_REPORT_CMD).
want "ws: changed, no stamp blocks" 2 Stop absent
hasf "ws: the message's first line names the workspace root" "Source changed since the last passing ws-verify run in $W, so this work isn't done yet."
hasf "ws: the message names VERIFY_CMD and the mock's modes" "Run: ws-verify quick   (ws-verify release before review)."
hasnt "ws: no ' and ' clause without RISK_REPORT_CMD" 'release and'
echo 'b' > "$W/src/b/b.js"
want "ws R13: changes in two repos block" 2 Stop absent
hasf "ws R13: each repo's files, prefixed with its path (a)" "  - src/a/src/app.js"
hasf "ws R13: each repo's files, prefixed with its path (b)" "  - src/b/b.js"
stamp "$W"
want "ws R13: the workspace stamp passes at the root" 0 Stop absent
hook "$W/src/b" "$(payload Stop absent false "$W/src/b")"; hcode "ws R13: and from inside a repo (one checkout: the workspace)" 0
echo 'b2' > "$W/src/b/b.js"
want "ws R13: a change in another repo invalidates the workspace stamp" 2 Stop absent
rm -f "$W/src/b/b.js" "$W/.agent/ws-stamp"
hook "$PLAIN" "$(payload Stop absent false "$PLAIN")"; hcode "ws R12: a repo outside the workspace passes" 0
# A workspace repo's worktree is its own checkout: its own stamp, and config from the workspace root (R13).
git -C "$W/src/a" worktree add -q -b feature/wt "$W/src/a/.claude/worktrees/wt" feature/x; WWT="$W/src/a/.claude/worktrees/wt"
PCWD="$WWT"
want "ws-worktree: changed, with no stamp of its own, blocks" 2 Stop absent
hasf "ws-worktree: the message names the worktree" "run in $WWT,"
hasf "ws-worktree: its files, unprefixed" "  - src/app.js"
stamp "$W"
want "ws-worktree: the workspace root's stamp doesn't count there" 2 Stop absent
rm -f "$W/.agent/ws-stamp"
stamp "$WWT"
want "ws-worktree: its own stamp passes" 0 Stop absent
want "ws-worktree: Stop with a running subagent passes" 0 Stop "[$(task subagent running)]"
rm -f "$WWT/.agent/ws-stamp"
want "ws-worktree: SubagentStop with a running subagent still blocks" 2 SubagentStop "[$(task subagent running)]"
want "ws-worktree: a background ws-verify release passes" 0 Stop "[$(task shell running 'ws-verify release')]"
PCWD="$W"
# The base comes from the workspace root's config, not the worktree's: BASE_BRANCH=develop, where main (the fallback
# without config) is behind it. A clean worktree off develop has no changes; measured against main it would.
W2="$WORK/ws2/root"; mkdir -p "$W2/.wskit"; printf 'BASE_BRANCH=develop\n' > "$W2/.wskit/kit.conf"
new_git "$W2/src/a"
git -C "$W2/src/a" checkout -q -b develop; echo 'export const d = 1;' > "$W2/src/a/dev.js"; commit "$W2/src/a" develop
git -C "$W2/src/a" checkout -q main
git -C "$W2/src/a" worktree add -q -b feature/clean "$WORK/ws2/wt-clean" develop
git -C "$W2/src/a" worktree add -q -b feature/in "$W2/src/a/.claude/worktrees/in" develop
PCWD="$WORK/ws2/wt-clean"
want "ws-worktree outside the workspace: clean against the workspace's BASE_BRANCH passes" 0 Stop absent
hasnt "ws-worktree outside the workspace: dev.js isn't a change against develop" 'dev\.js'
PCWD="$W2/src/a/.claude/worktrees/in"
want "ws-worktree inside the workspace: clean against the workspace's BASE_BRANCH passes" 0 Stop absent
echo 'w' > "$W2/src/a/.claude/worktrees/in/wt.js"
want "ws-worktree inside the workspace: an untracked file blocks" 2 Stop absent
hasf "ws-worktree: the message names it" "  - wt.js"
hasnt "ws-worktree: and not develop's commit" 'dev\.js'
PCWD="$W"
stamp "$W"
cant_run ws "$W/src/b"
rm -f "$W/.agent/ws-stamp"

# ==== The workspace mock as it stands: no VERIFY_STAMP, so the gate is off (R14, D-11: A) ==========================
A="$WS_A" IMPL=ws-implementer PCWD="$W"
git -C "$W/src/a" checkout -q feature/x; rm -f "$W/.agent/ws-stamp"
want "ws mock as it stands: Stop on a changed workspace with no stamp passes" 0 Stop absent
no_stdout "ws mock as it stands"
want "ws mock as it stands: SubagentStop passes" 0 SubagentStop "[$(task subagent running)]"
want "ws mock as it stands: Stop with a running subagent passes" 0 Stop "[$(task subagent running)]"
PCWD="$WWT"
want "ws mock as it stands: a workspace repo's worktree passes" 0 Stop absent
PCWD="$W"
out=$(find "$W" -path '*/.git' -prune -o -type f \( -name '*stamp*' -o -name '*.tmp.*' \) -print); eq "ws mock as it stands: no stamp written anywhere" "$out" ""

finish
