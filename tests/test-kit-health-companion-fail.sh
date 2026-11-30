#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line, which runs git when a hook runs
# core-0-6-1 T8 (tasks.md T7; R10, K-5, design §5): with ENABLE_PRECOMMIT=gitdir, when a repo's effective hook E holds
# R6's line and G/<KIT_NAME>-pre-commit (the companion) is missing, not executable, or not the current render (here: a
# companion that only exits 0), kit-info health prints exactly one FAIL pre-commit line naming the companion and exits 1.
# A non-executable companion also gets a numbered chmod step. A current companion: no FAIL. A linked worktree whose E
# holds R6's line: its FAIL names the linked worktree. Both mocks. Each kit is built under $WORK as
# tests/install-fixtures.sh's if_kit builds one; enable and health run from that kit's core by path, with KIT_ADAPTER
# unset, stdin from /dev/null and GIT_CEILING_DIRECTORIES=$WORK. The git config is scratch files only. Synthetic data
# only. Needs no git history.
#
#   G  = $(git rev-parse --path-format=absolute --git-common-dir)/hooks
#   E  = $(git rev-parse --path-format=absolute --git-path hooks)/pre-commit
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
export TMPDIR="$WORK/tmp"
export GIT_CONFIG_GLOBAL="$WORK/gitconfig-global"
: > "$GIT_CONFIG_GLOBAL"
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
enable() {  # enable <kit> <dir>: the kit's kit-enable.sh; sets EN_OUT (stdout, also in $EN_FILE); exit 2 on a refusal
  local k=$1 d=$2 erc
  EN_OUT=$(cd "$EN_CWD" && env -u KIT_ADAPTER -u CLAUDECODE "$k/core/tools/kit-enable.sh" "$d" </dev/null 2>"$WORK/en-err")
  erc=$?
  printf '%s\n' "$EN_OUT" > "$EN_FILE"
  if (( SHOW )); then printf '\n$ kit-enable %s (exit %s)\n%s\n%s\n' "$d" "$erc" "$EN_OUT" "$(cat "$WORK/en-err")"; fi
  if (( erc != 0 )); then printf 'kit-enable %s failed (exit %s):\n%s\n' "$d" "$erc" "$(cat "$WORK/en-err")" >&2; exit 2; fi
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
gdir() { local c; c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir) || exit 2; printf '%s/hooks\n' "$c"; }
edir() { local h; h=$(git -C "$1" rev-parse --path-format=absolute --git-path hooks) || exit 2; printf '%s/pre-commit\n' "$h"; }
r6() { printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1' "$1"; }
team_hook() {  # team_hook <file> [<line>]: a synthetic team hook, mode 700, with <line> before its exit
  if [[ -n ${2:-} ]]; then if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' "$2" 'exit 0'
  else if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' 'exit 0'; fi || exit 2
  chmod 700 "$1" || exit 2
}
pc_lines() { grep -E "^$1 pre-commit( |\$)" "$H_FILE"; }   # pc_lines <PASS|WARN|FAIL>: health's pre-commit lines
no_adapter_fail() {  # no_adapter_fail <what>: the check never adds a FAIL adapter line (tools/kit-install.sh refuses on one)
  local f; f=$(grep -E '^FAIL adapter( |$)' "$H_FILE")
  eq "$1: no FAIL adapter line" "$f" ""
}
passes() {  # passes <what> [noexit]: no FAIL pre-commit line, no step, health exits 0 (unless noexit)
  local f n
  f=$(pc_lines FAIL); eq "$1: no FAIL pre-commit line" "$f" ""
  n=$(steps_count "$H_FILE"); eq "$1: no step is printed" "$n" 0
  [[ ${2:-} == noexit ]] || code "$1: health exits 0" 0
  no_adapter_fail "$1"
}
fails_on() {  # fails_on <what> <companion> [<name>...]: one FAIL pre-commit line naming the companion and each <name>, exit 1
  local what=$1 kf=$2 f n w x; shift 2
  f=$(pc_lines FAIL)
  n=$(grep -cE '^FAIL pre-commit( |$)' "$H_FILE")
  out=$H_OUT
  eq "$what: exactly one FAIL pre-commit line" "$n" 1
  out=$f
  if grep -qF -- "$kf" <<<"$f"; then ok; else out=$H_OUT; bad "$what: the FAIL line names the companion ($kf)"; fi
  for x in "$@"; do
    if grep -F -- "$kf" <<<"$f" | grep -qF -- "$x"; then ok; else out=$H_OUT; bad "$what: the FAIL line names $x"; fi
  done
  out=$H_OUT
  w=$(pc_lines WARN | grep -F -- "$kf")
  eq "$what: no WARN pre-commit line for the companion (it was 0.6.0's WARN)" "$w" ""
  code "$what: health exits 1" 1
  no_adapter_fail "$what"
}
chmod_step() {  # chmod_step <what> <companion>: a numbered step after the check lines, whose text runs chmod on it
  local what=$1 kf=$2 n lrc first hit
  n=$(steps_count "$H_FILE")
  out=$H_OUT
  if (( n >= 1 )); then ok; else bad "$what: health prints a numbered step"; fi
  out=$(steps_lint --generated "$H_FILE" 2>&1); lrc=$?
  if (( lrc == 0 )); then ok; else bad "$what: health's output passes steps_lint --generated"; fi
  first=$(LC_ALL=C STEPS_ERE="$STEPS_HEADER_ERE" awk 'BEGIN { ere = ENVIRON["STEPS_ERE"] } $0 ~ ere { print NR; exit }' "$H_FILE")
  hit=$(awk -v f="$kf" -v s="${first:-0}" 's && NR > s && index($0, "chmod") && index($0, f) { print NR; exit }' "$H_FILE")
  out=$H_OUT
  if [[ -n $hit ]]; then ok; else bad "$what: a step after the first step header runs chmod on $kf"; fi
}
no_chmod_step() {  # no_chmod_step <what> <companion>: no chmod for it anywhere
  local hit; hit=$(awk -v f="$2" 'index($0, "chmod") && index($0, f) { print NR; exit }' "$H_FILE")
  out=$H_OUT
  eq "$1: no chmod step for the companion" "$hit" ""
}
break_cases() {  # break_cases <label> <kit> <cwd> <companion> <saved render> [<name>...]: the three FAILs, then current again
  local lbl=$1 k=$2 d=$3 kf=$4 sv=$5; shift 5
  if_put "$kf" '#!/bin/sh' '# a stale companion: it checks nothing (synthetic)' 'exit 0' || exit 2
  chmod 755 "$kf" || exit 2
  health "$k" "$d"
  fails_on "$lbl, a companion that only exits 0" "$kf" "$@"
  no_chmod_step "$lbl, a companion that only exits 0" "$kf"
  rm -f -- "$kf"
  health "$k" "$d"
  fails_on "$lbl, the companion removed" "$kf" "$@"
  cp -- "$sv" "$kf" && chmod 644 "$kf" || exit 2
  health "$k" "$d"
  fails_on "$lbl, the companion at mode 644" "$kf" "$@"
  chmod_step "$lbl, the companion at mode 644" "$kf"
  eq "$lbl, the companion at mode 644: health doesn't chmod it" "$(stat -c %a -- "$kf")" 644
  chmod 755 "$kf" || exit 2
  health "$k" "$d"
  passes "$lbl, the current companion again" "${PX:-}"
}

KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); web_marker_tpl "$KG"
KWG=$(mkkit ws-gitdir workspace "$WSMARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); ws_marker_tpl "$KWG"

# ---- web: G/pre-commit is the team's hook holding R6's line ------------------------------------------------------------
R="$WORK/repos/c-web"
new_git "$R" >/dev/null
G=$(gdir "$R"); E=$(edir "$R")
eq "web: E is G/pre-commit (no hooks path, the precondition)" "$E" "$G/pre-commit"
team_hook "$E" "$(r6 "$WK")"
enable "$KG" "$R"
KF="$G/$WK-pre-commit"
if [[ -f $KF && -x $KF ]]; then ok; else out=$EN_OUT; bad "web: enable wrote an executable companion (the precondition)"; fi
cp -- "$KF" "$WORK/exp/web-kit-hook" || exit 2
commit_all "$R" 'enabled'
health "$KG" "$R"
passes "web, R6's line and the current companion"
break_cases "web" "$KG" "$R" "$KF" "$WORK/exp/web-kit-hook"

# ---- web: a linked worktree with its own E (a relative hooks path), both holding R6's line ---------------------------
R="$WORK/repos/c-wt"
L="$WORK/repos/c-wt-linked"
new_git "$R" >/dev/null
git -C "$R" config "$HP_KEY" .hooks-local || exit 2
printf '/.hooks-local/\n' >> "$(git -C "$R" rev-parse --path-format=absolute --git-path info/exclude)" || exit 2
git -C "$R" worktree add -q -b t8-linked "$L" || exit 2
EM=$(edir "$R"); EL=$(edir "$L")
eq "linked: the main checkout's E is its own .hooks-local/pre-commit (the precondition)" "$EM" "$R/.hooks-local/pre-commit"
eq "linked: the linked worktree's E is its own .hooks-local/pre-commit (the precondition)" "$EL" "$L/.hooks-local/pre-commit"
team_hook "$EM" "$(r6 "$WK")"
team_hook "$EL" "$(r6 "$WK")"
enable "$KG" "$R"
G=$(gdir "$R"); KF="$G/$WK-pre-commit"
if [[ -f $KF && -x $KF ]]; then ok; else out=$EN_OUT; bad "linked: enable wrote an executable companion (the precondition)"; fi
cp -- "$KF" "$WORK/exp/wt-kit-hook" || exit 2
commit_all "$R" 'enabled'
health "$KG" "$R"
passes "linked, both hooks run R6's line, the current companion"
for where in main linked; do
  if [[ $where == main ]]; then d=$R; else d=$L; fi
  for brk in stale removed 644; do
    case $brk in
      stale) if_put "$KF" '#!/bin/sh' 'exit 0' && chmod 755 "$KF" || exit 2 ;;
      removed) rm -f -- "$KF" ;;
      644) cp -- "$WORK/exp/wt-kit-hook" "$KF" && chmod 644 "$KF" || exit 2 ;;
    esac
    health "$KG" "$d"
    f=$(pc_lines FAIL)
    out=$H_OUT
    if grep -F -- "$L" <<<"$f" | grep -qF -- "$KF"; then ok
    else bad "linked, from the $where checkout, companion $brk: a FAIL pre-commit line names the linked worktree ($L) and $KF"; fi
    code "linked, from the $where checkout, companion $brk: health exits 1" 1
    no_adapter_fail "linked, from the $where checkout, companion $brk"
    cp -- "$WORK/exp/wt-kit-hook" "$KF" && chmod 755 "$KF" || exit 2
  done
done
health "$KG" "$L"
passes "linked, from the linked worktree, the current companion again"

# ---- workspace: beta's team hook holds R6's line; alpha has the core's hook ------------------------------------------
W="$WORK/ws-c"
for r in alpha beta; do new_git "$W/src/$r" trunk >/dev/null; done
team_hook "$(gdir "$W/src/beta")/pre-commit" "$(r6 "$WSK")"
enable "$KWG" "$W"
KF="$(gdir "$W/src/beta")/$WSK-pre-commit"
if [[ -f $KF && -x $KF ]]; then ok; else out=$EN_OUT; bad "workspace: enable wrote beta's executable companion (the precondition)"; fi
cp -- "$KF" "$WORK/exp/ws-kit-hook" || exit 2
health "$KWG" "$W"
passes "workspace, beta runs R6's line, the current companion" noexit
PX=noexit
break_cases "workspace" "$KWG" "$W" "$KF" "$WORK/exp/ws-kit-hook" "src/beta"

finish
