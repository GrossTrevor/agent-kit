#!/usr/bin/env bash
# agent-eval.sh — measure the kit's own text, and the agents that read it (core-0-10-0-measure).
#
#   tools/agent-eval.sh list                    the tasks: <id>, the agent it drives or "main session", what it checks
#   tools/agent-eval.sh size [--core <git ref>] bytes and estimated tokens (bytes / 4) of the text that ref's core loads in
#                                               every session, rendered for the web mock (default HEAD)
#   tools/agent-eval.sh compare <before> <after> --rule diet|briefs
#                                               two sweeps in .agent/eval/ side by side, then KEEP (exit 0) or DROP (exit 1)
#   tools/agent-eval.sh --help                  this text
#
# size needs the core's own repo, for its history. Exit: 0 fine, 1 it couldn't be done (compare: DROP), 2 usage or a refusal.
set -uo pipefail
here=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd -P)
core=${here%/tools}
# shellcheck source-path=SCRIPTDIR source=eval/lib.sh
. "$here/eval/lib.sh"

die() { printf 'agent-eval: %s\n' "$2" >&2; exit "$1"; }
usage() { awk 'NR == 1 { next } !/^#/ { exit } { sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]}"; }

cmd_list() {
  (( $# == 0 )) || die 2 "list takes no arguments"
  local dirs d id row bad=0
  [[ -d "$here/eval/tasks" ]] || return 0
  dirs=$(find "$here/eval/tasks" -mindepth 1 -maxdepth 1 -type d | LC_ALL=C sort) || die 1 "can't read the tasks"
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    id=${d##*/}
    # A control character in checks would break the one-line, tab-separated row.
    if row=$(jq -er --arg id "$id" '
      if has("agent") and (.agent == null or (.agent | IN("planner", "test-writer", "implementer", "reviewer")))
        and (.checks | type == "string" and length > 0 and (test("[\\x00-\\x1f]") | not))
        and (.prompt | type == "string" and length > 0)
        and (.timeout_seconds | type == "number" and . >= 1 and . == floor)
        and (.allow | type == "array" and all(.[]; type == "string"))
      then "\($id)\t\(.agent // "main session")\t\(.checks)" else error("bad") end' "$d/task.json" 2>/dev/null)
    then printf '%s\n' "$row"
    else printf 'agent-eval: task %s: task.json is missing or not a valid task\n' "$id" >&2; bad=1; fi
  done <<<"$dirs"
  return "$bad"
}

cmd_size() {
  local ref=HEAD sha s f name b total=0 files rows=""
  while (( $# )); do
    case "$1" in
      --core) (( $# >= 2 )) || die 2 "--core needs a git ref"; ref=$2; shift 2 ;;
      *) die 2 "size: unknown argument: $1" ;;
    esac
  done
  s=$(mktemp -d) || die 1 "no temporary directory"
  # shellcheck disable=SC2064  # the path is fixed now
  trap "rm -rf -- $(printf '%q' "$s")" EXIT
  sha=$(ae_text "$core" "$ref" "$s") || exit
  files=$(cd "$s/text" && find . -type f | sed 's|^\./||' | LC_ALL=C sort) || die 1 "no core text in $ref"
  while IFS= read -r name; do
    f="$s/text/$name"
    if [[ "$name" != rules/* ]]; then
      # Only the description of an agent or a skill is loaded before it's used.
      awk '/^---$/ { if (++d == 2) exit } /^description:/' "$f" > "$s/line" || die 1 "can't read $name"
      f="$s/line"
      [[ -s "$f" ]] || die 1 "$name has no description at $ref"
    fi
    b=$(wc -c < "$f") || die 1 "can't read $name"
    total=$((total + b))
    rows+=$(printf '%-32s %8d %8d' "$name" "$b" "$((b / 4))")$'\n'
  done <<<"$files"
  printf 'core %s: bytes, and estimated tokens (bytes / 4)\n%s%-32s %8d %8d\n' "$sha" "$rows" total "$total" "$((total / 4))"
}

cmd_compare() {
  local rule="" l r why LC_ALL=C
  local -a labels=()
  while (( $# )); do
    case "$1" in
      --rule) (( $# >= 2 )) || die 2 "--rule needs diet or briefs"; rule=$2; shift 2 ;;
      -*) die 2 "compare: unknown argument (see --help)" ;;
      *) labels+=("$1"); shift ;;
    esac
  done
  (( ${#labels[@]} == 2 )) || die 2 "compare needs two labels, before and after"
  [[ "$rule" == diet || "$rule" == briefs ]] || die 2 "--rule needs diet or briefs"
  # A bad label isn't echoed: a refusal must never hold a verdict word, whatever was typed.
  for l in "${labels[@]}"; do
    [[ "$l" =~ ^[a-z0-9][a-z0-9.-]{0,63}$ ]] || die 2 "not a label: [a-z0-9][a-z0-9.-]{0,63}"
    [[ -f "$core/.agent/eval/$l.json" && -r "$core/.agent/eval/$l.json" ]] || die 2 "no results for $l in .agent/eval"
  done
  r=$(jq -n --rawfile b "$core/.agent/eval/${labels[0]}.json" --rawfile a "$core/.agent/eval/${labels[1]}.json" \
    --arg bl "${labels[0]}" --arg al "${labels[1]}" --arg rule "$rule" -f "$here/eval/compare.jq" 2>/dev/null) \
    || die 2 "can't read the results"
  why=$(jq -r '.error // empty' <<<"$r") || die 2 "can't read the results"
  [[ -z "$why" ]] || die 2 "no verdict: $why"
  jq -r '.lines[]' <<<"$r" || die 2 "can't read the results"
  jq -e '.drop | not' <<<"$r" >/dev/null
}

case "${1:-}" in
  list|size|compare) verb=$1; shift; "cmd_$verb" "$@" ;;
  --help|-h) usage ;;
  "") usage >&2; exit 2 ;;
  *) die 2 "unknown command: $1 (see --help)" ;;
esac
