#!/usr/bin/env bash
# Notification hook, wherever it is installed and NOTIFY_ACTIONS is set (kit-enabled or not): pushes the user when Claude needs an action.
# permission_prompt -> approval; elicitation_dialog and agent_needs_input -> input; auth_storage_failure -> signin.
# Any other notification_type, or stdin it can't read as a JSON object (more than 65536 bytes included), sends nothing.
# Only .notification_type is read: no message, path or cwd from the event ever reaches the notifier (R13).
# Fail-open by design: a push is never worth blocking Claude Code, so every path exits 0 and prints nothing.
set -uo pipefail
trap 'exit 0' EXIT
exec 2>/dev/null
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || exit 0
. "$CORE_HOME/lib/adapter.sh" || exit 0
key="" input="" n="" kind=""
ka_val key NOTIFY_ACTIONS
[[ -n "$key" ]] || exit 0
. "$CORE_HOME/lib/notify.sh" || exit 0
command -v jq >/dev/null || exit 0
# The sentinel keeps a trailing newline in the count; one byte past the cap is enough to refuse.
input=$(head -c 65537; printf x) || exit 0
input=${input%x}
n=$(LC_ALL=C; echo "${#input}")
(( n <= 65536 )) || exit 0
# The mapping is in jq so a type with a trailing newline can't match after command substitution strips it.
kind=$(jq -r 'if type == "object" and (.notification_type | type) == "string"
  then ({permission_prompt: "approval", elicitation_dialog: "input", agent_needs_input: "input", auth_storage_failure: "signin"}[.notification_type] // empty)
  else empty end' <<<"$input") || exit 0
case $kind in
  approval|input|signin) ;;
  *) exit 0 ;;
esac
# The registry gives the hook 30 s: the send never takes more than 20, whatever HW_NOTIFY_SECS says.
HW_NOTIFY_SECS=$(kn_secs)
[[ $HW_NOTIFY_SECS =~ ^([1-9]|1[0-9]|20)$ ]] || HW_NOTIFY_SECS=20
export HW_NOTIFY_SECS
kn_action "$kind" >/dev/null
exit 0
