#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-0-7-0-status T22 (tasks.md T21; R30, R34; D-7 A; design §12): kit-info notify-test and one notifier lookup.
# Each case runs `kit-info notify-test` in a kit-enabled scratch repo (the web mock, whose NOTIFY_CMD is mock-notify,
# or the workspace mock, which sets none), with a stub notifier that records the stdin it got and prints markers:
# - exit 0 (through $HAWTHORNE_NOTIFY, and through NOTIFY_CMD found on PATH): "sent (exit 0)", exit 0;
# - exit 3: "not sent: exited 3", non-zero;
# - sleeps past the timeout (HW_NOTIFY_SECS=2, as the heartbeat tests set it): "not sent: timed out after 2 s", exit 1
#   (design's failure modes), well before the notifier's own sleep ends;
# - HW_NOTIFY_SECS that isn't a positive integer reads as 20, as a heartbeat reads it: a 3 s notifier is sent;
# - $HAWTHORNE_NOTIFY not found, NOTIFY_CMD not found on PATH, not executable, none set: "not sent: <why>", non-zero,
#   and the notifier never runs; $HAWTHORNE_NOTIFY wins over NOTIFY_CMD, as for a heartbeat; a send works on the
#   workspace mock too.
# - Whenever the notifier ran, it got exactly one line, byte for byte ADAPTER.md's pinned heartbeat shape with zero
#   counts: {"message":"hawthorne: 0/0 tasks done, 0 parked, running","cwd":"/hawthorne"}. Its own stdout and stderr
#   never reach kit-info's output, which holds exactly one result line.
# - The one lookup (design §12): lib/notify.sh's kn_resolve sets KN_PATH or KN_WHY, and KN_KEY, with the same whys,
#   and kn_send <message> <secs> sends the shape and returns the notifier's exit code.
# - kit-info --help lists notify-test and is exactly the header's comment block, and AGENTS.md's kit-info range is
#   that block (R34).
# Synthetic data only. No git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HW_NOTIFY_SECS NOTIFY_CMD
export GIT_CEILING_DIRECTORIES="$WORK"

KI="$CORE/bin/kit-info"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }
PINNED='{"message":"hawthorne: 0/0 tasks done, 0 parked, running","cwd":"/hawthorne"}'
printf '%s\n' "$PINNED" > "$WORK/pinned.line"
NB="$WORK/notifiers"     # notifiers named by $HAWTHORNE_NOTIFY: never on PATH
PB="$WORK/pathbin"       # put on PATH only for the cases where NOTIFY_CMD must resolve
mkdir -p "$NB" "$PB" "$WORK/rec"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# mkrepo <mock>: a kit-enabled scratch repo for that mock; sets KIT_ADAPTER and REPO.
mkrepo() {
  case $1 in
    web) export KIT_ADAPTER="$WEB_A"; REPO="$WORK/web-synth"; [[ -d "$REPO" ]] || { new_git "$REPO"; mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=main\n' > "$REPO/.kit/mock.conf"; } ;;
    workspace) export KIT_ADAPTER="$WS_A"; REPO="$WORK/ws-synth/src/pkg-synth"; [[ -d "$REPO" ]] || { new_git "$REPO"; mkdir -p "$WORK/ws-synth/.wskit"; printf 'BASE_BRANCH=main\n' > "$WORK/ws-synth/.wskit/kit.conf"; } ;;
  esac
}
# mknotifier <file> <name> <body...>: a stub that appends its stdin to rec/<name>.in, counts its calls in
# rec/<name>.calls, prints a marker on stdout and stderr, then runs <body> (its exit).
mknotifier() {
  local f=$1 n=$2; shift 2
  {
    printf '#!/usr/bin/env bash\n'
    printf 'echo call >> %q\n' "$WORK/rec/$n.calls"
    printf 'cat >> %q\n' "$WORK/rec/$n.in"
    printf 'echo NOTIFIER-STDOUT-MARKER-%s\necho NOTIFIER-STDERR-MARKER-%s >&2\n' "$n" "$n"
    printf '%s\n' "$@"
  } > "$f"
  chmod 755 "$f"
}
# nt <label> [VAR=value...]: kit-info notify-test in $REPO, with those variables; sets out, rc, SECS (elapsed).
nt() {
  local l=$1 t0; shift
  t0=$EPOCHSECONDS
  out=$(cd "$REPO" && env "$@" "$KI" notify-test 2>&1); rc=$?
  SECS=$((EPOCHSECONDS - t0))
  if (( SHOW )); then printf '\n$ (%s) %s kit-info notify-test\n%s\n' "$l" "$*" "$out"; fi
}
# result <label> <expected line>: the output is exactly that one line.
result() {
  eq "$1: prints exactly one line, '$2'" "$out" "$2"
}
# notifier_ran <label> <name>: the notifier ran once and got exactly the pinned line; its output stayed out.
notifier_ran() {
  local l=$1 n=$2 calls
  calls=$(wc -l < "$WORK/rec/$n.calls" 2>/dev/null | tr -d ' ')
  eq "$l: the notifier ran once" "${calls:-0}" 1
  if [[ -f "$WORK/rec/$n.in" ]] && cmp -s "$WORK/rec/$n.in" "$WORK/pinned.line"; then ok
  else out="got: $(od -c "$WORK/rec/$n.in" 2>&1 | head -n 6)"; bad "$l: the notifier got exactly the pinned line and a newline"; fi
  hasntF "$l: the notifier's stdout isn't shown" "NOTIFIER-STDOUT-MARKER"
  hasntF "$l: the notifier's stderr isn't shown" "NOTIFIER-STDERR-MARKER"
}
# notifier_idle <label> <name>: the notifier never ran.
notifier_idle() {
  if [[ -e "$WORK/rec/$2.calls" ]]; then out=$(cat "$WORK/rec/$2.calls"); bad "$1: the notifier never runs"; else ok; fi
}
nonzero() { if [[ "$rc" != 0 ]]; then ok; else bad "$1: exits non-zero (exit 0 only when sent)"; fi; }

# ---- sent: $HAWTHORNE_NOTIFY that exits 0 ---------------------------------------------------------------------------
mkrepo web
mknotifier "$NB/ok" ok 'exit 0'
nt "hn exit 0" HAWTHORNE_NOTIFY="$NB/ok"
result "HAWTHORNE_NOTIFY, exit 0" "sent (exit 0)"
code "HAWTHORNE_NOTIFY, exit 0: exits 0" 0
notifier_ran "HAWTHORNE_NOTIFY, exit 0" ok

# ---- sent: NOTIFY_CMD (the web mock's mock-notify) found on PATH ----------------------------------------------------
mknotifier "$PB/mock-notify" pathok 'exit 0'
nt "NOTIFY_CMD exit 0" PATH="$PB:$PATH"
result "NOTIFY_CMD on PATH, exit 0" "sent (exit 0)"
code "NOTIFY_CMD on PATH, exit 0: exits 0" 0
notifier_ran "NOTIFY_CMD on PATH, exit 0" pathok

# ---- $HAWTHORNE_NOTIFY wins over NOTIFY_CMD, as for a heartbeat ------------------------------------------------------
mknotifier "$PB/mock-notify" pathlose 'exit 0'
mknotifier "$NB/win" win 'exit 0'
nt "override" PATH="$PB:$PATH" HAWTHORNE_NOTIFY="$NB/win"
result "HAWTHORNE_NOTIFY over NOTIFY_CMD" "sent (exit 0)"
code "HAWTHORNE_NOTIFY over NOTIFY_CMD: exits 0" 0
notifier_ran "HAWTHORNE_NOTIFY over NOTIFY_CMD" win
notifier_idle "HAWTHORNE_NOTIFY over NOTIFY_CMD: NOTIFY_CMD's" pathlose

# ---- not sent: exits 3 ----------------------------------------------------------------------------------------------
mknotifier "$NB/three" three 'exit 3'
nt "exit 3" HAWTHORNE_NOTIFY="$NB/three"
result "exit 3" "not sent: exited 3"
nonzero "exit 3"
notifier_ran "exit 3" three

# ---- not sent: sleeps past the timeout (HW_NOTIFY_SECS=2) -----------------------------------------------------------
mknotifier "$NB/hang" hang 'exec sleep 30'
nt "timeout" HAWTHORNE_NOTIFY="$NB/hang" HW_NOTIFY_SECS=2
result "sleeps past HW_NOTIFY_SECS=2" "not sent: timed out after 2 s"
code "sleeps past HW_NOTIFY_SECS=2: exits 1" 1
notifier_ran "sleeps past HW_NOTIFY_SECS=2" hang
if (( SECS < 12 )); then ok; else out="took $SECS s"; bad "sleeps past HW_NOTIFY_SECS=2: gives up within the timeout and its grace (under 12 s)"; fi
pkill -f "$NB/hang" 2>/dev/null

# ---- HW_NOTIFY_SECS that isn't a positive integer reads as 20 --------------------------------------------------------
mknotifier "$NB/slow" slow 'sleep 3' 'exit 0'
nt "secs 0" HAWTHORNE_NOTIFY="$NB/slow" HW_NOTIFY_SECS=0
result "HW_NOTIFY_SECS=0 reads as 20 (a 3 s notifier)" "sent (exit 0)"
code "HW_NOTIFY_SECS=0 reads as 20: exits 0" 0
notifier_ran "HW_NOTIFY_SECS=0 reads as 20" slow

# ---- not sent: $HAWTHORNE_NOTIFY not found --------------------------------------------------------------------------
nt "hn not found" HAWTHORNE_NOTIFY="$NB/absent"
has "HAWTHORNE_NOTIFY not found: one not-sent line saying so" '^not sent: .*not found$'
hasF "HAWTHORNE_NOTIFY not found: it names the path" "$NB/absent"
eq "HAWTHORNE_NOTIFY not found: one line" "$(wc -l <<<"$out" | tr -d ' ')" 1
nonzero "HAWTHORNE_NOTIFY not found"

# ---- not sent: NOTIFY_CMD not found on PATH -------------------------------------------------------------------------
nt "cmd not found"
has "NOTIFY_CMD not found: one not-sent line saying so" '^not sent: .*not found$'
hasF "NOTIFY_CMD not found: it names the key and its value" "NOTIFY_CMD mock-notify"
eq "NOTIFY_CMD not found: one line" "$(wc -l <<<"$out" | tr -d ' ')" 1
nonzero "NOTIFY_CMD not found"

# ---- not sent: not executable ---------------------------------------------------------------------------------------
mknotifier "$NB/noexec" noexec 'exit 0'
chmod 644 "$NB/noexec"
nt "not executable" HAWTHORNE_NOTIFY="$NB/noexec"
has "not executable: one not-sent line saying so" '^not sent: .*not executable$'
hasF "not executable: it names the path" "$NB/noexec"
eq "not executable: one line" "$(wc -l <<<"$out" | tr -d ' ')" 1
nonzero "not executable"
notifier_idle "not executable" noexec

# ---- not sent: none set (the workspace mock has no NOTIFY_CMD) ------------------------------------------------------
mkrepo workspace
nt "none set"
result "none set" "not sent: no notifier set"
nonzero "none set"

# ---- sent on the workspace mock too: $HAWTHORNE_NOTIFY that exits 0 -------------------------------------------------
mknotifier "$NB/wsok" wsok 'exit 0'
nt "workspace exit 0" HAWTHORNE_NOTIFY="$NB/wsok"
result "workspace, HAWTHORNE_NOTIFY, exit 0" "sent (exit 0)"
code "workspace, HAWTHORNE_NOTIFY, exit 0: exits 0" 0
notifier_ran "workspace, HAWTHORNE_NOTIFY, exit 0" wsok

# ---- the one lookup: kn_resolve and kn_send (lib/notify.sh, design §12) ----------------------------------------------
# kn <mock> <body> [VAR=value...]: a child bash with the adapter, common and notify libraries, running <body>.
kn() {
  local m=$1 body=$2; shift 2
  mkrepo "$m"
  out=$(cd "$REPO" && env "$@" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/notify.sh" || { echo "lib/notify.sh did not load"; exit 99; }
'"$body" _ "$CORE" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kn %s %s\n%s\n' "$m" "$*" "$out"; fi
}
RES='kn_resolve; printf "path=%s\nwhy=%s\nkey=%s\n" "${KN_PATH:-}" "${KN_WHY:-}" "${KN_KEY:-}"'
kn web "$RES" HAWTHORNE_NOTIFY="$NB/ok"
eq "kn_resolve, HAWTHORNE_NOTIFY: KN_PATH, no KN_WHY, KN_KEY the adapter's" "$out" "path=$NB/ok"$'\n'"why="$'\n'"key=mock-notify"
kn web "$RES" PATH="$PB:$PATH"
eq "kn_resolve, NOTIFY_CMD on PATH: KN_PATH is what PATH finds" "$out" "path=$PB/mock-notify"$'\n'"why="$'\n'"key=mock-notify"
kn web "$RES" HAWTHORNE_NOTIFY="$NB/absent"
eq "kn_resolve, HAWTHORNE_NOTIFY not found: the heartbeat's why" "$out" "path="$'\n'"why=HAWTHORNE_NOTIFY $NB/absent not found"$'\n'"key=mock-notify"
kn web "$RES"
eq "kn_resolve, NOTIFY_CMD not found: the heartbeat's why" "$out" "path="$'\n'"why=NOTIFY_CMD mock-notify not found"$'\n'"key=mock-notify"
kn web "$RES" HAWTHORNE_NOTIFY="$NB/noexec"
eq "kn_resolve, not executable: the heartbeat's why" "$out" "path="$'\n'"why=$NB/noexec not executable"$'\n'"key=mock-notify"
kn workspace "$RES"
eq "kn_resolve, none set: the heartbeat's why" "$out" "path="$'\n'"why=no notifier set"$'\n'"key="

SEND='kn_resolve; kn_send "hawthorne: 2/5 tasks done, 1 parked, stopped: budget" 5; echo "rc=$?"'
mknotifier "$NB/send0" send0 'exit 0'
kn web "$SEND" HAWTHORNE_NOTIFY="$NB/send0"
eq "kn_send, exit 0: returns 0 and prints nothing" "$out" "rc=0"
printf '%s\n' '{"message":"hawthorne: 2/5 tasks done, 1 parked, stopped: budget","cwd":"/hawthorne"}' > "$WORK/send.line"
if cmp -s "$WORK/rec/send0.in" "$WORK/send.line"; then ok; else out="got: $(cat "$WORK/rec/send0.in" 2>&1)"; bad "kn_send: the notifier got its message in the pinned shape"; fi
mknotifier "$NB/send3" send3 'exit 3'
kn web "$SEND" HAWTHORNE_NOTIFY="$NB/send3"
eq "kn_send, exit 3: returns the notifier's exit code" "$out" "rc=3"

# ---- --help lists notify-test and is exactly the header's comment block; AGENTS.md's range is it (R34) -------------
want=$(awk 'NR < 3 { next } /^#/ { print; next } { exit }' "$KI")
last=$(awk 'NR < 3 { next } /^#/ { n = NR; next } { exit } END { print n }' "$KI")
run "$KI" --help
code "--help exits 0" 0
eq "--help is the whole header comment block, from line 3 to its last line" "$out" "$want"
has "--help lists notify-test" '^#[[:space:]]+kit-info notify-test'
range=$(grep -oE '`kit-info` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | grep -oE '[0-9]+,[0-9]+' | head -n 1)
eq "AGENTS.md's kit-info --help range is the header, 3 to its last line" "$range" "3,$last"

finish
