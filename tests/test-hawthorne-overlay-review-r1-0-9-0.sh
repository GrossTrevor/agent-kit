#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal rule bodies and stub scripts
# core-0-9-0-overlay, review r1's findings 1 to 5, each refusal beside its nearest neighbour that passes. On scratch
# checkouts and scratch kits of both mocks.
# The gate under OVERLAY_ASK_RULES=refuse (under allow, it approves in every case):
# - finding 1 (R13, R15): a settings file whose deny list is a string or a number doesn't hide the ask rules beside it.
#   What the gate answers there to a command no ask rule covers isn't pinned: the requirements don't fix it.
# - finding 4 (R13): an ask rule that matches the line as typed, `cd <dir> && ...`, denies it.
# - finding 5 (R15): a settings file in a directory the user can't search (mode 000 or 600; skipped as root, saying so)
#   denies; a directory that doesn't exist is the ordinary case, and is approved.
# The dry run, `hawthorne overlay --add` and the lint:
# - finding 2 (R17): a GUARD_HOOK entry that is a directory refuses every rule, the core's too, naming it.
# - finding 3 (R6, R7, R17): a list key with an item that can't be read ({{NOT_A_KEY}}) refuses, naming the key: every
#   rule for GUARD_HOOK; every rule outside the core's own for OVERLAY_STAR_PREFIXES and OVERLAY_RULE_REFUSE.
# Synthetic data only; no git history needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES GUARD_HOOK CLAUDE_PROJECT_DIR
unset OVERLAY_ALLOW_CANDIDATES GIT_DIR GIT_WORK_TREE
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status" GATE="$CORE/hooks/hawthorne-gate.sh"
SLUG=review-demo
CANT="can't be run"
LOCKED_DIR="" X="$WORK/managed"
# finish can't remove $WORK while a case's directory has no search permission
trap '[[ -z "$LOCKED_DIR" ]] || chmod 755 "$LOCKED_DIR" 2>/dev/null; [[ -n "${KEEP:-}" ]] || rm -rf "$WORK"' EXIT

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }

# ---- Stubs, settings and guards ----------------------------------------------------------------------------------------
mkdir -p "$HOME/.claude" "$WORK/guards"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
USR="$HOME/.claude/settings.json"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$USR"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
mkguard() {  # mkguard <path> <word>: a kit guard that blocks (exit 2) any line holding the word, as a kit's would
  printf '%s\n' '#!/usr/bin/env bash' 'cmd=$(jq -r ".tool_input.command // empty")' \
    "if grep -Eq '(^|[[:space:]])$2([[:space:]]|\$)' <<<\"\$cmd\"; then echo \"guard: no $2\" >&2; exit 2; fi" 'exit 0' > "$1"
  chmod 755 "$1"
}
GA="$WORK/guards/guard-alpha.sh" GD="$WORK/guards/guard-swapped"
mkguard "$GA" alpha-cmd

kit() {  # kit <name> <mock> [<line>...]: a scratch copy of a mock's kit, the keys under test out, these lines added
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  sed -i -E '/^(GUARD_HOOK|OVERLAY_STAR_PREFIXES|OVERLAY_RULE_REFUSE|OVERLAY_ASK_RULES)=/d' "$d/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}

# ---- The gate ----------------------------------------------------------------------------------------------------------
gate() {  # gate <adapter> <command>: the decision in $G (allow, deny or none)
  local o
  o=$(jq -cn --arg c "$2" --arg d "$R" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | (cd "$R" && env KIT_ADAPTER="$1" "$GATE") 2>"$WORK/gate.err")
  G=$(jq -r '.hookSpecificOutput.decision.behavior // "none"' <<<"$o" 2>/dev/null); G=${G:-none}
  out="gate on '$2': $o"$'\n'"[stderr] $(cat "$WORK/gate.err")"
}
is() { gate "$2" "$3"; [[ "$G" == "$4" ]] && ok || bad "$1: the gate answers $4 to '$3' (got $G)"; }

for m in web workspace; do
  if [[ "$m" == web ]]; then
    P="$WORK/gate-$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; R=$P
  else
    P="$WORK/gate-$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    new_git "$P/src/pkga" trunk; R="$P/src/pkga"
  fi
  mkdir -p "$P/.claude" "$P/.agent/hawthorne"
  printf '%s\n' '{"permissions": {"allow": ["Bash(mock-plain run)", "Bash(mock-ship now)", "Bash(git add *)"]}}' \
    > "$P/.agent/hawthorne/settings.json"
  WT="$R/.claude/worktrees/t1"
  run git -C "$R" worktree add -q -b task-t1 "$WT"
  code "fixture ($m): a task's worktree" 0
  KR=$(kit "$m-refuse" "$m" OVERLAY_ASK_RULES=refuse); KA=$(kit "$m-allow" "$m" OVERLAY_ASK_RULES=allow)
  PROJ="$P/.claude/settings.json"

  # Finding 1: a malformed deny list beside a valid ask list.
  ASK='"ask": ["Bash(mock-ship *)"]'
  for d in '"Bash(x)"' 7; do
    printf '%s\n' "{\"permissions\": {\"deny\": $d, $ASK}}" > "$PROJ"
    is "finding 1 ($m, refuse): deny is $d, and an ask rule covers it" "$KR" 'mock-ship now' deny
    is "finding 1 ($m, allow): deny is $d, and an ask rule covers it" "$KA" 'mock-ship now' allow
  done
  printf '%s\n' "{\"permissions\": {\"deny\": [\"Bash(x)\"], $ASK}}" > "$PROJ"
  is "finding 1 ($m, refuse): a well-formed deny, and an ask rule covers it" "$KR" 'mock-ship now' deny
  is "finding 1 ($m, refuse): a well-formed deny, and no ask rule covers it" "$KR" 'mock-plain run' allow
  is "finding 1 ($m, allow): a well-formed deny, and an ask rule covers it" "$KA" 'mock-ship now' allow

  # Finding 4: an ask rule on the line as typed.
  for a in 'cd *' 'cd * && git add *'; do
    jq -n --arg a "Bash($a)" '{permissions: {ask: [$a]}}' > "$PROJ"
    is "finding 4 ($m, refuse): the ask rule Bash($a)" "$KR" "cd $WT && git add x" deny
    is "finding 4 ($m, refuse): the ask rule Bash($a), a line without the cd" "$KR" 'git add x' allow
    is "finding 4 ($m, allow): the ask rule Bash($a)" "$KA" "cd $WT && git add x" allow
  done
  printf '%s\n' '{"permissions": {"ask": ["Bash(git add *)"]}}' > "$PROJ"
  is "finding 4 ($m, refuse): an ask rule on the part after cd" "$KR" "cd $WT && git add x" deny
  printf '%s\n' '{"permissions": {"ask": ["Bash(mock-other *)"]}}' > "$PROJ"
  is "finding 4 ($m, refuse): no ask rule matches the line or its part" "$KR" "cd $WT && git add x" allow

  # Finding 5: a settings file in a directory without search permission. Its ask rule covers another command, so only
  # the failure to read can deny.
  if [[ "$(id -u)" == 0 ]]; then
    echo "# skipped ($m): finding 5's unsearchable directory, because root can search any directory"
  else
    mkdir -p "$X"; cp "$PROJ" "$X/managed-settings.json"
    export HW_EXTRA_MANAGED_DIR="$X"
    for c in "the checkout's settings directory|$P/.claude" "the user's|$HOME/.claude" "the managed one|$X"; do
      d=${c#*|} L="finding 5 ($m, ${c%%|*}"
      for mode in 000 600; do
        LOCKED_DIR=$d; chmod "$mode" "$d"
        is "$L has mode $mode, refuse)" "$KR" 'mock-plain run' deny
        is "$L has mode $mode, allow)" "$KA" 'mock-plain run' allow
        chmod 755 "$d"; LOCKED_DIR=""
      done
      is "$L is readable again, refuse)" "$KR" 'mock-plain run' allow
    done
    unset HW_EXTRA_MANAGED_DIR
  fi
  mv "$P/.claude" "$P/claude-aside"
  is "finding 5 ($m, refuse): the checkout has no settings directory" "$KR" 'mock-plain run' allow
  mv "$HOME/.claude" "$HOME/claude-aside"
  is "finding 5 ($m, refuse): nor has the user" "$KR" 'mock-plain run' allow
  mv "$HOME/claude-aside" "$HOME/.claude"; mv "$P/claude-aside" "$P/.claude"
done

# ---- A scratch checkout and its run ------------------------------------------------------------------------------------
NOW=1893456000
hw() {  # hw <adapter> <args...>: hawthorne from $P, stdout and stderr in $out, the exit in $rc
  local a=$1; shift
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$a" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
spec_files() {  # spec_files <specs dir> <verify of T1>: requirements and a one-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' "$2" > "$1/$SLUG/plan.md"
}
approve_spec() {  # approve_spec <adapter>: init, sync and approve the spec in $P
  (cd "$P" && export KIT_ADAPTER="$1" && "$KST" init "$SLUG" && "$KST" sync "$SLUG" && "$KST" set "$SLUG" phase approved) \
    >/dev/null 2>&1 || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is approved ($P)"; }
}
place() {  # place <mock> <adapter>: a scratch checkout of that mock with an approved spec and a run
  local m=$1 r
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"; VERIFY=mock-verify
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec "$2"
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"; VERIFY=ws-verify
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec "$2"
  fi
  hw "$2" preflight "$SLUG"; code "fixture ($m): preflight passes" 0
  hw "$2" init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture ($m): init makes the run" 0
  OV="$P/.agent/hawthorne/settings.json" TSV="$P/.agent/hawthorne/dry-run.tsv"
}
row() { awk -F'\t' -v b="$1" '$1 == b { print $2 "\t" $3; exit }' "$TSV"; }  # row <body>: "outcome<TAB>reason"
row_refused() {  # row_refused <label> <body> <text>...: refused at the dry run, its reason holding each text
  local L=$1 b=$2 r t; r=$(row "$b"); shift 2
  out="row of $b: $r"
  [[ "${r%%$'\t'*}" == refused ]] && ok || bad "$L: the dry run refuses '$b'"
  for t in "$@"; do [[ "$r" == *"$t"* ]] && ok || bad "$L: the reason for '$b' holds '$t'"; done
}
row_passes() {  # row_passes <label> <body>
  local r; r=$(row "$2")
  out="row of $2: $r"
  [[ -n "$r" && "${r%%$'\t'*}" != refused ]] && ok || bad "$1: the dry run passes '$2'"
}
add_refused() {  # add_refused <label> <adapter> <body> <text>...
  local L=$1 b=$3 t; hw "$2" overlay --add "$b"; shift 3
  code "$L: overlay --add '$b' is refused" 2
  for t in "$@"; do hasF "$L: overlay --add '$b' says '$t'" "$t"; done
}
add_taken() { hw "$2" overlay --add "$3"; code "$1: overlay --add '$3' is taken" 0; }
lint_with() {  # lint_with <adapter> <overlay> <body>...: that overlay plus these rules, linted
  local a=$1 f=$2 rules; shift 2
  rules=$(printf '%s\n' "$@" | jq -R . | jq -s 'map("Bash(" + . + ")")')
  jq --argjson r "$rules" '.permissions.allow = (.permissions.allow + $r | unique)' "$f" > "$WORK/hand.json"
  hw "$a" lint-overlay "$WORK/hand.json"
}
lint_names() {  # lint_names <label> <body> <text>...: the lint just run refuses that rule, its line holding each text
  local L=$1 b=$2 all=$out t; shift 2
  out=$(grep -F -- "REFUSED  Bash($b)" <<<"$all")
  [[ -n "$out" ]] && ok || { out=$all; bad "$L: the lint refuses Bash($b)"; }
  for t in "$@"; do hasF "$L: the lint's line for Bash($b) says '$t'" "$t"; done
  out=$all
}
passes() {  # passes <label> <adapter> <body>...: no rule is refused, at the dry run, --add and the lint
  local L=$1 a=$2 b; shift 2
  hw "$a" dry-run; code "$L: the dry run" 0
  for b in "$@"; do row_passes "$L" "$b"; done
  out=$(awk -F'\t' '$2 == "refused"' "$TSV"); eq "$L: the dry run refuses nothing" "$out" ""
  for b in "$@"; do add_taken "$L" "$a" "$b"; done
  lint_with "$a" "$WORK/clean.json" "$@"; code "$L: the lint passes these rules" 0
}
every_rule_refused() {  # every_rule_refused <label> <adapter> <text>...: the core's own rules too, each naming the texts
  local L=$1 a=$2 b; shift 2
  hw "$a" dry-run; code "$L: the dry run" 0
  for b in 'gamma-cmd run' 'git add *' 'kit-status backlog add *'; do row_refused "$L" "$b" "$@"; done
  out=$(awk -F'\t' '$2 != "refused"' "$TSV"); eq "$L: the dry run refuses every rule" "$out" ""
  for b in 'gamma-cmd run' 'git add *'; do add_refused "$L" "$a" "$b" "$@"; done
  lint_with "$a" "$WORK/clean.json" 'gamma-cmd run'; code "$L: the lint refuses the overlay" 2
  for b in 'gamma-cmd run' 'git add *'; do lint_names "$L" "$b" "$@"; done
}

GAMMA='OVERLAY_ALLOW_CANDIDATES=gamma-cmd run|gamma-cmd run|g1 gamma'
STAR='OVERLAY_ALLOW_CANDIDATES=gamma-cmd log *|gamma-cmd log x|g2 gamma'
for m in web workspace; do
  KC=$(kit "$m-clean" "$m" "GUARD_HOOK=$GA" "$GAMMA")
  place "$m" "$KC"
  hw "$KC" dry-run; code "fixture ($m): the dry run" 0
  hw "$KC" overlay; code "fixture ($m): the overlay is written" 0
  cp "$OV" "$WORK/clean.json" || { echo "Bail out! no overlay was written"; exit 2; }

  # ===================================================================================================================
  # Finding 2 (R17): a GUARD_HOOK entry that is a directory. The neighbour is the same adapter with an executable file there.
  # ===================================================================================================================
  for c in alone first second; do
    case "$c" in
      alone) Kd=$(kit "$m-dir-$c" "$m" "GUARD_HOOK=$GD" "$GAMMA") ;;
      first) Kd=$(kit "$m-dir-$c" "$m" "GUARD_HOOK=$GD" "GUARD_HOOK=$GA" "$GAMMA") ;;
      second) Kd=$(kit "$m-dir-$c" "$m" "GUARD_HOOK=$GA" "GUARD_HOOK=$GD" "$GAMMA") ;;
    esac
    rm -rf "$GD"; mkdir "$GD"
    every_rule_refused "finding 2 ($m, the directory is $c)" "$Kd" "$CANT" "$GD"
    rm -rf "$GD"; mkguard "$GD" beta-cmd
    passes "finding 2 ($m, an executable file is $c)" "$Kd" 'gamma-cmd run' 'git add *'
  done

  # ===================================================================================================================
  # Finding 3: a list key with one item that can't be read. The neighbour is the same adapter without that item.
  # ===================================================================================================================
  for c in first second; do
    lines=("GUARD_HOOK={{NOT_A_KEY}}/guard.sh" "GUARD_HOOK=$GA")
    [[ "$c" == first ]] || lines=("${lines[1]}" "${lines[0]}")
    Kg=$(kit "$m-guard-unreadable-$c" "$m" "${lines[@]}" "$GAMMA")
    every_rule_refused "finding 3 ($m, GUARD_HOOK, the bad item is $c)" "$Kg" GUARD_HOOK
  done
  passes "finding 3 ($m, GUARD_HOOK without the bad item)" "$KC" 'gamma-cmd run' 'git add *'

  # Every body here passes the key's good item, so only the item that can't be read can refuse it.
  for key in OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE; do
    if [[ "$key" == OVERLAY_STAR_PREFIXES ]]; then
      # Both mocks' own candidates that end in * need their prefix, or the neighbour would refuse them
      good=("$key=gamma-cmd log" "$key=mock-metrics log" "$key=npm test" "$key=git") bad_item="$key={{NOT_A_KEY}} test"
    else
      good=("$key=(^| )--force( |\$)") bad_item="$key=^{{NOT_A_KEY}} "
    fi
    Kn=$(kit "$m-$key-good" "$m" "${good[@]}" "$GAMMA" "$STAR")
    L="finding 3 ($m, $key without the bad item)"
    passes "$L" "$Kn" 'gamma-cmd run' 'gamma-cmd log *' 'git add *'
    Kb=$(kit "$m-$key-bad" "$m" "${good[@]}" "$bad_item" "$GAMMA" "$STAR")
    L="finding 3 ($m, $key)"
    hw "$Kb" dry-run; code "$L: the dry run" 0
    for b in 'gamma-cmd run' 'gamma-cmd log *'; do row_refused "$L" "$b" "$key"; done
    for b in 'git add *' "$VERIFY *" 'kit-status backlog add *' 'hawthorne task *'; do row_passes "$L, the core's own" "$b"; done
    hw "$Kb" overlay; code "$L: the overlay is written" 0
    cp "$OV" "$WORK/core-only.json"
    out=$(jq -r '.permissions.allow[]' "$WORK/core-only.json" 2>&1)
    hasF "$L: the overlay holds the core's own rules" 'Bash(git add *)'
    grep -qF 'Bash(gamma-cmd' <<<"$out" && bad "$L: the overlay leaves out the kit's rules" || ok
    for b in 'gamma-cmd run' 'gamma-cmd log *'; do add_refused "$L" "$Kb" "$b" "$key"; done
    add_taken "$L, the core's own" "$Kb" 'git add *'
    lint_with "$Kb" "$WORK/core-only.json" 'git add *'
    code "$L: the lint passes an overlay of the core's own rules" 0
    lint_with "$Kb" "$WORK/core-only.json" 'gamma-cmd run' 'gamma-cmd log *'
    code "$L: the lint refuses an overlay holding the kit's rules" 2
    for b in 'gamma-cmd run' 'gamma-cmd log *'; do lint_names "$L" "$b" "$key"; done
    grep -qF 'REFUSED  Bash(git add *)' <<<"$out" && bad "$L: the lint leaves the core's own alone" || ok
  done
done

finish
