#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, awk and Markdown backticks
# core-0-6-1 T6 (tasks.md T5; R1, R2; design §1; K-1): `hawthorne init` files each plan.md `verify:` line under the
# task named by the last Markdown heading whose first word after the #s is a task id. A heading that names no task
# clears it; bullets (`- deps: T2`, `` - `deps`: T2 ``), bold lines and Task index rows never change it.
# - R1, end to end on scratch copies of both mocks: a spec whose plan holds each case is synced, approved, preflighted
#   and init'ed, and the run file's tasks[].verify is read:
#   - `### T3`, then `- deps: T2`, then `- verify:` files under T3 (0.6.0 gave it to T2);
#   - the backticked deps forms, `` - `deps`: T2 `` and `` - `deps` (must merge first): T2. ``, do the same;
#   - `### T6: a title` and `### T7 — a title` work;
#   - a verify under `## How the plan is built` goes to no task, before the tasks and after one;
#   - a bold line naming T2 doesn't make T2 current, and a heading `### Notes on T9` doesn't make T9 current;
#   - Task index rows are ignored, and a verify after the index goes to no task.
# - [PROPERTY] R2, over a pinned list of plans (plan.md Settled: the 18 on main plus core-0-6-1's), each skipped when
#   missing, the whole case `# SKIP` without $CORE/docs/specs: the new reader (hw_plan_verifies in
#   $CORE/lib/hawthorne/run.sh, given each plan through hw_spec_cat) prints exactly what 0.6.0's reader (copied below
#   as the reference) prints, given the plan's ## Task index ids, except core-0.3.1's T3, T7, T13 and T15 verifies,
#   which move from T2, T6, T12 and T14.
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=verify-demo
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands --------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (3 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
KW="$CORE/tests/mocks/web/kit/adapter.conf" KSP="$CORE/tests/mocks/workspace/kit/adapter.conf"

NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
approve() {  # kit-status init, sync and approve $SLUG in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1) || bail "can't set up and approve $SLUG in $P"
}
runfile() { printf '%s\n' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"; }

# The R1 plan: every case in one plan, each task's verify distinct, so a verify filed under the wrong task shows.
r1_plan() {  # r1_plan <specs dir>
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  cat > "$1/$SLUG/plan.md" <<'EOF'
# Plan

## How the plan is built
- verify: `echo general-before`

## Tasks

### T1
- goal: the first part
- verify: `echo one`

## How the plan is built
- verify: `echo general-after`

## Tasks, continued

### Notes on T9
- verify: `echo notes`

### T2
- goal: the second part
- verify: `echo two`

### T3
- deps: T2
- verify: `echo three`

### T4
- `deps`: T2
- verify: `echo four`

### T5
- `deps` (must merge first): T2.
- verify: `echo five`

### T6: a title
- verify: `echo six`

### T7 — a title
- verify: `echo seven`

### T8
**Note:** T2 lands first.
- verify: `echo eight`

## Task index
| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | - | the first part |
| T2 | S | - | - | the second part |
| T3 | S | T2 | - | the third part |
| T4 | S | T2 | - | the fourth part |
| T5 | S | T2 | - | the fifth part |
| T6 | S | - | - | the sixth part |
| T7 | S | - | - | the seventh part |
| T8 | S | - | - | the eighth part |
| T9 | S | - | - | the ninth part, with no verify of its own |
- verify: `echo after-index`
EOF
}
vof() { jq -r --arg s "$SLUG" --arg i "$1" '[.tasks[] | select(.slug == $s and .id == $i) | .verify] | if length == 1 then (.[0] // "(null)") else "(\(length) tasks)" end' "$J" 2>&1; }

r1_cases() {  # r1_cases <label>: the run file $J against R1
  local L=$1 t v
  eq "R1 ($L): '### T1' files its own verify, and a later '## How the plan is built' doesn't take T1" "$(vof T1)" "echo one"
  eq "R1 ($L): '### T2' keeps its own verify (no bullet or bold line naming T2 takes a later one)" "$(vof T2)" "echo two"
  eq "R1 ($L): '### T3', then '- deps: T2', then '- verify:' files under T3" "$(vof T3)" "echo three"
  eq "R1 ($L): the backticked '- \`deps\`: T2' form files under T4" "$(vof T4)" "echo four"
  eq "R1 ($L): the backticked '- \`deps\` (must merge first): T2.' form files under T5" "$(vof T5)" "echo five"
  eq "R1 ($L): '### T6: a title' files under T6" "$(vof T6)" "echo six"
  eq "R1 ($L): '### T7 — a title' files under T7" "$(vof T7)" "echo seven"
  eq "R1 ($L): a bold line naming T2 doesn't change the task: T8 keeps its verify" "$(vof T8)" "echo eight"
  eq "R1 ($L): a heading '### Notes on T9' names no task (T9 isn't its first word): T9 has no verify" "$(vof T9)" "(null)"
  for v in general-before general-after notes after-index; do
    t=$(jq -r --arg v "echo $v" '[.tasks[] | select(.verify == $v) | .id] | join(" ")' "$J" 2>&1)
    eq "R1 ($L): 'echo $v' goes to no task (a heading that names no task clears it; Task index rows don't set it)" "$t" ""
  done
}

# ---- R1 on the web mock: one repo on trunk ------------------------------------------------------------------------
P="$WORK/web" A=$KW
new_git "$P" trunk; mkdir -p "$P/.kit"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
r1_plan "$P/docs/specs"; approve
git -C "$P" add -A || bail "git add in $P"
git -C "$P" commit -qm "spec $SLUG" || bail "git commit in $P"
hw preflight "$SLUG"; code "fixture (web): preflight passes" 0
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture (web): init makes the run" 0
J=$(runfile); [[ -f "$J" ]] || bail "no run file in $P"
eq "fixture (web): the run has the nine tasks" "$(jq '.tasks | length' "$J")" 9
r1_cases web

# ---- R1 on the workspace mock: repos under src/, specs at the root -------------------------------------------------
P="$WORK/ws" A=$KSP
mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
r1_plan "$P/specs"; approve
hw preflight "$SLUG"; code "fixture (workspace): preflight passes" 0
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture (workspace): init makes the run" 0
J=$(runfile); [[ -f "$J" ]] || bail "no run file in $P"
eq "fixture (workspace): the run has the nine tasks" "$(jq '.tasks | length' "$J")" 9
r1_cases workspace

# ---- [PROPERTY] R2: the new reader against 0.6.0's, over the pinned plans --------------------------------------------
# 0.6.0's reader (lib/hawthorne/run.sh:301-314 at 0.6.0), copied as the reference: tests can't need this repo's history.
ref_reader() {  # ref_reader <plan file> <ids, space separated> → "<id>\t<command>"
  awk -v ids="$2" '
    BEGIN { n = split(ids, a, " "); for (i = 1; i <= n; i++) known[a[i]] = 1 }
    /^\|/ { next }
    /^#+ |^[-*] |^\*\*/ {
      line = $0; gsub(/[*`:,()\[\]]/, " ", line); m = split(line, w, " ")
      for (i = 1; i <= m && i <= 4; i++) if (w[i] in known) { cur = w[i]; break }
    }
    tolower($0) ~ /^[-* ]*`?\*{0,2}verify\*{0,2}`?\*{0,2}[ ]*:/ && cur != "" {
      v = $0; sub(/^[^:]*:[ ]*/, "", v)
      if (match(v, /`[^`]+`/)) v = substr(v, RSTART + 1, RLENGTH - 2)
      gsub(/\t/, " ", v); if (v != "") print cur "\t" v
    }' "$1"
}
# The core's reader, given the plan file in place of the spec's live copy.
cat > "$WORK/new-reader.sh" <<'EOF'
#!/usr/bin/env bash
# new-reader.sh <core> <plan file> <ids>: the core's hw_plan_verifies on one plan file
set -uo pipefail
# shellcheck disable=SC1091
. "$1/lib/hawthorne/run.sh" || exit 9
declare -F hw_plan_verifies >/dev/null || { echo "no hw_plan_verifies in $1/lib/hawthorne/run.sh" >&2; exit 9; }
PLAN=$2
hw_spec_cat() { cat "$PLAN"; }
hw_plan_verifies probe "$3"
EOF
chmod +x "$WORK/new-reader.sh"
index_ids() {  # index_ids <plan file>: the ids in its ## Task index, as kit-status sync reads them, space separated
  awk '/^## / { on = (index(tolower($0), "## task index") == 1); next } on && /^[ \t]*\|/' "$1" \
    | awk -F'|' '{ c = $2; gsub(/^[ \t]+|[ \t]+$/, "", c); if (c ~ /^:?-+:?$/) next; print c }' | tail -n +2 | paste -sd' '
}
PINNED=(capability-slots core-0-6-1 core-0.3.1 core-config-trust core-enable-personal core-hawthorne-fold core-hooks
  core-install core-pipeline-places core-pipeline core-stamp-trust core-status-people core-verify-kit core-verify
  release-0-4-0 release-0-5-0 release-0-6-0 roadmap-1-0 user-steps)
if [[ ! -d "$CORE/docs/specs" ]]; then
  echo "# SKIP R2: no $CORE/docs/specs (a vendored core), so there are no plans to read"
else
  seen=0
  for s in "${PINNED[@]}"; do
    f="$CORE/docs/specs/$s/plan.md"
    if [[ ! -f "$f" ]]; then echo "# SKIP R2 $s: no $f"; continue; fi
    seen=$((seen + 1))
    ids=$(index_ids "$f")
    want=$(ref_reader "$f" "$ids")
    if [[ "$s" == core-0.3.1 ]]; then
      # The reference shows the bug it fixes: four verifies filed under the task before their own.
      out=$want
      eq "R2 $s: 0.6.0's reader files the four verifies under T2, T6, T12 and T14 (the reference is the bug)" \
        "$(grep -cE "^(T2|T6|T12|T14)"$'\t' <<<"$want")" 4
      want=$(awk -F'\t' 'BEGIN { OFS = "\t"; m["T2"] = "T3"; m["T6"] = "T7"; m["T12"] = "T13"; m["T14"] = "T15" }
        { if ($1 in m) $1 = m[$1]; print }' <<<"$want")
    fi
    got=$("$WORK/new-reader.sh" "$CORE" "$f" "$ids" 2>&1); r=$?
    if (( r != 0 )); then out=$got; bad "R2 $s: the core's reader exits 0 (exit $r)"; continue; fi
    if [[ "$got" == "$want" ]]; then ok
    else out=$(diff <(printf '%s\n' "$want") <(printf '%s\n' "$got")); bad "R2 $s: the verifies equal 0.6.0's$(if [[ "$s" == core-0.3.1 ]]; then echo ", with T3, T7, T13 and T15 moved to their own tasks"; fi)"; fi
  done
  (( seen > 0 )) || echo "# SKIP R2: none of the pinned plans is in $CORE/docs/specs"
fi

finish
