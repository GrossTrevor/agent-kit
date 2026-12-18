#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal scripts, markdown and the child bash's $1
# core-hawthorne-fold T4 (R3, R12, R13, R14, R19, R20; D-1 A): raw rebase is refused in a run for every kit, labelled
# "rewriting history (use hawthorne fold)", and only RUN_FOLD_FIXUPS=on puts `hawthorne fold *` in the overlay.
# On scratch copies of both mocks (the web mock, one repo on branch trunk; the workspace mock, repos under src/ on
# trunk), each with a scratch run made as tests/test-hawthorne-decide-floor.sh makes one (preflight, then init) for a
# fixed two-task spec, and three kits: the mock as committed (RUN_FOLD_FIXUPS=off), the line removed, and =on appended.
# - The run guard is fed as tests/stub-claude.sh's guard() feeds it ($CORE/hooks/hawthorne-guard.sh, JSON on stdin).
#   Every refused case sits next to an allowed twin that differs only in the checked part (R14: both sides).
#   - Refused, "rewriting history" in the reason: twelve spellings of a raw rebase in command position, each on the
#     ship branch, on a task branch and on a branch that isn't the base, with the default kit and with `on`.
#   - Still refused, each with its own 0.5.0 label: --amend, the hook-skipping option (both spellings, built from
#     pieces below), core.hooksPath, push, pull. hw_touches_base still names the base for a rebase on the base.
#   - Passing: a commit message, an echo, a file name and a grep that only mention the rebase, and hawthorne fold.
# - hawthorne lint-overlay and overlay --add refuse a rebase rule, saying "rewriting history"; kit-info forbidden
#   lists the entry as the core's, and still the push entry.
# - R3: with off (as committed, and the line removed) the dry run and the overlay's allow list equal
#   tests/fixtures/hawthorne-overlay-0.5.0.txt byte for byte and hold no hawthorne fold; with on, the dry run lists
#   hawthorne fold x (rule body hawthorne fold *, a rule the overlay takes) and is otherwise the fixture's table, the
#   allow list is the fixture's plus exactly Bash(hawthorne fold *), and that overlay passes lint-overlay.
#   The fixture holds this machine's settings files only: with a managed settings file in /etc/claude-code, the
#   fixture comparisons print # SKIP and the renders are compared with each other instead.
# RENDER_FIXTURE=<file> appends the default kit's sections to <file> in the fixture's format (how the fixture is made).
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK_L=$WORK
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
CORE_P=$(cd "$CORE" && pwd -P) || exit 2
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-info" KST="$CORE/bin/kit-status" GUARD="$CORE/hooks/hawthorne-guard.sh"
FIX="$CORE/tests/fixtures/hawthorne-overlay-0.5.0.txt"
SLUG=fold-demo
RW='rewriting history (use hawthorne fold)'
RW_ERE='rewriting history \(use hawthorne fold\)'
FOLD_RULE='Bash(hawthorne fold *)'
# The hook-skipping option in both spellings, from pieces, so no command line of the test's author holds it.
NV="--no-""verify" DN="-""n"

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
# One ask rule, one allow rule and the sandbox on, so the dry run shows each outcome and the overlay leaves some out.
printf '%s\n' '{"permissions": {"ask": ["Bash(git commit *)"], "allow": ["Bash(kit-status decision list *)"]},' \
  ' "sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
MANAGED=0
[[ -e /etc/claude-code/managed-settings.json || -e /etc/claude-code/managed-settings.d ]] && MANAGED=1

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
skip() { printf '# SKIP %s\n' "$1"; }
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
NOW=1893456000
hw() {  # hw <adapter> <args...>: hawthorne from $P, stdout and stderr in $out, the exit in $rc
  local a=$1; shift
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$a" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
hw_to() {  # hw_to <adapter> <stdout file> <args...>: hawthorne from $P, stdout to the file, stderr in $out
  local a=$1 f=$2; shift 2
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$a" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1 >"$f"); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s > %s  (in %s)\n%s\n[stderr] %s\nexit %s\n' "$*" "$f" "$P" "$(cat "$f")" "$out" "$rc"; fi
  return 0
}
spec_files() {  # spec_files <specs dir> <verify of T1> <verify of T2>: requirements and a two-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `%s`\n\n### T2\n- `goal`: succeeds normally\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n| T2 | S | T1 | - | succeeds normally |\n' "$2" "$3" > "$1/$SLUG/plan.md"
}
approve() {  # init, sync and approve the spec in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KST" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KST" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KST" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
# place <mock> <adapter>: a scratch checkout of that mock with an approved two-task spec and a run; sets P, A, R, J, RUN
# R is the repo the guard cases run in (the web repo itself, or the workspace's src/pkga); R2 is a second one.
place() {
  local m=$1 r; A=$2
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src" "$P/docs"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '# notes\n' > "$P/docs/git-rebase.md"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast' 'mock-verify fast && make check-demo'; approve
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    R=$P R2=$P
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick' 'ws-verify quick && make -C src/pkga check'; approve
    R="$P/src/pkga" R2="$P/src/pkgb"
  fi
  hw "$A" preflight "$SLUG"
  code "fixture ($m): preflight passes" 0
  hw "$A" init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($m): init makes the run" 0
  RUN=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  J="$P/.agent/hawthorne/run-$RUN.json"
  if [[ -n "$RUN" && -f "$J" ]]; then ok; else out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($m): the run file exists"; fi
}

# ---- The fixture: @WORK@, @CORE@ and @RUN@ for what changes between machines and runs ------------------------------
norm() {  # norm <file>: the file, with $WORK and $CORE (both spellings) and the run id replaced, in place
  N_WP=$WORK N_WL=$WORK_L N_CP=$CORE_P N_CL=$CORE N_RUN=$RUN awk '
    function rep(s, a, b,   i, o) { o = ""; if (a == "") return s
      while ((i = index(s, a)) > 0) { o = o substr(s, 1, i - 1) b; s = substr(s, i + length(a)) }
      return o s }
    { $0 = rep($0, ENVIRON["N_WP"], "@WORK@"); $0 = rep($0, ENVIRON["N_WL"], "@WORK@")
      $0 = rep($0, ENVIRON["N_CP"], "@CORE@"); $0 = rep($0, ENVIRON["N_CL"], "@CORE@")
      $0 = rep($0, ENVIRON["N_RUN"], "@RUN@"); print }' "$1" > "$1.n" && mv "$1.n" "$1"
}
section() {  # section <mock> <part> <out file>: that section of the fixture, byte for byte; fails when it's missing
  awk -v h="@@ $1 $2" 'on && /^@@ / { exit } on { print } $0 == h { on = 1; found = 1 } END { exit !found }' "$FIX" > "$3"
}
same() {  # same <label> <got file> <wanted file>
  if cmp -s "$2" "$3"; then ok; else out=$(diff "$3" "$2" | head -n 30); bad "$1"; fi
}
outcome_of() {  # outcome_of <rule body> <dry-run.tsv>: the dry run's outcome for that rule body
  awk -F'\t' -v b="$1" '$1 == b { print $2; exit }' "$2"
}

# ---- The run guard, as tests/stub-claude.sh's guard() feeds it ------------------------------------------------------
guard() {  # guard <adapter> <cwd> <command>: the guard's stderr in $out, its exit in $rc
  out=$(cd "$2" && jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | env KIT_ADAPTER="$1" "$GUARD" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ guard %s  (in %s)\n%s\nexit %s\n' "$3" "$2" "$out" "$rc"; fi
  return 0
}
touches() {  # touches <adapter> <command>: policy.sh's hw_touches_base in $R, base trunk, as the guard sources it
  out=$(cd "$R" && KIT_ADAPTER="$1" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/hawthorne/policy.sh" && hw_touches_base "$2" "$3" trunk' _ "$CORE" "$2" "$R" 2>&1); rc=$?
  return 0
}
refused_as() {  # refused_as <label> <adapter> <cwd> <command> <reason, literal>
  guard "$2" "$3" "$4"
  code "$1: refused, exit 2" 2
  hasF "$1: the reason" "a run never does this: $5"
}
passes() {  # passes <label> <adapter> <cwd> <command>
  guard "$2" "$3" "$4"
  code "$1: passes, exit 0" 0
  hasntF "$1: no reason printed" "Blocked by the Hawthorne run guard"
}

# Raw rebase in command position, and each one's twin: the same text with the subcommand changed.
RB=( 'git rebase main' 'git rebase -i HEAD~2' 'git rebase --autosquash x' 'git rebase --abort' 'git -C sub rebase x'
  'git -c a=b rebase x' 'git --no-pager rebase x' 'true && git rebase x' 'true; git rebase x' 'env git rebase x'
  "bash -c 'git rebase x'" 'GIT_SEQUENCE_EDITOR=: git rebase -i x' )
twin() { printf '%s\n' "${1/rebase/log}"; }
# Still refused with their own 0.5.0 labels, and each one's twin.
ST=( 'git commit --amend' "git commit $NV -m x" "git commit $DN -m x" 'git -c core.hooksPath=/x commit -m x' 'git push' 'git pull' )
ST_L=( 'amending a commit' 'skipping git hooks' 'skipping git hooks' 'skipping git hooks' 'pushing'
  'pulling (it changes the branch from a remote)' )
ST_T=( 'git commit -m x' 'git commit --verify -m x' 'git commit -q -m x' 'git -c core.editor=/x commit -m x' 'git status' 'git fetch' )
# Mentions, not commands; and the verb itself.
PASS=( 'git commit -m "fix: git rebase is refused now"' 'echo git rebase' 'cat docs/git-rebase.md'
  'grep -n rebase lib/hawthorne/policy.sh' 'hawthorne fold x' 'hawthorne fold x --repo pkga' )
eq "fixture: the twelve raw rebase spellings" "${#RB[@]}" 12
for c in "${RB[@]}"; do
  t=$(twin "$c")
  [[ "$t" != "$c" && "$t" != *rebase* ]] && ok || { out="$c -> $t"; bad "fixture: the twin of '$c' differs only in the subcommand"; }
done

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  KD=$(mkkit "$m-def" "$m")
  KN=$(mkkit "$m-none" "$m"); sed -i '/^RUN_FOLD_FIXUPS=/d' "$KN"
  KO=$(mkkit "$m-on" "$m" RUN_FOLD_FIXUPS=on)
  out=$(cat "$CORE/tests/mocks/$m/kit/adapter.conf"); has "fixture ($m): the mock as committed says RUN_FOLD_FIXUPS=off" '^RUN_FOLD_FIXUPS=off$'
  out=$(cat "$KN"); hasnt "fixture ($m): the scratch copy has no RUN_FOLD_FIXUPS line" '^RUN_FOLD_FIXUPS='
  for k in "$KD" "$KN" "$KO"; do
    out=$(cd "$WORK" && KIT_ADAPTER="$k" "$KS" get RUN_FOLD_FIXUPS 2>&1)
    want=off; [[ "$k" == "$KO" ]] && want=on
    eq "fixture ($m): kit-info get RUN_FOLD_FIXUPS is $want in ${k#"$WORK"/}" "$out" "$want"
  done
  place "$m" "$KD"

  # ---- R3: the dry run and the overlay, with off (two ways) and with on ----------------------------------------------
  for v in def none on; do
    case "$v" in def) k=$KD ;; none) k=$KN ;; on) k=$KO ;; esac
    hw_to "$k" "$WORK/$m-$v.dry" dry-run
    code "R3 ($m, $v): the dry run" 0
    cp "$P/.agent/hawthorne/dry-run.tsv" "$WORK/$m-$v.tsv"
    hw "$k" overlay
    code "R3 ($m, $v): the overlay is written" 0
    jq -r '.permissions.allow[]' "$P/.agent/hawthorne/settings.json" > "$WORK/$m-$v.allow"
    cp "$P/.agent/hawthorne/settings.json" "$WORK/$m-$v.overlay.json"
    norm "$WORK/$m-$v.dry"; norm "$WORK/$m-$v.allow"
  done
  if [[ -n "${RENDER_FIXTURE:-}" ]]; then
    (( MANAGED == 0 )) || { echo "Bail out! a managed settings file in /etc/claude-code would go into the fixture"; exit 2; }
    { printf '@@ %s dry-run\n' "$m"; cat "$WORK/$m-def.dry"; printf '@@ %s allow\n' "$m"; cat "$WORK/$m-def.allow"; } >> "$RENDER_FIXTURE"
  fi
  if (( MANAGED )) || [[ -n "${RENDER_FIXTURE:-}" ]]; then
    skip "R3 ($m): the fixture comparisons (a managed settings file is present, or the fixture is being written); the default kit's render is the reference"
    cp "$WORK/$m-def.dry" "$WORK/$m-ref.dry"; cp "$WORK/$m-def.allow" "$WORK/$m-ref.allow"
  else
    section "$m" dry-run "$WORK/$m-ref.dry" && ok || { out=""; bad "fixture: $FIX has a '@@ $m dry-run' section"; }
    section "$m" allow "$WORK/$m-ref.allow" && ok || { out=""; bad "fixture: $FIX has a '@@ $m allow' section"; }
    out=$(cat "$WORK/$m-ref.allow"); has "fixture ($m): the 0.5.0 allow list has the lead's loop" '^Bash\(hawthorne halt \*\)$'
    same "R3 ($m): with RUN_FOLD_FIXUPS=off as committed, the dry run is 0.5.0's, byte for byte" "$WORK/$m-def.dry" "$WORK/$m-ref.dry"
    same "R3 ($m): with RUN_FOLD_FIXUPS=off as committed, the allow list is 0.5.0's" "$WORK/$m-def.allow" "$WORK/$m-ref.allow"
  fi
  same "R3 ($m): with the line removed, the dry run is 0.5.0's, byte for byte" "$WORK/$m-none.dry" "$WORK/$m-ref.dry"
  same "R3 ($m): with the line removed, the allow list is 0.5.0's" "$WORK/$m-none.allow" "$WORK/$m-ref.allow"
  for v in def none; do
    out=$(cat "$WORK/$m-$v.dry" "$WORK/$m-$v.allow" "$WORK/$m-$v.tsv")
    hasntF "R3 ($m, $v): no hawthorne fold in the dry run or the overlay" 'hawthorne fold'
  done
  # With on: the row, the rule, and nothing else changed.
  out=$(cat "$WORK/$m-on.dry")
  has "R3 ($m, on): the dry run lists hawthorne fold x" '^hawthorne fold x +(sandboxed|prompt) '
  o=$(outcome_of 'hawthorne fold *' "$WORK/$m-on.tsv")
  case "$o" in sandboxed|prompt) ok ;; *) out=$(cat "$WORK/$m-on.tsv"); bad "R3 ($m, on): the dry run's rule is hawthorne fold *, one the overlay takes (outcome '$o')" ;; esac
  eq "R3 ($m, on): hawthorne fold * gets the outcome the lead's other loop rules get" "$o" "$(outcome_of 'hawthorne halt *' "$WORK/$m-on.tsv")"
  out=$(awk -F'\t' '$1 == "hawthorne fold *" { print $4 }' "$WORK/$m-on.tsv")
  eq "R3 ($m, on): with its reason" "$out" "fold the night's fixup commits"
  grep -v '^hawthorne fold x ' "$WORK/$m-on.dry" | grep -v '^would prompt: ' > "$WORK/$m-on.rest"
  grep -v '^would prompt: ' "$WORK/$m-ref.dry" > "$WORK/$m-ref.rest"
  same "R3 ($m, on): without the fold row and the counts, the dry run is 0.5.0's" "$WORK/$m-on.rest" "$WORK/$m-ref.rest"
  jq -Rrn --arg f "$FOLD_RULE" '[inputs] + [$f] | unique | .[]' "$WORK/$m-ref.allow" > "$WORK/$m-want-on.allow"
  same "R3 ($m, on): the allow list is 0.5.0's plus exactly $FOLD_RULE" "$WORK/$m-on.allow" "$WORK/$m-want-on.allow"
  hw "$KO" lint-overlay "$WORK/$m-on.overlay.json"
  code "R3 ($m, on): the on overlay passes lint-overlay" 0
  has "R3 ($m, on): and says so" '^overlay ok: '

  # ---- R13: lint-overlay and overlay --add refuse a rebase rule ------------------------------------------------------
  for k in "$KD" "$KO"; do
    kn=${k#"$WORK"/kits/}; kn=${kn%%/*}
    jq '.permissions.allow += ["Bash(git rebase *)"]' "$WORK/$m-def.overlay.json" > "$WORK/$kn-lint-rb.json"
    jq '.permissions.allow += ["Bash(git log *)"]' "$WORK/$m-def.overlay.json" > "$WORK/$kn-lint-log.json"
    hw "$k" lint-overlay "$WORK/$kn-lint-rb.json"
    code "R13 ($kn): lint-overlay refuses an overlay allowing Bash(git rebase *)" 2
    has "R13 ($kn): as rewriting history" "REFUSED +Bash\(git rebase \*\): a run never does this: $RW_ERE"
    hw "$k" lint-overlay "$WORK/$kn-lint-log.json"
    code "R14 ($kn): its twin, the same overlay allowing Bash(git log *), passes" 0
    hw "$k" dry-run; hw "$k" overlay
    cp "$P/.agent/hawthorne/settings.json" "$WORK/$kn-before.json"
    hw "$k" overlay --add 'git rebase -i *'
    code "R13 ($kn): overlay --add 'git rebase -i *' is refused" 2
    hasF "R13 ($kn): as rewriting history" "Bash(git rebase -i *): a run never does this: $RW"
    same "R13 ($kn): and the overlay is unchanged" "$P/.agent/hawthorne/settings.json" "$WORK/$kn-before.json"
    hw "$k" overlay --add 'git log -p *'
    code "R14 ($kn): its twin, overlay --add 'git log -p *', is written" 0
    out=$(cd "$P" && KIT_ADAPTER="$k" "$KS" forbidden 2>&1)
    has "R12 ($kn): kit-info forbidden lists the entry as the core's" "^core	$RW_ERE	."
    has "R13 ($kn): and still the push entry" '^core	pushing	.'
    has "R13 ($kn): and still the amend entry" '^core	amending a commit	.'
  done

  # ---- R12, R13, R14: the run guard, on three branches, with off and with on -----------------------------------------
  base=trunk
  ship=$(jq -r '.specs[0].ship' "$J")
  [[ -n "$ship" && "$ship" != null && "$ship" != "$base" ]] && ok || { out=$(cat "$J"); bad "fixture ($m): the run names a ship branch"; }
  git -C "$R" switch -qc "$ship"; git -C "$R" switch -qc task/T1 "$ship"; git -C "$R2" switch -qc wip "$base"
  for st in ship task other; do
    case "$st" in
      ship) d=$R; git -C "$R" switch -q "$ship" ;;
      task) d=$R; git -C "$R" switch -q task/T1 ;;
      other) d=$R2; git -C "$R2" switch -q wip; [[ "$R2" == "$R" ]] || git -C "$R" switch -q "$base" ;;
    esac
    b=$(git -C "$d" symbolic-ref --short HEAD 2>&1)
    [[ "$b" != "$base" ]] && ok || { out=$b; bad "fixture ($m, $st): the branch isn't the base"; }
    for k in "$KD" "$KO"; do
      kn=${k#"$WORK"/kits/}; kn=${kn%%/*}; L="$kn, on $b"
      for c in "${RB[@]}"; do
        refused_as "R12 ($L): $c" "$k" "$d" "$c" "$RW"
        passes "R14 ($L): its twin $(twin "$c")" "$k" "$d" "$(twin "$c")"
      done
      for c in "${PASS[@]}"; do passes "R13 ($L): a mention or the verb: $c" "$k" "$d" "$c"; done
      if [[ "$st" == ship ]]; then
        for i in "${!ST[@]}"; do
          refused_as "R13 ($L): still refused: ${ST[$i]}" "$k" "$d" "${ST[$i]}" "${ST_L[$i]}."
          hasntF "R13 ($L): not as rewriting history: ${ST[$i]}" "$RW"
          passes "R14 ($L): its twin ${ST_T[$i]}" "$k" "$d" "${ST_T[$i]}"
        done
      fi
    done
  done
  git -C "$R" switch -q "$base"; git -C "$R2" switch -q "$base"

  # ---- design §3: hw_touches_base still names the base for a rebase on the base --------------------------------------
  for k in "$KD" "$KO"; do
    kn=${k#"$WORK"/kits/}; kn=${kn%%/*}
    touches "$k" 'git rebase x'
    code "R13 ($kn): hw_touches_base on the base still refuses a rebase" 0
    hasF "R13 ($kn): naming the base" 'changing the base branch (trunk)'
    git -C "$R" switch -q "$ship"
    touches "$k" 'git rebase x'
    code "R14 ($kn): its twin, on $ship, isn't the base's business" 1
    eq "R14 ($kn): and says nothing" "$out" ""
    git -C "$R" switch -q "$base"
    guard "$k" "$R" 'git rebase x'
    code "R12 ($kn): the guard refuses a rebase on the base too" 2
  done
done

finish
