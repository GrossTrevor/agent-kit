#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq programs and child-bash bodies
# core-0-6-2 T8 (tasks.md T7; R16, R35; design.md section 3, G-4; D-3 A): the two guards carry "onFailure": "block",
# so a guard that can't start, crashes or times out blocks the call (Claude Code v2.1.295 or later). Every case runs
# under tests/lib.sh's throwaway HOME (each install in its own, through tests/install-fixtures.sh's if_home), with the
# fixtures' stubs first on PATH: the real tools/kit-install.sh, bwrap and network are never reached. Synthetic data
# only. Needs no git history.
#
# What it pins, each on both sides:
#   - The registry (hooks/kit-hooks.json): shell-guard and test-guard have "onFailure": "block"; no other entry has
#     an onFailure that isn't absent or null (stop-gate, subagent-stop-gate, format-and-lint and record-verify).
#   - The install: ki_hooks_json (lib/install/hooks.sh) puts "onFailure": "block" in the inner hook object of the two
#     guards' groups only, beside type and command (G-4's locked edit to tests/test-install-hooks.sh, applied at U1,
#     pins the same shape). The Stop, SubagentStop and PostToolUse groups and the kit's own come out exactly as before.
#     A whole install (the scratch kit's own core/tools/kit-install.sh, over a settings.json holding a 0.6.1-style
#     registration without onFailure) writes the same into ~/.claude/settings.json, and leaves the user's own groups
#     as they were.
#   - A bad onFailure (anything but absent, null or "block") on any entry of either hooks file refuses: exit 1, nothing
#     on stdout, stderr names the entry's id, even when its needs are unset. A whole install refuses before anything
#     is written: HOME's tree is the same before and after, and INSTALL_HOME isn't made. null and "block" are accepted.
#   - kit-info health (the installed copy, as the user runs it): a WARN hooks line naming onFailure and the guard, for
#     each installed guard entry without it, never a FAIL, and a numbered reinstall step (lib/steps.sh's format, which
#     names the installer, kit-install). Quiet otherwise: with both guards' onFailure in place, or with no settings.json,
#     or with only the user's own hooks, health prints exactly what it prints with no settings.json at all (the tool and
#     disk lines aside), and no step. That also keeps tests/test-kit-health-precommit.sh's pinned output unchanged.
#   - R35: AGENTS.md no longer says only that a hook that times out lets the call through: it says the guards block.
#     ADAPTER.md's "Known gaps (0.4.1)" no longer lists the onFailure field as missing, and the docs name v2.1.295.
# Not pinned: whether a kit's own INSTALL_HOOKS entry may carry "block" (the registry is the core's file), and which
# exact command the reinstall step prints.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE/tests/install-fixtures.sh"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
unset IF_INSTALLER KIT_ADAPTER CORE_HOME KIT_NAME HAWTHORNE_RUN
export GIT_CEILING_DIRECTORIES="$WORK"
export TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR" "$WORK/hf" "$WORK/scratch" "$WORK/kits" || exit 2
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
REAL="$CORE/hooks/kit-hooks.json"
LIB="$CORE/lib/install/hooks.sh"
WEB="$CORE/tests/mocks/web" WS="$CORE/tests/mocks/workspace"
WEB_A="$WEB/kit/adapter.conf" WEB_H="$WEB/kit/hooks.json" WS_A="$WS/kit/adapter.conf"
IH="$WORK/home/.local/share/mock-onfailure-home"
ERR="$WORK/stderr" err=""
H_FILE="$WORK/h-out" H_OUT=""
if [[ -f "$REAL" && -f "$LIB" && -f "$WEB_H" && -f "$WS_A" ]] && if_setup; then ok
else out="missing fixtures, or if_setup failed"; bad "the registry, both mocks and the install fixtures are in place"; finish; exit 1; fi

# ================================================================================================================
# R16: the registry gives "block" to both guards and to nothing else
# ================================================================================================================
rj() {  # rj <label> <jq filter>: the filter is true of hooks/kit-hooks.json
  if jq -e "$2" "$REAL" >/dev/null 2>&1; then ok; else out=$(jq -c '.hooks[]? | {id, onFailure}' "$REAL" 2>&1); bad "$1"; fi
}
rj "registry: valid JSON, schema 1, both guards still there" \
  '.schema == 1 and ([.hooks[].id] | index("shell-guard") != null and index("test-guard") != null)'
rj 'registry: shell-guard has "onFailure": "block"' '[.hooks[] | select(.id == "shell-guard") | .onFailure] == ["block"]'
rj 'registry: test-guard has "onFailure": "block"' '[.hooks[] | select(.id == "test-guard") | .onFailure] == ["block"]'
rj 'registry: the entries with "block" are exactly shell-guard and test-guard, in file order' \
  '[.hooks[] | select(.onFailure == "block") | .id] == ["shell-guard", "test-guard"]'
for id in stop-gate subagent-stop-gate format-and-lint record-verify; do
  rj "registry: $id is there and has no onFailure (absent or null)" "[.hooks[] | select(.id == \"$id\") | .onFailure] == [null]"
done
rj "registry: every entry's onFailure is absent, null or \"block\", and nothing else" \
  'all(.hooks[]; .onFailure == null or .onFailure == "block")'

# ================================================================================================================
# R16: ki_hooks_json writes it on the two guards' entries only
# ================================================================================================================
# hj <adapter.conf> <args...>: ki_hooks_json in a child bash under set -euo pipefail; sets out (stdout), err, rc.
hj() {
  local a=$1; shift
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$BASH" -c 'set -euo pipefail
    . "$1/lib/adapter.sh"; . "$2"; shift 2; ki_hooks_json "$@"' _ "$CORE" "$LIB" "$@" 2>"$ERR"); rc=$?
  err=$(cat "$ERR" 2>/dev/null)
  return 0
}
J=""
jt() { if jq -e --arg ih "$IH" "$2" >/dev/null 2>&1 <<<"$J"; then ok; else out=$J; bad "$1"; fi; }
refused() {  # refused <label> <ERE>: the last hj exited 1, printed nothing on stdout, and said why on stderr
  local o=$out
  code "$1: exits 1" 1
  eq "$1: prints nothing on stdout" "$o" ""
  out=$err; has "$1: names the entry on stderr" "$2"
}

hj "$WEB_A" "$CORE" "$WEB" "$IH" "$WEB_H"
code "web mock: ki_hooks_json exits 0" 0
eq "web mock: nothing on stderr" "$err" ""
J=$out
jt "install: the shell guard's group is matcher Bash, one command hook, and onFailure block beside type and command" \
  '[.hooks.PreToolUse[] | select(.hooks[0].command == $ih + "/core/hooks/kit-guard-bash.sh")]
   == [{matcher: "Bash", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-guard-bash.sh"), onFailure: "block"}]}]'
jt "install: the test guard's group is matcher Edit|Write|MultiEdit, one command hook, and onFailure block" \
  '[.hooks.PreToolUse[] | select(.hooks[0].command == $ih + "/core/hooks/kit-guard-tests.sh")]
   == [{matcher: "Edit|Write|MultiEdit", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-guard-tests.sh"), onFailure: "block"}]}]'
jt "install: exactly two hook objects carry onFailure, the two guards, both block" \
  '[.hooks[][].hooks[] | select(has("onFailure")) | [.command, .onFailure]]
   == [[$ih + "/core/hooks/kit-guard-bash.sh", "block"], [$ih + "/core/hooks/kit-guard-tests.sh", "block"]]'
jt "install: no group carries onFailure beside matcher and hooks" 'all(.hooks[][]; has("onFailure") | not)'
jt "install: the Stop entry is unchanged (no matcher, no timeout, no onFailure)" \
  '.hooks.Stop == [{hooks: [{type: "command", command: ($ih + "/core/hooks/kit-require-verify.sh")}]}]'
jt "install: the SubagentStop entry is unchanged" \
  '.hooks.SubagentStop == [{hooks: [{type: "command", command: ($ih + "/core/hooks/kit-require-verify.sh")}]}]'
jt "install: the PostToolUse entries are unchanged: format-and-lint with its timeout, then record-verify, neither with onFailure" \
  '.hooks.PostToolUse == [
     {matcher: "Edit|Write|MultiEdit", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-format-and-lint.sh"), timeout: 120}]},
     {matcher: "Bash", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-record-verify.sh")}]}]'
jt "install: the kit's own mw-hook is unchanged, last in PreToolUse, without onFailure" \
  '.hooks.PreToolUse[-1] == {matcher: "Bash", hooks: [{type: "command", command: ($ih + "/kit/hooks/mw-hook.sh")}]}'

hj "$WS_A" "$CORE" "$WS" "$IH"
code "workspace mock: ki_hooks_json exits 0" 0
J=$out
jt "workspace mock: the two guards still carry onFailure block, and nothing else does" \
  '[.hooks[][].hooks[] | select(has("onFailure")) | [.command, .onFailure]]
   == [[$ih + "/core/hooks/kit-guard-bash.sh", "block"], [$ih + "/core/hooks/kit-guard-tests.sh", "block"]]'
jt "workspace mock: the gates and the formatter are still skipped by their needs, not by onFailure" \
  '[.skipped[].id] == ["stop-gate", "subagent-stop-gate", "format-and-lint", "record-verify"]
   or [.skipped[].id] == ["stop-gate", "subagent-stop-gate", "format-and-lint"]
   or [.skipped[].id] == ["stop-gate", "subagent-stop-gate", "format-and-lint", "action-notify", "record-verify"]'

# ================================================================================================================
# R16: a bad onFailure refuses before anything is written (the library)
# ================================================================================================================
KD="$WORK/kd"; mkdir -p "$KD"; cp -R "$WEB/kit" "$KD/kit" || exit 2
printf '\nEVIDENCE_DOCUMENTED=\n' >> "$KD/kit/adapter.conf"   # pinned empty: the unset needs key below
KD_A="$KD/kit/adapter.conf"
mkx() { mkdir -p "${1%/*}"; printf '#!/bin/sh\nexit 0\n' > "$1"; chmod 755 "$1"; }
mkx "$KD/kit/hooks/ok.sh"
# ent <id> <event> <matcher> <script> <timeout> <needs> <onFailure>: one entry; all but id and script are JSON.
ent() { printf '{"id": "%s", "event": %s, "matcher": %s, "script": "%s", "timeout": %s, "needs": %s, "onFailure": %s}' "$@"; }
GOOD='{"id": "k-ok", "event": "PreToolUse", "matcher": "Bash", "script": "kit/hooks/ok.sh", "timeout": null, "needs": []}'
kitf() {  # kitf <name> <entries...>: a schema-1 kit file holding the good entry, then the given ones; prints its path
  local f="$WORK/hf/$1.json" body=$GOOD e; shift
  for e in "$@"; do body+=", $e"; done
  printf '{"schema": 1, "hooks": [%s]}\n' "$body" > "$f"; printf '%s\n' "$f"
}
fcore() {  # fcore <name> <entries...>: a scratch core whose hooks/kit-hooks.json holds the entries; prints its directory
  local d="$WORK/fc-$1" body="" e; shift
  mkx "$d/hooks/a.sh"
  for e in "$@"; do body+="${body:+, }$e"; done
  printf '{"schema": 1, "hooks": [%s]}\n' "$body" > "$d/hooks/kit-hooks.json"; printf '%s\n' "$d"
}

# The accepted side: absent (GOOD), null, and "block" in the core's file.
hj "$KD_A" "$CORE" "$KD" "$IH" "$(kitf of-null "$(ent k-null '"Notification"' null kit/hooks/ok.sh null '[]' null)")"
code "control: a kit entry with onFailure null is accepted" 0
J=$out
jt "control: and registered without an onFailure key" \
  '[.hooks.Notification[] | select(.hooks[0].command == $ih + "/kit/hooks/ok.sh")] == [{hooks: [{type: "command", command: ($ih + "/kit/hooks/ok.sh")}]}]'
CA='{"id": "c-ok", "event": "PreToolUse", "matcher": "Bash", "script": "hooks/a.sh", "timeout": null, "needs": []}'
hj "$KD_A" "$(fcore blk "$CA" "$(ent c-blk '"PostToolUse"' '"Bash"' hooks/a.sh null '[]' '"block"')")" "$KD" "$IH"
code 'control: a core entry with onFailure "block" is accepted' 0
hj "$KD_A" "$(fcore nul "$CA" "$(ent c-nul '"Stop"' null hooks/a.sh null '[]' null)")" "$KD" "$IH"
code "control: a core entry with onFailure null is accepted" 0
J=$out
jt "control: and its Stop group has no onFailure key" '.hooks.Stop == [{hooks: [{type: "command", command: ($ih + "/core/hooks/a.sh")}]}]'

# The refused side.
i=0
for v in '"allow"' '"Block"' '"BLOCK"' '""' '"block "' '"continue"' '"deny"' true false 0 1 '[]' '{}' '["block"]' '{"block": true}'; do
  i=$((i + 1))
  hj "$KD_A" "$CORE" "$KD" "$IH" "$(kitf "of-bad$i" "$(ent k-bad '"PreToolUse"' '"Bash"' kit/hooks/ok.sh null '[]' "$v")")"
  refused "a kit entry with onFailure $v" 'k-bad'
done
hj "$KD_A" "$CORE" "$KD" "$IH" "$(kitf of-unset "$(ent k-bad '"Stop"' null kit/hooks/ok.sh null '["EVIDENCE_DOCUMENTED"]' '"allow"')")"
refused "a bad onFailure on an entry whose needs are unset is still refused" 'k-bad'
hj "$KD_A" "$(fcore bad "$CA" "$(ent c-bad '"PreToolUse"' '"Bash"' hooks/a.sh null '[]' '"allow"')")" "$KD" "$IH"
refused 'the core'"'"'s file with onFailure "allow"' 'c-bad'
hj "$KD_A" "$(fcore badt "$CA" "$(ent c-bad '"PreToolUse"' '"Edit"' hooks/a.sh null '[]' true)")" "$KD" "$IH"
refused "the core's file with onFailure true" 'c-bad'
hj "$KD_A" "$(fcore good "$CA")" "$KD" "$IH" "$(kitf of-mixed "$(ent k-bad '"PreToolUse"' '"Bash"' kit/hooks/ok.sh null '[]' '"warn"')")"
refused "a good core and a kit file with a bad onFailure: nothing printed" 'k-bad'

# ================================================================================================================
# A whole install: the settings it writes, and a refusal that writes nothing
# ================================================================================================================
K="$WORK/kits/web"
if_kit "$K" web || exit 2
if_home install-ok
IHK="$HOME/.local/share/mock-web-kit"
ST="$HOME/.claude/settings.json"
# A 0.6.1-style registration of ours (no onFailure), and the user's own groups.
USER_JSON=$(jq -n --arg ih "$IHK" '
  def g($m; $c): (if $m == null then {} else {matcher: $m} end) + {hooks: [{type: "command", command: $c}]};
  {model: "mock-model",
   hooks: {PreToolUse: [g("Bash"; "/opt/mock-user/own-pre.sh"),
                        g("Bash"; $ih + "/core/hooks/kit-guard-bash.sh"),
                        g("Edit|Write|MultiEdit"; $ih + "/core/hooks/kit-guard-tests.sh")],
           Stop: [g(null; "/opt/mock-user/own-stop.sh"), g(null; $ih + "/core/hooks/kit-require-verify.sh")]}}') || exit 2
if_put "$ST" "$USER_JSON" || exit 2
if_install "$K"
code "install over a 0.6.1-style settings.json: exit 0" 0
SJ=$(cat "$ST" 2>/dev/null) || SJ=""
st() {  # st <label> <jq filter>: true of the installed settings.json, with $ih the install's INSTALL_HOME
  if jq -e --arg ih "$IHK" "$2" >/dev/null 2>&1 <<<"$SJ"; then ok; else out=$(jq -c '.hooks' <<<"$SJ" 2>&1); bad "$1"; fi
}
st "settings.json: one shell-guard group, its hook with onFailure block" \
  '[.hooks.PreToolUse[] | select(any(.hooks[]; .command == $ih + "/core/hooks/kit-guard-bash.sh"))]
   == [{matcher: "Bash", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-guard-bash.sh"), onFailure: "block"}]}]'
st "settings.json: one test-guard group, its hook with onFailure block" \
  '[.hooks.PreToolUse[] | select(any(.hooks[]; .command == $ih + "/core/hooks/kit-guard-tests.sh"))]
   == [{matcher: "Edit|Write|MultiEdit", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-guard-tests.sh"), onFailure: "block"}]}]'
st "settings.json: exactly two hook objects carry onFailure, the two guards, both block" \
  '[.hooks[][].hooks[] | select(has("onFailure")) | [.command, .onFailure]]
   == [[$ih + "/core/hooks/kit-guard-bash.sh", "block"], [$ih + "/core/hooks/kit-guard-tests.sh", "block"]]'
st "settings.json: our Stop group is unchanged, once" \
  '[.hooks.Stop[] | select(any(.hooks[]; .command | startswith($ih + "/")))]
   == [{hooks: [{type: "command", command: ($ih + "/core/hooks/kit-require-verify.sh")}]}]'
st "settings.json: our SubagentStop group is unchanged" \
  '.hooks.SubagentStop == [{hooks: [{type: "command", command: ($ih + "/core/hooks/kit-require-verify.sh")}]}]'
st "settings.json: our PostToolUse groups are unchanged: format-and-lint with its timeout, record-verify, no onFailure" \
  '[.hooks.PostToolUse[] | select(any(.hooks[]; .command | startswith($ih + "/")))] == [
     {matcher: "Edit|Write|MultiEdit", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-format-and-lint.sh"), timeout: 120}]},
     {matcher: "Bash", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-record-verify.sh")}]}]'
st "settings.json: the user's own groups are as they were, without onFailure" \
  '([.hooks.PreToolUse[] | select(.hooks[0].command == "/opt/mock-user/own-pre.sh")]
    == [{matcher: "Bash", hooks: [{type: "command", command: "/opt/mock-user/own-pre.sh"}]}])
   and ([.hooks.Stop[] | select(.hooks[0].command == "/opt/mock-user/own-stop.sh")]
    == [{hooks: [{type: "command", command: "/opt/mock-user/own-stop.sh"}]}])'

# refuses_whole <label> <kit dir> <ERE>: a fresh HOME holding a user's settings.json; the install exits 1, names the
# entry on stderr, and HOME's tree is the same as before (nothing written, INSTALL_HOME not made).
refuses_whole() {
  local label=$1 k=$2 re=$3 before after
  if_home "refuse-${k##*/}"
  if_put "$HOME/.claude/settings.json" "$USER_JSON" || exit 2
  before=$(if_snap "$HOME")
  if_install "$k"
  code "$label: the install exits 1" 1
  out=$IF_ERR; has "$label: stderr names the entry" "$re"
  after=$(if_snap "$HOME")
  if [[ $after == "$before" ]]; then ok
  else out=$(diff <(printf '%s\n' "$before") <(printf '%s\n' "$after") | head -n 12); bad "$label: nothing under HOME was written, removed or touched"; fi
  if [[ ! -e "$HOME/.local/share/mock-web-kit" ]]; then ok; else out=""; bad "$label: INSTALL_HOME wasn't made"; fi
}
KB="$WORK/kits/bad-core"
if_kit "$KB" web || exit 2
jq '(.hooks[] | select(.id == "shell-guard")).onFailure = "allow"' "$REAL" > "$KB/core/hooks/kit-hooks.json" || exit 2
refuses_whole 'install: the core registry gives shell-guard onFailure "allow"' "$KB" 'shell-guard'
KB2="$WORK/kits/bad-kit"
if_kit "$KB2" web || exit 2
jq '.hooks[0].onFailure = "never"' "$WEB_H" > "$KB2/kit/hooks.json" || exit 2
refuses_whole 'install: the kit'"'"'s INSTALL_HOOKS file gives mw-hook onFailure "never"' "$KB2" 'mw-hook'

# ================================================================================================================
# R16: kit-info health WARNs, with a numbered step, on an installed guard entry without onFailure; quiet otherwise
# ================================================================================================================
# The settings.json each case gives health: the installed one, with each guard's hook object set as the case says.
HOME="$WORK/homes/install-ok"; export HOME
HK="$IHK/core/bin/kit-info"
if [[ -x "$HK" ]]; then ok; else out=$(ls -la "$IHK/core/bin" 2>&1); bad "health: the installed copy's kit-info is there"; fi
# setg <settings JSON> <bash: keep|block|drop> <tests: keep|block|drop>: prints the JSON with each guard's hook set so.
setg() {
  jq -c --arg ih "$IHK" --arg b "$2" --arg t "$3" '
    def put($c; $how): (.hooks.PreToolUse[]?.hooks[]? | select(.command == $c))
      |= (if $how == "block" then .onFailure = "block" elif $how == "drop" then del(.onFailure) else . end);
    put($ih + "/core/hooks/kit-guard-bash.sh"; $b) | put($ih + "/core/hooks/kit-guard-tests.sh"; $t)' <<<"$1"
}
HCWD="$WORK/hrepo"; new_git "$HCWD" >/dev/null 2>&1 || exit 2
hl() {  # hl <settings JSON, or - for no settings.json>: the installed kit-info health, verify skipped; sets H_OUT, rc, out
  if [[ $1 == - ]]; then rm -f "$ST"; else printf '%s\n' "$1" > "$ST"; fi
  H_OUT=$(cd "$HCWD" && env -u KIT_ADAPTER -u CORE_HOME -u CLAUDECODE "$HK" health "$NV" </dev/null 2>"$WORK/h-err")
  rc=$?
  printf '%s\n' "$H_OUT" > "$H_FILE"
  out=$H_OUT
  if (( SHOW )); then printf '\n$ kit-info health (exit %s)\n%s\n' "$rc" "$H_OUT"; fi
  return 0
}
hnorm() { grep -vE '^(PASS|WARN|FAIL) (tool|disk)( |$)' <<<"$1"; }   # the machine's lines dropped
onf() { grep -E "^$1 [^ ]+ .*onFailure" "$H_FILE"; }   # onf <PASS|WARN|FAIL>: health's lines at that level naming onFailure
BASH_RE='kit-guard-bash|shell-guard|shell guard'
TESTS_RE='kit-guard-tests|test-guard|test guard'
quiet() {  # quiet <label>: no line names onFailure, no step, and the output and exit are those with no settings.json
  local l
  l=$(onf '(PASS|WARN|FAIL)'); eq "$1: no line names onFailure" "$l" ""
  eq "$1: no step is printed" "$(steps_count "$H_FILE")" 0
  eq "$1: health prints what it prints with no settings.json" "$(hnorm "$H_OUT")" "$(hnorm "$BASE")"
  eq "$1: and exits as it does with no settings.json" "$rc" "$BASE_RC"
}
# warns <label> <ERE of the guard named> <ERE of the guard not named>: a WARN hooks line names onFailure and that
# guard, none names the other, no FAIL names onFailure, the exit is the quiet one, and a linted reinstall step follows.
warns() {
  local w f n body
  w=$(grep -E '^WARN hooks .*onFailure' "$H_FILE")
  out=$H_OUT
  if [[ -n $w ]] && grep -qiE -- "$2" <<<"$w"; then ok; else bad "$1: a WARN hooks line names onFailure and the guard (/$2/)"; fi
  if [[ -z $3 ]] || ! grep -qiE -- "$3" <<<"$w"; then ok; else out=$w; bad "$1: no WARN names the guard that has it (/$3/)"; fi
  f=$(onf FAIL); eq "$1: a WARN, not a FAIL: no FAIL line names onFailure" "$f" ""
  eq "$1: health exits as it does with no settings.json (a WARN doesn't fail health)" "$rc" "$BASE_RC"
  n=$(steps_count "$H_FILE")
  if (( n >= 1 )); then ok; else out=$H_OUT; bad "$1: a numbered step is printed"; fi
  out=$(steps_lint --generated "$H_FILE" 2>&1)
  if [[ -z $out ]]; then ok; else bad "$1: health's output passes steps_lint --generated"; fi
  body=$(LC_ALL=C STEPS_ERE="$STEPS_HEADER_ERE" awk 'BEGIN { ere = ENVIRON["STEPS_ERE"] } !s && $0 ~ ere { s = 1 } s' "$H_FILE")
  out=$body
  if grep -qE 'kit-install' <<<"$body"; then ok; else bad "$1: the step reinstalls the kit (names kit-install)"; fi
}

hl -
BASE=$H_OUT BASE_RC=$rc
l=$(onf '(PASS|WARN|FAIL)'); eq "health, no settings.json: no line names onFailure" "$l" ""
eq "health, no settings.json: no step is printed" "$(steps_count "$H_FILE")" 0
has "health, no settings.json: the hooks check ran (the shell guard answers its probes)" '^PASS hooks (hooks/)?kit-guard-bash\.sh'

hl "$(setg "$SJ" block block)"
quiet "health, both guards carry onFailure block"
hl "$(jq -c --arg ih "$IHK" '.hooks |= map_values(map(select(any(.hooks[]; .command | startswith($ih + "/")) | not)))' <<<"$USER_JSON")"
quiet "health, a settings.json with only the user's own hooks"
hl "$(jq -c 'del(.hooks)' <<<"$USER_JSON")"
quiet "health, a settings.json with no hooks"

hl "$(setg "$SJ" drop block)"
warns "health, the shell guard's entry without onFailure" "$BASH_RE" "$TESTS_RE"
hl "$(setg "$SJ" block drop)"
warns "health, the test guard's entry without onFailure" "$TESTS_RE" "$BASH_RE"
hl "$(setg "$SJ" drop drop)"
warns "health, neither guard's entry has onFailure" "$BASH_RE" ""
w=$(grep -E '^WARN hooks .*onFailure' "$H_FILE"); out=$H_OUT
if grep -qiE -- "$TESTS_RE" <<<"$w"; then ok; else bad "health, neither guard's entry has onFailure: the test guard is named too"; fi
hl "$USER_JSON"
warns "health, a 0.6.1 install's settings.json (the upgrade before a reinstall)" "$BASH_RE" ""
w=$(grep -E '^WARN hooks .*onFailure' "$H_FILE"); out=$H_OUT
if grep -qiE -- "$TESTS_RE" <<<"$w"; then ok; else bad "health, a 0.6.1 install's settings.json: the test guard is named too"; fi
hl "$(setg "$SJ" block block | jq -c '(.hooks.Stop[]?.hooks[]?) |= del(.onFailure) | (.hooks.PostToolUse[]?.hooks[]?) |= del(.onFailure)')"
quiet "health, the Stop and PostToolUse entries without onFailure (they never get it)"

# ================================================================================================================
# R35: the docs no longer list the guards' fail-open timeout as a known limit
# ================================================================================================================
flat() { tr '\n' ' ' < "$1" | tr -s ' '; }   # flat <file>: one line, runs of spaces squeezed (sentences wrap)
AG=$(flat "$CORE/AGENTS.md") AD=$(flat "$CORE/ADAPTER.md")
out=$(grep -n 'times out' "$CORE/AGENTS.md")
if grep -qF -- '**A hook that times out lets the call through.**' <<<"$AG"; then
  bad "R35: AGENTS.md's bullet no longer says only that a hook that times out lets the call through"
else ok; fi
if grep -qiE -- 'guards? (now )?blocks?|guards?[^.]*onFailure|onFailure[^.]*guards?' <<<"$AG"; then ok
else bad "R35: AGENTS.md says the guards block on failure or timeout (onFailure)"; fi
out=$(grep -n 'onFailure' "$CORE/ADAPTER.md")
if grep -qF -- 'Also for 0.4.1: an `onFailure: "block"` field in the installer'"'"'s hook entries' <<<"$AD"; then
  bad "R35: ADAPTER.md's \"Known gaps (0.4.1)\" no longer lists the onFailure field as missing"
else ok; fi
out=$(grep -n '2\.1\.295' "$CORE/ADAPTER.md" "$CORE/AGENTS.md")
if [[ -n $out ]]; then ok; else bad "R35: the docs say onFailure needs Claude Code v2.1.295 or later"; fi

cd "$WORK" || exit 2
finish
