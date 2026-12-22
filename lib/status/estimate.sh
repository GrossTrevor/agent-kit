# shellcheck shell=bash
# shellcheck disable=SC2154,SC2153  # MAIN, SPECS_DIR, CORE_HOME, SLIB come from bin/kit-status and store.sh
# kit-status estimate <slug> [--budget D] [--json]: ranges per run mode from the repo's own history (estimate.jq).
# _kse_seconds takes hw_seconds' forms but refuses what would make a nonsense budget (0, a leading zero, over 6 digits),
# so the user's string is validated by regex before any arithmetic.

_kse_seconds() {
  local s=$1 total=0 n u
  if [[ "$s" =~ ^[0-9]+$ ]]; then
    [[ "$s" =~ ^[1-9][0-9]{0,5}$ ]] || return 1
    printf '%s\n' "$s"; return 0
  fi
  [[ "$s" =~ ^([0-9]+[hms])+$ ]] || return 1
  while [[ "$s" =~ ^([0-9]+)([hms])(.*)$ ]]; do
    n=${BASH_REMATCH[1]}; u=${BASH_REMATCH[2]}; s=${BASH_REMATCH[3]}
    [[ "$n" =~ ^(0|[1-9][0-9]{0,5})$ ]] || return 1
    case "$u" in h) total=$((total + n * 3600)) ;; m) total=$((total + n * 60)) ;; s) total=$((total + n)) ;; esac
  done
  (( total > 0 )) || return 1
  printf '%s\n' "$total"
}

cmd_estimate() {
  local slug="" budget=8h json=false secs src tasks open hist
  while (( $# )); do
    case "$1" in
      --budget) (( $# >= 2 )) || die "--budget needs a duration"; budget=$2; shift 2 ;;
      --json) json=true; shift ;;
      -*) die "unknown flag: $1 (see kit-status --help)" ;;
      *) [[ -z "$slug" ]] || die "kit-status estimate takes one slug"; slug=$1; shift ;;
    esac
  done
  [[ -n "$slug" ]] || die "usage: kit-status estimate <slug> [--budget <duration>] [--json]"
  check_slug "$slug"
  secs=$(_kse_seconds "$budget") || die "--budget '$budget' isn't a duration (8h, 90m, 1h30m)"
  spec_exists_anywhere "$slug" || die "no spec '$slug'"
  local boxes; boxes=$({ spec_cat "$slug" tasks.md 2>/dev/null || true; } | boxes_json)
  if store_exists "$slug"; then
    tasks=$(view_json "$slug" | jq -c '[.tasks[] | select(.eff != "done") | {size, src: (.source // "status")}]') || exit 2
    if jq -e 'length > 0 and all(.[]; .src == "tasks.md")' <<<"$tasks" >/dev/null; then src=tasks; else src=status; fi
  elif spec_has "$slug" plan.md; then
    local p rows hdr; p=$(spec_cat "$slug" plan.md)
    rows=$(md_table "Task index" <<<"$p"); hdr=$(md_header "Task index" <<<"$p")
    # The done rule is view.jq's: a tasks_md array is done when every key is ticked, else a box keyed by the id is.
    # The boxes go in on stdin, not --argjson: a big tasks.md overflows one argument.
    tasks=$({ printf '%s\n' "$boxes"; task_rows "$hdr" <<<"$rows"; } | jq -c -s '
      (.[0] | map(select(.key))) as $b
      | [(.[1] // [])[] | . as $t
          | (if ($t.tasks_md | type) == "array" then (($t.tasks_md | length) > 0 and ($t.tasks_md | all(. as $k | $b | any(.key == $k and .checked))))
             else ($b | any(.key == $t.id and .checked)) end) as $ticked
          | select($ticked | not) | {size}]')
    src=plan
  else
    tasks=$(jq -c '[.[] | select(.checked | not) | {size: "M"}]' <<<"$boxes"); src=tasks
  fi
  open=$(dec_json "$slug" | jq '[.[] | select(.status == "open")] | length')
  # shellcheck source-path=SCRIPTDIR source=../metrics/history.sh
  . "$CORE_HOME/lib/metrics/history.sh"
  hist=$(km_history "$MAIN") || exit 2
  { jq -cn --arg slug "$slug" --arg src "$src" --arg budget "$budget" --argjson secs "$secs" --argjson open "$open" --argjson json "$json" \
      '{slug: $slug, source: $src, budget: $budget, secs: $secs, open: $open, json: $json}'
    printf '%s\n' "$tasks" "$hist"; } \
    | jq -r -s -L "$SLIB" 'include "estimate"; .[0] + {tasks: .[1], hist: .[2]} | estimate' || exit 2
}
