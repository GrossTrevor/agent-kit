#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal rule bodies and stub scripts
# core-0-9-0-overlay T3 (R10 to R15; C-33, B-17): the user's ask rules overnight, on scratch copies of both mocks (the
# mock's own narrowing lines and OVERLAY_ASK_RULES taken out, so a refusal here can only be the ask rule's). The ask
# rules sit in all five places Claude Code reads: the user, project and project-local files, a managed file and a
# managed drop-in (HW_EXTRA_MANAGED_DIR).
# - R10: `hawthorne overlay` lists each rule an ask rule covers, with the ask rule and its file, says the gate approves
#   these without asking and names OVERLAY_ASK_RULES=refuse, all before "Ask the user". Rows that prompt for another
#   reason (excludedCommands; no rule with the sandbox off) aren't listed, and with no ask row there is no list.
# - R12: under refuse the dry run marks exactly those rules REFUSED, naming the ask rule and file, and the overlay
#   leaves them out; a rule whose example alone an ask rule matches is one of them. --add, the lint and approve refuse
#   a body an ask rule matches as its words or as its words plus " x"; the nearest neighbours pass.
# - R13: under refuse the gate denies, with its park text, a command an ask rule matches although the overlay allows it,
#   also after `cd <worktree> &&` and from a worktree; it approves an allowed command no ask rule matches.
# - R14: Refuse, yes, Allow and an empty value act as refuse at the dry run, --add, the lint and the gate.
# - R15: under refuse a managed-settings directory the gate can't list is an explicit deny (skipped as root, saying so);
#   a settings file that isn't valid JSON is skipped, not a deny.
# Green before the change, pinned: R11 (OVERLAY_ASK_RULES unset and allow give the same dry run, overlay and stdout, as
# tests/fixtures/hawthorne-overlay-0.5.0.txt renders them; --add, the lint, approve and the gate take an ask-covered
# rule; the gate doesn't read the settings files), and every neighbour that passes.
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
FIX="$CORE/tests/fixtures/hawthorne-overlay-0.5.0.txt"
SLUG="ask-demo"
X="$WORK/xmanaged"; export HW_EXTRA_MANAGED_DIR="$X"
mkdir -p "$HOME/.claude" "$X/managed-settings.d"
trap 'chmod 755 "$X/managed-settings.d" 2>/dev/null' EXIT

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Stubs -------------------------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Settings files ----------------------------------------------------------------------------------------------------
no_settings() {  # every settings file this test writes, gone
  rm -f "$HOME/.claude/settings.json" "$P/.claude/settings.json" "$P/.claude/settings.local.json" \
    "$X/managed-settings.json" "$X/managed-settings.d/"*.json
}
user_settings() {  # user_settings <true|false> <ask rule>...: only the user's file, the sandbox on or off
  local sb=$1; shift
  no_settings
  jq -n --argjson sb "$sb" '{sandbox: {enabled: $sb}, permissions: {ask: $ARGS.positional}}' --args "$@" > "$HOME/.claude/settings.json"
}
all_settings() {  # the sandbox on, one excluded command, and ask rules in all five files
  no_settings
  printf '%s\n' '{"sandbox": {"enabled": true, "excludedCommands": ["mock-e2e *"]}, "permissions": {"ask": ["Bash(git commit *)", "Bash(mock-ship *)", "Bash(make deploy *)", "Bash(mock-tag * *)"]}}' > "$HOME/.claude/settings.json"
  printf '%s\n' '{"permissions": {"ask": ["Bash(npm test smoke)"]}}' > "$P/.claude/settings.json"
  printf '%s\n' '{"permissions": {"ask": ["Bash(mock-fmt)"]}}' > "$P/.claude/settings.local.json"
  printf '%s\n' '{"permissions": {"ask": ["Bash(mock-doc *)"]}}' > "$X/managed-settings.json"
  printf '%s\n' '{"permissions": {"ask": ["Bash(mock-lint:*)"]}}' > "$X/managed-settings.d/a.json"
}

# ---- Scratch kits ------------------------------------------------------------------------------------------------------
kit() {  # kit <name> <mock> <sed -E delete pattern> [<line>...]: a scratch copy of a mock's kit, those lines out, these added
  local d="$WORK/kits/$1" m=$2 del=$3; shift 3
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  sed -i -E "/^($del)=/d" "$d/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
NARROWING='OVERLAY_STAR_PREFIXES|OVERLAY_RULE_REFUSE|OVERLAY_ASK_RULES'
# What the kit offers beside the core's rules: "rule body|example|why".
CLINES=(
  'OVERLAY_ALLOW_CANDIDATES=mock-ship now|mock-ship now|k1 user file'
  'OVERLAY_ALLOW_CANDIDATES=npm test *|npm test smoke|k2 project file, the example alone'
  'OVERLAY_ALLOW_CANDIDATES=mock-fmt|mock-fmt|k3 project-local file'
  'OVERLAY_ALLOW_CANDIDATES=mock-doc build|mock-doc build|k4 managed file'
  'OVERLAY_ALLOW_CANDIDATES=mock-lint all|mock-lint all|k5 managed drop-in'
  'OVERLAY_ALLOW_CANDIDATES=mock-e2e run|mock-e2e run|k6 prompts as an excluded command'
  'OVERLAY_ALLOW_CANDIDATES=mock-plain run|mock-plain run|k7 no rule'
  'OVERLAY_ALLOW_CANDIDATES=mock-shipper now|mock-shipper now|k8 a neighbour of mock-ship'
)

# ---- A scratch checkout and its run ------------------------------------------------------------------------------------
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
place() {  # place <mock> <adapter>: a scratch checkout with an approved spec, a run, and a task's worktree ($WT)
  local m=$1 r repo; A=$2
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src" "$P/.claude"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    repo=$P; VC=mock-verify FASTCMD='mock-verify fast'
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit" "$P/.claude"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    repo="$P/src/pkga"; VC=ws-verify FASTCMD='ws-verify quick'
  fi
  user_settings true
  hw "$A" preflight "$SLUG"
  code "fixture ($m): preflight passes" 0
  hw "$A" init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($m): init makes the run" 0
  RUN=$(cat "$P/.agent/hawthorne/current" 2>/dev/null); RUN=$(basename "$RUN" .json); RUN=${RUN#run-}
  OV="$P/.agent/hawthorne/settings.json" TSV="$P/.agent/hawthorne/dry-run.tsv" RJ="$P/.agent/hawthorne/run-$RUN.json"
  [[ -s "$RJ" ]] && ok || { out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($m): the run file exists"; }
  WT="$repo/.claude/worktrees/t1"
  run git -C "$repo" worktree add -q -b task-t1 "$WT"
  code "fixture ($m): the task's worktree" 0
  # "body|example|ask rule|file": what the ask rules of all_settings cover.
  ASKED=(
    'git commit -m *|git commit -m msg|Bash(git commit *)|~/.claude/settings.json'
    'git commit -F *|git commit -F .agent/tmp/msg.txt|Bash(git commit *)|~/.claude/settings.json'
    'git commit -q -m *|git commit -q -m msg|Bash(git commit *)|~/.claude/settings.json'
    'git commit -q -F *|git commit -q -F .agent/tmp/msg.txt|Bash(git commit *)|~/.claude/settings.json'
    'mock-ship now|mock-ship now|Bash(mock-ship *)|~/.claude/settings.json'
    "npm test *|npm test smoke|Bash(npm test smoke)|$P/.claude/settings.json"
    "mock-fmt|mock-fmt|Bash(mock-fmt)|$P/.claude/settings.local.json"
    "mock-doc build|mock-doc build|Bash(mock-doc *)|$X/managed-settings.json"
    "mock-lint all|mock-lint all|Bash(mock-lint:*)|$X/managed-settings.d/a.json"
  )
}

dry() {  # dry <adapter>: the dry run, stdout in the file $WORK/dry.out and $DRY_OUT
  hw_to "$1" "$WORK/dry.out" dry-run
  code "the dry run ($(basename "$(dirname "$(dirname "$1")")"))" 0
  DRY_OUT=$(cat "$WORK/dry.out")
}
prep() {  # prep <adapter>: a fresh dry run and overlay; the overlay's stdout in $OV_OUT, a copy of it in written.json
  dry "$1"
  hw_to "$1" "$WORK/ov.out" overlay
  code "the overlay is written ($(basename "$(dirname "$(dirname "$1")")"))" 0
  OV_OUT=$(cat "$WORK/ov.out")
  cp "$OV" "$WORK/written.json" 2>/dev/null || cp /dev/null "$WORK/written.json"
}
row() { awk -F'\t' -v b="$1" '$1 == b { print $2 "\t" $3; exit }' "$TSV"; }  # row <body>: "outcome<TAB>rule or reason"
row_is() {  # row_is <label> <body> <outcome>
  local r; r=$(row "$2"); out="row of $2: $r"
  [[ "${r%%$'\t'*}" == "$3" ]] && ok || bad "$1: the dry run's row for $2 is $3"
}
refused_bodies() { awk -F'\t' '$2 == "refused" { print $1 }' "$TSV" | LC_ALL=C sort; }
asked_bodies() { local e; for e in "${ASKED[@]}"; do printf '%s\n' "${e%%|*}"; done | LC_ALL=C sort; }
in_overlay() {  # in_overlay <label> <body> yes|no
  out=$(jq -r '.permissions.allow[]' "$OV" 2>&1)
  if grep -qxF -- "Bash($2)" <<<"$out"; then [[ "$3" == yes ]] && ok || bad "$1: the overlay leaves out Bash($2)"
  else [[ "$3" == no ]] && ok || bad "$1: the overlay holds Bash($2)"; fi
}
names_ask() {  # names_ask <label> <ask rule> <file>: $out holds both
  hasF "$1: naming the ask rule" "$2"; hasF "$1: naming its file" "$3"
}
add_refused() {  # add_refused <label> <adapter> <body> <ask rule> <file>: --add refuses it and leaves the overlay alone
  local before after; before=$(cat "$OV")
  hw "$2" overlay --add "$3"
  code "$1: --add '$3' is refused" 2
  names_ask "$1: --add '$3'" "$4" "$5"
  after=$(cat "$OV"); eq "$1: --add '$3' leaves the overlay as it was" "$after" "$before"
}
add_passes() {  # add_passes <label> <adapter> <body>...: --add takes them; needs a dry run with the same adapter and settings
  local L=$1 a=$2 b; local -a args=(); shift 2
  for b in "$@"; do args+=(--add "$b"); done
  hw "$a" overlay "${args[@]}"
  code "$L: --add takes $(printf "'%s' " "$@")" 0
  for b in "$@"; do in_overlay "$L" "$b" yes; done
}
lint_with() {  # lint_with <adapter> <body>...: the overlay in written.json plus these rules, linted
  local a=$1; shift
  local rules; rules=$(printf '%s\n' "$@" | jq -R . | jq -s 'map("Bash(" + . + ")")')
  jq --argjson r "$rules" '.permissions.allow = (.permissions.allow + $r)' "$WORK/written.json" > "$WORK/hand.json"
  hw "$a" lint-overlay "$WORK/hand.json"
}
lint_refuses() {  # lint_refuses <label> <adapter> <body> <ask rule> <file>
  lint_with "$2" "$3"
  code "$1: the lint refuses an overlay holding Bash($3)" 2
  out=$(grep -F "REFUSED  Bash($3): " <<<"$out")
  names_ask "$1: the lint on Bash($3)" "$4" "$5"
}

# ---- R10's list --------------------------------------------------------------------------------------------------------
list_lines() {  # the lines of the overlay's stdout that show an ask rule with its file, each with its line number
  grep -nF -e '[~/.claude/settings.json]' -e "[$P/.claude/settings" -e "[$X/managed-settings" <<<"$OV_OUT"
}
list_is() {  # list_is <label> <entry of ASKED>...: exactly these are listed, with both sentences, before "Ask the user"
  local L=$1 e b rule lines rest n last ask_at s1 s2; shift
  lines=$(list_lines); n=$(grep -c . <<<"$lines")
  out="$OV_OUT"
  [[ "$n" == "$#" ]] && ok || bad "$L: the overlay's output lists $# rules with their ask rules ($n found)"
  for e in "$@"; do
    b=${e%%|*}; rule=${e#*|}; rule=${rule#*|}; rule="${rule%%|*} [${rule#*|}]"
    n=0
    while IFS= read -r rest; do
      [[ "$rest" == *"$rule"* ]] || continue
      rest=${rest//"$rule"/}
      [[ "$rest" == *"$b"* ]] && n=$((n + 1))
    done <<<"$lines"
    out="$OV_OUT"
    [[ "$n" == 1 ]] && ok || bad "$L: it lists $b once, with $rule ($n found)"
  done
  ask_at=$(grep -nF 'Ask the user' <<<"$OV_OUT" | head -n 1 | cut -d: -f1)
  s1=$(grep -niE 'approves .*without asking' <<<"$OV_OUT" | head -n 1 | cut -d: -f1)
  s2=$(grep -nF 'OVERLAY_ASK_RULES=refuse' <<<"$OV_OUT" | head -n 1 | cut -d: -f1)
  last=$(tail -n 1 <<<"$lines" | cut -d: -f1)
  out="$OV_OUT"
  [[ -n "$s1" ]] && ok || bad "$L: it says the gate approves these without asking"
  [[ -n "$s2" ]] && ok || bad "$L: it says OVERLAY_ASK_RULES=refuse refuses them instead"
  [[ -n "$ask_at" && -n "$s1" && -n "$s2" && -n "$last" ]] && (( s1 < ask_at && s2 < ask_at && last < ask_at )) && ok \
    || bad "$L: the list and both sentences come before \"Ask the user\" (lines '$s1', '$s2', '$last'; '$ask_at')"
}
not_listed() {  # not_listed <label> <body>: the overlay's stdout shows it once, in the allow list, and not again as an ask row
  local n; n=$(grep -cF -- "$2" <<<"$OV_OUT"); out="$OV_OUT"
  [[ "$n" == 1 ]] && ok || bad "$1: $2 isn't listed beside the allow list ($n lines hold it)"
}
no_list() {  # no_list <label>: no ask rule listed and neither sentence, though the overlay was written
  local lines; lines=$(list_lines)
  out="$lines"; eq "$1: no ask rule is listed" "$out" ""
  out="$OV_OUT"; hasF "fixture: $1: the overlay's output is there" 'Ask the user'
  out="$OV_OUT"; hasntF "$1: no OVERLAY_ASK_RULES sentence" OVERLAY_ASK_RULES
  hasnt "$1: no 'without asking' sentence" '[Ww]ithout asking'
}

# ---- The gate ----------------------------------------------------------------------------------------------------------
gate() {  # gate <adapter> <cwd> <command>: the gate's decision in $G (allow, deny or none), its message in $out
  local o
  o=$(jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | (cd "$2" && env KIT_ADAPTER="$1" "$GATE") 2>"$WORK/gate.err")
  G=$(jq -r '.hookSpecificOutput.decision.behavior // "none"' <<<"$o" 2>/dev/null); G=${G:-none}
  out="gate on '$3' (in $2): $o"$'\n'"[stderr] $(cat "$WORK/gate.err")"
  if (( SHOW )); then printf '\n%s\n' "$out"; fi
  return 0
}
gate_allows() { gate "$2" "$3" "$4"; [[ "$G" == allow ]] && ok || bad "$1: the gate approves '$4' ($G)"; }
gate_answers_deny() { gate "$2" "$3" "$4"; [[ "$G" == deny ]] && ok || bad "$1: the gate denies '$4' ($G)"; }  # an explicit deny, not just no answer
gate_denies() {  # gate_denies <label> <adapter> <cwd> <command>: an explicit deny, with the park text
  gate_answers_deny "$@"
  hasF "$1: with its park text, for '$4'" 'park the task with hawthorne task'
}

section() {  # section <header>: that section of the overlay fixture, less what only its second task's verify adds
  awk -v h="@@ $1" '$0 == h { on = 1; next } /^@@ / { on = 0 } on' "$FIX" | sed -E '/^(make |Bash\(make )/d'
}

for m in web workspace; do
  KU=$(kit "$m-unset" "$m" "$NARROWING" "${CLINES[@]}")
  KA=$(kit "$m-allow" "$m" "$NARROWING" "${CLINES[@]}" 'OVERLAY_ASK_RULES=allow')
  KR=$(kit "$m-refuse" "$m" "$NARROWING" "${CLINES[@]}" 'OVERLAY_ASK_RULES=refuse')
  place "$m" "$KU"

  # ===================================================================================================================
  # R11 (pinned): allow, unset or set, is 0.8.3's behaviour
  # ===================================================================================================================
  # The mock as committed and the fixture's own settings; the fixture's run has a second task, one more sandboxed row.
  printf '%s\n' '{"sandbox": {"enabled": true}, "permissions": {"ask": ["Bash(git commit *)"], "allow": ["Bash(kit-status decision list *)"]}}' > "$HOME/.claude/settings.json"
  want=$(section "$m dry-run"); n=$(sed -nE 's/.*no rule, sandboxed: ([0-9]+).*/\1/p' <<<"$want")
  [[ -n "$n" ]] && ok || { out=$want; bad "fixture ($m): the overlay fixture's dry run has its counts"; n=0; }
  want=${want/"no rule, sandboxed: $n"/"no rule, sandboxed: $((n - 1))"}
  for v in unset allow; do
    if [[ "$v" == unset ]]; then K=$(kit "$m-plain-unset" "$m" OVERLAY_ASK_RULES)
    else K=$(kit "$m-plain-allow" "$m" OVERLAY_ASK_RULES 'OVERLAY_ASK_RULES=allow'); fi
    prep "$K"
    out=$(diff <(printf '%s\n' "$want") <(printf '%s\n' "$DRY_OUT"))
    eq "R11 ($m, $v): the dry run prints what the fixture holds" "$out" ""
    out=$(diff <(section "$m allow") <(jq -r '.permissions.allow[]' "$OV"))
    eq "R11 ($m, $v): the overlay allows what the fixture holds" "$out" ""
  done

  all_settings
  prep "$KU"; cp "$WORK/dry.out" "$WORK/u.dry"; cp "$WORK/ov.out" "$WORK/u.ov"; cp "$WORK/written.json" "$WORK/u.json"
  prep "$KA"
  out=$(diff "$WORK/u.dry" "$WORK/dry.out"); eq "R11 ($m): the dry run's stdout is the same unset and set to allow" "$out" ""
  out=$(diff "$WORK/u.json" "$WORK/written.json"); eq "R11 ($m): and so is the overlay" "$out" ""
  out=$(diff "$WORK/u.ov" "$WORK/ov.out"); eq "R11 ($m): and so is hawthorne overlay's stdout" "$out" ""
  BASE_REFUSED=$(refused_bodies)
  for e in "${ASKED[@]}"; do
    row_is "R11 ($m)" "${e%%|*}" prompt
    in_overlay "R11 ($m)" "${e%%|*}" yes
  done
  row_is "fixture ($m): an excluded command prompts for that reason" 'mock-e2e run' prompt
  r=$(row 'mock-e2e run'); out="row: $r"; hasF "fixture ($m): and says so" $'\texcludedCommands mock-e2e *'
  row_is "fixture ($m)" 'mock-plain run' sandboxed
  hw "$KA" lint-overlay; code "R11 ($m): the lint passes the ask-covered rules" 0
  add_passes "R11 ($m)" "$KA" 'git commit -m *' 'make deploy' 'mock-tag now'

  # ===================================================================================================================
  # R10: what hawthorne overlay lists before approval
  # ===================================================================================================================
  prep "$KU"; list_is "R10 ($m, unset): ask rules in five files" "${ASKED[@]}"
  prep "$KA"; list_is "R10 ($m, allow): ask rules in five files" "${ASKED[@]}"
  not_listed "R10 ($m): a row that prompts as an excluded command" 'mock-e2e run'
  not_listed "R10 ($m): a row no rule covers" 'mock-plain run'

  # Rows that prompt because the sandbox was off aren't ask rows: a dry run with it off, then the overlay with it on.
  user_settings false 'Bash(git commit *)'
  dry "$KA"
  r=$(row 'git add *'); out="row: $r"; hasF "fixture ($m): with the sandbox off, git add * prompts for that" $'prompt\tno rule, '
  user_settings true 'Bash(git commit *)'
  hw_to "$KA" "$WORK/ov.out" overlay; code "R10 ($m): the overlay is written from that dry run" 0
  OV_OUT=$(cat "$WORK/ov.out")
  list_is "R10 ($m): only the ask rows of a dry run with the sandbox off" "${ASKED[@]:0:4}"
  not_listed "R10 ($m): a row that prompts because the sandbox was off" 'git add *'
  in_overlay "fixture ($m): the sandbox-off row is in the overlay" 'git add *' yes

  # No ask rule covers a needed rule: no list, whatever else prompts.
  no_settings
  printf '%s\n' '{"sandbox": {"enabled": true, "excludedCommands": ["mock-e2e *"]}, "permissions": {"ask": ["Bash(mock-other *)", "Bash(git commit-tree *)"]}}' > "$HOME/.claude/settings.json"
  prep "$KA"; no_list "R10 ($m): ask rules that cover nothing the run needs"
  in_overlay "fixture ($m): the excluded command is in the overlay" 'mock-e2e run' yes
  user_settings true
  prep "$KA"; no_list "R10 ($m): no ask rule at all"

  # ===================================================================================================================
  # R12: refuse at the dry run, --add, the lint and approve
  # ===================================================================================================================
  all_settings
  prep "$KR"
  for e in "${ASKED[@]}"; do
    IFS='|' read -r b probe ask file <<<"$e"
    r=$(row "$b"); out="row of $b: $r"
    [[ "${r%%$'\t'*}" == refused ]] && ok || bad "R12 ($m): the dry run refuses $b"
    [[ "$r" == *"$ask"* && "$r" == *"$file"* ]] && ok || bad "R12 ($m): its row for $b names $ask and $file"
    out=$(grep -F -- "$probe " <<<"$DRY_OUT" | grep -E "^.{42} REFUSED ")
    [[ "$out" == *"$ask"* && "$out" == *"$file"* ]] && ok || { out=$(grep -F -- "$probe " <<<"$DRY_OUT"); bad "R12 ($m): the stdout's row for $probe is REFUSED, naming $ask and $file"; }
    in_overlay "R12 ($m)" "$b" no
  done
  out=$(comm -13 <(printf '%s\n' "$BASE_REFUSED") <(refused_bodies))
  eq "R12 ($m): the dry run refuses exactly the rules an ask rule covers" "$out" "$(asked_bodies)"
  row_is "R12 ($m): an excluded command isn't an ask row" 'mock-e2e run' prompt
  for b in 'mock-e2e run' 'mock-plain run' 'mock-shipper now' 'git add *' 'git switch *' "$VC *" 'hawthorne task *'; do
    in_overlay "R12 ($m): a neighbour no ask rule matches" "$b" yes
  done
  n=$(grep -cE '^.{42} (REFUSED|denied) ' <<<"$DRY_OUT"); out=$DRY_OUT
  hasF "R12 ($m): the dry run's count holds the refused rows" "refused or denied: $n"
  (( n >= ${#ASKED[@]} )) && ok || bad "R12 ($m): it prints at least ${#ASKED[@]} REFUSED rows ($n)"
  no_list "R12 ($m): nothing left for the gate to approve without asking"

  # shellcheck disable=SC2088  # the tilde is how the settings file is shown, not a path to open
  U='~/.claude/settings.json'
  # As its words (a core rule too), a whole command, a prefix alone, another file, and only as its words plus " x".
  add_refused "R12 ($m)" "$KR" 'git commit -m *' 'Bash(git commit *)' "$U"
  add_refused "R12 ($m)" "$KR" 'make deploy' 'Bash(make deploy *)' "$U"
  add_refused "R12 ($m)" "$KR" 'mock-lint all *' 'Bash(mock-lint:*)' "$X/managed-settings.d/a.json"
  add_refused "R12 ($m): matched only with ' x' after it" "$KR" 'mock-tag now' 'Bash(mock-tag * *)' "$U"
  add_refused "R12 ($m): a project rule" "$KR" 'npm test smoke' 'Bash(npm test smoke)' "$P/.claude/settings.json"
  add_passes "R12 ($m): the neighbours" "$KR" 'git status' 'make deployer' 'mock-tag' 'npm test other' 'npm test *'
  lint_refuses "R12 ($m)" "$KR" 'git commit -m *' 'Bash(git commit *)' "$U"
  lint_refuses "R12 ($m)" "$KR" 'make deploy' 'Bash(make deploy *)' "$U"
  lint_refuses "R12 ($m): matched only with ' x' after it" "$KR" 'mock-tag now' 'Bash(mock-tag * *)' "$U"
  lint_refuses "R12 ($m): a managed rule" "$KR" 'mock-doc build' 'Bash(mock-doc *)' "$X/managed-settings.json"
  lint_with "$KR" 'git status' 'make deployer' 'mock-tag' 'npm test other' 'npm test *'
  code "R12 ($m): the lint passes the neighbours" 0

  # A dry run from before the key was refuse: the overlay built from it fails its own check, and approve refuses it.
  prep "$KA"
  hw "$KA" approve; code "R11 ($m): under allow, approve takes the ask-covered overlay" 0
  prep "$KA"
  hw "$KR" approve; code "R12 ($m): under refuse, approve refuses it" 2
  eq "R12 ($m): and nothing is approved" "$(jq -r '.approved | tostring' "$RJ")" null
  hw "$KR" overlay; code "R12 ($m): an overlay from a stale dry run fails its own check" 2
  names_ask "R12 ($m): and it" 'Bash(git commit *)' "$U"

  # With the sandbox off, rows no rule covers still prompt; only the ask rows are refused.
  user_settings false 'Bash(git commit *)'
  dry "$KR"
  row_is "R12 ($m, sandbox off): a row no rule covers" 'git add *' prompt
  row_is "R12 ($m, sandbox off): an ask row" 'git commit -m *' refused

  # ===================================================================================================================
  # R13: the gate, on an overlay that allows every ask-covered rule (written under allow)
  # ===================================================================================================================
  all_settings
  prep "$KA"
  COVERED=('git commit -m msg' 'mock-ship now' 'npm test smoke' 'mock-fmt' 'mock-doc build' 'mock-lint all')
  CLEAR=('git add x' 'npm test other' 'mock-plain run' 'mock-e2e run' 'mock-shipper now' "$FASTCMD")
  for c in "${COVERED[@]}"; do
    gate_allows "R11 ($m, allow)" "$KA" "$WT" "$c"
    gate_denies "R13 ($m, refuse)" "$KR" "$WT" "$c"
  done
  gate_allows "R11 ($m, unset)" "$KU" "$WT" 'git commit -m msg'
  for c in 'git commit -m msg' 'npm test smoke'; do
    gate_allows "R11 ($m, allow): after cd" "$KA" "$P" "cd $WT && $c"
    gate_denies "R13 ($m, refuse): after cd" "$KR" "$P" "cd $WT && $c"
  done
  for c in "${CLEAR[@]}"; do gate_allows "R13 ($m, refuse): no ask rule matches" "$KR" "$WT" "$c"; done
  gate_allows "R13 ($m, refuse): no ask rule matches, after cd" "$KR" "$P" "cd $WT && git add x"
  gate_denies "R13 ($m, refuse): not on the allow list" "$KR" "$WT" 'mock-ship later'

  # ===================================================================================================================
  # R15: settings the gate can't read, on the same overlay
  # ===================================================================================================================
  # A file that isn't JSON is skipped: its own ask rule goes with it, the others stand.
  printf '{"permissions": {"ask": ["Bash(mock-fmt)"]\n' > "$P/.claude/settings.local.json"
  gate_allows "R15 ($m, refuse): a file that isn't JSON is skipped, not a deny" "$KR" "$WT" 'mock-plain run'
  gate_allows "R15 ($m, refuse): and so is its ask rule" "$KR" "$WT" 'mock-fmt'
  gate_denies "R15 ($m, refuse): the other files' ask rules stand" "$KR" "$WT" 'mock-lint all'
  all_settings
  if [[ "$(id -u)" == 0 ]]; then
    echo "# skipped ($m): R15's directory the gate can't list, because root can list any directory"
  else
    chmod 000 "$X/managed-settings.d"
    gate_answers_deny "R15 ($m, refuse): a managed directory it can't list" "$KR" "$WT" 'mock-plain run'
    gate_answers_deny "R15 ($m, refuse): a managed directory it can't list, after cd" "$KR" "$P" "cd $WT && git add x"
    gate_allows "R15, R11 ($m, allow): the gate doesn't read the settings" "$KA" "$WT" 'mock-plain run'
    gate_allows "R15, R11 ($m, allow): the gate doesn't read the settings" "$KA" "$WT" 'git commit -m msg'
    chmod 755 "$X/managed-settings.d"
    gate_allows "R15 ($m, refuse): the same directory, readable again" "$KR" "$WT" 'mock-plain run'
  fi
  no_settings
  gate_allows "R13 ($m, refuse): no settings file, no ask rule" "$KR" "$WT" 'git commit -m msg'

  # ===================================================================================================================
  # R14: anything but allow acts as refuse
  # ===================================================================================================================
  all_settings
  i=0
  for v in Refuse yes '' Allow; do
    i=$((i + 1)); L="R14 ($m, OVERLAY_ASK_RULES='$v')"
    KV=$(kit "$m-bad-$i" "$m" "$NARROWING" "${CLINES[@]}" "OVERLAY_ASK_RULES=$v")
    prep "$KV"
    out=$(comm -13 <(printf '%s\n' "$BASE_REFUSED") <(refused_bodies))
    eq "$L: the dry run refuses the ask-covered rules, and only those" "$out" "$(asked_bodies)"
    in_overlay "$L" 'git commit -m *' no
    in_overlay "$L: a neighbour" 'mock-plain run' yes
    add_refused "$L" "$KV" 'git commit -m *' 'Bash(git commit *)' "$U"
    add_passes "$L: a neighbour" "$KV" 'git status'
    lint_refuses "$L" "$KV" 'make deploy' 'Bash(make deploy *)' "$U"
    lint_with "$KV" 'make deployer'; code "$L: the lint passes a neighbour" 0
    cp "$WORK/u.json" "$OV"  # allows every ask-covered rule
    gate_denies "$L" "$KV" "$WT" 'git commit -m msg'
    gate_allows "$L: a neighbour" "$KV" "$WT" 'git add x'
  done
done

finish
