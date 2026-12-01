#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-6-1 T10 (tasks.md T9; R12 K-7, D-2 A; R14 [PROPERTY]): with ENABLE_PRECOMMIT=hookspath (the default), enable
# sets the hooks path to .githooks, and an existing <common dir>/hooks/pre-commit (a file or a link, even a dangling
# one) then stops running. Enable names it in a note holding "stops running once core.hooksPath is set" and leaves it
# exactly as it was. No hook, no note. A hooks path that is already set (local or global) is left alone with 0.6.0's
# note only, and gitdir mode, which never sets the hooks path, adds no such note. A workspace gets one note per repo
# that has such a hook. R14: over random starting states (mode, the hook's shape, a prior hooks path), no existing hook
# is moved, overwritten, chmodded or deleted, and the note appears exactly when enable sets the hooks path over an
# existing hook. Both mocks. Each kit is built under $WORK as tests/install-fixtures.sh's if_kit builds one; enable runs
# from that kit's core by path. GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM are scratch files. Synthetic data only. Needs
# no git history. T10_SEED and T10_ITER set the property's seed and iteration count.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE/tests/install-fixtures.sh"
export GIT_CEILING_DIRECTORIES="$WORK"
unset IF_INSTALLER KIT_NAME SKILL_ONBOARD WORKSPACE_MODE MAIN KIT_ROOT KIT_DIR CORE_HOME HAWTHORNE_RUN MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK GIT_LITERAL_PATHSPECS
unset GIT_CONFIG_NOSYSTEM
export TMPDIR="$WORK/tmp"
export GIT_CONFIG_GLOBAL="$WORK/gitconfig-global" GIT_CONFIG_SYSTEM="$WORK/gitconfig-system"
: > "$GIT_CONFIG_GLOBAL"; : > "$GIT_CONFIG_SYSTEM"
SEED=${T10_SEED:-1010}
ITER=${T10_ITER:-24}
HP_KEY="core.""hooksPath"
SHADOW="stops running once ${HP_KEY} is set"   # R12's text
EN_CWD="$WORK/en-cwd"
EN_FILE="$WORK/en-out"
mkdir -p "$TMPDIR" "$EN_CWD" "$WORK/kits" "$WORK/repos" "$WORK/outside" || exit 2
if_setup || exit 2
cd "$EN_CWD" || exit 2
EN_OUT=""
MARK='ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf'
WSMARK='ENABLE_FILES=@KIT@/kit/templates/ws.conf .wskit/kit.conf'

# ---- helpers ---------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <web|workspace> [<adapter line>...]: $WORK/kits/<name>; prints its directory
  local d="$WORK/kits/$1"; shift
  if_kit "$d" "$@" || exit 2
  printf '%s\n' "$d"
}
web_marker_tpl() { if_put "$1/kit/templates/marker.conf" '# {{KIT_NAME}} config for __PROJECT__ (synthetic)' 'T10_SETTING=on' || exit 2; }
ws_marker_tpl() { if_put "$1/kit/templates/ws.conf" '# {{KIT_NAME}} workspace config for __PROJECT__ (synthetic)' || exit 2; }
enable() {  # enable <kit> <dir>: the kit's kit-enable.sh; sets rc, EN_OUT (stdout, also in $EN_FILE) and out (both)
  local k=$1 d=$2
  EN_OUT=$(cd "$EN_CWD" && env -u KIT_ADAPTER -u CLAUDECODE "$k/core/tools/kit-enable.sh" "$d" </dev/null 2>"$WORK/en-err")
  rc=$?
  out="$EN_OUT"$'\n'"$(cat "$WORK/en-err" 2>/dev/null)"
  printf '%s\n' "$EN_OUT" > "$EN_FILE"
  if (( SHOW )); then printf '\n$ kit-enable %s (exit %s)\n%s\n' "$d" "$rc" "$out"; fi
  return 0
}
gdir() { local c; c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir) || exit 2; printf '%s/hooks\n' "$c"; }
team_hook() {  # team_hook <file>: a synthetic team hook, mode 700, with a fixed mtime
  if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' 'exit 0' || exit 2
  chmod 700 "$1" || exit 2
  touch -h -d @1700000000 "$1" || exit 2
}
fstat() {  # fstat <path>: type, inode, mode, mtime and link target (never followed), and a regular file's sha256
  local f=$1
  [[ -e $f || -L $f ]] || { printf 'absent %s\n' "$f"; return 0; }
  find "$f" -maxdepth 0 -printf '%y %i %m %T@ %l\n'
  if [[ ! -L $f && -f $f ]]; then sha256sum < "$f"; fi
}
shadow_lines() { grep -F -- "$SHADOW" "$EN_FILE"; }   # the report's lines holding R12's text
set_hp() {  # set_hp <global|local> <value> [<repo>]: the hooks path in that scope's (scratch) config
  case $1 in
    global) git config --file "$GIT_CONFIG_GLOBAL" "$HP_KEY" "$2" ;;
    local) git -C "$3" config --local "$HP_KEY" "$2" ;;
  esac || exit 2
}
one_note() {  # one_note <what> <hook path suffix>: exactly one note holding R12's text, and it names the hook
  local l n
  l=$(shadow_lines)
  n=$(grep -c . <<<"$l")
  out=$EN_OUT
  eq "$1: one note holds \"$SHADOW\"" "$n" 1
  if grep -qF -- "$2" <<<"$l"; then ok; else bad "$1: the note names $2"; fi
  if grep -qE -- '^    - ' <<<"$l"; then ok; else bad "$1: it is in the report's notes"; fi
}
no_note() {  # no_note <what>: no line of the report holds R12's text
  local l
  l=$(shadow_lines)
  out=$EN_OUT
  eq "$1: no note holds \"$SHADOW\"" "$l" ""
}

KH=$(mkkit hookspath web "$MARK" 'MIN_DISK_MB=1'); web_marker_tpl "$KH"
KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); web_marker_tpl "$KG"
KWH=$(mkkit ws-hookspath workspace "$WSMARK" 'MIN_DISK_MB=1'); ws_marker_tpl "$KWH"

# ---- an existing .git/hooks/pre-commit: the note, its bytes unchanged ------------------------------------------------
R="$WORK/repos/file"
new_git "$R" >/dev/null
G=$(gdir "$R")
team_hook "$G/pre-commit"
h0=$(fstat "$G/pre-commit")
enable "$KH" "$R"
code "a hook file: enable exits 0" 0
eq "a hook file: enable set the hooks path to .githooks (the precondition)" "$(git -C "$R" config --local --get "$HP_KEY")" ".githooks"
one_note "a hook file" ".git/hooks/pre-commit"
eq "a hook file: it keeps its bytes, mode, inode and mtime" "$(fstat "$G/pre-commit")" "$h0"

# ---- no hook, no note ------------------------------------------------------------------------------------------------
R="$WORK/repos/none"
new_git "$R" >/dev/null
G=$(gdir "$R")
rm -f -- "$G/pre-commit"
enable "$KH" "$R"
code "no hook: enable exits 0" 0
no_note "no hook"
if [[ -e $G/pre-commit || -L $G/pre-commit ]]; then out=$EN_OUT; bad "no hook: none is created in .git/hooks"; else ok; fi

# ---- a dangling link gets the note, and stays as it was --------------------------------------------------------------
R="$WORK/repos/dangling"
new_git "$R" >/dev/null
G=$(gdir "$R")
ln -s -- ../../no-such-hook "$G/pre-commit" || exit 2
h0=$(fstat "$G/pre-commit")
enable "$KH" "$R"
code "a dangling link: enable exits 0" 0
one_note "a dangling link" ".git/hooks/pre-commit"
eq "a dangling link: it is unchanged" "$(fstat "$G/pre-commit")" "$h0"
if [[ -e $G/pre-commit ]]; then bad "a dangling link: it still points nowhere"; else ok; fi

# ---- a link to a hook outside the repo: the note; link and hook unchanged ---------------------------------------------
R="$WORK/repos/link"
new_git "$R" >/dev/null
G=$(gdir "$R")
team_hook "$WORK/outside/link-hook"
ln -s -- "$WORK/outside/link-hook" "$G/pre-commit" || exit 2
h0=$(fstat "$G/pre-commit"); t0=$(fstat "$WORK/outside/link-hook")
enable "$KH" "$R"
code "a link: enable exits 0" 0
one_note "a link" ".git/hooks/pre-commit"
eq "a link: it is unchanged" "$(fstat "$G/pre-commit")" "$h0"
eq "a link: the hook it points to is unchanged" "$(fstat "$WORK/outside/link-hook")" "$t0"

# ---- a foreign hooks path: only 0.6.0's note -------------------------------------------------------------------------
R="$WORK/repos/foreign-local"
new_git "$R" >/dev/null
G=$(gdir "$R")
team_hook "$G/pre-commit"
set_hp local .husky "$R"
h0=$(fstat "$G/pre-commit")
enable "$KH" "$R"
code "a local foreign hooks path: enable exits 0" 0
no_note "a local foreign hooks path"
has "a local foreign hooks path: 0.6.0's note" "is '\.husky': left alone"
eq "a local foreign hooks path: the hooks path is left alone" "$(git -C "$R" config --local --get "$HP_KEY")" ".husky"
eq "a local foreign hooks path: the hook is unchanged" "$(fstat "$G/pre-commit")" "$h0"

R="$WORK/repos/foreign-global"
new_git "$R" >/dev/null
G=$(gdir "$R")
team_hook "$G/pre-commit"
set_hp global "$WORK/outside/global-hooks"
h0=$(fstat "$G/pre-commit")
enable "$KH" "$R"
code "a global foreign hooks path: enable exits 0" 0
no_note "a global foreign hooks path"
has "a global foreign hooks path: 0.6.0's note" "left alone"
eq "a global foreign hooks path: the hook is unchanged" "$(fstat "$G/pre-commit")" "$h0"
: > "$GIT_CONFIG_GLOBAL"

# ---- gitdir mode never sets the hooks path: no such note --------------------------------------------------------------
R="$WORK/repos/gitdir"
new_git "$R" >/dev/null
G=$(gdir "$R")
team_hook "$G/pre-commit"
h0=$(fstat "$G/pre-commit")
enable "$KG" "$R"
code "gitdir: enable exits 0" 0
no_note "gitdir"
eq "gitdir: the hook is unchanged" "$(fstat "$G/pre-commit")" "$h0"

# ---- a workspace: a note per repo that has such a hook ---------------------------------------------------------------
W="$WORK/ws"
for r in alpha beta gamma; do new_git "$W/src/$r" >/dev/null; done
team_hook "$(gdir "$W/src/alpha")/pre-commit"
ln -s -- ../../no-such-hook "$(gdir "$W/src/beta")/pre-commit" || exit 2
rm -f -- "$(gdir "$W/src/gamma")/pre-commit"
ha=$(fstat "$(gdir "$W/src/alpha")/pre-commit"); hb=$(fstat "$(gdir "$W/src/beta")/pre-commit")
enable "$KWH" "$W"
code "workspace: enable exits 0" 0
l=$(shadow_lines); out=$EN_OUT
eq "workspace: two notes hold \"$SHADOW\"" "$(grep -c . <<<"$l")" 2
if grep -qF -- "alpha/.git/hooks/pre-commit" <<<"$l"; then ok; else bad "workspace: a note names alpha's hook"; fi
if grep -qF -- "beta/.git/hooks/pre-commit" <<<"$l"; then ok; else bad "workspace: a note names beta's (dangling) hook"; fi
if grep -qF -- "gamma" <<<"$l"; then bad "workspace: no note names gamma, which has no hook"; else ok; fi
eq "workspace: alpha's hook is unchanged" "$(fstat "$(gdir "$W/src/alpha")/pre-commit")" "$ha"
eq "workspace: beta's link is unchanged" "$(fstat "$(gdir "$W/src/beta")/pre-commit")" "$hb"

# ---- [PROPERTY] R12 + R14: the note exactly when enable sets the hooks path over a hook; no hook is ever touched -------
RANDOM=$SEED
pfail=0
for ((i = 0; i < ITER; i++)); do
  : > "$GIT_CONFIG_GLOBAL"
  r="$WORK/prop/r$i"
  new_git "$r" >/dev/null
  G=$(gdir "$r")
  rm -f -- "$G/pre-commit"
  if (( RANDOM % 2 )); then mode=gitdir; k=$KG; else mode=hookspath; k=$KH; fi
  case $((RANDOM % 4)) in
    0) gstate="absent" ;;
    1) gstate="file"; team_hook "$G/pre-commit" ;;
    2) gstate="link"; team_hook "$WORK/outside/p$i"; ln -s -- "$WORK/outside/p$i" "$G/pre-commit" || exit 2 ;;
    *) gstate="dangling"; ln -s -- "../../p$i-nowhere" "$G/pre-commit" || exit 2 ;;
  esac
  case $((RANDOM % 3)) in
    0) prior=none ;;
    1) prior=local; set_hp local .team-hooks "$r" ;;
    *) prior=global; set_hp global "$WORK/outside/g$i" ;;
  esac
  desc="property $i ($mode, .git/hooks/pre-commit $gstate, prior hooks path $prior)"
  bad0=$fail
  h0=$(fstat "$G/pre-commit")
  t0=""; [[ $gstate != link ]] || t0=$(fstat "$WORK/outside/p$i")
  enable "$k" "$r"
  code "$desc: exit 0" 0
  eq "$desc: .git/hooks/pre-commit keeps its bytes, mode, inode, mtime and target" "$(fstat "$G/pre-commit")" "$h0"
  [[ $gstate != link ]] || eq "$desc: the hook its link points to is unchanged" "$(fstat "$WORK/outside/p$i")" "$t0"
  if [[ $mode == hookspath && $prior == none && $gstate != absent ]]; then one_note "$desc" ".git/hooks/pre-commit"
  else no_note "$desc"; fi
  (( fail == bad0 )) || pfail=1
done
: > "$GIT_CONFIG_GLOBAL"
(( pfail == 0 )) || echo "# property seed $SEED, $ITER iterations (T10_SEED, T10_ITER)"

finish
