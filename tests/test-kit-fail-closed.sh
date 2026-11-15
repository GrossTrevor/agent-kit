#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-hooks T11 (core-workflow D-19): the three findings S1b's review left open, on both mock kits.
# (a) R4, R6, R33 (core-hooks D-2): kit_changed_source returns non-zero when any git call it makes fails, so the Stop
#     gate (hooks/kit-require-verify.sh) fails closed. A stub git, first on PATH, refuses only `git status` (and, when
#     FAIL_REPO is set, only for `-C <that repo>`) and passes every other call to the real git. Web mock: a repo on its
#     base branch with an uncommitted change (kit_changed_source makes no git diff call there). Workspace mock (with
#     VERIFY_STAMP appended, since the locked mock keeps the gate off): Stop at the workspace root, the stub failing for
#     the first of two repos only. Stop and SubagentStop exit 2 naming the cause and ending in kit-info health;
#     kit_changed_source itself returns non-zero; a clean tree with the real git and stop_hook_active (R6) still pass.
# (b) R36, R37 (F2): a deny-commands or allow-commands file that exists but can't be read (mode 000), in the config
#     dir or in .agent/: the shell guard refuses `true` naming the file, and kit-info health exits 1 with a FAIL line
#     naming it. As root, mode 000 is readable, so those cases print # SKIP lines and count neither way.
# (c) R31b (F3): the run guard (hooks/hawthorne-guard.sh, driven as test-contract.sh drives it) and the entry kit-info
#     forbidden lists allow reads whose option ends in c (ls -lc, wc -c, ls -ltc), and still refuse a shell's own -c
#     (bash -c, sh -c, bash -xc) and every form T9 and T10 refuse.
# Synthetic data only; every tree is built under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
HOOK="$CORE/hooks/kit-require-verify.sh"
SG="$CORE/hooks/kit-guard-bash.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP FAIL_REPO
cd "$WORK" || exit 2
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }

# ==== (a) The Stop gate fails closed when a git call in kit_changed_source fails ====================================
REAL_GIT=$(command -v git) || { echo "git isn't on PATH"; exit 2; }
FG="$WORK/failgit"; mkdir -p "$FG"
# The stub: skips git's global options (-C dir, -c k=v, --flag), noting -C's directory, then refuses `status` (for
# every repo, or with FAIL_REPO set only when -C names that repo) and runs everything else with the real git.
cat > "$FG/git" <<EOF
#!/usr/bin/env bash
a=("\$@"); i=0; cdir=\$PWD
while (( i < \${#a[@]} )); do
  case \${a[i]} in -C) cdir=\${a[i + 1]:-}; i=\$((i + 2)) ;; -c) i=\$((i + 2)) ;; -*) i=\$((i + 1)) ;; *) break ;; esac
done
if [[ "\${a[i]:-}" == status ]]; then
  if [[ -z "\${FAIL_REPO:-}" ]] || [[ "\$(cd "\$cdir" 2>/dev/null && pwd -P)" == "\$FAIL_REPO" ]]; then
    echo "stub git: status refused (synthetic failure)" >&2; exit 128
  fi
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$FG/git"
STUB_PATH="$FG:$PATH"
run env PATH="$STUB_PATH" git --version; code "the stub passes other git calls through" 0
run env PATH="$STUB_PATH" git -C "$WORK" status; code "the stub refuses git status" 128
new_git "$WORK/stubprobe/x"; new_git "$WORK/stubprobe/y"
run env PATH="$STUB_PATH" FAIL_REPO="$WORK/stubprobe/x" git -C "$WORK/stubprobe/x" status; code "with FAIL_REPO, the stub refuses status in that repo" 128
run env PATH="$STUB_PATH" FAIL_REPO="$WORK/stubprobe/x" git -C "$WORK/stubprobe/y" status --porcelain; code "and runs it in any other repo" 0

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
    {hook_event_name: $e, stop_hook_active: $a, cwd: $cwd, session_id: "test", last_assistant_message: "x",
     background_tasks: []}
    + (if $e == "SubagentStop" then {agent_id: "a1", agent_type: "synthetic", agent_transcript_path: ""} else {} end)'
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
names_cause() {  # names_cause <label> <root>: R33, the refusal says why and where, and its last line ends with kit-info health
  local last=${out##*$'\n'}
  if [[ "$out" == *"changed source"* && "$out" == *"$2"* ]]; then ok; else bad "$1: the message names the cause and $2"; fi
  if [[ -n "$out" && "$last" == *"kit-info health" ]]; then ok; else bad "$1: the message on stderr ends with kit-info health"; fi
}
no_stdout() { if [[ -z "$sout" ]]; then ok; else out="stdout: $sout"; bad "$1: nothing on stdout"; fi; }
# kcs <root> [<cfgroot>]: kit_changed_source under the stub, through the hook's own libraries and shell options (the
# hook runs with set -uo pipefail); its exit code in $rc. FAIL_REPO passes through the environment.
kcs() {
  run env PATH="$STUB_PATH" KIT_ADAPTER="$A" bash -c 'set -uo pipefail
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
    shift; kit_changed_source "$@"' _ "$CORE" "$@"
}

# fail_closed <tag> <checkout> <dirty: a command that leaves an uncommitted change> <undo: one that removes it>
fail_closed() {
  local tag=$1 dir=$2 dirty=$3 undo=$4 ev
  for ev in Stop SubagentStop; do
    hook "$dir" "$(payload "$ev" false "$dir")"; hcode "$tag R5: $ev on a clean tree with the real git passes" 0
    no_stdout "$tag: $ev clean"
  done
  eval "$dirty"
  hook "$dir" "$(payload Stop false "$dir")"; hcode "$tag: sanity, Stop with the uncommitted change and the real git blocks" 2

  kcs "$dir"
  if (( rc != 0 && rc != 99 )); then ok; else bad "$tag R33: kit_changed_source returns non-zero when git status fails (exit $rc)"; fi
  for ev in Stop SubagentStop; do
    hook "$dir" "$(payload "$ev" false "$dir")" "$STUB_PATH"
    hcode "$tag R33: $ev blocks when git status fails" 2
    names_cause "$tag R33: $ev, git status failing" "$dir"
    no_stdout "$tag: $ev, git status failing"
    hook "$dir" "$(payload "$ev" true "$dir")" "$STUB_PATH"
    hcode "$tag R6: $ev with stop_hook_active passes even when git status fails" 0
  done
  eval "$undo"
}

# ---- mocks/web: one repo on its base branch (so no git diff call), an uncommitted change
REPO="$WORK/a-web/repo"
mkdir -p "$REPO/.kit" "$REPO/src"
git init -q -b main "$REPO"
printf 'BASE_BRANCH=main\n' > "$REPO/.kit/mock.conf"
echo 'export const a = 1;' > "$REPO/src/app.js"; commit "$REPO" base
A="$WEB_A"
fail_closed web "$REPO" "echo 'export const a = 2;' > '$REPO/src/app.js'" "git -C '$REPO' checkout -q -- src/app.js"

# ---- mocks/workspace, with VERIFY_STAMP set: Stop at the workspace root, two repos, git status failing in the first
mkdir -p "$WORK/kits/ws-stamp"; cp -r "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-stamp/"
printf 'VERIFY_STAMP=.agent/ws-stamp\n' >> "$WORK/kits/ws-stamp/kit/adapter.conf"
A="$WORK/kits/ws-stamp/kit/adapter.conf"
W="$WORK/a-ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
for p in a b; do
  new_git "$W/src/$p"
  mkdir -p "$W/src/$p/src"; echo "export const $p = 1;" > "$W/src/$p/src/app.js"; commit "$W/src/$p" base
done
export FAIL_REPO="$W/src/a"
fail_closed ws-root "$W" "echo 'export const a = 2;' > '$W/src/a/src/app.js'" "git -C '$W/src/a' checkout -q -- src/app.js"
unset FAIL_REPO

# ==== (b) A policy file that exists but can't be read refuses everything ============================================
SKIPS=0
sg() {  # sg <command> <cwd>: the shell guard on a Bash payload; stderr in $out, exit in $rc
  jq -cn --arg c "$1" --arg d "$2" '{hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | "$SG" >/dev/null 2>"$WORK/sg.err"
  rc=$?; out=$(<"$WORK/sg.err")
  if (( SHOW )); then printf '\n$ sg %s (cwd %s)\nexit %s\n%s\n' "$1" "$2" "$rc" "$out"; fi
  return 0
}
fail_names() {  # fail_names <label> <path>: a ^FAIL line in $out names <path>
  local l
  while IFS= read -r l; do [[ "$l" == FAIL* && "$l" == *"$2"* ]] && { ok; return 0; }; done <<<"$out"
  bad "$1 (no FAIL line naming $2)"
}

# unreadable <kit name> <health cwd> <policy file> <guard cwd>...
unreadable() {
  local k=$1 hdir=$2 f=$3 d last; shift 3
  mkdir -p "${f%/*}"
  printf '# synthetic policy file\n^mockwipe[[:space:]]+everything\n' > "$f"
  for d in "$@"; do sg true "$d"; code "$k: sanity, true passes with $f readable (cwd $d)" 0; done
  ( cd "$hdir" && kit-info health "$NV" ) >"$WORK/h.out" 2>&1; rc=$?; out=$(<"$WORK/h.out")
  code "$k: sanity, health passes with $f readable" 0
  chmod 000 "$f"
  if [[ -r "$f" ]]; then
    echo "# SKIP $k: $f at mode 000 is still readable (running as root?), so its unreadable cases can't run"
    SKIPS=$((SKIPS + 1))
  else
    for d in "$@"; do
      sg true "$d"
      code "$k R36: the shell guard refuses true while $f can't be read (cwd $d)" 2
      # The refusal itself names the file: its last line, not bash's own "Permission denied" on the way.
      last=${out##*$'\n'}
      if [[ "$last" == *"$f"* && "$last" == *"kit-info health" ]]; then ok
      else bad "$k R36: the refusal's last line names $f and ends with kit-info health (cwd $d)"; fi
    done
    ( cd "$hdir" && kit-info health "$NV" ) >"$WORK/h.out" 2>&1; rc=$?; out=$(<"$WORK/h.out")
    code "$k R37: health exits 1 while $f can't be read" 1
    fail_names "$k R37: health has a FAIL line naming the unreadable file" "$f"
  fi
  chmod 644 "$f"; rm -f "$f"
}

# ---- mocks/web: the config dir (.kit, ENABLE_MARKER's) and .agent/
export KIT_ADAPTER="$WEB_A"
ROOT="$WORK/b-web"; new_git "$ROOT"
mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
printf '{"name":"root","private":true,"workspaces":[]}\n' > "$ROOT/package.json"
printf '.agent/\n.claude/worktrees/\n.kit/deny-commands\n.kit/allow-commands\n' > "$ROOT/.git/info/exclude"  # health wants a clean tree
commit "$ROOT" enable
for f in .kit/deny-commands .agent/deny-commands .kit/allow-commands .agent/allow-commands; do
  unreadable web "$ROOT" "$ROOT/$f" "$ROOT"
done

# ---- mocks/workspace: the workspace root's config dir (.wskit) and .agent/, judged at the root and inside a repo
export KIT_ADAPTER="$WS_A"
WS="$WORK/b-ws"; mkdir -p "$WS/.wskit" "$WS/src"; printf 'BASE_BRANCH=main\n' > "$WS/.wskit/kit.conf"
for p in pkga pkgb; do
  new_git "$WS/src/$p"; printf 'test -f README.md\n' > "$WS/src/$p/build.sh"
  printf '.agent/\n.claude/worktrees/\n' > "$WS/src/$p/.git/info/exclude"  # health wants a clean tree
  commit "$WS/src/$p" build
done
for f in .wskit/deny-commands .agent/deny-commands .wskit/allow-commands .agent/allow-commands; do
  unreadable workspace "$WS" "$WS/$f" "$WS" "$WS/src/pkga"
done
# A repo's own .agent/deny-commands, read when the command runs in that repo (R32).
unreadable workspace-repo "$WS/src/pkga" "$WS/src/pkga/.agent/deny-commands" "$WS/src/pkga"

# ==== (c) The run guard's action-script entry: reads with a -...c option pass, a shell's -c doesn't ================
LABEL='running a user action script'
# Commands are built here, word by word, so no command line outside this file names them.
B=bash S=sh SRC=source DOT=.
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

  # A shell's own -c, then every form T9 and T10 refuse.
  for c in "$B -c '$rel'" "$B -c '$abs'" "$S -c \"$rel\"" "$S -c \"$abs\"" "$B -xc '$rel'" "$B -xc '$abs'" \
           "$B $rel" "$S $rel" "$SRC $rel" "$DOT $rel" "./$rel" \
           "$B $abs" "$S $abs" "$SRC $abs" "$DOT $abs" "$abs" \
           "cd $root && $B $rel" "env FOO=1 $B $rel" \
           "$B -x $rel" "$S -e $rel" "$B --norc $rel" "$B -x -e $rel" \
           "$B -x $abs" "$S -e $abs" "$B --norc $abs" "$B -x -e $abs"; do
    run guard "$c" "$root"
    has "$k R31b: the run guard blocks: $c" 'exit=2'
    has "$k R31b: naming why: $c" "a run never does this: ${LABEL}"
    if listed "$c"; then ok; else out="$c"; bad "$k R31b: kit-info forbidden's entry matches: $c"; fi
  done

  # Reads, including with an option that ends in c, and the controls T9 and T10 keep.
  for c in "ls -lc $ad/" "ls -lc $root/$ad/" "wc -c $rel" "wc -c $abs" "ls -ltc $rel" "ls -ltc $abs" \
           "cat $rel" "ls $ad" "git commit -m 'note the script at $rel'"; do
    run guard "$c" "$root"
    has "$k R31b: the run guard allows: $c" 'exit=0'
    hasnt "$k R31b: without naming the entry: $c" "${LABEL}"
    if listed "$c"; then out="$c"; bad "$k R31b: kit-info forbidden's entry doesn't match: $c"; else ok; fi
  done
}

# ---- mocks/web: ACTIONS_DIR at its default (.agent/actions)
export KIT_ADAPTER="$WEB_A"
ROOT="$WORK/c-web"; new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
git -C "$ROOT" checkout -q -b task/t11
cd "$ROOT" || exit 2
actions web "$ROOT" .agent/actions

# ---- mocks/workspace: ACTIONS_DIR=.agent/for-you, judged at the workspace root
export KIT_ADAPTER="$WS_A"
WS="$WORK/c-ws"; mkdir -p "$WS/.wskit" "$WS/src"; printf 'BASE_BRANCH=main\n' > "$WS/.wskit/kit.conf"
new_git "$WS/src/pkga"; git -C "$WS/src/pkga" checkout -q -b task/t11
cd "$WS" || exit 2
actions workspace "$WS" .agent/for-you
run guard "$B -c '$WS/.agent/for-you/01-x.sh'" "$WS/src/pkga"; has "workspace R31b: bash -c on the absolute path is blocked from inside a repo" 'exit=2'
run guard "wc -c $WS/.agent/for-you/01-x.sh" "$WS/src/pkga"; has "workspace R31b: wc -c on the absolute path is allowed from inside a repo" 'exit=0'

cd "$WORK" || exit 2
(( SKIPS == 0 )) || echo "# skipped $SKIPS unreadable-file cases"
finish
