# shellcheck shell=bash
# shellcheck disable=SC2034  # KN_PATH, KN_WHY, KN_KEY, KN_OUT and KN_RC are read by the callers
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

# The action notifier (NOTIFY_ACTIONS): what Claude Code's Notification hook and Hawthorne's halftime push. The tag and the
# log live in the main checkout, found from the working directory, never from an event. Nothing outside the fixed texts,
# the tag and the counts reaches the notifier.
_KN_WORDS=(acorn alder amber basalt birch bramble brook cedar clay cliff clover coral cove creek dune elm ember fern fir
  flint fog frost glade gorse granite gravel grove hazel heath heron kelp lake larch lichen marsh meadow mist moss oak otter
  pebble pine pond quartz reed ridge river sage shale slate spruce stone stream thistle tide timber trail tundra vale
  violet wren yarrow moor pasture)
_kn_main() {  # the main checkout: the parent of the git common dir, else the physical working directory
  local _kn_g
  if _kn_g=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ -n $_kn_g ]]; then printf '%s' "${_kn_g%/*}"; else pwd -P; fi
}
kn_tag() {  # the first line of <main>/.agent/notify-tag when it is 1 to 12 of a-z, 0-9 and -, else a word picked by the path
  local LC_ALL=C _kn_m _kn_t="" _kn_h
  _kn_m=$(_kn_main)
  # A symlink (the repo's own, so not the user's nickname) counts as no tag file.
  if [[ ! -L $_kn_m/.agent && ! -L $_kn_m/.agent/notify-tag && -f $_kn_m/.agent/notify-tag ]]; then IFS= read -r _kn_t < "$_kn_m/.agent/notify-tag" 2>/dev/null || true; fi
  if [[ $_kn_t =~ ^[a-z0-9-]{1,12}$ ]]; then printf '%s' "$_kn_t"; return 0; fi
  _kn_h=$(printf '%s' "$_kn_m" | sha256sum) || _kn_h=""
  _kn_h=${_kn_h:0:8}
  [[ $_kn_h =~ ^[0-9a-f]{8}$ ]] || _kn_h=00000000
  printf '%s' "${_KN_WORDS[$((16#$_kn_h % ${#_KN_WORDS[@]}))]}"
}
kn_action() {  # kn_action <approval|input|signin|halftime [done total parked]>: returns 2 on a bad kind or count; sends nothing with NOTIFY_ACTIONS empty or no notifier
  local LC_ALL=C _kn_kind=${1:-} _kn_msg _kn_prio _kn_tag _kn_m _kn_dir _kn_log _kn_lock="" _kn_i _kn_secs _kn_key="" _kn_out="" _kn_rc=0 _kn_ok=0
  case $_kn_kind in
    approval) _kn_msg="Approval needed"; _kn_prio=high ;;
    input) _kn_msg="Input needed"; _kn_prio=high ;;
    signin) _kn_msg="Sign-in needed"; _kn_prio=high ;;
    halftime)
      [[ $# -eq 4 && ${2:-} =~ ^[0-9]{1,6}$ && ${3:-} =~ ^[0-9]{1,6}$ && ${4:-} =~ ^[0-9]{1,6}$ ]] || return 2
      _kn_msg="Hawthorne halftime"; _kn_prio=min ;;
    *) return 2 ;;
  esac
  KN_OUT=off; KN_RC=0
  ka_val _kn_key NOTIFY_ACTIONS || return 0
  [[ -n $_kn_key ]] || return 0
  KN_OUT=none
  kn_resolve || return 0
  _kn_m=$(_kn_main); _kn_tag=$(kn_tag)
  _kn_msg="$_kn_msg [$_kn_tag]"
  [[ $_kn_kind != halftime ]] || _kn_msg="$_kn_msg: $2/$3 done, $4 parked"
  _kn_secs=$(kn_secs)
  _kn_dir=$_kn_m/.agent/notify; _kn_log=$_kn_dir/log
  # A read-only .agent/ only costs the log and the dedupe: the push still goes out. So does a symlink anywhere on the
  # way to the log: a cloned repo could commit one to make the hook write or read a file outside it.
  if [[ ! -L $_kn_m/.agent && ! -L $_kn_dir && ! -L $_kn_log ]] && mkdir -p "$_kn_dir" 2>/dev/null; then
    _kn_ok=1
    for (( _kn_i = 0; _kn_i < 10; _kn_i++ )); do
      if mkdir "$_kn_dir/lock" 2>/dev/null; then _kn_lock=$_kn_dir/lock; break; fi
      sleep 0.2
    done
    # The log's text is only ever read by jq: no bash arithmetic or test sees it (B-180). grep picks this kind's sent
    # lines from the whole log, so lines of other kinds can't push a recent one out of a window.
    _kn_out=$(grep -aF -- "$(printf '\t%s\tsent' "$_kn_kind")" "$_kn_log" 2>/dev/null | tail -n 1 | jq -Rrn --arg k "$_kn_kind" '
      [inputs | split("\t") | select(length == 3 and .[1] == $k and .[2] == "sent")] | last
      | if . == null then false
        else (try (.[0] | fromdateiso8601) catch null) as $t
          | $t != null and ($t > now - 1800) and ($t <= now + 60) end' 2>/dev/null) || _kn_out=""
  fi
  if [[ $_kn_out == true ]]; then
    _kn_out=dropped
  else
    jq -cn --arg m "$_kn_msg" --arg c "/$_kn_tag" --arg k "$_kn_kind" --arg p "$_kn_prio" '{message: $m, cwd: $c, kind: $k, priority: $p}' \
      | timeout -k 2 "$_kn_secs" "$KN_PATH" >/dev/null 2>&1 || _kn_rc=${PIPESTATUS[1]}
    if (( _kn_rc == 0 )); then _kn_out=sent; else _kn_out=failed; fi
  fi
  if (( _kn_ok )); then
    { printf '%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$_kn_kind" "$_kn_out" >> "$_kn_log"; } 2>/dev/null || true
  fi
  [[ -z $_kn_lock ]] || rmdir "$_kn_lock" 2>/dev/null || true
  KN_OUT=$_kn_out; KN_RC=$_kn_rc
  return 0
}
