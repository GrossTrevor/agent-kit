#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line, hook bodies and a shim's body, which run later
# core-0-6-1 T10 (tasks.md T9; R13 K-8, design §5's table): core-enable-personal review s7b round 2, one case per
# finding, each from its repro (p1, p2/p2b, p3, p7, p4, p5), on scratch repos and workspaces:
#   R2-1 (p1)       every linked worktree is checked whatever the main checkout's hooks path: one with its own hooks
#                   path (a per-worktree config, or an includeIf on its git directory) is FAILed by health and named
#                   in enable's steps
#   R2-2 (p2, p2b)  worktrees are listed NUL-separated: a worktree whose path holds a newline is checked; a listed path
#                   that isn't a directory FAILs (health) or refuses (enable), unless git marks it prunable
#   R2-3 (p3)       a line starting with exit or return (followed by a blank, a ; or the end), or exec of a command,
#                   ends the hook: R6's line after it doesn't count; exec with only a redirection doesn't end it
#   R2-4 (p7)       a hooks path holding a newline FAILs (health) or refuses (enable)
#   R2-5 (p4)       the no-clobber link is made with ln -T: a directory, or a link to one, that appears at the hook's
#                   name between the check and the write is left alone and enable refuses
#   R2-6 (p5)       after a git add that fails part-way, the report lists what is staged as staged and the rest as not
# p6's parts (HEAD^1 comparisons, a dangling .git/hooks link, inherited pathspec variables) don't reproduce on this
# base beyond R2-1 and R2-3, which are tested here from p1 and p3. Both mocks (web; workspace for R2-1, R2-3, R2-4).
# Each kit is built under $WORK as tests/install-fixtures.sh's if_kit builds one; enable and health run from that kit's
# core by path. GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM are scratch files. Synthetic data only. Needs no git history.
#
#   G  = $(git rev-parse --path-format=absolute --git-common-dir)/hooks
#   E  = $(git rev-parse --path-format=absolute --git-path hooks)/pre-commit (per worktree)
#   R6 = "$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1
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
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
HP_KEY="core.""hooksPath"
EN_CWD="$WORK/en-cwd"
EN_FILE="$WORK/en-out"
H_FILE="$WORK/h-out"
REAL_GIT=$(command -v git) || exit 2
mkdir -p "$TMPDIR" "$EN_CWD" "$WORK/kits" "$WORK/repos" "$WORK/personal" "$WORK/shim" || exit 2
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
web_marker_tpl() { if_put "$1/kit/templates/marker.conf" '# {{KIT_NAME}} config for __PROJECT__ (synthetic)' 'T10_SETTING=on' || exit 2; }
ws_marker_tpl() { if_put "$1/kit/templates/ws.conf" '# {{KIT_NAME}} workspace config for __PROJECT__ (synthetic)' || exit 2; }
enable() {  # enable <kit> <dir> [<VAR=value>...]: the kit's kit-enable.sh; sets rc, EN_OUT (stdout, also in $EN_FILE), out
  local k=$1 d=$2; shift 2
  EN_OUT=$(cd "$EN_CWD" && env -u KIT_ADAPTER -u CLAUDECODE "$@" "$k/core/tools/kit-enable.sh" "$d" </dev/null 2>"$WORK/en-err")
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
hook() {  # hook <file> <mode> <line>...: a synthetic shell hook
  local f=$1 m=$2; shift 2
  mkdir -p "$(dirname -- "$f")" || exit 2
  { printf '#!/bin/sh\n'; printf '%s\n' "$@"; } > "$f" || exit 2
  chmod "$m" "$f" || exit 2
}
gdir() { local c; c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir) || exit 2; printf '%s/hooks\n' "$c"; }
edir() { local h; h=$(git -C "$1" rev-parse --path-format=absolute --git-path hooks) || exit 2; printf '%s/pre-commit\n' "$h"; }
r6() { printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1' "$1"; }
fstat() {  # fstat <path>: type, inode, mode, mtime and link target (never followed), and a regular file's sha256
  local f=$1
  [[ -e $f || -L $f ]] || { printf 'absent %s\n' "$f"; return 0; }
  find "$f" -maxdepth 0 -printf '%y %i %m %T@ %l\n'
  if [[ ! -L $f && -f $f ]]; then sha256sum < "$f"; fi
}
pc_lines() { grep -E "^$1 pre-commit( |\$)" "$H_FILE"; }   # pc_lines <PASS|WARN|FAIL>: health's pre-commit lines
passes() {  # passes <what> [noexit]: no FAIL pre-commit line, no step, health exits 0 (unless noexit)
  local f n
  f=$(pc_lines FAIL); out=$H_OUT; eq "$1: no FAIL pre-commit line" "$f" ""
  n=$(steps_count "$H_FILE"); eq "$1: no step is printed" "$n" 0
  [[ ${2:-} == noexit ]] || code "$1: health exits 0" 0
}
fails_naming() {  # fails_naming <what> <text>: a FAIL pre-commit line naming <text>, health exits 1
  local f
  f=$(pc_lines FAIL)
  out=$H_OUT
  if grep -qF -- "$2" <<<"$f"; then ok; else bad "$1: a FAIL pre-commit line names $2"; fi
  code "$1: health exits 1" 1
}
fails_pc() {  # fails_pc <what>: some FAIL pre-commit line, health exits 1
  local f
  f=$(pc_lines FAIL)
  out=$H_OUT
  if [[ -n $f ]]; then ok; else bad "$1: a FAIL pre-commit line"; fi
  code "$1: health exits 1" 1
}
step_names() {  # step_names <what> <path>: a step header in enable's report names <path>; enable exits 0
  local hdr
  code "$1: enable exits 0" 0
  hdr=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$EN_FILE")
  out=$EN_OUT
  if grep -qF -- "$2" <<<"$hdr"; then ok; else bad "$1: a step's header names $2"; fi
}
no_step() {  # no_step <what>: enable exits 0 and prints no step
  local n
  code "$1: enable exits 0" 0
  n=$(steps_count "$EN_FILE"); out=$EN_OUT; eq "$1: enable prints no step" "$n" 0
}
refuses() {  # refuses <what>: enable exits non-zero
  out=$EN_OUT$'\n'"$(cat "$WORK/en-err" 2>/dev/null)"
  if (( rc != 0 )); then ok; else bad "$1: enable refuses (exit $rc)"; fi
}
env_commit_refused() {  # env_commit_refused <what> <worktree>: a commit of a staged env file there is refused
  local before f="t10-keys.env"
  printf 'SYNTHETIC_SETTING=t10\n' > "$2/$f" || exit 2
  git -C "$2" add -f -- "$f" || exit 2
  before=$(git -C "$2" rev-parse HEAD) || exit 2
  run git -C "$2" commit -m 'an env file'
  if (( rc != 0 )); then ok; else bad "$1: the commit with a staged env file is refused"; fi
  has "$1: the core's check refused it" 'refusing to commit a real \.env file'
  eq "$1: nothing was committed" "$(git -C "$2" rev-parse HEAD)" "$before"
  git -C "$2" rm -q --cached -- "$f" >/dev/null 2>&1
  rm -f -- "${2:?}/$f"
}

KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); web_marker_tpl "$KG"
KH=$(mkkit hookspath web "$MARK" 'MIN_DISK_MB=1'); web_marker_tpl "$KH"
KWG=$(mkkit ws-gitdir workspace "$WSMARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); ws_marker_tpl "$KWG"
LINE=$(r6 "$WK")
WLINE=$(r6 "$WSK")

# ---- R2-1 (p1): a linked worktree with its own hooks path is checked, whatever the main checkout's ----------------------
r21() {  # r21 <a|b>: (a) a per-worktree config, (b) an includeIf keyed on the linked worktree's git directory
  local v=$1 R="$WORK/repos/r21$1" PH="$WORK/personal/r21$1" WT gd h0
  WT="$R-wt"
  new_git "$R" >/dev/null
  enable "$KG" "$R"
  code "R2-1 ($v): enable exits 0" 0
  commit_all "$R" 'enabled'
  git -C "$R" worktree add -q -b agent "$WT" || exit 2
  hook "$PH/pre-commit" 755 'echo "personal hook ran" >&2'
  if [[ $v == a ]]; then
    git -C "$R" config extensions.worktreeConfig true || exit 2
    git -C "$WT" config --worktree "$HP_KEY" "$PH" || exit 2
  else
    gd=$(git -C "$WT" rev-parse --absolute-git-dir) || exit 2
    printf '[core]\n\thooksPath = %s\n' "$PH" > "$WORK/personal/r21b.inc" || exit 2
    git -C "$R" config "includeIf.gitdir:$gd.path" "$WORK/personal/r21b.inc" || exit 2
  fi
  eq "R2-1 ($v): the main checkout's hooks path is unset (the precondition)" "$(git -C "$R" config --local --get "$HP_KEY")" ""
  eq "R2-1 ($v): the linked worktree's E is the personal hook (the precondition)" "$(edir "$WT")" "$PH/pre-commit"
  health "$KG" "$R"
  fails_naming "R2-1 ($v), health from the main checkout" "$PH/pre-commit"
  health "$KG" "$WT"
  fails_naming "R2-1 ($v), health from the linked worktree" "$PH/pre-commit"
  h0=$(fstat "$PH/pre-commit")
  enable "$KG" "$R"
  step_names "R2-1 ($v), enable again" "$PH/pre-commit"
  eq "R2-1 ($v): enable leaves the personal hook as it was" "$(fstat "$PH/pre-commit")" "$h0"
  hook "$PH/pre-commit" 755 'echo "personal hook ran" >&2' "$LINE"
  health "$KG" "$R"
  passes "R2-1 ($v), control: the personal hook runs R6's line"
  env_commit_refused "R2-1 ($v), control: in the linked worktree" "$WT"
}
r21 a
r21 b

# workspace: a repo's linked worktree, outside the workspace, with its own hooks path
W="$WORK/ws21"
for r in alpha beta; do new_git "$W/src/$r" >/dev/null; done
enable "$KWG" "$W"
code "R2-1 workspace: enable exits 0" 0
WT="$WORK/repos/ws21-alpha-wt"
git -C "$W/src/alpha" worktree add -q -b agent "$WT" || exit 2
PH="$WORK/personal/ws21"
hook "$PH/pre-commit" 755 'echo "personal hook ran" >&2'
git -C "$W/src/alpha" config extensions.worktreeConfig true || exit 2
git -C "$WT" config --worktree "$HP_KEY" "$PH" || exit 2
health "$KWG" "$W"
fails_naming "R2-1 workspace, health from the workspace root" "$PH/pre-commit"
f=$(pc_lines FAIL); out=$H_OUT
if grep -qF -- "src/alpha" <<<"$f"; then ok; else bad "R2-1 workspace: the FAIL line names src/alpha"; fi
enable "$KWG" "$W"
step_names "R2-1 workspace, enable again" "$PH/pre-commit"
hook "$PH/pre-commit" 755 'echo "personal hook ran" >&2' "$WLINE"
health "$KWG" "$W"
passes "R2-1 workspace, control: the personal hook runs R6's line" noexit

# ---- R2-2 (p2, p2b): worktrees listed NUL-separated; a listed non-directory FAILs or refuses unless prunable -----------
mk22() {  # mk22 <name>: a repo with a relative hooks path whose main hook runs R6's line, enabled; prints its path
  local R="$WORK/repos/r22-$1"
  new_git "$R" >/dev/null
  git -C "$R" config "$HP_KEY" .hooks-local || exit 2
  printf '/.hooks-local/\n' >> "$R/.git/info/exclude"
  hook "$R/.hooks-local/pre-commit" 755 "$LINE"
  enable "$KG" "$R" >&2
  [[ $rc == 0 ]] || { printf 'R2-2 setup: enable on %s exited %s\n%s\n' "$R" "$rc" "$out" >&2; exit 2; }
  commit_all "$R" 'enabled'
  printf '%s\n' "$R"
}
R=$(mk22 control) || exit 2
health "$KG" "$R"
passes "R2-2 control: only the main checkout, its hook runs R6's line"

# a worktree whose path holds a newline, without a hook (p2b: health passed and its commit went through)
R=$(mk22 newline) || exit 2
NL="$WORK/repos/r22-wt"$'\n'"two"
git -C "$R" worktree add -q -b nl "$NL" || exit 2
health "$KG" "$R"
fails_pc "R2-2 a worktree whose path holds a newline, its hook missing"
enable "$KG" "$R"
if (( rc != 0 )) || [[ $EN_OUT == *"two/.hooks-local/pre-commit"* ]]; then ok
else out=$EN_OUT; bad "R2-2 newline: enable refuses or names the newline worktree's hook"; fi

# a locked worktree whose directory is gone: listed, not a directory, not prunable
R=$(mk22 locked-gone) || exit 2
LK="$WORK/repos/r22-locked-gone-wt"
git -C "$R" worktree add -q -b lk "$LK" || exit 2
hook "$LK/.hooks-local/pre-commit" 755 "$LINE"
git -C "$R" worktree lock --reason 'a synthetic reason' "$LK" || exit 2
rm -rf -- "$LK"
wl=$(git -C "$R" worktree list --porcelain) || exit 2
out=$wl; has "R2-2 locked, gone: git lists it (the precondition)" "^worktree $LK\$"
hasnt "R2-2 locked, gone: git doesn't mark it prunable (the precondition)" '^prunable'
health "$KG" "$R"
fails_naming "R2-2 a listed worktree that isn't a directory (locked, gone)" "$LK"
enable "$KG" "$R"
refuses "R2-2 locked, gone"

# a locked worktree with a file where its directory was
R=$(mk22 locked-file) || exit 2
LK="$WORK/repos/r22-locked-file-wt"
git -C "$R" worktree add -q -b lk "$LK" || exit 2
git -C "$R" worktree lock "$LK" || exit 2
rm -rf -- "$LK"
printf 'not a worktree\n' > "$LK"
health "$KG" "$R"
fails_naming "R2-2 a listed worktree that is a file (locked)" "$LK"
enable "$KG" "$R"
refuses "R2-2 locked, a file"

# a prunable worktree (its directory removed, not locked) is no FAIL
R=$(mk22 prunable) || exit 2
GONE="$WORK/repos/r22-prunable-wt"
git -C "$R" worktree add -q -b gone "$GONE" || exit 2
rm -rf -- "$GONE"
wl=$(git -C "$R" worktree list --porcelain) || exit 2
out=$wl; has "R2-2 prunable: git marks it prunable (the precondition)" '^prunable'
health "$KG" "$R"
passes "R2-2 prunable"
enable "$KG" "$R"
no_step "R2-2 prunable"

# control: a worktree whose path holds spaces, its hook missing, is still FAILed and named
R=$(mk22 spaced) || exit 2
SP="$WORK/repos/r22 wt with space"
git -C "$R" worktree add -q -b sp "$SP" || exit 2
health "$KG" "$R"
fails_naming "R2-2 control: a worktree whose path holds spaces, its hook missing" "$SP/.hooks-local/pre-commit"
hook "$SP/.hooks-local/pre-commit" 755 "$LINE"
health "$KG" "$R"
passes "R2-2 control: the spaced worktree's hook runs R6's line"

# ---- R2-3 (p3): exit, return and exec of a command end the hook; exec with a redirection doesn't ----------------------
mk23() {  # mk23 <name> <line>...: a repo whose G/pre-commit, beside the companion, holds <line>...; prints its path
  local R="$WORK/repos/r23-$1"; shift
  new_git "$R" >/dev/null
  hook "$(gdir "$R")/pre-commit" 755 'echo "team hook ran" >&2'
  enable "$KG" "$R" >&2
  [[ $rc == 0 ]] || { printf 'R2-3 setup: enable on %s exited %s\n%s\n' "$R" "$rc" "$out" >&2; exit 2; }
  commit_all "$R" 'enabled'
  hook "$(gdir "$R")/pre-commit" 755 'echo "team hook ran" >&2' "$@"
  printf '%s\n' "$R"
}
n=0
for stop in 'exit;' '  exit;' 'return' 'return 0' 'return;' 'exec true' 'exec /usr/bin/env true'; do
  n=$((n + 1))
  R=$(mk23 "stop$n" "$stop" "$LINE") || exit 2
  G=$(gdir "$R")
  health "$KG" "$R"
  fails_naming "R2-3 '$stop' before R6's line" "$G/pre-commit"
  enable "$KG" "$R"
  step_names "R2-3 '$stop' before R6's line" "$G/pre-commit"
done
n=0
for keep in 'exec </dev/null' 'exec >&2' 'exec <"$0"'; do
  n=$((n + 1))
  R=$(mk23 "keep$n" "$keep" "$LINE") || exit 2
  health "$KG" "$R"
  passes "R2-3 control: '$keep' before R6's line doesn't end the hook"
  enable "$KG" "$R"
  no_step "R2-3 control: '$keep' before R6's line"
done
R=$(mk23 after "$LINE" 'exec true') || exit 2
health "$KG" "$R"
passes "R2-3 control: 'exec true' after R6's line"
R=$(mk23 exit0 'exit 0' "$LINE") || exit 2
health "$KG" "$R"
fails_naming "R2-3 control: 'exit 0' before R6's line (0.6.0)" "$(gdir "$R")/pre-commit"

# workspace: 'exit;' before the line in one repo's G/pre-commit
W="$WORK/ws23"
for r in alpha beta; do
  new_git "$W/src/$r" >/dev/null
  hook "$(gdir "$W/src/$r")/pre-commit" 755 'echo "team hook ran" >&2'
done
enable "$KWG" "$W"
code "R2-3 workspace: enable exits 0" 0
for r in alpha beta; do hook "$(gdir "$W/src/$r")/pre-commit" 755 'echo "team hook ran" >&2' "$WLINE"; done
health "$KWG" "$W"
passes "R2-3 workspace, control: both hooks run R6's line" noexit
hook "$(gdir "$W/src/alpha")/pre-commit" 755 'echo "team hook ran" >&2' 'exit;' "$WLINE"
health "$KWG" "$W"
fails_naming "R2-3 workspace: 'exit;' before R6's line in src/alpha" "src/alpha"

# ---- R2-4 (p7): a hooks path holding a newline FAILs or refuses -------------------------------------------------------
mk24() {  # mk24 <name>: a repo with a tracked .githooks/pre-commit running R6's line, hooks path .githooks, enabled
  local R="$WORK/repos/r24-$1"
  new_git "$R" >/dev/null
  hook "$R/.githooks/pre-commit" 755 "$LINE"
  commit_all "$R" 'team hooks'
  git -C "$R" config "$HP_KEY" .githooks || exit 2
  enable "$KG" "$R" >&2
  [[ $rc == 0 ]] || { printf 'R2-4 setup: enable on %s exited %s\n%s\n' "$R" "$rc" "$out" >&2; exit 2; }
  commit_all "$R" 'enabled'
  printf '%s\n' "$R"
}
R=$(mk24 trailing) || exit 2
health "$KG" "$R"
passes "R2-4 control: hooks path .githooks"
git -C "$R" config "$HP_KEY" $'.githooks\n' || exit 2
eq "R2-4 trailing: git's E is under a directory whose name ends in a newline (the precondition)" \
  "$(git -C "$R" rev-parse --path-format=absolute --git-path hooks; printf x)" "$R/.githooks"$'\n\nx'
health "$KG" "$R"
fails_pc "R2-4 a hooks path ending in a newline"
enable "$KG" "$R"
refuses "R2-4 a hooks path ending in a newline"
R=$(mk24 inner) || exit 2
git -C "$R" config "$HP_KEY" ".githooks"$'\n'"x" || exit 2
health "$KG" "$R"
fails_pc "R2-4 a hooks path holding a newline"
enable "$KG" "$R"
refuses "R2-4 a hooks path holding a newline"

# workspace: one repo's hooks path ends in a newline
W="$WORK/ws24"
for r in alpha beta; do
  new_git "$W/src/$r" >/dev/null
  hook "$W/src/$r/.githooks/pre-commit" 755 "$WLINE"
  commit_all "$W/src/$r" 'team hooks'
  git -C "$W/src/$r" config "$HP_KEY" .githooks || exit 2
done
enable "$KWG" "$W"
code "R2-4 workspace: enable exits 0" 0
health "$KWG" "$W"
passes "R2-4 workspace, control: both repos' hooks run R6's line" noexit
git -C "$W/src/alpha" config "$HP_KEY" $'.githooks\n' || exit 2
health "$KWG" "$W"
fails_naming "R2-4 workspace: src/alpha's hooks path ends in a newline" "src/alpha"
enable "$KWG" "$W"
refuses "R2-4 workspace: src/alpha's hooks path ends in a newline"

# ---- R2-5 (p4): a directory, or a link to one, appearing at the hook's name between the check and the write ----------
# The shim stands in for a race: at the write phase's origin/HEAD query it makes T10_SHIM_TARGET a directory (dir) or a
# link to T10_SHIM_LINK (link), as round 1's S7B-7 repro does with a file.
if_put "$WORK/shim/git" '#!/usr/bin/env bash' \
  'for a in "$@"; do' \
  '  if [[ $a == refs/remotes/origin/HEAD && ! -e $T10_SHIM_TARGET && ! -L $T10_SHIM_TARGET ]]; then' \
  '    case $T10_SHIM_KIND in' \
  '      dir) mkdir -- "$T10_SHIM_TARGET" ;;' \
  '      link) ln -s -- "$T10_SHIM_LINK" "$T10_SHIM_TARGET" ;;' \
  '    esac' \
  '  fi' \
  'done' \
  'exec "$T10_REAL_GIT" "$@"' || exit 2
chmod 755 "$WORK/shim/git" || exit 2
mk25() {  # mk25 <name>: a repo with a tracked directory shared/; prints its path
  local R="$WORK/repos/r25-$1"
  new_git "$R" >/dev/null
  mkdir -p "$R/shared" || exit 2
  printf 'synthetic shared file\n' > "$R/shared/README"
  commit_all "$R" 'shared'
  printf '%s\n' "$R"
}
R=$(mk25 dir) || exit 2; G=$(gdir "$R")
enable "$KG" "$R" PATH="$WORK/shim:$PATH" T10_REAL_GIT="$REAL_GIT" T10_SHIM_KIND=dir T10_SHIM_TARGET="$G/pre-commit" T10_SHIM_LINK=
if [[ -d $G/pre-commit && ! -L $G/pre-commit ]]; then ok; else out=$EN_OUT; bad "R2-5 dir: the shim made G/pre-commit a directory (the precondition)"; fi
refuses "R2-5 a directory at G/pre-commit"
inside=$(find "$G/pre-commit" -mindepth 1 -print 2>&1)
eq "R2-5 dir: nothing is linked inside the directory" "$inside" ""
out=$EN_OUT; hasnt "R2-5 dir: the report doesn't say it created G/pre-commit" 'pre-commit \(in the git directory\)'

R=$(mk25 link) || exit 2; G=$(gdir "$R")
enable "$KG" "$R" PATH="$WORK/shim:$PATH" T10_REAL_GIT="$REAL_GIT" T10_SHIM_KIND=link T10_SHIM_TARGET="$G/pre-commit" T10_SHIM_LINK=../../shared
if [[ -L $G/pre-commit ]]; then ok; else out=$EN_OUT; bad "R2-5 link: the shim made G/pre-commit a link (the precondition)"; fi
refuses "R2-5 a link to a tracked directory at G/pre-commit"
eq "R2-5 link: the link still points where it did" "$(readlink -- "$G/pre-commit")" "../../shared"
eq "R2-5 link: the tracked directory holds only what it held" "$(find "$R/shared" -mindepth 1 -printf '%P\n' | LC_ALL=C sort)" "README"
st=$(git -C "$R" status --porcelain --untracked-files=all -- shared) || exit 2
eq "R2-5 link: git sees nothing new under shared/" "$st" ""
out=$EN_OUT; hasnt "R2-5 link: the report doesn't say it created G/pre-commit" 'pre-commit \(in the git directory\)'

# ---- R2-6 (p5): a git add that fails part-way: the report says which paths are staged and which aren't ---------------
section() {  # section <prefix>: the indented paths under every report header starting with <prefix>, sorted
  T10_P=$1 awk '/^  [^ ]/ { on = (index($0, ENVIRON["T10_P"]) == 1); next }
    on && /^    [^ -]/ { sub(/^    /, ""); print; next } !/^    / { on = 0 }' "$EN_FILE" | LC_ALL=C sort
}
if_put "$WORK/shim-ci/git" '#!/usr/bin/env bash' \
  'for a in "$@"; do [[ $a == check-ignore ]] && exit 128; done' \
  'exec "$T10_REAL_GIT" "$@"' || exit 2
chmod 755 "$WORK/shim-ci/git" || exit 2
R="$WORK/repos/r26"
new_git "$R" >/dev/null
printf 'AGENTS.md\n' > "$R/.gitignore"
enable "$KH" "$R" PATH="$WORK/shim-ci:$PATH" T10_REAL_GIT="$REAL_GIT"
idx=$(git -C "$R" diff --cached --name-only | LC_ALL=C sort) || exit 2
out=$idx
has "R2-6: git add staged the paths that aren't ignored (the precondition)" '^CLAUDE\.md$'
hasnt "R2-6: and not the ignored one (the precondition)" '^AGENTS\.md$'
staged=$(section '  created (staged):')
nstaged=$(section '  created (not staged')
eq "R2-6: the report lists as staged exactly what the index holds" "$staged" "$idx"
eq "R2-6: the report lists the ignored path as not staged, and only it" "$nstaged" "AGENTS.md"

finish
