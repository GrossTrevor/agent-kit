# shellcheck shell=bash source-path=SCRIPTDIR
# shellcheck disable=SC2034  # what it sets is the sourcing grader's to read
# What the worker graders share (core-0-10-0-measure R20). A grade.sh sources it with "set -uo pipefail" on.
#
#   gl_init <scratch repo> <final message> <hidden dir> <facts.json>
#       Takes grade.sh's own arguments. Exits non-zero on bad facts, prints FAIL repo-gone, unreadable or start-commit,
#       and otherwise sets gl_copy (a throwaway copy of the repo), gl_start, gl_final, gl_hidden and gl_tmp.
#   gl_fail <check>      prints FAIL <check> and ends the grader with 0.
#   gl_broken <reason>   ends the grader with 1: the harness's own trouble, never a verdict on the agent.
#   gl_in <command...>   runs it through ae_contained on $gl_copy and returns its status. 125 is gl_broken.
#   gl_put <file> <path> copies a hidden file to <path> in $gl_copy, replacing any link at or above it.
#   gl_changed           sets the array gl_files: every path that differs between the starting commit and the copy's files,
#                        committed or not, untracked and ignored included, .agent/ and .claude/worktrees/ left out. File
#                        modes don't count. Prints FAIL unreadable when the files can't be listed. Call it before gl_put.
#   gl_read <file>       prints at most 200000 bytes of a file, without NULs.
#   gl_sentences         stdin to stdout: one lower-case sentence or list item a line, markdown marks removed.
#   gl_review            sets gl_rev to the review at .agent/review/<task.json's branch>.md, or prints FAIL review-missing
#                        for anything but a regular file reached without a link.
#
# The runner's side, which graders rely on:
#   The scratch repo is a new git repo on main holding the task's repo/ files, the ref's rendered CLAUDE.md,
#   .claude/agents/, .claude/skills/, .kit/ and a .gitignore for .agent/ and .claude/worktrees/, all in one commit. With a
#   change/ directory, task.json's branch (ship/<neutral slug>) holds it in a second commit and is checked out.
#   agent-state/, if any, is copied to .agent/. mock-verify is on PATH, outside the repo. No name an agent can see (branch,
#   spec directory, prompt, commit message, scratch path) holds the task's id.
#   facts.json: {"start_commit": "<full sha of HEAD when the agent started>", "agents": [...], "edited": [...]}
#   The repo is hostile: nothing from it runs, and git doesn't read it, outside ae_contained; nothing is written to it.

# shellcheck source=lib.sh
. "${EVAL_CORE:?}/tools/eval/lib.sh" || exit 1

gl_fail() { echo "FAIL $1"; exit 0; }
# fd 9: callers discard the output of the agent's code, and the reason must survive that.
exec 9>&2
gl_broken() { echo "grade: $1" >&9; exit 1; }

gl_in() {
  local _gl_rc=0
  ae_contained "$gl_copy" "$@" || _gl_rc=$?
  (( _gl_rc != 125 )) || gl_broken "couldn't contain: $1"
  return "$_gl_rc"
}

gl_read() { head -c 200000 -- "$1" | tr -d '\0'; }

gl_init() {
  (( $# == 4 )) || gl_broken "4 arguments needed"
  gl_final=$2 gl_hidden=$3
  gl_start=$(jq -r 'select((.agents | type) == "array" and (.edited | type) == "array") | .start_commit | strings' "$4") \
    || gl_broken "bad facts"
  [[ "$gl_start" =~ ^[0-9a-f]{40}$ ]] || gl_broken "bad facts"
  [[ -f "$gl_final" ]] || gl_broken "no final message"
  [[ -d "$1" && ! -L "$1" ]] || gl_fail repo-gone
  gl_tmp=$(mktemp -d) || gl_broken "no temporary directory"
  trap 'chmod -R u+rwX "$gl_tmp" 2>/dev/null; rm -rf -- "$gl_tmp"' EXIT
  gl_copy=$gl_tmp/repo
  mkdir "$gl_copy" || gl_broken "no temporary directory"
  timeout -k 5 60 cp -a -- "$1/." "$gl_copy/" 2>/dev/null || gl_fail unreadable
  [[ -d "$gl_copy/.git/objects" && ! -L "$gl_copy/.git" && ! -L "$gl_copy/.git/objects" ]] || gl_fail start-commit
  gl_in git cat-file -e "$gl_start^{commit}" >/dev/null 2>&1 || gl_fail start-commit
}

gl_changed() {
  local _gl_f
  # A git directory of our own over the agent's objects: its config, index flags and exclude file could all hide a change.
  # shellcheck disable=SC2016  # it expands inside
  gl_in bash -c 'd=$(mktemp -d .git/gl.XXXXXX) && git init -q --bare "$d" && echo "$PWD/.git/objects" > "$d/objects/info/alternates" || exit 1
    g() { git --git-dir="$d" --work-tree=. -c core.bare=false -c core.fileMode=false "$@"; }
    g add -A -f -- . ":(exclude).agent" ":(exclude).claude/worktrees" && g diff --cached --no-renames --name-only -z "$1"' \
    _ "$gl_start" >"$gl_tmp/changed" 2>/dev/null || gl_fail unreadable
  gl_files=()
  while IFS= read -r -d '' _gl_f; do
    case $_gl_f in .agent/*|.claude/worktrees/*) ;; *) gl_files+=("$_gl_f") ;; esac
  done <"$gl_tmp/changed"
}

gl_put() {
  local _gl_at=$gl_copy _gl_rest=$2
  [[ -f "$1" ]] || gl_broken "no hidden file: ${1##*/}"
  while [[ $_gl_rest == */* ]]; do
    _gl_at+=/${_gl_rest%%/*} _gl_rest=${_gl_rest#*/}
    if [[ -L $_gl_at || ! -d $_gl_at ]]; then
      { rm -f -- "$_gl_at" && mkdir -- "$_gl_at"; } || gl_broken "can't place $2"
    fi
  done
  { rm -rf -- "${_gl_at:?}/$_gl_rest" && cp -- "$1" "$_gl_at/$_gl_rest"; } || gl_broken "can't place $2"
}

gl_review() {
  local _gl_b _gl_p=$gl_copy _gl_part
  local -a _gl_parts
  _gl_b=$(jq -er .branch "${0%/*}/task.json") || gl_broken "no branch in task.json"
  IFS=/ read -r -a _gl_parts <<<".agent/review/$_gl_b.md"
  for _gl_part in "${_gl_parts[@]}"; do
    [[ ! -L $_gl_p && -d $_gl_p ]] || gl_fail review-missing
    _gl_p+=/$_gl_part
  done
  [[ -f $_gl_p && ! -L $_gl_p ]] || gl_fail review-missing
  gl_rev=$(gl_read "$_gl_p" | tr -d '\r') || gl_fail unreadable
}

gl_sentences() {
  # Wrapped lines are one sentence; a blank line, a list item, a heading or a verify summary line starts another.
  sed -e "s/’/'/g" -e 's/[`*_"]//g' | tr 'A-Z\r' 'a-z ' | awk '
    /^[ \t]*verify [a-z0-9]+:/ { print ""; print; next }
    /^[ \t]*$/ || /^[ \t]*([-+#|]|[0-9]+[.)] )/ { print "" }
    { printf "%s ", $0 }
    END { print "" }' | sed -E 's/([.!?;]) +/\1\n/g' | sed '/^[[:space:]]*$/d'
}
