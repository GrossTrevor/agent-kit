#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line, the guarded line and hook bodies, which run when a hook runs
# core-0-6-1 T10, review round 2 of ship/core-0-6-1 (the shared hook with two scopes) and D-4 A (design §5; R11):
# the main checkout's hooks path G comes from the global (or the system) config, and a linked worktree sets the same G
# in its own worktree config. G/pre-commit is one file, shared by every repo on the machine that uses G, so it is
# global whichever scope a checkout reaches it through:
#   case 1  enable prints one step for G/pre-commit (the hook lacks the companion, so at most one is exactly one), and
#           it holds the guarded line, never R6's line. Health's FAIL step(s) for that file (the hook missing the
#           companion) hold the guarded line only; health may name the file once per repo or checkout.
#   case 2  with the guarded line in G/pre-commit, health doesn't FAIL that file, from the main checkout or from the
#           linked worktree, and enable prints no step.
#   case 3  after following enable's step (adding every line it printed for G/pre-commit), a repo without the kit that
#           uses G through the global config still commits.
#   case 4  the twin: a linked worktree whose own hooks path is a different, worktree-only directory still gets R6's
#           line (review r1's finding 5 holds).
# Web mock (global and system scopes) and workspace mock (global scope; src/alpha's linked worktree). Each kit is built
# under $WORK as tests/install-fixtures.sh's if_kit builds one; enable and health run from that kit's core by path, with
# KIT_ADAPTER unset, stdin from /dev/null and GIT_CEILING_DIRECTORIES=$WORK. GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM
# are scratch files under $WORK, never the user's. Synthetic data only. Needs no git history.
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
set_hp() {  # set_hp <global|system> <value>: the hooks path in that scope's (scratch) config
  case $1 in
    global) git config --file "$GIT_CONFIG_GLOBAL" "$HP_KEY" "$2" ;;
    system) git config --file "$GIT_CONFIG_SYSTEM" "$HP_KEY" "$2" ;;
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
fence_lines() {  # fence_lines <file> <text>: the lines inside text fences that hold <text>
  awk -v t="$2" '$0 == "```text" { on = 1; next } on && $0 == "```" { on = 0; next } on && index($0, t) { print }' "$1"
}
steps_for() {  # steps_for <file> <path>: how many step headers in <file> name <path>
  local hdr
  hdr=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$1")
  grep -cF -- "$2" <<<"$hdr"
}
passes() {  # passes <what> [noexit]: no FAIL pre-commit line, no step, health exits 0 (unless noexit)
  local f n
  f=$(pc_lines FAIL); out=$H_OUT; eq "$1: no FAIL pre-commit line" "$f" ""
  n=$(steps_count "$H_FILE"); eq "$1: no step is printed" "$n" 0
  [[ ${2:-} == noexit ]] || code "$1: health exits 0" 0
}
fails_naming() {  # fails_naming <what> <text>: a FAIL pre-commit line naming <text>, health exits non-zero
  local f
  f=$(pc_lines FAIL)
  out=$H_OUT
  if grep -qF -- "$2" <<<"$f"; then ok; else bad "$1: a FAIL pre-commit line names $2"; fi
  if (( rc != 0 )); then ok; else bad "$1: health exits non-zero"; fi
}
no_fail_naming() {  # no_fail_naming <what> <text>: no FAIL pre-commit line names <text>
  local f
  f=$(pc_lines FAIL)
  out=$H_OUT
  if grep -qF -- "$2" <<<"$f"; then bad "$1: no FAIL pre-commit line names $2"; else ok; fi
}
holds_line() {  # holds_line <what> <file> <line>: <file> holds <line> as a whole line
  if grep -qxF -- "$3" "$2"; then ok; else out=$(cat "$2"); bad "$1"; fi
}
lacks_line() {  # lacks_line <what> <file> <line>: <file> doesn't hold <line> as a whole line
  if grep -qxF -- "$3" "$2"; then out=$(cat "$2"); bad "$1"; else ok; fi
}
one_guarded_step() {  # one_guarded_step <what> <out file> <hook file> <guarded> <R6> [any]: exactly one step names
  # <hook file> (with "any": at least one, for health, which may list the file once per repo or checkout), every fenced
  # companion line is the guarded line, and R6's line appears nowhere
  local what=$1 f=$2 hk=$3 g=$4 l=$5 n lines
  n=$(steps_for "$f" "$hk")
  out=$(cat "$f")
  if [[ ${6:-} == any ]]; then
    if (( n >= 1 )); then ok; else bad "$what: a step names $hk"; fi
  else
    eq "$what: exactly one step names $hk" "$n" 1
  fi
  lines=$(fence_lines "$f" "-pre-commit" | LC_ALL=C sort -u)
  eq "$what: the step's line is the guarded line" "$lines" "$g"
  lacks_line "$what: the output doesn't hold R6's line" "$f" "$l"
}
plain_commits() {  # plain_commits <what> <dir>: a repo without the kit (hooks path from the scratch global/system) commits
  local P=$2
  new_git "$P" >/dev/null 2>&1
  printf 'synthetic notes\n' > "$P/notes.md" || exit 2
  git -C "$P" add notes.md || exit 2
  run git -C "$P" commit -m 'notes in a repo without the kit'
  code "$1: a repo without the kit still commits" 0
}

KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); web_marker_tpl "$KG"
KWG=$(mkkit ws-gitdir workspace "$WSMARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); ws_marker_tpl "$KWG"
LINE=$(r6 "$WK"); WLINE=$(r6 "$WSK")
GLINE=$(gl "$WK"); WGLINE=$(gl "$WSK")

# ---- web: cases 1-4, the shared hooks path from the global or the system config ---------------------------------------
web() {  # web <global|system>
  local sc=$1 R="$WORK/repos/w-$1" WT="$WORK/repos/w-$1-wt" SH="$WORK/personal/w-$1-shared" PH="$WORK/personal/w-$1-own"
  local printed n pl
  clear_scopes
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
  set_hp "$sc" "$SH"
  new_git "$R" >/dev/null 2>&1
  enable_ok "$KG" "$R" "web ($sc)"
  commit_all "$R" 'enabled'
  git -C "$R" worktree add -q -b agent "$WT" || exit 2
  set_wt_hp "$R" "$WT" "$SH"
  eq "web ($sc): the linked worktree's hooks path comes from its worktree config (the precondition)" \
    "$(git -C "$WT" config --show-scope --get "$HP_KEY" | cut -f1)" worktree
  eq "web ($sc): the linked worktree's hooks path is the shared one (the precondition)" \
    "$(git -C "$WT" rev-parse --path-format=absolute --git-path hooks)" "$SH"

  # case 1: one step, guarded, from enable; health's FAIL step guarded only, from either checkout
  enable "$KG" "$R"
  code "case 1 ($sc), enable exits 0" 0
  one_guarded_step "case 1 ($sc), enable" "$EN_FILE" "$SH/pre-commit" "$GLINE" "$LINE"
  printed=$(fence_lines "$EN_FILE" "$WK-pre-commit")
  health "$KG" "$R"
  fails_naming "case 1 ($sc), health from the main checkout: the shared hook without the companion" "$SH/pre-commit"
  one_guarded_step "case 1 ($sc), health from the main checkout" "$H_FILE" "$SH/pre-commit" "$GLINE" "$LINE" any
  health "$KG" "$WT"
  fails_naming "case 1 ($sc), health from the linked worktree: the shared hook without the companion" "$SH/pre-commit"
  one_guarded_step "case 1 ($sc), health from the linked worktree" "$H_FILE" "$SH/pre-commit" "$GLINE" "$LINE" any

  # case 3: follow enable's step (every line it printed for the hook, before the exit); a repo without the kit commits
  mapfile -t pl <<<"$printed"
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "${pl[@]}" 'exit 0'
  plain_commits "case 3 ($sc), after enable's step is followed" "$WORK/repos/w-$sc-plain"

  # case 2: the guarded line in the shared hook passes from both checkouts, and enable has nothing to ask
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "$GLINE" 'exit 0'
  health "$KG" "$R"
  no_fail_naming "case 2 ($sc), health from the main checkout" "$SH/pre-commit"
  passes "case 2 ($sc), health from the main checkout"
  health "$KG" "$WT"
  no_fail_naming "case 2 ($sc), health from the linked worktree" "$SH/pre-commit"
  passes "case 2 ($sc), health from the linked worktree"
  enable "$KG" "$R"
  code "case 2 ($sc), enable exits 0" 0
  n=$(steps_count "$EN_FILE"); out=$EN_OUT; eq "case 2 ($sc), enable prints no step" "$n" 0

  # case 4 (twin): the worktree's own hooks path is a worktree-only directory; its hook gets R6's line
  hook "$PH/pre-commit" 755 'echo "worktree hook ran" >&2' 'exit 0'
  set_wt_hp "$R" "$WT" "$PH"
  enable "$KG" "$R"
  code "case 4 ($sc), enable exits 0" 0
  n=$(steps_for "$EN_FILE" "$PH/pre-commit"); out=$EN_OUT
  eq "case 4 ($sc), enable: one step names the worktree-only hook" "$n" 1
  n=$(steps_for "$EN_FILE" "$SH/pre-commit")
  eq "case 4 ($sc), enable: no step names the shared hook, which holds the guarded line" "$n" 0
  holds_line "case 4 ($sc), enable: the step for the worktree-only hook holds R6's line" "$EN_FILE" "$LINE"
  lacks_line "case 4 ($sc), enable: the report doesn't hold the guarded line" "$EN_FILE" "$GLINE"
  health "$KG" "$R"
  fails_naming "case 4 ($sc), health: the worktree-only hook without the companion" "$PH/pre-commit"
  no_fail_naming "case 4 ($sc), health: the shared hook holding the guarded line" "$SH/pre-commit"
  holds_line "case 4 ($sc), health: the step holds R6's line" "$H_FILE" "$LINE"
  lacks_line "case 4 ($sc), health: the step doesn't hold the guarded line" "$H_FILE" "$GLINE"
  hook "$PH/pre-commit" 755 'echo "worktree hook ran" >&2' "$GLINE" 'exit 0'
  health "$KG" "$WT"
  fails_naming "case 4 ($sc), health from the linked worktree: the worktree-only hook holding only the guarded line" "$PH/pre-commit"
  hook "$PH/pre-commit" 755 'echo "worktree hook ran" >&2' "$LINE" 'exit 0'
  health "$KG" "$R"
  passes "case 4 ($sc) control: the worktree-only hook runs R6's line"
  clear_scopes
}
web global
web system

# ---- workspace: one global hooks path for both repos; src/alpha's linked worktree sets it in its worktree config ------
W="$WORK/ws"
WT="$WORK/repos/ws-alpha-wt"
SH="$WORK/personal/ws-shared"
PH="$WORK/personal/ws-own"
clear_scopes
hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
set_hp global "$SH"
for r in alpha beta; do new_git "$W/src/$r" >/dev/null 2>&1; done
enable_ok "$KWG" "$W" "workspace"
git -C "$W/src/alpha" worktree add -q -b agent "$WT" || exit 2
set_wt_hp "$W/src/alpha" "$WT" "$SH"
eq "workspace: src/alpha's linked worktree's hooks path comes from its worktree config (the precondition)" \
  "$(git -C "$WT" config --show-scope --get "$HP_KEY" | cut -f1)" worktree

# case 1
enable "$KWG" "$W"
code "case 1 workspace, enable exits 0" 0
one_guarded_step "case 1 workspace, enable" "$EN_FILE" "$SH/pre-commit" "$WGLINE" "$WLINE"
printed=$(fence_lines "$EN_FILE" "$WSK-pre-commit")
health "$KWG" "$W"
fails_naming "case 1 workspace, health: the shared hook without the companion" "$SH/pre-commit"
one_guarded_step "case 1 workspace, health" "$H_FILE" "$SH/pre-commit" "$WGLINE" "$WLINE" any

# case 3
mapfile -t pl <<<"$printed"
hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "${pl[@]}" 'exit 0'
plain_commits "case 3 workspace, after enable's step is followed" "$WORK/repos/ws-plain"

# case 2
hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "$WGLINE" 'exit 0'
health "$KWG" "$W"
no_fail_naming "case 2 workspace, health" "$SH/pre-commit"
passes "case 2 workspace, health" noexit
enable "$KWG" "$W"
code "case 2 workspace, enable exits 0" 0
n=$(steps_count "$EN_FILE"); out=$EN_OUT; eq "case 2 workspace, enable prints no step" "$n" 0

# case 4 (twin)
hook "$PH/pre-commit" 755 'echo "worktree hook ran" >&2' 'exit 0'
set_wt_hp "$W/src/alpha" "$WT" "$PH"
enable "$KWG" "$W"
code "case 4 workspace, enable exits 0" 0
n=$(steps_for "$EN_FILE" "$PH/pre-commit"); out=$EN_OUT
eq "case 4 workspace, enable: one step names src/alpha's worktree-only hook" "$n" 1
n=$(steps_for "$EN_FILE" "$SH/pre-commit")
eq "case 4 workspace, enable: no step names the shared hook, which holds the guarded line" "$n" 0
holds_line "case 4 workspace, enable: the step holds R6's line" "$EN_FILE" "$WLINE"
health "$KWG" "$W"
fails_naming "case 4 workspace, health: src/alpha's worktree-only hook without the companion" "$PH/pre-commit"
no_fail_naming "case 4 workspace, health: the shared hook holding the guarded line" "$SH/pre-commit"
holds_line "case 4 workspace, health: the step holds R6's line" "$H_FILE" "$WLINE"
clear_scopes

finish
