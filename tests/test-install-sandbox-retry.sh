#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and stub bodies
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2154  # rc, IF_OUT and IF_ERR are set by the sourced fixtures
# core-0.3.1 T12 (C-14; R17-R21 [PROPERTY], R29): the installer's sandbox probe retries, and never writes
# sandbox.failIfUnavailable: false over a user's true or an unknown (design.md §7). Every case runs under tests/lib.sh's
# throwaway HOME, with stubs first on PATH for uname, bwrap and sleep: the real bwrap is never run, and the installer
# only ever runs as a scratch kit's copy (tests/install-fixtures.sh, read only) under a scratch HOME. Synthetic data
# only. Needs no git history. New file: tests/test-install-hooks.sh is locked and keeps ki_sandbox_fail_closed's 0.3.0
# contract (R20); the R20 cases here only add to it.
#
# The contract (T13 implements it as written here):
#   ki_sandbox_setting <var> <existing settings file>, in lib/install/hooks.sh
#     Sets the caller's variable <var> to "true" or "false" (sandbox.failIfUnavailable), in the caller's shell, as
#     ki_sandbox_fail_closed does: it prints nothing, keeps its warnings with ki_warn, and exits 0. <existing settings
#     file> is the user's settings file the installer merges into; it may be absent.
#     - `uname -s` isn't Linux: true, bwrap never run, no warning (as in 0.3.0).
#     - Linux: up to KI_PROBE_TRIES (default 3) tries, KI_PROBE_SLEEP (default 1) seconds apart (`sleep`), each exactly
#       `bwrap --ro-bind / / --dev /dev --proc /proc true` (R17). The first success stops it: true, after exactly that
#       many tries, and no "is false" warning. A first-try success prints and warns nothing at all.
#     - Every try failed (a missing bwrap counts as failing):
#       - KI_ALLOW_SANDBOX_FAIL_OPEN=1 (exactly 1; any other value is no opt-in): false, with 0.3.0's warning.
#       - else, when <file> exists and can't be read, isn't JSON, or has .sandbox.failIfUnavailable == true: true, with
#         one warning naming bwrap that says it kept true (a line matching /bwrap/, /kept|keeps|keeping/ and /true/),
#         and never 0.3.0's warning (R18).
#       - else (absent file, key absent, or false): false, with 0.3.0's warning (R19), the 0.3.0 line exactly:
#           bwrap is missing or can't run here, so Claude Code's sandbox may be unavailable: sandbox.failIfUnavailable is false
#   tools/kit-install.sh calls ki_sandbox_setting with ~/.claude/settings.json (the file it merges into), so a full
#   install keeps a user's true when the probe fails, and the summary's Warnings say so.
#
# The cases:
#   - setup: the function is defined after sourcing hooks.sh; the unreadable fixture really is unreadable;
#   - R17: a bwrap that fails once and then works gives true after two tries; the probe's argv is the full form, and a
#     first-try success prints and warns nothing; KI_PROBE_TRIES=5 tries five times; unset KI_PROBE_SLEEP sleeps 1;
#   - [PROPERTY] R21: all 32 combinations of existing (true, false, absent, unreadable) x outcome (success on try 1, 2
#     or 3, or never) x opt-in (unset, 1): the exact value, the exit, the number of tries, every try's argv, and the
#     warning, for every combination;
#   - R18/R19 edges: a fresh install with a failing probe gives false and exactly 0.3.0's warning; non-JSON keeps true;
#     the key absent gives false; a missing bwrap keeps true and gives false fresh; KI_ALLOW_SANDBOX_FAIL_OPEN=0 or
#     yes is no opt-in; off Linux true without bwrap;
#   - R20: ki_sandbox_fail_closed still probes once, with no retry: a fail-once bwrap gives false and 0.3.0's warning;
#   - the installer: a full install (web) with an existing true and a failing bwrap keeps true, with a warning saying
#     so; a fresh HOME and a failing bwrap gives false with 0.3.0's warning; on both mocks, --print-settings keeps an
#     existing true, and gives false with the opt-in.
set -uo pipefail
CORE_T=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib.sh
. "$CORE_T/tests/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE_T/tests/install-fixtures.sh"
unset KI_ALLOW_SANDBOX_FAIL_OPEN KI_PROBE_TRIES KI_PROBE_SLEEP MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN
unset MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT CORE_HOME

LIB="$CORE/lib/install/hooks.sh"
W03="bwrap is missing or can't run here, so Claude Code's sandbox may be unavailable: sandbox.failIfUnavailable is false"
ARGV='[--ro-bind][/][/][--dev][/dev][--proc][/proc][true]'
BLOG="$WORK/bwrap.log"
SLOG="$WORK/sleep.log"
mkdir -p "$WORK/scratch"

stub() { mkdir -p "${1%/*}"; printf '#!/usr/bin/env bash\n%s\n' "$2" > "$1"; chmod 755 "$1"; }
# bwrap logs each call's argv as [arg][arg]... on one line, then succeeds from call SB_OK_AT on (default: never).
BW='for a in "$@"; do printf "[%s]" "$a"; done >> "'"$BLOG"'"; echo >> "'"$BLOG"'"
n=$(grep -c "" "'"$BLOG"'")
if (( n >= ${SB_OK_AT:-99} )); then exit 0; fi
echo "bwrap: setting up uid map: Permission denied" >&2; exit 1'
stub "$WORK/st-linux/uname" 'echo Linux'
stub "$WORK/st-linux/bwrap" "$BW"
stub "$WORK/st-mac/uname" 'echo Darwin'
stub "$WORK/st-mac/bwrap" "$BW"
stub "$WORK/st-nob/uname" 'echo Linux'
stub "$WORK/st-sleep/sleep" 'printf "%s\n" "$*" >> "'"$SLOG"'"; exit 0'
# A PATH with every command this box has except bwrap, so "missing" never depends on the box.
MIR="$WORK/mirror"; mkdir -p "$MIR"
IFS=: read -ra pdirs <<<"$PATH"
for pd in "${pdirs[@]}"; do
  [[ -d $pd && $pd != "$WORK"* ]] || continue
  ln -s "$pd"/* "$MIR"/ 2>/dev/null
done
rm -f "$MIR/bwrap"
LINUX="$WORK/st-linux:$PATH"

# The existing settings files.
EX="$WORK/existing"; mkdir -p "$EX"
printf '{"sandbox": {"enabled": true, "failIfUnavailable": true}}\n' > "$EX/true.json"
printf '{"sandbox": {"failIfUnavailable": false}}\n' > "$EX/false.json"
printf '{"sandbox": {"enabled": true}, "permissions": {"deny": []}}\n' > "$EX/nokey.json"
printf '{"sandbox": {"failIfUnavailable": \n' > "$EX/notjson.json"
# Unreadable, and holding false: an unknown is never decided by what's behind it.
printf '{"sandbox": {"failIfUnavailable": false}}\n' > "$EX/unreadable.json"
chmod 000 "$EX/unreadable.json"
exfile() { case $1 in absent) printf '%s\n' "$EX/absent.json" ;; *) printf '%s\n' "$EX/$1.json" ;; esac; }

# ss <existing file> [VAR=value...]: ki_sandbox_setting in a child bash. out is "value=<v>", a --- line, then the kept
# warnings (also kept in sout, which eq's failure report can't overwrite); val and warns are those parts; calls is
# bwrap's argv log and ncalls its line count.
val="" warns="" calls="" ncalls=0 sout=""
ss() {
  local f=$1; shift
  rm -f "$BLOG" "$SLOG"
  out=$(cd "$WORK/scratch" && env "$@" "$BASH" -c 'set -euo pipefail; . "$1"
    ki_sandbox_setting v "$2"; printf "value=%s\n---\n" "$v"; ki_warnings' _ "$LIB" "$f" 2>&1); rc=$?
  sout=$out
  val=$(sed -n 's/^value=//p' <<<"$out" | head -n 1)
  if [[ $out == *$'\n---'* ]]; then warns=${out#*$'\n---'}; warns=${warns#$'\n'}; else warns=""; fi
  calls=$(cat "$BLOG" 2>/dev/null)
  ncalls=0; [[ -f $BLOG ]] && ncalls=$(( $(wc -l <"$BLOG") ))
  return 0
}
w03_in() { grep -qFx -- "$W03" <<<"$warns"; }
kept_in() { grep -E 'bwrap' <<<"$warns" | grep -E 'kept|keeps|keeping' | grep -qE 'true'; }
argv_ok() { [[ -n $calls ]] && ! grep -qvFx -- "$ARGV" <<<"$calls"; }

# --- setup ---
run "$BASH" -c '. "$1"; declare -F ki_sandbox_setting' _ "$LIB"
code "setup: lib/install/hooks.sh defines ki_sandbox_setting" 0
if [[ -r $EX/unreadable.json ]]; then
  # Running as root: chmod 000 doesn't stop a read, so the unreadable case stands on a file that isn't JSON instead.
  printf '# note: root can read a mode-000 file; "unreadable" uses a non-JSON file instead\n'
  chmod 644 "$EX/unreadable.json"; printf '{"sandbox": \n' > "$EX/unreadable.json"
fi
[[ ! -e $EX/absent.json ]] && ok || { out="$EX/absent.json"; bad "setup: the absent settings file is absent"; }

# --- R17: the retry and the argv ---
ss "$EX/absent.json" PATH="$LINUX" SB_OK_AT=2 KI_PROBE_SLEEP=0
code "R17: fail once, then work: exit 0" 0
eq "R17: a bwrap that fails once and then works gives true" "$val" true
eq "R17: fail once, then work: bwrap ran twice" "$ncalls" 2
w03_in && { out=$warns; bad "R17: fail once, then work: no 'is false' warning"; } || ok

ss "$EX/absent.json" PATH="$LINUX" SB_OK_AT=1 KI_PROBE_SLEEP=0
eq "R17: the probe's argv is the full form, bwrap --ro-bind / / --dev /dev --proc /proc true" "$calls" "$ARGV"
eq "R17: a first-try success gives true, prints nothing else and warns nothing" "$sout" $'value=true\n---'

ss "$EX/absent.json" PATH="$LINUX" SB_OK_AT=5 KI_PROBE_TRIES=5 KI_PROBE_SLEEP=0
eq "R17: KI_PROBE_TRIES=5 and success on try 5 gives true" "$val" true
eq "R17: KI_PROBE_TRIES=5: bwrap ran five times" "$ncalls" 5

ss "$EX/absent.json" PATH="$WORK/st-sleep:$LINUX"
eq "R17: unset KI_PROBE_SLEEP, every try failing: three tries" "$ncalls" 3
s=$(cat "$SLOG" 2>/dev/null)
ns=0; [[ -n $s ]] && ns=$(grep -c '' <<<"$s")
if (( ns >= 2 )) && ! grep -qvFx 1 <<<"$s"; then ok
else out="sleep calls: ${s:-none}"; bad "R17: unset KI_PROBE_SLEEP: the tries are spaced by sleep 1"; fi

# --- [PROPERTY] R21: every combination of existing value x probe outcome x opt-in ---
m_val="" m_rc="" m_n="" m_argv="" m_warn="" total=0
for ex in true false absent unreadable; do
  f=$(exfile "$ex")
  for oc in 1 2 3 never; do
    for opt in unset 1; do
      total=$((total + 1))
      envs=(PATH="$LINUX" KI_PROBE_SLEEP=0)
      if [[ $oc == never ]]; then envs+=(SB_OK_AT=99); else envs+=(SB_OK_AT="$oc"); fi
      [[ $opt == 1 ]] && envs+=(KI_ALLOW_SANDBOX_FAIL_OPEN=1)
      if [[ $oc != never ]]; then want=true; wn=$oc
      else
        wn=3
        if [[ $opt == 1 ]]; then want=false
        elif [[ $ex == true || $ex == unreadable ]]; then want=true
        else want=false; fi
      fi
      ss "$f" "${envs[@]}"
      tag="existing=$ex outcome=$oc opt-in=$opt"
      [[ $val == "$want" ]] || m_val+="$tag: got '${val}', wanted $want"$'\n'
      [[ $rc == 0 ]] || m_rc+="$tag: exit $rc"$'\n'
      [[ $ncalls == "$wn" ]] || m_n+="$tag: bwrap ran $ncalls times, wanted $wn"$'\n'
      argv_ok || m_argv+="$tag: argv ${calls:-none}"$'\n'
      if [[ $oc != never ]]; then
        w03_in && m_warn+="$tag: success, yet 0.3.0's 'is false' warning"$'\n'
      elif [[ $want == false ]]; then
        w03_in || m_warn+="$tag: false without 0.3.0's warning (warnings: ${warns:-none})"$'\n'
      else
        { kept_in && ! w03_in; } || m_warn+="$tag: kept true without a warning saying so (warnings: ${warns:-none})"$'\n'
      fi
    done
  done
done
eq "[PROPERTY] R21: 32 combinations checked" "$total" 32
out=$m_val; eq "[PROPERTY] R21: the exact value for every combination (false never over true or unknown without the opt-in)" "$m_val" ""
out=$m_rc; eq "[PROPERTY] R21: exit 0 for every combination" "$m_rc" ""
out=$m_n; eq "[PROPERTY] R17/R21: stops at the first success, three tries when none" "$m_n" ""
out=$m_argv; eq "[PROPERTY] R17/R21: every try is the full form" "$m_argv" ""
out=$m_warn; eq "[PROPERTY] R18/R19/R21: the warning for every combination" "$m_warn" ""

# --- R18/R19 edges ---
ss "$EX/absent.json" PATH="$LINUX" KI_PROBE_SLEEP=0
code "R19: a fresh install, failing probe: exit 0" 0
eq "R19: a fresh install with a failing probe gives false" "$val" false
eq "R19: ... with exactly 0.3.0's warning" "$warns" "$W03"
ss "$EX/nokey.json" PATH="$LINUX" KI_PROBE_SLEEP=0
eq "R19: the key absent and a failing probe gives false" "$val" false
w03_in && ok || { out=$warns; bad "R19: the key absent: 0.3.0's warning"; }
ss "$EX/false.json" PATH="$LINUX" KI_PROBE_SLEEP=0
eq "R19: an existing false and a failing probe gives false" "$val" false
ss "$EX/notjson.json" PATH="$LINUX" KI_PROBE_SLEEP=0
eq "R18: an existing file that isn't JSON and a failing probe keeps true" "$val" true
kept_in && ok || { out=$warns; bad "R18: not JSON: a warning that it kept true"; }
for o in 0 yes; do
  ss "$EX/true.json" PATH="$LINUX" KI_PROBE_SLEEP=0 KI_ALLOW_SANDBOX_FAIL_OPEN="$o"
  eq "R18: KI_ALLOW_SANDBOX_FAIL_OPEN=$o is no opt-in: an existing true is kept" "$val" true
done
run env PATH="$WORK/st-nob:$MIR" "$BASH" -c 'command -v bwrap'
code "R18 setup: bwrap really is missing from the stub PATH" 1
ss "$EX/true.json" PATH="$WORK/st-nob:$MIR" KI_PROBE_SLEEP=0
code "R18: no bwrap: exit 0" 0
eq "R18: no bwrap and an existing true keeps true" "$val" true
kept_in && ok || { out=$warns; bad "R18: no bwrap: a warning that it kept true"; }
ss "$EX/absent.json" PATH="$WORK/st-nob:$MIR" KI_PROBE_SLEEP=0
eq "R19: no bwrap on a fresh install gives false" "$val" false
w03_in && ok || { out=$warns; bad "R19: no bwrap on a fresh install: 0.3.0's warning"; }
ss "$EX/false.json" PATH="$WORK/st-mac:$PATH" KI_PROBE_SLEEP=0
code "off Linux: exit 0" 0
eq "off Linux it's true, with no warning, even with a bwrap that fails and an existing false" "$sout" $'value=true\n---'
eq "off Linux bwrap is never run" "$ncalls" 0

# --- R20: ki_sandbox_fail_closed keeps its 0.3.0 contract: one probe, no retry ---
fc() {
  rm -f "$BLOG"
  out=$(cd "$WORK/scratch" && env "$@" "$BASH" -c 'set -euo pipefail; . "$1"
    ki_sandbox_fail_closed v; printf "value=%s\n---\n" "$v"; ki_warnings' _ "$LIB" 2>&1); rc=$?
  sout=$out
  ncalls=0; [[ -f $BLOG ]] && ncalls=$(( $(wc -l <"$BLOG") ))
  return 0
}
fc PATH="$LINUX" SB_OK_AT=2 KI_PROBE_SLEEP=0
code "R20: ki_sandbox_fail_closed, fail once then work: exit 0" 0
eq "R20: ki_sandbox_fail_closed doesn't retry: a fail-once bwrap gives false and 0.3.0's warning" "$sout" "value=false"$'\n---\n'"$W03"
eq "R20: ki_sandbox_fail_closed runs bwrap once" "$ncalls" 1
fc PATH="$LINUX" SB_OK_AT=1 KI_PROBE_SLEEP=0
eq "R20: ki_sandbox_fail_closed with a working bwrap: true, nothing else" "$sout" $'value=true\n---'

# --- the installer, on both mocks: two full installs (web), and the merge it would write (--print-settings, both) ---
if_setup || { out=""; bad "the installer's stubs are written"; finish; exit 1; }
FIU='if (.sandbox | has("failIfUnavailable")) then .sandbox.failIfUnavailable | tostring else "absent" end'
fiu() { jq -r "$FIU" "$HOME/.claude/settings.json" 2>/dev/null || echo unreadable; }
pfiu() { jq -r "$FIU" <<<"$IF_OUT" 2>/dev/null || echo unreadable; }
warn_lines() {  # the summary's Warnings items, their indent dropped
  awk '/^Warnings/{f=1; next} f && /^[ \t]/{sub(/^[ \t]+/, ""); print; next} f{exit}' <<<"$IF_OUT"
}
USER_TRUE='{"sandbox": {"enabled": true, "failIfUnavailable": true}}'

if_home keep-web
K="$WORK/kit-keep-web"
if_kit "$K" web
if_put "$HOME/.claude/settings.json" "$USER_TRUE"
if_install_with IF_BWRAP=fail KI_PROBE_SLEEP=0 -- "$K"
code "install (web): an existing true and a failing bwrap: exit 0" 0
eq "install (web): a full install with an existing true and a failing bwrap keeps true" "$(fiu)" true
warns=$(warn_lines)
kept_in && ok || { out=$IF_OUT; bad "install (web): the summary's Warnings say it kept true"; }
w03_in && { out=$warns; bad "install (web): kept true, so no 0.3.0 'is false' warning"; } || ok

if_home fresh-web
K="$WORK/kit-fresh-web"
if_kit "$K" web
if_install_with IF_BWRAP=fail KI_PROBE_SLEEP=0 -- "$K"
code "install (web): a fresh HOME and a failing bwrap: exit 0" 0
eq "install (web): a fresh HOME and a failing bwrap gives false" "$(fiu)" false
warns=$(warn_lines)
w03_in && ok || { out=$IF_OUT; bad "install (web): the summary's Warnings hold 0.3.0's warning"; }

for mock in web workspace; do
  if_home "print-$mock"
  K="$WORK/kit-print-$mock"
  if_kit "$K" "$mock"
  if_put "$HOME/.claude/settings.json" "$USER_TRUE"
  if_install_with IF_BWRAP=fail KI_PROBE_SLEEP=0 -- "$K" --print-settings
  code "install --print-settings ($mock): an existing true and a failing bwrap: exit 0" 0
  eq "install --print-settings ($mock): an existing true and a failing bwrap keeps true" "$(pfiu)" true
  if_install_with IF_BWRAP=fail KI_PROBE_SLEEP=0 KI_ALLOW_SANDBOX_FAIL_OPEN=1 -- "$K" --print-settings
  code "install --print-settings ($mock): the opt-in: exit 0" 0
  eq "install --print-settings ($mock): with KI_ALLOW_SANDBOX_FAIL_OPEN=1 an existing true becomes false" "$(pfiu)" false
done

chmod 644 "$EX/unreadable.json" 2>/dev/null
finish
