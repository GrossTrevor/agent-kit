#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal rule bodies and stub scripts
# core-0-9-0-overlay T2 (R16, R17; C-44, B-20, D-1 A): GUARD_HOOK as a list. Every listed guard is asked about every
# rule at the dry run, `hawthorne overlay --add` and the lint. On scratch copies of both mocks (the mock's own
# GUARD_HOOK and narrowing lines taken out, then the case's lines added):
# - R17: two guards, the first blocking alpha-cmd and the second beta-cmd: each is refused naming "the kit's guard",
#   and gamma-cmd, which neither blocks, passes. The dry run's batch check needs both guards to clear the list: a list
#   holding one rule only the second guard blocks, or only the first, refuses that rule and only that rule.
# - R17: one entry that isn't an executable file (not executable, or missing; first or second) refuses every rule,
#   the core's too, saying "can't be run" and naming that entry's path.
# - R16 (green before the change, pinned): one GUARD_HOOK line behaves as in 0.8.3: its blocked rule is refused, its
#   neighbour passes, and a non-executable one "can't be run".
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
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
SLUG=guards-demo
GUARD="the kit's guard"
CANT="can't be run"
mkdir -p "$HOME/.claude"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Stubs, settings and guards ----------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$WORK/guards"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
mkguard() {  # mkguard <path> <word>: a kit guard that blocks (exit 2) any line holding the word, as a kit's would
  printf '%s\n' '#!/usr/bin/env bash' 'cmd=$(jq -r ".tool_input.command // empty")' \
    "if grep -Eq '(^|[[:space:]])$2([[:space:]]|\$)' <<<\"\$cmd\"; then echo \"guard: no $2\" >&2; exit 2; fi" 'exit 0' > "$1"
  chmod 755 "$1"
}
GA="$WORK/guards/guard-alpha.sh" GB="$WORK/guards/guard-beta.sh"
NOEXEC="$WORK/guards/guard-noexec.sh" MISSING="$WORK/guards/guard-missing.sh"
mkguard "$GA" alpha-cmd; mkguard "$GB" beta-cmd; mkguard "$NOEXEC" delta-cmd; chmod 644 "$NOEXEC"
for g in "$GA" "$GB"; do
  out=$(jq -cn '{tool_input: {command: "alpha-cmd run"}}' | "$g" 2>&1); r1=$?
  out+=$(jq -cn '{tool_input: {command: "beta-cmd run"}}' | "$g" 2>&1); r2=$?
  out+=$(jq -cn '{tool_input: {command: "gamma-cmd run"}}' | "$g" 2>&1); r3=$?
  if [[ "$g" == "$GA" ]]; then eq "fixture: guard-alpha blocks alpha-cmd only" "$r1$r2$r3" 200
  else eq "fixture: guard-beta blocks beta-cmd only" "$r1$r2$r3" 020; fi
done

# ---- Scratch kits ------------------------------------------------------------------------------------------------------
kit() {  # kit <name> <mock> [<line>...]: a scratch copy of a mock's kit, its GUARD_HOOK and narrowing lines out, these added
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  sed -i -E '/^(GUARD_HOOK|OVERLAY_STAR_PREFIXES|OVERLAY_RULE_REFUSE)=/d' "$d/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
C_ALPHA='alpha-cmd run|alpha-cmd run|g1 alpha'
C_BETA='beta-cmd run|beta-cmd run|g2 beta'
C_GAMMA='gamma-cmd run|gamma-cmd run|g3 gamma'
cl() { local c; for c in "$@"; do printf 'OVERLAY_ALLOW_CANDIDATES=%s\n' "$c"; done; }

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
approve_spec() {  # init, sync and approve the spec in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KST" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KST" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KST" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
place() {  # place <mock> <adapter>: a scratch checkout of that mock with an approved spec and a run
  local m=$1 r; A=$2
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
  fi
  hw "$A" preflight "$SLUG"
  code "fixture ($m): preflight passes" 0
  hw "$A" init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($m): init makes the run" 0
  [[ -s "$P/.agent/hawthorne/current" ]] && ok || { out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($m): the run exists"; }
  OV="$P/.agent/hawthorne/settings.json" TSV="$P/.agent/hawthorne/dry-run.tsv"
}
dry() {  # dry <adapter>: the dry run; stdout and stderr in $out, the exit in $rc
  hw "$1" dry-run
}
row() {  # row <candidate>: the dry run's tsv row for it, "outcome<TAB>reason"
  local c=$1
  awk -F'\t' -v b="${c%%|*}" -v w="${c##*|}" '$1 == b && $4 == w { print $2 "\t" $3; exit }' "$TSV"
}
core_row() {  # core_row <body>: the dry run's tsv row for a core rule, "outcome<TAB>reason"
  awk -F'\t' -v b="$1" '$1 == b { print $2 "\t" $3; exit }' "$TSV"
}
row_refused() {  # row_refused <label> <candidate> <text>...: refused, its reason holding each text
  local L=$1 r t; r=$(row "$2"); shift 2
  out="row: $r"
  [[ "${r%%$'\t'*}" == refused ]] && ok || bad "$L: the dry run refuses it"
  for t in "$@"; do [[ "$r" == *"$t"* ]] && ok || bad "$L: its reason holds '$t'"; done
}
row_passes() {  # row_passes <label> <candidate>
  local r; r=$(row "$2")
  out="row: $r"
  [[ -n "$r" && "${r%%$'\t'*}" != refused ]] && ok || bad "$1: the dry run passes it"
}
in_overlay() {  # in_overlay <label> <body> yes|no
  out=$(jq -r '.permissions.allow[]' "$OV" 2>&1)
  if grep -qxF -- "Bash($2)" <<<"$out"; then [[ "$3" == yes ]] && ok || bad "$1: the overlay leaves out Bash($2)"
  else [[ "$3" == no ]] && ok || bad "$1: the overlay holds Bash($2)"; fi
}
lint_with() {  # lint_with <adapter> <body>...: the overlay in $WORK/written.json plus these rules, linted
  local a=$1; shift
  local rules; rules=$(printf '%s\n' "$@" | jq -R . | jq -s 'map("Bash(" + . + ")")')
  jq --argjson r "$rules" '.permissions.allow = (.permissions.allow + $r)' "$WORK/written.json" > "$WORK/hand.json"
  hw "$a" lint-overlay "$WORK/hand.json"
}

for m in web workspace; do
  KCLEAR=$(kit "$m-clear" "$m" "GUARD_HOOK=$GA" "GUARD_HOOK=$GB" "$(cl "$C_GAMMA")")
  place "$m" "$KCLEAR"

  # =================================================================================================================
  # R17: two guards, each blocking a different command
  # =================================================================================================================
  K2=$(kit "$m-two" "$m" "GUARD_HOOK=$GA" "GUARD_HOOK=$GB" "$(cl "$C_ALPHA" "$C_BETA" "$C_GAMMA")")
  dry "$K2"; code "R17 ($m): the dry run" 0
  row_refused "R17 ($m): alpha-cmd run, which the first guard blocks" "$C_ALPHA" "$GUARD"
  row_refused "R17 ($m): beta-cmd run, which the second guard blocks" "$C_BETA" "$GUARD"
  row_passes "R17 ($m): gamma-cmd run, which neither blocks" "$C_GAMMA"
  r=$(core_row 'git add *'); out="row: $r"
  [[ -n "$r" && "${r%%$'\t'*}" != refused ]] && ok || bad "R17 ($m): the dry run passes the core's git add *"
  hw "$K2" overlay; code "R17 ($m): the overlay is written" 0
  in_overlay "R17 ($m)" 'alpha-cmd run' no
  in_overlay "R17 ($m)" 'beta-cmd run' no
  in_overlay "R17 ($m)" 'gamma-cmd run' yes
  cp "$OV" "$WORK/written.json" 2>/dev/null
  for b in 'alpha-cmd run' 'beta-cmd run' 'beta-cmd run --fast'; do
    hw "$K2" overlay --add "$b"
    code "R17 ($m): overlay --add '$b' is refused" 2
    hasF "R17 ($m): naming the kit's guard" "$GUARD"
    hasntF "R17 ($m): blocked, not \"$CANT\"" "$CANT"
  done
  hw "$K2" overlay --add 'gamma-cmd run --fast'
  code "R17 ($m): overlay --add 'gamma-cmd run --fast' is taken" 0
  for b in 'alpha-cmd run' 'beta-cmd run'; do
    lint_with "$K2" "$b"
    code "R17 ($m): the lint refuses an overlay holding Bash($b)" 2
    out=$(grep -F "REFUSED  Bash($b)" <<<"$out")
    hasF "R17 ($m): naming the rule and the kit's guard" "$GUARD"
  done
  lint_with "$K2" 'gamma-cmd run --fast'
  code "R17 ($m): the lint passes an overlay holding Bash(gamma-cmd run --fast)" 0

  # ---- The batch check: both guards must clear the list ------------------------------------------------------------
  for c in "$C_BETA" "$C_ALPHA"; do
    which=second; [[ "$c" == "$C_ALPHA" ]] && which=first
    Kb=$(kit "$m-batch-$which" "$m" "GUARD_HOOK=$GA" "GUARD_HOOK=$GB" "$(cl "$c" "$C_GAMMA")")
    dry "$Kb"; code "R17 ($m, batch): the dry run with one rule only the $which guard blocks" 0
    row_refused "R17 ($m, batch): the list doesn't clear, and that rule is refused" "$c" "$GUARD"
    row_passes "R17 ($m, batch): only that rule: gamma-cmd run passes" "$C_GAMMA"
    out=$(awk -F'\t' '$2 == "refused" { print $1 }' "$TSV")
    eq "R17 ($m, batch): nothing else is refused" "$out" "${c%%|*}"
    lint_with "$Kb" "${c%%|*}"
    code "R17 ($m, batch): the lint's batch check refuses an overlay holding it" 2
  done
  dry "$KCLEAR"; code "R17 ($m): a list both guards clear" 0
  out=$(awk -F'\t' '$2 == "refused" { print $1 }' "$TSV")
  eq "R17 ($m): nothing is refused" "$out" ""
  row_passes "R17 ($m): gamma-cmd run" "$C_GAMMA"
  hw "$KCLEAR" overlay; code "R17 ($m): the overlay is written" 0
  in_overlay "R17 ($m)" 'gamma-cmd run' yes

  # =================================================================================================================
  # R17: an entry that isn't an executable file refuses every rule
  # =================================================================================================================
  for c in "noexec-second $GA $NOEXEC $NOEXEC" "noexec-first $NOEXEC $GA $NOEXEC" \
    "missing-second $GB $MISSING $MISSING" "missing-first $MISSING $GB $MISSING"; do
    read -r name first second badone <<<"$c"
    Kx=$(kit "$m-$name" "$m" "GUARD_HOOK=$first" "GUARD_HOOK=$second" "$(cl "$C_GAMMA")")
    L="R17 ($m, $name)"
    dry "$Kx"; code "$L: the dry run" 0
    row_refused "$L: gamma-cmd run" "$C_GAMMA" "$CANT" "$badone"
    r=$(core_row 'git add *'); out="row: $r"
    [[ "${r%%$'\t'*}" == refused && "$r" == *"$CANT"* && "$r" == *"$badone"* ]] && ok \
      || bad "$L: the core's git add * is refused too, saying \"$CANT\" and naming $badone"
    good=$first; [[ "$good" == "$badone" ]] && good=$second
    [[ "$r" != *"$good"* ]] && ok || bad "$L: it doesn't name the good entry $good"
    for b in 'gamma-cmd run' 'git add *'; do
      hw "$Kx" overlay --add "$b"
      code "$L: overlay --add '$b' is refused" 2
      hasF "$L: saying \"$CANT\"" "$CANT"
      hasF "$L: naming the entry" "$badone"
    done
    lint_with "$Kx" 'gamma-cmd run'
    code "$L: the lint refuses the overlay" 2
    hasF "$L: the lint says \"$CANT\"" "$CANT"
    hasF "$L: the lint names the entry" "$badone"
  done

  # =================================================================================================================
  # R16 (pinned): one GUARD_HOOK line, as in 0.8.3
  # =================================================================================================================
  K1=$(kit "$m-one" "$m" "GUARD_HOOK=$GA" "$(cl "$C_ALPHA" "$C_GAMMA")")
  dry "$K1"; code "R16 ($m, one guard): the dry run" 0
  row_refused "R16 ($m, one guard): alpha-cmd run" "$C_ALPHA" "$GUARD"
  row_passes "R16 ($m, one guard): gamma-cmd run" "$C_GAMMA"
  hw "$K1" overlay --add 'alpha-cmd run'
  code "R16 ($m, one guard): overlay --add 'alpha-cmd run' is refused" 2
  hasF "R16 ($m, one guard): naming the kit's guard" "$GUARD"
  hw "$K1" overlay --add 'gamma-cmd run'
  code "R16 ($m, one guard): overlay --add 'gamma-cmd run' is taken" 0
  K1x=$(kit "$m-one-noexec" "$m" "GUARD_HOOK=$NOEXEC" "$(cl "$C_GAMMA")")
  hw "$K1x" overlay --add 'gamma-cmd run'
  code "R16 ($m, one non-executable guard): overlay --add is refused" 2
  hasF "R16 ($m, one non-executable guard): saying \"$CANT\"" "$CANT"
done

# The web mock's own guard, as committed: one line.
P="$WORK/web/webapp"
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
hw "$WEB" dry-run; code "R16 (web mock as committed): the dry run" 0
hw "$WEB" overlay --add 'mockdeploy --prod'
code "R16 (web mock as committed): its guard's command is refused" 2
hasF "R16 (web mock as committed): naming the kit's guard" "$GUARD"

finish
