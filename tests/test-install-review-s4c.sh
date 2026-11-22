#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # child-bash bodies, jq programs and the literal $HOME/ form are single-quoted on purpose
# shellcheck disable=SC2088  # a literal ~/ is synthetic data: adapter values and settings entries keep it
# shellcheck disable=SC2034  # "out" is read by the harness's has/hasnt/code helpers
# shellcheck disable=SC2154  # rc, IF_OUT, IF_ERR and WORK are set by the sourced fixtures
# core-install T20: the S4b review's F3, F4 and F5 (core-install D-4: A, D-7: A, D-5: A), and R7's KIT_NAME match
# (S4b's F8 fix), each from the review's repro (r5, r7, r8, r9). R7 [PROPERTY], R22, R26, R27 [PROPERTY]. Every case
# runs under a throwaway HOME (tests/lib.sh, tests/install-fixtures.sh), with stubs first on PATH, never the real
# HOME, bwrap or network. Synthetic data only. Needs no git history. New file: the earlier install tests are locked.
#
# The contract (later tasks call these as written here; the signatures are unchanged from T3, T5 and T6):
#   ki_safe_dir <dir> [<install_bin> [<kit_name>]]                         (lib/install/common.sh)
#     Exit 0 when <dir> may be replaced by an install, else 1 with the reason on stderr. On top of T3's and S4b's
#     refusals, it refuses a <dir> that is, holds or is inside ~/.claude/agents, ~/.claude/skills or, when <kit_name>
#     is given, ~/.config/<kit_name>, each compared resolved (symlinks followed, as for the shared directories). A
#     sibling with a longer name (~/.config/<kit_name>-old) is not refused for that. With <kit_name>, an existing
#     install is replaced only when its kit/adapter.conf's KIT_NAME (read as text, quotes stripped) is <kit_name>.
#   ki_hooks_json <core_dir> <kit_dir> <install_home> [<kit_hooks_file>]   (lib/install/hooks.sh)
#     As T5's header says, except the command: the absolute path <install_home>/core/<script> (or <install_home>/<script>
#     for the kit's) is written bare when every character of it is in [A-Za-z0-9._/+@-], and otherwise as the path in
#     single quotes, '<path>', nothing else added. The installer refuses, in its check phase (exit 1, nothing
#     written), an INSTALL_HOME (or a HOME it sits under) that holds a single quote.
#   lib/install/settings.jq                                                 (jq -s, .[0] older, .[1] newer; $own, $rm)
#     $rm (INSTALL_SETTINGS_REMOVE) is applied to .[0], the user's settings, before the union, so nothing in .[1] (the
#     core's base, the kit's INSTALL_SETTINGS, the generated layer) can be removed. A hook group is ours when every
#     command, bare or single-quoted, starts with one of $own's prefixes (absolute or the literal $HOME/ form).
#
# The cases:
#   - r5 (F3, R26, R27): remove items naming the base's Read(~/.ssh/**), the generated Edit denies, the kit layer's
#     deny, excludedCommands entry and the base's allow leave each in --print-settings and in the installed settings;
#     an entry only in the user's file is still removed; an entry in both the user's file and a layer stays, once;
#     [PROPERTY] over seeded lists, settings.jq's result is exactly the layers' entries plus the user's minus $rm;
#   - r9 (F5, R7): INSTALL_HOME is, is inside, or (through a symlink) holds ~/.config/<KIT_NAME>, ~/.claude/agents or
#     ~/.claude/skills: ki_safe_dir refuses each, and the installer exits 1 and leaves HOME as it was (both mocks for
#     the config dir); a refused attempt after an install, then a normal reinstall, leave deny-commands,
#     allow-commands and the manifest byte-identical;
#   - r8 (R7, S4b F8): an INSTALL_HOME holding another kit's install exits 1 and leaves HOME as it was, both ways
#     round; ki_safe_dir with a KIT_NAME that matches (bare or quoted) accepts, another refuses;
#   - r7 (F4, R22, R26): ki_hooks_json over every printable character in INSTALL_HOME quotes exactly the paths holding
#     one outside [A-Za-z0-9._/+@-]; with a space in HOME every registered command is the single-quoted path, the
#     shell sees one word that is the script, the shell guard and a kit hook run (not 126 or 127), and a second install
#     leaves one group per hook and settings.json byte-identical; without one (and with + and @ in HOME) every command
#     is the bare path, byte for byte; ours drops the user's stale quoted and $HOME/ registrations under INSTALL_HOME
#     and keeps the user's own; a HOME or an INSTALL_HOME holding a ' exits 1 and leaves HOME as it was.
set -uo pipefail
CORE_T=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib.sh
. "$CORE_T/tests/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE_T/tests/install-fixtures.sh"
if_setup

WEB_IH=.local/share/mock-web-kit WS_IH=.local/share/mock-workspace-home
HOOKS_CORE=$CORE_T/hooks/kit-hooks.json HOOKS_WEB=$CORE_T/tests/mocks/web/kit/hooks.json
SQ="'"   # the single quote, passed to jq as $sq

# want <install_home> <none|auto>: the commands R22 registers for the web mock (every needs key set), in order: the
# core's entries, then the kit's. auto quotes as D-7 says; none leaves every path bare.
want() {
  jq -cn --slurpfile c "$HOOKS_CORE" --slurpfile k "$HOOKS_WEB" --arg ih "$1" --arg mode "$2" --arg sq "$SQ" '
    def q: if $mode == "auto" and test("[^A-Za-z0-9._/+@-]") then $sq + . + $sq else . end;
    [($c[0].hooks[] | $ih + "/core/" + .script | q), ($k[0].hooks[] | $ih + "/" + .script | q)] | sort'
}
# ourcmds <settings file> <install_home>: every registered command that names <install_home>, sorted, as JSON.
ourcmds() {
  jq -c --arg ih "$2" '[.hooks[]?[]?.hooks[]?.command | select(type == "string" and contains($ih + "/"))] | sort' "$1"
}
# words <command>: how a shell splits it, each word in [ ].
words() { bash -c "printf '[%s]' $1" 2>&1; }
# snapchk <label> <before>: HOME's tree now matches <before>.
snapchk() {
  local now
  now=$(if_snap "$HOME")
  if [[ $now == "$2" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$now") | head -n 20); bad "$1"; fi
}
# seedhome: a HOME with a user settings file and a file of the user's own, so a snapshot has something to lose.
seedhome() {
  if_put "$HOME/.claude/settings.json" '{"model": "mock-model", "permissions": {"deny": ["Read(~/user-private/**)"]}}'
  if_put "$HOME/notes/user-file.txt" 'synthetic user data'
}
# sd <kit_name or -> <dir>: ki_safe_dir <dir> ~/.local/bin [<kit_name>] in a child bash, under the current HOME.
sd() {
  local n=$1 d=$2
  out=$(bash -c 'set -uo pipefail; . "$1/lib/install/common.sh"
    if [[ $3 == - ]]; then ki_safe_dir "$2" "~/.local/bin"; else ki_safe_dir "$2" "~/.local/bin" "$3"; fi' \
    _ "$CORE_T" "$d" "$n" 2>&1); rc=$?
}
# fakeinstall <dir> <kit_name>: what ki_safe_dir takes for an earlier install of <kit_name>.
fakeinstall() {
  if_put "$1/core/VERSION" '0.0.0-synthetic'
  if_put "$1/kit/adapter.conf" "KIT_NAME=$2"
}

# ---- r5 (F3): INSTALL_SETTINGS_REMOVE applies to the user's file only -------------------------------------------------
LAYER_KEEP=('permissions.deny|Read(~/.ssh/**)' 'permissions.deny|Edit(~/.local/share/mock-web-kit/**)'
  'permissions.deny|Edit(~/.config/mock-web-kit/**)' 'permissions.deny|Read(~/.config/mock-cloud/**)'
  'sandbox.excludedCommands|mockcli' 'permissions.allow|Bash(agent-verify *)')
RMLINES=()
for i in "${LAYER_KEEP[@]}"; do RMLINES+=("INSTALL_SETTINGS_REMOVE=$i"); done
RMLINES+=('INSTALL_SETTINGS_REMOVE=permissions.deny|Read(~/user-only/**)')
K5=$WORK/kit-r5
if_kit "$K5" web "${RMLINES[@]}"
# count_entry <json> <dotted path> <entry>: how many times <entry> is in that list.
count_entry() { jq --arg p "$2" --arg e "$3" '[getpath($p | split(".")) // [] | .[] | select(. == $e)] | length' <<<"$1"; }

if_home r5-none
if_install "$K5" --print-settings
code "r5: --print-settings with no user file (the remove items are accepted)" 0
S=$IF_OUT
for i in "${LAYER_KEEP[@]}"; do
  n=$(count_entry "$S" "${i%%|*}" "${i#*|}") || n=x
  out="${i%%|*}: $(jq -c --arg p "${i%%|*}" 'getpath($p | split("."))' <<<"$S")"
  [[ $n == 1 ]] && ok || bad "r5 (D-4): a remove item can't drop the layers' ${i#*|} (no user file)"
done

if_home r5-user
jq -n '{permissions: {deny: ["Read(~/user-only/**)", "Read(~/.ssh/**)", "Read(~/user-keep/**)"],
                      allow: ["Bash(user-tool *)", "Bash(agent-verify *)"]},
        sandbox: {excludedCommands: ["mock-old-cli", "user-cli", "mockcli"]}}' > "$WORK/r5-user.json"
if_put "$HOME/.claude/settings.json" "$(cat "$WORK/r5-user.json")"
if_install "$K5" --print-settings
code "r5: --print-settings over a user file" 0
S=$IF_OUT
for i in "${LAYER_KEEP[@]}"; do
  n=$(count_entry "$S" "${i%%|*}" "${i#*|}") || n=x
  out="${i%%|*}: $(jq -c --arg p "${i%%|*}" 'getpath($p | split("."))' <<<"$S")"
  [[ $n == 1 ]] && ok || bad "r5 (D-4): ${i#*|} is in the result once, though the user's file also had some and a remove item names it"
done
out=$(jq -c '{deny: .permissions.deny, allow: .permissions.allow, ex: .sandbox.excludedCommands}' <<<"$S")
[[ $(count_entry "$S" permissions.deny 'Read(~/user-only/**)') == 0 ]] && ok || bad "r5: an entry only in the user's file is still removed"
[[ $(count_entry "$S" sandbox.excludedCommands mock-old-cli) == 0 ]] && ok || bad "r5: the mock's own remove item still removes the user's mock-old-cli"
[[ $(count_entry "$S" permissions.deny 'Read(~/user-keep/**)') == 1 ]] && ok || bad "r5: a user entry no item names is kept"
[[ $(count_entry "$S" sandbox.excludedCommands user-cli) == 1 ]] && ok || bad "r5: the user's user-cli is kept"
[[ $(count_entry "$S" permissions.allow 'Bash(user-tool *)') == 1 ]] && ok || bad "r5: the user's allow is kept"

# [PROPERTY] R27 with D-4: for seeded user lists and remove items, settings.jq gives exactly the layers' entries plus
# the user's minus the removed ones, list by list.
JQF=$CORE_T/lib/install/settings.jq
LAY='{"permissions": {"allow": ["L-allow-1", "L-allow-2"], "deny": ["L-deny-1", "L-deny-2", "L-deny-3"], "ask": ["L-ask-1"]},
      "sandbox": {"excludedCommands": ["L-ex-1"], "network": {"allowedDomains": ["l.mock.invalid"]}}}'
printf '%s\n' "$LAY" > "$WORK/p-lay.json"
# The pool, per list: the layer's entries (L-...) and the user's own (U-...).
POOL=('permissions.allow|L-allow-1 L-allow-2 U-a-1 U-a-2 U-a-3' 'permissions.deny|L-deny-1 L-deny-2 L-deny-3 U-d-1 U-d-2'
  'permissions.ask|L-ask-1 U-k-1 U-k-2' 'sandbox.excludedCommands|L-ex-1 U-x-1 U-x-2'
  'sandbox.network.allowedDomains|l.mock.invalid u1.mock.invalid u2.mock.invalid')
RANDOM=2020
pfail=0
for ((c = 0; c < 40; c++)); do
  rows=""
  for pl in "${POOL[@]}"; do
    for e in ${pl#*|}; do
      (( RANDOM % 2 )) && rows+="u ${pl%%|*} $e"$'\n'
      (( RANDOM % 3 == 0 )) && rows+="r ${pl%%|*} $e"$'\n'
    done
  done
  pair=$(printf '%s' "$rows" | jq -cRn '[inputs | select(length > 0) | split(" ")] as $x
    | {u: (reduce ($x[] | select(.[0] == "u")) as $y ({}; setpath($y[1] | split("."); (getpath($y[1] | split(".")) // []) + [$y[2]]))),
       r: [$x[] | select(.[0] == "r") | {path: (.[1] | split(".")), value: .[2]}]}') || exit 2
  user=$(jq -c .u <<<"$pair") || exit 2
  rmj=$(jq -c .r <<<"$pair") || exit 2
  printf '%s\n' "$user" > "$WORK/p-user.json"
  got=$(jq -s --argjson own '[]' --argjson rm "$rmj" -f "$JQF" "$WORK/p-user.json" "$WORK/p-lay.json" 2>&1) || got="jq failed: $got"
  verdict=$(jq -n --argjson g "$got" --argjson u "$user" --argjson l "$LAY" --argjson rm "$rmj" '
    ["permissions.allow", "permissions.deny", "permissions.ask", "sandbox.excludedCommands",
     "sandbox.network.allowedDomains"] | map(split(".")) | all(.[]; . as $p
      | (($u | getpath($p)) // []) as $ue | (($l | getpath($p)) // []) as $le
      | ([$rm[] | select(.path == $p) | .value]) as $r
      | (($g | getpath($p)) // [] | unique) == ((($ue - $r) + $le) | unique))' 2>/dev/null) || verdict=error
  if [[ $verdict != true ]]; then
    pfail=$((pfail + 1))
    (( pfail == 1 )) && out="case $c"$'\n'"user: $user"$'\n'"rm: $rmj"$'\n'"got: $got"
  fi
done
(( pfail == 0 )) && ok || bad "r5 [PROPERTY] R27/D-4: settings.jq is the layers plus the user's lists minus \$rm ($pfail of 40 seeded cases wrong)"

# ---- r9 (F5): the installer's own directories are never INSTALL_HOME --------------------------------------------------
if_home sd-r9
for d in '~/.config/mock-web-kit' '~/.config/mock-web-kit/inner' '~/.claude/agents' '~/.claude/agents/x' \
  '~/.claude/skills' '~/.claude/skills/x/y'; do
  sd mock-web-kit "$d"
  [[ $rc == 1 ]] && ok || bad "r9 R7: ki_safe_dir refuses $d (is or is inside an installer directory; exit $rc)"
done
for d in '~/.config/mock-web-kit-old' "~/$WEB_IH" '~/.config/another-kit'; do
  sd mock-web-kit "$d"
  [[ $rc == 0 ]] && ok || bad "r9 R7: ki_safe_dir still accepts $d (exit $rc)"
done
# "holds", through a symlink: an earlier install of this kit that holds the real config, skills or agents directory.
for what in config skills agents; do
  if_home "sd-holds-$what"
  fakeinstall "$HOME/dots/kit" mock-web-kit
  mkdir -p "$HOME/dots/kit/inner" "$HOME/.config" "$HOME/.claude"
  sd mock-web-kit '~/dots/kit'
  [[ $rc == 0 ]] && ok || bad "r9 holds ($what): control, the earlier install is accepted before the link exists (exit $rc)"
  case $what in
    config) ln -s "$HOME/dots/kit/inner" "$HOME/.config/mock-web-kit" ;;
    skills) ln -s "$HOME/dots/kit/inner" "$HOME/.claude/skills" ;;
    agents) ln -s "$HOME/dots/kit/inner" "$HOME/.claude/agents" ;;
  esac
  sd mock-web-kit '~/dots/kit'
  [[ $rc == 1 ]] && ok || bad "r9 R7: ki_safe_dir refuses an INSTALL_HOME that holds the resolved $what directory (exit $rc)"
done
# "is inside", through a symlink: ~/.claude/skills links to a directory elsewhere under HOME.
if_home sd-inside-link
mkdir -p "$HOME/dots/skills" "$HOME/.claude"
ln -s "$HOME/dots/skills" "$HOME/.claude/skills"
sd mock-web-kit '~/dots/skills/kit'
[[ $rc == 1 ]] && ok || bad "r9 R7: ki_safe_dir refuses an INSTALL_HOME inside the resolved ~/.claude/skills (exit $rc)"

# The installer: each exits 1 and HOME is as it was.
for c in 'web|~/.config/mock-web-kit' 'web|~/.config/mock-web-kit/inner' 'web|~/.claude/agents/x' 'web|~/.claude/skills' \
  'web|~/.claude/agents' 'workspace|~/.config/mock-workspace-kit'; do
  mock=${c%%|*} ih=${c#*|}
  if_home r9-inst
  seedhome
  K=$WORK/kit-r9; rm -rf "$K"
  if_kit "$K" "$mock" "INSTALL_HOME=$ih"
  before=$(if_snap "$HOME")
  if_install "$K"
  out="$mock INSTALL_HOME=$ih: exit $rc"$'\n'"$IF_ERR"
  [[ $rc == 1 ]] && ok || bad "r9 ($mock): INSTALL_HOME=$ih is refused with exit 1"
  snapchk "r9 ($mock): INSTALL_HOME=$ih writes nothing under HOME" "$before"
done
# After a normal install: a refused attempt, then a reinstall, leave the policy files and the manifest as they were.
if_home r9-after
K=$WORK/kit-r9-normal K2=$WORK/kit-r9-cfg
rm -rf "$K" "$K2"
if_kit "$K" web
if_kit "$K2" web 'INSTALL_HOME=~/.config/mock-web-kit'
if_install "$K"
code "r9: a normal install" 0
CFG=$HOME/.config/mock-web-kit
printf 'mock-danger-cli *\n' >> "$CFG/deny-commands"
printf 'mock-safe-cli *\n' >> "$CFG/allow-commands"
pol=$(sha256sum "$CFG/deny-commands" "$CFG/allow-commands" "$CFG/installed.sha256" 2>&1)
before=$(if_snap "$HOME")
if_install "$K2"
out="exit $rc"$'\n'"$IF_ERR"
[[ $rc == 1 ]] && ok || bad "r9: INSTALL_HOME=~/.config/mock-web-kit is refused after an install"
snapchk "r9: the refused attempt writes nothing under HOME" "$before"
if_install "$K"
code "r9: a second normal install" 0
now=$(sha256sum "$CFG/deny-commands" "$CFG/allow-commands" "$CFG/installed.sha256" 2>&1)
eq "r9: deny-commands, allow-commands and the manifest are as they were" "$now" "$pol"

# ---- r8 (R7, S4b F8): another kit's install is never replaced ---------------------------------------------------------
for c in "web|workspace|$WEB_IH" "workspace|web|$WS_IH"; do
  IFS='|' read -r a b ih <<<"$c"
  if_home "r8-$a"
  seedhome
  A=$WORK/kit-r8a B=$WORK/kit-r8b
  rm -rf "$A" "$B"
  if_kit "$A" "$a"
  if_kit "$B" "$b" "INSTALL_HOME=~/$ih"
  if_install "$A"
  code "r8: kit $a installs" 0
  before=$(if_snap "$HOME")
  if_install "$B"
  out="kit $b into kit $a's ~/$ih: exit $rc"$'\n'"$IF_ERR"
  [[ $rc == 1 ]] && ok || bad "r8 R7: kit $b is refused kit $a's install with exit 1"
  snapchk "r8 R7: kit $b's refused install removes and writes nothing under HOME" "$before"
done
if_home sd-r8
fakeinstall "$HOME/inst/other" another-kit
fakeinstall "$HOME/inst/same" mock-web-kit
if_put "$HOME/inst/quoted/core/VERSION" '0.0.0-synthetic'
if_put "$HOME/inst/quoted/kit/adapter.conf" '# synthetic' 'KIT_NAME="mock-web-kit"'
sd mock-web-kit '~/inst/other'
[[ $rc == 1 ]] && ok || bad "r8 R7: ki_safe_dir refuses another kit's install (exit $rc)"
sd mock-web-kit '~/inst/same'
[[ $rc == 0 ]] && ok || bad "r8 R7: ki_safe_dir accepts the same kit's install (exit $rc)"
sd mock-web-kit '~/inst/quoted'
[[ $rc == 0 ]] && ok || bad "r8 R7: ki_safe_dir accepts the same kit's install with a quoted KIT_NAME (exit $rc)"

# ---- r7 (F4): hook commands a shell can run --------------------------------------------------------------------------
# ki_hooks_json over every printable character but the single quote: quoted exactly when one is outside the set.
WEBK=$CORE_T/tests/mocks/web
CHARS=()
for ((i = 32; i < 127; i++)); do
  printf -v ch '%b' "\\0$(printf '%03o' "$i")"
  [[ $ch == "'" ]] || CHARS+=("$ch")
done
hj=$(KIT_ADAPTER="$WEBK/kit/adapter.conf" bash -c 'set -uo pipefail; . "$1/lib/adapter.sh"; . "$1/lib/install/hooks.sh"
  core=$1 kit=$2; shift 2
  for c in "$@"; do
    o=$(ki_hooks_json "$core" "$kit" "/mock/a${c}b/ih" "$kit/kit/hooks.json" 2>/dev/null) || o=REFUSED
    printf "%s\n" "$o" | jq -c . 2>/dev/null || printf "UNPARSED\n"
  done' _ "$CORE_T" "$WEBK" "${CHARS[@]}" 2>&1)
mapfile -t HJ <<<"$hj"
if (( ${#HJ[@]} == ${#CHARS[@]} )); then ok; else out=$hj; bad "r7: ki_hooks_json answered once per character (${#HJ[@]} of ${#CHARS[@]})"; fi
qfail="" bfail=""
for ((i = 0; i < ${#CHARS[@]}; i++)); do
  ch=${CHARS[i]} ih="/mock/a${CHARS[i]}b/ih"
  w=$(want "$ih" auto)
  g=$(jq -c '[.hooks[][] | .hooks[].command] | sort' <<<"${HJ[i]:-}" 2>/dev/null) || g=error
  if [[ $g != "$w" ]]; then
    if [[ $ch == [A-Za-z0-9._/+@-] ]]; then bfail+="[$ch]"; else qfail+="[$ch]"; fi
  fi
done
out="characters wrongly bare or quoted: $qfail"
[[ -z $qfail ]] && ok || bad "r7 R22: a path holding a character outside [A-Za-z0-9._/+@-] is single-quoted"
out="characters wrongly quoted: $bfail"
[[ -z $bfail ]] && ok || bad "r7 R22: a path of [A-Za-z0-9._/+@-] only (here + and @ among them) stays bare"

# A space in HOME: the installer registers quoted commands a shell runs.
if_home "r7 with space"
IH7="$HOME/$WEB_IH"
K=$WORK/kit-r7
rm -rf "$K"; if_kit "$K" web
printf '#!/usr/bin/env bash\nprintf "reached %%s\\n" "${0##*/}" >> "%s"\nexit 0\n' "$WORK/r7-trace" > "$K/kit/hooks/mw-hook.sh"
chmod 755 "$K/kit/hooks/mw-hook.sh"
jq -n '{hooks: {PreToolUse: [{matcher: "Bash", hooks: [{type: "command", command: "/mock/user/own-hook.sh"}]}]}}' \
  > "$WORK/r7-user.json"
if_put "$HOME/.claude/settings.json" "$(cat "$WORK/r7-user.json")"
if_install "$K"
code "r7: the install with a space in HOME" 0
ST=$HOME/.claude/settings.json
got=$(ourcmds "$ST" "$IH7") || got=error
w=$(want "$IH7" auto)
out="got: $got"$'\n'"wanted: $w"
[[ $got == "$w" ]] && ok || bad "r7 R22: with a space in HOME every registered command is the single-quoted path"
mapfile -t CMDS < <(jq -r '.[]' <<<"$got" 2>/dev/null)
wfail=""
for cmd in "${CMDS[@]}"; do
  p=${cmd#"'"}; p=${p%"'"}
  [[ $(words "$cmd") == "[$p]" && -x $p ]] || wfail+=" $cmd => $(words "$cmd")"
done
out="split wrongly:$wfail"
[[ ${#CMDS[@]} -gt 0 && -z $wfail ]] && ok || bad "r7: a shell reads each registered command as one word, the executable script"
guard=$(jq -r --arg sq "$SQ" '[.[] | select(endswith("kit-guard-bash.sh" + $sq) or endswith("kit-guard-bash.sh"))][0] // empty' <<<"$got")
payload='{"tool_name":"Bash","tool_input":{"command":"echo hi"},"cwd":"'"$WORK"'"}'
o=$(cd "$WORK" && printf '%s' "$payload" | bash -c "$guard" 2>&1); hrc=$?
out="command: $guard"$'\n'"exit $hrc: $o"
[[ -n $guard && $hrc != 126 && $hrc != 127 ]] && ok || bad "r7: the registered shell guard runs through bash -c (not 126 or 127)"
kh=$(jq -r '[.[] | select(contains("/kit/hooks/mw-hook.sh"))][0] // empty' <<<"$got")
rm -f "$WORK/r7-trace"
o=$(cd "$WORK" && printf '%s' "$payload" | bash -c "$kh" 2>&1); hrc=$?
out="command: $kh"$'\n'"exit $hrc: $o"$'\n'"trace: $(cat "$WORK/r7-trace" 2>&1)"
[[ -n $kh && $hrc == 0 ]] && grep -qx 'reached mw-hook.sh' "$WORK/r7-trace" 2>/dev/null && ok ||
  bad "r7: the kit's registered hook reaches its script through bash -c"
first=$(cat "$ST")
groups1=$(jq -c '.hooks | map_values(length)' "$ST")
if_install "$K"
code "r7: a second install with a space in HOME" 0
groups2=$(jq -c '.hooks | map_values(length)' "$ST")
eq "r7 R26: a second install leaves as many groups per event (ours matched the quoted form)" "$groups2" "$groups1"
n=$(jq --arg sq "$SQ" '[.hooks.PreToolUse[]? | select(any(.hooks[]?.command; endswith("kit-guard-bash.sh" + $sq)))] | length' "$ST")
eq "r7 R26: one shell-guard group after the second install, not two" "$n" 1
n=$(jq '[.hooks.PreToolUse[]? | select(.hooks == [{type: "command", command: "/mock/user/own-hook.sh"}])] | length' "$ST")
eq "r7 R27: the user's own group is still there, once" "$n" 1
[[ $(cat "$ST") == "$first" ]] && ok || { out=$(diff <(printf '%s\n' "$first") "$ST" | head -n 20); bad "r7 R29: the second install leaves settings.json byte-identical"; }

# No space: every command is the bare path, byte for byte; ours drops the user's stale registrations in either form.
if_home r7-bare
IHB="$HOME/$WEB_IH"
K=$WORK/kit-r7b
rm -rf "$K"; if_kit "$K" web
jq -n --arg ih "$IHB" --arg sq "$SQ" '
  def g($cs): {matcher: "Bash", hooks: [$cs[] | {type: "command", command: .}]};
  def q: $sq + . + $sq;
  {hooks: {PreToolUse: [g([$ih + "/core/hooks/old-guard.sh" | q]),
                        g(["$HOME/.local/share/mock-web-kit/core/hooks/old-dollar.sh" | q]),
                        g(["/mock/other dir/user-hook.sh" | q]),
                        g([($ih + "/core/hooks/old-mixed.sh" | q), "/mock/user/also.sh"])],
           Stop: [g([$ih + "/core/hooks/old-stop.sh" | q])]}}' > "$WORK/r7b-user.json"
if_put "$HOME/.claude/settings.json" "$(cat "$WORK/r7b-user.json")"
if_install "$K" --print-settings
code "r7: --print-settings without a space" 0
ST=$WORK/r7b-merged.json
printf '%s\n' "$IF_OUT" > "$ST"
got=$(jq -c --arg ih "$IHB" '[.hooks[]?[]?.hooks[]?.command | select(type == "string" and contains($ih + "/") and (contains("/old-") | not))] | sort' "$ST")
w=$(want "$IHB" none)
eq "r7 R22: without a space every registered command is the bare path, byte for byte" "$got" "$w"
all=$(jq -c '[.hooks[]?[]?.hooks[]?.command]' "$ST")
out=$all
[[ $(jq --arg sq "$SQ" '[.[] | select(endswith("old-guard.sh" + $sq) or endswith("old-stop.sh" + $sq))] | length' <<<"$all") == 0 ]] &&
  ok || bad "r7 R26: ours drops the user's single-quoted registrations under INSTALL_HOME"
[[ $(jq --arg sq "$SQ" '[.[] | select(endswith("old-dollar.sh" + $sq))] | length' <<<"$all") == 0 ]] &&
  ok || bad "r7 R26: ours drops the user's single-quoted \$HOME/ registrations under INSTALL_HOME"
[[ $(jq --arg sq "$SQ" '[.[] | select(. == $sq + "/mock/other dir/user-hook.sh" + $sq)] | length' <<<"$all") == 1 ]] &&
  ok || bad "r7 R27: a user's quoted command outside INSTALL_HOME is kept"
[[ $(jq --arg sq "$SQ" '[.[] | select(endswith("old-mixed.sh" + $sq))] | length' <<<"$all") == 1 ]] &&
  ok || bad "r7 R27: a group that also runs a command elsewhere isn't ours, quoted or not"

# + and @ in HOME stay bare.
if_home 'r7+plus@at'
IHP="$HOME/$WEB_IH"
K=$WORK/kit-r7p
rm -rf "$K"; if_kit "$K" web
if_install "$K" --print-settings
code "r7: --print-settings with + and @ in HOME" 0
printf '%s\n' "$IF_OUT" > "$WORK/r7p-merged.json"
got=$(ourcmds "$WORK/r7p-merged.json" "$IHP")
eq "r7 R22: + and @ in HOME leave every command bare" "$got" "$(want "$IHP" none)"

# A single quote in HOME, or in INSTALL_HOME: exit 1, nothing written.
for c in "HOME|r7-o'quote|" "INSTALL_HOME|r7-ih-quote|~/it's/mock-web-kit"; do
  IFS='|' read -r kind hn ihq <<<"$c"
  if_home "$hn"
  seedhome
  K=$WORK/kit-r7q
  rm -rf "$K"
  if [[ -n $ihq ]]; then if_kit "$K" web "INSTALL_HOME=$ihq"; else if_kit "$K" web; fi
  before=$(if_snap "$HOME")
  if_install "$K" --print-settings
  out="$kind: --print-settings exit $rc"$'\n'"$IF_OUT"$'\n'"$IF_ERR"
  [[ $rc == 1 ]] && ok || bad "r7 R22: a single quote in $kind is refused in the check phase (--print-settings exits 1)"
  if_install "$K"
  out="$kind: exit $rc"$'\n'"$IF_ERR"
  [[ $rc == 1 ]] && ok || bad "r7 R22: a single quote in $kind makes the install exit 1"
  snapchk "r7 R22: a single quote in $kind writes nothing under HOME" "$before"
done

finish
