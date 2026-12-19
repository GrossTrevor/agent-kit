#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, a child shell's code, jq and Markdown backticks
# core-0-9-0-locked T1 (B-136, B-50; R1 to R5, R15 for init, R20): plan.md's `## Pinned locked edits` table, read by
# lib/plan-pins.sh and carried by `hawthorne init`, `overlay` and the approval hash.
# - R1, R3: the run file's .pinned holds {slug, file, task, change}, a row each, in row order, for every spec in the run,
#   from the plan.md the verify commands come from (B-107). Rows for a done task or one outside --only stay.
# - R2: a bad row refuses init (exit 2), naming the row, with no run file written.
# - R4: init prints the rows after its two lines, overlay right before its "Ask the user" line.
# - R5: the hash covers the rows, so start refuses a run file whose .pinned changed after approve.
# - R15: .agent/allow-test-edits makes init refuse after a passed preflight.
# - R20: pp_table, pp_owns, pp_locked and pp_unflagged, in a shell that sourced only the adapter reader, lib/common.sh
#   and lib/plan-pins.sh. The driver exits 9 when the library or the function is missing, so no refusal passes by accident.
#   pp_unflagged's last argument is one string of task ids separated by spaces, as hw_plan_verifies takes them; its root
#   in a workspace is the workspace's, and its files come back as plan.md writes them.
# Green before the change, pinned: with no section init's stdout is two lines, overlay says nothing of pins, and the
# approval hash of fixed files is 0.8.3's, .pinned absent, [] or null.
# Both mock kits. A stub lead first on PATH ends any run that starts. Synthetic data only; none of this repo's git
# history; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK SPECS_TRACKED BRANCH_PREFIX RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME
unset MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG MOCK_SKIP_GATE WS_SKIP_CHECKS
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C
cleanup() { local f; for f in "$WORK"/c/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.5 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
SLUG=pin-demo TWO=pin-two
NOW=1893456000
export MOCK_NOW=$NOW
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs -----------------------------------------------------------------------------------------------------------
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/c"
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
echo session >> "$STUB_DIR/sessions"
[[ -d .agent/hawthorne ]] && printf 'stopped\n' > .agent/hawthorne/stop
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
show() { if (( SHOW )); then printf '\n$ %s  (in %s)\n%s\nexit %s\n' "$1" "$P" "$out" "$rc"; fi; return 0; }
hw() {  # hw <args>: hawthorne in $P; stdout alone in $sout, both streams in $out, the exit in $rc
  (cd "$P" && "$HW" "$@" > "$WORK/hw.out" 2> "$WORK/hw.err"); rc=$?
  sout=$(cat "$WORK/hw.out"); out=$sout$'\n'$(cat "$WORK/hw.err"); show "hawthorne $*"
}
init() {  # init <slug...> [flags]: a run of its own, a minute after the last
  NOW=$((NOW + 60))
  (cd "$P" && HAWTHORNE_NOW=$NOW "$HW" init "$@" --budget 2h --delegation-file "$WORK/deleg.md" --heartbeat 0 \
    > "$WORK/hw.out" 2> "$WORK/hw.err"); rc=$?
  sout=$(cat "$WORK/hw.out"); out=$sout$'\n'$(cat "$WORK/hw.err"); show "hawthorne init $*"
  ID=$(cat "$P/.agent/hawthorne/current" 2>/dev/null); RJ="$P/.agent/hawthorne/run-$ID.json"
}
ks() { (cd "$P" && "$KST" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
g() { git -C "$P" "$@" >/dev/null 2>&1 || bail "git $* in $P"; }
has_text() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted: $2)"; fi; }
runs() { cat "$P/.agent/hawthorne/current" 2>/dev/null; find "$P/.agent/hawthorne" -name 'run-*' 2>/dev/null | sort; }
pinned() { jq -cS '.pinned' "$RJ" 2>&1; }
verifies() { jq -r --arg s "$SLUG" '[.tasks[] | select(.slug == $s) | "\(.id)=\(.verify)"] | join(",")' "$RJ" 2>&1; }
two_lines() { printf 'run %s: %s tasks, 0 already waiting on a decision\nrun file: .agent/hawthorne/run-%s.md' "$ID" "$1" "$ID"; }
HEAD_LINE='pinned locked edits (the test guard unlocks these files for this run only):'

# The rows a case expects: want <slug> <file> <task> <change> adds one to WANT (the run file's .pinned), BLOCK (what is
# printed) and TSV (pp_table's output).
want_none() { WANT='[]' BLOCK=$HEAD_LINE TSV=""; }
want() {
  WANT=$(jq -cS --arg s "$1" --arg f "$2" --arg t "$3" --arg c "$4" '. + [{slug: $s, file: $f, task: $t, change: $c}]' <<<"$WANT")
  BLOCK+=$'\n'"  $1 $3  $2  ($4)"
  TSV+="${TSV:+$'\n'}$2"$'\t'"$3"$'\t'"$4"
}

COLS=$'| file | task | change |\n|---|---|---|'
plan_md() {  # plan_md <file> <verify tag> [<section: heading and table>]: T1 to T3, the section before the Task index
  local t
  mkdir -p "$(dirname "$1")"
  { printf '# Plan\n\n## Notes\n\n%s\n| `tests/before.sh` | T1 | in another section |\n\n## Tasks\n' "$COLS"
    for t in T1 T2 T3; do printf '\n### %s: part %s\n- goal: part %s\n- verify: `echo %s-%s`\n' "$t" "$t" "$t" "$2" "$t"; done
    [[ -z "${3:-}" ]] || printf '\n%s\n' "$3"
    printf '\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for t in T1 T2 T3; do printf '| %s | S | - | - | part %s |\n' "$t" "$t"; done
    printf '\n## Later\n\n%s\n| `tests/after.sh` | T1 | in another section |\n' "$COLS"
  } > "$1"
}
put_plan() {  # put_plan <slug> [<section>]: the plan init reads, committed on the base where specs are in git
  plan_md "$P/$SD/$1/plan.md" plan "${2:-}"
  if [[ "$M" == web ]]; then
    g add "$SD/$1/plan.md"
    git -C "$P" diff --cached --quiet || g commit -q -m "plan of $1"
  fi
}
section() { printf '%s\n\n%s\n%s' "${2:-## Pinned locked edits}" "$COLS" "$1"; }  # section <rows> [<heading>]

# The table most cases use: untrimmed cells, a cell without backticks, a path with a space, one file for two tasks, a
# duplicate row, and text printf, jq or awk would change if it were ever a format or an escape.
ROWS='| `tests/test-contract.sh` | T2 | line 131 gains "the built-in refusal" |
|   `tests/both.sh`   |  T1  |   `fn` prints 100%s, and \t stays two characters   |
| `tests/both.sh` | T3 | the other half |
| tests/bare.sh | T3 | no backticks round the file |
| `tests/test-contract.sh` | T2 | line 131 gains "the built-in refusal" |
| `tests/with space.sh` | T1 | a path with a space |'
want_rows() {  # want_rows <slug>: what ROWS gives
  want "$1" tests/test-contract.sh T2 'line 131 gains "the built-in refusal"'
  want "$1" tests/both.sh T1 '`fn` prints 100%s, and \t stays two characters'
  want "$1" tests/both.sh T3 'the other half'
  want "$1" tests/bare.sh T3 'no backticks round the file'
  want "$1" 'tests/with space.sh' T1 'a path with a space'
}

# Bad rows (R2): "<what>#<row>". Each holds zqfile or zqchange, by which the refusal must name it.
BAD=(
  'an empty file#|  | T2 | zqchange |'
  'an empty task#| `tests/zqfile.sh` |  | zqchange |'
  'an empty change#| `tests/zqfile.sh` | T2 |  |'
  'no third cell#| `tests/zqfile.sh` | T2 |'
  'an absolute file#| `/tests/zqfile.sh` | T2 | zqchange |'
  'a file that starts with ..#| `../zqfile.sh` | T2 | zqchange |'
  'a file with .. inside#| `tests/../zqfile.sh` | T2 | zqchange |'
  'a file with .. in a name#| `tests/zqfile..sh` | T2 | zqchange |'
  'a file with *#| `tests/zqfile*.sh` | T2 | zqchange |'
  'a file with ?#| `tests/zqfile?.sh` | T2 | zqchange |'
  'a file with [#| `tests/zqfile[1].sh` | T2 | zqchange |'
  $'a file with a tab#| `tests/zqfile\t1.sh` | T2 | zqchange |'
  $'a file with a control character#| `tests/zqfile\x01.sh` | T2 | zqchange |'
  $'a file with a DEL#| `tests/zqfile\x7f.sh` | T2 | zqchange |'
  'a task not in the Task index#| `tests/zqfile.sh` | T9 | zqchange |'
  'a task that only matches as a pattern#| `tests/zqfile.sh` | T. | zqchange |'
)
bad_section() { section "| \`tests/fine.sh\` | T1 | finechange |"$'\n'"${1#*#}"$'\n'"| \`tests/fine-too.sh\` | T3 | finechange |"; }
names_row() { has "$1: names the row" 'zqfile|zqchange'; hasnt "$1: and no good one" 'tests/fine|finechange'; }

approval_hash() {  # approval_hash <overlay> <run file>: the core's own hash of the two
  bash -c 'set -uo pipefail; CORE_HOME=$1
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/hawthorne/overlay.sh"
    OVERLAY=$2 RUN_JSON=$3; hw_approval_hash' _ "$CORE" "$1" "$2" 2>&1
}
LIBS='set -uo pipefail; CORE_HOME=$1; . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/plan-pins.sh" || exit 9; shift'
pp() {  # pp <stdin text> <function> <args>: stdout in $sout, both streams in $out, the exit in $rc (9: not there)
  local text=$1; shift
  bash -c "$LIBS"'; declare -F "$1" >/dev/null || exit 9; "$@"' _ "$CORE" "$@" <<<"$text" > "$WORK/pp.out" 2> "$WORK/pp.err"; rc=$?
  sout=$(cat "$WORK/pp.out"); out=$sout$'\n'$(cat "$WORK/pp.err")
  if (( SHOW )); then printf '\n$ %s\n%s\nexit %s\n' "$1" "$out" "$rc"; fi
}

# ---- The sessions a wrongly accepted start runs -----------------------------------------------------------------------
sessions() { if [[ -f "$STUB_DIR/sessions" ]]; then wc -l < "$STUB_DIR/sessions" | tr -d ' '; else echo 0; fi; }
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$P/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$P"/.agent/hawthorne/supervise-*.log 2>/dev/null); bad "the run never finished"; return 1
}
start_refused() {  # start_refused <label> <jq filter>: start, with the approved run file changed; then changed back
  local n said; n=$(sessions)
  rm -rf "$WORK/snap"; cp -a "$P/.agent/hawthorne" "$WORK/snap"
  jq "$2" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"
  hw start "$ID"; said=$out
  code "$1: start refuses" 2
  has "$1: says why" 'the overlay or scope changed after it was approved'
  wait_finished; eq "$1: no session started" "$(sessions)" "$n"
  rm -rf "$P/.agent/hawthorne"; cp -a "$WORK/snap" "$P/.agent/hawthorne"
  out=$said
}

# ---- The two mocks ---------------------------------------------------------------------------------------------------
# tf <name>: a path the mock's own test glob matches, inside its repo. $PRE in front makes it plan.md's path.
tf() { if [[ "$M" == web ]]; then echo "unit/$1.mockspec"; else echo "web/checks/$1.t"; fi; }
base_files() {  # base_files <repo>: what the base holds
  local n
  mkdir -p "$1/lib" "$1/tests" "$1/$(dirname "$(tf a)")"
  for n in a b c d gone; do echo "$n" > "$1/$(tf "$n")"; done
  echo old > "$1/tests/old.sh"; echo app > "$1/lib/app.sh"; mkdir -p "$1/lib/special"; echo s > "$1/lib/special/s.txt"
  git -C "$1" add lib tests "$(dirname "$(tf a)")" || bail "git add in $1"
  git -C "$1" commit -qm "the base's files" || bail "git commit in $1"
}
make_web() {
  M=web SD=docs/specs PRE="" P="$WORK/c/web"
  export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
  printf '.agent/\n.claude/\n' > "$P/.git/info/exclude"
  g add .kit; g commit -q -m kit
  REPO=$P; base_files "$REPO"
}
make_workspace() {
  local r
  M=workspace SD=specs PRE=src/pkga/ P="$WORK/c/workspace"
  export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
  mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
  echo $(( MOCK_NOW + 10 * 3600 )) > "$P/.wskit/credential"
  for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
  REPO="$P/src/pkga"; base_files "$REPO"
}
specs() {  # both specs, approved, synced from plans that hold a pinned table; then preflight
  local s
  for s in "$SLUG" "$TWO"; do
    mkdir -p "$P/$SD/$s"; printf '# %s\n\nSomething small.\n' "$s" > "$P/$SD/$s/requirements.md"
    plan_md "$P/$SD/$s/plan.md" plan "$(section "$ROWS")"
    ks init "$s"; ks sync "$s"; ks set "$s" phase approved
  done
  [[ "$M" != web ]] || { g add "$SD"; g commit -q -m specs; }
  eq "pinned ($M): the Task index is read as before, with a pinned table next to it" \
    "$(cd "$P" && "$KST" "$SLUG" --json 2>/dev/null | jq -r '[.tasks[].id] | join(" ")')" "T1 T2 T3"
  hw preflight "$SLUG" "$TWO"; [[ "$rc" == 0 ]] || bail "preflight fails ($M): $out"
}

runs_suite() {
  local L before plain row block said

  # ==== No section: nothing pinned, and nothing said ==================================================================
  L="no section ($M)"; put_plan "$SLUG"; init "$SLUG"
  code "$L: init goes ahead" 0
  eq "R3, $L: .pinned is []" "$(pinned)" '[]'
  eq "pinned, $L: init's stdout is its two lines" "$sout" "$(two_lines 3)"
  hw dry-run; code "$L: dry run" 0
  hw overlay; code "$L: overlay" 0; plain=$sout
  hasnt "pinned, $L: overlay says nothing of pins" '[Pp]inned'
  eq "pinned, $L: overlay ends with its Ask line" "$(tail -n1 <<<"$sout")" "Ask the user. Once the user approves: hawthorne approve"
  put_plan "$SLUG" "$(section "" | sed '$d')"; init "$SLUG"
  code "a table with no rows ($M): init goes ahead" 0
  eq "R3, a table with no rows ($M): .pinned is []" "$(pinned)" '[]'
  eq "pinned, a table with no rows ($M): init's stdout is its two lines" "$sout" "$(two_lines 3)"

  # ==== R15: the override refuses init, preflight passed ==============================================================
  L="R15 ($M)"; : > "$P/.agent/allow-test-edits"; before=$(runs); init "$SLUG"
  code "$L: init refuses while the override exists" 2
  has_text "$L: names the file" '.agent/allow-test-edits'; has "$L: says to delete it" '[Dd]elete it'
  has_text "$L: and to pin the edits instead" '## Pinned locked edits'
  eq "$L: no run file is written" "$(runs)" "$before"
  rm -f "$P/.agent/allow-test-edits"; init "$SLUG"
  code "$L: without it, init goes ahead" 0

  # ==== R1, R3, R4: the rows in the run file, on init's stdout and on overlay's =======================================
  L="R1, R3 ($M)"; put_plan "$SLUG" "$(section "$ROWS")"; want_none; want_rows "$SLUG"; init "$SLUG"
  code "$L: init goes ahead" 0
  eq "$L: .pinned holds the rows, in order" "$(pinned)" "$WANT"
  eq "pinned ($M): a row naming a task changes no verify command" "$(verifies)" "T1=echo plan-T1,T2=echo plan-T2,T3=echo plan-T3"
  eq "R4 ($M): init's stdout is its two lines, then the rows" "$(grep . <<<"$sout")" "$(two_lines 3)"$'\n'"$BLOCK"
  hw dry-run; code "R4 ($M): dry run" 0
  hw overlay; code "R4 ($M): overlay" 0
  block=$(awk -v h="$HEAD_LINE" '$0 == h { on = 1 } on && NF' <<<"$sout")
  eq "R4 ($M): overlay prints the rows right before its Ask line" "$block" "$BLOCK"$'\n'"$(tail -n1 <<<"$plain")"
  eq "R4 ($M): and the rest of it is as with nothing pinned" \
    "$(awk -v h="$HEAD_LINE" '$0 == h { on = 1 } /^Ask the user/ { on = 0 } !on && NF' <<<"$sout")" "$(grep . <<<"$plain")"
  init "$SLUG" --only "$SLUG=T2"
  code "R3 ($M), --only T2: init goes ahead" 0
  eq "R3 ($M), --only T2: every row is kept" "$(pinned)" "$WANT"

  # ==== Two specs, the second's heading in another case ===============================================================
  L="R3 ($M), two specs"; put_plan "$TWO" "$(section '| `tests/two.sh` | T1 | of the second spec |' '## PINNED Locked Edits')"
  want "$TWO" tests/two.sh T1 'of the second spec'; init "$SLUG" "$TWO"
  code "$L: init goes ahead" 0
  eq "$L: both specs' rows, each with its slug" "$(pinned)" "$WANT"
  eq "R4 ($M), two specs: and both are printed" "$(grep . <<<"$sout")" "$(two_lines 6)"$'\n'"$BLOCK"

  # ==== R2: a bad row refuses, and leaves no run ======================================================================
  for row in "${BAD[@]}"; do
    L="R2 ($M), ${row%%#*}"; put_plan "$SLUG" "$(bad_section "$row")"; before=$(runs); init "$SLUG"
    code "$L: init refuses" 2; names_row "$L"
    eq "$L: no run file is written" "$(runs)" "$before"
  done
  # A bad row in the second spec refuses the whole run.
  L="R2 ($M), a bad row in the second spec"
  put_plan "$SLUG" "$(section "$ROWS")"; put_plan "$TWO" "$(bad_section "${BAD[4]}")"; before=$(runs); init "$SLUG" "$TWO"
  code "$L: init refuses" 2; names_row "$L"; eq "$L: no run file is written" "$(runs)" "$before"
  init "$SLUG"; code "R2 ($M): the first spec alone goes ahead" 0

  # ==== R5: the approval covers the rows ==============================================================================
  hw dry-run; hw overlay; code "R5 ($M): the overlay is written" 0
  hw approve "$ID"; code "R5 ($M): approve" 0
  start_refused "R5 ($M), a row's change edited after approve" '.pinned[0].change = "something else"'
  start_refused "R5 ($M), a row added after approve" '.pinned += [{slug: "pin-demo", file: "tests/extra.sh", task: "T1", change: "x"}]'
  before=$(sessions); said=$(jq -cS .pinned "$RJ"); hw start "$ID"
  code "R5 ($M): start goes ahead on the run file as approved" 0; wait_finished
  eq "R5 ($M): with one session" "$(sessions)" "$((before + 1))"
  eq "R5 ($M): and the rows are still the approved ones" "$(pinned)" "$said"

  # ==== A done task's rows stay =======================================================================================
  ks set "$SLUG" task T1 "done"; want_none; want_rows "$SLUG"; init "$SLUG"
  code "R3 ($M), T1 done: init goes ahead" 0
  eq "R3 ($M), T1 done: T1 isn't in the run" "$(jq -r '[.tasks[].id] | join(" ")' "$RJ")" "T2 T3"
  eq "R3 ($M), T1 done: every row is kept" "$(pinned)" "$WANT"
}

# ---- R3's source: where the verify commands come from (B-107) ----------------------------------------------------------
ONE() { section "| \`tests/$1.sh\` | T1 | from $1 |"; }
web_sources() {
  local b stage="ship/camp-s3-$SLUG"
  for b in "$stage" "ship/$SLUG"; do
    g switch -q -c "$b" trunk; plan_md "$P/$SD/$SLUG/plan.md" "${b//\//-}" "$(ONE "${b//\//-}")"
    g add "$SD"; g commit -q -m "plan on $b"; g switch -q trunk
  done
  put_plan "$SLUG" "$(ONE base)"
  init "$SLUG" --ship "$SLUG=$stage"; b=${stage//\//-}
  code "R3 (web), --ship: init goes ahead" 0
  eq "R3 (web), --ship: the stage branch's table wins" "$(jq -r '[.pinned[]?.file] | join(" ")' "$RJ")" "tests/$b.sh"
  eq "pinned (web), --ship: as its verify commands do" "$(jq -r '.tasks[] | select(.id == "T2").verify' "$RJ")" "echo $b-T2"
  init "$SLUG"; b="ship-$SLUG"
  code "R3 (web), no --ship: init goes ahead" 0
  eq "R3 (web), no --ship: the spec's own branch's table wins" "$(jq -r '[.pinned[]?.file] | join(" ")' "$RJ")" "tests/$b.sh"
}
workspace_sources() {
  put_plan "$SLUG" "$(ONE root)"; git -C "$REPO" branch "feature/camp-s3-$SLUG" trunk || bail "git branch"
  init "$SLUG" --ship "$SLUG=feature/camp-s3-$SLUG"
  code "R3 (workspace), --ship: init goes ahead" 0
  eq "R3 (workspace), --ship: the root's table, specs not being in git" "$(jq -r '[.pinned[]?.file] | join(" ")' "$RJ")" "tests/root.sh"
}

# ---- R20: which paths are locked, and which of them no row pins --------------------------------------------------------
locked() {  # locked <label> <wanted exit> <rel>
  pp "" pp_locked "$REPO" "$3" "$P"; code "R20, pp_locked ($M): $1" "$2"
}
locks_suite() {
  local plan n
  echo new > "$REPO/$(tf new)"; rm -f "$REPO/$(tf gone)"
  locked "a path the mock's own glob matches, on the base" 0 "$(tf a)"
  locked "a path a built-in glob matches, on the base" 0 tests/old.sh
  locked "one on the base that the working tree lacks" 0 "$(tf gone)"
  locked "a new test, not committed" 1 "$(tf new)"
  locked "a path on the base that no glob matches" 1 lib/app.sh
  locked "a path that isn't anywhere" 1 tests/nowhere.sh
  git -C "$REPO" switch -q -c side trunk 2>/dev/null || bail "git switch side in $REPO"
  git -C "$REPO" add "$(tf new)" || bail "git add in $REPO"
  git -C "$REPO" commit -qm side || bail "git commit in $REPO"
  locked "a test committed on this branch only" 1 "$(tf new)"
  git -C "$REPO" switch -q trunk 2>/dev/null || bail "git switch trunk in $REPO"

  # c and d are pinned to T3 only; T1 is done; T20 starts as T2 does.
  want_none
  plan="# Plan

## Tasks

### T1: done
- owns: \`$PRE$(tf a)\`

### T2: part two
- goal: changes \`${PRE}tests/old.sh\`'s subject
- owns: \`$PRE$(tf a)\` (\`fn\`), \`${PRE}lib/app.sh\`, \`$PRE$(tf new)\`, \`src/pkgb/$(tf a)\`, \`docs/tests/x.sh\`
  - implementer: \`$PRE$(tf b)\`
  and \`$PRE$(tf c)\`, \`${PRE}tests/old.sh\`
- verify: \`bash $PRE$(tf d)\`

### T3: part three
- owns: \`$PRE$(tf c)\`, \`$PRE$(tf d)\`

### T20: part twenty
- owns: \`$PRE$(tf d)\`

## Pinned locked edits

$COLS
| \`$PRE$(tf b)\` | T2 | its own |
| \`$PRE$(tf c)\` | T3 | another task's |
| \`$PRE$(tf d)\` | T3 | its own |

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | - | done |
| T2 | S | - | - | two |
| T3 | S | - | - | three |
| T20 | S | - | - | twenty |"
  n="T2"$'\t'"$PRE$(tf a)"$'\n'"T2"$'\t'"$PRE$(tf c)"$'\n'"T2"$'\t'"${PRE}tests/old.sh"
  pp "" pp_unflagged "$SLUG" "$plan" "$P" "$P" "T2 T3 T20"
  code "R20, pp_unflagged ($M): exits 0" 0
  eq "R20, pp_unflagged ($M): the locked paths no row pins to their task, T1 being done" "$(sort <<<"$sout")" \
    "$(sort <<<"$n"$'\n'"T20"$'\t'"$PRE$(tf d)")"
  pp "" pp_unflagged "$SLUG" "$plan" "$P" "$P" T2
  eq "R20, pp_unflagged ($M): only the tasks named" "$rc: $(sort <<<"$sout")" "0: $(sort <<<"$n")"
  pp "" pp_unflagged "$SLUG" "$plan" "$P" "$P" T3
  eq "R20, pp_unflagged ($M): nothing for a task whose paths are all pinned to it" "$rc: $sout" "0: "
  pp "" pp_unflagged "$SLUG" "$plan" "$P" "$P" ""
  eq "R20, pp_unflagged ($M): nothing when every task is done" "$rc: $sout" "0: "
  git -C "$REPO" checkout -q -- . 2>/dev/null || bail "git checkout in $REPO"
}

# ---- The approval hash of fixed files: test-hawthorne-approved-copy.sh's, and its literals -----------------------------
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
FO="$WORK/fixed-overlay.json" FR="$WORK/fixed.json" P=$WORK
printf '{\n  "permissions": {"allow": ["Bash(git add *)"]}\n}\n' > "$FO"
printf '%s\n' '{"schema": 1, "id": "x", "budget_seconds": 7200, "retries": 3, "max_usd": null, "delegation": "d",
  "campaign": null, "specs": [{"slug": "s", "ship": "ship/s", "from": null}],
  "tasks": [{"slug": "s", "id": "T1", "status": "pending", "goal": "g"}]}' > "$FR-run"
jq '.campaign = {name: "c", stage: "S1"}' "$FR-run" > "$FR-stage"
declare -A HASH=(
  [run]=b5ccca37dedb1323940fc5a667f2497f34825ef2923644d55f0fa991de541cd4
  [stage]=0a0fd2b76677a8cd0f6f6b11a1b1711918b803f22729477c885ee7ec5d879420
)
for k in run stage; do
  h=${HASH[$k]}
  eq "pinned: the hash of a fixed $k is 0.8.3's" "$(approval_hash "$FO" "$FR-$k")" "$h"
  for v in '[]' null; do
    jq ".pinned = $v" "$FR-$k" > "$FR"; eq "pinned: and with .pinned $v ($k)" "$(approval_hash "$FO" "$FR")" "$h"
  done
  seen=$h
  for v in '.' '.[0].slug = "t"' '.[0].file = "tests/b.sh"' '.[0].task = "T2"' '.[0].change = "other"' '. + .'; do
    jq "(.pinned = [{slug: \"s\", file: \"tests/a.sh\", task: \"T1\", change: \"c\"}]) | .pinned |= ($v)" "$FR-$k" > "$FR"
    h=$(approval_hash "$FO" "$FR"); out="$h"$'\n'"seen already:"$'\n'"$seen"
    if [[ "$h" =~ ^[0-9a-f]{64}$ ]] && ! grep -qxF -- "$h" <<<"$seen"; then ok; else bad "R5: a hash of its own for one row, changed by $v ($k)"; fi
    seen+=$'\n'$h
  done
done

# ---- R20: the readers, on plan text alone -------------------------------------------------------------------------------
plan_md "$WORK/p.md" plan "$(section "$ROWS")"
want_none; want_rows "$SLUG"
pp "$(cat "$WORK/p.md")" pp_table
code "R20, pp_table: exits 0" 0; eq "R20, pp_table: a tab-separated line a row" "$sout" "$TSV"
plan_md "$WORK/p.md" plan "$(section '| `tests/one.sh` | T1 | one |' '## pinned LOCKED edits')"$'\n\nProse in the section.\n\n### More\n\n| `tests/two.sh` | T2 | two |'
pp "$(cat "$WORK/p.md")" pp_table
eq "R20, pp_table: any case, up to the next ## heading" "$rc: $sout" "0: tests/one.sh"$'\t'"T1"$'\t'"one"$'\n'"tests/two.sh"$'\t'"T2"$'\t'"two"
plan_md "$WORK/p.md" plan; pp "$(cat "$WORK/p.md")" pp_table
eq "R20, pp_table: no section, nothing" "$rc: $sout" "0: "
pp "" pp_table; eq "R20, pp_table: no plan, nothing" "$rc: $sout" "0: "
for row in "${BAD[@]}"; do
  plan_md "$WORK/p.md" plan "$(bad_section "$row")"; pp "$(cat "$WORK/p.md")" pp_table
  code "R2, pp_table, ${row%%#*}: exits 1" 1; has "R2, pp_table, ${row%%#*}: names the row" 'zqfile|zqchange'
done

OWNS='# Plan

- owns: `lib/no-task.sh`

### T1: first
- goal: rewrites `lib/goal.sh`
- owns: `lib/x.sh` (`fn`), `README.md`, the `word` function, `lib/y.sh` (new: `one`, `two`)
  - implementer: `src/a.sh`; `bin/tool` (one line)
  and `docs/b.md`
- verify: `bash tests/verify.sh`
  `tests/under-verify.sh`

### T10: tenth
- owns: `lib/ten.sh`

### T2
  * owns: `lib/two.sh`
    `lib/two-more.sh`
  * risk: `lib/risk.sh`

## Notes
- owns: `lib/after.sh`

### T3: owns nothing
- goal: `lib/three.sh`'
owns() { pp "$OWNS" pp_owns "$2"; eq "R20, pp_owns $1" "$rc: $(paste -sd' ' <<<"$sout")" "0: $3"; }
owns "T1: the bullet and what is indented under it, paths only" T1 "lib/x.sh README.md lib/y.sh src/a.sh bin/tool docs/b.md"
owns "T10: not T1's" T10 "lib/ten.sh"
owns "T2: a bare heading, an indented star bullet, up to the next ## heading" T2 "lib/two.sh lib/two-more.sh"
owns "T3: no owns bullet" T3 ""
owns "T9: no such task" T9 ""

# ---- The runs, on both mock kits ---------------------------------------------------------------------------------------
make_web; specs; runs_suite; web_sources; locks_suite
make_workspace; specs; runs_suite; workspace_sources; locks_suite

# ---- The guard's libraries: loaded when pp_locked first needs them, and once (the workspace mock logs its calls) ---------
bash -c "$LIBS"'; declare -F pp_locked >/dev/null || exit 9; ! declare -F kit_protected_test >/dev/null' _ "$CORE" > "$WORK/pp.out" 2>&1; rc=$?
out=$(cat "$WORK/pp.out"); code "R20: sourcing lib/plan-pins.sh alone doesn't load lib/kit-common.sh" 0
printf '%s\t0\t*/special/*\n' "$REPO" > "$WORK/globs"; : > "$WORK/calls.log"
MOCK_TEST_GLOBS="$WORK/globs" MOCK_CALL_LOG="$WORK/calls.log" bash -c "$LIBS"'
  declare -F pp_locked >/dev/null || exit 9
  pp_locked "$1" lib/special/s.txt "$2"; a=$?; pp_locked "$1" lib/app.sh "$2"; b=$?; echo "$a $b"' _ "$CORE" "$REPO" "$P" > "$WORK/pp.out" 2>&1; rc=$?
eq "R20, pp_locked: the globs kit_test_globs adds count too" "$rc: $(cat "$WORK/pp.out")" "0: 0 1"
eq "R20, pp_locked: the kit is asked once, not once a path" "$(grep -c '^kit_test_globs ' "$WORK/calls.log")" 1

cd "$CORE" || exit 2
finish
