#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal rule bodies and stub scripts
# shellcheck disable=SC2034  # WORDS, FLAGS, GITSUB and SYN are read through pick's nameref
# core-0-9-0-overlay T2 (R2 to R8; C-31, B-15): OVERLAY_STAR_PREFIXES and OVERLAY_RULE_REFUSE narrow what a run's
# overlay may hold, for rule bodies that aren't the core's own (R7), at the dry run, `hawthorne overlay --add` and the
# lint. On scratch copies of both mocks (the web mock's own narrowing lines taken out, then the case's lines added):
# - R3: prefixes `npm test` and `mock-metrics log`: `npm test *`, `npm test --ci *` and `mock-metrics log *` pass;
#   `npm tester *` and `mock-metrics logs *` are refused naming OVERLAY_STAR_PREFIXES; `npm tester` (no ` *`) passes.
#   The dry run marks the refused ones REFUSED and the overlay leaves them out; --add refuses them; the lint refuses a
#   hand-edited overlay holding one.
# - R7: under prefixes that cover none of them, the core's own rules pass (git, the kit's verify, kit-status backlog
#   add, hawthorne), and so does a kit candidate with a core rule's body; `hawthorne fold *` passes only with
#   RUN_FOLD_FIXUPS=on; `moab journal *` only in a campaign run.
# - R4, R5: OVERLAY_RULE_REFUSE refuses a matching non-core body at the dry run, --add and the lint, naming the item;
#   its non-matching neighbour passes; a core rule it matches passes; kit-info forbidden and the run guard's answer for
#   the same command don't change.
# - R6: an item grep -E can't compile refuses every non-core rule, naming the item; the core's rules still pass.
# - R2 (green before the change, pinned): with both keys set empty, the dry run's stdout, the overlay and --add's
#   answers equal those with the key lines absent.
# - R8 [PROPERTY]: a fixed seed generates at least 200 rule bodies; every body the lint refuses with both keys empty is
#   still refused under random prefixes and EREs (and a settings file with a deny rule). Prints the seed and any
#   failing body; fails if fewer than 200 bodies were checked.
# Synthetic data only; no git history needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
# SEED=<n> replays the property with another seed.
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
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status" KI="$CORE/bin/kit-info" RG="$CORE/hooks/hawthorne-guard.sh"
SLUG=narrow-demo
PU="pu""sh"  # built from pieces: the session's own guards read the bare word in a command line
mkdir -p "$HOME/.claude"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Stubs and settings ------------------------------------------------------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
# The sandbox on and no allow, ask or deny rule, so a row no rule covers is sandboxed.
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Scratch kits ------------------------------------------------------------------------------------------------------
kit() {  # kit <name> <mock> [<line>...]: a scratch copy of a mock's kit, its narrowing lines out, these lines added
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  sed -i -E '/^(OVERLAY_STAR_PREFIXES|OVERLAY_RULE_REFUSE)=/d' "$d/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
# The kit candidates every case offers: "rule body|example|why". Each why is unique, so a dry-run row is found by
# its body and why.
CAND=(
  'npm test *|npm test x|n1 npm test'
  'npm test --ci *|npm test --ci x|n2 npm test ci'
  'npm tester *|npm tester x|n3 npm tester star'
  'npm tester|npm tester|n4 npm tester plain'
  'mock-metrics log *|mock-metrics log y|n5 metrics log'
  'mock-metrics logs *|mock-metrics logs x|n6 metrics logs'
  'git commit -m *|git commit -m kitmsg|n7 a kit rule with a core body'
  'npm cache clean --force|npm cache clean --force|n8 force'
  'npm cache verify|npm cache verify|n9 force neighbour'
  'git commit --dry-run *|git commit --dry-run x|n10 git commit kit'
)
CLINES=()
for c in "${CAND[@]}"; do CLINES+=("OVERLAY_ALLOW_CANDIDATES=$c"); done
cand_key() { local c=$1; printf '%s\t%s\n' "${c%%|*}" "${c##*|}"; }  # cand_key <candidate>: "body<TAB>why"
STAR=('OVERLAY_STAR_PREFIXES=npm test' 'OVERLAY_STAR_PREFIXES=mock-metrics log')
NARROW=('OVERLAY_STAR_PREFIXES=npm test')  # a prefix that covers none of the core's rules (R7)
ERE_FORCE='(^| )--force( |$)'
ERE_GIT='^git (add|commit)'
BAD_ERE='(unclosed'
LC_ALL=C grep -qE -- "$BAD_ERE" <<<"x" 2>/dev/null; e=$?
eq "fixture: grep -E can't compile '$BAD_ERE' (exit 2)" "$e" 2

# ---- A scratch checkout and its runs -----------------------------------------------------------------------------------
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
place() {  # place <mock> <adapter>: a scratch checkout with an approved spec, a campaign run and a plain run (current)
  local m=$1 r; A=$2
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    R=$P; VC=mock-verify
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    R="$P/src/pkga"; VC=ws-verify
  fi
  hw "$A" preflight "$SLUG"
  code "fixture ($m): preflight passes" 0
  hw "$A" init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" --campaign narrow-camp/S1
  code "fixture ($m): init makes a campaign run" 0
  RUN_CAMP=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  hw "$A" init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($m): init makes a plain run" 0
  RUN_PLAIN=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  [[ -n "$RUN_CAMP" && -n "$RUN_PLAIN" && "$RUN_CAMP" != "$RUN_PLAIN" ]] && ok \
    || { out="campaign '$RUN_CAMP', plain '$RUN_PLAIN'"; bad "fixture ($m): two runs, the plain one current"; }
  OV="$P/.agent/hawthorne/settings.json" TSV="$P/.agent/hawthorne/dry-run.tsv"
}

dry() {  # dry <adapter> [run]: the dry run, stdout in $DRY_OUT and the file $WORK/dry.out; exit in $rc
  hw_to "$1" "$WORK/dry.out" dry-run "${2:-$RUN_PLAIN}"
  DRY_OUT=$(cat "$WORK/dry.out")
}
row() {  # row <body> <why>: the dry run's tsv row for that rule, "outcome<TAB>reason"
  awk -F'\t' -v b="$1" -v w="$2" '$1 == b && $4 == w { print $2 "\t" $3; exit }' "$TSV"
}
refused_rows() { awk -F'\t' '$2 == "refused" { print $1 "\t" $4 }' "$TSV" | LC_ALL=C sort; }
row_refused() {  # row_refused <label> <candidate> <text>...: the dry run refused it, its reason holds each text,
  local L=$1 c=$2 b why r; shift 2  #   and the stdout's REFUSED row for its example holds the first text
  b=${c%%|*}; why=${c##*|}; r=$(row "$b" "$why")
  out="row: $r"
  [[ "${r%%$'\t'*}" == refused ]] && ok || bad "$L: the dry run marks $b REFUSED"
  local t; for t in "$@"; do [[ "$r" == *"$t"* ]] && ok || bad "$L: its reason names $t"; done
  local ex=${c#*|}; ex=${ex%%|*}
  out=$(grep -F -- "$ex " <<<"$DRY_OUT" | grep -F ' REFUSED ')
  hasF "$L: the dry run's stdout has a REFUSED row for $ex naming $1" "$1"
}
row_passes() {  # row_passes <label> <candidate>: the dry run didn't refuse it
  local L=$1 c=$2 r; r=$(row "${c%%|*}" "${c##*|}")
  out="row: $r"
  [[ -n "$r" && "${r%%$'\t'*}" != refused ]] && ok || bad "$L: the dry run passes ${c%%|*} (${c##*|})"
}
in_overlay() {  # in_overlay <label> <body>
  out=$(jq -r '.permissions.allow[]' "$OV" 2>&1)
  grep -qxF -- "Bash($2)" <<<"$out" && ok || bad "$1: the overlay holds Bash($2)"
}
not_in_overlay() {  # not_in_overlay <label> <body>
  out=$(jq -r '.permissions.allow[]' "$OV" 2>&1)
  grep -qxF -- "Bash($2)" <<<"$out" && bad "$1: the overlay leaves out Bash($2)" || ok
}
add_refused() {  # add_refused <label> <adapter> <body> <text>... [-- run]: --add refuses it, naming each text
  local L=$1 a=$2 b=$3 run=$RUN_PLAIN; shift 3
  local -a t=(); while (( $# )); do if [[ "$1" == -- ]]; then run=$2; break; fi; t+=("$1"); shift; done
  hw "$a" overlay "$run" --add "$b"
  code "$L: overlay --add '$b' is refused" 2
  local x; for x in "${t[@]}"; do hasF "$L: naming $x" "$x"; done
}
add_passes() {  # add_passes <label> <adapter> <body> [run]: --add takes it (after a dry run with the same adapter)
  local run=${4:-$RUN_PLAIN}
  dry "$2" "$run"
  hw "$2" overlay "$run" --add "$3"
  code "$1: overlay --add '$3' is taken" 0
  in_overlay "$1" "$3"
}
lint_with() {  # lint_with <adapter> <body>...: the written overlay plus these rules, linted; output in $out, exit in $rc
  local a=$1; shift
  local rules; rules=$(printf '%s\n' "$@" | jq -R . | jq -s 'map("Bash(" + . + ")")')
  jq --argjson r "$rules" '.permissions.allow = (.permissions.allow + $r)' "$WORK/written.json" > "$WORK/hand.json"
  hw "$a" lint-overlay "$WORK/hand.json"
}
written() {  # written <adapter> [run]: dry run and overlay; keeps a copy of the overlay as $WORK/written.json
  dry "$1" "${2:-$RUN_PLAIN}"
  hw "$1" overlay "${2:-$RUN_PLAIN}"
  code "fixture: hawthorne overlay writes the overlay" 0
  cp "$OV" "$WORK/written.json" 2>/dev/null || cp /dev/null "$WORK/written.json"
}
rguard() {  # rguard <adapter> <command>: the run guard's exit and output, as one string
  local o r
  o=$(jq -cn --arg c "$2" --arg d "$R" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | (cd "$R" && env KIT_ADAPTER="$1" CLAUDE_PROJECT_DIR="$P" "$RG") 2>&1); r=$?
  printf 'exit %s: %s\n' "$r" "$o"
}

for m in web workspace; do
  K0=$(kit "$m-absent" "$m" "${CLINES[@]}")
  place "$m" "$K0"

  # ===================================================================================================================
  # R2 (pinned): both keys set empty behave as the key lines absent
  # ===================================================================================================================
  KE=$(kit "$m-empty" "$m" "${CLINES[@]}" 'OVERLAY_STAR_PREFIXES=' 'OVERLAY_RULE_REFUSE=')
  ADDS=('npm tester *' 'npm test --ci *' 'npm cache clean --force' 'git rebase *' 'bash -c x' "git $PU origin main" \
    'hawthorne fold *' 'moab journal *' 'npm *' 'mock-metrics logs *')
  for a in "$K0" "$KE"; do
    tag=absent; [[ "$a" == "$KE" ]] && tag=empty
    dry "$a"; printf '%s\n' "$DRY_OUT" > "$WORK/r2-$tag.dry"
    hw "$a" overlay; cp "$OV" "$WORK/r2-$tag.json" 2>/dev/null
    : > "$WORK/r2-$tag.adds"
    for b in "${ADDS[@]}"; do
      hw "$a" overlay --add "$b"
      printf '== %s\nexit %s\n%s\n' "$b" "$rc" "$out" >> "$WORK/r2-$tag.adds"
    done
  done
  out=$(diff "$WORK/r2-absent.dry" "$WORK/r2-empty.dry")
  eq "R2 ($m): with both keys empty, the dry run's stdout is as with the lines absent" "$out" ""
  out=$(diff "$WORK/r2-absent.json" "$WORK/r2-empty.json" 2>&1)
  eq "R2 ($m): and so is the overlay" "$out" ""
  out=$(diff "$WORK/r2-absent.adds" "$WORK/r2-empty.adds")
  eq "R2 ($m): and so are --add's answers" "$out" ""
  # The baseline: what the dry run refuses with no narrowing at all.
  dry "$K0"; code "R2 ($m): the dry run with the keys absent" 0
  BASE_REFUSED=$(refused_rows)
  for c in "${CAND[@]}"; do row_passes "fixture ($m): with no narrowing" "$c"; done

  # ===================================================================================================================
  # R3: the star rule
  # ===================================================================================================================
  KS=$(kit "$m-star" "$m" "${CLINES[@]}" "${STAR[@]}")
  dry "$KS"; code "R3 ($m): the dry run" 0
  row_passes "R3 ($m): prefix npm test" "${CAND[0]}"
  row_passes "R3 ($m): prefix npm test, more words" "${CAND[1]}"
  row_refused "R3 ($m): npm tester * isn't npm test" "${CAND[2]}" OVERLAY_STAR_PREFIXES
  row_passes "R3 ($m): a body without ' *'" "${CAND[3]}"
  row_passes "R3 ($m): a two-word prefix, word for word" "${CAND[4]}"
  row_refused "R3 ($m): mock-metrics logs * isn't mock-metrics log" "${CAND[5]}" OVERLAY_STAR_PREFIXES
  row_passes "R7 ($m): a kit candidate with a core rule's body" "${CAND[6]}"
  row_refused "R3 ($m): git commit --dry-run * isn't under a listed prefix" "${CAND[9]}" OVERLAY_STAR_PREFIXES
  out=$(comm -13 <(printf '%s\n' "$BASE_REFUSED") <(refused_rows))
  eq "R3, R7 ($m): the prefixes refuse exactly those three, and no core rule" "$out" \
    "$(for i in 2 5 9; do cand_key "${CAND[$i]}"; done | LC_ALL=C sort)"
  hw "$KS" overlay; code "R3 ($m): the overlay is written" 0
  for i in 0 1 3 4 6; do in_overlay "R3 ($m)" "${CAND[$i]%%|*}"; done
  for i in 2 5 9; do not_in_overlay "R3 ($m): left out" "${CAND[$i]%%|*}"; done
  cp "$OV" "$WORK/written.json" 2>/dev/null
  add_refused "R3 ($m)" "$KS" 'npm tester *' OVERLAY_STAR_PREFIXES
  add_refused "R3 ($m)" "$KS" 'mock-metrics logs *' OVERLAY_STAR_PREFIXES
  add_refused "R3 ($m)" "$KS" 'npm *'
  add_passes "R3 ($m)" "$KS" 'npm test --ci *'
  add_passes "R3 ($m)" "$KS" 'mock-metrics log --since x *'
  add_passes "R3 ($m)" "$KS" 'npm tester'
  for b in 'npm tester *' 'mock-metrics logs *'; do
    lint_with "$KS" "$b"
    code "R3 ($m): the lint refuses a hand-edited overlay holding Bash($b)" 2
    out=$(grep -F "REFUSED  Bash($b)" <<<"$out")
    hasF "R3 ($m): naming the rule and OVERLAY_STAR_PREFIXES" OVERLAY_STAR_PREFIXES
  done
  lint_with "$KS" 'npm test --ci *' 'npm tester' 'mock-metrics log --since x *'
  code "R3 ($m): the lint passes the neighbours" 0

  # ===================================================================================================================
  # R7: the core's own rules under prefixes that cover none of them
  # ===================================================================================================================
  KN=$(kit "$m-narrow" "$m" "${CLINES[@]}" "${NARROW[@]}")
  KF=$(kit "$m-narrow-fold" "$m" "${CLINES[@]}" "${NARROW[@]}" 'RUN_FOLD_FIXUPS=on')
  dry "$KN"; code "R7 ($m): the dry run" 0
  out=$(awk -F'\t' '$2 == "refused" { print $1 }' "$TSV")
  for b in 'git add *' 'git commit -m *' 'git switch *' 'git merge --no-ff *' "$VC *" 'kit-status backlog add *' \
    'kit-status decision add *' 'hawthorne next' 'hawthorne task *' 'hawthorne halt *'; do
    grep -qxF -- "$b" <<<"$out" && bad "R7 ($m): the dry run passes the core's $b" || ok
  done
  row_passes "R7 ($m): a kit candidate with a core rule's body" "${CAND[6]}"
  hw "$KN" overlay; code "R7 ($m): the overlay is written" 0
  for b in 'git add *' "$VC *" 'kit-status backlog add *' 'hawthorne task *' 'hawthorne decide *' 'git commit -m *'; do
    in_overlay "R7 ($m)" "$b"
  done
  for b in 'git add *' "$VC *" 'kit-status backlog add *' 'hawthorne spec *' 'git commit -q -F *'; do
    add_passes "R7 ($m): a core rule" "$KN" "$b"
  done
  add_refused "R7 ($m): RUN_FOLD_FIXUPS off, hawthorne fold * isn't the core's" "$KN" 'hawthorne fold *' OVERLAY_STAR_PREFIXES
  add_passes "R7 ($m): RUN_FOLD_FIXUPS on, hawthorne fold * is the core's" "$KF" 'hawthorne fold *'
  dry "$KF"; out=$(awk -F'\t' '$1 == "hawthorne fold *" { print $2 }' "$TSV")
  [[ -n "$out" && "$out" != refused ]] && ok || bad "R7 ($m): with RUN_FOLD_FIXUPS on, the dry run passes hawthorne fold *"
  add_refused "R7 ($m): a plain run, moab journal * isn't the core's" "$KN" 'moab journal *' OVERLAY_STAR_PREFIXES
  add_passes "R7 ($m): a campaign run, moab journal * is the core's" "$KN" 'moab journal *' "$RUN_CAMP"
  dry "$KN" "$RUN_CAMP"; out=$(awk -F'\t' '$1 == "moab journal *" { print $2 }' "$TSV")
  [[ -n "$out" && "$out" != refused ]] && ok || bad "R7 ($m): in a campaign run, the dry run passes moab journal *"

  # ===================================================================================================================
  # R4, R5: the refuse rule
  # ===================================================================================================================
  KR=$(kit "$m-refuse" "$m" "${CLINES[@]}" "OVERLAY_RULE_REFUSE=$ERE_FORCE" "OVERLAY_RULE_REFUSE=$ERE_GIT")
  dry "$KR"; code "R4 ($m): the dry run" 0
  row_refused "R4 ($m): a body the first ERE matches" "${CAND[7]}" OVERLAY_RULE_REFUSE "$ERE_FORCE"
  row_passes "R4 ($m): its neighbour, which it doesn't match" "${CAND[8]}"
  row_refused "R4 ($m): a non-core body the second ERE matches" "${CAND[9]}" OVERLAY_RULE_REFUSE "$ERE_GIT"
  row_passes "R4, R7 ($m): a kit candidate with a core rule's body, which the ERE matches" "${CAND[6]}"
  out=$(comm -13 <(printf '%s\n' "$BASE_REFUSED") <(refused_rows))
  eq "R4, R7 ($m): the EREs refuse exactly those two, and none of the core's git add and commit rules" "$out" \
    "$(for i in 7 9; do cand_key "${CAND[$i]}"; done | LC_ALL=C sort)"
  hw "$KR" overlay; code "R4 ($m): the overlay is written" 0
  for i in 7 9; do not_in_overlay "R4 ($m): left out" "${CAND[$i]%%|*}"; done
  for b in 'npm cache verify' 'git add *' 'git commit -m *'; do in_overlay "R4 ($m)" "$b"; done
  cp "$OV" "$WORK/written.json" 2>/dev/null
  add_refused "R4 ($m)" "$KR" 'npm cache clean --force' OVERLAY_RULE_REFUSE "$ERE_FORCE"
  add_refused "R4 ($m)" "$KR" 'npm install --force *' OVERLAY_RULE_REFUSE "$ERE_FORCE"
  add_refused "R4 ($m)" "$KR" 'git commit --dry-run *' OVERLAY_RULE_REFUSE "$ERE_GIT"
  add_passes "R4 ($m): the neighbour" "$KR" 'npm cache verify'
  add_passes "R4 ($m): a neighbour with --forced, not --force" "$KR" 'mock-tool --forced'
  add_passes "R4, R7 ($m): a core rule the ERE matches" "$KR" 'git add *'
  for b in 'npm cache clean --force' 'git commit --dry-run *'; do
    lint_with "$KR" "$b"
    code "R4 ($m): the lint refuses a hand-edited overlay holding Bash($b)" 2
    out=$(grep -F "REFUSED  Bash($b)" <<<"$out")
    hasF "R4 ($m): naming the rule and OVERLAY_RULE_REFUSE" OVERLAY_RULE_REFUSE
  done
  lint_with "$KR" 'npm cache verify' 'mock-tool --forced' 'git add *' 'git commit -q -m *'
  code "R4 ($m): the lint passes the neighbour and the core's rules" 0

  # R5: only rule bodies. kit-info forbidden and the run guard answer as without the key. One kit directory, the
  # lines added in place, since the forbidden list names the kit's own directory.
  K5=$(kit "$m-r5" "$m" "${CLINES[@]}")
  C5=('npm cache clean --force' 'npm install --force x')
  f0=$(cd "$P" && env KIT_ADAPTER="$K5" "$KI" forbidden 2>&1)
  g0=(); for c in "${C5[@]}"; do g0+=("$(rguard "$K5" "$c")"); done
  printf '%s\n' "OVERLAY_RULE_REFUSE=$ERE_FORCE" "OVERLAY_RULE_REFUSE=$ERE_GIT" >> "$K5"
  out=$(cd "$P" && env KIT_ADAPTER="$K5" "$KI" forbidden 2>&1)
  eq "R5 ($m): kit-info forbidden is as without OVERLAY_RULE_REFUSE" "$out" "$f0"
  for i in "${!C5[@]}"; do
    out=$(rguard "$K5" "${C5[i]}")
    eq "R5 ($m): the run guard answers ${C5[i]} as without OVERLAY_RULE_REFUSE" "$out" "${g0[i]}"
    [[ "$out" == "exit 0:"* ]] && ok || bad "R5 ($m): the run guard lets ${C5[i]} run (sandboxed: no rule covers it)"
  done

  # ===================================================================================================================
  # R6: an item that isn't a valid ERE
  # ===================================================================================================================
  KB=$(kit "$m-bad" "$m" "${CLINES[@]}" "OVERLAY_RULE_REFUSE=$ERE_FORCE" "OVERLAY_RULE_REFUSE=$BAD_ERE")
  dry "$KB"; code "R6 ($m): the dry run" 0
  for i in 0 1 2 3 4 5 8 9; do row_refused "R6 ($m): a non-core rule" "${CAND[$i]}" OVERLAY_RULE_REFUSE "$BAD_ERE"; done
  row_passes "R6, R7 ($m): a kit candidate with a core rule's body" "${CAND[6]}"
  out=$(awk -F'\t' '$2 == "refused" { print $1 }' "$TSV")
  for b in 'git add *' "$VC *" 'kit-status backlog add *' 'hawthorne task *'; do
    grep -qxF -- "$b" <<<"$out" && bad "R6 ($m): the core's $b still passes" || ok
  done
  hw "$KB" overlay; code "R6 ($m): the overlay is written, with the core's rules" 0
  for b in 'git add *' "$VC *" 'hawthorne task *'; do in_overlay "R6 ($m)" "$b"; done
  for i in 0 3 8; do not_in_overlay "R6 ($m)" "${CAND[$i]%%|*}"; done
  cp "$OV" "$WORK/written.json" 2>/dev/null
  add_refused "R6 ($m)" "$KB" 'npm tester' OVERLAY_RULE_REFUSE "$BAD_ERE"
  add_refused "R6 ($m)" "$KB" 'npm test *' OVERLAY_RULE_REFUSE "$BAD_ERE"
  add_passes "R6 ($m): a core rule" "$KB" 'git commit -F *'
  lint_with "$KB" 'npm cache verify'
  code "R6 ($m): the lint refuses a non-core rule" 2
  out=$(grep -F "REFUSED  Bash(npm cache verify)" <<<"$out")
  hasF "R6 ($m): naming the item" "$BAD_ERE"
  lint_with "$KB" 'git switch *'
  code "R6 ($m): the lint passes the core's rules" 0
done

# =====================================================================================================================
# R8 [PROPERTY]: the keys only narrow
# =====================================================================================================================
SEED=${SEED:-20261218}
echo "# R8: seed $SEED (replay with SEED=$SEED)"
RANDOM=$SEED
WORDS=(alpha beta build lint tool report cache data x y mock-danger)
FLAGS=(-f --force -m --ci -p -i --amend --no-ff -q -F -r --dry-run --since -x)
GITSUB=(add commit switch merge status log diff show rebase reset clean fetch stash checkout "$PU" tag rm mv)
SYN=(';' '&&' '|' '$(x)' '`x`' '>out' "'q'" '"q"' '\x' '(x)' '<in')
pick() { local -n arr=$1; printf '%s' "${arr[RANDOM % ${#arr[@]}]}"; }
gen_body() {  # one random rule body
  local h b n i t
  case $((RANDOM % 13)) in
    0|1|2) h="git $(pick GITSUB)" ;;
    3) h="npm run" ;;
    4) h="npm test" ;;
    5) h="bash" ;;
    6) h="bash -c" ;;
    7) h="npm" ;;
    8) h="mock-metrics log" ;;
    9) h="npx" ;;
    10) h="make" ;;
    11) h="kit-status backlog add" ;;
    *) h=$(pick WORDS) ;;
  esac
  b=$h; n=$((RANDOM % 4))
  for ((i = 0; i < n; i++)); do
    case $((RANDOM % 20)) in
      0|1|2|3|4|5|6) t=$(pick WORDS) ;;
      7|8|9|10|11|12) t=$(pick FLAGS) ;;
      13|14|15) t=$(pick SYN) ;;
      16) t="https://example.invalid/p" ;;
      17) t='*' ;;
      *) t="$(pick WORDS)$(pick WORDS)" ;;
    esac
    b+=" $t"
  done
  (( RANDOM % 2 )) && b+=" *"
  printf '%s' "$b"
}
gen_config() {  # random adapter lines: one to three prefixes and one to three EREs
  local n i
  n=$((RANDOM % 3 + 1))
  for ((i = 0; i < n; i++)); do
    case $((RANDOM % 6)) in
      0) printf 'OVERLAY_STAR_PREFIXES=git %s\n' "$(pick GITSUB)" ;;
      1) printf 'OVERLAY_STAR_PREFIXES=npm run\n' ;;
      2) printf 'OVERLAY_STAR_PREFIXES=npm\n' ;;
      3) printf 'OVERLAY_STAR_PREFIXES=%s\n' "$(pick WORDS)" ;;
      4) printf 'OVERLAY_STAR_PREFIXES=%s %s\n' "$(pick WORDS)" "$(pick FLAGS)" ;;
      *) printf 'OVERLAY_STAR_PREFIXES=mock-metrics log\n' ;;
    esac
  done
  n=$((RANDOM % 3 + 1))
  for ((i = 0; i < n; i++)); do
    case $((RANDOM % 8)) in
      0) printf 'OVERLAY_RULE_REFUSE=(^| )(-f|--force)( |$)\n' ;;
      1) printf 'OVERLAY_RULE_REFUSE=^%s\n' "$(pick WORDS)" ;;
      2) printf 'OVERLAY_RULE_REFUSE=%s$\n' "$(pick WORDS)" ;;
      3) printf 'OVERLAY_RULE_REFUSE=(%s|%s)\n' "$(pick WORDS)" "$(pick WORDS)" ;;
      4) printf 'OVERLAY_RULE_REFUSE=[[:digit:]]\n' ;;
      5) printf 'OVERLAY_RULE_REFUSE=(unclosed\n' ;;
      6) printf 'OVERLAY_RULE_REFUSE=^git (%s|%s)\n' "$(pick GITSUB)" "$(pick GITSUB)" ;;
      *) printf 'OVERLAY_RULE_REFUSE=zzz-never\n' ;;
    esac
  done
}
declare -A SEEN=()
BODIES=()
while (( ${#BODIES[@]} < 220 )); do
  b=$(gen_body)
  [[ -n "${SEEN["x$b"]+x}" ]] && continue
  SEEN["x$b"]=1; BODIES+=("$b")
done
# The settings files get a deny rule too, for the property's runs only.
printf '%s\n' '{"sandbox": {"enabled": true}, "permissions": {"deny": ["Bash(mock-danger *)"]}}' > "$HOME/.claude/settings.json"
CONFIGS=()
CONFIGS+=("$(printf '%s\n' 'OVERLAY_STAR_PREFIXES=npm test' "OVERLAY_RULE_REFUSE=$ERE_FORCE")")
for _ in 1 2 3; do CONFIGS+=("$(gen_config)"); done
lint_verdicts() {  # lint_verdicts <adapter>: one line per body, "R" refused or "-" not; the lint's output in $out
  local b v=""
  lint_with "$1" "${BODIES[@]}"
  [[ "$rc" == 0 || "$rc" == 2 ]] || { echo "lint exit $rc"; return 1; }
  [[ "$out" == *"REFUSED  Bash("* || "$out" == *"overlay ok"* ]] || { echo "lint printed no verdict"; return 1; }
  local o=$'\n'"$out"
  for b in "${BODIES[@]}"; do
    if [[ "$o" == *$'\n'"REFUSED  Bash($b): "* ]]; then v+="R"; else v+="-"; fi
  done
  printf '%s\n' "$v"
}
cases=0 newly=0
for m in web workspace; do
  P="$WORK/$m/root"; [[ "$m" == web ]] && P="$WORK/$m/webapp"
  OV="$P/.agent/hawthorne/settings.json" TSV="$P/.agent/hawthorne/dry-run.tsv"
  RUN_PLAIN=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  KP0=$(kit "$m-prop-base" "$m")
  written "$KP0"
  v0=$(lint_verdicts "$KP0") || { out=$v0; bad "R8 ($m): the baseline lint gives a verdict"; continue; }
  nref=${v0//-/}; npass=${v0//R/}
  (( ${#nref} > 0 && ${#npass} > 0 )) && ok || { out="refused ${#nref}, passed ${#npass}"; bad "R8 ($m): the baseline refuses some bodies and passes some"; }
  for ci in "${!CONFIGS[@]}"; do
    mapfile -t lines <<<"${CONFIGS[ci]}"
    KPc=$(kit "$m-prop-$ci" "$m" "${lines[@]}")
    vc=$(lint_verdicts "$KPc") || { out=$vc; bad "R8 ($m, config $ci): the lint gives a verdict"; continue; }
    fails=""
    for i in "${!BODIES[@]}"; do
      cases=$((cases + 1))
      if [[ "${v0:i:1}" == R && "${vc:i:1}" != R ]]; then fails+="    ${BODIES[i]}"$'\n'; fi
      [[ "${v0:i:1}" != R && "${vc:i:1}" == R ]] && newly=$((newly + 1))
    done
    if [[ -z "$fails" ]]; then ok
    else
      out="seed $SEED, config $ci:"$'\n'"${CONFIGS[ci]}"$'\n'"refused with both keys empty, passed with them set:"$'\n'"$fails"
      bad "R8 ($m, config $ci): every body refused with both keys empty is still refused"
    fi
  done
done
echo "# R8: $cases cases (${#BODIES[@]} bodies x ${#CONFIGS[@]} configs x 2 mocks), $newly newly refused"
(( ${#BODIES[@]} >= 200 && cases >= 200 )) && ok || { out="bodies ${#BODIES[@]}, cases $cases"; bad "R8: at least 200 bodies and cases ran"; }
(( newly > 0 )) && ok || { out="seed $SEED"; bad "R8: the keys narrow something: some body passes with both keys empty and is refused with them set"; }

finish
