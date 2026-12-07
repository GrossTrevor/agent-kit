# shellcheck shell=bash
# shellcheck disable=SC2034  # KN_PATH, KN_WHY and KN_KEY are read by the callers
# The notifier lookup and the send, shared by Hawthorne's heartbeat, `kit-info health` and `kit-info notify-test`.
# Needs lib/adapter.sh (ka_get). Nothing here writes a run note or prints: the callers say what happened.

kn_resolve() {  # sets KN_PATH, or KN_WHY (and returns 1): $HAWTHORNE_NOTIFY, else NOTIFY_CMD on PATH. KN_KEY is NOTIFY_CMD
  local n=${HAWTHORNE_NOTIFY:-} k
  KN_PATH=""; KN_WHY=""
  k=$(ka_get NOTIFY_CMD); KN_KEY=$k
  if [[ -n "$n" ]]; then
    [[ -e "$n" ]] || { KN_WHY="HAWTHORNE_NOTIFY $n not found"; return 1; }
  else
    [[ -n "$k" ]] || { KN_WHY="no notifier set"; return 1; }
    n=$(command -v "$k" 2>/dev/null) || n=""
    [[ -n "$n" ]] || { KN_WHY="NOTIFY_CMD $k not found"; return 1; }
  fi
  [[ -x "$n" ]] || { KN_WHY="$n not executable"; return 1; }
  KN_PATH=$n
}
kn_secs() {  # the timeout: HW_NOTIFY_SECS when it's a positive integer, else 20
  local secs=${HW_NOTIFY_SECS:-20}
  [[ $secs =~ ^[0-9]+$ ]] && (( secs > 0 )) || secs=20
  printf '%s' "$secs"
}
kn_send() {  # kn_send <message> <secs>: one JSON line to $KN_PATH on stdin; its output is dropped. Returns its exit code (124 or 137: timed out)
  local rc=0
  jq -cn --arg m "$1" '{message: $m, cwd: "/hawthorne"}' | timeout -k 2 "$2" "$KN_PATH" >/dev/null 2>&1 || rc=${PIPESTATUS[1]}
  return "$rc"
}
