#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, jq and Markdown backticks
# core-0-9-0-locked, review r1, findings 1 to 8 on the pinned table, its approval and the guard (B-136; R2 to R4, R6, R7,
# R10, R11, R14, R15). Each has the reviewed case and its nearest neighbour that passes.
# 1. approve shows the pinned rows it approves, and resume --new-overlay the ones it unlocks, before the run starts. With
#    nothing pinned neither says a word of it. The approval hash is never over a row that approve didn't print.
# 2. A row that is in the run file for only part of start or resume never reaches pinned.json.
# 3. init refuses a control character in `change`, as in `file`; a tab and UTF-8 text stay. overlay and approve print no raw
#    control character from a run file edited to hold one, a newline that would make a line of its own included.
# 4. In a workspace reached through a symlink, a pin for one repo doesn't open the same path in a nested one of that name.
# 5. With .agent/allow-test-edits there, Moab's preflight names the file, on screen and in what it records.
# 6. A heading with a suffix, an indented row and CRLF line ends refuse at init, where the section or the row was dropped.
# 7. A NUL in a plan.md with the section refuses; without the section init goes ahead, as it did in 0.8.3.
# 8. A table past 128 KiB, the most one argument can hold, goes from init to the session; no empty run file stays behind.
# 1 and 2 change the run file inside a tool call, at each call that reads it in turn, so they don't depend on which calls
# there are or how many: only what was printed, approved and written counts.
# Both mock kits where a finding is about both. A stub lead first on PATH. Synthetic data only; none of this repo's git
# history; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN MOAB_STATUS HW_EXTRA_MANAGED_DIR CORE_HOME
unset KIT_STATUS_NOW CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD
unset VERIFY_FAST_MODE AGENT_ISOLATION GUARD_HOOK SPECS_TRACKED BRANCH_PREFIX RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME
unset XDG_STATE_HOME MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG MOCK_SKIP_GATE WS_SKIP_CHECKS VENDORED_PATHS
unset AGENT_IMPLEMENTER OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES HERDR_ENV
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C GIT_CEILING_DIRECTORIES="$WORK"
cleanup() { local f; for f in "$WORK"/c/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.3 HAWTHORNE_NOTIFY="$WORK/bin/notify"
umask 022
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status" MB="$CORE/bin/moab"
ONE=pin-fix
NOW=1893456000
export MOCK_NOW=$NOW
bail() { echo "Bail out! $*"; printf '%s\n' "$out" | head -n 40; exit 2; }
mkdir -p "$WORK/c" "$WORK/swap" "$WORK/full"

# ---- Stubs -----------------------------------------------------------------------------------------------------------
# The lead: session n runs $STUB_DIR/plan-<n>, then ends the run. A plan sees PIN_AT and OTHER_AT, and
#   tguard <label> <file>: an edit of <file>, put to the test guard with this session's environment, as its hooks have
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then
  jq -cn --argjson e "${STUB_LOGIN_EXPIRES:-0}" '{loggedIn: true, authMethod: "stub"} + (if $e > 0 then {loginExpiresAt: ($e | todate)} else {} end)'; exit 0
fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.approved' | wc -l) + 1 )); me="$STUB_DIR/call-$n"
printf '%s\n' "${HAWTHORNE_APPROVED-(unset)}" > "$me.approved"
tguard() {
  jq -cn --arg f "$2" --arg d "$PWD" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $d,
    tool_input: {file_path: $f, old_string: "a", new_string: "b", replace_all: false}}' | "$CORE/hooks/kit-guard-tests.sh" > "$me.$1" 2>&1
  echo "exit $?" >> "$me.$1"
}
[[ ! -f "$STUB_DIR/plan-$n" ]] || . "$STUB_DIR/plan-$n"
printf 'stopped\n' > .agent/hawthorne/stop
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "NAME   IMAGE   STATUS"' > "$WORK/bin/docker"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
# $WORK/swap, first on PATH for the cases that ask: the SWAP_AT-th call of jq, cat or cp that reads the run file (by name
# or on stdin) finds it changed by SWAP_WITH. With SWAP_FOR=call it is put back right after that call; else it stays.
for c in jq cat cp; do
  { printf '#!/usr/bin/env bash\nREAL=%q JQ=%q CAT=%q\n' "$(type -P "$c")" "$(type -P jq)" "$(type -P cat)"; cat <<'EOF'; } > "$WORK/swap/$c"
hit=0
for a in "$@"; do [[ ! "$a" -ef "$RJ" ]] || hit=1; done
[[ ! /dev/stdin -ef "$RJ" ]] || hit=1
(( hit )) || exec "$REAL" "$@"
echo x >> "$SWAP_DIR/calls"
n=$(wc -l < "$SWAP_DIR/calls")
if (( n < SWAP_AT )) || ! mkdir "$SWAP_DIR/fired" 2>/dev/null; then exec "$REAL" "$@"; fi
"$CAT" "$RJ" > "$SWAP_DIR/before"
"$JQ" "$SWAP_WITH" "$SWAP_DIR/before" > "$SWAP_DIR/changed"
"$CAT" "$SWAP_DIR/changed" > "$RJ"
[[ "$SWAP_FOR" == call ]] || exec "$REAL" "$@"
"$REAL" "$@"; rc=$?
"$CAT" "$SWAP_DIR/before" > "$RJ"
exit $rc
EOF
done
# $WORK/full, the same way: a jq that writes into a file of the run's directory fails, as on a full disk.
{ printf '#!/usr/bin/env bash\nREAL=%q\n' "$(type -P jq)"; cat <<'EOF'; } > "$WORK/full/jq"
for f in "$HWD"/* "$HWD"/.[!.]*; do
  if [[ -f "$f" && /dev/stdout -ef "$f" ]]; then echo "jq: no space left" >&2; exit 5; fi
done
exec "$REAL" "$@"
EOF
chmod +x "$WORK/bin/"* "$WORK/swap/"* "$WORK/full/"*
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
ks() { run "$KST" "$@"; [[ "$rc" == 0 ]] || bail "kit-status $* ($M)"; }
g() { run git -C "$ROOT" "$@"; [[ "$rc" == 0 ]] || bail "git $* ($M)"; }
has_text() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted: $2)"; fi; }
no_text() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }
same() { if cmp -s "$2" "$3"; then ok; else out=$(cmp "$2" "$3" 2>&1; head -c 300 "$2" 2>&1); bad "$1"; fi; }  # for text too long to show
rjq() { jq "$@" "$RJ"; }
edit_run() { jq "$@" "$RJ" > "$WORK/$M-edit.tmp" && cat "$WORK/$M-edit.tmp" > "$RJ"; }  # edit_run <jq args>
ctrl() { tr -d '\011\012\040-\176\200-\377' <<<"$out" | wc -c | tr -d ' '; }  # control bytes in $out, tab and newline aside
clean() { local n; n=$(ctrl); if [[ "$n" == 0 ]]; then ok; else out=$(cat -v <<<"$out"); bad "$1: $n raw control characters are printed"; fi; }
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.approved' | wc -l | tr -d ' '; }  # the sessions the stub has seen
runs() { cat "$HWD/current" 2>/dev/null; find "$HWD" -name 'run-*' 2>/dev/null | sort; }
empties() { find "$HWD" -name 'run-*.json' -size 0 2>/dev/null; }
at_run() {  # the paths of the run `current` names
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  DIR="$APPROVED/$(printf '%s' "$ROOT" | sha256sum | cut -c1-16)/$ID"; PJ="$DIR/pinned.json"
  export RJ HWD
}
save() { rm -rf "$WORK/$M-$1"; mkdir "$WORK/$M-$1"; cp -a "$HWD" "$WORK/$M-$1/hwd"; [[ ! -d "$APPROVED" ]] || cp -a "$APPROVED" "$WORK/$M-$1/approved"; }
back() {  # back <name>: the run and the approved directory as they were at save <name>, with no sessions and no plans
  rm -rf "$HWD" "$APPROVED"; cp -a "$WORK/$M-$1/hwd" "$HWD"; [[ ! -d "$WORK/$M-$1/approved" ]] || cp -a "$WORK/$M-$1/approved" "$APPROVED"
  rm -f "$STUB_DIR"/*; at_run
}
wait_finished() {  # wait_finished <label>: no supervisor, and the run file says it ended
  local i
  for (( i = 0; i < 600; i++ )); do
    [[ ! -f "$HWD/pid" && "$(rjq -r '.finished_at // ""' 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 5 "$HWD"/supervise-*.log 2>/dev/null); bad "$1: the run ends"; return 1
}
went_ahead() {  # went_ahead <label>: after a start or resume from a state with no session: one ran. $out stays what it said
  local said=$out
  code "$1: goes ahead" 0; [[ "$rc" == 0 ]] || return 1
  wait_finished "$1" || return 1
  eq "$1: one session" "$(calls)" 1
  eq "$1: the run ends as its lead asked" "$(rjq -r '"\(.stop_reason) \(.stop_detail)"')" "stopped null"
  out=$said
}
approval_hash() {  # approval_hash <run file>: the core's own hash of the overlay and that run file
  bash -c 'set -uo pipefail; CORE_HOME=$1
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/hawthorne/overlay.sh"
    OVERLAY=$2 RUN_JSON=$3; hw_approval_hash' _ "$CORE" "$HWD/settings.json" "$1" 2>&1
}

# ---- plan.md ---------------------------------------------------------------------------------------------------------
COLS=$'| file | task | change |\n|---|---|---|'
HEAD_LINE='pinned locked edits (the test guard unlocks these files for this run only):'
plan_text() {  # plan_text [<section, heading and all>]: T1 and T2. Another section's indented row is nobody's business
  local t
  printf '# Plan\n\n## Notes\n\nSomething small.\n\n  | `tests/elsewhere.sh` | T1 | indented, in another section |\n\n## Tasks\n'
  for t in T1 T2; do printf '\n### %s: part %s\n- goal: part %s\n- verify: `%s`\n' "$t" "$t" "$t" "$VCMD"; done
  [[ -z "${1:-}" ]] || printf '\n%s\n' "$1"
  printf '\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
  for t in T1 T2; do printf '| %s | S | - | - | part %s |\n' "$t" "$t"; done
}
put_plan() {  # put_plan: stdin is the plan init reads, committed where specs are in git, so the tree stays clean
  cat > "$ROOT/$SD/$ONE/plan.md"
  [[ "$M" == web ]] || return 0
  g add "$SD/$ONE/plan.md"; git -C "$ROOT" diff --cached --quiet || g commit -q -m "plan of $ONE"
}
section() { printf '%s\n\n%s\n%s' "${2:-## Pinned locked edits}" "$COLS" "$1"; }  # section <rows> [<heading>]
pin_plan() { if [[ -n "$1" ]]; then plan_text "$(section "$1")"; else plan_text; fi | put_plan; }  # pin_plan <rows, or nothing for no section>
init() {  # init: a run of its own, a minute after the last
  NOW=$((NOW + 60))
  run env HAWTHORNE_NOW="$NOW" "$HW" init "$ONE" --budget 2h --heartbeat 0 --delegation-file "$WORK/deleg.md"; at_run
}
refused() {  # refused <label>: after init, with $before what runs said: exit 2, no run file, and nothing raw on the terminal
  local said=$out
  code "$1: init refuses" 2
  eq "$1: no run file is written" "$(runs)" "$before"; out=$said
  clean "$1"; out=$said
}
pinned_none() {  # pinned_none <label>: after init: it goes ahead, with nothing pinned and nothing said of it
  local said=$out
  code "$1: init goes ahead" 0; hasnt "$1: and says nothing of pins" '[Pp]inned'
  [[ "$rc" != 0 ]] || eq "$1: .pinned is []" "$(rjq -c .pinned)" '[]'
  out=$said
}

# ---- What is printed -------------------------------------------------------------------------------------------------
row_line() { printf '  %s %s  %s  (%s)' "$ONE" "$2" "$1" "$3"; }  # row_line <file> <task> <change>: as init prints it
block() { awk -v h="$HEAD_LINE" '$0 == h { on = 1; print; next } on && /^  / { print; next } { on = 0 }' <<<"$out"; }
shows() { local said=$out; eq "$1" "$(block)" "$2"; out=$said; }  # shows <label> <block>: exactly these rows, under init's line

# ---- The two mocks ---------------------------------------------------------------------------------------------------
home() {  # home <name>: a HOME, a stub directory and a checkout path of its own, so suites can run side by side
  export HOME="$WORK/home-$1" STUB_DIR="$WORK/stub-$1"; ROOT="$WORK/c/$1"
  mkdir -p "$HOME/.claude" "$STUB_DIR"; printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
}
base_tests() {  # base_tests <repo>: the two locked tests the cases use, $PIN and $OTHER
  mkdir -p "$1/$(dirname "$2")"; echo a > "$1/$2"; echo a > "$1/$3"
  git -C "$1" add "$2" "$3" || bail "git add in $1"
  git -C "$1" commit -qm "the base's tests" || bail "git commit in $1"
}
make_web() {
  M=web SD=docs/specs VCMD="mock-verify fast"; home web
  export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
  printf '.agent/\n.claude/\n' > "$ROOT/.git/info/exclude"
  g add .kit; g commit -q -m kit
  PIN=unit/a.mockspec OTHER=unit/b.mockspec
  base_tests "$ROOT" "$PIN" "$OTHER"
}
make_workspace() {
  local r
  M=workspace SD=specs VCMD="ws-verify quick"; home workspace
  export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
  mkdir -p "$ROOT/.wskit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
  echo $(( MOCK_NOW + 10 * 3600 )) > "$ROOT/.wskit/credential"
  for r in pkga pkgb; do new_git "$ROOT/src/$r"; printf '.claude/worktrees/\n' > "$ROOT/src/$r/.git/info/exclude"; done
  PIN=src/pkga/web/checks/a.t OTHER=src/pkga/web/checks/b.t
  base_tests "$ROOT/src/pkga" "${PIN#src/pkga/}" "${OTHER#src/pkga/}"
}
setup() {  # the spec approved, preflight passed, and the states the cases start from
  local L="fixture ($M)"
  cd "$ROOT" || exit 2
  HWD="$ROOT/.agent/hawthorne"
  APPROVED="$HOME/.local/state/$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER")/hawthorne/approved"
  export PIN_AT="$ROOT/$PIN" OTHER_AT="$ROOT/$OTHER"
  ROWS="| \`$PIN\` | T1 | \`fn\` prints 100%s |
| \`tests/with space.sh\` | T2 | it says \"done\" |"
  BLOCK="$HEAD_LINE"$'\n'"$(row_line "$PIN" T1 '`fn` prints 100%s')"$'\n'"$(row_line "tests/with space.sh" T2 'it says "done"')"
  EVIL_ROW="| \`$OTHER\` | T1 | added at night |" EVIL_LINE=$(row_line "$OTHER" T1 "added at night")
  EVIL_JQ=".pinned += [{slug: \"$ONE\", file: \"$OTHER\", task: \"T1\", change: \"added at night\"}]"
  mkdir -p "$ROOT/$SD/$ONE"; printf '# %s\n\nSomething small.\n' "$ONE" > "$ROOT/$SD/$ONE/requirements.md"
  plan_text > "$ROOT/$SD/$ONE/plan.md"
  ks init "$ONE"; ks sync "$ONE"; ks set "$ONE" phase approved
  [[ "$M" != web ]] || { g add "$SD"; g commit -q -m specs; }
  hw preflight "$ONE"; [[ "$rc" == 0 ]] || bail "preflight ($M)"

  init; code "$L: init, nothing pinned" 0; hw dry-run; hw overlay; code "$L: overlay, nothing pinned" 0; save plain
  pin_plan "$ROWS"
  init; code "$L: init" 0; shows "$L: init shows the rows" "$BLOCK"
  hw dry-run; hw overlay; code "$L: overlay" 0; shows "$L: overlay shows them" "$BLOCK"; save written
  hw approve "$ID"; code "$L: approve" 0; save approved
  hw start "$ID"; went_ahead "$L: start"; eq "$L: pinned.json" "$(cat "$PJ" 2>&1)" "$(rjq -c .pinned)"; save started
}

# ==== 1. What approve and resume --new-overlay show ===================================================================
swapped() {  # swapped <call> <for> <command...>: the run file gains EVIL_JQ's row at that call; $fired says whether it did
  local at=$1 how=$2; shift 2
  rm -rf "$WORK/$M-swap"; mkdir "$WORK/$M-swap"
  run env PATH="$WORK/swap:$PATH" SWAP_DIR="$WORK/$M-swap" SWAP_AT="$at" SWAP_FOR="$how" SWAP_WITH="$EVIL_JQ" "$@"
  fired=0; [[ ! -d "$WORK/$M-swap/fired" ]] || fired=1
}
all_rows() { local l; while IFS= read -r l; do grep -qxF -- "$l" <<<"$out" || return 1; done <<<"$1"; }  # all_rows <block>: $out has each line
approve_race() {  # approve_race <for>: the last round has no change in it, and is the control
  local L="1 ($M), the run file changes while approve runs, for $1" k hg he sha why="" wrong=0 evil said
  back written; hg=$(approval_hash "$RJ"); evil="$WORK/$M-evil.json"; jq "$EVIL_JQ" "$RJ" > "$evil"; he=$(approval_hash "$evil")
  if [[ "$hg" =~ ^[0-9a-f]{64}$ && "$he" =~ ^[0-9a-f]{64}$ && "$hg" != "$he" ]]; then ok; else out="$hg / $he"; bad "fixture: $L: the row changes the hash"; fi
  for (( k = 1; k <= 200; k++ )); do
    back written; swapped "$k" "$1" "$HW" approve "$ID"
    sha=$(rjq -r '.approved.sha // "none"' 2>&1) said=""
    case "$sha" in
      none) (( rc != 0 )) || said="it says approved, and nothing is" ;;
      "$hg") all_rows "$BLOCK" || said="the rows it approved aren't all printed" ;;
      "$he") all_rows "$BLOCK"$'\n'"$EVIL_LINE" || said="it approved the row added meanwhile, and didn't print it" ;;
      *) said="the hash is over something else: $sha" ;;
    esac
    if [[ -n "$said" ]]; then wrong=$((wrong + 1)); (( wrong > 3 )) || why+="at call $k: $said"$'\n'; fi
    (( fired )) || break
  done
  if (( k > 1 && k <= 200 )); then ok; else bad "fixture: $L: the change was made at some call, and each was tried ($k)"; fi
  eq "$L: without a change, the rows as they were are approved" "$sha" "$hg"
  out="$wrong of $k rounds wrong"$'\n'"$why"; if (( wrong == 0 )); then ok; else bad "$L: no hash over a row that wasn't printed"; fi
}
finding_1() {
  local L="1 ($M)" more="$BLOCK"$'\n'"$EVIL_LINE" at

  back written; hw approve "$ID"; code "$L, approve: exit 0" 0; shows "$L: approve shows the rows, as init does" "$BLOCK"
  # A campaign's stage has its own last line, and returns there.
  back written; edit_run '.campaign = {name: "demo", stage: "S1"}'
  hw approve "$ID"; code "$L, approve a stage: exit 0" 0; has_text "fixture: $L: it is a stage" "moab start demo"
  shows "$L: approve shows a stage's rows too" "$BLOCK"
  pin_plan ""; back plain; hw approve "$ID"; code "$L, approve, nothing pinned: exit 0" 0
  hasnt "$L, approve, nothing pinned: no word of it" '[Pp]inned'
  eq "$L, approve, nothing pinned: its next line is its last, as before" "$(awk 'on; /^approved: /{ on = 1 }' <<<"$out")" "Start it from your own shell: hawthorne start"
  hw start "$ID"; went_ahead "$L, start, nothing pinned"; rm -f "$STUB_DIR"/*
  hw resume "$ID" --new-overlay; went_ahead "$L, resume --new-overlay, nothing pinned"
  hasnt "$L, resume --new-overlay, nothing pinned: no word of it" '[Pp]inned'

  # The lead adds a row overnight, to plan.md and to the run file. In the morning the user is told to approve.
  back started; pin_plan "$ROWS"$'\n'"$EVIL_ROW"; edit_run "$EVIL_JQ"
  hw resume "$ID"; code "$L, a row added overnight: resume refuses" 2; has_text "$L, a row added overnight: and says to approve" "hawthorne approve"
  hw approve "$ID"; code "$L, a row added overnight: approve" 0; shows "$L, a row added overnight: approve shows it" "$more"
  rm -f "$STUB_DIR"/*; hw resume "$ID" --new-overlay; went_ahead "$L, a row added overnight: resume --new-overlay"
  shows "$L, a row added overnight: resume --new-overlay shows it" "$more"
  at=$(awk -v h="$HEAD_LINE" '/^watch it: / { print "after the launch"; exit } $0 == h { print "before it"; exit }' <<<"$out")
  eq "$L: resume --new-overlay shows the rows before the run starts" "$at" "before it"
  eq "$L: and they are the ones it unlocks" "$(cat "$PJ" 2>&1)" "$(rjq -c .pinned)"
  pin_plan "$ROWS"

  back started; rm -rf "$DIR"; hw resume "$ID" --new-overlay; went_ahead "$L, resume --new-overlay with no copy"
  shows "$L: resume --new-overlay with no copy shows them" "$BLOCK"

  approve_race call
  [[ "$M" == web ]] || approve_race good
}

# ==== 2. A row that is there for part of start or resume ==============================================================
# HAWTHORNE_BACKEND=none refuses at the launch itself, the last step, so no supervisor reads the run file meanwhile.
write_race() {  # write_race <for> <saved state> <command> [<flag>]: the last round has no change in it, and is the control
  local L="2 ($M), a row in the run file for ${1/call/one read} of $3${4:+ $4}" k why="" wrong=0 want got=""
  want=$(jq -c .pinned "$WORK/$M-approved/hwd/${RJ##*/}")
  for (( k = 1; k <= 200; k++ )); do
    back "$2"; [[ "$3" != resume || -n "${4:-}" ]] || rm -rf "$DIR"  # a plain resume writes the copy only when there is none
    swapped "$k" "$1" env HAWTHORNE_BACKEND=none "$HW" "$3" "$ID" ${4:+"$4"}
    got=""; [[ ! -e "$PJ" ]] || got=$(cat "$PJ" 2>&1)
    if [[ -n "$got" && "$got" != "$want" ]]; then wrong=$((wrong + 1)); (( wrong > 3 )) || why+="at call $k, pinned.json: $got"$'\n'; fi
    (( fired )) || break
  done
  if (( k > 1 && k <= 200 )); then ok; else bad "fixture: $L: the change was made at some call, and each was tried ($k)"; fi
  has_text "fixture: $L: without a change it gets to the launch" "neither Herdr nor tmux"
  eq "$L: without a change, pinned.json holds the approved rows" "$got" "$want"
  out="$wrong of $k rounds wrong"$'\n'"$why"; if (( wrong == 0 )); then ok; else bad "$L: it never reaches pinned.json"; fi
}
finding_2() {
  back approved
  write_race call approved start
  [[ "$M" != web ]] || return 0  # the rest on the workspace mock only: the same code, with half the calls to go through
  write_race good approved start
  write_race call started resume
  write_race call started resume --new-overlay
}

# ==== 3. Control characters ===========================================================================================
finding_3() {
  local L c name f loc text
  local good='| `tests/fine.sh` | T1 | finechange |'
  while IFS='|' read -r name c; do
    L="3 ($M), $name in change"; printf -v c '%b' "$c"
    pin_plan "$good"$'\n''| `tests/zqfile.sh` | T2 | zqchange a'"$c"'b |'; before=$(runs); init
    refused "$L"; has "$L: names the row" 'zqfile|zqchange'; hasnt "$L: and not the good one" 'tests/fine|finechange'
  done <<'EOF'
an escape sequence|\033[2K
a carriage return|\015
0x01|\001
DEL|\177
EOF
  # The neighbours: a tab, and text outside ASCII, in whatever locale.
  L="3 ($M), a tab in change"; pin_plan $'| `tests/fine.sh` | T1 | before\tafter |'; init
  code "$L: init goes ahead" 0; eq "$L: it reads as a space, as before" "$(rjq -r '.pinned[0].change')" "before after"
  text=$'caf\xc3\xa9 \xe2\x80\x94 na\xc3\xafve'
  pin_plan "| \`tests/fine.sh\` | T1 | $text |"
  for loc in C $(locale -a 2>/dev/null | grep -iE '^(C|en_US)\.utf-?8$'); do
    L="3 ($M), an accent and a dash in change, LC_ALL=$loc"; LC_ALL=$loc init
    code "$L: init goes ahead" 0; eq "$L: the run file has it" "$(rjq -r '.pinned[0].change')" "$text"
    shows "$L: init prints it unchanged" "$HEAD_LINE"$'\n'"$(row_line tests/fine.sh T1 "$text")"
    LC_ALL=$loc hw dry-run; LC_ALL=$loc hw overlay; shows "$L: overlay too" "$HEAD_LINE"$'\n'"$(row_line tests/fine.sh T1 "$text")"
    LC_ALL=$loc hw approve "$ID"; shows "$L: and approve" "$HEAD_LINE"$'\n'"$(row_line tests/fine.sh T1 "$text")"
  done
  pin_plan "$ROWS"

  # The lead can write the run file itself, so plan.md's check isn't enough for what is printed from it.
  c=$(printf '\033[1A\033[2K\007\010\015\001\177'; echo x); c=${c%x}
  for f in slug task file change; do
    back written; edit_run --arg f "$f" --arg c "$c" '.pinned[0][$f] = "zq\($f)" + $c + "\nforged by \($f)"'
    for name in overlay approve; do
      L="3 ($M), $name, control characters in the run file's $f"; hw "$name" "$ID"
      code "$L: exit 0" 0; has_text "$L: the row's text is there" "zq$f"
      hasnt "$L: a newline makes no line of its own" "^ *forged by $f"; clean "$L"
    done
  done
}

# ==== 5, hawthorne's side. Moab's is below ============================================================================
finding_5() {
  local L="5 ($M), hawthorne preflight" first
  : > "$ROOT/.agent/allow-test-edits"
  run bash -c '"$1" preflight "$2" 2>/dev/null' _ "$HW" "$ONE"; first=$(head -n 1 <<<"$out")
  code "$L with the override there: exit 2" 2
  if [[ -z "$first" || "$first" == "note  "*".agent/allow-test-edits"* ]]; then ok; else bad "$L: the first line of its stdout, if any, is a note naming the file"; fi
  hw preflight "$ONE"; code "$L with the override there: exit 2, stderr shown" 2
  has_text "$L: the refusal is as it was" "refused: .agent/allow-test-edits exists, which unlocks every existing test."
  hasnt "$L: no check line" '^(ok|FAIL) '
  rm -f "$ROOT/.agent/allow-test-edits"
  hw preflight "$ONE"; code "$L without it: passes" 0; no_text "$L without it: no word of it" allow-test-edits
}

# ==== 6. Parts of the table that were dropped without a word ==========================================================
crlf() { awk '{ printf "%s\r\n", $0 }'; }
finding_6() {
  local L h row='| `tests/zqfile.sh` | T2 | zqchange |' fine='| `tests/fine.sh` | T1 | finechange |' want
  for h in '## Pinned locked edits (zqsuffix)' '## Pinned locked edits: zqsuffix' '## PINNED Locked Edits for zqsuffix'; do
    L="6 ($M), the heading '$h'"; plan_text "$(section "$row" "$h")" | put_plan; before=$(runs); init
    refused "$L"; has_text "$L: names the line" zqsuffix
  done
  for h in '  ' $'\t' ' '; do
    L="6 ($M), a row indented by $(printf %q "$h")"; pin_plan "$fine"$'\n'"$h$row"; before=$(runs); init
    refused "$L"; has "$L: names the line" 'zqfile|zqchange'
  done
  L="6 ($M), the whole table indented"; plan_text "$(section "$row" | awk 'NR > 1 && NF { $0 = "  " $0 } 1')" | put_plan; before=$(runs); init
  refused "$L"; has "$L: names the section" '[Pp]inned locked edits'
  L="6 ($M), a CRLF plan.md with the section"; plan_text "$(section "$row")" | crlf | put_plan; before=$(runs); init
  refused "$L"; has "$L: names the section" '[Pp]inned locked edits'

  # The neighbours.
  want="$HEAD_LINE"$'\n'"$(row_line tests/fine.sh T1 finechange)"
  for h in '## Pinned locked edits' '## PINNED LOCKED EDITS' $'## pinned Locked edits  \t'; do
    L="6 ($M), the heading $(printf %q "$h")"; plan_text "$(section "$fine" "$h")" | put_plan; init
    code "$L: init goes ahead" 0; shows "$L: with its row" "$want"
  done
  plan_text | put_plan; init; pinned_none "6 ($M), no section"
  plan_text | crlf | put_plan; init; pinned_none "6 ($M), a CRLF plan.md with no section"
  for h in '## Pinned' '## Pinned edits' '## Locked edits'; do
    plan_text "$(section "$fine" "$h")" | put_plan; init; pinned_none "6 ($M), a table under '$h'"
  done
}

# ==== 7. A NUL in plan.md =============================================================================================
finding_7() {
  local L name text nul=$'\001'  # stands for the NUL, which bash can't hold, until with_nul writes the plan
  with_nul() { tr '\001' '\000' | put_plan; before=$(runs); init; }
  while IFS= read -r name; do
    L="7 ($M), a NUL in $name, with the section"
    text=$(plan_text "$(section '| `tests/zqfile.sh` | T2 | zqchange |')")
    case "$name" in
      file) text=${text/zqfile/zq${nul}file} ;;
      change) text=${text/zqchange/zq${nul}change} ;;
      *) text=${text/Something small/Something${nul} small} ;;
    esac
    with_nul <<<"$text"
    if [[ "$(tr -dc '\000' < "$ROOT/$SD/$ONE/plan.md" | wc -c | tr -d ' ')" == 1 ]]; then ok; else bad "fixture: $L: plan.md holds one"; fi
    refused "$L"; has "$L: names the file" 'plan\.md'; has "$L: and what is wrong" 'NUL|[Nn]ull? byte'
    hasnt "$L: in the core's words, not bash's" 'warning: |command substitution|\.sh: '
  done <<<$'file\nchange\nthe prose of another section'
  text=$(plan_text); text=${text/Something small/Something${nul} small}; with_nul <<<"$text"
  if [[ "$(tr -dc '\000' < "$ROOT/$SD/$ONE/plan.md" | wc -c | tr -d ' ')" == 1 ]]; then ok; else bad "fixture: 7 ($M), no section: plan.md holds one"; fi
  pinned_none "7 ($M), a NUL and no section"
  pin_plan "$ROWS"
}

# ==== 8. A table past 128 KiB =========================================================================================
finding_8() {
  local L="8 ($M), a table of 2000 rows" n=2000 rows tsv="$WORK/$M-big.tsv" want="$WORK/$M-big.json" size
  # The last row is the mock's own locked test, so a session can ask the guard for it.
  awk -v n="$n" -v pin="$PIN" 'BEGIN { for (i = 1; i <= n; i++)
    printf "%s\tT%d\trow %04d: the expected text of this case gains a line\n", (i == n ? pin : sprintf("tests/big/test-%04d.sh", i)), i % 2 + 1, i }' > "$tsv"
  jq -Rnc --arg s "$ONE" '[inputs | split("\t") | {slug: $s, file: .[0], task: .[1], change: .[2]}]' < "$tsv" > "$want"
  size=$(wc -c < "$want" | tr -d ' ')
  if (( size > 131072 && size < 1048576 )); then ok; else out=$size; bad "fixture: $L: the rows are past one argument's limit and under the guard's"; fi
  rows=$(awk -F'\t' '{ printf "| `%s` | %s | %s |\n", $1, $2, $3 }' "$tsv")
  pin_plan "$rows"; init
  code "$L: init goes ahead" 0; eq "$L: no empty run file" "$(empties)" ""
  if [[ "$rc" == 0 ]]; then
    rjq -c .pinned > "$WORK/$M-big.got" 2>&1; same "$L: .pinned holds every row, in order" "$WORK/$M-big.got" "$want"
    eq "$L: init prints each, under its line" "$(block | grep -c '(row [0-9]*: ')" "$n"
    hw dry-run; hw overlay; code "$L: overlay" 0; hw approve "$ID"; code "$L: approve" 0
    eq "$L: approve prints each" "$(block | grep -c '(row [0-9]*: ')" "$n"
    rm -f "$STUB_DIR"/*; printf '%s\n' 'tguard pin "$PIN_AT"; tguard other "$OTHER_AT"' > "$STUB_DIR/plan-1"
    hw start "$ID"; went_ahead "$L: start"
    same "$L: pinned.json holds every row" "$PJ" "$want"
    eq "$L: the guard opens the last one" "$(cat "$STUB_DIR/call-1.pin" 2>&1)" "exit 0"
    out=$(cat "$STUB_DIR/call-1.other" 2>&1); has "$L: and no other" '^exit 2$'
  fi
  pin_plan "$ROWS"

  # Whatever stops the write, an empty run file mustn't be what is left of it.
  L="8 ($M), the run file can't be written"; NOW=$((NOW + 60))
  run env PATH="$WORK/full:$PATH" HAWTHORNE_NOW="$NOW" "$HW" init "$ONE" --budget 2h --heartbeat 0 --delegation-file "$WORK/deleg.md"
  eq "$L: no empty run file is left" "$(empties)" ""
  init; code "$L: the next init goes ahead" 0
}

suite() { "$1"; setup; finding_1; finding_2; finding_3; finding_5; finding_6; finding_7; finding_8; }

# ==== 5. Moab's preflight, which passes on only some of hawthorne's lines ==============================================
campaign() {  # campaign <web|workspace>: one stage over one spec, prepared and approved
  local p deps='| id | size | deps | milestones | goal |' T0=1793642400  # 2026-11-02T18:00:00Z
  export MOAB_NOW=$T0 MOCK_NOW=$T0 STUB_LOGIN_EXPIRES=$(( T0 + 30 * 86400 ))
  M="moab-$1"; home "$M"
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  if [[ "$1" == web ]]; then
    SD=docs/specs VCMD="mock-verify fast"; new_git "$ROOT"
    mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; printf '.agent/\n.claude/\n' > "$ROOT/.git/info/exclude"
  else
    SD=specs VCMD="ws-verify quick"; mkdir -p "$ROOT/.wskit" "$ROOT/src"
    printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"; echo "$STUB_LOGIN_EXPIRES" > "$ROOT/.wskit/credential"
    for p in pkga pkgb; do
      new_git "$ROOT/src/$p"; printf '.claude/worktrees/\n' > "$ROOT/src/$p/.git/info/exclude"
      git init -q --bare "$WORK/$p.remote.git"; git -C "$ROOT/src/$p" remote add origin "$WORK/$p.remote.git"
      run git -C "$ROOT/src/$p" push -q -u origin main; [[ "$rc" == 0 ]] || bail "git push ($M)"
    done
  fi
  cd "$ROOT" || exit 2
  mkdir -p "$SD/alpha" "$SD/demo"; printf '# alpha\n\nSomething small.\n' > "$SD/alpha/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: goes well in pkga\n- `verify`: `%s`\n\n## Task index\n%s\n|---|---|---|---|---|\n| T1 | S | - | - | goes well in pkga |\n' \
    "$VCMD" "$deps" > "$SD/alpha/plan.md"
  ks init alpha; ks sync alpha; ks set alpha phase approved
  cat > "$SD/demo/campaign.md" <<EOF
# Campaign: Override demo

## Goal
The demo is done, in one night.

## Definition of done
- $VCMD passes on the base with alpha merged.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 5
- Hours a night: 2

## Stages

### S1: The work
- Covers: alpha
- Depends on: none
- Exit criteria:
  - alpha's tasks are done

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the reviews.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
  if [[ "$1" == web ]]; then
    g add .kit docs; g commit -qm "kit, spec and campaign"
    git init -q --bare "$WORK/web.remote.git"; g remote add origin "$WORK/web.remote.git"; g push -q -u origin main
  fi
  HWD="$ROOT/.agent/hawthorne" ST="$ROOT/.agent/moab/demo/campaign.json"
  APPROVED="$HOME/.local/state/$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER")/hawthorne/approved"
  for p in init approve prep; do run "$MB" "$p" demo; [[ "$rc" == 0 ]] || bail "moab $p ($M): exit $rc"; done
  at_run; hw approve "$ID"; [[ "$rc" == 0 ]] || bail "hawthorne approve ($M)"
}
moab_suite() {
  local L cmd said file='.agent/allow-test-edits'
  campaign "$1"
  # The workspace mock's health check always has a note that its WEAKENED_FILES leaves the override out: that one isn't it.
  shown() { grep -F -- "$file" <<<"$out" | grep -vc WEAKENED_FILES; }  # lines of $out that say the file is there
  named() { jq --arg f "$file" '[.preflight[-1].lines[] | select(contains($f) and (contains("WEAKENED_FILES") | not))] | length' "$ST" 2>&1; }  # and of what the last preflight recorded
  : > "$ROOT/$file"
  for cmd in preflight start; do
    L="5 ($1), moab $cmd with the override there"
    run timeout 120 "$MB" "$cmd" demo </dev/null; said=$out
    code "$L: doesn't go ahead" 1
    has_text "$L: hawthorne's preflight is what failed" "preflight S1: FAIL"
    if [[ "$(shown)" != 0 ]]; then ok; else bad "$L: the output names the file"; fi
    eq "$L: the preflight it recorded failed" "$(jq '.preflight[-1].ok' "$ST")" false; out=$said
    if [[ "$(named)" =~ ^[1-9] ]]; then ok; else out=$(jq '.preflight[-1]' "$ST" 2>&1); bad "$L: and its recorded lines name the file"; fi
    eq "$L: the stage stays prepared" "$(jq -r '.stages[0].status' "$ST")" prepped
    eq "$L: no session starts" "$(calls)" 0
  done
  rm -f "${ROOT:?}/$file"
  L="5 ($1), moab preflight without it"; run timeout 120 "$MB" preflight demo </dev/null; said=$out
  code "$L: passes" 0; eq "$L: no word of it" "$(shown)" 0; eq "$L: nor in what it recorded" "$(named)" 0
}

# ==== 4. Two repos of one directory name, and the workspace through a symlink =========================================
finding_4() {
  local kit="$WORK/kits/kit" W="$WORK/c/nested" L w via cwd ap x
  x=tests/x.sh
  M=nested; home nested; mkdir -p "$WORK/kits"; cp -R "$CORE/tests/mocks/workspace/kit" "$kit" || exit 2
  grep -v '^WORKSPACE_REPOS=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$kit/adapter.conf"
  printf 'WORKSPACE_REPOS=*\nWORKSPACE_REPOS=libs/*\n' >> "$kit/adapter.conf"
  mkdir -p "$W/.wskit" "$W/.agent"; printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
  for w in api libs/api; do
    new_git "$W/$w"; mkdir -p "$W/$w/tests" "$W/$w/lib"; echo a > "$W/$w/$x"; echo a > "$W/$w/lib/app.sh"
    git -C "$W/$w" add tests lib; git -C "$W/$w" commit -qm "the base's files" || bail "git commit in $w"
  done
  run git -C "$W/libs/api" worktree add -q -b wt .claude/worktrees/wt; [[ "$rc" == 0 ]] || bail "git worktree add"
  ln -s .. "$W/.agent/link"; ln -s "$W" "$WORK/c/nested-link"
  ap="$HOME/.local/state/mock-workspace-kit/hawthorne/approved/$(printf '%s' "$W" | sha256sum | cut -c1-16)/20261219T220000Z"
  mkdir -p "$ap"; printf '{"synthetic": true}\n' > "$ap/settings.json"
  pin() { jq -nc --arg f "$1" '[{slug: "demo", file: $f, task: "T1", change: "one line"}]' > "$ap/pinned.json"; }
  guard() {  # guard <cwd> <file>: an edit of it in the run
    jq -nc --arg f "$2" --arg d "$1" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $d,
      tool_input: {file_path: $f, old_string: "a", new_string: "b", replace_all: false}}' > "$WORK/nested-payload"
    run env KIT_ADAPTER="$kit/adapter.conf" HAWTHORNE_APPROVED="$ap/settings.json" "$CORE/hooks/kit-guard-tests.sh" < "$WORK/nested-payload"
  }
  opens() { guard "$2" "$3"; eq "4: $1: opens, saying nothing" "exit $rc $out" "exit 0 "; }
  blocks() {  # as a locked test that isn't pinned, never as a guard that can't run
    local why=""
    guard "$2" "$3"
    [[ "$rc" == 2 ]] || why+=" exit $rc, wanted 2;"
    [[ "$out" == "Blocked: $x is an existing test on main."* && "$out" == *"It isn't pinned for this run"* ]] || why+=" not the block of an unpinned test;"
    [[ "$out" != *"can't run"* && "$out" != *"Nothing passes until"* ]] || why+=" it reads as a guard failure;"
    if [[ -z "$why" ]]; then ok; else bad "4: $1: is blocked:$why"; fi
  }
  # The pinned file itself through a link: both answers are safe, so only a guard failure is wrong.
  either() { guard "$2" "$3"; if [[ "$rc" == 0 ]]; then eq "4: $1: opens, saying nothing" "$out" ""; else blocks "$@"; fi; }

  for w in "api libs/api" "libs/api api"; do
    L="$w"; w=${L#* } L=${L% *}  # L is pinned, w isn't
    pin "$L/$x"
    opens "$L pinned: $L/$x" "$W" "$W/$L/$x"
    blocks "$L pinned: $w/$x" "$W" "$W/$w/$x"
    for via in "$W/.agent/link" "$WORK/c/nested-link"; do
      for cwd in "$W" "$via"; do
        blocks "$L pinned: $w/$x through ${via#"$WORK/c/"}, from ${cwd#"$WORK/c/"}" "$cwd" "$via/$w/$x"
        either "$L pinned: $L/$x through ${via#"$WORK/c/"}, from ${cwd#"$WORK/c/"}" "$cwd" "$via/$L/$x"
        opens "$L pinned: source through ${via#"$WORK/c/"}, from ${cwd#"$WORK/c/"}" "$cwd" "$via/$w/lib/app.sh"
      done
    done
  done
  # A linked worktree's path is its main checkout's.
  opens "libs/api pinned: its linked worktree" "$W" "$W/libs/api/.claude/worktrees/wt/$x"
  pin "api/$x"
  blocks "api pinned: libs/api's linked worktree" "$W" "$W/libs/api/.claude/worktrees/wt/$x"
  blocks "api pinned: libs/api's linked worktree, through a link" "$WORK/c/nested-link" "$WORK/c/nested-link/libs/api/.claude/worktrees/wt/$x"
}

# Side by side, to save time: each has its own HOME, checkout, stub directory and counts.
names=(web workspace moab-web moab-workspace nested)
for s in "${names[@]}"; do
  (
    trap - EXIT
    case "$s" in
      web|workspace) suite "make_$s" ;;
      moab-*) moab_suite "${s#moab-}" ;;
      nested) finding_4 ;;
    esac
    echo "$pass $fail" > "$WORK/$s-counts"
  ) > "$WORK/$s-out" 2>&1 &
done
wait
for s in "${names[@]}"; do
  cat "$WORK/$s-out"
  if [[ -s "$WORK/$s-counts" ]]; then read -r p f < "$WORK/$s-counts"; pass=$((pass + p)) fail=$((fail + f))
  else out=$(tail -n 5 "$WORK/$s-out"); bad "the $s suite runs to its end"; fi
done

cd "$CORE" || exit 2
finish
