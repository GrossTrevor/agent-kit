#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash
# core-config-trust, review round 1 (findings F1-F5). Each case states what the spec requires; the controls pin what
# already holds. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME.
#   F1 (R1-R3, D-4 A): slots (agent-verify e2e, kit-info slots) read the config file kit_config_file chose, not the
#      live one: exit 0 reads the approved copy, 1 and 2 read nothing, 3 the live file, a refusal fails the run.
#   F2 (R6, D-3 A): from a linked worktree, the bash guard also primes the main checkout's config and refuses on it.
#   F3 (R6): kit_policy_files returns 2 and says why when kit_config_file refuses a policy file; agent-verify paths
#      exits nonzero naming the file.
#   F4 (R19): kit-info health, run in a linked worktree, FAILs for that worktree's kit_test_globs crash.
#   F5 (R6): an adapter.sh whose source returns nonzero is a refusal, never kit_config_file's exit 2 (unapproved).
# Both mocks where the code reads the adapter: the web mock (given the workspace mock's two functions) and the
# workspace mock. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG EXTRA_FAST_CMD E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON \
  VERIFY_STAMP AGENT_SKIP_VERIFY_GATE CI REQUIRE_TESTS TEST_EVIDENCE_REGEX
cd "$WORK" || exit 2
AV="$CORE/bin/agent-verify" KI="$CORE/bin/kit-info"
GT="$CORE/hooks/kit-guard-tests.sh" GB="$CORE/hooks/kit-guard-bash.sh" HG="$CORE/hooks/hawthorne-guard.sh"
TRUST="$WORK/trust" TG="$WORK/tglobs"

# The web mock's kit, verify lists dropped, with the workspace mock's two functions appended.
K="$WORK/kits/web/kit"; mkdir -p "$K"; cp -R "$CORE/tests/mocks/web/kit/." "$K/"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|E2E_FRAMEWORK_DIRS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$K/adapter.conf"
fns=$(bash -c 'source "$1" >/dev/null 2>&1; declare -f kit_config_file kit_test_globs' _ "$CORE/tests/mocks/workspace/kit/adapter.sh")
printf '\n%s\n' "$fns" >> "$K/adapter.sh"
WEB_A="$K/adapter.conf"
WS_A="$WORK/kits/ws/kit/adapter.conf"; mkdir -p "${WS_A%/*}"; cp -R "$CORE/tests/mocks/workspace/kit/." "${WS_A%/*}/"
export KIT_ADAPTER="$WEB_A"
answer() { : > "$TRUST"; while (( $# >= 4 )); do printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$TRUST"; shift 4; done; }
export MOCK_CONFIG_TRUST="$TRUST"; answer config /nowhere 3 -
bashp() { jq -n --arg c "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Bash", cwd: $cwd, tool_input: {command: $c}}'; }
edit() { jq -n --arg f "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $cwd, tool_input: {file_path: $f, old_string: "x", new_string: "y"}}'; }
hook() {  # hook <script> <dir> <payload>: out and rc of the hook run from <dir>
  out=$(cd "$2" && printf '%s' "$3" | "$1" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s (%s)\nexit %s\n%s\n' "${1##*/}" "$2" "$rc" "$out"; fi
  return 0
}
printf '#!/usr/bin/env bash\necho "e2estub ran: 1 passed"\n' > "$WORK/bin/e2estub"; chmod +x "$WORK/bin/e2estub"
printf '#!/usr/bin/env bash\necho "vstub: 3 passed"\n' > "$WORK/bin/vstub"; chmod +x "$WORK/bin/vstub"

echo "# F1: slots read the file kit_config_file chose"
R="$WORK/web"; new_git "$R" main; mkdir -p "$R/.kit" "$R/.agent" "$R/src" "$R/checks"
printf '%s\n' 'EXTRA_FAST_CMD=vstub' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=an agent says there are none' 'PROTECTED_TESTS=checks/*' > "$R/.kit/mock.conf"
printf 'x\n' > "$R/checks/a.sh"; printf 'x\n' > "$R/src/app.sh"
git -C "$R" add .kit/mock.conf checks/a.sh src/app.sh; git -C "$R" commit -qm cfg
mkdir -p "$WORK/approved"; COPY="$WORK/approved/mock.conf"
printf '%s\n' 'EXTRA_FAST_CMD=vstub' 'E2E_FRAMEWORK=custom' 'E2E_CMD=e2estub' > "$COPY"
answer config "$R/.kit/mock.conf" 0 "$COPY"
run bash -c "cd '$R' && '$AV' e2e"
has "F1 exit 0: agent-verify e2e runs the approved copy's E2E_CMD" 'e2estub'
hasnt "F1 exit 0: agent-verify e2e doesn't take the live E2E_FRAMEWORK=none" 'e2e: none'
run bash -c "cd '$R' && '$KI' slots e2e"
hasnt "F1 exit 0: kit-info slots doesn't show the live file's declined e2e" 'declined'
answer config "$R/.kit/mock.conf" 1 -
run bash -c "cd '$R' && '$AV' e2e"
hasnt "F1 exit 1: nothing is read from the unapproved file, so its E2E_FRAMEWORK=none doesn't apply" 'e2e: none'
run bash -c "cd '$R' && '$KI' slots e2e"
hasnt "F1 exit 1: kit-info slots doesn't show the live file's declined e2e" 'declined'
answer config "$R/.kit/mock.conf" 2 -
run bash -c "cd '$R' && '$AV' e2e"
hasnt "F1 exit 2: nothing is read from the unapproved file, so its E2E_FRAMEWORK=none doesn't apply" 'e2e: none'
answer config "$R/.kit/mock.conf" 5 -
run bash -c "cd '$R' && '$AV' e2e"
if (( rc != 0 )); then ok; else bad "F1 exit 5: a refusal fails agent-verify e2e (exit $rc)"; fi
hasnt "F1 exit 5: a refusal isn't read as no slot or a declined one" 'e2e: none|VERIFY e2e: PASS'
run bash -c "cd '$R' && '$KI' slots e2e"
hasnt "F1 exit 5: kit-info slots doesn't show the live file's declined e2e" 'declined'
answer config "$R/.kit/mock.conf" 3 -
run bash -c "cd '$R' && '$AV' e2e"
has "F1 control exit 3: the live file is read, e2e declined" 'e2e: none'

echo "# F2: from a linked worktree, the bash guard also primes the main checkout's config"
H="$WORK/hw"; new_git "$H" main; mkdir -p "$H/.kit"
printf '%s\n' 'BASE_BRANCH=develop' > "$H/.kit/mock.conf"; git -C "$H" add .kit/mock.conf; git -C "$H" commit -qm cfg
git -C "$H" branch develop; git -C "$H" worktree add -q "$WORK/hw-wt" develop
WT="$WORK/hw-wt"
answer config "$H/.kit/mock.conf" 3 - config "$WT/.kit/mock.conf" 3 -
hook "$GB" "$WT" "$(bashp 'echo harmless' "$WT")"
code "F2 control: with both answers 3, the bash guard passes a harmless command from the worktree" 0
hook "$HG" "$WT" "$(bashp 'git commit -m t' "$WT")"
code "F2 control: with both answers 3, the Hawthorne guard blocks a commit on the base (develop)" 2
answer '*' '*' kill -
hook "$GB" "$WT" "$(bashp 'echo harmless' "$WT")"
code "F2 control: a crash for every path makes the bash guard refuse from the worktree" 2
answer config "$H/.kit/mock.conf" 0 "$WORK/approved/missing.conf" config "$WT/.kit/mock.conf" 1 -
hook "$GB" "$WT" "$(bashp 'git commit -m t' "$WT")"
code "F2: main's config is refused (exit 0, missing copy): the bash guard refuses every command" 2
has "F2: and says why" "$H/.kit/mock.conf"
answer config "$H/.kit/mock.conf" 5 - config "$WT/.kit/mock.conf" 3 -
hook "$GB" "$WT" "$(bashp 'echo harmless' "$WT")"
code "F2: main's config answers 5, the worktree's 3: the bash guard refuses" 2

echo "# F3: kit_policy_files and agent-verify paths on a refused deny-commands file"
for t in web:"$WEB_A" ws:"$WS_A"; do
  lab=${t%%:*}; A=${t#*:}
  PL="$WORK/plain-$lab"; new_git "$PL" main
  GD="$HOME/.config/$(grep -E '^KIT_NAME=' "$A" | head -n1 | cut -d= -f2)"; mkdir -p "$GD"
  printf '%s\n' '^echo f3-word' > "$GD/deny-commands"
  answer deny "$GD/deny-commands" 5 -
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99; . "$CORE_LIB/kit-common.sh" || exit 99
    kit_policy_files "$1" deny-commands; echo "rc=$?"' _ "$PL"
  has "F3 $lab: kit_policy_files returns 2" 'rc=2'
  has "F3 $lab: and says which file and function" 'deny-commands.*kit_config_file|kit_config_file.*deny-commands'
  answer deny "$GD/deny-commands" 3 -
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99; . "$CORE_LIB/kit-common.sh" || exit 99
    kit_policy_files "$1" deny-commands; echo "rc=$?"' _ "$PL"
  has "F3 $lab control: exit 3 reads the live file and returns 0" 'rc=0'
  rm -f "$GD/deny-commands"
done
printf '%s\n' '^echo f3-word' > "$R/.agent/deny-commands"
answer config /nowhere 3 - deny "$R/.agent/deny-commands" 5 -
run bash -c "cd '$R' && '$AV' paths"
if (( rc != 0 )); then ok; else bad "F3: agent-verify paths exits nonzero when kit_config_file exits 5 for deny-commands (exit $rc)"; fi
has "F3: and names the file" 'deny-commands.*kit_config_file|kit_config_file.*deny-commands'
hasnt "F3: and doesn't print a deny count as if nothing was wrong" 'deny list: 0 patterns'
answer config /nowhere 3 -
run bash -c "cd '$R' && '$AV' paths"
code "F3 control: with deny-commands read as it is, agent-verify paths exits 0" 0
has "F3 control: and counts its pattern" 'deny list: 1 patterns'
rm -f "$R/.agent/deny-commands"

echo "# F4: kit-info health, run in a linked worktree, FAILs for that worktree's kit_test_globs crash"
answer config /nowhere 3 -
printf '%s\t%s\t%s\n' "$WT" 9 - > "$TG"
export MOCK_TEST_GLOBS="$TG"
hook "$GT" "$WT" "$(edit "$WT/src/app.sh" "$WT")"
code "F4 control: the test guard refuses an edit in the worktree" 2
has "F4 control: naming kit-info health" 'kit-info health'
run bash -c "cd '$WT' && '$KI' health --no-verify </dev/null"
has "F4: kit-info health in that worktree FAILs for its kit_test_globs" 'FAIL.*kit_test_globs'
run bash -c "cd '$H' && '$KI' health --no-verify </dev/null"
hasnt "F4 control: health in the main checkout shows no kit_test_globs FAIL for it" 'FAIL.*kit_test_globs'
unset MOCK_TEST_GLOBS

echo "# F5: an adapter.sh whose source fails is a refusal, not 'unapproved'"
mk() {  # mk <name> <mock kit dir> <last line> [<extra function line>]: a copy of that mock's kit whose adapter.sh defines
  # kit_config_file (exit 5), then <extra> and ends in <last line>
  local d="$WORK/kits/$1/kit"; mkdir -p "$d"; cp -R "$2/." "$d/"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|E2E_FRAMEWORK_DIRS)=' "$2/adapter.conf" > "$d/adapter.conf"
  printf '%s\n' 'kit_config_file() { return 5; }' "${4:-}" "$3" >> "$d/adapter.sh"
  printf '%s\n' "$d/adapter.conf"
}
TRAIL='[[ -n "${F5_UNSET_FLAG:-}" ]] && export F5_FLAG=1'
for t in web:"$CORE/tests/mocks/web/kit" ws:"$CORE/tests/mocks/workspace/kit"; do
  lab=${t%%:*}; A=$(mk "f5-$lab" "${t#*:}" "$TRAIL" 'kit_test_globs() { return 3; }')
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99; . "$CORE_LIB/kit-common.sh" || exit 99
    kc_trust "$1" config; echo "rc=$?"; echo "why=$KC_TRUST_WHY"; echo "line=$KC_TRUST_LINE"' _ "$R/.kit/mock.conf"
  has "F5 $lab: kc_trust refuses (2) when adapter.sh's source returns nonzero" 'rc=2'
  has "F5 $lab: with a reason naming the file" "why=$R/.kit/mock.conf"
  hasnt "F5 $lab: and no 'unapproved' line" 'line=.+'
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99; . "$CORE_LIB/kit-common.sh" || exit 99
    kit_test_globs_for "$1"; echo "rc=$?"' _ "$R"
  has "F5 $lab: kit_test_globs_for refuses (2) too" 'rc=2'
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 99; ka_call kit_config_file x config; echo "rc=$?"; ka_call nope; echo "rc=$?"'
  hasnt "F5 $lab: ka_call's own source failure isn't exit 2" 'rc=2'
  has "F5 $lab: and a function the kit lacks is still 127" 'rc=127'
done
A=$(mk f5-guards "$CORE/tests/mocks/web/kit" "$TRAIL")
answer config /nowhere 3 -
export KIT_ADAPTER="$A"
hook "$GB" "$R" "$(bashp 'echo harmless' "$R")"
code "F5: the bash guard refuses every command (R6)" 2
hook "$GT" "$R" "$(edit "$R/checks/a.sh" "$R")"
code "F5: the test guard refuses an edit PROTECTED_TESTS protects (R6)" 2
run bash -c "cd '$R' && '$KI' health --no-verify </dev/null"
has "F5: health FAILs naming the file" "FAIL config $R/.kit/mock.conf"
hasnt "F5: and doesn't call it unapproved" 'not approved'
run bash -c "cd '$R' && '$AV' fast"
has "F5: agent-verify names the failure, not an unapproved file" 'kit_config_file (exited|crashed)'
A=$(mk f5-setu "$CORE/tests/mocks/web/kit" 'F5_DIR=$F5_UNSET_ROOT/x')
export KIT_ADAPTER="$A"
hook "$GT" "$R" "$(edit "$R/checks/a.sh" "$R")"
code "F5 control (set -u): an unbound variable at adapter.sh's top level; the test guard refuses (R6)" 2
export KIT_ADAPTER="$WEB_A"

finish
