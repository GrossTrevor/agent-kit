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

# The action notifier (NOTIFY_ACTIONS): what Claude Code's Notification hook and Hawthorne's halftime push. The tag and the
# log live in the main checkout, found from the working directory, never from an event. Nothing outside the fixed texts,
# the tag and the counts reaches the notifier.
_KN_WORDS=(acorn alder amber basalt birch bramble brook cedar clay cliff clover coral cove creek dune elm ember fern fir
  flint fog frost glade gorse granite gravel grove hazel heath heron kelp lake larch lichen marsh meadow mist moss oak otter
  pebble pine pond quartz reed ridge river sage shale slate spruce stone stream thistle tide timber trail tundra vale
  violet wren yarrow moor pasture)
_kn_main() {  # the main checkout: the parent of the git common dir, else the physical working directory
  local g
  if g=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ -n $g ]]; then printf '%s' "${g%/*}"; else pwd -P; fi
}
kn_tag() {  # the first line of <main>/.agent/notify-tag when it is 1 to 12 of a-z, 0-9 and -, else a word picked by the path
  local LC_ALL=C m t="" h
  m=$(_kn_main)
  if [[ -f $m/.agent/notify-tag ]]; then IFS= read -r t < "$m/.agent/notify-tag" 2>/dev/null || true; fi
  if [[ $t =~ ^[a-z0-9-]{1,12}$ ]]; then printf '%s' "$t"; return 0; fi
  h=$(printf '%s' "$m" | sha256sum) || h=""
  h=${h:0:8}
  [[ $h =~ ^[0-9a-f]{8}$ ]] || h=00000000
  printf '%s' "${_KN_WORDS[$((16#$h % ${#_KN_WORDS[@]}))]}"
}
kn_action() {  # kn_action <approval|input|signin|halftime [done total parked]>: returns 2 on a bad kind or count; sends nothing with NOTIFY_ACTIONS empty or no notifier
  local LC_ALL=C kind=${1:-} msg prio tag main dir log lock="" i secs key="" out="" rc=0
  case $kind in
    approval) msg="Approval needed"; prio=high ;;
    input) msg="Input needed"; prio=high ;;
    signin) msg="Sign-in needed"; prio=high ;;
    halftime)
      [[ $# -eq 4 && ${2:-} =~ ^[0-9]{1,6}$ && ${3:-} =~ ^[0-9]{1,6}$ && ${4:-} =~ ^[0-9]{1,6}$ ]] || return 2
      msg="Hawthorne halftime"; prio=min ;;
    *) return 2 ;;
  esac
  ka_val key NOTIFY_ACTIONS || return 0
  [[ -n $key ]] || return 0
  kn_resolve || return 0
  main=$(_kn_main); tag=$(kn_tag)
  msg="$msg [$tag]"
  [[ $kind != halftime ]] || msg="$msg: $2/$3 done, $4 parked"
  secs=$(kn_secs)
  dir=$main/.agent/notify; log=$dir/log
  # A read-only .agent/ only costs the log and the dedupe: the push still goes out.
  if mkdir -p "$dir" 2>/dev/null; then
    for (( i = 0; i < 10; i++ )); do
      if mkdir "$dir/lock" 2>/dev/null; then lock=$dir/lock; break; fi
      sleep 0.2
    done
  fi
  # The log's text is only ever read by jq: no bash arithmetic or test sees it (B-180).
  out=$(tail -n 500 "$log" 2>/dev/null | jq -Rrn --arg k "$kind" '
    [inputs | split("\t") | select(length == 3 and .[1] == $k and .[2] == "sent")] | last
    | if . == null then false
      else (try (.[0] | fromdateiso8601) catch null) as $t
        | $t != null and ($t > now - 1800) and ($t <= now + 60) end' 2>/dev/null) || out=""
  if [[ $out == true ]]; then
    out=dropped
  else
    jq -cn --arg m "$msg" --arg c "/$tag" --arg k "$kind" --arg p "$prio" '{message: $m, cwd: $c, kind: $k, priority: $p}' \
      | timeout -k 2 "$secs" "$KN_PATH" >/dev/null 2>&1 || rc=${PIPESTATUS[1]}
    if (( rc == 0 )); then out=sent; else out=failed; fi
  fi
  if [[ -d $dir ]]; then
    { printf '%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$kind" "$out" >> "$log"; } 2>/dev/null || true
  fi
  [[ -z $lock ]] || rmdir "$lock" 2>/dev/null || true
  return 0
}
