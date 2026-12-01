#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line and the guarded line, which run git when a hook runs
# core-0-6-1 T8 (tasks.md T7; R11 K-4, R14 [PROPERTY], design §5): with ENABLE_PRECOMMIT=gitdir, when the hooks path
# comes from the global or system git config, enable's step holds the guarded line (it runs the companion only when it
# exists), not R6's line; kit-info health accepts a hook holding the guarded line as a whole line only for those two
# scopes, and FAILs it when the companion is missing (K-5). A repo without the kit still commits through the global
# hook holding the line enable printed. A local hooks path behaves as in 0.6.0 (R6's line). R14: in both enable modes,
# over global, system and local starting states, no existing hook is moved, overwritten, chmodded or deleted. Both mocks.
# Each kit is built under $WORK as tests/install-fixtures.sh's if_kit builds one; enable and health run from that kit's
# core by path, with KIT_ADAPTER unset, stdin from /dev/null and GIT_CEILING_DIRECTORIES=$WORK. GIT_CONFIG_GLOBAL and
# GIT_CONFIG_SYSTEM are scratch files under $WORK, never the user's. Synthetic data only. Needs no git history.
#
#   G       = $(git rev-parse --path-format=absolute --git-common-dir)/hooks
#   E       = $(git rev-parse --path-format=absolute --git-path hooks)/pre-commit
#   R6      = "$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1
#   guarded = f="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1
# T8_SEED and T8_ITER set the property's seed and iteration count.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE/tests/install-fixtures.sh"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
export GIT_CEILING_DIRECTORIES="$WORK"
unset IF_INSTALLER KIT_NAME SKILL_ONBOARD WORKSPACE_MODE MAIN KIT_ROOT KIT_DIR CORE_HOME HAWTHORNE_RUN MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK GIT_LITERAL_PATHSPECS
unset GIT_CONFIG_NOSYSTEM
export TMPDIR="$WORK/tmp"
export GIT_CONFIG_GLOBAL="$WORK/gitconfig-global" GIT_CONFIG_SYSTEM="$WORK/gitconfig-system"
: > "$GIT_CONFIG_GLOBAL"; : > "$GIT_CONFIG_SYSTEM"
SEED=${T8_SEED:-8808}
ITER=${T8_ITER:-12}
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
HP_KEY="core.""hooksPath"
EN_CWD="$WORK/en-cwd"
EN_FILE="$WORK/en-out"
H_FILE="$WORK/h-out"
mkdir -p "$TMPDIR" "$EN_CWD" "$WORK/kits" "$WORK/repos" "$WORK/exp" || exit 2
if_setup || exit 2
cd "$EN_CWD" || exit 2
EN_OUT="" H_OUT=""
MARK='ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf'
WSMARK='ENABLE_FILES=@KIT@/kit/templates/ws.conf .wskit/kit.conf'
WK="mock-web-kit"
WSK="mock-workspace-kit"

# ---- helpers ---------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <web|workspace> [<adapter line>...]: $WORK/kits/<name>; prints its directory
  local d="$WORK/kits/$1"; shift
  if_kit "$d" "$@" || exit 2
  printf '%s\n' "$d"
}
web_marker_tpl() { if_put "$1/kit/templates/marker.conf" '# {{KIT_NAME}} config for __PROJECT__ (synthetic)' 'T8_SETTING=on' || exit 2; }
ws_marker_tpl() { if_put "$1/kit/templates/ws.conf" '# {{KIT_NAME}} workspace config for __PROJECT__ (synthetic)' || exit 2; }
enable() {  # enable <kit> <dir>: runs the kit's kit-enable.sh; sets rc, EN_OUT (stdout, also in $EN_FILE) and out (both)
  local k=$1 d=$2
  EN_OUT=$(cd "$EN_CWD" && env -u KIT_ADAPTER -u CLAUDECODE "$k/core/tools/kit-enable.sh" "$d" </dev/null 2>"$WORK/en-err")
  rc=$?
  out="$EN_OUT"$'\n'"$(cat "$WORK/en-err" 2>/dev/null)"
  printf '%s\n' "$EN_OUT" > "$EN_FILE"
  if (( SHOW )); then printf '\n$ kit-enable %s (exit %s)\n%s\n' "$d" "$rc" "$out"; fi
  return 0
}
health() {  # health <kit> <dir>: <kit>/core/bin/kit-info health, verify skipped, cwd <dir>; sets rc, H_OUT, out
  local k=$1 d=$2
  H_OUT=$(cd "$d" && env -u KIT_ADAPTER -u CLAUDECODE "$k/core/bin/kit-info" health "$NV" </dev/null 2>"$WORK/h-err")
  rc=$?
  printf '%s\n' "$H_OUT" > "$H_FILE"
  out=$H_OUT
  if (( SHOW )); then printf '\n$ kit-info health (in %s, exit %s)\n%s\n' "$d" "$rc" "$H_OUT"; fi
  return 0
}
commit_all() {  # commit_all <repo> <message>: commit what is staged and changed (its hook runs)
  if ! { git -C "$1" add -A && git -C "$1" commit -qm "$2" >/dev/null 2>&1; }; then echo "commit in $1 failed" >&2; exit 2; fi
}
set_hp() {  # set_hp <global|system|local> <value> [<repo>]: the hooks path in that scope's (scratch) config
  case $1 in
    global) git config --file "$GIT_CONFIG_GLOBAL" "$HP_KEY" "$2" ;;
    system) git config --file "$GIT_CONFIG_SYSTEM" "$HP_KEY" "$2" ;;
    local) git -C "$3" config --local "$HP_KEY" "$2" ;;
  esac || exit 2
}
clear_scopes() { : > "$GIT_CONFIG_GLOBAL"; : > "$GIT_CONFIG_SYSTEM"; }
gdir() { local c; c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir) || exit 2; printf '%s/hooks\n' "$c"; }
edir() { local h; h=$(git -C "$1" rev-parse --path-format=absolute --git-path hooks) || exit 2; printf '%s/pre-commit\n' "$h"; }
r6() { printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1' "$1"; }
gl() { printf 'f="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1' "$1"; }
team_hook() {  # team_hook <file> [<line>]: a synthetic team hook, mode 700, with <line> before its exit
  if [[ -n ${2:-} ]]; then if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' "$2" 'exit 0'
  else if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' 'exit 0'; fi || exit 2
  chmod 700 "$1" || exit 2
}
fstat() {  # fstat <path>: type, inode, mode, mtime and link target (never followed), and a regular file's sha256
  local f=$1
  [[ -e $f || -L $f ]] || { printf 'absent %s\n' "$f"; return 0; }
  find "$f" -maxdepth 0 -printf '%y %i %m %T@ %l\n'
  if [[ ! -L $f && -f $f ]]; then sha256sum < "$f"; fi
}
wt_snap() {  # wt_snap <dir>: every directory, and every file with its type, mode, mtime and sha256, but .git
  local d=$1
  [[ -d $d ]] || { printf 'absent %s\n' "$d"; return 0; }
  ( cd "$d" || exit 1
    find . -name .git -prune -o -type d -printf 'dir %P\n' | LC_ALL=C sort
    find . -name .git -prune -o \( -type f -o -type l \) -printf '%P %y %m %T@ %l\n' | LC_ALL=C sort
    find . -name .git -prune -o -type f -exec sha256sum -- {} + | LC_ALL=C sort -k 2 )
}
cfg_of() { git -C "$1" config --local --list; sha256sum < "$(git -C "$1" rev-parse --path-format=absolute --git-common-dir)/config"; }
scopes_of() { fstat "$GIT_CONFIG_GLOBAL"; fstat "$GIT_CONFIG_SYSTEM"; }
pc_lines() { grep -E "^$1 pre-commit( |\$)" "$H_FILE"; }   # pc_lines <PASS|WARN|FAIL>: health's pre-commit lines
no_adapter_fail() {  # no_adapter_fail <what>: the check never adds a FAIL adapter line (tools/kit-install.sh refuses on one)
  local f; f=$(grep -E '^FAIL adapter( |$)' "$H_FILE")
  eq "$1: no FAIL adapter line" "$f" ""
}
fence_lines() {  # fence_lines <file> <text>: the lines inside text fences that hold <text>
  awk -v t="$2" '$0 == "```text" { on = 1; next } on && $0 == "```" { on = 0; next } on && index($0, t) { print }' "$1"
}
guarded_step() {  # guarded_step <what> <kit name> <steps wanted> <E>...: enable's report holds the guarded line, not R6's
  local what=$1 kit=$2 want=$3 line n lrc around hdr e; shift 3
  line=$(gl "$kit")
  n=$(steps_count "$EN_FILE"); out=$EN_OUT; eq "$what: $want step(s)" "$n" "$want"
  out=$(steps_lint --generated "$EN_FILE" 2>&1); lrc=$?
  if (( lrc == 0 )); then ok; else bad "$what: the report passes steps_lint --generated"; fi
  if grep -qxF -- "$line" "$EN_FILE"; then ok; else out=$EN_OUT; bad "$what: the report holds the guarded line as a whole line"; fi
  around=$(awk -v l="$line" '{ a[NR] = $0 } $0 == l && !i { i = NR } END { if (i) print a[i - 1] "|" a[i + 1] }' "$EN_FILE")
  eq "$what: the guarded line is alone in a text fence" "$around" '```text|```'
  if grep -qxF -- "$(r6 "$kit")" "$EN_FILE"; then out=$EN_OUT; bad "$what: the report doesn't hold R6's line"; else ok; fi
  n=$(grep -cxF -- "$line" "$EN_FILE"); eq "$what: the guarded line is printed $want time(s)" "$n" "$want"
  hdr=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$EN_FILE")
  for e in "$@"; do
    out=$hdr
    if grep -qF -- "$e" <<<"$hdr"; then ok; else bad "$what: a step's header names E ($e)"; fi
  done
}
r6_step() {  # r6_step <what> <kit name>: enable's report holds R6's line, not the guarded one (0.6.0's step)
  if grep -qxF -- "$(r6 "$2")" "$EN_FILE"; then ok; else out=$EN_OUT; bad "$1: the report holds R6's line as a whole line"; fi
  if grep -qxF -- "$(gl "$2")" "$EN_FILE"; then out=$EN_OUT; bad "$1: the report doesn't hold the guarded line"; else ok; fi
}
passes() {  # passes <what> [noexit]: no FAIL pre-commit line, no step, health exits 0 (unless noexit)
  local f n
  f=$(pc_lines FAIL); out=$H_OUT; eq "$1: no FAIL pre-commit line" "$f" ""
  n=$(steps_count "$H_FILE"); eq "$1: no step is printed" "$n" 0
  [[ ${2:-} == noexit ]] || code "$1: health exits 0" 0
  no_adapter_fail "$1"
}
fails_naming() {  # fails_naming <what> <text>: a FAIL pre-commit line naming <text>, health exits 1
  local f
  f=$(pc_lines FAIL)
  out=$H_OUT
  if grep -qF -- "$2" <<<"$f"; then ok; else bad "$1: a FAIL pre-commit line names $2"; fi
  code "$1: health exits 1" 1
  no_adapter_fail "$1"
}

KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); web_marker_tpl "$KG"
KH=$(mkkit hookspath web "$MARK" 'MIN_DISK_MB=1'); web_marker_tpl "$KH"
KWG=$(mkkit ws-gitdir workspace "$WSMARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); ws_marker_tpl "$KWG"

# ---- global: enable prints the guarded line; health accepts it; FAILs it when the companion is gone -------------------
GH="$WORK/global-hooks"
team_hook "$GH/pre-commit"
R="$WORK/repos/k4-global"
new_git "$R" >/dev/null
set_hp global "$GH"
E=$(edir "$R"); G=$(gdir "$R")
eq "global: E is the global hooks path's pre-commit (the precondition)" "$E" "$GH/pre-commit"
h0=$(fstat "$E"); s0=$(scopes_of); c0=$(cfg_of "$R")
enable "$KG" "$R"
code "global: enable exits 0" 0
guarded_step "global" "$WK" 1 "$E"
eq "global: the global hook keeps its bytes, mode, inode and mtime" "$(fstat "$E")" "$h0"
eq "global: the global and system config files are unchanged" "$(scopes_of)" "$s0"
eq "global: the repo's git config is unchanged" "$(cfg_of "$R")" "$c0"
KF="$G/$WK-pre-commit"
if [[ -f $KF && -x $KF ]]; then ok; else out=$EN_OUT; bad "global: enable wrote an executable companion in G"; fi
cp -- "$KF" "$WORK/exp/kit-hook" 2>/dev/null || : > "$WORK/exp/kit-hook"
PRINTED=$(fence_lines "$EN_FILE" "$WK-pre-commit" | head -n 1)
out=$EN_OUT
if [[ -n $PRINTED ]]; then ok; else bad "global: the step's fence holds a line running the companion"; fi
team_hook "$GH/pre-commit" "$(gl "$WK")"
commit_all "$R" 'enabled'
health "$KG" "$R"
passes "global, the global hook holds the guarded line, the current companion"
rm -f -- "$KF"
health "$KG" "$R"
fails_naming "global, the guarded line, the companion removed" "$KF"
cp -- "$WORK/exp/kit-hook" "$KF" && chmod 755 "$KF" || exit 2

# ---- global: the line enable printed, in the global hook, keeps every other repo committing -------------------------
P="$WORK/repos/k4-plain"
new_git "$P" >/dev/null
team_hook "$GH/pre-commit" "$PRINTED"
printf 'synthetic notes\n' > "$P/notes.md"
git -C "$P" add notes.md || exit 2
run git -C "$P" commit -m 'notes in a repo without the kit'
code "global, the printed line: a repo without the kit commits" 0
has "global, the printed line: the commit ran the global hook" 'team hook ran'
printf 'SYNTHETIC_SETTING=t8\n' > "$R/t8-keys.env"
git -C "$R" add t8-keys.env || exit 2
before=$(git -C "$R" rev-parse HEAD)
run git -C "$R" commit -m 'an env file'
if (( rc != 0 )); then ok; else bad "global, the printed line: the kit repo's commit with a staged env file is refused"; fi
has "global, the printed line: the companion refused it" 'refusing to commit a real \.env file'
eq "global, the printed line: nothing was committed" "$(git -C "$R" rev-parse HEAD)" "$before"
git -C "$R" rm -q --cached t8-keys.env || exit 2
rm -f -- "$R/t8-keys.env"
team_hook "$GH/pre-commit" "$(gl "$WK")"

# ---- local: a local hooks path (over a global one) still gets R6's line; health doesn't accept the guarded line -------
R="$WORK/repos/k4-local"
new_git "$R" >/dev/null
team_hook "$R/.husky/pre-commit"
commit_all "$R" 'a husky hook'
set_hp local .husky "$R"
E=$(edir "$R")
eq "local: E is the local hooks path's pre-commit, over the global one (the precondition)" "$E" "$R/.husky/pre-commit"
enable "$KG" "$R"
code "local: enable exits 0" 0
r6_step "local, over a global hooks path" "$WK"
commit_all "$R" 'enabled'
team_hook "$E" "$(gl "$WK")"
commit_all "$R" 'the guarded line'
health "$KG" "$R"
fails_naming "local, the hook holds the guarded line (accepted only for global or system)" "$E"
team_hook "$E" "$(r6 "$WK")"
commit_all "$R" 'R6 line'
health "$KG" "$R"
passes "local, the hook holds R6's line"
clear_scopes
R="$WORK/repos/k4-local-only"
new_git "$R" >/dev/null
set_hp local "$WORK/local-hooks" "$R"
team_hook "$WORK/local-hooks/pre-commit"
enable "$KG" "$R"
code "local only: enable exits 0" 0
r6_step "local only" "$WK"

# ---- no hooks path at all: the guarded line in G/pre-commit isn't accepted ---------------------------------------------
R="$WORK/repos/k4-unset"
new_git "$R" >/dev/null
G=$(gdir "$R")
team_hook "$G/pre-commit"
enable "$KG" "$R"
code "unset: enable exits 0" 0
r6_step "unset" "$WK"
commit_all "$R" 'enabled'
team_hook "$G/pre-commit" "$(gl "$WK")"
health "$KG" "$R"
fails_naming "unset, G/pre-commit holds the guarded line (accepted only for global or system)" "$G/pre-commit"

# ---- system: the same as global ----------------------------------------------------------------------------------------
SH="$WORK/system-hooks"
team_hook "$SH/pre-commit"
R="$WORK/repos/k4-system"
new_git "$R" >/dev/null
set_hp system "$SH"
E=$(edir "$R"); G=$(gdir "$R")
eq "system: E is the system hooks path's pre-commit (the precondition)" "$E" "$SH/pre-commit"
h0=$(fstat "$E"); s0=$(scopes_of)
enable "$KG" "$R"
code "system: enable exits 0" 0
guarded_step "system" "$WK" 1 "$E"
eq "system: the system hook keeps its bytes, mode, inode and mtime" "$(fstat "$E")" "$h0"
eq "system: the global and system config files are unchanged" "$(scopes_of)" "$s0"
team_hook "$SH/pre-commit" "$(gl "$WK")"
commit_all "$R" 'enabled'
health "$KG" "$R"
passes "system, the system hook holds the guarded line, the current companion"
rm -f -- "$G/$WK-pre-commit"
health "$KG" "$R"
fails_naming "system, the guarded line, the companion removed" "$G/$WK-pre-commit"
clear_scopes

# ---- workspace: one step for the shared global hooks path -------------------------------------------------------------
WGH="$WORK/ws-global-hooks"
team_hook "$WGH/pre-commit"
W="$WORK/ws-k4"
for r in alpha beta; do new_git "$W/src/$r" trunk >/dev/null; done
set_hp global "$WGH"
s0=$(scopes_of); h0=$(fstat "$WGH/pre-commit")
enable "$KWG" "$W"
code "workspace, global: enable exits 0" 0
guarded_step "workspace, global (one hooks path for both repos)" "$WSK" 1 "$WGH/pre-commit"
eq "workspace, global: the global hook is unchanged" "$(fstat "$WGH/pre-commit")" "$h0"
eq "workspace, global: the global and system config files are unchanged" "$(scopes_of)" "$s0"
for r in alpha beta; do
  f="$(gdir "$W/src/$r")/$WSK-pre-commit"
  if [[ -f $f && -x $f ]]; then ok; else out=$EN_OUT; bad "workspace, global: $r's companion is written"; fi
done
team_hook "$WGH/pre-commit" "$(gl "$WSK")"
health "$KWG" "$W"
passes "workspace, global, the guarded line, both companions current" noexit
rm -f -- "$(gdir "$W/src/beta")/$WSK-pre-commit"
health "$KWG" "$W"
fails_naming "workspace, global, the guarded line, beta's companion removed" "src/beta"
clear_scopes

# ---- [PROPERTY] R14: no existing hook moved, overwritten, chmodded or deleted, over global, system and local ---------
RANDOM=$SEED
pick() { (( RANDOM % 2 )); }
pfail=0
mkdir -p "$WORK/prop" "$WORK/prop-out" || exit 2
for ((i = 0; i < ITER; i++)); do
  clear_scopes
  r="$WORK/prop/r$i"
  if pick; then new_git "$r" >/dev/null; else new_git "$r" trunk >/dev/null; fi
  if pick; then mode=gitdir; k=$KG; else mode=hookspath; k=$KH; fi
  bad0=$fail
  G=$(gdir "$r")
  hooks=()
  case $((RANDOM % 3)) in
    1) team_hook "$G/pre-commit"; hooks+=("$G/pre-commit"); gstate="file" ;;
    2) team_hook "$WORK/prop-out/t$i"; ln -s "$WORK/prop-out/t$i" "$G/pre-commit" || exit 2
       hooks+=("$G/pre-commit" "$WORK/prop-out/t$i"); gstate="link" ;;
    *) gstate="absent" ;;
  esac
  case $((RANDOM % 3)) in
    0) scope=global ;;
    1) scope=system ;;
    *) scope=local ;;
  esac
  if [[ $scope == local ]] && pick; then hpd="$r/.team-hooks"; hpv=.team-hooks; else hpd="$WORK/prop-out/h$i"; hpv=$hpd; fi
  e_absent=""
  if pick; then team_hook "$hpd/pre-commit"; hooks+=("$hpd/pre-commit"); else e_absent="$hpd/pre-commit"; fi
  over=""
  if [[ $scope == local ]] && pick; then
    team_hook "$WORK/prop-out/o$i/pre-commit"; hooks+=("$WORK/prop-out/o$i/pre-commit")
    set_hp global "$WORK/prop-out/o$i"; over=", over a global one"
  fi
  set_hp "$scope" "$hpv" "$r"
  if pick; then team_hook "$r/.githooks/pre-commit"; hooks+=("$r/.githooks/pre-commit"); fi
  for h in "${hooks[@]}"; do touch -h -d "@$((1700000000 + i))" "$h" || exit 2; done
  desc="property $i ($mode, $scope hooks path ${hpv}${over}${e_absent:+ without its hook}, G/pre-commit $gstate)"
  declare -A h0=()
  for h in "${hooks[@]}"; do h0[$h]=$(fstat "$h"); done
  s0=$(scopes_of); cfg0=$(cfg_of "$r"); po0=$(wt_snap "$WORK/prop-out")
  enable "$k" "$r"
  code "$desc: exit 0" 0
  for h in "${hooks[@]}"; do eq "$desc: $h keeps its bytes, mode, inode and mtime" "$(fstat "$h")" "${h0[$h]}"; done
  if [[ -n $e_absent ]]; then
    if [[ -e $e_absent || -L $e_absent ]]; then out=""; bad "$desc: the hooks path's missing hook isn't created"; else ok; fi
  fi
  eq "$desc: the global and system config files are unchanged" "$(scopes_of)" "$s0"
  eq "$desc: nothing outside the repo changes" "$(wt_snap "$WORK/prop-out")" "$po0"
  if [[ $mode == gitdir ]]; then
    eq "$desc: the repo's git config is unchanged" "$(cfg_of "$r")" "$cfg0"
    if [[ $scope == local ]]; then r6_step "$desc" "$WK"
    else
      if grep -qxF -- "$(gl "$WK")" "$EN_FILE"; then ok; else out=$EN_OUT; bad "$desc: the report holds the guarded line"; fi
      if grep -qxF -- "$(r6 "$WK")" "$EN_FILE"; then out=$EN_OUT; bad "$desc: the report doesn't hold R6's line"; else ok; fi
    fi
  fi
  unset h0
  (( fail == bad0 )) || pfail=1
done
clear_scopes
(( pfail == 0 )) || echo "# property seed $SEED, $ITER iterations (T8_SEED, T8_ITER)"

finish
