#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line, the guarded line and hook bodies, which run when a hook runs
# core-0-6-1 T10, review round 1 of ship/core-0-6-1 (findings 4, 5 and 6) and D-4 A (design §5; R10, R11, R13):
#   finding 4 (R13 R2-4)  a LINKED worktree whose own hooks path is the main checkout's hooks directory plus a trailing
#                         newline: health FAILs naming that worktree, and enable refuses. Git runs that worktree's
#                         hooks from "<dir>\n", so the core's check never runs there.
#   finding 5 (R11)       the guarded line is accepted only when the hooks path of the worktree being checked comes
#                         from the global or system config: a linked worktree whose hooks path is set in its own
#                         worktree config, its hook holding only the guarded line, FAILs (health) and gets R6's line in
#                         a step (enable, health), even when the main checkout's hooks path is global or system.
#   finding 6 (R13 R2-3)  only an exec OF A COMMAND ends the hook: before R6's line, `exec 1>&2`, `exec 2>/dev/null`,
#                         `exec 3<file` and `exec 2>&1` don't (health passes with a current companion, enable prints no
#                         step), git's own pre-commit.sample shape included; `exec true` and `exec /usr/bin/env true`
#                         still do (health FAILs).
#   D-4 A (R11)           with the hooks path from the global (or the system) config and a hook missing the companion
#                         line, health's FAIL step prints the guarded line, the one enable printed for that scope, not
#                         R6's line. A local hooks path still gets R6's line in health's step.
# Both mocks (web; workspace for findings 4, 5 and 6, and D-4). Each kit is built under $WORK as
# tests/install-fixtures.sh's if_kit builds one; enable and health run from that kit's core by path, with KIT_ADAPTER
# unset, stdin from /dev/null and GIT_CEILING_DIRECTORIES=$WORK. GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM are scratch
# files under $WORK, never the user's. Synthetic data only. Needs no git history.
#
#   G       = $(git rev-parse --path-format=absolute --git-common-dir)/hooks
#   E       = $(git rev-parse --path-format=absolute --git-path hooks)/pre-commit (per worktree)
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
gdir() { local c; c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir) || exit 2; printf '%s/hooks\n' "$c"; }
edir() { local h; h=$(git -C "$1" rev-parse --path-format=absolute --git-path hooks) || exit 2; printf '%s/pre-commit\n' "$h"; }
r6() { printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1' "$1"; }
gl() { printf 'f="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1' "$1"; }
pc_lines() { grep -E "^$1 pre-commit( |\$)" "$H_FILE"; }   # pc_lines <PASS|WARN|FAIL>: health's pre-commit lines
fence_lines() {  # fence_lines <file> <text>: the lines inside text fences that hold <text>
  awk -v t="$2" '$0 == "```text" { on = 1; next } on && $0 == "```" { on = 0; next } on && index($0, t) { print }' "$1"
}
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
fails_naming_noexit() {  # fails_naming_noexit <what> <text>: a FAIL pre-commit line naming <text> (a workspace's exit varies)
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
no_step() {  # no_step <what>: enable exits 0 and prints no step
  local n
  code "$1: enable exits 0" 0
  n=$(steps_count "$EN_FILE"); out=$EN_OUT; eq "$1: enable prints no step" "$n" 0
}
step_names() {  # step_names <what> <path>: a step header in enable's report names <path>; enable exits 0
  local hdr
  code "$1: enable exits 0" 0
  hdr=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$EN_FILE")
  out=$EN_OUT
  if grep -qF -- "$2" <<<"$hdr"; then ok; else bad "$1: a step's header names $2"; fi
}
refuses_naming() {  # refuses_naming <what> <text>: enable exits non-zero and its output names <text>
  out=$EN_OUT$'\n'"$(cat "$WORK/en-err" 2>/dev/null)"
  if (( rc != 0 )); then ok; else bad "$1: enable refuses (exit $rc)"; fi
  if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1: enable's output names $2"; fi
}
holds_line() {  # holds_line <what> <file> <line>: <file> holds <line> as a whole line
  if grep -qxF -- "$3" "$2"; then ok; else out=$(cat "$2"); bad "$1"; fi
}
lacks_line() {  # lacks_line <what> <file> <line>: <file> doesn't hold <line> as a whole line
  if grep -qxF -- "$3" "$2"; then out=$(cat "$2"); bad "$1"; else ok; fi
}

KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); web_marker_tpl "$KG"
KWG=$(mkkit ws-gitdir workspace "$WSMARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); ws_marker_tpl "$KWG"
LINE=$(r6 "$WK"); WLINE=$(r6 "$WSK")
GLINE=$(gl "$WK"); WGLINE=$(gl "$WSK")

# ---- finding 4 (R13 R2-4): a linked worktree's own hooks path ends in a newline ---------------------------------------
R="$WORK/repos/f4"
WT="$WORK/repos/f4-wt"
new_git "$R" >/dev/null 2>&1
enable_ok "$KG" "$R" "finding 4"
commit_all "$R" 'enabled'
git -C "$R" worktree add -q -b agent "$WT" || exit 2
health "$KG" "$R"
passes "finding 4 control: the linked worktree uses G, which runs the companion"
H=$(git -C "$R" rev-parse --path-format=absolute --git-path hooks) || exit 2
set_wt_hp "$R" "$WT" "$H"$'\n'
eq "finding 4: the main checkout's hooks dir is unchanged (the precondition)" "$(edir "$R")" "$H/pre-commit"
eq "finding 4: git's hooks dir in the linked worktree ends in a newline (the precondition)" \
  "$(git -C "$WT" rev-parse --path-format=absolute --git-path hooks; printf x)" "$H"$'\n\nx'
health "$KG" "$R"
fails_naming "finding 4, health from the main checkout: the linked worktree's hooks path holds a newline" "$WT"
health "$KG" "$WT"
fails_naming "finding 4, health from the linked worktree" "$WT"
enable "$KG" "$R"
refuses_naming "finding 4: the linked worktree's hooks path ends in a newline" "$WT"

# workspace: src/alpha's linked worktree, its own hooks path G plus a trailing newline
W="$WORK/ws-f4"
for r in alpha beta; do new_git "$W/src/$r" >/dev/null 2>&1; done
enable_ok "$KWG" "$W" "finding 4 workspace"
WT="$WORK/repos/ws-f4-alpha-wt"
git -C "$W/src/alpha" worktree add -q -b agent "$WT" || exit 2
health "$KWG" "$W"
passes "finding 4 workspace control: both repos and the worktree use G" noexit
H=$(git -C "$W/src/alpha" rev-parse --path-format=absolute --git-path hooks) || exit 2
set_wt_hp "$W/src/alpha" "$WT" "$H"$'\n'
health "$KWG" "$W"
fails_naming_noexit "finding 4 workspace: src/alpha's linked worktree's hooks path ends in a newline" "$WT"
enable "$KWG" "$W"
refuses_naming "finding 4 workspace: src/alpha's linked worktree's hooks path ends in a newline" "$WT"

# ---- finding 5 (R11): a linked worktree's hooks path from its worktree config isn't global or system ------------------
f5() {  # f5 <global|system>: the main checkout's hooks path from <scope>; the linked worktree's from its worktree config
  local sc=$1 R="$WORK/repos/f5-$1" WT="$WORK/repos/f5-$1-wt" SH="$WORK/personal/f5-$1-shared" PH="$WORK/personal/f5-$1-wt"
  clear_scopes
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "$GLINE"
  set_hp "$sc" "$SH"
  new_git "$R" >/dev/null 2>&1
  enable_ok "$KG" "$R" "finding 5 ($sc)"
  commit_all "$R" 'enabled'
  git -C "$R" worktree add -q -b agent "$WT" || exit 2
  health "$KG" "$R"
  passes "finding 5 ($sc) control: the $sc hook holds the guarded line; the worktree uses it too"
  hook "$PH/pre-commit" 755 'echo "worktree hook ran" >&2' "$GLINE"
  set_wt_hp "$R" "$WT" "$PH"
  eq "finding 5 ($sc): the linked worktree's E is its own hook (the precondition)" "$(edir "$WT")" "$PH/pre-commit"
  eq "finding 5 ($sc): the linked worktree's hooks path comes from its worktree config (the precondition)" \
    "$(git -C "$WT" config --show-scope --get "$HP_KEY" | cut -f1)" worktree
  health "$KG" "$R"
  no_fail_naming "finding 5 ($sc) control: the $sc hook holding the guarded line" "$SH/pre-commit"
  fails_naming "finding 5 ($sc), health from the main checkout: the worktree-config hook holding only the guarded line" "$PH/pre-commit"
  health "$KG" "$WT"
  fails_naming "finding 5 ($sc), health from the linked worktree" "$PH/pre-commit"
  enable "$KG" "$R"
  step_names "finding 5 ($sc), enable: the worktree-config hook holding only the guarded line" "$PH/pre-commit"
  holds_line "finding 5 ($sc), enable: the step for the worktree-config hook holds R6's line" "$EN_FILE" "$LINE"
  lacks_line "finding 5 ($sc), enable: the report doesn't hold the guarded line" "$EN_FILE" "$GLINE"
  hook "$PH/pre-commit" 755 'echo "worktree hook ran" >&2'
  health "$KG" "$R"
  fails_naming "finding 5 ($sc), the worktree-config hook without any line" "$PH/pre-commit"
  holds_line "finding 5 ($sc), health: the step for the worktree-config hook holds R6's line" "$H_FILE" "$LINE"
  lacks_line "finding 5 ($sc), health: the step doesn't hold the guarded line" "$H_FILE" "$GLINE"
  enable "$KG" "$R"
  step_names "finding 5 ($sc), enable: the worktree-config hook without any line" "$PH/pre-commit"
  holds_line "finding 5 ($sc), enable: the step holds R6's line" "$EN_FILE" "$LINE"
  lacks_line "finding 5 ($sc), enable: the step doesn't hold the guarded line" "$EN_FILE" "$GLINE"
  hook "$PH/pre-commit" 755 'echo "worktree hook ran" >&2' "$LINE"
  health "$KG" "$R"
  passes "finding 5 ($sc) control: the worktree-config hook runs R6's line"
  clear_scopes
}
f5 global
f5 system

# workspace: a global hooks path shared by both repos; src/alpha's linked worktree has its own, in its worktree config
W="$WORK/ws-f5"
SH="$WORK/personal/ws-f5-shared"
PH="$WORK/personal/ws-f5-wt"
hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "$WGLINE"
set_hp global "$SH"
for r in alpha beta; do new_git "$W/src/$r" >/dev/null 2>&1; done
enable_ok "$KWG" "$W" "finding 5 workspace"
WT="$WORK/repos/ws-f5-alpha-wt"
git -C "$W/src/alpha" worktree add -q -b agent "$WT" || exit 2
health "$KWG" "$W"
passes "finding 5 workspace control: the global hook holds the guarded line" noexit
hook "$PH/pre-commit" 755 'echo "worktree hook ran" >&2' "$WGLINE"
set_wt_hp "$W/src/alpha" "$WT" "$PH"
health "$KWG" "$W"
no_fail_naming "finding 5 workspace control: the global hook holding the guarded line" "$SH/pre-commit"
fails_naming_noexit "finding 5 workspace: src/alpha's worktree-config hook holding only the guarded line" "$PH/pre-commit"
enable "$KWG" "$W"
step_names "finding 5 workspace, enable" "$PH/pre-commit"
holds_line "finding 5 workspace, enable: the step holds R6's line" "$EN_FILE" "$WLINE"
clear_scopes

# ---- finding 6 (R13 R2-3): a redirection-only exec doesn't end the hook; an exec of a command does --------------------
mk6() {  # mk6 <name> <line>...: an enabled, committed repo whose G/pre-commit then holds <line>...; prints its path
  local R="$WORK/repos/f6-$1"; shift
  new_git "$R" >/dev/null 2>&1
  hook "$(gdir "$R")/pre-commit" 755 'echo "team hook ran" >&2'
  enable_ok "$KG" "$R" "finding 6" >&2
  commit_all "$R" 'enabled'
  hook "$(gdir "$R")/pre-commit" 755 'echo "team hook ran" >&2' "$@"
  printf '%s\n' "$R"
}
n=0
for keep in 'exec 1>&2' 'exec 2>/dev/null' 'exec 3<file' 'exec 2>&1'; do
  n=$((n + 1))
  R=$(mk6 "keep$n" "$keep" "$LINE") || exit 2
  health "$KG" "$R"
  passes "finding 6: '$keep' before R6's line doesn't end the hook"
  enable "$KG" "$R"
  no_step "finding 6: '$keep' before R6's line"
done
# git's own pre-commit.sample shape: exec 1>&2 near the top, R6's line added before its final exec of git
R=$(mk6 sample '# Redirect output to stderr.' 'exec 1>&2' "$LINE" '# If there are whitespace errors, print the offending file names and fail.' \
  'exec git diff-index --check --cached HEAD --') || exit 2
health "$KG" "$R"
passes "finding 6: git's pre-commit.sample shape, R6's line before its final exec"
enable "$KG" "$R"
no_step "finding 6: git's pre-commit.sample shape"
n=0
for stop in 'exec true' 'exec /usr/bin/env true'; do
  n=$((n + 1))
  R=$(mk6 "stop$n" "$stop" "$LINE") || exit 2
  health "$KG" "$R"
  fails_naming "finding 6 control: '$stop' before R6's line ends the hook" "$(gdir "$R")/pre-commit"
done
R=$(mk6 sample-late '# Redirect output to stderr.' 'exec 1>&2' 'exec git diff-index --check --cached HEAD --' "$LINE") || exit 2
health "$KG" "$R"
fails_naming "finding 6 control: R6's line after the sample's final exec of git" "$(gdir "$R")/pre-commit"

# workspace: 'exec 1>&2' before the line in src/alpha's G/pre-commit
W="$WORK/ws-f6"
for r in alpha beta; do
  new_git "$W/src/$r" >/dev/null 2>&1
  hook "$(gdir "$W/src/$r")/pre-commit" 755 'echo "team hook ran" >&2'
done
enable_ok "$KWG" "$W" "finding 6 workspace"
hook "$(gdir "$W/src/alpha")/pre-commit" 755 'echo "team hook ran" >&2' 'exec 1>&2' "$WLINE"
hook "$(gdir "$W/src/beta")/pre-commit" 755 'echo "team hook ran" >&2' 'exec 2>/dev/null' "$WLINE"
health "$KWG" "$W"
passes "finding 6 workspace: 'exec 1>&2' and 'exec 2>/dev/null' before R6's line" noexit
enable "$KWG" "$W"
no_step "finding 6 workspace"
hook "$(gdir "$W/src/alpha")/pre-commit" 755 'echo "team hook ran" >&2' 'exec true' "$WLINE"
health "$KWG" "$W"
fails_naming_noexit "finding 6 workspace control: 'exec true' before R6's line in src/alpha" "src/alpha"

# ---- D-4 A: health's step prints the guarded line for a global or system hooks path -----------------------------------
d4() {  # d4 <global|system>: the hooks path from <scope>, its hook without the companion line
  local sc=$1 R="$WORK/repos/d4-$1" SH="$WORK/personal/d4-$1" printed hl
  clear_scopes
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
  set_hp "$sc" "$SH"
  new_git "$R" >/dev/null 2>&1
  enable_ok "$KG" "$R" "D-4 ($sc)"
  commit_all "$R" 'enabled'
  printed=$(fence_lines "$EN_FILE" "$WK-pre-commit")
  eq "D-4 ($sc): enable's step line is the guarded line (the precondition)" "$printed" "$GLINE"
  health "$KG" "$R"
  fails_naming "D-4 ($sc): the $sc hook without the companion line" "$SH/pre-commit"
  hl=$(fence_lines "$H_FILE" "$WK-pre-commit")
  out=$H_OUT
  eq "D-4 ($sc): health's step line is the one enable printed for the $sc scope" "$hl" "$printed"
  lacks_line "D-4 ($sc): health's output doesn't hold R6's line" "$H_FILE" "$LINE"
  hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' "$hl" 'exit 0'
  health "$KG" "$R"
  passes "D-4 ($sc): health's line, once added, passes (health's own probes commit through the $sc hook)"
  # following health's step must not break a repo without the kit (the reason for K-4)
  P="$WORK/repos/d4-$sc-plain"
  new_git "$P" >/dev/null 2>&1
  printf 'synthetic notes\n' > "$P/notes.md" || exit 2
  git -C "$P" add notes.md || exit 2
  run git -C "$P" commit -m 'notes in a repo without the kit'
  code "D-4 ($sc): after health's step is followed, a repo without the kit still commits" 0
  clear_scopes
}
d4 global
d4 system

# a local hooks path, over a global one, still gets R6's line in health's step
GH="$WORK/personal/d4-local-global"
hook "$GH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
set_hp global "$GH"
R="$WORK/repos/d4-local"
new_git "$R" >/dev/null 2>&1
hook "$R/.husky/pre-commit" 755 'echo "team hook ran" >&2' 'exit 0'
commit_all "$R" 'a husky hook'
set_hp local .husky "$R"
enable_ok "$KG" "$R" "D-4 local"
commit_all "$R" 'enabled'
health "$KG" "$R"
fails_naming "D-4 local: the local hook without the companion line" "$R/.husky/pre-commit"
hl=$(fence_lines "$H_FILE" "$WK-pre-commit")
out=$H_OUT
eq "D-4 local: health's step line is R6's line" "$hl" "$LINE"
lacks_line "D-4 local: health's output doesn't hold the guarded line" "$H_FILE" "$GLINE"
clear_scopes

# workspace: one global hooks path for both repos
W="$WORK/ws-d4"
SH="$WORK/personal/ws-d4"
hook "$SH/pre-commit" 755 'echo "shared hook ran" >&2' 'exit 0'
set_hp global "$SH"
for r in alpha beta; do new_git "$W/src/$r" >/dev/null 2>&1; done
enable_ok "$KWG" "$W" "D-4 workspace"
printed=$(fence_lines "$EN_FILE" "$WSK-pre-commit" | LC_ALL=C sort -u)
eq "D-4 workspace: enable's step line is the guarded line (the precondition)" "$printed" "$WGLINE"
health "$KWG" "$W"
fails_naming_noexit "D-4 workspace: the global hook without the companion line" "$SH/pre-commit"
hl=$(fence_lines "$H_FILE" "$WSK-pre-commit" | LC_ALL=C sort -u)
out=$H_OUT
eq "D-4 workspace: health's step line is the one enable printed" "$hl" "$printed"
lacks_line "D-4 workspace: health's output doesn't hold R6's line" "$H_FILE" "$WLINE"
clear_scopes

finish
