#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is what the summary and the diffs' labels hold
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-8-0-install T2 (tasks.md T1; R6, R7, R8, R9, R10 [PROPERTY], R11's kept part, R12): pending copies of the files
# the installer keeps. End to end: every run is the installer of a scratch kit built from a mock (tests/install-
# fixtures.sh), under a throwaway HOME, with stubs first on PATH and no network. The real HOME, bwrap and semgrep are
# never touched. Synthetic data only. Needs no git history, and measures no time.
#
# The contract (CFG is ~/.config/<KIT_NAME>/, PEND is CFG/pending/, <rel> a kept file's path under $HOME):
#   R6: when step 5 keeps an edited file (an agent, a skill file, an INSTALL_CLAUDE_DIR file), PEND/<rel> is the version
#     the installer would have placed, byte for byte, with its executable bit, and PEND/<rel>.diff is
#     `diff -u --label "~/<rel> (yours)" --label "~/<rel> (the kit's)" -- <kept file> <that version>`: no timestamps.
#   R7: its Kept item is exactly "~/<rel>: edited, so not overwritten; the kit's version and a diff: ~/<PEND rel>.diff".
#   R8: PEND is replaced whole each install: it holds exactly one copy and one diff per file that install kept; a file
#     no longer kept (undone, or no longer installed: the prune keeps it with no pending copy) has neither; with nothing
#     kept PEND doesn't exist. No pending.new.* or pending.old.* is left in CFG, and the manifest never names PEND.
#   R9: PEND as a file, a symlink to a directory or a dangling symlink: exit 1, the check phase names it, and nothing
#     is written (if_snap of HOME and the kit before and after, TMPDIR empty). No diff on PATH: the copies only, and
#     one warning about it under Warnings.
#   R10 [PROPERTY]: 40 generated cases on one scratch kit and HOME, as one chain of 41 installs (case k is installs k-1
#     and k; install 0's state is case 0): each case a random set of edits, undos and renames (AGENT_REVIEWER and
#     SKILL_SHIP toggled between two names); after each install PEND holds exactly a copy and a diff per file that
#     install kept, each copy the version it would have placed (rendered by the installed copy's kit-info, or the
#     source file byte for byte), with its executable bit, each diff as above. The model of what is kept is checked
#     against the Kept section too. T2_SEED reproduces a run; the seed is printed on failure.
#   R11: a third install with nothing changed leaves every file and link under HOME byte-identical (if_files), the
#     settings backups aside, kept files and pending copies included.
#
# A fresh install's placed files are the reference for the kit's version. Templates render @KIT@ values to paths under
# HOME, so the reference install runs in a HOME at the same path, which is then wiped for the case's own fresh one.
#
# The cases: the web mock (a reference, then seven installs: fresh; four files edited; nothing changed; one undone; an
# edited agent's key renamed; all undone), the workspace mock (a reference, then five installs: fresh; three files
# edited; nothing changed; no diff on PATH; a rename and every other edit undone), five refusals, and the property.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT CORE_HOME
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }

if [[ -n "${IF_INSTALLER:-}" ]]; then [[ -f "$IF_INSTALLER" ]] && ok || { out="IF_INSTALLER=$IF_INSTALLER"; bad "IF_INSTALLER is a file"; }
elif [[ -x "$CORE/tools/kit-install.sh" ]]; then ok
else out="$CORE/tools/kit-install.sh"; bad "tools/kit-install.sh exists and is executable"; fi

SEED=${T2_SEED:-$RANDOM}

# ---- helpers ---------------------------------------------------------------------------------------------------------
NAME="" IH="" CFG="" PEND="" MAN=""
kit() {  # kit <dir> <mock>: a scratch kit, with an executable non-.md file in the core's verify skill
  rm -rf "$1"
  if_kit "$1" "$2" || { out=""; bad "$1: the scratch kit is built"; return 1; }
  printf '#!/bin/sh\necho "a synthetic helper"\n' > "$1/core/skills/verify/helper.sh" &&
    chmod 755 "$1/core/skills/verify/helper.sh"
}
use() {  # use <home name> <kit dir> <mock>: a fresh HOME for that kit; sets the paths (the kit dir is for the reader)
  if_home "$1"
  if [[ $3 == web ]]; then NAME=mock-web-kit IH="$HOME/.local/share/mock-web-kit"
  else NAME=mock-workspace-kit IH="$HOME/.local/share/mock-workspace-home"; fi
  CFG="$HOME/.config/$NAME" PEND="$HOME/.config/$NAME/pending" MAN="$HOME/.config/$NAME/installed.sha256"
}
ref() {  # ref <dir>: keep a copy of the placed agents and skills, modes and all
  rm -rf "$1"; mkdir -p "$1"
  cp -a "$HOME/.claude/agents" "$HOME/.claude/skills" "$1/" || { out=""; bad "$1: the reference is kept"; }
}
same() {  # same <label> <before> <after>
  if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | head -n 20); bad "$1"; fi
}
# sec <heading>: the items of the summary section whose heading line starts with <heading>, leading blanks taken off
sec() {
  awk -v h="$1" 'on && /^[ \t]/ { sub(/^[ \t]+/, ""); print; next } { on = 0 } index($0, h) == 1 { on = 1 }' <<<"$IF_OUT"
}
# kept_by_place: the Kept items step 5's placement made (not the prune's), as their ~ paths, sorted
kept_by_place() { sec Kept | grep -v -e 'no longer installed' -e '^none$' | sed 's/: .*//' | LC_ALL=C sort; }
# state: every file and link under HOME, the settings backups aside (R11)
state() { if_files "$HOME" | grep -vE '^\.claude/settings\.json\.[^ ]+ ' || true; }
xbit() {  # xbit <file>: x when the owner's executable bit is set, - when not, none when there's no file
  local m
  m=$(stat -c '%a' -- "$1" 2>/dev/null) || { echo none; return; }
  if (( 8#$m & 8#100 )); then echo x; else echo -; fi
}
pairs() { local r; for r in "$@"; do printf '%s\n%s\n' "$r" "$r.diff"; done; }  # pairs <rel>...: each copy and diff
edit() { local r; for r in "$@"; do printf '# a synthetic edit of %s\n' "${r##*/}" >> "$HOME/$r"; done; }  # edit <rel>...

# kept_ok <label> <ref dir> <rel>...: each kept file's pending copy, its mode, its diff and its Kept item (R6, R7)
kept_ok() {
  local label=$1 refd=$2 rel copy refc want items
  shift 2
  items=$(sec Kept)
  for rel in "$@"; do
    copy=$PEND/$rel refc=$refd/${rel#.claude/}
    if [[ -f $copy ]] && cmp -s -- "$refc" "$copy"; then ok
    else out="$copy: $(ls -l -- "$copy" 2>&1)"; bad "$label: $rel's pending copy is the kit's version, byte for byte (R6)"; fi
    eq "$label: $rel's pending copy keeps the placed file's executable bit" "$(xbit "$copy")" "$(xbit "$refc")"
    diff -u --label "~/$rel (yours)" --label "~/$rel (the kit's)" -- "$HOME/$rel" "$refc" > "$WORK/want.diff"
    if [[ -f $copy.diff ]] && cmp -s -- "$WORK/want.diff" "$copy.diff"; then ok
    else out=$(diff -- "$WORK/want.diff" "$copy.diff" 2>&1 | head -n 20); bad "$label: $rel.diff is diff -u of yours against the kit's (R6)"; fi
    eq "$label: $rel.diff's two labels, no timestamps (R6)" "$(head -n 2 -- "$copy.diff" 2>/dev/null)" \
      "--- ~/$rel (yours)"$'\n'"+++ ~/$rel (the kit's)"
    want="~/$rel: edited, so not overwritten; the kit's version and a diff: ~/.config/$NAME/pending/$rel.diff"
    if grep -qxF -- "$want" <<<"$items"; then ok
    else out="wanted: $want"$'\n'"Kept section:"$'\n'"$items"; bad "$label: the Kept item names $rel's diff (R7)"; fi
  done
}

# pend_is <label> [<file under PEND>...]: PEND holds exactly these files, or doesn't exist when none are given (R8);
# no temp sibling left in CFG; the manifest never names PEND
pend_is() {
  local label=$1 want got
  shift
  if (( $# == 0 )); then
    [[ ! -e $PEND && ! -L $PEND ]] && ok || { out=$(find "$PEND" 2>&1 | head -n 20); bad "$label: nothing kept, so no pending directory (R8)"; }
  else
    want=$(printf '%s\n' "$@" | LC_ALL=C sort)
    got=$(find "$PEND" -mindepth 1 ! -type d -printf '%P\n' 2>/dev/null | LC_ALL=C sort)
    same "$label: pending/ holds exactly the kept files' copies and diffs (R8)" "$want" "$got"
    [[ -d $PEND && ! -L $PEND ]] && ok || bad "$label: pending/ is a plain directory"
  fi
  got=$(find "$CFG" -mindepth 1 -maxdepth 1 -name 'pending?*' -printf '%f\n' 2>/dev/null)
  eq "$label: no pending.new.* or pending.old.* left in $(ki_t "$CFG")" "$got" ""
  got=$(grep -F "/pending/" "$MAN" 2>/dev/null)
  eq "$label: the manifest never names a pending copy" "$got" ""
  got=$(find "$HOME" -name 'pending*' ! -path "$CFG/*" -print 2>/dev/null)
  eq "$label: nothing called pending outside $(ki_t "$CFG")" "$got" ""
}
ki_t() { printf '~/%s\n' "${1#"$HOME"/}"; }

# refuses <label> <kit dir>: an install that refuses in the check phase, naming pending, and writes nothing (R9)
tmp_empty() { local left; left=$(if_tmp_left); if [[ -z "$left" ]]; then ok; else out=$left; bad "$1: nothing left in TMPDIR"; fi; }
refuses() {
  local label=$1 d=$2 before after
  before=$(if_snap "$HOME" "$d")
  if_install "$d"
  code "$label: exit 1" 1
  out=$IF_ERR; has "$label: names the pending path" "\.config/$NAME/pending"
  after=$(if_snap "$HOME" "$d")
  same "$label: writes nothing in HOME or the kit" "$before" "$after"
  tmp_empty "$label"
}

# ---- the web mock -----------------------------------------------------------------------------------------------------
KW=$WORK/kits/web
kit "$KW" web
use web "$KW" web
if_install "$KW"
code "web reference: a fresh install, exit 0" 0
ref "$WORK/ref-web"

L="web run 1"
use web "$KW" web
if_install "$KW"
code "$L: exit 0" 0
same "$L: a fresh install at the same HOME path places the reference's agents" "$(if_files "$WORK/ref-web/agents")" "$(if_files "$HOME/.claude/agents")"
same "$L: a fresh install at the same HOME path places the reference's skills" "$(if_files "$WORK/ref-web/skills")" "$(if_files "$HOME/.claude/skills")"
pend_is "$L"
eq "$L: nothing kept" "$(kept_by_place)" ""

L="web run 2"
EW=(.claude/agents/mw-planner.md .claude/skills/mw-ship/SKILL.md .claude/skills/verify/helper.sh .claude/agents/mw-extra.md)
edit "${EW[@]}"
eq "$L: the edited helper is still executable" "$(xbit "$HOME/.claude/skills/verify/helper.sh")" x
if_install "$KW"
code "$L: exit 0" 0
eq "$L: the four edited files kept" "$(kept_by_place)" "$(printf '~/%s\n' "${EW[@]}" | LC_ALL=C sort)"
kept_ok "$L" "$WORK/ref-web" "${EW[@]}"
eq "$L: the executable skill file's pending copy is executable" "$(xbit "$PEND/.claude/skills/verify/helper.sh")" x
mapfile -t want < <(pairs "${EW[@]}")
pend_is "$L" "${want[@]}"

L="web run 3"
s2=$(state)
if_install "$KW"
code "$L: exit 0" 0
same "$L: R11: nothing changed, so every file and link under HOME as run 2 left it" "$s2" "$(state)"
kept_ok "$L" "$WORK/ref-web" "${EW[@]}"

L="web run 4"
cp -p -- "$WORK/ref-web/skills/verify/helper.sh" "$HOME/.claude/skills/verify/helper.sh"
if_install "$KW"
code "$L: exit 0" 0
EW=(.claude/agents/mw-planner.md .claude/skills/mw-ship/SKILL.md .claude/agents/mw-extra.md)
eq "$L: the undone file is no longer kept" "$(kept_by_place)" "$(printf '~/%s\n' "${EW[@]}" | LC_ALL=C sort)"
mapfile -t want < <(pairs "${EW[@]}")
pend_is "$L: the undone file's copy and diff gone, the others' kept" "${want[@]}"
kept_ok "$L" "$WORK/ref-web" "${EW[@]}"

L="web run 5"
printf 'AGENT_PLANNER=mw-planner-renamed\n' >> "$KW/kit/adapter.conf"
if_install "$KW"
code "$L: exit 0" 0
out=$(sec Kept)
has "$L: the prune keeps the renamed agent's edited file" '^~/\.claude/agents/mw-planner\.md: no longer installed'
hasnt "$L: the prune's item names no pending copy" 'mw-planner\.md: no longer installed.*pending'
[[ -f "$HOME/.claude/agents/mw-planner-renamed.md" ]] && ok || bad "$L: the new name placed"
EW=(.claude/skills/mw-ship/SKILL.md .claude/agents/mw-extra.md)
eq "$L: the other two still kept" "$(kept_by_place)" "$(printf '~/%s\n' "${EW[@]}" | LC_ALL=C sort)"
mapfile -t want < <(pairs "${EW[@]}")
pend_is "$L: no pending copy for the renamed agent, none left from before, the others' kept" "${want[@]}"
kept_ok "$L" "$WORK/ref-web" .claude/agents/mw-extra.md

L="web run 6"
cp -p -- "$WORK/ref-web/agents/mw-planner.md" "$HOME/.claude/agents/mw-planner.md"
cp -p -- "$WORK/ref-web/skills/mw-ship/SKILL.md" "$HOME/.claude/skills/mw-ship/SKILL.md"
cp -p -- "$WORK/ref-web/agents/mw-extra.md" "$HOME/.claude/agents/mw-extra.md"
if_install "$KW"
code "$L: exit 0" 0
eq "$L: every edit undone: nothing kept" "$(kept_by_place)" ""
pend_is "$L: every edit undone"
[[ -d $CFG && -f $MAN ]] && ok || bad "$L: the config directory and the manifest stay"

# ---- the workspace mock -----------------------------------------------------------------------------------------------
KS=$WORK/kits/ws
kit "$KS" workspace
use ws "$KS" workspace
if_install "$KS"
code "workspace reference: a fresh install, exit 0" 0
ref "$WORK/ref-ws"

L="workspace run 1"
use ws "$KS" workspace
if_install "$KS"
code "$L: exit 0" 0
same "$L: a fresh install at the same HOME path places the reference's agents" "$(if_files "$WORK/ref-ws/agents")" "$(if_files "$HOME/.claude/agents")"
same "$L: a fresh install at the same HOME path places the reference's skills" "$(if_files "$WORK/ref-ws/skills")" "$(if_files "$HOME/.claude/skills")"
pend_is "$L"

L="workspace run 2"
ES=(.claude/agents/ws-planner.md .claude/skills/ws-ship/SKILL.md .claude/skills/verify/helper.sh)
edit "${ES[@]}"
if_install "$KS"
code "$L: exit 0" 0
eq "$L: the three edited files kept" "$(kept_by_place)" "$(printf '~/%s\n' "${ES[@]}" | LC_ALL=C sort)"
kept_ok "$L" "$WORK/ref-ws" "${ES[@]}"
mapfile -t want < <(pairs "${ES[@]}")
pend_is "$L" "${want[@]}"

L="workspace run 3"
s2=$(state)
if_install "$KS"
code "$L: exit 0" 0
same "$L: R11: nothing changed, so every file and link under HOME as run 2 left it" "$s2" "$(state)"
kept_ok "$L" "$WORK/ref-ws" "${ES[@]}"

# A PATH of links, built in $WORK, to every command on PATH but diff (R9).
L="workspace run 4, no diff on PATH"
NODIFF=$WORK/nodiff-bin
mkdir -p "$NODIFF"
IFS=: read -r -a pdirs <<<"$PATH"
for pd in "${pdirs[@]}"; do
  [[ -n $pd && -d $pd ]] || continue
  for f in "$pd"/*; do
    n=${f##*/}
    [[ $n != diff && -x $f && ! -d $f ]] || continue
    [[ -e $NODIFF/$n || -L $NODIFF/$n ]] || ln -s -- "$f" "$NODIFF/$n"
  done
done
env PATH="$NODIFF" bash -c 'command -v diff' >/dev/null 2>&1 && bad "$L: the PATH holds no diff" || ok
env PATH="$NODIFF" bash -c 'command -v cp && command -v jq' >/dev/null 2>&1 && ok || bad "$L: the PATH holds the other tools"
if_install_with PATH="$NODIFF" -- "$KS"
code "$L: exit 0" 0
eq "$L: the three edited files still kept" "$(kept_by_place)" "$(printf '~/%s\n' "${ES[@]}" | LC_ALL=C sort)"
pend_is "$L: the copies only, the last run's diffs gone" "${ES[@]}"
for rel in "${ES[@]}"; do
  cmp -s -- "$WORK/ref-ws/${rel#.claude/}" "$PEND/$rel" && ok || bad "$L: $rel's pending copy is the kit's version"
done
n=$(sec Warnings | grep -c 'diff')
eq "$L: one warning about diff under Warnings, for three kept files" "$n" 1
out=$(sec Warnings); has "$L: the warning names diff" '(^|[^a-z])diff([^a-z]|$)'

L="workspace run 5"
printf 'AGENT_PLANNER=ws-planner-renamed\n' >> "$KS/kit/adapter.conf"
cp -p -- "$WORK/ref-ws/skills/ws-ship/SKILL.md" "$HOME/.claude/skills/ws-ship/SKILL.md"
cp -p -- "$WORK/ref-ws/skills/verify/helper.sh" "$HOME/.claude/skills/verify/helper.sh"
if_install "$KS"
code "$L: exit 0" 0
out=$(sec Kept)
has "$L: the prune keeps the renamed agent's edited file" '^~/\.claude/agents/ws-planner\.md: no longer installed'
eq "$L: nothing kept by placement" "$(kept_by_place)" ""
pend_is "$L: a renamed agent and the other edits undone: no pending directory"

# ---- R9: pending isn't a plain directory ------------------------------------------------------------------------------
use refuse-web-file "$KW" web
if_put "$PEND" "a synthetic file where the pending directory goes"
refuses "web, pending a file" "$KW"
use refuse-web-link "$KW" web
if_put "$HOME/elsewhere/kept.md" "synthetic"
mkdir -p "$CFG"; ln -s "$HOME/elsewhere" "$PEND"
refuses "web, pending a symlink to a directory" "$KW"
use refuse-web-dangling "$KW" web
mkdir -p "$CFG"; ln -s "$HOME/gone" "$PEND"
refuses "web, pending a dangling symlink" "$KW"
use refuse-ws-file "$KS" workspace
if_put "$PEND" "a synthetic file where the pending directory goes"
refuses "workspace, pending a file" "$KS"
use refuse-ws-link "$KS" workspace
mkdir -p "$HOME/elsewhere" "$CFG"; ln -s "$HOME/elsewhere" "$PEND"
refuses "workspace, pending a symlink to a directory" "$KS"

# ---- R10 [PROPERTY]: 40 cases, one chain of 41 installs on one kit and HOME -------------------------------------------
KP=$WORK/kits/prop
kit "$KP" web
cp -- "$KP/kit/adapter.conf" "$WORK/prop-adapter.base"
use prop "$KP" web
RANDOM=$SEED
R_REV=0 R_SHIP=0
declare -A EDITED=() SRCOF=()
mkdir -p "$WORK/prop-orig" "$WORK/oracle"
overrides() {  # the property kit's adapter: the mock's, then the renames in force
  cp -- "$WORK/prop-adapter.base" "$KP/kit/adapter.conf"
  if (( R_REV )); then printf 'AGENT_REVIEWER=mw-reviewer-b\n' >> "$KP/kit/adapter.conf"; fi
  if (( R_SHIP )); then printf 'SKILL_SHIP=mw-ship-b\n' >> "$KP/kit/adapter.conf"; fi
}
# names <kit dir>: R15's key rule over the kit's own adapter: "agents/<n>.md <dest>" and "skills/<n> <dest>" lines
names() {
  # shellcheck disable=SC2016  # a child bash body
  env -u CORE_HOME KIT_ADAPTER="$1/kit/adapter.conf" bash -c '
    CORE_HOME="$1/core"; . "$1/core/lib/adapter.sh"; ka_load
    dest() { local k=$1_${2^^} v=$2; k=${k//-/_}; if [[ -n ${KA_KIND[$k]:-} ]]; then ka_val v "$k"; fi; printf "%s\n" "$v"; }
    for f in "$1"/core/agents/*.md; do n=${f##*/}; n=${n%.md}; printf "agents/%s.md %s\n" "$n" "$(dest AGENT "$n")"; done
    for d in "$1"/core/skills/*/; do d=${d%/}; printf "skills/%s %s\n" "${d##*/}" "$(dest SKILL "${d##*/}")"; done' _ "$1"
}
# sources: SRCOF[<dest>] is "render <template>" or "copy <file>", for every file this install places
sources() {
  local nm src dst f rel fl
  SRCOF=()
  nm=$(names "$KP") && [[ -n $nm ]] || return 1
  while read -r src dst; do
    if [[ $src == agents/* ]]; then SRCOF["$HOME/.claude/agents/$dst.md"]="render $IH/core/$src"; continue; fi
    fl=$(find "$IH/core/$src" -type f -print) && [[ -n $fl ]] || return 1
    while IFS= read -r f; do
      rel=${f#"$IH/core/$src/"}
      if [[ $f == *.md ]]; then SRCOF["$HOME/.claude/skills/$dst/$rel"]="render $f"
      else SRCOF["$HOME/.claude/skills/$dst/$rel"]="copy $f"; fi
    done <<<"$fl"
  done <<<"$nm"
  fl=$(cd "$KP/kit/claude" && find . -type f -print) && [[ -n $fl ]] || return 1
  while IFS= read -r f; do SRCOF["$HOME/.claude/${f#./}"]="copy $KP/kit/claude/${f#./}"; done <<<"$fl"
}
# oracle <dest>: the path of a file holding what the install places at <dest> (renders cached per rename state)
oracle() {
  local s=${SRCOF[$1]} c
  if [[ $s == copy\ * ]]; then printf '%s\n' "${s#copy }"; return; fi
  c="$WORK/oracle/$R_REV$R_SHIP/${s#render "$IH"/core/}"
  if [[ ! -f $c ]]; then
    mkdir -p -- "$(dirname -- "$c")"
    env -u CORE_HOME -u KIT_ADAPTER "$IH/core/bin/kit-info" render "${s#render }" "$c" </dev/null 2>/dev/null || return 1
  fi
  printf '%s\n' "$c"
}
# check_case <k> <ops>: after install k, the Kept section matches the model and pending/ is exactly the kept files'
check_case() {
  local k=$1 ops=$2 d rel o want got prob="" model
  local -a kept=()
  sources || { out="ops:$ops"; bad "R10 case $k: the expected placements are computed (T2_SEED=$SEED)"; return; }
  for d in "${!EDITED[@]}"; do [[ -n ${SRCOF[$d]+set} ]] && kept+=("${d#"$HOME"/}"); done
  model=$( (( ${#kept[@]} )) && printf '~/%s\n' "${kept[@]}" | LC_ALL=C sort)
  got=$(kept_by_place)
  if [[ $got == "$model" ]]; then ok
  else out="ops:$ops"$'\n'"model:"$'\n'"$model"$'\n'"Kept:"$'\n'"$got"; bad "R10 case $k: the edited files placed again are the ones kept (T2_SEED=$SEED)"; fi
  if (( ${#kept[@]} == 0 )); then
    [[ ! -e $PEND && ! -L $PEND ]] || prob+="pending/ exists with nothing kept: $(find "$PEND" -printf '%P ' 2>&1)"$'\n'
  else
    want=$(pairs "${kept[@]}" | LC_ALL=C sort)
    got=$(find "$PEND" -mindepth 1 ! -type d -printf '%P\n' 2>/dev/null | LC_ALL=C sort)
    [[ $got == "$want" ]] || prob+="pending/ holds:"$'\n'"$got"$'\n'"wanted:"$'\n'"$want"$'\n'
    for rel in "${kept[@]}"; do
      o=$(oracle "$HOME/$rel") || { prob+="can't render $rel's version"$'\n'; continue; }
      cmp -s -- "$o" "$PEND/$rel" || prob+="$rel: the copy isn't the version it would have placed"$'\n'
      [[ $(xbit "$PEND/$rel") == "$(xbit "$o")" ]] || prob+="$rel: the copy's executable bit"$'\n'
      diff -u --label "~/$rel (yours)" --label "~/$rel (the kit's)" -- "$HOME/$rel" "$o" > "$WORK/want.diff"
      cmp -s -- "$WORK/want.diff" "$PEND/$rel.diff" || prob+="$rel: the diff isn't diff -u of yours against the kit's"$'\n'
    done
  fi
  got=$(find "$CFG" -mindepth 1 -maxdepth 1 -name 'pending?*' -printf '%f\n' 2>/dev/null)
  [[ -z $got ]] || prob+="left behind: $got"$'\n'
  if [[ -z $prob ]]; then ok
  else out="ops:$ops"$'\n'"$prob"; bad "R10 case $k: pending/ holds one copy and one diff per kept file, each the kit's version (T2_SEED=$SEED)"; fi
}

overrides
if_install "$KP"
code "R10 case 0: the first install, exit 0" 0
check_case 0 " (a fresh install)"
for ((k = 1; k <= 40; k++)); do
  ops=""
  for ((i = RANDOM % 4; i > 0; i--)); do
    op=$((RANDOM % 4))
    if (( op == 2 && ${#EDITED[@]} == 0 )); then op=0; fi
    case $op in
      0 | 1)
        fl=$(find "$HOME/.claude/agents" "$HOME/.claude/skills" -type f -print 2>/dev/null | LC_ALL=C sort)
        mapfile -t cand <<<"$fl"
        [[ -n ${cand[0]:-} ]] || { out=""; bad "R10 case $k: placed files to edit"; continue; }
        f=${cand[RANDOM % ${#cand[@]}]}
        if [[ -z ${EDITED[$f]+set} ]]; then
          mkdir -p -- "$(dirname -- "$WORK/prop-orig/${f#"$HOME"/}")"
          cp -p -- "$f" "$WORK/prop-orig/${f#"$HOME"/}"
          EDITED[$f]=1
        fi
        printf '# synthetic edit %s-%s\n' "$k" "$RANDOM" >> "$f"
        ops+=" edit ${f#"$HOME"/};" ;;
      2)
        mapfile -t cand < <(printf '%s\n' "${!EDITED[@]}" | LC_ALL=C sort)
        f=${cand[RANDOM % ${#cand[@]}]}
        cp -p -- "$WORK/prop-orig/${f#"$HOME"/}" "$f"
        unset 'EDITED[$f]'
        ops+=" undo ${f#"$HOME"/};" ;;
      3)
        if (( RANDOM % 2 )); then R_REV=$((1 - R_REV)); ops+=" AGENT_REVIEWER b=$R_REV;"
        else R_SHIP=$((1 - R_SHIP)); ops+=" SKILL_SHIP b=$R_SHIP;"; fi
        overrides ;;
    esac
  done
  if_install "$KP"
  code "R10 case $k: exit 0 (T2_SEED=$SEED)" 0
  check_case "$k" "${ops:- nothing}"
done

(( fail == 0 )) || printf '# T2_SEED=%s reproduces this run\n' "$SEED"
finish
