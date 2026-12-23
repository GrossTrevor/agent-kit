#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub bodies
# core-0-9-0-notify S6 review r1 (F1, F3, F4): the Notification hook (hooks/kit-notify.sh over lib/notify.sh).
# - F1: a symlinked <main>/.agent, <main>/.agent/notify, <main>/.agent/notify/log or <main>/.agent/notify-tag counts as
#   absent. Nothing outside the repo is written or read through it, the tag falls back to the word picked by the path,
#   and the push still goes out. A plain directory still logs and dedupes.
# - F3: HW_NOTIFY_SECS is capped at 20 without bash arithmetic: 2^64 + 20 and other oversize values reach `timeout` as
#   20, so a hanging notifier ends within the registry's 30 s. In-range values (1 to 20) pass as they are.
# - F4: the 30-minute dedupe looks at the kind's own `sent` lines in the whole log: 600 lines of other kinds after a
#   `sent` don't hide it, and a `sent` 31 minutes ago still doesn't count.
# Red before the fix: every symlink case, the oversize values, the 600-line case. Never a real notification: the
# notifier is a stub in $WORK, no NOTIFY_CMD on PATH. A `timeout` shim records the seconds it is given. Synthetic data only.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW NOTIFY_ACTIONS HW_NOTIFY_SECS
WORK=$(cd "$WORK" && pwd -P) || exit 2
HOOK="$CORE/hooks/kit-notify.sh"
mkdir -p "$WORK/kit" "$WORK/stub" "$WORK/shim"
cp "$CORE/tests/mocks/web/kit/adapter.conf" "$WORK/kit/adapter.conf"
grep -v '^[[:space:]]*NOTIFY_ACTIONS=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$WORK/kit/adapter.conf"
printf '\nNOTIFY_ACTIONS=on\n' >> "$WORK/kit/adapter.conf"
printf '#!/usr/bin/env bash\ncat >> %q\nexit 0\n' "$WORK/sent" > "$WORK/stub/ok"
printf '#!/usr/bin/env bash\ntrap "" TERM\nsleep 60\n' > "$WORK/stub/hang"
# The shim records the seconds (the argument after -k 2) and runs the real timeout.
REALTIMEOUT=$(command -v timeout)
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$3" >> %q\nexec %q "$@"\n' "$WORK/secs.log" "$REALTIMEOUT" > "$WORK/shim/timeout"
chmod +x "$WORK/stub/ok" "$WORK/stub/hang" "$WORK/shim/timeout"
export KIT_ADAPTER="$WORK/kit/adapter.conf" HAWTHORNE_NOTIFY="$WORK/stub/ok"
export PATH="$WORK/shim:$PATH"
export GIT_CEILING_DIRECTORIES="$WORK"

ev() { printf '{"hook_event_name":"Notification","message":"m","notification_type":"%s"}' "$1"; }
fire() {  # fire <dir> <notification_type>: the hook, run in <dir>, with the stub notifier; $out is what was sent
  : > "$WORK/sent"
  ( cd "$1" && ev "$2" | "$HOOK" ) >/dev/null 2>&1; rc=$?
  out=$(cat "$WORK/sent")
}
newrepo() { rm -rf "${WORK:?}/$1"; mkdir -p "$WORK/$1"; git init -q "$WORK/$1"; }
stamp() { date -u -d "$1 ago" +%Y-%m-%dT%H:%M:%SZ; }

# ---- F1 ---------------------------------------------------------------------------------------------------------------
L="F1"
printf 'pin-4417xq\nrest of a private file\n' > "$WORK/private"

# A plain directory: logs, and dedupes the second prompt.
newrepo plain
fire "$WORK/plain" permission_prompt; has "$L: a plain .agent: the push goes out" '"message":"Approval needed \['
eq "$L: and is logged as sent" "$(sed -n 's/^[^\t]*\t//p' "$WORK/plain/.agent/notify/log" 2>/dev/null)" "$(printf 'approval\tsent')"
fire "$WORK/plain" permission_prompt; eq "$L: the second prompt inside 30 minutes is dropped" "$out" ""
eq "$L: and logged as dropped" "$(tail -n 1 "$WORK/plain/.agent/notify/log" | cut -f2-)" "$(printf 'approval\tdropped')"
printf 'my-nick\n' > "$WORK/plain/.agent/notify-tag"
fire "$WORK/plain" elicitation_dialog; has "$L: a plain notify-tag is read" 'Input needed \[my-nick\]'

# <main>/.agent is a symlink to a directory outside the repo that holds a notify-tag.
newrepo s-agent; mkdir -p "$WORK/outA"; printf 'pin-4417xq\n' > "$WORK/outA/notify-tag"
ln -s "$WORK/outA" "$WORK/s-agent/.agent"
fire "$WORK/s-agent" permission_prompt
code "$L: .agent a symlink: the hook exits 0" 0
has "$L: .agent a symlink: the push still goes out" '"message":"Approval needed \[[a-z]+\]"'
hasnt "$L: .agent a symlink: nothing of the outside tag file is sent" 'pin-4417xq'
eq "$L: .agent a symlink: nothing is written outside" "$(find "$WORK/outA" -mindepth 1 | sort | sed "s|$WORK/||" | paste -sd' ')" "outA/notify-tag"
fire "$WORK/s-agent" permission_prompt; has "$L: .agent a symlink: no dedupe either, so the second prompt goes out" 'Approval needed'

# <main>/.agent/notify is a symlink to a directory outside the repo.
newrepo s-notify; mkdir -p "$WORK/s-notify/.agent" "$WORK/outN"
ln -s "$WORK/outN" "$WORK/s-notify/.agent/notify"
fire "$WORK/s-notify" permission_prompt
has "$L: .agent/notify a symlink: the push still goes out" '"message":"Approval needed \[[a-z]+\]"'
eq "$L: .agent/notify a symlink: nothing is written outside" "$(find "$WORK/outN" -mindepth 1 | wc -l)" 0

# <main>/.agent/notify/log is a symlink to a file outside the repo (the report's ~/.gitconfig case).
newrepo s-log; mkdir -p "$WORK/s-log/.agent/notify"
printf '[user]\n\tname = Someone\n' > "$WORK/outfile"; cp "$WORK/outfile" "$WORK/outfile.orig"
ln -s "$WORK/outfile" "$WORK/s-log/.agent/notify/log"
fire "$WORK/s-log" permission_prompt
has "$L: log a symlink: the push still goes out" '"message":"Approval needed \[[a-z]+\]"'
eq "$L: log a symlink: the outside file is untouched" "$(cmp "$WORK/outfile" "$WORK/outfile.orig" && echo same)" same
# A symlinked log holding a recent `sent` line is not read for the dedupe either.
printf '%s\tapproval\tsent\n' "$(stamp '2 minutes')" > "$WORK/outfile"
fire "$WORK/s-log" permission_prompt; has "$L: log a symlink: its recent sent line is not read" 'Approval needed'

# <main>/.agent/notify-tag is a symlink to a file outside the repo.
newrepo s-tag; mkdir -p "$WORK/s-tag/.agent"
ln -s "$WORK/private" "$WORK/s-tag/.agent/notify-tag"
fire "$WORK/s-tag" elicitation_dialog
has "$L: tag a symlink: the push still goes out, with the word" '"message":"Input needed \[[a-z]+\]"'
hasnt "$L: tag a symlink: nothing of the outside file is sent" 'pin-4417xq'
eq "$L: tag a symlink: logged" "$(cut -f2- "$WORK/s-tag/.agent/notify/log" 2>/dev/null)" "$(printf 'input\tsent')"

# ---- F3 ---------------------------------------------------------------------------------------------------------------
L="F3"
secs_for() {  # secs_for <HW_NOTIFY_SECS>: the seconds `timeout` was given
  newrepo secs; : > "$WORK/secs.log"
  ( cd "$WORK/secs" && HW_NOTIFY_SECS=$1 && export HW_NOTIFY_SECS && ev permission_prompt | "$HOOK" ) >/dev/null 2>&1
  tr '\n' ' ' < "$WORK/secs.log" | sed 's/ $//'
}
eq "$L: 2^64 + 20 is capped" "$(secs_for 18446744073709551636)" 20
eq "$L: 2^63 + 5 is capped" "$(secs_for 9223372036854775813)" 20
eq "$L: a 30-digit value is capped" "$(secs_for 999999999999999999999999999999)" 20
eq "$L: 25 is capped" "$(secs_for 25)" 20
eq "$L: 21 is capped" "$(secs_for 21)" 20
eq "$L: 0 gives the default" "$(secs_for 0)" 20
eq "$L: text gives the default" "$(secs_for abc)" 20
eq "$L: 20 passes as it is" "$(secs_for 20)" 20
eq "$L: 7 passes as it is" "$(secs_for 7)" 7
eq "$L: 1 passes as it is" "$(secs_for 1)" 1
# A hanging notifier: the hook ends within the registry's 30 s whatever HW_NOTIFY_SECS says.
newrepo hang
t0=$SECONDS
( cd "$WORK/hang" && HAWTHORNE_NOTIFY="$WORK/stub/hang" HW_NOTIFY_SECS=18446744073709551636 && export HAWTHORNE_NOTIFY HW_NOTIFY_SECS && ev permission_prompt | "$HOOK" ) >/dev/null 2>&1
took=$(( SECONDS - t0 ))
if (( took <= 25 )); then ok; else out="took ${took}s"; bad "$L: a hanging notifier with 2^64 + 20 ends within 25 s"; fi
eq "$L: and is logged as failed" "$(tail -n 1 "$WORK/hang/.agent/notify/log" 2>/dev/null | cut -f2-)" "$(printf 'approval\tfailed')"
eq "$L: and leaves no lock behind" "$(find "$WORK/hang/.agent/notify" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | paste -sd' ')" log

# ---- F4 ---------------------------------------------------------------------------------------------------------------
L="F4"
filler() {  # filler <count>: lines of other kinds, now
  local i n; n=$(stamp '1 second'); for (( i = 0; i < $1; i++ )); do printf '%s\tinput\tdropped\n' "$n"; done
}
dedupe_case() {  # dedupe_case <name> <age of the sent line> <filler lines after it>
  newrepo "$1"; mkdir -p "$WORK/$1/.agent/notify"
  { printf '%s\tapproval\tsent\n' "$(stamp "$2")"; filler "$3"; } > "$WORK/$1/.agent/notify/log"
  fire "$WORK/$1" permission_prompt
}
dedupe_case d600 '5 minutes' 600; eq "$L: a sent 5 minutes ago under 600 other lines: dropped" "$out" ""
eq "$L: and logged as dropped" "$(tail -n 1 "$WORK/d600/.agent/notify/log" | cut -f2-)" "$(printf 'approval\tdropped')"
dedupe_case d499 '5 minutes' 499; eq "$L: neighbour, under 499 other lines: dropped" "$out" ""
dedupe_case d31 '31 minutes' 600; has "$L: a sent 31 minutes ago under 600 other lines: sent" 'Approval needed'
dedupe_case d31s '31 minutes' 0; has "$L: neighbour, a sent 31 minutes ago, nothing after: sent" 'Approval needed'
# Another kind's recent sent doesn't dedupe this kind; a failed isn't a sent.
newrepo dk; mkdir -p "$WORK/dk/.agent/notify"
{ printf '%s\tinput\tsent\n' "$(stamp '2 minutes')"; printf '%s\tapproval\tfailed\n' "$(stamp '2 minutes')"; filler 600; } > "$WORK/dk/.agent/notify/log"
fire "$WORK/dk" permission_prompt; has "$L: another kind's sent and this kind's failed don't dedupe" 'Approval needed'
# The newest sent decides: an old one then a recent one.
newrepo dn; mkdir -p "$WORK/dn/.agent/notify"
{ printf '%s\tapproval\tsent\n' "$(stamp '3 hours')"; printf '%s\tapproval\tsent\n' "$(stamp '4 minutes')"; filler 600; } > "$WORK/dn/.agent/notify/log"
fire "$WORK/dn" permission_prompt; eq "$L: an old sent then a recent one under 600 lines: dropped" "$out" ""

cd "$CORE" || exit 2
finish
