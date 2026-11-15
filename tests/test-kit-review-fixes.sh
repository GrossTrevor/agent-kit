#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-hooks T10 (core-workflow D-18): two review fixes to S1, on both mock kits.
# (a) R4, R6, R33: the Stop gate (hooks/kit-require-verify.sh) fails closed when kit_changed_source fails. A stub git,
#     first on PATH, refuses only the calls kit_changed_source makes (git status and git diff) and passes every other
#     call to the real git. Each fixture first checks that kit_changed_source really fails under the stub (so the case
#     tests the gate, not the stub), then Stop and SubagentStop must exit 2 with the cause on stderr, ending in
#     kit-info health. A clean checkout with the real git still passes, and stop_hook_active (R6) passes even under the
#     stub. Web mock: one repo on a branch. Workspace mock (with VERIFY_STAMP appended, since the locked mock keeps the
#     gate off): a workspace repo's linked worktree, whose kit_changed_source call is the one-repo form.
# (b) R31a, R31b: the run guard (hooks/hawthorne-guard.sh, driven as test-contract.sh drives it) and the entry that
#     kit-info forbidden lists both refuse a file under ACTIONS_DIR run with options between the shell and the path
#     (bash -x, sh -e, bash --norc, bash -x -e), relative and absolute, as the shell guard (T6) does. Plain bash <file>
#     stays refused; cat, ls and a commit message that only mentions the path stay allowed.
# Synthetic data only; every tree is built under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
HOOK="$CORE/hooks/kit-require-verify.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP
cd "$WORK" || exit 2

# ==== (a) The Stop gate fails closed when kit_changed_source fails ==================================================
REAL_GIT=$(command -v git) || { echo "git isn't on PATH"; exit 2; }
FG="$WORK/failgit"; mkdir -p "$FG"
# The stub: skips git's global options (-C dir, -c k=v, --flag), then refuses status and diff, and runs the rest.
cat > "$FG/git" <<EOF
#!/usr/bin/env bash
a=("\$@"); i=0
while (( i < \${#a[@]} )); do
  case \${a[i]} in -C|-c) i=\$((i + 2)) ;; -*) i=\$((i + 1)) ;; *) break ;; esac
done
case \${a[i]:-} in
  status|diff) echo "stub git: \${a[i]} refused (synthetic failure)" >&2; exit 128 ;;
esac
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$FG/git"
STUB_PATH="$FG:$PATH"
run env PATH="$STUB_PATH" git --version; code "the stub passes other git calls through" 0
run env PATH="$STUB_PATH" git -C "$WORK" status; code "the stub refuses git status" 128

A="$WEB_A" hrc=0 sout=""
# hook <dir> <stdin> [PATH]: run the gate from <dir>; stderr in $out, stdout in $sout, exit in $hrc.
hook() {
  ( cd "$1" && printf '%s' "$2" | env KIT_ADAPTER="$A" PATH="${3:-$PATH}" "$HOOK" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ hook <<< %s\nexit %s\n%s\n' "$2" "$hrc" "$out"; fi
  return 0
}
payload() {  # payload <event> <stop_hook_active> <cwd>
  jq -n --arg e "$1" --argjson a "$2" --arg cwd "$3" '
    {hook_event_name: $e, stop_hook_active: $a, cwd: $cwd, session_id: "test", last_assistant_message: "x"}
    + (if $e == "SubagentStop" then {agent_id: "a1", agent_type: "synthetic", agent_transcript_path: ""} else {} end)'
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
ends_health() {  # R33: the refusal names a cause and its last line ends with kit-info health
  local last=${out##*$'\n'}
  if [[ -n "$out" && "$last" == *"kit-info health" ]]; then ok; else bad "$1: the message on stderr ends with kit-info health"; fi
}
no_stdout() { if [[ -z "$sout" ]]; then ok; else out="stdout: $sout"; bad "$1: nothing on stdout"; fi; }
# kcs <root> [<cfgroot>]: kit_changed_source under the stub, through the hook's own libraries and shell options (the
# hook runs with set -uo pipefail); its exit code in $rc.
kcs() {
  run env PATH="$STUB_PATH" KIT_ADAPTER="$A" bash -c 'set -uo pipefail
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
    shift; kit_changed_source "$@"' _ "$CORE" "$@"
}
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }

# fail_closed <tag> <checkout> <changed branch> <base branch> [<cfgroot>]
fail_closed() {
  local tag=$1 dir=$2 br=$3 base=$4 ev
  git -C "$dir" checkout -q "$base"
  for ev in Stop SubagentStop; do
    hook "$dir" "$(payload "$ev" false "$dir")"; hcode "$tag: $ev on a clean checkout with the real git passes" 0
    no_stdout "$tag: $ev clean"
  done
  git -C "$dir" checkout -q "$br"
  hook "$dir" "$(payload Stop false "$dir")"; hcode "$tag: sanity, Stop on the changed branch with the real git blocks" 2

  kcs "$dir" "${@:5}"
  if (( rc != 0 && rc != 99 )); then ok; else bad "$tag: precondition, kit_changed_source fails under the stub (exit $rc)"; fi
  for ev in Stop SubagentStop; do
    hook "$dir" "$(payload "$ev" false "$dir")" "$STUB_PATH"
    hcode "$tag R33: $ev blocks when kit_changed_source fails" 2
    ends_health "$tag R33: $ev, kit_changed_source failing"
    no_stdout "$tag: $ev, kit_changed_source failing"
    hook "$dir" "$(payload "$ev" true "$dir")" "$STUB_PATH"
    hcode "$tag R6: $ev with stop_hook_active passes even when kit_changed_source fails" 0
  done
}

# ---- mocks/web: one repo, the change committed on a branch (nothing uncommitted)
REPO="$WORK/web/repo"
mkdir -p "$REPO/.kit" "$REPO/src"
git init -q -b main "$REPO"
printf 'BASE_BRANCH=main\n' > "$REPO/.kit/mock.conf"
echo 'export const a = 1;' > "$REPO/src/app.js"; commit "$REPO" base
git -C "$REPO" checkout -q -b ship/x
echo 'export const a = 2;' > "$REPO/src/app.js"; commit "$REPO" change
A="$WEB_A"
fail_closed web "$REPO" ship/x main

# ---- mocks/workspace, with VERIFY_STAMP set: a workspace repo's linked worktree (config from the workspace root)
mkdir -p "$WORK/kits/ws-stamp"; cp -r "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-stamp/"
printf 'VERIFY_STAMP=.agent/ws-stamp\n' >> "$WORK/kits/ws-stamp/kit/adapter.conf"
A="$WORK/kits/ws-stamp/kit/adapter.conf"
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
new_git "$W/src/a"
mkdir -p "$W/src/a/src"; echo 'export const a = 1;' > "$W/src/a/src/app.js"; commit "$W/src/a" base
git -C "$W/src/a" checkout -q -b feature/x
echo 'export const a = 2;' > "$W/src/a/src/app.js"; commit "$W/src/a" change
git -C "$W/src/a" checkout -q main
WT="$W/src/a/.claude/worktrees/wt"
git -C "$W/src/a" worktree add -q -b feature/wt "$WT" feature/x
git -C "$WT" checkout -q -b wt-base main  # a clean branch at the base, for the clean case
fail_closed ws-worktree "$WT" feature/wt wt-base "$W"

# ==== (b) Action scripts run with shell options: the run guard and kit-info forbidden ==============================
LABEL='running a user action script'
# Commands are built here, word by word, so no command line outside this file names them.
B=bash S=sh
guard() {  # guard <command> <cwd>: the run guard on a Bash payload; prints its stderr and exit=<code>
  jq -cn --arg c "$1" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | "$CORE/hooks/hawthorne-guard.sh" 2>&1
  echo "exit=$?"
}
listed() {  # listed <command>: does an entry kit-info forbidden lists under LABEL match <command>? (uses $ENTRIES)
  local l ere
  while IFS= read -r l; do
    [[ "$l" == *"	${LABEL}	"* ]] || continue
    ere=${l#*	"${LABEL}"	}
    [[ "$1" =~ $ere ]] && return 0
  done <<<"$ENTRIES"
  return 1
}

actions() {  # actions <kit name> <checkout root> <actions dir, relative>
  local k=$1 root=$2 ad=$3 rel abs c
  rel="$ad/01-x.sh"; abs="$root/$ad/01-x.sh"
  mkdir -p "$root/$ad"; printf '#!/usr/bin/env bash\necho synthetic\n' > "$root/$rel"; chmod +x "$root/$rel"

  run kit-info forbidden; code "$k: kit-info forbidden lists cleanly" 0
  has "$k: the action-script entry is listed as core" "^core	${LABEL}	"
  ENTRIES=$out

  for c in "$B $rel" "$B $abs" \
           "$B -x $rel" "$S -e $rel" "$B --norc $rel" "$B -x -e $rel" \
           "$B -x $abs" "$S -e $abs" "$B --norc $abs" "$B -x -e $abs"; do
    run guard "$c" "$root"
    has "$k R31b: the run guard blocks: $c" 'exit=2'
    has "$k R31b: naming why: $c" "a run never does this: ${LABEL}"
    if listed "$c"; then ok; else out="$c"; bad "$k R31b: kit-info forbidden's entry matches: $c"; fi
  done

  for c in "cat $rel" "cat $abs" "ls $ad" "ls -l $root/$ad" \
           "git commit -m 'note the script at $rel'" "git commit -m 'why $B -x $rel fails'"; do
    run guard "$c" "$root"
    has "$k R31a: the run guard allows: $c" 'exit=0'
    hasnt "$k R31a: without naming the entry: $c" "${LABEL}"
    if listed "$c"; then out="$c"; bad "$k R31a: kit-info forbidden's entry doesn't match: $c"; else ok; fi
  done
}

# ---- mocks/web: ACTIONS_DIR at its default (.agent/actions)
export KIT_ADAPTER="$WEB_A"
ROOT="$WORK/b-web"; new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
git -C "$ROOT" checkout -q -b task/t10
cd "$ROOT" || exit 2
actions web "$ROOT" .agent/actions

# ---- mocks/workspace: ACTIONS_DIR=.agent/for-you, judged at the workspace root
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
WS="$WORK/b-ws"; mkdir -p "$WS/.wskit" "$WS/src"; printf 'BASE_BRANCH=main\n' > "$WS/.wskit/kit.conf"
new_git "$WS/src/pkga"; git -C "$WS/src/pkga" checkout -q -b task/t10
cd "$WS" || exit 2
actions workspace "$WS" .agent/for-you
run guard "$B -x $WS/.agent/for-you/01-x.sh" "$WS/src/pkga"; has "workspace R31b: bash -x on the absolute path is blocked from inside a repo" 'exit=2'

finish
