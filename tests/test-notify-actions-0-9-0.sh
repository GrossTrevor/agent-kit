#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and jq programs
# core-0-9-0-notify T3 (R11-R18, R20, R21; IA-14, D-1 A): the action notifier, the Notification hook and NOTIFY_ACTIONS.
# Synthetic data only. Needs no git history. Never a real notification (R20): HAWTHORNE_NOTIFY is always a stub in
# $WORK, and the web mock's NOTIFY_CMD (mock-notify) is a stub first on PATH; the workspace mock names no notifier.
#
# The contract this file tests (plan.md T3, "Defaults taken"):
#   lib/notify.sh (needs lib/adapter.sh) gains
#     kn_tag                        prints the tag: the first line of <main>/.agent/notify-tag when it matches
#                                   ^[a-z0-9-]{1,12}$, else a word from a fixed list of 64 (^[a-z]{3,8}$), chosen by the
#                                   sha256 of <main>'s absolute path. <main> is the parent of `git rev-parse
#                                   --path-format=absolute --git-common-dir` from the working directory; outside a repo,
#                                   `pwd -P`.
#     kn_action <kind> [d t p]      approval|input|signin (priority high), halftime (min, needs three counts matching
#                                   ^[0-9]{1,6}$). Another kind or a bad count: nothing sent, return 2. With NOTIFY_ACTIONS
#                                   (read through the adapter) empty, or no notifier (kn_resolve), nothing sent or logged.
#                                   Else one compact line {message, cwd: "/<tag>", kind, priority} to the notifier on
#                                   stdin. Messages: "Approval needed [<tag>]", "Input needed [<tag>]", "Sign-in needed
#                                   [<tag>]", "Hawthorne halftime [<tag>]: <d>/<t> done, <p> parked". Prints nothing.
#                                   Log: <main>/.agent/notify/log, one line a call that reaches the send decision,
#                                   "<UTC YYYY-MM-DDTHH:MM:SSZ>\t<kind>\t<sent|dropped|failed>". A newest `sent` line for
#                                   the kind under 1800 s old: dropped. A read-only .agent/notify/ still sends.
#   hooks/kit-notify.sh             stdin (at most 65536 bytes) -> .notification_type: permission_prompt -> approval;
#                                   elicitation_dialog, agent_needs_input -> input; auth_storage_failure -> signin;
#                                   anything else, or input it can't read, sends nothing. Exit 0 and nothing on stdout on
#                                   every path; the send's timeout is capped at 20 s whatever HW_NOTIFY_SECS says.
#   hooks/kit-hooks.json            action-notify, just before record-verify (still last), needs NOTIFY_ACTIONS, timeout
#                                   30, no onFailure. NOTIFY_ACTIONS is empty by default; the web mock sets it to on.
# e2e: none. This is a shell core with no UI journey; the hook script is driven directly (plan.md, Needs attention 5).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW NOTIFY_ACTIONS HW_NOTIFY_SECS
# Repos made under $WORK are found; nothing above $WORK is ever taken for a repo (the outside-a-repo cases).
GIT_CEILING_DIRECTORIES=$(cd "$WORK" && pwd -P); export GIT_CEILING_DIRECTORIES

HOOK="$CORE/hooks/kit-notify.sh" REG="$CORE/hooks/kit-hooks.json" KI="$CORE/bin/kit-info"
MATCHER='permission_prompt|elicitation_dialog|agent_needs_input|auth_storage_failure'
SENT="$WORK/sent" SENT_PATH="$WORK/sent-path" ERR="$WORK/stderr" IH="$WORK/ih"
LOGRE=$'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\t(approval|input|signin|halftime)\t(sent|dropped|failed)$'

# --- stub notifiers (R20): each records its stdin in $WORK; none reaches anything outside it --------------------------
mkdir -p "$WORK/stub" "$WORK/kits"
printf '#!/usr/bin/env bash\ncat >> %q\nexit 0\n' "$SENT" > "$WORK/stub/ok"
printf '#!/usr/bin/env bash\ncat >> %q\nexit 3\n' "$SENT" > "$WORK/stub/exit3"
printf '#!/usr/bin/env bash\nexec sleep 60\n' > "$WORK/stub/sleep"
printf '#!/usr/bin/env bash\ncat >> %q\nexit 0\n' "$SENT_PATH" > "$WORK/bin/mock-notify"
chmod +x "$WORK/stub/ok" "$WORK/stub/exit3" "$WORK/stub/sleep" "$WORK/bin/mock-notify"
export HAWTHORNE_NOTIFY="$WORK/stub/ok"

# --- scratch kits: each mock copied whole, with NOTIFY_ACTIONS removed, then set to on where asked ---------------------
mkkit() {  # mkkit <name> <mock dir> <on|off>
  local d="$WORK/kits/$1"
  cp -Rp "$2" "$d" || return 1
  grep -v '^[[:space:]]*NOTIFY_ACTIONS=' "$2/kit/adapter.conf" > "$d/kit/adapter.conf"
  if [[ $3 == on ]]; then printf '\nNOTIFY_ACTIONS=on\n' >> "$d/kit/adapter.conf"; fi
  return 0
}
mkkit web-on "$CORE/tests/mocks/web" on
mkkit web-off "$CORE/tests/mocks/web" off
mkkit ws-on "$CORE/tests/mocks/workspace" on
WEB_ON="$WORK/kits/web-on/kit/adapter.conf" WEB_OFF="$WORK/kits/web-off/kit/adapter.conf"
WS_ON="$WORK/kits/ws-on/kit/adapter.conf"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
export KIT_ADAPTER=$WEB_ON

# --- helpers -----------------------------------------------------------------------------------------------------------
reset_sent() { : > "$SENT"; : > "$SENT_PATH"; }
fresh() { rm -rf "$1/.agent/notify"; reset_sent; }  # fresh <repo>: no log, nothing sent yet
nlines() { local n=0; if [[ -s $1 ]]; then n=$(wc -l < "$1"); fi; printf '%s' "$((n))"; }
# kna <dir> <args...>: kn_action in a child bash under set -uo pipefail (as bin/hawthorne runs), in <dir>.
kna() {
  local d=$1; shift
  out=$(cd "$d" && "$BASH" -c 'set -uo pipefail; . "$1/lib/adapter.sh" || exit 90; . "$1/lib/notify.sh" || exit 91
    shift; kn_action "$@"' _ "$CORE" "$@" 2>"$ERR"); rc=$?
  return 0
}
# tag_of <dir>: kn_tag there; sets out and rc.
tag_of() {
  out=$(cd "$1" && "$BASH" -c 'set -uo pipefail; . "$1/lib/adapter.sh" || exit 90; . "$1/lib/notify.sh" || exit 91
    kn_tag' _ "$CORE" 2>"$ERR"); rc=$?
  return 0
}
# hk <dir> <stdin file>: the hook, run as Claude Code runs it (the executable, in the session's directory).
hk() { out=$(cd "$1" && "$HOOK" < "$2" 2>"$ERR"); rc=$?; return 0; }
quiet() { code "$1: the hook exits 0" 0; eq "$1: the hook prints nothing on stdout" "$out" ""; }
# ev <file> <notification_type>: an ordinary Notification event.
ev() {
  jq -cn --arg t "$2" '{session_id: "s-1", transcript_path: "/x/t.jsonl", cwd: "/x", hook_event_name: "Notification",
    message: "Claude needs your permission to use Bash", notification_type: $t}' > "$1"
}
# want <message> <tag> <kind> <priority>: the action line, keys sorted, for comparing.
want() { jq -cnS --arg m "$1" --arg c "/$2" --arg k "$3" --arg p "$4" '{message: $m, cwd: $c, kind: $k, priority: $p}'; }
# sent_is <label> <want>: $SENT holds exactly that one line, and it is compact as sent.
sent_is() {
  local raw got
  raw=$(cat "$SENT" 2>/dev/null); got=$(jq -cS . <<<"$raw" 2>/dev/null)
  out="sent: [$raw]"; eq "$1" "$got" "$2"
  out="sent: [$raw]"; eq "$1: one compact JSON line" "$raw" "$(jq -c . <<<"$raw" 2>/dev/null)"
}
sent_none() { local raw; raw=$(cat "$SENT" "$SENT_PATH" 2>/dev/null); out="sent: [$raw]"; eq "$1: nothing sent" "$raw" ""; }
no_log() { if [[ -e "$2/.agent/notify/log" ]]; then out=$(cat "$2/.agent/notify/log"); bad "$1: no log line"; else ok; fi; }
# log_is <label> <dir> <lines> <kind> <outcome>: <dir>/.agent/notify/log has that many lines, every one of the shape,
# the last <kind><TAB><outcome>, stamped in UTC within 5 minutes of now.
log_is() {
  local f="$2/.agent/notify/log" last t ts now
  out=$(cat "$f" 2>/dev/null)
  eq "$1: the log has $3 line(s)" "$(nlines "$f")" "$3"
  out=$(cat "$f" 2>/dev/null); eq "$1: every log line is <UTC time><TAB><kind><TAB><outcome>" "$(grep -vE -- "$LOGRE" "$f" 2>/dev/null)" ""
  last=$(tail -n 1 "$f" 2>/dev/null)
  eq "$1: the last log line says $4 $5" "$(cut -f2- <<<"$last")" "$4"$'\t'"$5"
  t=$(cut -f1 <<<"$last"); ts=$(date -u -d "$t" +%s 2>/dev/null) || ts=0; now=$(date +%s)
  if (( now - ts < 300 && ts - now < 300 )); then ok; else out="stamp: [$t], now $(date -u +%FT%TZ)"; bad "$1: the log line's time is now, in UTC"; fi
}
stamp() { date -u -d "$1 minutes ago" +%Y-%m-%dT%H:%M:%SZ; }
J=""
jt() { if jq -e --arg ih "$IH" "$2" >/dev/null 2>&1 <<<"$J"; then ok; else out=$J; bad "$1"; fi; }
# hj <adapter.conf> <args...>: ki_hooks_json in a child bash under set -euo pipefail, as the installer calls it.
hj() {
  local a=$1; shift
  out=$(cd "$WORK" && KIT_ADAPTER="$a" "$BASH" -c 'set -euo pipefail; . "$1/lib/adapter.sh"; . "$1/lib/install/hooks.sh"
    shift; ki_hooks_json "$@"' _ "$CORE" "$@" 2>"$ERR"); rc=$?
  return 0
}
elapsed_le() {  # elapsed_le <label> <start epoch> <max s>
  local e=$(( $(date +%s) - $2 ))
  if (( e <= $3 )); then ok; else out="took ${e}s"; bad "$1 (within $3 s)"; fi
}

# ======================================================================================================================
# R11, R21: the key, empty by default; with it empty nothing is installed, sent or logged
# ======================================================================================================================
run env KIT_ADAPTER="$WS_A" "$KI" get NOTIFY_ACTIONS
code "R11: kit-info get NOTIFY_ACTIONS on the workspace mock exits 0" 0
eq "R11: NOTIFY_ACTIONS is empty by default (the workspace mock leaves it unset)" "$out" ""
run env KIT_ADAPTER="$WEB_OFF" "$KI" get NOTIFY_ACTIONS
code "R11: kit-info get NOTIFY_ACTIONS on the web mock without the line exits 0" 0
eq "R11: and is empty" "$out" ""
run env KIT_ADAPTER="$WEB_A" "$KI" get NOTIFY_ACTIONS
code "R21: kit-info get NOTIFY_ACTIONS on the web mock exits 0" 0
eq "R21: the web mock sets NOTIFY_ACTIONS=on" "$out" "on"
run "$BASH" -c '. "$1/lib/adapter.sh"; for e in "${KA_KEYS[@]}"; do [[ $e == NOTIFY_ACTIONS\|* ]] && printf "%s\n" "$e"; done; true' _ "$CORE"
has "R21: lib/adapter.sh's KA_KEYS has NOTIFY_ACTIONS, one value, empty default, described" '^NOTIFY_ACTIONS\|s\|\|.+'
eq "R21: and only once" "$(grep -c '^NOTIFY_ACTIONS|' <<<"$out")" 1

hj "$WS_A" "$CORE" "$CORE/tests/mocks/workspace" "$IH"
code "R11: ki_hooks_json on the workspace mock exits 0" 0
J=$out
jt "R11: the workspace mock (key unset) skips action-notify, missing NOTIFY_ACTIONS" \
  '[.skipped[] | select(.id == "action-notify")] == [{id: "action-notify", missing: ["NOTIFY_ACTIONS"]}]'
jt "R11: and registers no Notification hook" '.hooks | has("Notification") | not'
hj "$WEB_OFF" "$CORE" "$WORK/kits/web-off" "$IH" "$WORK/kits/web-off/kit/hooks.json"
code "R11: ki_hooks_json on the web mock without the line exits 0" 0
J=$out
jt "R11: the web mock without the line skips exactly action-notify, missing NOTIFY_ACTIONS" \
  '.skipped == [{id: "action-notify", missing: ["NOTIFY_ACTIONS"]}]'
jt "R11: and registers no Notification hook" '.hooks | has("Notification") | not'
hj "$WEB_ON" "$CORE" "$WORK/kits/web-on" "$IH" "$WORK/kits/web-on/kit/hooks.json"
J=$out
jt "R11 neighbour: the same copy with NOTIFY_ACTIONS=on skips nothing and registers a Notification hook" \
  '.skipped == [] and (.hooks.Notification | length) == 1'

U="$WORK/unset"; new_git "$U"
mkdir -p "$U/.agent"; printf 'tg-unset\n' > "$U/.agent/notify-tag"
ev "$WORK/ev-perm.json" permission_prompt
fresh "$U"; KIT_ADAPTER=$WEB_OFF hk "$U" "$WORK/ev-perm.json"
quiet "R11: key unset, permission_prompt"
sent_none "R11: key unset, the hook"; no_log "R11: key unset, the hook" "$U"
fresh "$U"; KIT_ADAPTER=$WEB_OFF kna "$U" approval
eq "R11: key unset, kn_action prints nothing" "$out" ""
sent_none "R11: key unset, kn_action approval"; no_log "R11: key unset, kn_action" "$U"
fresh "$U"; KIT_ADAPTER=$WS_A kna "$U" input
sent_none "R11: the workspace mock (key unset), kn_action input"; no_log "R11: the workspace mock, kn_action" "$U"
fresh "$U"; KIT_ADAPTER=$WEB_ON kna "$U" approval
sent_is "R11 neighbour: key set, kn_action approval sends" "$(want 'Approval needed [tg-unset]' tg-unset approval high)"
log_is "R11 neighbour: key set" "$U" 1 approval sent
# No notifier: the workspace mock names none, and HAWTHORNE_NOTIFY is unset; or HAWTHORNE_NOTIFY names a missing file.
fresh "$U"; env -u HAWTHORNE_NOTIFY KIT_ADAPTER="$WS_ON" "$BASH" -c 'cd "$2" && . "$1/lib/adapter.sh" && . "$1/lib/notify.sh" && kn_action approval' _ "$CORE" "$U" >/dev/null 2>&1
sent_none "R11: key set, no notifier resolves"; no_log "R11: no notifier resolves" "$U"
fresh "$U"; HAWTHORNE_NOTIFY="$WORK/stub/missing" kna "$U" approval
sent_none "R11: HAWTHORNE_NOTIFY names a missing file"; no_log "R11: HAWTHORNE_NOTIFY missing" "$U"
fresh "$U"; env -u HAWTHORNE_NOTIFY KIT_ADAPTER="$WEB_ON" "$BASH" -c 'cd "$2" && . "$1/lib/adapter.sh" && . "$1/lib/notify.sh" && kn_action approval' _ "$CORE" "$U" >/dev/null 2>&1
raw=$(cat "$SENT_PATH" 2>/dev/null); out="sent through PATH: [$raw]"
eq "R12 neighbour: HAWTHORNE_NOTIFY unset, the web mock's NOTIFY_CMD on PATH gets the line" "$(jq -cS . <<<"$raw" 2>/dev/null)" "$(want 'Approval needed [tg-unset]' tg-unset approval high)"
log_is "R12: sent through NOTIFY_CMD" "$U" 1 approval sent

# ======================================================================================================================
# R12: the action line; the heartbeat's line unchanged
# ======================================================================================================================
A="$WORK/act"; new_git "$A"; mkdir -p "$A/.agent"; printf 'mytag\n' > "$A/.agent/notify-tag"
fresh "$A"; kna "$A" approval
eq "R12: kn_action prints nothing" "$out" ""
sent_is "R12: approval" "$(want 'Approval needed [mytag]' mytag approval high)"
raw=$(cat "$SENT" 2>/dev/null); out=$raw
eq "R12: the line has exactly message, cwd, kind and priority" "$(jq -c keys <<<"$raw" 2>/dev/null)" '["cwd","kind","message","priority"]'
fresh "$A"; kna "$A" input
sent_is "R12: input" "$(want 'Input needed [mytag]' mytag input high)"
fresh "$A"; kna "$A" signin
sent_is "R12: signin" "$(want 'Sign-in needed [mytag]' mytag signin high)"
fresh "$A"; kna "$A" halftime 3 10 1
sent_is "R12: halftime, priority min, counts filled in" "$(want 'Hawthorne halftime [mytag]: 3/10 done, 1 parked' mytag halftime min)"
fresh "$A"; kna "$A" halftime 999999 999999 0
sent_is "R12: halftime with six-digit counts" "$(want 'Hawthorne halftime [mytag]: 999999/999999 done, 0 parked' mytag halftime min)"
fresh "$A"; kna "$A" halftime 0 0 0
sent_is "R12: halftime with zero counts" "$(want 'Hawthorne halftime [mytag]: 0/0 done, 0 parked' mytag halftime min)"
# Refusals: another kind, or a count that isn't 1 to 6 digits. Each sends nothing, logs nothing, returns 2.
for k in idle heartbeat APPROVAL Approval '' 'approval ' stop; do
  fresh "$A"; kna "$A" "$k"
  code "R12: kn_action refuses kind [$k] with 2" 2
  sent_none "R12: kind [$k]"; no_log "R12: kind [$k]" "$A"
done
for c in '1234567|2|0' '-1|2|0' '1|2|1+1' ' 1|2|0' '1|2|' '1|0x10|0' '1|2|0 ' $'1|2|0\n1' 'a[$(touch '"$WORK"'/pwned-count)]|2|0'; do
  IFS='|' read -r -d '' c1 c2 c3 < <(printf '%s' "$c")
  fresh "$A"; kna "$A" halftime "$c1" "$c2" "$c3"
  code "R12: halftime refuses counts [$c] with 2" 2
  sent_none "R12: halftime [$c]"; no_log "R12: halftime [$c]" "$A"
done
fresh "$A"; kna "$A" halftime 1 2
code "R12: halftime with two counts returns 2" 2
sent_none "R12: halftime with two counts"
if [[ -e "$WORK/pwned-count" ]]; then out=""; bad "B-180: a count never reaches arithmetic or a command substitution"; else ok; fi
# The heartbeat's line, byte for byte as in 0.8.3 (R12).
reset_sent
run "$BASH" -c '. "$1/lib/adapter.sh"; . "$1/lib/notify.sh"; kn_resolve || exit 9; kn_send "hawthorne: 1/2 tasks done, 0 parked, running" 5' _ "$CORE"
code "R12: the heartbeat's kn_send still sends" 0
raw=$(cat "$SENT" 2>/dev/null); out=$raw
eq "R12: the heartbeat's line is unchanged, byte for byte" "$raw" '{"message":"hawthorne: 1/2 tasks done, 0 parked, running","cwd":"/hawthorne"}'
eq "R12: the heartbeat's line keeps exactly message and cwd" "$(jq -c keys <<<"$raw" 2>/dev/null)" '["cwd","message"]'

# ======================================================================================================================
# R14: the tag
# ======================================================================================================================
T="$WORK/tag-a"; new_git "$T"; mkdir -p "$T/sub/deeper"
git -C "$T" worktree add -q "$WORK/tag-a-wt" -b wt-a 2>/dev/null
tag_of "$T"; w=$out
code "R14: kn_tag exits 0" 0
out=$w; has "R14: with no tag file, the tag is a word from the list" '^[a-z]{3,8}$'
tag_of "$T/sub/deeper"; eq "R14: the same word from a subdirectory" "$out" "$w"
tag_of "$WORK/tag-a-wt"; eq "R14: the same word from a linked worktree" "$out" "$w"
mkdir -p "$WORK/tag-a-wt/.agent"; printf 'wt-only\n' > "$WORK/tag-a-wt/.agent/notify-tag"
tag_of "$WORK/tag-a-wt"; eq "R14: a worktree's own .agent/notify-tag isn't read: the main checkout's is" "$out" "$w"
mkdir -p "$T/.agent"
tagcase() {  # tagcase <label> <file content, printf'd as is> <expected: a literal, or - for the fallback word>
  local e=$3; [[ $e == - ]] && e=$w
  printf '%s' "$2" > "$T/.agent/notify-tag"
  tag_of "$T"; eq "R14: $1" "$out" "$e"
}
tagcase "a good tag file is used" $'good-tag-1\n' good-tag-1
tag_of "$T/sub/deeper"; eq "R14: a good tag from a subdirectory" "$out" good-tag-1
tag_of "$WORK/tag-a-wt"; eq "R14: a good tag from a linked worktree (the main checkout's file)" "$out" good-tag-1
tagcase "a tag with no trailing newline is used" 'nonl' nonl
tagcase "12 characters are used" $'abcdefghij-1\n' abcdefghij-1
tagcase "13 characters are not" $'abcdefghij-12\n' -
tagcase "UPPER is not" $'UPPER\n' -
tagcase "Mixed case is not" $'Otter\n' -
tagcase "an underscore is not" $'tag_x\n' -
tagcase "a space is not" $'my tag\n' -
tagcase "an empty file is not" '' -
tagcase "an empty first line is not" $'\nsecond\n' -
tagcase "a bad first line with a good second line: the second isn't used" $'Bad Tag\nsecond\n' -
tagcase "a good first line with a second line: the first is used" $'first-ok\nother\n' first-ok
tagcase "a command substitution is not" '$(touch '"$WORK"'/pwned-tag)' -
if [[ -e "$WORK/pwned-tag" ]]; then out=""; bad "R14: the tag file is never run"; else ok; fi
rm -f "$T/.agent/notify-tag"
# Two repos get different words, most of the time: try paths until two differ.
mkdir -p "$WORK/diff"; t1=""; t2=""; tries=0
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  git init -q "$WORK/diff/repo-$i"; tag_of "$WORK/diff/repo-$i"; tries=$i
  if [[ ! $out =~ ^[a-z]{3,8}$ ]]; then out="repo-$i: [$out]"; bad "R14: every fallback is a word ([a-z]{3,8})"; break; fi
  if [[ -z $t1 ]]; then t1=$out; elif [[ $out != "$t1" ]]; then t2=$out; break; fi
done
out="first: [$t1], tries: $tries"
if [[ -n $t2 ]]; then ok; else bad "R14: the fallback depends on the repo's path: two repos get different words"; fi
# Outside a repo, the working directory's physical path.
NR="$WORK/norepo"; mkdir -p "$NR"; ln -s "$NR" "$WORK/norepo-link"
tag_of "$NR"; nw=$out
code "R14: kn_tag outside a repo exits 0" 0
out=$nw; has "R14: outside a repo, the tag is a word" '^[a-z]{3,8}$'
tag_of "$WORK/norepo-link"; eq "R14: outside a repo, the word comes from the physical path (pwd -P)" "$out" "$nw"
mkdir -p "$NR/.agent"; printf 'here-1\n' > "$NR/.agent/notify-tag"
tag_of "$NR"; eq "R14: outside a repo, the directory's own tag file is used" "$out" here-1
fresh "$NR"; kna "$NR" signin
sent_is "R14: outside a repo, kn_action sends with that tag" "$(want 'Sign-in needed [here-1]' here-1 signin high)"
log_is "R15: outside a repo, the log is in the directory" "$NR" 1 signin sent

# ======================================================================================================================
# R15: dedupe and the log
# ======================================================================================================================
D="$WORK/dd"; new_git "$D"; mkdir -p "$D/.agent"; printf 'dd\n' > "$D/.agent/notify-tag"
git -C "$D" worktree add -q "$WORK/dd-wt" -b wt-d 2>/dev/null
fresh "$D"; kna "$D" approval
sent_is "R15: the first approval is sent" "$(want 'Approval needed [dd]' dd approval high)"
log_is "R15: the first approval" "$D" 1 approval sent
reset_sent; kna "$D" approval
sent_none "R15: a second approval within 30 minutes"
log_is "R15: the second approval" "$D" 2 approval dropped
reset_sent; kna "$WORK/dd-wt" approval
sent_none "R15: an approval from a linked worktree of the same repo, within 30 minutes"
log_is "R15: the worktree's approval is logged in the main checkout" "$D" 3 approval dropped
if [[ -e "$WORK/dd-wt/.agent/notify" ]]; then out=""; bad "R15: the worktree gets no log of its own"; else ok; fi
reset_sent; kna "$D" input
sent_is "R15: another kind isn't deduped" "$(want 'Input needed [dd]' dd input high)"
log_is "R15: input after approval" "$D" 4 input sent
reset_sent; kna "$D" halftime 1 4 0
sent_is "R15: halftime isn't deduped against the others" "$(want 'Hawthorne halftime [dd]: 1/4 done, 0 parked' dd halftime min)"
log_is "R15: halftime" "$D" 5 halftime sent
LOG="$D/.agent/notify/log"
seedlog() { mkdir -p "$D/.agent/notify"; printf '%s\n' "$@" > "$LOG"; reset_sent; }
TAB=$'\t'
seedlog "$(stamp 31)${TAB}approval${TAB}sent"; kna "$D" approval
sent_is "R15: an approval sent 31 minutes ago doesn't hold the next" "$(want 'Approval needed [dd]' dd approval high)"
log_is "R15: after a 31-minute-old send" "$D" 2 approval sent
seedlog "$(stamp 29)${TAB}approval${TAB}sent"; kna "$D" approval
sent_none "R15: an approval sent 29 minutes ago holds the next"
log_is "R15: after a 29-minute-old send" "$D" 2 approval dropped
seedlog "$(stamp 40)${TAB}approval${TAB}sent" "$(stamp 5)${TAB}approval${TAB}dropped"; kna "$D" approval
sent_is "R15: a recent drop isn't a send: the newest sent line is 40 minutes old" "$(want 'Approval needed [dd]' dd approval high)"
log_is "R15: after an old send and a recent drop" "$D" 3 approval sent
seedlog "$(stamp 5)${TAB}approval${TAB}failed"; kna "$D" approval
sent_is "R15: a recent failure isn't a send" "$(want 'Approval needed [dd]' dd approval high)"
log_is "R15: after a recent failure" "$D" 2 approval sent
seedlog "$(stamp 5)${TAB}input${TAB}sent"; kna "$D" approval
sent_is "R15: a recent send of another kind doesn't hold this one" "$(want 'Approval needed [dd]' dd approval high)"
seedlog "$(stamp 5)${TAB}halftime${TAB}sent"; kna "$D" halftime 2 4 1
sent_none "R15: halftime is deduped like the others"
log_is "R15: a second halftime" "$D" 2 halftime dropped
seedlog "a[\$(touch $WORK/pwned-log)]${TAB}approval${TAB}sent" "$(stamp 2)x${TAB}approval${TAB}sent" "1${TAB}approval${TAB}sent"
kna "$D" approval
if [[ -e "$WORK/pwned-log" ]]; then out=""; bad "B-180: no log text reaches arithmetic or a command substitution"; else ok; fi
eq "R15: a garbled log doesn't break kn_action (it still logs one line)" "$(nlines "$LOG")" 4
# A notifier that fails: logged failed, and not counted as a send.
seedlog; : > "$LOG"
HAWTHORNE_NOTIFY="$WORK/stub/exit3" kna "$D" approval
log_is "R15: a notifier that exits 3" "$D" 1 approval failed
HAWTHORNE_NOTIFY="$WORK/stub/exit3" kna "$D" approval
eq "R15: after a failure, the next approval is tried again" "$(nlines "$SENT")" 2
log_is "R15: the retry" "$D" 2 approval failed
t0=$(date +%s); HW_NOTIFY_SECS=1 HAWTHORNE_NOTIFY="$WORK/stub/sleep" kna "$D" input
elapsed_le "R15: a notifier that hangs is cut off at HW_NOTIFY_SECS (1 s, plus the 2 s kill)" "$t0" 8
log_is "R15: a notifier that hangs" "$D" 3 input failed
# A read-only .agent/notify/ (or .agent/) still sends (design.md, Failure modes).
fresh "$D"; mkdir -p "$D/.agent/notify"; chmod 555 "$D/.agent/notify"
if touch "$D/.agent/notify/probe" 2>/dev/null; then rm -f "$D/.agent/notify/probe"; out=""; bad "precondition: .agent/notify/ is read-only"; else ok; fi
kna "$D" approval
sent_is "R15: a read-only .agent/notify/ still sends" "$(want 'Approval needed [dd]' dd approval high)"
chmod 755 "$D/.agent/notify"
fresh "$D"; chmod 555 "$D/.agent"
kna "$D" signin
sent_is "R15: a read-only .agent/ still sends" "$(want 'Sign-in needed [dd]' dd signin high)"
chmod 755 "$D/.agent"

# ======================================================================================================================
# R16, R17: the hook
# ======================================================================================================================
H="$WORK/hk"; new_git "$H"; mkdir -p "$H/.agent" "$H/src/app"; printf 'hk\n' > "$H/.agent/notify-tag"
for pair in 'permission_prompt|Approval needed [hk]|approval' 'elicitation_dialog|Input needed [hk]|input' \
            'agent_needs_input|Input needed [hk]|input' 'auth_storage_failure|Sign-in needed [hk]|signin'; do
  IFS='|' read -r ty msg kind <<<"$pair"
  ev "$WORK/ev.json" "$ty"; fresh "$H"; hk "$H" "$WORK/ev.json"
  quiet "R17: $ty"
  sent_is "R16: $ty sends \"$msg\"" "$(want "$msg" hk "$kind" high)"
  log_is "R16: $ty" "$H" 1 "$kind" sent
done
ev "$WORK/ev.json" permission_prompt; fresh "$H"; hk "$H/src/app" "$WORK/ev.json"
quiet "R17: from a subdirectory"
sent_is "R16: from a subdirectory, the main checkout's tag" "$(want 'Approval needed [hk]' hk approval high)"
log_is "R16: from a subdirectory, the main checkout's log" "$H" 1 approval sent
# Nothing is sent for any other type, or for input the hook can't read.
nosend() {  # nosend <label> <stdin file>
  fresh "$H"; hk "$H" "$2"
  quiet "R17: $1"; sent_none "R16: $1"; no_log "R16: $1" "$H"
}
for ty in idle_prompt permission_prompt_v2 Permission_prompt PERMISSION_PROMPT 'permission_prompt ' '' approval; do
  ev "$WORK/ev.json" "$ty"; nosend "notification_type [$ty]" "$WORK/ev.json"
done
printf '{"message":"Claude needs your permission","hook_event_name":"Notification"}\n' > "$WORK/ev.json"
nosend "no notification_type" "$WORK/ev.json"
printf '{"notification_type":null}\n' > "$WORK/ev.json"; nosend "notification_type null" "$WORK/ev.json"
printf '{"notification_type":7}\n' > "$WORK/ev.json"; nosend "notification_type a number" "$WORK/ev.json"
printf '{"notification_type":["permission_prompt"]}\n' > "$WORK/ev.json"; nosend "notification_type an array" "$WORK/ev.json"
printf '{"notification_type":{"permission_prompt":1}}\n' > "$WORK/ev.json"; nosend "notification_type an object" "$WORK/ev.json"
printf '["permission_prompt"]\n' > "$WORK/ev.json"; nosend "an array, not an object" "$WORK/ev.json"
printf '{"notification_type":"permission_prompt"\n' > "$WORK/ev.json"; nosend "invalid JSON (unclosed)" "$WORK/ev.json"
printf 'permission_prompt\n' > "$WORK/ev.json"; nosend "plain text" "$WORK/ev.json"
: > "$WORK/ev.json"; nosend "empty stdin" "$WORK/ev.json"
# The size cap: exactly 65536 bytes of a valid event is read; one byte more, or 70 KB, isn't.
bigev() {  # bigev <file> <bytes>: a permission_prompt event of exactly that size, with no trailing newline
  local base='{"notification_type":"permission_prompt","message":""}'
  { printf '{"notification_type":"permission_prompt","message":"'; head -c "$(( $2 - ${#base} ))" /dev/zero | tr '\0' a; printf '"}'; } > "$1"
}
bigev "$WORK/ev-64k.json" 65536; bigev "$WORK/ev-64k1.json" 65537; bigev "$WORK/ev-70k.json" 71680
eq "precondition: the 64 KiB event is 65536 bytes" "$(wc -c < "$WORK/ev-64k.json" | tr -d ' ')" 65536
eq "precondition: the next is 65537 bytes" "$(wc -c < "$WORK/ev-64k1.json" | tr -d ' ')" 65537
fresh "$H"; hk "$H" "$WORK/ev-64k.json"
quiet "R17: a 65536-byte event"
sent_is "R16 neighbour: a valid event of exactly 65536 bytes is read" "$(want 'Approval needed [hk]' hk approval high)"
nosend "65537 bytes of stdin" "$WORK/ev-64k1.json"
nosend "70 KB of stdin" "$WORK/ev-70k.json"
# R17: a failing or hanging notifier, and a hook whose libraries are missing.
ev "$WORK/ev.json" permission_prompt
fresh "$H"; HAWTHORNE_NOTIFY="$WORK/stub/exit3" hk "$H" "$WORK/ev.json"
quiet "R17: a notifier that exits 3"
log_is "R17: a notifier that exits 3" "$H" 1 approval failed
fresh "$H"; t0=$(date +%s); HW_NOTIFY_SECS=2 HAWTHORNE_NOTIFY="$WORK/stub/sleep" hk "$H" "$WORK/ev.json"
quiet "R17: a notifier that hangs, HW_NOTIFY_SECS=2"
elapsed_le "R17: the hook honours an HW_NOTIFY_SECS under 20" "$t0" 10
log_is "R17: a notifier that hangs, HW_NOTIFY_SECS=2" "$H" 1 approval failed
fresh "$H"; t0=$(date +%s); HW_NOTIFY_SECS=60 HAWTHORNE_NOTIFY="$WORK/stub/sleep" hk "$H" "$WORK/ev.json"
quiet "R17: a notifier that hangs, HW_NOTIFY_SECS=60"
elapsed_le "R17: the hook caps the send at 20 s whatever HW_NOTIFY_SECS says, inside the registry's 30" "$t0" 25
log_is "R17: a notifier that hangs, HW_NOTIFY_SECS=60" "$H" 1 approval failed
mkdir -p "$WORK/lonely/hooks"; cp -p "$HOOK" "$WORK/lonely/hooks/kit-notify.sh" 2>/dev/null
fresh "$H"; out=$(cd "$H" && "$WORK/lonely/hooks/kit-notify.sh" < "$WORK/ev.json" 2>"$ERR"); rc=$?
quiet "R17: a hook whose lib/ is missing (a source failure)"
sent_none "R17: a hook whose lib/ is missing"

# ======================================================================================================================
# R18: the registry entry, and what the installer writes for it
# ======================================================================================================================
J=$(cat "$REG")
jt "R18: action-notify is exactly design.md's entry, with no onFailure key" \
  '[.hooks[] | select(.id == "action-notify")]
   == [{id: "action-notify", event: "Notification", matcher: "permission_prompt|elicitation_dialog|agent_needs_input|auth_storage_failure",
        script: "hooks/kit-notify.sh", timeout: 30, needs: ["NOTIFY_ACTIONS"]}]'
jt "R18: it sits just before record-verify, which stays last" \
  '[.hooks[].id] | index("action-notify") as $a | $a != null and .[$a + 1] == "record-verify" and .[-1] == "record-verify"'
if [[ -f $HOOK && -x $HOOK ]]; then ok; else out=""; bad "R18: hooks/kit-notify.sh is an executable file"; fi
hj "$WEB_A" "$CORE" "$CORE/tests/mocks/web" "$IH" "$CORE/tests/mocks/web/kit/hooks.json"
code "R18: ki_hooks_json on the web mock exits 0" 0
J=$out
jt "R18: the web mock sets the key, so nothing is skipped" '.skipped == []'
jt "R18: installed on the web mock: one Notification group, the matcher, the core's path, timeout 30, no onFailure" \
  ".hooks.Notification == [{matcher: \"$MATCHER\", hooks: [{type: \"command\", command: (\$ih + \"/core/hooks/kit-notify.sh\"), timeout: 30}]}]"

# ======================================================================================================================
# R21: the docs
# ======================================================================================================================
SECTION=$(awk '/^### Notifier[[:space:]]*$/ { p = 1; print; next } p && /^##/ { exit } p' "$CORE/ADAPTER.md")
out=$SECTION
has "R21: ADAPTER.md's Notifier section names NOTIFY_ACTIONS" 'NOTIFY_ACTIONS'
has "R21: and the action line's priority field" 'priority'
has "R21: and its kind field" '\bkind\b'
if grep -qF -- 'The core sends counts and a state, never a repo name or task text.' <<<"$SECTION"; then ok
else bad "R21: ADAPTER.md keeps the rule, word for word: The core sends counts and a state, never a repo name or task text."; fi
NEWKEYS=$(awk '/^## New adapter keys[[:space:]]*$/ { p = 1; next } p && /^## / { exit } p' "$CORE/MIGRATION.md")
out=$(grep -F 'NOTIFY_ACTIONS' <<<"$NEWKEYS")
has "R21: MIGRATION.md's New adapter keys has a NOTIFY_ACTIONS row, default (none), layer kit" '^\| `NOTIFY_ACTIONS`[^|]*\| \(none\) \| kit \|'
eq "R21: one row" "$(grep -c '^| `NOTIFY_ACTIONS' <<<"$NEWKEYS")" 1

# ======================================================================================================================
# R13 [PROPERTY]: nothing from the repo, its branch, its specs or the event reaches the notifier; only the fixed texts
# ======================================================================================================================
SEED=9013; N=120
RANDOM=$SEED
printf '# R13 [PROPERTY] seed %s, %s cases\n' "$SEED" "$N"
_tn_types=(permission_prompt elicitation_dialog agent_needs_input auth_storage_failure idle_prompt)
_tn_kinds=(approval input signin halftime)
mkdir -p "$WORK/prop"; ran=0 sends=0 pbad=0 pfirst=""
for (( i = 1; i <= N; i++ )); do
  m=$(printf 'xq%04x%04x' "$RANDOM" "$RANDOM")
  if (( RANDOM % 2 )); then d="$WORK/prop/c$i $m"; else d="$WORK/prop/c$i-$m"; fi
  mkdir -p "$d/docs/specs/spec-$m"; git init -q -b "b-$m" "$d"
  printf '# plan\n\n### T-%s: the %s task\n' "$m" "$m" > "$d/docs/specs/spec-$m/plan.md"
  mkdir -p "$d/.agent"
  case $(( RANDOM % 6 )) in
    0) ;;
    1) printf 'ok-tag\n' > "$d/.agent/notify-tag" ;;
    2) printf 'X%s\n' "$m" > "$d/.agent/notify-tag" ;;
    3) printf 'tag-%s\n' "$m" > "$d/.agent/notify-tag" ;;
    4) printf 'Bad\n%s\n' "$m" > "$d/.agent/notify-tag" ;;
    5) printf '%s!\n' "$m" > "$d/.agent/notify-tag" ;;
  esac
  tag_of "$d"; tag=$out
  reset_sent; pw="" hwhy=""
  if (( RANDOM % 2 )); then
    ty=${_tn_types[RANDOM % 5]}
    jq -cn --arg t "$ty" --arg mk "$m" '{session_id: ("s-" + $mk), transcript_path: ("/home/u/.claude/projects/" + $mk + "/t.jsonl"),
      cwd: ("/work/" + $mk), hook_event_name: "Notification", message: ("Claude needs your permission for " + $mk + " \" $(x) `y`"),
      title: $mk, notification_type: $t, ("k_" + $mk): $mk}' > "$WORK/prop-ev.json"
    hk "$d" "$WORK/prop-ev.json"
    [[ $rc == 0 && -z $out ]] || hwhy="the hook exited $rc, stdout [$out]"
    case $ty in
      permission_prompt) pw=$(want "Approval needed [$tag]" "$tag" approval high) ;;
      elicitation_dialog|agent_needs_input) pw=$(want "Input needed [$tag]" "$tag" input high) ;;
      auth_storage_failure) pw=$(want "Sign-in needed [$tag]" "$tag" signin high) ;;
    esac
    what="hook $ty"
  else
    k=${_tn_kinds[RANDOM % 4]}
    if [[ $k == halftime ]]; then
      c1=$(( RANDOM % 1000 )) c2=$(( RANDOM * 30 % 1000000 )) c3=$(( RANDOM % 50 ))
      kna "$d" halftime "$c1" "$c2" "$c3"
      pw=$(want "Hawthorne halftime [$tag]: $c1/$c2 done, $c3 parked" "$tag" halftime min)
    else
      kna "$d" "$k"
      case $k in
        approval) pw=$(want "Approval needed [$tag]" "$tag" approval high) ;;
        input) pw=$(want "Input needed [$tag]" "$tag" input high) ;;
        signin) pw=$(want "Sign-in needed [$tag]" "$tag" signin high) ;;
      esac
    fi
    what="kn_action $k"
  fi
  ran=$((ran + 1))
  raw=$(cat "$SENT" "$SENT_PATH" 2>/dev/null)
  got=$(jq -cS . <<<"$raw" 2>/dev/null)
  [[ -n $raw ]] && sends=$((sends + 1))
  why=$hwhy
  if [[ -n $why ]]; then :
  elif [[ ! $tag =~ ^[a-z0-9-]{1,12}$ ]]; then why="tag [$tag] isn't a tag"
  elif [[ $raw == *"$m"* ]]; then why="the marker $m reached the notifier: [$raw]"
  elif [[ $got != "$pw" ]]; then why="sent [$raw], wanted [$pw]"
  fi
  if [[ -n $why ]]; then pbad=$((pbad + 1)); pfirst=${pfirst:-"case $i ($what, marker $m, dir [$d]): $why"}; fi
done
out="first failure: ${pfirst:-none}"
eq "R13 [PROPERTY]: every case sends only a fixed text with the tag and counts, and never the marker ($pbad of $ran failed)" "$pbad" 0
if (( ran >= 100 )); then ok; else out="ran $ran"; bad "R13 [PROPERTY]: at least 100 cases ran"; fi
if (( sends >= 80 )); then ok; else out="sends: $sends of $ran"; bad "R13 [PROPERTY]: at least 80 cases sent something (the property isn't vacuous)"; fi

finish
