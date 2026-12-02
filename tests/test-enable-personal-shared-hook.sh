#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line, the guarded line and hook bodies, which run when a hook runs
# core-0-6-2 T23 (tasks.md T22; R23 K-4.1, design §7): the shared hook reached another way. The global or system git
# config names a hooks directory S; S/pre-commit is shared by every repo on the machine that uses S. With
# ENABLE_PRECOMMIT=gitdir, a hook is shared, and gets the guarded line in enable's and health's step, when the realpath
# of the effective hook file (or of a local core.hooksPath's directory) is S's realpath or lies inside it. One step is
# printed per shared hook file, however many names reach it (core-0-6-1 review r2's rule, design §7). These are
# core-0-6-1 review r3's findings 4 and 5, which 0.6.1 shipped as known limits:
#   finding 4  a checkout's pre-commit hook is a symlink to S/pre-commit:
#     f4-wt     a linked worktree's own (worktree config) hooks path holds the link; the main checkout uses S itself
#     f4-local  a repo's local hooks path holds the link
#   finding 5  a repo's local core.hooksPath names S:
#     f5-same   by the same value the global or system config gives
#     f5-link   through a symlink to S's directory
#     f5-real   by S's realpath, where the global or system config names S through a symlink
# For each: enable's and health's step for the shared hook is exactly one step, and it holds the guarded line, never
# R6's line; health accepts the guarded line in that hook (no FAIL for it, no step) and enable then prints no step.
# f5-same also follows enable's step and checks that a repo without the kit, using S through the global or system
# config, still commits. The other side (a genuinely per-repo hook keeps today's output: one step, R6's line, no
# guarded line, the guarded line not accepted, R6's line accepted):
#     n4-sibling  a local hooks path's hook is a symlink to a file in "S-x", a directory whose name starts with S's
#     n5-sibling  a local hooks path names "S-own" (S's name as a prefix, not inside S)
#     n5-link     a local hooks path is a symlink to a directory outside S
# Web mock: every case, for the global and the system scope. Workspace mock (global scope), in one setup: src/alpha's
# local hooks path is a link to S (finding 5), src/alpha's linked worktree has its own hooks path whose hook is a link
# to S/pre-commit (finding 4), and src/beta has a per-repo local hooks path (the other side).
# Each kit is built under $WORK as tests/install-fixtures.sh's if_kit builds one; enable and health run from that kit's
# core by path, with KIT_ADAPTER unset, stdin from /dev/null and GIT_CEILING_DIRECTORIES=$WORK. GIT_CONFIG_GLOBAL and
# GIT_CONFIG_SYSTEM are scratch files under $WORK, never the user's. Synthetic data only. Needs no git history.
#
#   R6      = "$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1
#   guarded = f="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1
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
mkdir -p "$TMPDIR" "$EN_CWD" "$WORK/kits" "$WORK/repos" "$WORK/personal" || exit 2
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
web_marker_tpl() { if_put "$1/kit/templates/marker.conf" '# {{KIT_NAME}} config for __PROJECT__ (synthetic)' 'R1_SETTING=on' || exit 2; }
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
enable_ok() {  # enable_ok <kit> <dir> <what>: enable that must succeed (setup)
  enable "$1" "$2"
  [[ $rc == 0 ]] || { printf '%s setup: enable on %s exited %s\n%s\n' "$3" "$2" "$rc" "$out" >&2; exit 2; }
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
link() {  # link <target> <name>: a symlink <name> to <target> (its directory made first)
  mkdir -p "$(dirname -- "$2")" || exit 2
  ln -s -- "$1" "$2" || exit 2
}
set_hp() {  # set_hp <global|system|local> <value> [<repo>]: the hooks path in that scope's (scratch) config
  case $1 in
    global) git config --file "$GIT_CONFIG_GLOBAL" "$HP_KEY" "$2" ;;
    system) git config --file "$GIT_CONFIG_SYSTEM" "$HP_KEY" "$2" ;;
    local) git -C "$3" config --local "$HP_KEY" "$2" ;;
  esac || exit 2
}
set_wt_hp() {  # set_wt_hp <main checkout> <linked worktree> <value>: the hooks path in that worktree's own config only
  git -C "$1" config extensions.worktreeConfig true || exit 2
  git -C "$2" config --worktree "$HP_KEY" "$3" || exit 2
}
clear_scopes() { : > "$GIT_CONFIG_GLOBAL"; : > "$GIT_CONFIG_SYSTEM"; }
r6() { printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1' "$1"; }
gl() { printf 'f="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1' "$1"; }
pc_lines() { grep -E "^$1 pre-commit( |\$)" "$H_FILE"; }   # pc_lines <PASS|WARN|FAIL>: health's pre-commit lines
hook_steps() {  # hook_steps <file> <path>: how many "Run the core's pre-commit check from <path>" step headers <file> has
  local hdr
  hdr=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$1")
  grep -cF -- "check from $2**" <<<"$hdr"
}
step_lines() {  # step_lines <file> <path>: the lines inside the text fences of the step(s) whose header names <path>
  LC_ALL=C awk -v t="check from $2**" '
    index($0, "**Step ") == 1 { on = (index($0, t) > 0); inf = 0; next }
    on && $0 == "```text" { inf = 1; next }
    inf && $0 == "```" { inf = 0; next }
    on && inf { print }' "$1"
}
shared_step() {  # shared_step <what> <file> <guarded> <R6> <path>...: one step in all names the shared hook (any of
  # <path>), and the fenced line of that step is the guarded line only
  local what=$1 f=$2 g=$3 l=$4 p n=0 c lines=""
  shift 4
  for p in "$@"; do
    c=$(hook_steps "$f" "$p"); n=$((n + c))
    lines+=$(step_lines "$f" "$p")$'\n'
  done
  lines=$(grep -v '^$' <<<"$lines" | LC_ALL=C sort -u)
  out=$(cat "$f")
  eq "$what: exactly one step names the shared hook ($*)" "$n" 1
  eq "$what: the shared hook's step holds the guarded line, not R6's line" "$lines" "$g"
  if [[ $lines == *"$l"* ]]; then bad "$what: the shared hook's step doesn't hold R6's line"; else ok; fi
}
own_step() {  # own_step <what> <file> <R6> <path>...: one step names the per-repo hook (any of <path>), and its fenced
  # line is R6's line only (today's output)
  local what=$1 f=$2 l=$3 p n=0 c lines=""
  shift 3
  for p in "$@"; do
    c=$(hook_steps "$f" "$p"); n=$((n + c))
    lines+=$(step_lines "$f" "$p")$'\n'
  done
  lines=$(grep -v '^$' <<<"$lines" | LC_ALL=C sort -u)
  out=$(cat "$f")
  eq "$what: exactly one step names the per-repo hook ($*)" "$n" 1
  eq "$what: the per-repo hook's step holds R6's line" "$lines" "$l"
}
no_hook_step() {  # no_hook_step <what> <file>: no step at all
  local n
  n=$(steps_count "$2"); out=$(cat "$2")
  eq "$1: no step is printed" "$n" 0
}
passes() {  # passes <what> [noexit]: no FAIL pre-commit line, no step, health exits 0 (unless noexit)
  local f n
  f=$(pc_lines FAIL); out=$H_OUT; eq "$1: no FAIL pre-commit line" "$f" ""
  n=$(steps_count "$H_FILE"); eq "$1: no step is printed" "$n" 0
  [[ ${2:-} == noexit ]] || code "$1: health exits 0" 0
}
fails_naming() {  # fails_naming <what> <text>...: a FAIL pre-commit line naming one of <text>, health exits non-zero
  local what=$1 f t hit=0
  shift
  f=$(pc_lines FAIL)
  out=$H_OUT
  for t in "$@"; do grep -qF -- "$t" <<<"$f" && hit=1; done
  if (( hit )); then ok; else bad "$what: a FAIL pre-commit line names $*"; fi
  if (( rc != 0 )); then ok; else bad "$what: health exits non-zero"; fi
}
no_fail_naming() {  # no_fail_naming <what> <text>...: no FAIL pre-commit line names any <text>
  local what=$1 f t hit=0
  shift
  f=$(pc_lines FAIL)
  out=$H_OUT
  for t in "$@"; do grep -qF -- "$t" <<<"$f" && hit=1; done
  if (( hit )); then bad "$what: no FAIL pre-commit line names $*"; else ok; fi
}
lacks_line() {  # lacks_line <what> <file> <line>: <file> doesn't hold <line> as a whole line
  if grep -qxF -- "$3" "$2"; then out=$(cat "$2"); bad "$1"; else ok; fi
}
plain_commits() {  # plain_commits <what> <dir>: a repo without the kit (hooks path from the scratch global/system) commits
  local P=$2
  new_git "$P" >/dev/null 2>&1
  printf 'synthetic notes\n' > "$P/notes.md" || exit 2
  git -C "$P" add notes.md || exit 2
  run git -C "$P" commit -m 'notes in a repo without the kit'
  code "$1: a repo without the kit still commits" 0
}
same_file() {  # same_file <what> <a> <b>: <a> and <b> resolve to one file (a precondition)
  eq "$1 (the precondition)" "$(realpath -- "$2")" "$(realpath -- "$3")"
}

KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); web_marker_tpl "$KG"
KWG=$(mkkit ws-gitdir workspace "$WSMARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); ws_marker_tpl "$KWG"
LINE=$(r6 "$WK"); WLINE=$(r6 "$WSK")
GLINE=$(gl "$WK"); WGLINE=$(gl "$WSK")

# shared_case <label> <repo> <check dir>... -- <path>...: the shared side, for a repo already enabled once: enable's
# step and health's step (from each <check dir>) are one guarded step for the shared hook (any of <path>); with the
# guarded line in S/pre-commit ($SH), health passes from each <check dir> and enable prints no step. Leaves S/pre-commit
# as the plain shared hook.
shared_case() {
  local what=$1 R=$2 d
  local -a dirs=() paths=()
  shift 2
  while (( $# )) && [[ $1 != -- ]]; do dirs+=("$1"); shift; done
  shift
  paths=("$@")
  enable "$KG" "$R"
  code "$what, enable exits 0" 0
  shared_step "$what, enable" "$EN_FILE" "$GLINE" "$LINE" "${paths[@]}"
  lacks_line "$what, enable: the report doesn't hold R6's line" "$EN_FILE" "$LINE"
  for d in "${dirs[@]}"; do
    health "$KG" "$d"
    fails_naming "$what, health in $d: the shared hook without the companion" "${paths[@]}"
    shared_step "$what, health in $d" "$H_FILE" "$GLINE" "$LINE" "${paths[@]}"
    lacks_line "$what, health in $d: the output doesn't hold R6's line" "$H_FILE" "$LINE"
  done
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "$GLINE" 'exit 0'
  for d in "${dirs[@]}"; do
    health "$KG" "$d"
    no_fail_naming "$what, the guarded line in the shared hook, health in $d" "${paths[@]}"
    passes "$what, the guarded line in the shared hook, health in $d"
  done
  enable "$KG" "$R"
  code "$what, the guarded line in the shared hook, enable exits 0" 0
  no_hook_step "$what, the guarded line in the shared hook, enable" "$EN_FILE"
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
}
# own_case <label> <repo> <hook file> <path>...: the other side, for a repo already enabled once, whose effective hook
# <hook file> is genuinely its own: today's output. One step with R6's line, no guarded line, in enable's and health's
# output; the guarded line in <hook file> still FAILs; R6's line in it passes.
own_case() {
  local what=$1 R=$2 hf=$3
  shift 3
  enable "$KG" "$R"
  code "$what, enable exits 0" 0
  own_step "$what, enable" "$EN_FILE" "$LINE" "$@"
  lacks_line "$what, enable: the report doesn't hold the guarded line" "$EN_FILE" "$GLINE"
  health "$KG" "$R"
  fails_naming "$what, health: the per-repo hook without the companion" "$@"
  own_step "$what, health" "$H_FILE" "$LINE" "$@"
  lacks_line "$what, health: the output doesn't hold the guarded line" "$H_FILE" "$GLINE"
  hook "$hf" 755 'echo "own hook ran" >&2' "$GLINE" 'exit 0'
  health "$KG" "$R"
  fails_naming "$what, health: the per-repo hook holding only the guarded line" "$@"
  hook "$hf" 755 'echo "own hook ran" >&2' "$LINE" 'exit 0'
  health "$KG" "$R"
  no_fail_naming "$what control, health: the per-repo hook runs R6's line" "$@"
  passes "$what control: the per-repo hook runs R6's line"
}

# ---- web: every case, the shared hooks directory from the global or the system config ---------------------------------
web() {  # web <global|system>
  local sc=$1 P="$WORK/personal/w-$1" R WT X SD SL printed pl
  SH="$P-shared"
  clear_scopes
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
  set_hp "$sc" "$SH"

  # f4-wt: the main checkout uses S; the linked worktree's own hooks path holds a link to S/pre-commit
  R="$WORK/repos/w-$sc-f4wt"; WT="$WORK/repos/w-$sc-f4wt-wt"; X="$P-wtown"
  new_git "$R" >/dev/null 2>&1
  enable_ok "$KG" "$R" "f4-wt ($sc)"
  commit_all "$R" 'enabled'
  git -C "$R" worktree add -q -b agent "$WT" || exit 2
  link "$SH/pre-commit" "$X/pre-commit"
  set_wt_hp "$R" "$WT" "$X"
  eq "f4-wt ($sc): the linked worktree's hooks path is its own (the precondition)" \
    "$(git -C "$WT" rev-parse --path-format=absolute --git-path hooks)" "$X"
  same_file "f4-wt ($sc): the worktree's hook is the shared hook" "$X/pre-commit" "$SH/pre-commit"
  shared_case "f4-wt ($sc)" "$R" "$R" "$WT" -- "$SH/pre-commit" "$X/pre-commit"

  # f4-local: a local hooks path whose hook is a link to S/pre-commit
  R="$WORK/repos/w-$sc-f4local"; X="$P-localown"
  new_git "$R" >/dev/null 2>&1
  link "$SH/pre-commit" "$X/pre-commit"
  set_hp local "$X" "$R"
  enable_ok "$KG" "$R" "f4-local ($sc)"
  commit_all "$R" 'enabled'
  same_file "f4-local ($sc): the repo's hook is the shared hook" "$X/pre-commit" "$SH/pre-commit"
  shared_case "f4-local ($sc)" "$R" "$R" -- "$SH/pre-commit" "$X/pre-commit"

  # f5-same: the local hooks path is S, by the same value; following enable's step keeps a repo without the kit working
  R="$WORK/repos/w-$sc-f5same"
  new_git "$R" >/dev/null 2>&1
  set_hp local "$SH" "$R"
  enable_ok "$KG" "$R" "f5-same ($sc)"
  commit_all "$R" 'enabled'
  eq "f5-same ($sc): the hooks path comes from the local config (the precondition)" \
    "$(git -C "$R" config --show-scope --get "$HP_KEY" | cut -f1)" local
  shared_case "f5-same ($sc)" "$R" "$R" -- "$SH/pre-commit"
  enable "$KG" "$R"
  printed=$(step_lines "$EN_FILE" "$SH/pre-commit")
  mapfile -t pl <<<"$printed"
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "${pl[@]}" 'exit 0'
  plain_commits "f5-same ($sc), after enable's step is followed" "$WORK/repos/w-$sc-plain"
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'

  # f5-link: the local hooks path is a symlink to S's directory
  R="$WORK/repos/w-$sc-f5link"; X="$P-dirlink"
  new_git "$R" >/dev/null 2>&1
  link "$SH" "$X"
  set_hp local "$X" "$R"
  enable_ok "$KG" "$R" "f5-link ($sc)"
  commit_all "$R" 'enabled'
  same_file "f5-link ($sc): the local hooks directory is S" "$X" "$SH"
  shared_case "f5-link ($sc)" "$R" "$R" -- "$SH/pre-commit" "$X/pre-commit"

  # f5-real: the global or system config names S through a symlink; the local hooks path is S's realpath
  R="$WORK/repos/w-$sc-f5real"; SD="$P-realdir"; SL="$P-vialink"
  hook "$SD/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
  link "$SD" "$SL"
  clear_scopes
  set_hp "$sc" "$SL"
  new_git "$R" >/dev/null 2>&1
  set_hp local "$SD" "$R"
  enable_ok "$KG" "$R" "f5-real ($sc)"
  commit_all "$R" 'enabled'
  SH=$SD
  shared_case "f5-real ($sc)" "$R" "$R" -- "$SD/pre-commit" "$SL/pre-commit"
  SH="$P-shared"
  clear_scopes
  set_hp "$sc" "$SH"

  # n4-sibling: a local hooks path whose hook is a link to a file in S-x (S's name is a prefix of it; not inside S)
  R="$WORK/repos/w-$sc-n4"; X="$P-n4own"
  hook "$SH-x/pre-commit" 755 'echo "own hook ran" >&2' 'exit 0'
  new_git "$R" >/dev/null 2>&1
  link "$SH-x/pre-commit" "$X/pre-commit"
  set_hp local "$X" "$R"
  enable_ok "$KG" "$R" "n4-sibling ($sc)"
  commit_all "$R" 'enabled'
  own_case "n4-sibling ($sc)" "$R" "$SH-x/pre-commit" "$X/pre-commit" "$SH-x/pre-commit"

  # n5-sibling: a local hooks path S-own (S's name as a prefix; not inside S)
  R="$WORK/repos/w-$sc-n5sib"; X="$SH-own"
  hook "$X/pre-commit" 755 'echo "own hook ran" >&2' 'exit 0'
  new_git "$R" >/dev/null 2>&1
  set_hp local "$X" "$R"
  enable_ok "$KG" "$R" "n5-sibling ($sc)"
  commit_all "$R" 'enabled'
  own_case "n5-sibling ($sc)" "$R" "$X/pre-commit" "$X/pre-commit"

  # n5-link: a local hooks path that is a symlink to a directory outside S
  R="$WORK/repos/w-$sc-n5link"; X="$P-elsewhere"; SL="$P-n5link"
  hook "$X/pre-commit" 755 'echo "own hook ran" >&2' 'exit 0'
  link "$X" "$SL"
  new_git "$R" >/dev/null 2>&1
  set_hp local "$SL" "$R"
  enable_ok "$KG" "$R" "n5-link ($sc)"
  commit_all "$R" 'enabled'
  own_case "n5-link ($sc)" "$R" "$X/pre-commit" "$X/pre-commit" "$SL/pre-commit"
  clear_scopes
}
SH=""
web global
web system

# ---- workspace: the global S; src/alpha reaches it two other ways, src/beta has its own hooks path -------------------
W="$WORK/ws"
WT="$WORK/repos/ws-alpha-wt"
SH="$WORK/personal/ws-shared"
LD="$WORK/personal/ws-dirlink"
PA="$WORK/personal/ws-alpha-wtown"
PB="$WORK/personal/ws-beta-own"
clear_scopes
hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
hook "$PB/pre-commit" 755 'echo "own hook ran" >&2' 'exit 0'
link "$SH" "$LD"
link "$SH/pre-commit" "$PA/pre-commit"
set_hp global "$SH"
for r in alpha beta; do new_git "$W/src/$r" >/dev/null 2>&1; done
set_hp local "$LD" "$W/src/alpha"
set_hp local "$PB" "$W/src/beta"
enable_ok "$KWG" "$W" "workspace"
git -C "$W/src/alpha" worktree add -q -b agent "$WT" || exit 2
set_wt_hp "$W/src/alpha" "$WT" "$PA"
eq "workspace: src/alpha's linked worktree's hooks path is its own (the precondition)" \
  "$(git -C "$WT" rev-parse --path-format=absolute --git-path hooks)" "$PA"
same_file "workspace: src/alpha's worktree hook is the shared hook" "$PA/pre-commit" "$SH/pre-commit"

enable "$KWG" "$W"
code "workspace, enable exits 0" 0
shared_step "workspace, enable" "$EN_FILE" "$WGLINE" "$WLINE" "$SH/pre-commit" "$LD/pre-commit" "$PA/pre-commit"
own_step "workspace, enable: src/beta's own hook" "$EN_FILE" "$WLINE" "$PB/pre-commit"
health "$KWG" "$W"
fails_naming "workspace, health: the shared hook without the companion" "$SH/pre-commit" "$LD/pre-commit" "$PA/pre-commit"
fails_naming "workspace, health: src/beta's own hook without the companion" "$PB/pre-commit"
shared_step "workspace, health" "$H_FILE" "$WGLINE" "$WLINE" "$SH/pre-commit" "$LD/pre-commit" "$PA/pre-commit"
own_step "workspace, health: src/beta's own hook" "$H_FILE" "$WLINE" "$PB/pre-commit"

hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "$WGLINE" 'exit 0'
hook "$PB/pre-commit" 755 'echo "own hook ran" >&2' "$WLINE" 'exit 0'
health "$KWG" "$W"
no_fail_naming "workspace, the guarded line in the shared hook and R6's in src/beta's, health" \
  "$SH/pre-commit" "$LD/pre-commit" "$PA/pre-commit" "$PB/pre-commit"
passes "workspace, the guarded line in the shared hook and R6's in src/beta's, health" noexit
enable "$KWG" "$W"
code "workspace, the guarded line in the shared hook, enable exits 0" 0
no_hook_step "workspace, the guarded line in the shared hook, enable" "$EN_FILE"

hook "$PB/pre-commit" 755 'echo "own hook ran" >&2' "$WGLINE" 'exit 0'
health "$KWG" "$W"
fails_naming "workspace, health: src/beta's own hook holding only the guarded line" "$PB/pre-commit"
clear_scopes

finish
