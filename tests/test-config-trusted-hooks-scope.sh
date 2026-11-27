#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-config-trust T6 (R8): a deny line that comes only from the approved copy of the global deny-commands file
# (~/.config/<KIT_NAME>/deny-commands) applies wherever the live file's own lines apply, outside a kit too, even when
# the kit keeps that copy somewhere other than ~/.config/<KIT_NAME>/. Protocol as tests/test-config-trusted-hooks.sh.
# Synthetic data only. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
export CORE_LIB="$CORE/lib"
GB="$CORE/hooks/kit-guard-bash.sh"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG AGENT_SKIP_VERIFY_GATE VERIFY_STAMP AGENT_IMPLEMENTER

KD="$WORK/kit"; mkdir -p "$KD"; cp -R "$CORE/tests/mocks/workspace/kit/." "$KD/"
AD="$KD/adapter.conf"
GDIR="$HOME/.config/mock-workspace-kit"; mkdir -p "$GDIR" "$WORK/approved"
LIVE="$GDIR/deny-commands"
printf '%s\n' '^echo t6s-live-word' > "$LIVE"
printf '%s\n' '^echo t6s-copy-word' > "$WORK/approved/deny-commands"
TRUST="$WORK/trust"; printf 'deny\t%s\t0\t%s\n' "$LIVE" "$WORK/approved/deny-commands" > "$TRUST"
export MOCK_CONFIG_TRUST="$TRUST"
PLAIN="$WORK/plain"; new_git "$PLAIN" main

gb() {  # gb <command>: the bash guard in a repo the kit isn't on; the exit in $rc
  out=$(cd "$PLAIN" && jq -n --arg c "$1" --arg d "$PLAIN" '{hook_event_name: "PreToolUse", tool_name: "Bash", cwd: $d, tool_input: {command: $c}}' \
    | KIT_ADAPTER="$AD" "$GB" 2>&1); rc=$?
}
gb 'echo t6s-live-word'; code "outside a kit, the live global deny line applies" 2
gb 'echo t6s-copy-word'; code "outside a kit, a deny line only in the approved copy applies too" 2
gb 'echo t6s-other-word'; code "an unrelated command is still allowed" 0
finish
