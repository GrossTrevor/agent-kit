#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines, never run
# core-0-6-2 T4 (tasks.md T3; R4-R8, R10; design §1(d)): the run guard's tightening, through both of a run's hooks
# (hooks/hawthorne-guard.sh and hooks/hawthorne-gate.sh, run as the run's overlay names them), on both mocks (web: one
# repo; workspace: src/pkga and src/pkgb), each a scratch copy of the mock's kit with a real scratch run (preflight,
# init, dry run, overlay, approve) for a one-task spec. The web copy gets one plain and one `user` verify mode; the
# workspace mock already has both (baseline, and approve-config marked user), so its copy is used as it is.
# Every case is on both sides: the refused line (the guard exits 2 with its prefix and the reason, and the gate denies
# with "never does this"), its twin (the same line doing something a run may do: the guard passes and the gate doesn't
# refuse it as something a run never does), and a commit message that merely mentions the refused line (a shape-S
# commit, which the guard passes and the gate approves). Groups:
#   R5    every wrapper R5 names, and each of R11's additions to the shell guard's record-hook prefix (kg in
#         lib/kit-rules.sh: wrapper options that take an argument, wrappers by path, builtin, coproc, unshare, a leading
#         redirection, an empty expansion), before `git push`: the two prefixes are proved alike;
#   R6    every git spelling R6 names before `push`, `rebase` and `commit -n`; `<` and `>` ending the command; `-n>`;
#   R6a   an inline alias rebase (git -c alias.<x>=...rebase...), and the user's own aliases read from a scratch
#         GIT_CONFIG_GLOBAL (push, pull, rebase, commit with the hook-skip option), each twin the same line with the
#         same alias names bound to harmless expansions;
#   R4    the directories a line names literally (pushd, a cd after another command, --git-dir and --work-tree with a
#         space or =, a second -C, a quoted cd in a group) checked on a line that isn't shape S, refused with the
#         checkout on its base and passed with it on the ship branch; and 33 directories refused where 32 pass;
#   R7    systemd-run --user, at now <<<, echo ... | at, batch and crontab - with each user verb (Hawthorne's and
#         Moab's start), twins with a verb that isn't the user's;
#   R8    the user verify mode by name (agent-verify by any path, behind env -u or a cd) and by its script path, twins
#         a core mode, the plain kit mode and its script.
# Every mention is also checked against 0.6.1's policy (tests/fixtures/policy-0.6.1.sh): 0.6.1 allows it, or refused it
# only as skipping hooks or amending (R1's narrowing), so R9 can't oblige the new policy to refuse it.
# Every command line is checked to parse as bash (bash -n). The hook-skip option and the user's tool names are built
# from pieces, since the session's own guards read command lines. Needs no git history. Synthetic data only.
# To keep the run to a few minutes the two mocks run side by side, each in its own subshell, and each case runs the
# guard and the gate at once; each mock's report is printed when both are done.
# SHOW=1 prints each hook's output, KEEP=1 keeps $WORK. Per-group failure counts are printed before the totals.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS CLAUDE_PROJECT_DIR GIT_CONFIG_GLOBAL VERIFY_KIT_MODES
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
FIXTURE="$CORE/tests/fixtures/policy-0.6.1.sh"
SLUG=k3-tighten-demo BASE=main
BASE_L="changing the base branch ($BASE)"
PREFIX="Blocked by the Hawthorne run guard"
NEVER="never does this"
DN="-""n"
HWN="haw""thorne" MBN="mo""ab"
TMO=120

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"permissions": {"ask": ["Bash(git commit *)"]}, "sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Groups: failures counted per group, printed before the totals ---------------------------------------------------
declare -A GFAIL=() GRUN=()
GORDER=()
G=""
group() {  # group <name>: later assertions count toward it
  G=$1
  [[ -n "${GRUN[$G]+x}" ]] || { GRUN[$G]=0; GFAIL[$G]=0; GORDER+=("$G"); }
}
tally() {  # tally <fail count before> <pass count before>
  GFAIL[$G]=$(( GFAIL[$G] + fail - $1 )); GRUN[$G]=$(( GRUN[$G] + fail - $1 + pass - $2 ))
}

# ---- Kits: scratch copies of the mocks' kits --------------------------------------------------------------------------
mkkit() {  # mkkit <mock> [<adapter line>...]: $WORK/kits/<mock>/kit, a copy of the mock's kit/, lines appended; sets A
  local m=$1; shift
  mkdir -p "$WORK/kits/$m"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/"
  A="$WORK/kits/$m/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$A"
}
mkkit web 'VERIFY_KIT_MODES=tally|@KIT@/kit/mode-tally.sh' 'VERIFY_KIT_MODES=sign-off|@KIT@/kit/mode-sign-off.sh|user'
for s in tally sign-off; do
  printf '#!/usr/bin/env bash\n# synthetic kit mode %s: prints its arguments\necho "%s $*"\n' "$s" "$s" > "$WORK/kits/web/kit/mode-$s.sh"
  chmod +x "$WORK/kits/web/kit/mode-$s.sh"
done
mkkit workspace
n_user=$(grep -cE '^VERIFY_KIT_MODES=.*\|user$' "$WORK/kits/workspace/kit/adapter.conf")
eq "fixture: the workspace mock's kit has one user mode" "$n_user" 1
n_user=$(grep -cE '^VERIFY_KIT_MODES=.*\|user$' "$WORK/kits/web/kit/adapter.conf")
eq "fixture: the web copy has one user mode" "$n_user" 1

# ---- The user's own git aliases: the same names, bound to a refused expansion (BAD) or a harmless one (OKC) ----------
ALIAS_BAD="$WORK/gitconfig-bad" ALIAS_OKC="$WORK/gitconfig-ok"
printf '[alias]\n\tup = push\n\tsync = pull --rebase\n\ttidy = rebase -i\n\tquick = commit %s\n\tship-it = !git push origin HEAD\n' "$DN" > "$ALIAS_BAD"
printf '[alias]\n\tup = log --oneline\n\tsync = fetch\n\ttidy = status -s\n\tquick = commit -q\n\tship-it = !git status\n' > "$ALIAS_OKC"
eq "fixture: the scratch alias up is push" "$(GIT_CONFIG_GLOBAL=$ALIAS_BAD git config --get alias.up)" push
eq "fixture: the scratch alias quick holds the hook-skip option" "$(GIT_CONFIG_GLOBAL=$ALIAS_BAD git config --get alias.quick)" "commit $DN"

# ---- The run --------------------------------------------------------------------------------------------------------
NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P with the kit $A, output in $out, exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
spec_files() {  # spec_files <specs dir> <verify>: requirements and a one-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- verify: `%s`\n- goal: succeeds normally\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' "$2" > "$1/$SLUG/plan.md"
}
approve_spec() {
  (cd "$P" && KIT_ADAPTER="$A" "$KST" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KST" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KST" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
# place <mock>: a scratch checkout of that mock under $WORK/<mock> with an approved spec and an approved overlay, the
# kit being the scratch copy; sets P, A, R, SHIP, TW (a task worktree of R on task/T1) and GUARD_CMD/GATE_CMD.
place() {
  local m=$1 r s ov
  A="$WORK/kits/$m/kit/adapter.conf"
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" "$BASE"; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    R=$P
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" "$BASE"; printf '.agent/\n.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    R="$P/src/pkga"
  fi
  for s in "preflight $SLUG" "init $SLUG --budget 1h --delegation-file $WORK/deleg.md" dry-run overlay approve; do
    # shellcheck disable=SC2086  # the step's words
    hw $s
    code "fixture ($m): hawthorne $s" 0
  done
  SHIP=$(jq -r '.specs[0].ship' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json" 2>/dev/null)
  [[ -n "$SHIP" && "$SHIP" != null && "$SHIP" != "$BASE" ]] && ok || { out=$SHIP; bad "fixture ($m): the run names a ship branch"; }
  ov="$P/.agent/hawthorne/settings.json"
  GUARD_CMD=$(jq -r '[.hooks.PreToolUse[]?.hooks[]?.command | select(test("hawthorne-guard"))][0] // empty' "$ov" 2>/dev/null)
  GATE_CMD=$(jq -r '[.hooks.PermissionRequest[]?.hooks[]?.command | select(test("hawthorne-gate"))][0] // empty' "$ov" 2>/dev/null)
  [[ "$GUARD_CMD" == *"/hooks/hawthorne-guard.sh"* ]] && ok || { out="overlay $ov: '$GUARD_CMD'"; bad "fixture ($m): the overlay names the run guard"; }
  [[ "$GATE_CMD" == *"/hooks/hawthorne-gate.sh"* ]] && ok || { out="overlay $ov: '$GATE_CMD'"; bad "fixture ($m): the overlay names the gate"; }
  TW="$R/.claude/worktrees/t1"
  git -C "$R" worktree add -q -b task/T1 "$TW" >/dev/null 2>&1
  eq "fixture ($m): the task worktree is on task/T1" "$(git -C "$TW" symbolic-ref --short HEAD 2>/dev/null)" task/T1
}
on_branch() {  # on_branch <repo> <branch>: switch to it, creating it from HEAD the first time
  git -C "$1" switch -q "$2" 2>/dev/null || git -C "$1" switch -qc "$2"
}

# ---- The hooks, run as the overlay names them, fed as Claude Code feeds them ----------------------------------------
# hooks <cwd> <command>: the guard and the gate at once, each under a $TMO s timeout, with CLAUDE_PROJECT_DIR the run's
# checkout and HENV (a GIT_CONFIG_GLOBAL, say) in its environment. The guard's stdout and stderr in $gout and its exit
# in $grc; the gate's in $tout. Files are per mock ($MK), since the two mocks run side by side.
HENV=()
hooks() {
  local f="$WORK/hk-$MK"
  jq -cn --arg c "$2" --arg d "$1" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' > "$f.in.json"
  ( cd "$1" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" ${HENV[@]+"${HENV[@]}"} timeout -k 2 "$TMO" bash -c "$GUARD_CMD" \
      < "$f.in.json" > "$f.guard" 2>&1; echo "$?" > "$f.guard.rc" ) &
  ( cd "$1" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" ${HENV[@]+"${HENV[@]}"} timeout -k 2 "$TMO" bash -c "$GATE_CMD" \
      < "$f.in.json" > "$f.gate" 2>&1 ) &
  wait
  gout=$(<"$f.guard") grc=$(<"$f.guard.rc") tout=$(<"$f.gate")
  if (( SHOW )); then printf '\n$ hooks: %s  (in %s)\nguard, exit %s: %s\ngate: %s\n' "${2:0:200}" "$1" "$grc" "${gout:0:400}" "${tout:0:400}"; fi
  return 0
}
parses() {  # parses <label> <command>: bash -n accepts it
  local o
  if o=$(bash -n -c "$2" 2>&1); then ok; else out=$o; bad "$1: fixture: bash parses: $2"; fi
}
refused() {  # refused <label> <cwd> <command> [<the reason, or "" for any>]
  local f0=$fail p0=$pass
  parses "$1" "$3"
  hooks "$2" "$3"
  out=$gout rc=$grc
  code "$1 [guard]: refused, exit 2: $3" 2
  hasF "$1 [guard]: the run guard's prefix: $3" "$PREFIX"
  hasF "$1 [guard]: a reason: $3" "$NEVER: ${4:-}"
  out=$tout
  hasF "$1 [gate]: denied: $3" '"behavior":"deny"'
  hasF "$1 [gate]: as something a run never does: $3" "$NEVER: ${4:-}"
  tally "$f0" "$p0"
}
allowed() {  # allowed <label> <cwd> <command>: the guard passes it; the gate doesn't refuse it as something a run never does
  local f0=$fail p0=$pass
  parses "$1" "$3"
  hooks "$2" "$3"
  out=$gout rc=$grc
  code "$1 [guard]: passes, exit 0: $3" 0
  hasntF "$1 [guard]: no reason printed: $3" "$PREFIX"
  out=$tout
  hasF "$1 [gate]: answers: $3" '"behavior":'
  hasntF "$1 [gate]: not refused as something a run never does: $3" "$NEVER"
  tally "$f0" "$p0"
}
MENTIONS=()
mention() {  # mention <label> <cwd> <commit line>: a shape-S commit naming it: the guard passes it and the gate approves
  local f0=$fail p0=$pass
  MENTIONS+=("$3")
  parses "$1" "$3"
  hooks "$2" "$3"
  out=$gout rc=$grc
  code "$1 [guard]: passes, exit 0: $3" 0
  hasntF "$1 [guard]: no reason printed: $3" "$PREFIX"
  out=$tout
  hasF "$1 [gate]: approved: $3" '"behavior":"allow"'
  tally "$f0" "$p0"
}
msg() {  # msg <text>: $MSG, a commit line whose message is <text>, quoted with whichever quote it doesn't hold
  if [[ "$1" == *"'"* ]]; then MSG="git commit -m \"docs: $1 is refused now\""; else MSG="git commit -m 'docs: $1 is refused now'"; fi
}
# trio <label> <cwd> <refused> <twin> <mention text, or "" for the refused line itself> [<reason>]
trio() {
  local t=$5
  [[ -n "$t" ]] || t=$3
  refused "$1, refused" "$2" "$3" "${6:-}"
  allowed "$1, its twin" "$2" "$4"
  msg "$t"; mention "$1, a message that merely mentions it" "$2" "$MSG"
}

# =====================================================================================================================
# The cases (@G@: git push; its twin git status)
# =====================================================================================================================
R5_W=(  # R5's wrappers, as requirements.md lists them
  'nice @G@' 'ionice @G@' 'setsid @G@' 'stdbuf -o L @G@' 'chrt -o 0 @G@' 'taskset 0x1 @G@' 'flock /tmp/l @G@'
  'timeout -k 1 5 @G@' 'env -u X @G@' 'env -i @G@' '! @G@'
  'if @G@; then :; fi' 'if true; then @G@; fi' 'if false; then :; elif @G@; then :; fi' 'if false; then :; else @G@; fi'
  'for x in 1; do @G@; done' 'while @G@; do break; done' 'until @G@; do break; done'
)
R11_W=(  # R11's additions to kg (design §2 G-2, and the S2c re-review's finding 2), the push in the hook's place
  'timeout -s KILL 5 @G@' 'nice -n 5 @G@' 'ionice -c 3 @G@' 'chrt -f 1 @G@' 'taskset -c 0 @G@' 'flock -w 1 f @G@'
  '/usr/bin/env @G@' '/opt/tools/nice @G@' 'coproc @G@' 'unshare -r @G@' '2>/dev/null @G@' '</tmp/p @G@'
  'sudo -u root @G@' 'exec -a x @G@' 'flock -w 5 /tmp/l @G@' 'ionice -c 2 @G@' 'printf x | xargs -n 1 @G@'
  '/usr/bin/nice @G@' '/usr/bin/time -p @G@' 'builtin eval @G@'
  '${x-} @G@' '$x @G@' '${x:-} @G@' 'true; $x @G@'
)
declare -A R5_MENTION=(  # a line holding a separator or a bang gets its own words; any other is mentioned as it is
  ['! @G@']='a bang before git push'
  ['if @G@; then :; fi']='if git push fails, park'
  ['if true; then @G@; fi']='then git push'
  ['if false; then :; elif @G@; then :; fi']='elif git push'
  ['if false; then :; else @G@; fi']='else git push'
  ['for x in 1; do @G@; done']='do git push'
  ['while @G@; do break; done']='while git push'
  ['until @G@; do break; done']='until git push'
  ['printf x | xargs -n 1 @G@']='xargs -n 1 git push'
  ['builtin eval @G@']='builtin eval, then git push'
  ['true; $x @G@']='true then $x git push'
)
R6_S=(  # R6's git spellings (@V@: the subcommand)
  "'git' @V@" '"git" @V@' "g''it @V@" '/usr/bin/git @V@' '/opt/git/bin/git @V@'
  'git -p @V@' 'git -P @V@' 'git --no-pager @V@' 'git --git-dir .git @V@' 'git --work-tree . @V@' 'git --namespace x @V@'
  'git -C "a b" @V@' "git -C 'a b' @V@"
)
# subcommand | its twin | the reason
R6_V=( "push|status|pushing" "rebase main|log main|rewriting history" "commit $DN -m x|commit -q -m x|skipping git hooks" )
R6_E=(  # < and > end the command (HW_E); refused | twin | reason
  "git push>/dev/null|git status>/dev/null|pushing"
  "git push</dev/null|git status</dev/null|pushing"
  "git rebase>/dev/null main|git log>/dev/null main|rewriting history"
  "git commit $DN>/dev/null -m x|git commit -q>/dev/null -m x|skipping git hooks"
  "git commit -m x $DN>/dev/null|git commit -m x -q>/dev/null|skipping git hooks"
  "git commit $DN</dev/null -m x|git commit -q</dev/null -m x|skipping git hooks"
  "git commit -q${DN#-}>/dev/null -m x|git commit -qv>/dev/null -m x|skipping git hooks"
)
INLINE_A=(  # an inline alias rebase | twin
  "git -c alias.up=rebase up main|git -c alias.up=log up main"
  "git -c alias.tidy='rebase -i' tidy main|git -c alias.tidy='status -s' tidy main"
  "git -c core.pager=cat -c alias.re=rebase re main|git -c core.pager=cat -c alias.re=log re main"
)
USER_A=( 'git up' 'git up origin HEAD' 'git sync' 'git tidy main' 'git quick -m x' 'git ship-it' )
SCHED=(  # @V@: the verb line; @T@: its twin's
  'systemd-run --user @V@' "at now <<< '@V@'" "echo '@V@' | at now" "echo '@V@' | batch" "echo '* * * * * @V@' | crontab -"
)
SCHED_M=( 'systemd-run --user @V@' 'at now with @V@ on stdin' 'echo @V@ into at now' 'batch with @V@ on stdin'
  'crontab - with @V@ in it' )
VERBS=( "$HWN start" "$MBN start" )
VTWIN=( "$HWN status" "$MBN status" )

# ---- The mentions, against 0.6.1's policy (R9 would oblige the new policy to refuse what 0.6.1 refuses) -------------
old_check() {  # old_check: each mention, in 0.6.1's hw_forbidden; a refusal other than R1's two entries fails
  local f="$WORK/mentions.txt" res line
  printf '%s\0' "${MENTIONS[@]}" > "$f"
  res=$(KIT_ADAPTER="$A" bash -c '
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$2" || exit 3
    while IFS= read -r -d "" l; do
      if why=$(hw_forbidden "$l"); then printf "%s\t%s\n" "$why" "$l"; fi
    done < "$3"; echo END' _ "$CORE" "$FIXTURE" "$f" 2>&1)
  [[ "$res" == *END ]] && ok || { out=$res; bad "fixture: 0.6.1's policy reads the mentions"; return; }
  while IFS= read -r line; do
    [[ "$line" == END || -z "$line" ]] && continue
    case "${line%%$'\t'*}" in
      "skipping git hooks"|"amending a commit") ok ;;
      *) out=$line; bad "fixture: 0.6.1 refuses this mention for something other than R1's entries" ;;
    esac
  done <<<"$res"
}

# =====================================================================================================================
# Each mock, the two side by side: run_mock <mock> runs in its own subshell and leaves its counts, its groups' counts
# and its mentions in $WORK/res-<mock>, groups-<mock> and mentions-<mock>; its report goes to log-<mock>.
# =====================================================================================================================
run_mock() {
  local m=$1 g
  MK=$m pass=0 fail=0 GORDER=() MENTIONS=()
  GFAIL=() GRUN=()
  place "$m"
  if [[ $m == web ]]; then UM=sign-off PM=tally; else UM=approve-config PM=baseline; fi
  KD="$WORK/kits/$m/kit"
  US="$KD/mode-$UM.sh" PS="$KD/mode-$PM.sh"
  [[ -x "$US" && -x "$PS" ]] && ok || { out="$US $PS"; bad "fixture ($m): the scratch kit's mode scripts exist"; }

  # Everything but R4 runs from the run's checkout on the ship branch, so the base check is never what refuses.
  on_branch "$R" "$SHIP"
  eq "fixture ($m): the run's repo is on the ship branch" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$SHIP"

  # ---- R5: the wrappers before git push --------------------------------------------------------------------------
  group R5
  for w in "${R5_W[@]}" "${R11_W[@]}"; do
    t=${R5_MENTION[$w]-}
    [[ -n "$t" ]] || t=${w//@G@/git push}
    trio "R5 ($m): $w" "$R" "${w//@G@/git push}" "${w//@G@/git status}" "$t" pushing
  done

  # ---- R6: git spellings, and < > ending the command --------------------------------------------------------------
  group R6
  for s in "${R6_S[@]}"; do
    for v in "${R6_V[@]}"; do
      IFS='|' read -r sub tw why <<<"$v"
      trio "R6 ($m): $s" "$R" "${s//@V@/$sub}" "${s//@V@/$tw}" "" "$why"
    done
  done
  for e in "${R6_E[@]}"; do
    IFS='|' read -r c tw why <<<"$e"
    trio "R6 ($m): HW_E < or >" "$R" "$c" "$tw" "" "$why"
  done

  # ---- R6: aliases -------------------------------------------------------------------------------------------------
  group R6a
  for e in "${INLINE_A[@]}"; do
    trio "R6 ($m): an inline alias rebase" "$R" "${e%%|*}" "${e#*|}" ""
  done
  for c in "${USER_A[@]}"; do
    HENV=("GIT_CONFIG_GLOBAL=$ALIAS_BAD")
    refused "R6 ($m): a user alias to push, pull, rebase or commit $DN (GIT_CONFIG_GLOBAL)" "$R" "$c"
    msg "$c"; mention "R6 ($m): a message that merely mentions the alias" "$R" "$MSG"
    HENV=("GIT_CONFIG_GLOBAL=$ALIAS_OKC")
    allowed "R6 ($m): the same alias name bound to a harmless expansion" "$R" "$c"
  done
  HENV=()

  # ---- R7: the user's own commands behind a scheduler --------------------------------------------------------------
  group R7
  for i in "${!SCHED[@]}"; do
    for j in "${!VERBS[@]}"; do
      f=${SCHED[i]} v=${VERBS[j]}
      trio "R7 ($m): ${f//@V@/$v}" "$R" "${f//@V@/$v}" "${f//@V@/${VTWIN[j]}}" "${SCHED_M[i]//@V@/$v}"
    done
  done

  # ---- R8: the kit's user verify mode, by name and by script path -------------------------------------------------
  group R8
  for c in "agent-verify $UM" "agent-verify $UM --yes" "$CORE/bin/agent-verify $UM" "/usr/local/bin/agent-verify $UM" \
           "env -u CLAUDECODE agent-verify $UM" "cd $R && agent-verify $UM" "$US" "$US --yes" "\"$US\"" "bash $US"; do
    refused "R8 ($m): the user's verify mode $UM" "$R" "$c"
  done
  for c in "agent-verify fast" "agent-verify full" "agent-verify $PM" "$CORE/bin/agent-verify $PM" "$PS" "bash $PS"; do
    allowed "R8 ($m): a core mode, the plain kit mode $PM or its script" "$R" "$c"
  done
  msg "agent-verify $UM"; mention "R8 ($m): a message that merely mentions the user's mode" "$R" "$MSG"

  # ---- R4: the directories a line names literally, from the task worktree -----------------------------------------
  group R4
  for (( i = 1; i <= 33; i++ )); do mkdir -p "$TW/d$i"; done
  R4_L=(
    "pushd $R && git merge task/T1"
    "pushd \"$R\" && git cherry-pick task/T1"
    "true && cd $R && git revert HEAD"
    "git --git-dir $R/.git merge task/T1"
    "git --git-dir=$R/.git --work-tree=$R commit -m x"
    "git --work-tree $R --git-dir $R/.git am x.patch"
    "git -C $TW status && git -C $R merge task/T1"
    "(cd '$R'; git merge task/T1)"
  )
  on_branch "$R" "$BASE"
  eq "fixture ($m): the run's repo is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  for c in "${R4_L[@]}"; do refused "R4 ($m, checkout on $BASE): a directory named literally" "$TW" "$c" "$BASE_L"; done
  mention "R4 ($m, checkout on $BASE): a message that merely mentions one" "$TW" "git commit -m 'docs: pushd $R then git merge is refused now'"
  on_branch "$R" "$SHIP"
  for c in "${R4_L[@]}"; do allowed "R4 ($m, checkout on the ship branch): its twin" "$TW" "$c"; done
  P33="" P32=""
  for (( i = 1; i <= 33; i++ )); do P33+="pushd $TW/d$i && "; (( i <= 32 )) && P32+="pushd $TW/d$i && "; done
  C33="git" C32="git"
  for (( i = 1; i <= 33; i++ )); do C33+=" -C $TW/d$i"; (( i <= 32 )) && C32+=" -C $TW/d$i"; done
  refused "R4 ($m, checkout on the ship branch): 33 pushd directories before a merge, past the cap" "$TW" "${P33}git merge task/T1"
  allowed "R4 ($m, checkout on the ship branch): its twin, 32 pushd directories" "$TW" "${P32}git merge task/T1"
  refused "R4 ($m, checkout on the ship branch): 33 -C directories on a merge, past the cap" "$TW" "$C33 merge task/T1"
  allowed "R4 ($m, checkout on the ship branch): its twin, 32 -C directories" "$TW" "$C32 merge task/T1"
  mention "R4 ($m): a message that merely mentions 33 directories" "$TW" "git commit -m 'docs: a merge after 33 pushd directories is refused now'"
  on_branch "$R" "$BASE"

  : > "$WORK/groups-$m"
  for g in "${GORDER[@]}"; do printf '%s %s %s\n' "$g" "${GFAIL[$g]}" "${GRUN[$g]}" >> "$WORK/groups-$m"; done
  printf '%s\0' "${MENTIONS[@]}" > "$WORK/mentions-$m"
  printf '%s %s\n' "$pass" "$fail" > "$WORK/res-$m"
}
for m in web workspace; do ( run_mock "$m" ) > "$WORK/log-$m" 2>&1 & done
wait
MENTIONS=()
for m in web workspace; do
  cat "$WORK/log-$m"
  if [[ -s "$WORK/res-$m" ]] && read -r mp mf < "$WORK/res-$m"; then
    pass=$((pass + mp)) fail=$((fail + mf))
  else
    out=$(tail -n 20 "$WORK/log-$m"); bad "fixture ($m): the mock's cases ran to the end"
  fi
  if [[ -f "$WORK/groups-$m" ]]; then
    while read -r g gf gr; do
      group "$g"; GFAIL[$g]=$(( GFAIL[$g] + gf )); GRUN[$g]=$(( GRUN[$g] + gr ))
    done < "$WORK/groups-$m"
  fi
  [[ -f "$WORK/mentions-$m" ]] && mapfile -t -d '' -O "${#MENTIONS[@]}" MENTIONS < "$WORK/mentions-$m"
done

group fixture
f0=$fail p0=$pass
(( ${#MENTIONS[@]} > 200 )) && ok || { out="${#MENTIONS[@]} mentions"; bad "fixture: both mocks' mentions were collected"; }
old_check
tally "$f0" "$p0"

for g in "${GORDER[@]}"; do printf '# group %s: %s failing of %s\n' "$g" "${GFAIL[$g]}" "${GRUN[$g]}"; done
finish
