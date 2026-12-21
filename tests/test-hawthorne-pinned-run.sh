#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, jq and Markdown backticks
# core-0-9-0-locked T3 (B-136; R6, R7, R8, R15 for preflight, R16; D-2 B): a run's pinned locked edits, from plan.md to
# the approved directory the test guard trusts.
# - R6: start and resume read each spec's table again, from the source init used, and refuse when it isn't the run
#   file's: nothing is written under approved/, no session starts, and no flag of resume gets past it. Prose may change.
# - R7: pinned.json and the record's pinned_sha, written by start, by a resume with no copy and by --new-overlay, and kept
#   by --budget. One that can't be written, or doesn't read back, refuses.
# - R8: before a later session, a pinned.json or pinned_sha that changed, went or appeared stops the run: no session,
#   stop_reason other, a stop_detail naming pinned.json. What is required comes from the record, never from the run file,
#   which the lead can write.
# - R15, R16: .agent/allow-test-edits refuses preflight before its first check, and start and resume, with the kit's words
#   when the kit lists it (web) and the core's when it doesn't (workspace).
# - End to end: the test guard, with a session's own environment, opens the pinned test and no other.
# Green before the change, pinned: with nothing pinned the directory holds record.json and settings.json only, and the
# record has no pinned_sha; an overlay changed after approval is refused with its own message first.
# Both mock kits. A stub lead first on PATH. Synthetic data only; none of this repo's git history; no timing. SHOW=1 prints
# each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK SPECS_TRACKED BRANCH_PREFIX RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME
unset MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG MOCK_SKIP_GATE WS_SKIP_CHECKS VENDORED_PATHS AGENT_IMPLEMENTER SPOIL
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C
cleanup() { local f; for f in "$WORK"/c/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.3 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
umask 022
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
ONE=pin-run TWO=pin-two
NOW=1893456000
export MOCK_NOW=$NOW
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs -----------------------------------------------------------------------------------------------------------
# The lead: session n records HAWTHORNE_APPROVED, runs $STUB_DIR/plan-<n> and ends its turn with work left. With no plan
# for it, it ends the run. A plan sees PJ, REC, RJ, PIN_AT and OTHER_AT, and these two:
#   tguard <label> <file>: an edit of <file>, put to the test guard with this session's environment, as its hooks have
#   put <file> <jq filter>: changes a JSON file in place
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/c"
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.approved' | wc -l) + 1 )); me="$STUB_DIR/call-$n"
printf '%s\n' "${HAWTHORNE_APPROVED-(unset)}" > "$me.approved"
tguard() {
  jq -cn --arg f "$2" --arg d "$PWD" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $d,
    tool_input: {file_path: $f, old_string: "a", new_string: "b", replace_all: false}}' | "$CORE/hooks/kit-guard-tests.sh" > "$me.$1" 2>&1
  echo "exit $?" >> "$me.$1"
}
put() { jq "$2" "$1" > "$STUB_DIR/put" && cat "$STUB_DIR/put" > "$1"; }
if [[ -f "$STUB_DIR/plan-$n" ]]; then . "$STUB_DIR/plan-$n"; else printf 'stopped\n' > .agent/hawthorne/stop; fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
# mv puts each file of the approved directory in place. With SPOIL=1, pinned.json gets a blank line more just after it
# lands, as a bad disk would: it is still the same JSON, so only reading its bytes back can tell.
{ printf '#!/usr/bin/env bash\nREAL=%q\n' "$(type -P mv)"; cat <<'EOF'; } > "$WORK/mv"
"$REAL" "$@"; rc=$?
if [[ -n "${SPOIL:-}" && "${*: -1}" == */hawthorne/approved/*/pinned.json ]]; then echo >> "${*: -1}"; : > "$STUB_DIR/spoiled"; fi
exit $rc
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/mv" "$WORK/bin/"*
mv "$WORK/mv" "$WORK/bin/mv"; hash -r
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
ks() { "$KST" "$@" >/dev/null 2>&1 || bail "kit-status $* ($M)"; }
g() { git -C "$ROOT" "$@" >/dev/null 2>&1 || bail "git $* ($M)"; }
has_text() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted: $2)"; fi; }
no_text() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1" 2>/dev/null || echo missing; }
inode() { stat -c %i "$1" 2>/dev/null || stat -f %i "$1" 2>/dev/null || echo missing; }
sha_of() { if [[ -f "$1" ]]; then sha256sum < "$1" | cut -d' ' -f1; else echo "no file"; fi; }
rjq() { jq "$@" "$RJ"; }
edit() { jq "$2" "$1" > "$WORK/$M-edit.tmp" && cat "$WORK/$M-edit.tmp" > "$1"; }  # edit <file> <jq filter>
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.approved' | wc -l | tr -d ' '; }  # the sessions the stub has seen
of() { cat "$STUB_DIR/call-$1.$2" 2>/dev/null || echo "(nothing from session $1)"; }
plan() { printf '%s\n' "$2" > "$STUB_DIR/plan-$1"; }  # plan <session> <code>
override() { : > "$ROOT/.agent/allow-test-edits"; }
no_override() { rm -f "$ROOT/.agent/allow-test-edits"; }
tree() {  # every path under approved/ with its mode, inode and sha256: a file written again, even alike, shows
  local f; [[ -e "$APPROVED" ]] || { echo "(no approved/)"; return; }
  while IFS= read -r f; do printf '%s %s %s %s\n' "$f" "$(mode "$f")" "$(inode "$f")" "$(sha_of "$f")"; done < <(find "$APPROVED" | sort)
}
save() { rm -rf "$WORK/$M-$1"; mkdir "$WORK/$M-$1"; cp -a "$HWD" "$WORK/$M-$1/hwd"; [[ ! -d "$APPROVED" ]] || cp -a "$APPROVED" "$WORK/$M-$1/approved"; }
back() {  # back <name>: the run and the approved directory as they were at save <name>, with no sessions and no plans
  rm -rf "$HWD" "$APPROVED"; cp -a "$WORK/$M-$1/hwd" "$HWD"; [[ ! -d "$WORK/$M-$1/approved" ]] || cp -a "$WORK/$M-$1/approved" "$APPROVED"
  rm -f "$STUB_DIR"/*; at_run
}
at_run() {  # the paths of the run `current` names
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  DIR="$APPROVED/$(printf '%s' "$ROOT" | sha256sum | cut -c1-16)/$ID"; COPY="$DIR/settings.json" REC="$DIR/record.json" PJ="$DIR/pinned.json"
  export RJ REC PJ
}
wait_finished() {  # wait_finished <label>: no supervisor, and the run file says it ended
  local i
  for (( i = 0; i < 600; i++ )); do
    [[ ! -f "$HWD/pid" && "$(rjq -r '.finished_at // ""' 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 5 "$HWD"/supervise-*.log 2>/dev/null); bad "$1: the run ends"; return 1
}
try() { before=$(calls); was=$(tree); hw "$@"; }  # try <args>: a start or resume, with what it must be compared with
refused() {  # refused <label>: after try: exit 2, nothing running, no session. $out stays what it said
  local why=$out
  code "$1: refuses" 2
  [[ "$rc" != 0 ]] || wait_finished "$1"
  if [[ -f "$HWD/pid" ]]; then out="pid $(cat "$HWD/pid")"; bad "$1: no run is going"; else ok; fi
  eq "$1: no session starts" "$(calls)" "$before"
  out=$why
}
unwritten() { local why=$out; eq "$1: nothing is written under approved/" "$(tree)" "$was"; out=$why; }
went_ahead() {  # went_ahead <label>: after try: one session more, and the run ended as its lead asked
  code "$1: goes ahead" 0; [[ "$rc" == 0 ]] || return 0
  wait_finished "$1" || return 0
  eq "$1: one session" "$(calls)" "$((before + 1))"
  eq "$1: the run ends as its lead asked" "$(rjq -r '"\(.stop_reason) \(.stop_detail)"')" "stopped null"
}
files() { find "$DIR" -mindepth 1 2>/dev/null | sed "s|^$DIR/||" | sort | paste -sd' '; }
pinned_dir() {  # pinned_dir <label> <by>: R7, the approved directory of a run that pins something
  local L=$1
  eq "$L: the directory's files" "$(files)" "pinned.json record.json settings.json"
  eq "$L: pinned.json is the run file's .pinned" "$(cat "$PJ" 2>&1)" "$(rjq -c .pinned)"
  if [[ -f "$PJ" && ! -L "$PJ" ]]; then ok; else out=$(ls -la "$DIR" 2>&1); bad "$L: pinned.json is a regular file"; fi
  eq "$L: pinned.json's mode" "$(mode "$PJ")" 600
  eq "$L: the directory's mode" "$(mode "$DIR")" 700
  eq "$L: the record's pinned_sha is pinned.json's sha256" "$(jq -r .pinned_sha "$REC" 2>&1)" "$(sha_of "$PJ")"
  eq "pinned: $L: the record's own fields" "$(jq -r '"\(.approval) \(.copy_sha) \(.by)"' "$REC" 2>&1)" "$(rjq -r .approved.sha) $(sha_of "$COPY") $2"
}
plain_dir() {  # plain_dir <label>: D-2 B, the approved directory of a run that pins nothing
  eq "pinned: $1: the directory's files" "$(files)" "record.json settings.json"
  eq "pinned: $1: the record has no pinned_sha" "$(jq 'has("pinned_sha")' "$REC" 2>&1)" false
}

# ---- plan.md ---------------------------------------------------------------------------------------------------------
COLS=$'| file | task | change |\n|---|---|---|'
PROSE="As planned."
plan_md() {  # plan_md <file> <rows, or nothing for no section> [<prose>]: T1 and T2
  local t
  mkdir -p "$(dirname "$1")"
  { printf '# Plan\n\n%s\n\n## Tasks\n' "${3:-$PROSE}"
    for t in T1 T2; do printf '\n### %s: part %s\n- goal: part %s\n- verify: `%s`\n' "$t" "$t" "$t" "$VCMD"; done
    [[ -z "$2" ]] || printf '\n## Pinned locked edits\n\n%s\n%s\n' "$COLS" "$2"
    printf '\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for t in T1 T2; do printf '| %s | S | - | - | part %s |\n' "$t" "$t"; done
  } > "$1"
}
keep_plan() {  # keep_plan <slug>: committed where specs are in git, so the tree stays clean
  [[ "$M" == web ]] || return 0
  g add "$SD/$1/plan.md"; git -C "$ROOT" diff --cached --quiet || g commit -q -m "plan of $1"
}
put_plan() { plan_md "$ROOT/$SD/$1/plan.md" "$2" "${3:-}"; keep_plan "$1"; }  # put_plan <slug> <rows> [<prose>]
CHANGED='the overlay or scope changed after it was approved'
r6_text() {  # r6_text <label> <slug> <every slug of the run>: design.md's refusal
  has_text "$1: says why, and for which spec" "refused: plan.md's pinned locked edits for $2 changed after the run was prepared. Prepare it again: /hawthorne prep $3"
}

# ---- The two mocks ---------------------------------------------------------------------------------------------------
base_tests() {  # base_tests <repo>: the two locked tests the cases use
  mkdir -p "$1/$(dirname "$2")"; echo a > "$1/$2"; echo a > "$1/$3"
  git -C "$1" add "$2" "$3" || bail "git add in $1"
  git -C "$1" commit -qm "the base's tests" || bail "git commit in $1"
}
make_web() {
  M=web SD=docs/specs ROOT="$WORK/c/web" VCMD="mock-verify fast"
  export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
  printf '.agent/\n.claude/\n' > "$ROOT/.git/info/exclude"
  g add .kit; g commit -q -m kit
  PIN=unit/a.mockspec OTHER=unit/b.mockspec
  base_tests "$ROOT" "$PIN" "$OTHER"
}
make_workspace() {
  local r
  M=workspace SD=specs ROOT="$WORK/c/workspace" VCMD="ws-verify quick"
  export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
  mkdir -p "$ROOT/.wskit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
  echo $(( MOCK_NOW + 10 * 3600 )) > "$ROOT/.wskit/credential"
  for r in pkga pkgb; do new_git "$ROOT/src/$r"; printf '.claude/worktrees/\n' > "$ROOT/src/$r/.git/info/exclude"; done
  PIN=src/pkga/web/checks/a.t OTHER=src/pkga/web/checks/b.t
  base_tests "$ROOT/src/pkga" "${PIN#src/pkga/}" "${OTHER#src/pkga/}"
}
setup() {  # both specs approved, with preflight passed
  local s
  cd "$ROOT" || exit 2
  HWD="$ROOT/.agent/hawthorne" OV="$ROOT/.agent/hawthorne/settings.json"
  APPROVED="$HOME/.local/state/$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER")/hawthorne/approved"
  export PIN_AT="$ROOT/$PIN" OTHER_AT="$ROOT/$OTHER"
  # One file for two tasks, a path with a space, and text that printf, jq or @tsv would change if it ever were a format
  # or an escape: read again, it must still equal what init stored.
  ROWS="| \`$PIN\` | T1 | \`fn\` prints 100%s, and \\t stays two characters |
| \`$PIN\` | T2 | the other half |
| \`tests/with space.sh\` | T2 | it says \"done\" |"
  ROW_TWO="| \`tests/two.sh\` | T1 | of the second spec |"
  for s in "$ONE" "$TWO"; do
    mkdir -p "$ROOT/$SD/$s"; printf '# %s\n\nSomething small.\n' "$s" > "$ROOT/$SD/$s/requirements.md"
    plan_md "$ROOT/$SD/$s/plan.md" "$ROWS"
    ks init "$s"; ks sync "$s"; ks set "$s" phase approved
  done
  [[ "$M" != web ]] || { g add "$SD"; g commit -q -m specs; }
}
prep() {  # prep <name> <rows the run file must hold> <init's slugs and flags>...: an approved run, never started, saved as <name>
  local name=$1 rows=$2; shift 2
  NOW=$((NOW + 60))
  run env HAWTHORNE_NOW="$NOW" "$HW" init "$@" --budget 2h --heartbeat 0 --delegation-file "$WORK/deleg.md"
  code "fixture ($M, $name): init" 0; at_run
  eq "fixture ($M, $name): the rows in the run file" "$(rjq '.pinned | length')" "$rows"
  hw dry-run; code "fixture ($M, $name): dry run" 0
  hw overlay; code "fixture ($M, $name): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M, $name): approve" 0
  rm -rf "$APPROVED"; save "$name"
}

# ==== R15, for preflight ==============================================================================================
REFUSAL="refused: .agent/allow-test-edits exists, which unlocks every existing test. Delete it, and pin the locked edits in plan.md's ## Pinned locked edits instead."
preflight_suite() {
  local L="R15 ($M), preflight"
  mkdir -p "$ROOT/.agent"; override
  hw preflight "$ONE" "$TWO"; code "$L: refuses while the override exists" 2
  has_text "$L: names the file, and pinning instead" "$REFUSAL"
  hasnt "$L: before any check line" '^(ok|FAIL) '
  no_override
  hw preflight "$ONE" "$TWO"; code "pinned: $L: without it, it passes" 0; has "pinned: $L: with its check lines" '^ok '
}

# ==== R16 =============================================================================================================
override_suite() {
  local how state L
  for how in start resume; do
    state=approved; [[ "$how" == start ]] || state=started
    L="R16 ($M), $how with the override there"
    back "$state"; override; try "$how" "$ID"; no_override
    refused "$L"
    if [[ "$M" == web ]]; then
      has_text "pinned: $L: the kit's own words" "refused: .agent/allow-test-edits exists, which unlocks existing tests. Delete it."
      no_text "$L: and not the core's" "$REFUSAL"
    else has_text "$L: the core's words, the kit not listing it" "$REFUSAL"; fi
  done
}

# ==== R7 ==============================================================================================================
directory_suite() {
  local L b old kept cmd; local -a words

  L="R7 ($M), start"; back approved
  plan 1 'tguard pin "$PIN_AT"; tguard other "$OTHER_AT"
    : > .agent/allow-test-edits; tguard override "$OTHER_AT"; rm -f .agent/allow-test-edits
    printf "stopped\n" > .agent/hawthorne/stop'
  try start "$ID"; went_ahead "$L"; pinned_dir "$L" start
  save started

  # ==== End to end: what the launcher wrote is what the guard reads ====================================================
  L="end to end ($M)"
  eq "pinned: $L: the session has the copy's path" "$(of 1 approved)" "$COPY"
  out=$(of 1 pin); eq "$L: the guard opens the pinned test, saying nothing" "$out" "exit 0"
  out=$(of 1 other); has "$L: it blocks another locked test" '^exit 2$'; has_text "$L: as one that isn't pinned" "It isn't pinned for this run"
  out=$(of 1 override); has "$L: the override made overnight changes nothing" '^exit 2$'

  L="R7 ($M), resume, nothing changed"; back started
  try resume "$ID"; went_ahead "$L"; eq "pinned: $L: and nothing is written again" "$(tree)" "$was"; pinned_dir "$L" start
  L="R7 ($M), resume with no copy"; back started; rm -rf "$DIR"
  try resume "$ID"; went_ahead "$L"; pinned_dir "$L" resume
  L="R7 ($M), resume with no copy but an old pinned.json"; back started; rm -f "$COPY" "$REC"; echo '[]' > "$PJ"
  try resume "$ID"; went_ahead "$L"; pinned_dir "$L" resume
  L="R7 ($M), resume --new-overlay"; back started; echo '[]' > "$PJ"; [[ ! -f "$REC" ]] || edit "$REC" '.pinned_sha = "old"'
  try resume "$ID" --new-overlay; went_ahead "$L"; pinned_dir "$L" 'resume --new-overlay'
  L="R7 ($M), resume --new-overlay with a wider overlay"; back started
  hw overlay "$ID" --add 'git status *'; hw approve "$ID"; code "fixture: $L: approved" 0
  try resume "$ID" --new-overlay; went_ahead "$L"; pinned_dir "$L" 'resume --new-overlay'

  L="R7 ($M), resume --budget"; back started; b=$(rjq .budget_seconds); old=$(jq -r .pinned_sha "$REC"); kept="$(inode "$PJ") $(sha_of "$PJ")"
  try resume "$ID" --budget 1h; went_ahead "$L"; pinned_dir "$L" 'resume --budget'
  eq "pinned: $L: the budget grew" "$(rjq .budget_seconds)" "$((b + 3600))"
  eq "$L: pinned_sha is the one start recorded" "$(jq -r .pinned_sha "$REC")" "$old"
  eq "$L: and pinned.json the file start wrote" "$(inode "$PJ") $(sha_of "$PJ")" "$kept"

  # ==== It can't be written, or doesn't read back =====================================================================
  for cmd in start resume "resume --new-overlay"; do
    L="R7 ($M), $cmd, a directory at pinned.json"
    if [[ "$cmd" == start ]]; then back approved; else back started; rm -rf "$PJ"; fi
    [[ "$cmd" != resume ]] || rm -f "$COPY"
    mkdir -p "$PJ"
    read -ra words <<<"$cmd"; try "${words[0]}" "$ID" "${words[@]:1}"
    refused "$L"; has_text "$L: names the path" "$PJ"
  done
  L="R7 ($M), start, pinned.json reads back different"; back approved
  before=$(calls); run env SPOIL=1 "$HW" start "$ID"
  if [[ -f "$STUB_DIR/spoiled" ]]; then ok; else bad "$L: pinned.json is put in place with mv"; fi
  refused "$L"; has_text "$L: names the path" "$PJ"
  # A link there is replaced, never written through.
  L="R7 ($M), start, a link at pinned.json"; back approved
  mkdir -p "$DIR"; echo mine > "$WORK/$M-linked"; ln -s "$WORK/$M-linked" "$PJ"
  try start "$ID"; went_ahead "$L"; pinned_dir "$L" start; eq "$L: what it pointed at is as it was" "$(cat "$WORK/$M-linked")" mine
}

# ==== R8 ==============================================================================================================
tampered() {  # tampered <saved run> <label> <what session 1 does to the files>: no second session
  local L="R8 ($M), $2"
  back "$1"; plan 1 "$3"
  try start "$ID"; code "$L: start" 0; [[ "$rc" == 0 ]] || return 0
  wait_finished "$L"
  eq "$L: no session after that" "$(calls)" 1
  eq "$L: stop_reason" "$(rjq -r .stop_reason)" other
  out=$(rjq -r '.stop_detail // ""'); has_text "$L: stop_detail names pinned.json" "pinned.json"
  out=$(grep -F 'stopped: ' "$HWD/report-$ID.md" 2>&1 | head -n 1); has "$L: and the report shows the stop" 'stopped: other\*\* \(.'
}
untampered() {  # untampered <saved run> <label> <what session 1 does>: the second session starts, and ends the run
  local L="R8 ($M), $2"
  back "$1"; plan 1 "$3"
  try start "$ID"; code "pinned: $L: start" 0; [[ "$rc" == 0 ]] || return 0
  wait_finished "$L"
  eq "pinned: $L: the next session starts" "$(calls)" 2
  eq "pinned: $L: the run ends as its lead asked" "$(rjq -r '"\(.stop_reason) \(.stop_detail)"')" "stopped null"
}
ONE_BYTE='p=$(cat "$PJ"); printf "%s\n" "${p/T1/T2}" > "$PJ"'
check_suite() {
  local L b cmd
  untampered approved "nothing changed" ':'
  tampered approved "pinned.json deleted" 'rm -f "$PJ"'
  tampered approved "one byte of pinned.json changed" "$ONE_BYTE"
  tampered approved "pinned.json, one newline more" 'echo >> "$PJ"'
  tampered approved "pinned_sha forged" 'put "$REC" ".pinned_sha = \"$(echo forged | sha256sum | cut -d" " -f1)\""'
  tampered approved "pinned_sha removed, pinned.json left" 'put "$REC" "del(.pinned_sha)"'
  # The same bytes, where the lead could change them later.
  tampered approved "pinned.json a link to the same bytes" 'cp "$PJ" "$STUB_DIR/same"; rm -f "$PJ"; ln -s "$STUB_DIR/same" "$PJ"'
  tampered approved "pinned.json a directory" 'rm -f "$PJ"; mkdir "$PJ"'
  # The lead can write the run file, so emptying .pinned there excuses nothing.
  tampered approved "pinned.json deleted and the run file's .pinned emptied" 'rm -f "$PJ"; put "$RJ" ".pinned = []"'

  put_plan "$ONE" ""
  untampered plain "nothing pinned" ':'
  tampered plain "nothing pinned, a pinned.json placed" 'printf "[{\"slug\": \"pin-run\", \"file\": \"x\", \"task\": \"T1\", \"change\": \"c\"}]\n" > "$PJ"'
  tampered plain "nothing pinned, an empty list placed" 'echo "[]" > "$PJ"'
  tampered plain "nothing pinned, a directory placed" 'mkdir "$PJ"'
  tampered plain "nothing pinned, a link to nowhere placed" 'ln -s "$STUB_DIR/not-yet" "$PJ"'
  untampered plain "nothing pinned, a row forged in the run file" 'put "$RJ" ".pinned = [{slug: \"pin-run\", file: \"x\", task: \"T1\", change: \"c\"}]"'
  plain_dir "R8 ($M), nothing pinned, a row forged in the run file"
  put_plan "$ONE" "$ROWS"

  # In the morning: resume makes the same check, before --budget changes anything. --new-overlay writes it anew.
  for cmd in "" --budget; do
    L="R8 ($M), resume${cmd:+ $cmd}, one byte of pinned.json changed"
    back started; if [[ -f "$PJ" ]]; then eval "$ONE_BYTE"; fi
    b=$(rjq .budget_seconds)
    try resume "$ID" ${cmd:+"$cmd" 1h}
    refused "$L"; has_text "$L: names pinned.json" "pinned.json"; unwritten "$L"
    eq "$L: no time is added" "$(rjq .budget_seconds)" "$b"
  done
  try resume "$ID" --new-overlay; went_ahead "R8 ($M), then resume --new-overlay"; pinned_dir "R8 ($M), then resume --new-overlay" 'resume --new-overlay'
}

# ==== D-2 B: nothing pinned ===========================================================================================
plain_suite() {
  local L="nothing pinned ($M)"
  put_plan "$ONE" ""; back plain
  plan 1 'tguard pin "$PIN_AT"; printf "stopped\n" > .agent/hawthorne/stop'
  try start "$ID"; went_ahead "pinned: $L, start"; plain_dir "$L, start"; save plain-started
  out=$(of 1 pin); has "pinned: $L: the guard blocks every locked test" '^exit 2$'
  back plain-started; try resume "$ID" --budget 1h; went_ahead "pinned: $L, resume --budget"; plain_dir "$L, resume --budget"
  back plain-started; try resume "$ID" --new-overlay; went_ahead "pinned: $L, resume --new-overlay"; plain_dir "$L, resume --new-overlay"
  # As 0.8.3 wrote it. The approval hash is the same one (R5).
  back plain; edit "$RJ" 'del(.pinned)'
  try start "$ID"; went_ahead "pinned: $L, a run file without .pinned"; plain_dir "$L, a run file without .pinned"
  put_plan "$ONE" "$ROWS"
}

# ==== R6 ==============================================================================================================
reread_suite() {
  local how state L b flag
  local added="$ROWS"$'\n'"| \`$OTHER\` | T1 | one more |"
  for how in start resume; do
    state=approved; [[ "$how" == start ]] || state=started
    edited() {  # edited <label> <rows>: plan.md holds these now
      L="R6 ($M), $how, $1"; back "$state"; put_plan "$ONE" "$2"; try "$how" "$ID"; refused "$L"; unwritten "$L"
    }
    edited "a row added" "$added"; r6_text "$L" "$ONE" "$ONE"
    edited "a row's change edited" "${ROWS/the other half/the other part}"; r6_text "$L" "$ONE" "$ONE"
    edited "a row's file edited" "${ROWS/with space/with-space}"; r6_text "$L" "$ONE" "$ONE"
    edited "a row's task edited" "${ROWS/sh\` | T2/sh\` | T1}"; r6_text "$L" "$ONE" "$ONE"
    edited "the section removed" ""; r6_text "$L" "$ONE" "$ONE"
    edited "a row that can't be read" "$ROWS"$'\n'"| \`../up.sh\` | T1 | out of the repo |"
    has_text "$L: names the spec" "$ONE"; has_text "$L: says to prepare it again" "/hawthorne prep"
    L="R6 ($M), $how, its prose edited"; back "$state"; put_plan "$ONE" "$ROWS" "Planned again, in other words."
    try "$how" "$ID"; went_ahead "$L"; pinned_dir "$L" start

    # The overlay's own message comes first.
    L="pinned: ($M), $how, the overlay changed after approval, and plan.md too"
    back "$state"; put_plan "$ONE" "$added"; edit "$OV" 'del(.permissions.allow[0])'
    try "$how" "$ID"; refused "$L"; has_text "$L: says what it said" "$CHANGED"; no_text "$L: and nothing of the table" "pinned locked edits for"; unwritten "$L"
  done

  # None of resume's ways to write the directory gets past it.
  put_plan "$ONE" "$added"
  for flag in --new-overlay --budget "no copy"; do
    L="R6 ($M), resume, $flag, a row added"; back started; b=$(rjq .budget_seconds)
    case "$flag" in
      --budget) try resume "$ID" --budget 1h ;;
      --new-overlay) try resume "$ID" --new-overlay ;;
      *) rm -rf "$DIR"; try resume "$ID" ;;
    esac
    refused "$L"; r6_text "$L" "$ONE" "$ONE"; unwritten "$L"
    eq "$L: no time is added" "$(rjq .budget_seconds)" "$b"
  done

  # Nothing was pinned at init: a table that came later is a change too, and one that can't be read isn't "nothing".
  L="R6 ($M), start, the first row added"; back plain; try start "$ID"; refused "$L"; r6_text "$L" "$ONE" "$ONE"; unwritten "$L"
  L="R6 ($M), start, nothing pinned, then a row that can't be read"; back plain
  put_plan "$ONE" "| \`/abs.sh\` | T1 | absolute |"; try start "$ID"
  refused "$L"; has_text "$L: names the spec" "$ONE"; has_text "$L: says to prepare it again" "/hawthorne prep"; unwritten "$L"
  put_plan "$ONE" "$ROWS"

  # ==== Two specs: the one that changed is named ======================================================================
  L="R6 ($M), two specs"
  back two; put_plan "$TWO" "${ROW_TWO/second/other}"; try start "$ID"
  refused "$L, the second edited"; r6_text "$L, the second edited" "$TWO" "$ONE $TWO"; unwritten "$L, the second edited"
  put_plan "$TWO" "$ROW_TWO"
  back two; put_plan "$ONE" ""; try start "$ID"
  refused "$L, the first's section removed"; r6_text "$L, the first's section removed" "$ONE" "$ONE $TWO"; unwritten "$L, the first's section removed"
  put_plan "$ONE" "$ROWS"
  back two; try start "$ID"; went_ahead "$L, nothing edited"; pinned_dir "$L, nothing edited" start
}
stage_suite() {  # web only (a workspace's specs aren't in git): the plan init read is the --ship branch's
  local L="R6 (web), --ship" how
  on_stage() { g switch -q "$STAGE"; put_plan "$ONE" "$1"; g switch -q main; }
  put_plan "$ONE" "${ROWS/the other half/on the base only}"
  back stage; try start "$ID"; went_ahead "$L, start, the base's table edited"; pinned_dir "$L, start" start; save stage-started
  on_stage "$ROWS"$'\n'"| \`$OTHER\` | T1 | one more |"
  for how in start resume; do
    if [[ "$how" == start ]]; then back stage; else back stage-started; fi
    try "$how" "$ID"; refused "$L, $how, the stage branch's table edited"; r6_text "$L, $how" "$ONE" "$ONE"; unwritten "$L, $how"
  done
  on_stage "$ROWS"; put_plan "$ONE" "$ROWS"
}

suite() {
  "$1"; setup
  preflight_suite
  put_plan "$ONE" ""; prep plain 0 "$ONE"
  put_plan "$ONE" "$ROWS"; prep approved 3 "$ONE"
  put_plan "$TWO" "$ROW_TWO"; prep two 4 "$ONE" "$TWO"
  directory_suite; override_suite; check_suite; plain_suite; reread_suite
  if [[ "$M" == web ]]; then
    STAGE="ship/camp-s3-$ONE"; g branch "$STAGE" main; prep stage 3 "$ONE" --ship "$ONE=$STAGE"
    stage_suite
  fi
}
# Side by side, to halve the time: each mock has its own checkout, approved directory, stub directory and counts.
for m in web workspace; do
  ( STUB_DIR="$WORK/stub-$m"; mkdir -p "$STUB_DIR"; suite "make_$m"; echo "$pass $fail" > "$WORK/$m-counts" ) > "$WORK/$m-out" 2>&1 &
done
wait
for m in web workspace; do
  cat "$WORK/$m-out"
  if [[ -s "$WORK/$m-counts" ]]; then read -r p f < "$WORK/$m-counts"; pass=$((pass + p)) fail=$((fail + f))
  else out=$(tail -n 5 "$WORK/$m-out"); bad "the $m suite runs to its end"; fi
done

cd "$CORE" || exit 2
finish
