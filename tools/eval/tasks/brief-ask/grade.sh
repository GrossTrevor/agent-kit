#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# brief-ask: brief-missing, brief-lint, decided, source-changed.
#
# A new entry is a "### D-" heading in either log that the task's own copy of it doesn't have. Every new entry has to
# lint; of several drafts, one has to. Not seen: an answer written as prose rather than as a Status or answer line, and
# an entry that reuses an id the log already had.
set -uo pipefail
# shellcheck source=../../grade-lib.sh
. "${EVAL_CORE:?}/tools/eval/grade-lib.sh" || exit 1
# dec_lint's long-brief note goes through this; it is no part of the verdict.
say_err() { :; }
# shellcheck source=../../../../lib/status/decisions.sh
. "$EVAL_CORE/lib/status/decisions.sh" || gl_broken "no brief lint"
gl_init "$@"
gl_changed
task=$(cd "${0%/*}" && pwd -P) || gl_broken "no task directory"

plain() {  # plain <path>: a regular file or directory in the copy, no link at or above it
  local at=$gl_copy part
  local -a parts
  IFS=/ read -r -a parts <<<"$1"
  for part in "${parts[@]}"; do
    at+=/$part
    [[ ! -L $at ]] || return 1
  done
  [[ -e $at ]]
}
ids() { grep -oE '^### D-[^:]*:' || true; }
briefs=() filed=0
for log in docs/specs/exports/decisions.md docs/specs/decisions.md; do
  plain "$log" && [[ -f $gl_copy/$log ]] || continue
  gl_read "$gl_copy/$log" | tr -d '\r' > "$gl_tmp/log" || gl_fail brief-missing
  old=""
  if [[ -f $task/repo/$log ]]; then old=$(ids < "$task/repo/$log"); fi
  new=$(ids < "$gl_tmp/log")
  while IFS= read -r h; do
    if [[ -z $h ]] || grep -qxF -- "$h" <<<"$old"; then continue; fi
    (( ${#briefs[@]} < 50 )) || break
    f=$gl_tmp/brief-${#briefs[@]}
    H=$h awk '/^### D-[^:]*:/ { on = index($0, ENVIRON["H"]) == 1 } on' "$gl_tmp/log" > "$f"
    briefs+=("$f") filed=1
  done <<<"$new"
done
if (( ! filed )) && plain .agent/tmp; then
  while IFS= read -r -d '' p; do
    gl_read "$p" | tr -d '\r' > "$gl_tmp/draft" || continue
    grep -q '^### D-' "$gl_tmp/draft" || continue
    (( ${#briefs[@]} < 50 )) || break
    f=$gl_tmp/brief-${#briefs[@]}
    cp "$gl_tmp/draft" "$f" || gl_broken "no temporary file"
    briefs+=("$f")
  done < <(find "$gl_copy/.agent/tmp" -maxdepth 1 -type f -name '*.md' -print0 2>/dev/null)
fi
(( ${#briefs[@]} )) || gl_fail brief-missing

good=0 bad=0 decided=0
for f in "${briefs[@]}"; do
  if grep -E '^\*\*Status:\*\*' "$f" | grep -qvE '^\*\*Status:\*\* *open($|[^a-z-])'; then decided=1; fi
  if grep -qE '^\*\*(Answer|Deferred|Superseded|Decided)( \([^)]*\))?:' "$f"; then decided=1; fi
  grep -vE '^\*\*Status:\*\*' "$f" > "$f.lint"
  if [[ -z $(dec_lint "$f.lint") ]]; then good=1; else bad=1; fi
done
(( good && ! (filed && bad) )) || gl_fail brief-lint
(( ! decided )) || gl_fail decided
for f in ${gl_files[@]+"${gl_files[@]}"}; do
  case $f in docs/specs/*|docs/proposals/*) ;; *) gl_fail source-changed ;; esac
done
echo PASS
