#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is what the installer's summary prints
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-7-0-overstreet T3 (tasks.md T3; R6, R7, R8; design §2): the installer and SKILL_SHIP's new default, on both
# mocks. Every run is the installer of a scratch kit built from a mock (tests/install-fixtures.sh's if_kit), under a
# throwaway HOME, with stubs first on PATH and no network; the real HOME is never touched and the mocks take no edit.
# A kit with no override is the scratch copy with its SKILL_SHIP line deleted from its adapter.conf (design §2).
#   - fresh (R6, R7): a no-override kit installs ~/.claude/skills/overstreet/SKILL.md (rendered: `name: overstreet`),
#     records it in the manifest, and places no ~/.claude/skills/ship/ (no directory, no manifest line, nothing listed
#     under Kept or Pruned for it).
#   - upgrade (R8): the copy with SKILL_SHIP=ship appended (the old default) installs skills/ship/SKILL.md; the line
#     deleted again, a second install deletes that file and its emptied directory, drops its manifest line, lists
#     ~/.claude/skills/ship/SKILL.md under "Pruned (no longer installed):", and places skills/overstreet/SKILL.md.
#   - edited (R8): the same, with the installed skills/ship/SKILL.md edited between the two installs: the second keeps
#     it byte for byte, keeps its manifest line, lists it under "Kept (edited files it didn't overwrite):" and not under
#     Pruned, and still places skills/overstreet/SKILL.md.
# Passes on its first run: the installer already prunes (R16, no installer change). Synthetic data only; needs no git
# history of this repo. SHOW=1 prints each install's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT CORE_HOME SKILL_SHIP
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }

# ---- helpers ---------------------------------------------------------------------------------------------------------
KD="" MAN="" SK="" AD=""
# mk <name> <mock>: a fresh HOME and a scratch kit, both called <name>, its SKILL_SHIP line deleted; sets the paths
mk() {
  local n=$1 mock=$2
  if_home "$n"
  KD="$WORK/kits/$n" AD="$WORK/kits/$n/kit/adapter.conf" SK="$HOME/.claude/skills"
  MAN="$HOME/.config/mock-$mock-kit/installed.sha256"
  rm -rf "$KD"
  if_kit "$KD" "$mock" || { out=""; bad "$n: the scratch kit is built"; return 1; }
  sed -i '/^SKILL_SHIP=/d' "$AD" || { out=""; bad "$n: the copy's SKILL_SHIP line is deleted"; return 1; }
  out=$(cat "$AD"); hasnt "$n: the copy has no SKILL_SHIP line (no override)" '^[[:space:]]*SKILL_SHIP[[:space:]]*='
}
# skill_ship <label> <want>: what the scratch kit's own kit-info says SKILL_SHIP is
skill_ship() {
  run env KIT_ADAPTER="$AD" "$KD/core/bin/kit-info" get SKILL_SHIP
  code "$1: kit-info get SKILL_SHIP exits 0" 0
  eq "$1: SKILL_SHIP is $2" "$out" "$2"
}
# install <label>: one installer run, which must exit 0
install() {
  if_install "$KD"
  code "$1: the installer exits 0" 0
}
# sec <heading>: the items of the summary section whose heading line is <heading>, leading blanks taken off
sec() {
  awk -v h="$1" 'on && /^[ \t]/ { sub(/^[ \t]+/, ""); print; next } { on = 0 } $0 == h { on = 1 }' <<<"$IF_OUT"
}
KEPT="Kept (edited files it didn't overwrite):"
PRUNED="Pruned (no longer installed):"
# sec_item <label> <heading> <item regex>: some item of <heading> matches the whole of <item regex>
sec_item() {
  local s
  s=$(sec "$2")
  if grep -qE -- "^$3\$" <<<"$s"; then ok; else out="$2"$'\n'"$s"; bad "$1 (wanted an item /^$3\$/)"; fi
}
sec_no_item() {  # sec_no_item <label> <heading> <regex>
  local s
  s=$(sec "$2")
  if grep -qE -- "$3" <<<"$s"; then out="$2"$'\n'"$s"; bad "$1 (no item may match /$3/)"; else ok; fi
}
heading() {  # heading <label> <heading>: the summary has that heading line, as is
  local hs
  hs=$(grep -cxF -- "$2" <<<"$IF_OUT")
  if [[ $hs == 1 ]]; then ok; else out=$IF_OUT; bad "$1 (wanted one line '$2', got $hs)"; fi
}
man_line() {  # man_line <path>: the manifest's line for exactly <path> ("<sha256> <path>"), if any
  local m
  m=$(cat "$MAN" 2>/dev/null) || m=""
  awk -v p="$1" 'substr($0, index($0, " ") + 1) == p' <<<"$m"
}
# overstreet_placed <label>: skills/overstreet/SKILL.md placed, rendered with the default's name, in the manifest
overstreet_placed() {
  local f="$SK/overstreet/SKILL.md" l
  [[ -f $f && ! -L $f ]] && ok || { out=$(find "$SK" -maxdepth 2 2>&1); bad "$1: ~/.claude/skills/overstreet/SKILL.md placed (R7)"; }
  out=$(cat "$f" 2>&1); has "$1: the placed skill's name line is overstreet (R7)" '^name: overstreet$'
  hasnt "$1: the placed skill has no /ship (R7)" '/ship([ `]|$)'
  l=$(man_line "$f")
  if [[ -n $l && -f $f ]] && [[ ${l%% *} == "$(sha256sum -- "$f" | cut -d' ' -f1)" ]]; then ok
  else out=$(cat "$MAN" 2>&1); bad "$1: the manifest records skills/overstreet/SKILL.md with its hash (R7)"; fi
}
# no_ship_dir <label>: no ~/.claude/skills/ship of any type
no_ship_dir() {
  local found
  found=$(find "$SK" -mindepth 1 -maxdepth 1 -name ship 2>&1)
  if [[ -z $found && ! -e "$SK/ship" && ! -L "$SK/ship" ]]; then ok; else out=$found; bad "$1: no ~/.claude/skills/ship/"; fi
}

for mock in web workspace; do
  # ---- fresh: a no-override kit places overstreet and no ship (R6, R7) ----------------------------------------------
  L="$mock fresh"
  mk "$mock-fresh" "$mock" || continue
  skill_ship "$L" overstreet
  install "$L"
  overstreet_placed "$L"
  no_ship_dir "$L (R6)"
  out=$(cat "$MAN" 2>&1); hasnt "$L: no manifest line under skills/ship/ (R6)" '/\.claude/skills/ship/'
  heading "$L: the Kept heading" "$KEPT"
  heading "$L: the Pruned heading" "$PRUNED"
  sec_no_item "$L: nothing kept for ship" "$KEPT" 'skills/ship/'
  sec_no_item "$L: nothing pruned for ship" "$PRUNED" 'skills/ship/'

  # ---- upgrade: an install from the old default, then one without the override (R8, pruned) -------------------------
  L="$mock upgrade"
  mk "$mock-upgrade" "$mock" || continue
  printf '%s\n' 'SKILL_SHIP=ship' >> "$AD"
  skill_ship "$L, run 1" ship
  install "$L, run 1"
  [[ -f "$SK/ship/SKILL.md" ]] && ok || { out=$(find "$SK" -maxdepth 2 2>&1); bad "$L, run 1: the old default placed ~/.claude/skills/ship/SKILL.md"; }
  [[ -n $(man_line "$SK/ship/SKILL.md") ]] && ok || { out=$(cat "$MAN" 2>&1); bad "$L, run 1: the manifest records skills/ship/SKILL.md"; }
  [[ ! -e "$SK/overstreet" ]] && ok || bad "$L, run 1: SKILL_SHIP=ship places no skills/overstreet/"
  sed -i '/^SKILL_SHIP=/d' "$AD" || { out=""; bad "$L: the override is deleted"; continue; }
  skill_ship "$L, run 2" overstreet
  install "$L, run 2"
  [[ ! -e "$SK/ship/SKILL.md" ]] && ok || bad "$L, run 2: the unedited ~/.claude/skills/ship/SKILL.md is pruned (R8)"
  no_ship_dir "$L, run 2: its emptied directory removed too (R8)"
  [[ -z $(man_line "$SK/ship/SKILL.md") ]] && ok || { out=$(cat "$MAN" 2>&1); bad "$L, run 2: the pruned file's manifest line dropped (R8)"; }
  heading "$L, run 2: the Pruned heading" "$PRUNED"
  sec_item "$L, run 2: Pruned lists ~/.claude/skills/ship/SKILL.md (R8)" "$PRUNED" '~/\.claude/skills/ship/SKILL\.md'
  sec_no_item "$L, run 2: nothing kept for ship (R8)" "$KEPT" 'skills/ship/'
  overstreet_placed "$L, run 2"

  # ---- edited: the same, with the installed ship skill edited in between (R8, kept) ---------------------------------
  L="$mock edited"
  mk "$mock-edited" "$mock" || continue
  printf '%s\n' 'SKILL_SHIP=ship' >> "$AD"
  install "$L, run 1"
  [[ -f "$SK/ship/SKILL.md" ]] && ok || bad "$L, run 1: the old default placed ~/.claude/skills/ship/SKILL.md"
  shl=$(man_line "$SK/ship/SKILL.md")
  [[ -n $shl ]] && ok || { out=$(cat "$MAN" 2>&1); bad "$L, run 1: the manifest records skills/ship/SKILL.md"; }
  printf '%s\n' 'A synthetic local edit by the user.' >> "$SK/ship/SKILL.md"
  edited=$(cat "$SK/ship/SKILL.md" 2>&1)
  sed -i '/^SKILL_SHIP=/d' "$AD" || { out=""; bad "$L: the override is deleted"; continue; }
  install "$L, run 2"
  [[ -f "$SK/ship/SKILL.md" ]] && ok || bad "$L, run 2: the edited ~/.claude/skills/ship/SKILL.md is kept (R8)"
  eq "$L, run 2: the edited file is kept byte for byte (R8)" "$(cat "$SK/ship/SKILL.md" 2>&1)" "$edited"
  eq "$L, run 2: the edited file's manifest line kept (R8)" "$(man_line "$SK/ship/SKILL.md")" "$shl"
  heading "$L, run 2: the Kept heading" "$KEPT"
  sec_item "$L, run 2: Kept lists ~/.claude/skills/ship/SKILL.md (R8)" "$KEPT" '~/\.claude/skills/ship/SKILL\.md(:.*)?'
  sec_no_item "$L, run 2: Pruned doesn't list the edited file (R8)" "$PRUNED" 'skills/ship/'
  overstreet_placed "$L, run 2"
done

finish
