#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is an adapter value and what the summary prints: the installer expands it
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-0-8-0-install T4 (tasks.md T3; R1, R2, R3, R4, R5, R11's items part, R12, R13): INSTALL_EXTRA_RULES, the extra
# rules targets. End to end: every run is the installer of a scratch kit built from a mock (tests/install-fixtures.sh),
# with the key's lines passed to if_kit's adapter, under a throwaway HOME, with stubs first on PATH and no network. The
# real HOME, bwrap and semgrep are never touched. Synthetic data only. Needs no git history, and measures no time.
#
# The contract (B is the Codex block's body: ki_block_body codex over the installed rules, as step 7 builds it):
#   R2: an item <target>| (no header) gets the kit's marked block in step 7, exactly as ki_put_block writes it with B
#     (the user's text around it kept; a missing file and its directories made), and Installed lists it as
#     "<~ target> (the <KIT_NAME> block)". With INSTALL_CODEX_RULES= the item still gets B, and no Codex file is written.
#   R3: an item <target>|@KIT@/<header> is the file: the header's bytes, then one blank line, then B, no markers, placed
#     in step 5 through the manifest (its line "<sha256> <target>"), listed under Installed as "<~ target> (new)" the
#     first time. Edited, it is kept with T2's pending copy (the built file) and diff, and T2's Kept item.
#   R5: a header item dropped from the key is never deleted nor rewritten, and is listed under Kept, every install, as
#     "<~ target>: no longer installed: remove it yourself".
#   R11: a second install with nothing changed leaves every file and link under HOME byte-identical (if_files, the
#     settings backups aside), with both kinds of item present, and again with a kept header item and its pending copy.
#   R4: a malformed item is refused in the check phase: exit 1, the item named on stderr (each case's target holds a
#     token of its own, xrNN, and a header case's header holds it too), nothing written in HOME or the kit (if_snap
#     before and after), and TMPDIR empty. The shapes: no bar, two bars, a relative target, a ., .. or empty segment,
#     outside HOME (as written, and through a symlink in HOME), equal to HOME (as written, and through a symlink),
#     ~/.claude/CLAUDE.md, ~/.claude/settings.json, the Codex file, inside INSTALL_HOME, INSTALL_BIN,
#     ~/.config/<KIT_NAME>/, ~/.claude/agents/ or ~/.claude/skills/, one target named twice (the same spelling, and ~/
#     against $HOME/), a header outside the kit (as written, and through a link in the kit), missing, unreadable or a
#     directory, a header item over a directory or a symlink, a block item over a directory, a symlink to one, or an
#     unreadable file. A valid item before the bad one is not written either.
#   R4 and pre-scan (h): a valid block item and header item install under a HOME holding a space, + and @.
#
# The cases: the web mock (six installs: fresh, with a block item over the user's file, one over a missing file and a
# header item; nothing changed; the header item edited; nothing changed; the header item undone and dropped; again),
# the workspace mock (INSTALL_CODEX_RULES=: fresh, nothing changed), one install under an unusual HOME, then the
# refusals: every shape on the web mock, and the shapes whose paths differ by kit on the workspace mock.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT CORE_HOME INSTALL_EXTRA_RULES
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }

if [[ -n "${IF_INSTALLER:-}" ]]; then [[ -f "$IF_INSTALLER" ]] && ok || { out="IF_INSTALLER=$IF_INSTALLER"; bad "IF_INSTALLER is a file"; }
elif [[ -x "$CORE/tools/kit-install.sh" ]]; then ok
else out="$CORE/tools/kit-install.sh"; bad "tools/kit-install.sh exists and is executable"; fi

# ---- helpers ---------------------------------------------------------------------------------------------------------
HEADER_TEXT=$'# Third tool rules (a synthetic header)\nRead by a synthetic tool before the shared rules.\n'
NAME="" IH="" PEND="" MAN=""
kit() {  # kit <dir> <mock>: a scratch kit with a header file in it; its adapter as the mock has it is kept aside
  rm -rf "$1"
  if_kit "$1" "$2" || { out=""; bad "$1: the scratch kit is built"; return 1; }
  printf '%s' "$HEADER_TEXT" > "$1/kit/extra-header.md"
  cp -- "$1/kit/adapter.conf" "$1/adapter.base"
}
items() {  # items <kit dir> [<INSTALL_EXTRA_RULES value>...]: the mock's adapter, then one key line per value
  local d=$1 v
  shift
  cp -- "$d/adapter.base" "$d/kit/adapter.conf"
  for v in "$@"; do printf 'INSTALL_EXTRA_RULES=%s\n' "$v" >> "$d/kit/adapter.conf"; done
}
use() {  # use <home name> <web|workspace>: a fresh HOME; sets the kit's paths under it
  if_home "$1"
  if [[ $2 == web ]]; then NAME=mock-web-kit IH="$HOME/.local/share/mock-web-kit"
  else NAME=mock-workspace-kit IH="$HOME/.local/share/mock-workspace-home"; fi
  PEND="$HOME/.config/$NAME/pending" MAN="$HOME/.config/$NAME/installed.sha256"
}
same() {  # same <label> <before> <after>
  if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | head -n 20); bad "$1"; fi
}
# sec <heading>: the items of the summary section whose heading line starts with <heading>, leading blanks taken off
sec() {
  awk -v h="$1" 'on && /^[ \t]/ { sub(/^[ \t]+/, ""); print; next } { on = 0 } index($0, h) == 1 { on = 1 }' <<<"$IF_OUT"
}
item_in() {  # item_in <label> <heading> <exact item>
  local items
  items=$(sec "$2")
  if grep -qxF -- "$3" <<<"$items"; then ok
  else out="wanted: $3"$'\n'"$2 section:"$'\n'"$items"; bad "$1"; fi
}
# state: every file and link under HOME, the settings backups aside (R11)
state() { if_files "$HOME" | grep -vE '^\.claude/settings\.json\.[^ ]+ ' || true; }
tmp_empty() { local left; left=$(if_tmp_left); if [[ -z "$left" ]]; then ok; else out=$left; bad "$1: nothing left in TMPDIR"; fi; }
files_eq() {  # files_eq <label> <wanted file> <got file>
  if [[ -f $3 && ! -L $3 ]] && cmp -s -- "$2" "$3"; then ok
  else out=$(diff -- "$2" "$3" 2>&1 | head -n 20); bad "$1"; fi
}

# body <kit dir> <out> [<rules path>...]: B, from the installed copy under IH (ki_block_body's contract is locked)
body() {
  local d=$1 o=$2 kp
  shift 2
  kp=$(cd -P -- "$d" && pwd -P) || return 1
  env -u CORE_HOME -u KIT_ADAPTER bash -c '. "$1/lib/install/rules.sh" || exit 9
    ih=$2 kit=$3; shift 3; ki_block_body codex "$ih/core" "$kit" "$ih" "$@"' _ "$CORE" "$IH" "$kp" "$@" > "$o"
}
# want_block <original file or ""> <body file> <out>: what ki_put_block makes of the original with that body
want_block() {
  rm -f -- "$3"
  [[ -z $1 ]] || cp -- "$1" "$3"
  env -u CORE_HOME bash -c '. "$1/lib/install/block.sh" || exit 9; ki_put_block "$2" "$3" "$4"' _ "$CORE" "$3" "$NAME" "$2"
}
# block_of <file>: the lines between the kit's markers
block_of() { awk -v b="<!-- $NAME:begin -->" -v e="<!-- $NAME:end -->" '$0 == e { on = 0 } on { print } $0 == b { on = 1 }' "$1"; }
want_header() { { printf '%s' "$HEADER_TEXT"; printf '\n'; cat -- "$1"; } > "$2"; }  # want_header <body file> <out>
man_has() {  # man_has <label> <file>: the manifest's line for <file> is its current hash
  local h
  h=$(sha256sum < "$2" 2>/dev/null) && h=${h%% *}
  if [[ -n ${h:-} ]] && grep -qxF -- "$h $2" "$MAN" 2>/dev/null; then ok
  else out=$(cat -- "$MAN" 2>&1 | head -n 40); bad "$1"; fi
}
man_hasnt() {  # man_hasnt <label> <file>
  local hit
  hit=$(awk -v p="$2" 'substr($0, 66) == p' "$MAN" 2>/dev/null)
  if [[ -n $hit ]]; then out=$hit; bad "$1"; else ok; fi
}

# check_items <label> <kit dir> <existing rel> <missing rel> <header rel> <original of the existing file> [<rules>...]:
# after an install, the two block items and the header item hold B as R2 and R3 say
check_items() {
  local label=$1 d=$2 ex=$3 mi=$4 hd=$5 orig=$6 n
  shift 6
  body "$d" "$WORK/B" "$@" || { out=""; bad "$label: the Codex body is computed"; return; }
  [[ -s $WORK/B ]] && ok || { out=""; bad "$label: the Codex body isn't empty"; }
  want_block "$orig" "$WORK/B" "$WORK/want-ex"
  files_eq "$label: R2: the block item over the user's file is that file with the kit's block, B its body" "$WORK/want-ex" "$HOME/$ex"
  grep -qxF -- "$(head -n 1 -- "$orig")" "$HOME/$ex" && ok || bad "$label: R2: the user's own text is still there"
  want_block "" "$WORK/B" "$WORK/want-mi"
  files_eq "$label: R2: the block item over a missing file is the kit's block alone, B its body" "$WORK/want-mi" "$HOME/$mi"
  same "$label: R2: B in the missing item's file, between the markers" "$(cat -- "$WORK/B")" "$(block_of "$HOME/$mi")"
  n=$(find "$HOME/${mi%/*}" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null)
  eq "$label: R2: the missing item's new directory holds only its file (no temp file left)" "$n" "${mi##*/}"
  want_header "$WORK/B" "$WORK/want-hd"
  files_eq "$label: R3: the header item's file is the header's bytes, one blank line, then B" "$WORK/want-hd" "$HOME/$hd"
  n=$(grep -c -- "<!-- $NAME:" "$HOME/$hd" 2>/dev/null)
  eq "$label: R3: no markers in the header item's file" "$n" 0
  man_has "$label: R3: the header item is placed through the manifest" "$HOME/$hd"
  man_hasnt "$label: R2: a block item has no manifest line (existing)" "$HOME/$ex"
  man_hasnt "$label: R2: a block item has no manifest line (missing)" "$HOME/$mi"
  item_in "$label: Installed lists the block item over the user's file" "Installed:" "~/$ex (the $NAME block)"
  item_in "$label: Installed lists the block item over a missing file" "Installed:" "~/$mi (the $NAME block)"
}

# ---- the web mock -----------------------------------------------------------------------------------------------------
KW=$WORK/kits/web
kit "$KW" web
KWP=$(cd -P -- "$KW" && pwd -P)
EX=notes/USER-RULES.md MI=.other-tool/rules/NEW.md HD=.third-tool/RULES.md
W_ITEMS=("~/$EX|" "~/$MI|" "~/$HD|@KIT@/kit/extra-header.md")
items "$KW" "${W_ITEMS[@]}"
use web web
if_put "$HOME/$EX" "# My own notes (synthetic)" "keep this line, it is the user's"
cp -p -- "$HOME/$EX" "$WORK/orig-web"

L="web run 1"
if_install "$KW"
code "$L: exit 0" 0
check_items "$L" "$KW" "$EX" "$MI" "$HD" "$WORK/orig-web" "$KWP/kit/rules.md"
same "$L: R2: each block's body is the Codex block's" "$(block_of "$HOME/.codex/AGENTS.md")" "$(cat -- "$WORK/B")"
item_in "$L: R3: Installed lists the header item as new" "Installed:" "~/$HD (new)"
out=$(sec Kept); hasnt "$L: nothing of the items kept" '(notes|other-tool|third-tool)'
cp -p -- "$WORK/want-hd" "$WORK/web-built-hd"

L="web run 2"
s1=$(state)
if_install "$KW"
code "$L: exit 0" 0
same "$L: R11: nothing changed, so every file and link under HOME as run 1 left it" "$s1" "$(state)"
item_in "$L: Installed still lists the block item" "Installed:" "~/$EX (the $NAME block)"

L="web run 3, the header item edited"
printf '# a synthetic edit of the third tool rules\n' >> "$HOME/$HD"
cp -p -- "$HOME/$HD" "$WORK/web-edited-hd"
b=$(if_snap "$HOME/$HD")
if_install "$KW"
code "$L: exit 0" 0
same "$L: the edited file isn't touched" "$b" "$(if_snap "$HOME/$HD")"
item_in "$L: T2's Kept item names its diff" "Kept" "~/$HD: edited, so not overwritten; the kit's version and a diff: ~/.config/$NAME/pending/$HD.diff"
files_eq "$L: its pending copy is the file it would have placed" "$WORK/web-built-hd" "$PEND/$HD"
diff -u --label "~/$HD (yours)" --label "~/$HD (the kit's)" -- "$HOME/$HD" "$WORK/web-built-hd" > "$WORK/want.diff"
files_eq "$L: its diff is diff -u of yours against the kit's" "$WORK/want.diff" "$PEND/$HD.diff"
files_eq "$L: the block item over the user's file is as run 1 left it" "$WORK/want-ex" "$HOME/$EX"

L="web run 4"
s3=$(state)
if_install "$KW"
code "$L: exit 0" 0
same "$L: R11: nothing changed, so every file and link under HOME as run 3 left it (a kept item, its pending copy)" "$s3" "$(state)"

L="web run 5, the header item undone and dropped"
cp -- "$WORK/web-built-hd" "$HOME/$HD"
items "$KW" "~/$EX|" "~/$MI|"
b=$(if_snap "$HOME/.third-tool")
if_install "$KW"
code "$L: exit 0" 0
same "$L: R5: the dropped item's file is never deleted nor rewritten" "$b" "$(if_snap "$HOME/.third-tool")"
item_in "$L: R5: Kept lists it as no longer installed" "Kept" "~/$HD: no longer installed: remove it yourself"
out=$(sec Pruned); hasnt "$L: R5: not pruned" 'third-tool'
[[ ! -e $PEND/$HD && ! -e $PEND/$HD.diff ]] && ok || bad "$L: no pending copy for a file no longer installed"
files_eq "$L: the block item over the user's file is as run 1 left it" "$WORK/want-ex" "$HOME/$EX"

L="web run 6"
if_install "$KW"
code "$L: exit 0" 0
same "$L: R5: still never deleted nor rewritten" "$b" "$(if_snap "$HOME/.third-tool")"
item_in "$L: R5: Kept lists it every install" "Kept" "~/$HD: no longer installed: remove it yourself"

# ---- the workspace mock: INSTALL_CODEX_RULES= -------------------------------------------------------------------------
KS=$WORK/kits/ws
kit "$KS" workspace
SEX=ws-notes/USER-RULES.md SMI=.ws-other/NEW.md SHD=.ws-third/RULES.md
items "$KS" "~/$SEX|" "~/$SMI|" "~/$SHD|@KIT@/kit/extra-header.md"
use ws workspace
if_put "$HOME/$SEX" "# The user's workspace notes (synthetic)" "a second line of the user's"
cp -p -- "$HOME/$SEX" "$WORK/orig-ws"

L="workspace run 1"
if_install "$KS"
code "$L: exit 0" 0
check_items "$L" "$KS" "$SEX" "$SMI" "$SHD" "$WORK/orig-ws"
item_in "$L: R3: Installed lists the header item as new" "Installed:" "~/$SHD (new)"
[[ ! -e $HOME/.codex && ! -L $HOME/.codex ]] && ok || { out=$(find "$HOME/.codex" 2>&1); bad "$L: INSTALL_CODEX_RULES= writes no Codex file"; }
out=$(sec Installed); hasnt "$L: Installed names no Codex file" '\.codex'

L="workspace run 2"
s1=$(state)
if_install "$KS"
code "$L: exit 0" 0
same "$L: R11: nothing changed, so every file and link under HOME as run 1 left it" "$s1" "$(state)"

# ---- an unusual HOME: a space, + and @ (pre-scan (h)) -------------------------------------------------------------------
L="web, a HOME with a space, + and @"
items "$KW" "${W_ITEMS[@]}"
use 'odd home+plus@at' web
if_put "$HOME/$EX" "# My own notes (synthetic)" "keep this line, it is the user's"
cp -p -- "$HOME/$EX" "$WORK/orig-odd"
if_install "$KW"
code "$L: exit 0" 0
check_items "$L" "$KW" "$EX" "$MI" "$HD" "$WORK/orig-odd" "$KWP/kit/rules.md"

# ---- R4: refusals -----------------------------------------------------------------------------------------------------
# refuse <label> <kit dir> <token> <value>...: the key's values in the kit, an install that refuses, the token on stderr
refuse() {
  local label=$1 d=$2 tok=$3 before after
  shift 3
  items "$d" "$@"
  before=$(if_snap "$HOME" "$d")
  if_install "$d"
  code "$label: exit 1" 1
  out=$IF_ERR; has "$label: names the item on stderr" "$tok"
  after=$(if_snap "$HOME" "$d")
  same "$label: writes nothing in HOME or the kit" "$before" "$after"
  tmp_empty "$label"
}
OUTSIDE=$WORK/outside
if_put "$OUTSIDE/xr18-header.md" "# a synthetic header outside the kit"
n=0
rhome() {  # rhome <mock>: a fresh, seeded HOME for one refusal
  n=$((n + 1))
  use "refuse-$1-$n" "$1"
  if_put "$HOME/notes/mine.md" "# the user's own file (synthetic)"
}

for M in web workspace; do
  if [[ $M == web ]]; then K=$KW; else K=$KS; fi
  H='@KIT@/kit/extra-header.md'
  rhome "$M"; refuse "$M: no bar (after a valid item)" "$K" 'xr01' "~/notes/fine.md|" "~/notes/xr01.md"
  rhome "$M"; refuse "$M: an item outside HOME" "$K" 'xr07' "$OUTSIDE/xr07.md|"
  rhome "$M"; refuse "$M: inside INSTALL_HOME" "$K" 'xr12' "~/${IH#"$HOME"/}/xr12.md|"
  rhome "$M"; refuse "$M: inside ~/.config/<KIT_NAME>/" "$K" 'xr14' "~/.config/$NAME/xr14.md|"
  rhome "$M"; refuse "$M: inside ~/.claude/skills/" "$K" 'xr16' "~/.claude/skills/xr16/SKILL.md|"
  rhome "$M"; refuse "$M: one target named twice" "$K" 'xr17' "~/notes/xr17.md|" "~/notes/xr17.md|$H"
  rhome "$M"; refuse "$M: a header outside the kit" "$K" 'xr18' "~/notes/xr18.md|$OUTSIDE/xr18-header.md"
  rhome "$M"; mkdir -p "$HOME/notes/xr22"
  refuse "$M: a block item over a directory" "$K" 'xr22' "~/notes/xr22|"
  [[ $M == web ]] || continue

  rhome web; refuse "web: two bars" "$K" 'xr02' "~/notes/xr02.md||"
  rhome web; refuse "web: a relative target" "$K" 'xr03' "notes/xr03.md|"
  rhome web; refuse "web: a . segment" "$K" 'xr04' "~/./notes/xr04.md|"
  rhome web; refuse "web: a .. segment" "$K" 'xr05' "~/notes/../xr05.md|"
  rhome web; refuse "web: an empty segment" "$K" 'xr06' "~/notes//xr06.md|"
  rhome web; ln -s -- "$OUTSIDE" "$HOME/xr07b-link"
  refuse "web: outside HOME through a symlink in HOME" "$K" 'xr07b' "~/xr07b-link/xr07b.md|"
  rhome web; refuse "web: equal to HOME" "$K" "refuse-web-$n" "$HOME|"
  rhome web; ln -s -- "$HOME" "$HOME/xr08b-home"
  refuse "web: equal to HOME through a symlink" "$K" 'xr08b' "~/xr08b-home|"
  rhome web; refuse "web: ~/.claude/CLAUDE.md" "$K" 'CLAUDE\.md' "~/.claude/CLAUDE.md|"
  rhome web; refuse "web: ~/.claude/settings.json" "$K" 'settings\.json' "~/.claude/settings.json|"
  rhome web; refuse "web: the Codex file" "$K" 'AGENTS\.md' "~/.codex/AGENTS.md|"
  rhome web; refuse "web: inside INSTALL_BIN" "$K" 'xr13' "~/.local/bin/xr13.md|"
  rhome web; refuse "web: inside ~/.claude/agents/" "$K" 'xr15' "~/.claude/agents/xr15.md|"
  rhome web; refuse "web: one target named twice, as ~/ and as \$HOME/" "$K" 'xr17b' "~/notes/xr17b.md|" "$HOME/notes/xr17b.md|"
  rhome web; ln -s -- "$OUTSIDE/xr18-header.md" "$K/kit/xr18b-link.md"
  refuse "web: a header that links outside the kit" "$K" 'xr18b' "~/notes/xr18b.md|@KIT@/kit/xr18b-link.md"
  rm -f -- "$K/kit/xr18b-link.md"
  rhome web; refuse "web: a missing header" "$K" 'xr19' "~/notes/xr19.md|@KIT@/kit/xr19-missing.md"
  rhome web; printf '# synthetic\n' > "$K/kit/xr19b-header.md"; chmod 000 "$K/kit/xr19b-header.md"
  refuse "web: an unreadable header" "$K" 'xr19b' "~/notes/xr19b.md|@KIT@/kit/xr19b-header.md"
  chmod 644 "$K/kit/xr19b-header.md"; rm -f -- "$K/kit/xr19b-header.md"
  rhome web; mkdir -p "$K/kit/xr19c-dir"
  refuse "web: a header that is a directory" "$K" 'xr19c' "~/notes/xr19c.md|@KIT@/kit/xr19c-dir"
  rmdir -- "$K/kit/xr19c-dir"
  rhome web; mkdir -p "$HOME/notes/xr20"
  refuse "web: a header item over a directory" "$K" 'xr20' "~/notes/xr20|$H"
  rhome web; ln -s -- "$HOME/notes/mine.md" "$HOME/notes/xr21.md"
  refuse "web: a header item over a symlink" "$K" 'xr21' "~/notes/xr21.md|$H"
  rhome web; mkdir -p "$HOME/notes/dir22"; ln -s -- "$HOME/notes/dir22" "$HOME/notes/xr22b.md"
  refuse "web: a block item over a symlink to a directory" "$K" 'xr22b' "~/notes/xr22b.md|"
  rhome web; printf '# synthetic\n' > "$HOME/notes/xr22c.md"; chmod 000 "$HOME/notes/xr22c.md"
  refuse "web: a block item over an unreadable file" "$K" 'xr22c' "~/notes/xr22c.md|"
  chmod 644 "$HOME/notes/xr22c.md"
done

finish
