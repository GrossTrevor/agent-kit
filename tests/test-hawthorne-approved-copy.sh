#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, a child shell's code, jq and markdown
# core-0-9-0-approve T1 (C-32; R1 to R9, R26 for bin/hawthorne): start and resume keep an approved copy of the run's
# overlay outside the workspace, in ~/.local/state/<KIT_NAME>/hawthorne/approved/<key>/<run>/.
# - R1: approve records .approved.in_claude_code, and still approves inside Claude Code.
# - R2: start and resume print when, and where, the approval was given, before they launch.
# - R3, R4: start writes settings.json (the live overlay, byte for byte) and record.json; modes 700 and 600; XDG_STATE_HOME
#   isn't read; two repos with one run id don't share a directory. A copy that reads back differently refuses.
# - R5: a copy or record that can't be written or read back, or a HOME that is empty or relative, refuses, and no session
#   starts.
# - R6: resume refuses when the live overlay isn't the copy, approved again or not; an identical one goes ahead.
# - R7: resume --new-overlay prints the allow rules added and removed, and rewrites the copy and its record. It never
#   skips the approval check. R8: --budget rewrites the record's hash. R9: with no copy, resume writes one.
# Green before the change, pinned: an edited overlay is refused with 0.8.3's messages before any copy is touched, approve
# writes no copy, start refuses inside Claude Code, the approval hash is what it was, and a session gets the approved
# overlay's bytes and the caller's umask.
# Both mock kits. A stub lead first on PATH records each session and ends the run. Synthetic data only; no git history
# needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.5 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
export XDG_STATE_HOME="$WORK/xdg-state"  # never read: checked at the end
umask 022
mkdir -p "$STUB_DIR" "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NOW=$(date +%s)

# ---- The stub lead: records each session's arguments, settings file and umask, then ends the run at the next safe point
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 ))
prev="" settings=""
for a in "$@"; do [[ "$prev" == --settings ]] && settings=$a; prev=$a; done
[[ -n "$settings" && -f "$settings" ]] && cat "$settings" > "$STUB_DIR/call-$n.settings"
umask > "$STUB_DIR/call-$n.umask"
printf '%s\n' "$@" > "$STUB_DIR/call-$n.argv"
[[ -d .agent/hawthorne ]] && printf 'stopped\n' > .agent/hawthorne/stop
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
# mv, which puts each file of the copy in place (design.md). With SPOIL naming one of the two files, that file is damaged
# just after it lands, as a bad disk would: only reading it back can tell. Everything else passes straight through.
real_mv=$(type -P mv)
{ printf '#!/usr/bin/env bash\nREAL=%q\n' "$real_mv"; cat <<'EOF'; } > "$WORK/bin/mv"
"$REAL" "$@"; rc=$?
if [[ -n "${SPOIL:-}" && $rc == 0 ]]; then
  d=${*: -1}; [[ "$d" == /* ]] || d="$PWD/$d"
  case "$d" in */hawthorne/approved/*/"$SPOIL")
    if [[ "$SPOIL" == record.json ]]; then printf '{' > "$d"; else printf ' \n' >> "$d"; fi ;;
  esac
fi
exit $rc
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
SETTINGS='{"sandbox": {"enabled": true}}'
printf '%s\n' "$SETTINGS" > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
hw_split() {  # hw_split <args>: $out is stdout alone; on a failure stderr follows it
  out=$("$HW" "$@" 2>"$WORK/err"); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s\n%s\n' "$*" "$out"; cat "$WORK/err"; fi
  (( rc == 0 )) || out+=$'\n'"stderr: $(cat "$WORK/err")"
  return 0
}
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
has_text() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted: $2)"; fi; }
same() { if cmp -s "$2" "$3"; then ok; else out=$(diff "$2" "$3" 2>&1 | head -n 20); bad "$1"; fi; }
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1" 2>/dev/null || echo missing; }
sha_of() { sha256sum < "$1" 2>/dev/null | cut -d' ' -f1; }
rjq() { jq "$@" "$RJ"; }
edit_run() { jq "$1" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }        # edit_run <jq filter>
edit_overlay() { jq "$1" "$OV" > "$WORK/ov.tmp" && cat "$WORK/ov.tmp" > "$OV"; }    # edit_overlay <jq filter>
approval_hash() {  # approval_hash <overlay> <run file>: the core's own hash of the two
  bash -c 'set -uo pipefail; CORE_HOME=$1
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/hawthorne/overlay.sh"
    OVERLAY=$2 RUN_JSON=$3; hw_approval_hash' _ "$CORE" "$1" "$2" 2>&1
}
approve_at() {  # approve_at <label> <seconds ago> [<VAR=value>...]: approves $ID at a time of its own; sets AT
  local L=$1 ago=$2; shift 2
  run env "$@" HAWTHORNE_NOW=$((NOW - ago)) "$HW" approve "$ID"; code "$L: approve" 0
  AT=$(rjq -r '.approved.at')
}
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' '; }  # the sessions the stub has seen
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$HWD/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished"; return 1
}

# A refusal that wrongly goes ahead changes the run, so each refusal case starts from a snapshot and goes back to it.
snap() { rm -rf "$WORK/snap"; cp -a "$HWD" "$WORK/snap"; before=$(calls); }
refused() {  # refused <label>: after hw, which must have refused: exit 2, nothing running, no session
  local why=$out
  code "$1: refuses" 2
  if [[ -f "$HWD/pid" ]]; then out="pid $(cat "$HWD/pid")"; bad "$1: no run is going"; wait_finished; else ok; fi
  eq "$1: no session was started" "$(calls)" "$before"
  rm -rf "$HWD"; cp -a "$WORK/snap" "$HWD"
  out=$why
}
# The copy and its record as they are now; a refusal must leave them so.
keep_copy() { cp "$COPY" "$WORK/kept.settings" 2>/dev/null; cp "$REC" "$WORK/kept.record" 2>/dev/null; return 0; }
copy_kept() { same "$1: the copy is as it was" "$COPY" "$WORK/kept.settings"; same "$1: and so is its record" "$REC" "$WORK/kept.record"; }
names_copy_path() { has "$1: it names the approved copy's path" "\\.local/state/$KIT/hawthorne/approved"; }

find_copy() {  # find_copy <label>: sets DIR, COPY and REC to this run's directory, which must be the only new one
  local d; local -a hits=()
  while IFS= read -r d; do
    [[ -z "$d" || "$d" == "${OTHER_DIR:-}" ]] || hits+=("$d")
  done < <(find "$APPROVED" -mindepth 2 -maxdepth 2 -name "$ID" 2>/dev/null)
  out=$(find "$HOME/.local/state" 2>&1)
  if (( ${#hits[@]} == 1 )) && [[ "${hits[0]}" =~ ^"$APPROVED"/[0-9a-f]{16}/"$ID"$ ]]; then ok; else bad "$1: one directory approved/<16 hex>/<run>"; fi
  DIR=${hits[0]:-"$WORK/no-copy/none"}; COPY="$DIR/settings.json" REC="$DIR/record.json"
}
check_copy() {  # check_copy <label> <by, or - for any>: the copy and its record, whole and matching (R3, R4)
  local L=$1 sha
  sha=$(rjq -r '.approved.sha')
  same "$L: the copy is the live overlay, byte for byte" "$COPY" "$OV"
  eq "$L: the record holds the approval hash" "$(jq -r '.approval' "$REC" 2>&1)" "$sha"
  eq "$L: which is the hash over the copy" "$(approval_hash "$COPY" "$RJ")" "$sha"
  eq "$L: the record holds the copy's sha256" "$(jq -r '.copy_sha' "$REC" 2>&1)" "$(sha_of "$COPY")"
  out=$(jq -r '.written_at' "$REC" 2>&1); has "$L: the record says when" '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$'
  [[ "$2" == - ]] || eq "$L: the record says what wrote it" "$(jq -r '.by' "$REC" 2>&1)" "$2"
  eq "$L: the copy's mode" "$(mode "$COPY")" 600
  eq "$L: the record's mode" "$(mode "$REC")" 600
  eq "$L: the run directory's mode" "$(mode "$DIR")" 700
  eq "$L: the repo directory's mode" "$(mode "$(dirname "$DIR")")" 700
  eq "$L: the approved directory's mode" "$(mode "$APPROVED")" 700
  eq "$L: and nothing else is left there" "$(find "$DIR" -mindepth 1 2>/dev/null | sed 's|.*/||' | LC_ALL=C sort | paste -sd' ')" "record.json settings.json"
}
approval_line() {  # approval_line <label> <where: in your shell|inside Claude Code|->: R2, on stdout, before the launch
  local said watch
  if [[ "$2" == - ]]; then
    has "$1: prints when it was approved" "approved $AT"; hasnt "$1: and claims no place" 'in your shell|inside Claude Code'
  else has "$1: prints when and where it was approved" "approved $AT, $2"; fi
  said=$(grep -n -m1 -- "approved $AT" <<<"$out" | cut -d: -f1); watch=$(grep -n -m1 '^watch it: ' <<<"$out" | cut -d: -f1)
  if [[ -n "$said" && -n "$watch" ]] && (( said < watch )); then ok; else bad "$1: before it launches"; fi
}
went_ahead() {  # went_ahead <label>: after hw_split start|resume, which must have run one session on the approved overlay
  local n L=$1 said=$out
  code "$L: goes ahead" 0; wait_finished
  n=$(calls); eq "$L: one session" "$n" "$((before + 1))"
  [[ -f "$STUB_DIR/call-$n.settings" ]] || : > "$STUB_DIR/call-$n.settings"
  same "$L: the session's settings are the approved overlay's bytes" "$STUB_DIR/call-$n.settings" "$OV"
  eq "$L: the session keeps the caller's umask" "$(cat "$STUB_DIR/call-$n.umask" 2>/dev/null)" 0022
  out=$said
}
diff_lines() { grep -cE '^[[:space:]]*[-+] Bash\(' <<<"$out"; }  # the allow rules --new-overlay printed as changed

spec() {  # spec <specs dir> <slug> <goal suffix>: one task, approved
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$3" "$VCMD" "$3" > "$1/$2/plan.md"
  kst init "$2"; kst sync "$2"; kst set "$2" phase approved
}
make_web() {  # make_web <root>: one repo with an approved spec
  ROOT=$1; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit .claude; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
  printf '.agent/\n.claude/\n' > .git/info/exclude
  spec docs/specs acspec ""
  git add .kit docs; git commit -qm "spec acspec"
}
make_workspace() {  # make_workspace <root>: two repos under src/, the run's state at the workspace root
  local p; ROOT=$1; mkdir -p "$ROOT/.wskit" "$ROOT/.claude" "$ROOT/src"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs acspec " in pkga"
}
prep() {  # prep <label>: a run in $ROOT whose id comes from $NOW, with its overlay written
  # The same settings in the project's own file, so the overlay's check passes even with no usable HOME (R5).
  printf '%s\n' "$SETTINGS" > "$ROOT/.claude/settings.local.json"
  HWD="$ROOT/.agent/hawthorne" OV="$ROOT/.agent/hawthorne/settings.json"
  hw preflight acspec; code "fixture ($1): preflight" 0
  run env HAWTHORNE_NOW="$NOW" "$HW" init acspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "fixture ($1): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  if [[ -n "$ID" && -s "$RJ" ]]; then ok; else out=$(ls -la "$HWD" 2>&1); bad "fixture ($1): the run file exists"; fi
  hw dry-run; code "fixture ($1): dry run" 0
  hw overlay; code "fixture ($1): the overlay is written" 0
}

CHANGED='the overlay or scope changed after it was approved'
suite() {  # suite <mock> <make function>
  local m=$1 make=$2 before old_sha old_budget gone first_dir first_id d i bad_file
  KIT=$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER"); APPROVED="$HOME/.local/state/$KIT/hawthorne/approved" OTHER_DIR=""
  "$make" "$WORK/$m-a"; prep "$m"

  # ==== R1: approve records where it ran ==============================================================================
  approve_at "R1 ($m), CLAUDECODE=1" 9000 CLAUDECODE=1
  eq "R1 ($m): CLAUDECODE=1 is inside Claude Code" "$(rjq -c '.approved.in_claude_code')" true
  approve_at "R1 ($m), CLAUDECODE=0" 9000 CLAUDECODE=0
  eq "R1 ($m): so is any value that isn't empty" "$(rjq -c '.approved.in_claude_code')" true
  approve_at "R1 ($m), CLAUDECODE empty" 9000 CLAUDECODE=
  eq "R1 ($m): an empty CLAUDECODE isn't" "$(rjq -c '.approved.in_claude_code')" false
  approve_at "R1 ($m), CLAUDECODE unset" 7200
  eq "R1 ($m): nor is an unset one" "$(rjq -c '.approved.in_claude_code')" false
  eq "pinned ($m): the approval still holds its hash" "$(rjq -r '.approved.sha')" "$(approval_hash "$OV" "$RJ")"
  if [[ ! -e "$APPROVED" ]]; then ok; else out=$(find "$APPROVED"); bad "pinned ($m): approve writes no copy"; fi

  # ==== pinned: what start refused already, before any copy is written ================================================
  snap; edit_overlay 'del(.permissions.allow[0])'; hw start
  refused "pinned ($m), start, overlay edited after approval"; has "pinned ($m): start says what 0.8.3 said" "$CHANGED"
  snap; edit_overlay 'del(.crossSessionInbound)'; hw start
  refused "pinned ($m), start, overlay that fails its check"; has "pinned ($m): start shows the lint's reason" 'crossSessionInbound'
  snap; run env CLAUDECODE=1 "$HW" start
  refused "pinned ($m), start inside Claude Code"
  if [[ ! -e "$APPROVED" ]]; then ok; else out=$(find "$APPROVED"); bad "pinned ($m): a refused start writes no copy"; fi
  rm -rf "$APPROVED"

  # ==== R5: a copy that can't be written ==============================================================================
  mkdir -p "$(dirname "$APPROVED")"; chmod 755 "$HOME/.local/state" "$HOME/.local/state/$KIT" "$(dirname "$APPROVED")"
  mkdir -m 500 "$APPROVED"
  if [[ -w "$APPROVED" ]]; then echo "# skip: R5 ($m), approved/ with mode 500: running as root, which can write it"
  else
    snap; hw start; refused "R5 ($m), start, approved/ with mode 500"; names_copy_path "R5 ($m), start, approved/ with mode 500"
  fi
  chmod 700 "$APPROVED"; rm -rf "$APPROVED"
  : > "$APPROVED"
  snap; hw start; refused "R5 ($m), start, approved is a file"; names_copy_path "R5 ($m), start, approved is a file"
  rm -f "$APPROVED"
  mkdir "$WORK/$m-elsewhere"; ln -s "$WORK/$m-elsewhere" "$APPROVED"
  snap; hw start; refused "R5 ($m), start, approved/ is a symlink"; names_copy_path "R5 ($m), start, approved/ is a symlink"
  eq "R5 ($m): and nothing is written through the link" "$(find "$WORK/$m-elsewhere" -type f)" ""
  rm -f "$APPROVED"
  for d in "" relhome; do
    snap; run env HOME="$d" "$HW" start
    refused "R5 ($m), start, HOME='$d'"; has "R5 ($m), start, HOME='$d': it says what's wrong" 'HOME|\.local/state'
    hasnt "R5 ($m), start, HOME='$d': and it isn't the overlay's check that refused" '^REFUSED|failed its check'
  done
  eq "R5 ($m): and nothing is written under a relative HOME" "$(find "$ROOT" -name relhome)" ""

  # ==== R4, R5: a copy or record that doesn't read back ===============================================================
  for bad_file in settings.json record.json; do
    snap; run env SPOIL="$bad_file" "$HW" start
    refused "R4, R5 ($m), start, $bad_file reads back damaged"; names_copy_path "R4, R5 ($m), start, $bad_file damaged"
    [[ "$bad_file" == record.json ]] || has "R4 ($m): it names the live overlay too" '\.agent/hawthorne/settings\.json'
  done

  # ==== R2, R3, R4: their neighbour, the start that goes ahead ========================================================
  rm -rf "$APPROVED"; mkdir -m 755 "$APPROVED"  # a directory that was there already is tightened
  snap; hw_split start
  went_ahead "R3 ($m): start"; approval_line "R2 ($m): start" 'in your shell'
  find_copy "R3 ($m)"; check_copy "R3 ($m): start" start
  eq "R3 ($m): a ~/.local/state that was there already keeps its mode" "$(mode "$HOME/.local/state") $(mode "$HOME/.local/state/$KIT")" "755 755"

  # ==== R6: resume, with the live overlay approved again ==============================================================
  # Built again from the same dry run and settings, the overlay has the same bytes, so it isn't a change. Locked
  # tests/test-hawthorne-overlay-cross-session.sh:159-162 relies on this.
  hw overlay "$ID"; code "R6 ($m): the overlay is written again" 0
  same "pinned ($m): with the same bytes" "$OV" "$STUB_DIR/call-$(calls).settings"
  approve_at "R6 ($m), an identical overlay" 3600 CLAUDECODE=1
  snap; hw_split resume "$ID"
  went_ahead "R6 ($m): resume, an identical overlay approved again"
  approval_line "R2 ($m): resume" 'inside Claude Code'; check_copy "R6 ($m): resume, an identical overlay" -

  # A copy that isn't what start wrote differs from the live overlay just as well.
  keep_copy; [[ ! -f "$COPY" ]] || echo >> "$COPY"
  snap; hw resume "$ID"
  refused "R6 ($m), resume, the copy itself changed"; has_text "R6 ($m), the copy itself changed: names the fix" "hawthorne resume $ID --new-overlay"
  [[ ! -f "$COPY" ]] || cat "$WORK/kept.settings" > "$COPY"

  # The overlay of the rest of the suite: one rule more, one fewer.
  cp "$OV" "$WORK/$m-old.json"; gone=$(jq -r '.permissions.allow[0]' "$OV")
  hw overlay "$ID" --add 'git status *'; code "fixture ($m): an overlay with one more rule" 0
  edit_overlay 'del(.permissions.allow[0])'
  out=$(jq -c .permissions.allow "$OV"); has_text "fixture ($m): the rule added" '"Bash(git status *)"'
  if grep -qF -- "\"$gone\"" <<<"$out"; then bad "fixture ($m): the rule removed"; else ok; fi

  # Not approved again: 0.8.3's message, with or without the flag, and the copy isn't touched.
  for i in "" --new-overlay; do
    edit_run '.approved = {sha: "not-this-one", at: "2026-01-01T00:00:00Z", in_claude_code: false}'
    snap; hw resume "$ID" ${i:+"$i"}
    refused "R7 ($m), resume${i:+ $i}, changed and not approved again"; has "R7 ($m), resume${i:+ $i}: says what 0.8.3 said" "$CHANGED"
    copy_kept "R7 ($m), resume${i:+ $i}, changed and not approved again"
  done
  cp "$OV" "$WORK/$m-new.json"; edit_overlay '.crossSessionInbound = "accept"'
  edit_run "$(printf '.approved.sha = "%s"' "$(approval_hash "$OV" "$RJ")")"
  for i in "" --new-overlay; do
    snap; hw resume "$ID" ${i:+"$i"}
    refused "R7 ($m), resume${i:+ $i}, an overlay that fails its check"; has "R7 ($m), resume${i:+ $i}: shows the lint's reason" 'crossSessionInbound'
    copy_kept "R7 ($m), resume${i:+ $i}, an overlay that fails its check"
  done
  cat "$WORK/$m-new.json" > "$OV"

  # Approved again: a change all the same, until --new-overlay says it's meant.
  approve_at "R6 ($m), a changed overlay" 1800
  snap; hw resume "$ID"
  refused "R6 ($m), resume, changed and approved again"
  has_text "R6 ($m): names the fix" "hawthorne resume $ID --new-overlay"; has_text "R6 ($m): says when it was approved again" "$AT"
  copy_kept "R6 ($m), resume, changed and approved again"
  old_budget=$(rjq .budget_seconds); snap; hw resume "$ID" --budget 1h
  eq "R6 ($m): a refused resume --budget adds no time" "$(rjq .budget_seconds)" "$old_budget"
  refused "R6 ($m), resume --budget, changed and approved again"
  has_text "R6 ($m), resume --budget: names the fix" "hawthorne resume $ID --new-overlay"
  copy_kept "R6 ($m), resume --budget, changed and approved again"
  # The bytes are compared, not the rules.
  { cat "$WORK/$m-old.json"; echo; } > "$OV"; approve_at "R6 ($m), one newline more" 1800
  snap; hw resume "$ID"
  refused "R6 ($m), resume, one newline more"; has_text "R6 ($m), one newline more: names the fix" "hawthorne resume $ID --new-overlay"

  # ==== R7: --new-overlay =============================================================================================
  cat "$WORK/$m-new.json" > "$OV"; approve_at "R7 ($m)" 1200
  snap; hw_split resume "$ID" --new-overlay
  went_ahead "R7 ($m): resume --new-overlay"; approval_line "R7 ($m): resume --new-overlay" 'in your shell'
  has_text "R7 ($m): prints the rule added" '+ Bash(git status *)'
  has_text "R7 ($m): prints the rule removed" "- $gone"
  eq "R7 ($m): and no other rule" "$(diff_lines)" 2
  check_copy "R7 ($m): resume --new-overlay" 'resume --new-overlay'
  snap; hw_split resume --new-overlay "$ID"
  went_ahead "R7 ($m): resume --new-overlay with nothing new"; eq "R7 ($m): prints no rule then" "$(diff_lines)" 0
  check_copy "R7 ($m): resume --new-overlay with nothing new" -

  # ==== R8: --budget changes the approval hash ========================================================================
  old_sha=$(rjq -r .approved.sha); old_budget=$(rjq .budget_seconds); keep_copy
  snap; hw_split resume "$ID" --budget 1h
  went_ahead "R8 ($m): resume --budget"
  eq "pinned ($m): the budget grew" "$(rjq .budget_seconds)" "$((old_budget + 3600))"
  if [[ "$(rjq -r .approved.sha)" != "$old_sha" ]]; then ok; else out=$old_sha; bad "pinned ($m): and the approval hash with it"; fi
  check_copy "R8 ($m): resume --budget" 'resume --budget'
  same "R8 ($m): the copy itself is as it was" "$COPY" "$WORK/kept.settings"

  # A record that doesn't match the approval is refused, and the fix it names works (plan.md, Defaults taken).
  if [[ -f "$REC" ]]; then jq '.approval = "not-this-one"' "$REC" > "$WORK/rec.tmp"; cat "$WORK/rec.tmp" > "$REC"; fi
  snap; hw resume "$ID"
  refused "R8 ($m), resume, a record with another approval"; has "R8 ($m), another approval: names the fix" '--new-overlay'
  approve_at "R7 ($m), after a record with another approval" 600
  snap; hw_split resume "$ID" --new-overlay
  went_ahead "R7 ($m): resume --new-overlay after that"; check_copy "R7 ($m): resume --new-overlay after that" -

  # ==== R9: a run with no copy, as one that 0.8.3 approved and started ================================================
  rm -rf "$APPROVED"; : > "$APPROVED"
  snap; hw resume "$ID"; refused "R5 ($m), resume, approved is a file"; names_copy_path "R5 ($m), resume, approved is a file"
  rm -f "$APPROVED"; edit_run 'del(.approved.in_claude_code)'
  snap; hw_split resume "$ID"
  went_ahead "R9 ($m): resume with no copy"; approval_line "R2 ($m): resume, approved by 0.8.3" -
  find_copy "R9 ($m)"; check_copy "R9 ($m): resume with no copy" resume
  rm -rf "$DIR"; snap; hw_split resume "$ID" --new-overlay
  went_ahead "R9 ($m): resume --new-overlay with no copy"; find_copy "R9 ($m), --new-overlay"
  check_copy "R9 ($m): resume --new-overlay with no copy" -

  # ==== R3: another repo of the same kit, with the same run id ========================================================
  first_dir=$DIR first_id=$ID; keep_copy
  "$make" "$WORK/$m-b"; prep "$m, the second repo"
  eq "fixture ($m): both repos have the same run id" "$ID" "$first_id"
  approve_at "$m, the second repo" 300; edit_run 'del(.approved.in_claude_code)'
  snap; hw_split start
  went_ahead "R3 ($m): start in the second repo"; approval_line "R2 ($m): start, approved by 0.8.3" -
  OTHER_DIR=$first_dir; find_copy "R3 ($m), the second repo"; check_copy "R3 ($m): start in the second repo" start
  COPY="$first_dir/settings.json" REC="$first_dir/record.json"; copy_kept "R3 ($m): the first repo's run"
}

# ==== The approval hash's inputs don't change (R28) ===================================================================
printf '{\n  "permissions": {"allow": ["Bash(git add *)"]}\n}\n' > "$WORK/fixed-overlay.json"
printf '%s\n' '{"schema": 1, "id": "x", "budget_seconds": 7200, "retries": 3, "max_usd": null, "delegation": "d",
  "campaign": null, "specs": [{"slug": "s", "ship": "ship/s", "from": null}],
  "tasks": [{"slug": "s", "id": "T1", "status": "pending", "goal": "g"}]}' > "$WORK/fixed-run.json"
jq '.campaign = {name: "c", stage: "S1"}' "$WORK/fixed-run.json" > "$WORK/fixed-stage.json"
jq '.approved = {sha: "s", at: "a", in_claude_code: true} | .per_session = 2 | .log = ["x"]' "$WORK/fixed-run.json" > "$WORK/fixed-more.json"
HASH_RUN=b5ccca37dedb1323940fc5a667f2497f34825ef2923644d55f0fa991de541cd4
HASH_STAGE=0a0fd2b76677a8cd0f6f6b11a1b1711918b803f22729477c885ee7ec5d879420
eq "pinned: the approval hash of a fixed overlay and run" "$(approval_hash "$WORK/fixed-overlay.json" "$WORK/fixed-run.json")" "$HASH_RUN"
eq "pinned: and of a campaign stage" "$(approval_hash "$WORK/fixed-overlay.json" "$WORK/fixed-stage.json")" "$HASH_STAGE"
eq "pinned: the approval and the rest of the run file aren't in it" "$(approval_hash "$WORK/fixed-overlay.json" "$WORK/fixed-more.json")" "$HASH_RUN"

# ==== R26: the help, on the lines it already has ======================================================================
help=$("$HW" --help)
out=$(sed -n 4p <<<"$help"); has_text "R26: start's help line has its flag" 'hawthorne start [run] [--per-session N]'
out=$(sed -n 7p <<<"$help"); has_text "R26: resume's help line has its flags" 'hawthorne resume [run] [--budget 2h] [--per-session N] [--new-overlay]'
out=$help; eq "pinned: the help is as long as it was" "$(wc -l <<<"$help" | tr -d ' ')" 29

# ==== The runs, on both mock kits =====================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
suite web make_web
rm -f "$STUB_DIR"/call-*
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
suite workspace make_workspace

if [[ ! -e "$XDG_STATE_HOME" ]]; then ok; else out=$(find "$XDG_STATE_HOME"); bad "R3: XDG_STATE_HOME is never used"; fi

cd "$CORE" || exit 2
finish
