# shellcheck shell=bash
# shellcheck disable=SC2154,SC2016  # MAIN, SPECS_DIR, PHASES, ... come from store.sh; single quotes hold jq
# kit-status writers: init, sync, set (skills and the lead), mark (the user).

HUMAN_PHASES=" pr-open merged deployed closed "
is_phase() { [[ " ${PHASES[*]} " == *" $1 "* ]]; }

cmd_init() {
  local slug=${1:-} title=""; [[ -n "$slug" ]] || die "usage: kit-status init <slug> [--title <text>]"
  shift
  while (( $# )); do
    case "$1" in
      --title) title=${2:-}; shift 2 || die "--title needs text" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  check_slug "$slug"; [[ "$slug" != repo ]] || die "'repo' is reserved for the cross-cutting decision log"
  require_writable
  store_exists "$slug" && { echo "$slug already has a status file; left alone"; return 0; }
  local out="$CTX/init.json"
  jq -n --arg slug "$slug" --arg title "$title" --arg now "$(now_ts)" '{
    schema: 1, slug: $slug, title: $title, phase: "drafting", created: $now, updated: $now,
    milestones: [], stages: [], deployed: {}, tasks: [],
    links: {decisions_open: [], review: null, evidence: null},
    history: [{at: $now, by: "init", what: "phase", to: "drafting"}]}' > "$out"
  store_write "$slug" "$out"
  echo "tracking $slug (phase: spec drafting)"
}

# ---- sync: requirements.md "## Milestones" and plan.md "## Task index" are the authored, committed copies --
md_table() {  # stdin: markdown; $1: section → rows (header and rule dropped) as JSON arrays of trimmed cells
  awk -v h="## $1" 'BEGIN { h = tolower(h) }
    /^## / { on = (index(tolower($0), h) == 1); next }
    on && /^[ \t]*\|/ { print }' \
  | jq -Rn '[inputs | sub("^\\s*\\|"; "") | sub("\\|\\s*$"; "") | split("|") | map(gsub("^\\s+|\\s+$"; "") | gsub("[[:cntrl:]]"; " "))]
      | map(select(.[0] | test("^:?-+:?$") | not)) | .[1:]'
}
md_header() {  # stdin: markdown; $1: section → its header row, lowercased and trimmed, as a JSON array ([] with no rows)
  awk -v h="## $1" 'BEGIN { h = tolower(h) }
    /^## / { on = (index(tolower($0), h) == 1); next }
    on && /^[ \t]*\|/ { print; exit }' \
  | jq -Rn '[inputs | sub("^\\s*\\|"; "") | sub("\\|\\s*$"; "") | split("|") | map(gsub("^\\s+|\\s+$"; "") | gsub("[[:cntrl:]]"; " ") | ascii_downcase)] | .[0] // []'
}
milestone_rows() {  # stdin: md_table rows; $1: md_header JSON → milestones (id, name, target, and done_when when its column is there)
  jq -c --argjson h "$1" '($h[3] // "") as $c | map({id: .[0], name: .[1], target: (.[2] // "" | if test("^(none|tbd|-*)$"; "i") then null else . end)}
      + (if $c == "done when" then (.[3] // "" | if test("^-*$") then {} else {done_when: .} end) else {} end))'
}
task_rows() {  # stdin: md_table rows; $1: md_header JSON → tasks. The tasks.md column (last, after goal) gives tasks_md: [keys],
  # an item that isn't a box id's shape as "?<item>"; a row shorter than the header maps nothing; no column, no field.
  jq -c --argjson h "$1" "$BOXKEY_JQ"'def list: gsub(","; " ") | [splits("\\s+")] | map(select(. != "" and . != "-" and . != "none"));
    ($h | index("tasks.md")) as $tc | ($h | length) as $hl
    | map(. as $r | (if $tc != null and ($r | length) >= $hl then ($r[-1] | gsub("[*`]"; "") | list | map(boxkey // ("?" + .))) else [] end) as $m
      | {id: .[0], size: (.[1] // "" | ascii_upcase), deps: (.[2] // "" | list), milestones: (.[3] // "" | list),
         goal: (if $tc != null and ($r | length) >= $hl then .[4:-1] else .[4:] end | join("|"))}
        + (if $tc != null then {tasks_md: $m} else {} end))'
}
has_section() { grep -qiE "^## $1" ; }
sync_slug() {  # sync_slug <slug>; prints what changed. The caller holds the lock.
  local slug=$1 reqs="" plan="" ms='null' ts='null' bad t title=""
  reqs=$(spec_reqs "$slug" 2>/dev/null || true)
  plan=$(spec_cat "$slug" plan.md 2>/dev/null || true)
  title=$(sed -n 's/^# *//p' <<<"$reqs" | head -n1 | tr -d '\r')
  if [[ -n "$reqs" ]] && has_section Milestones <<<"$reqs"; then
    # The fourth column is `done when` only when its header says so; any other fourth column is ignored, as in 0.6.2.
    ms=$(md_table Milestones <<<"$reqs" | milestone_rows "$(md_header Milestones <<<"$reqs")")
    bad=$(jq -r 'map(select(.id == "" or (.name // "") == "")) | length' <<<"$ms")
    (( bad == 0 )) || die "requirements.md ## Milestones: a row is missing its id or name (columns: id | milestone | target)"
    while IFS= read -r t; do
      [[ -z "$t" ]] || valid_date "$t" || die "requirements.md ## Milestones: '$t' isn't a date (use YYYY-MM-DD, or none)"
    done < <(jq -r '.[].target // empty' <<<"$ms")
    bad=$(jq -r 'group_by(.id) | map(select(length > 1) | .[0].id) | join(" ")' <<<"$ms")
    [[ -z "$bad" ]] || die "requirements.md ## Milestones: duplicate id: $bad"
    bad=$(jq -r --arg ph " ${PHASES[*]} " 'map(select((.done_when // null) as $d | $d != null and ((($ph | split(" ") | index($d)) != null or ($d | test("^deployed:[A-Za-z0-9._-]+$"))) | not)) | "\(.id) (\(.done_when))") | join(", ")' <<<"$ms")
    [[ -z "$bad" ]] || die "requirements.md ## Milestones: 'done when' isn't allowed for: $bad. Allowed: ${PHASES[*]}, or deployed:<stage> (stage: letters, digits, . _ -); or - for none"
  fi
  if [[ -n "$plan" ]] && has_section "Task index" <<<"$plan"; then
    local hdr; hdr=$(md_header "Task index" <<<"$plan") || die "couldn't read plan.md's ## Task index header"
    bad=$(jq -r 'index("tasks.md") as $i | if $i == null or ($i >= 5 and $i == length - 1) then "" else "x" end' <<<"$hdr")
    [[ -z "$bad" ]] || die "plan.md ## Task index: the tasks.md column goes last, after goal"
    ts=$(md_table "Task index" <<<"$plan" | task_rows "$hdr") || die "couldn't read plan.md's ## Task index"
    bad=$(jq -r 'map(select(.tasks_md // [] | any(startswith("?"))) | . as $t | "\($t.id): \($t.tasks_md | map(select(startswith("?")) | .[1:]) | join(", "))") | join("; ")' <<<"$ts")
    [[ -z "$bad" ]] || die "plan.md ## Task index: a tasks.md item isn't a box id (like 2.1, T2.1 or C-26): $bad"
    jq -e 'length > 0' <<<"$ts" >/dev/null || die "plan.md ## Task index has no rows (columns: id | size | deps | milestones | goal)"
    bad=$(jq -r 'map(select(.id | test("^[A-Za-z][A-Za-z0-9._-]*$") | not) | .id) | join(" ")' <<<"$ts")
    [[ -z "$bad" ]] || die "plan.md ## Task index: bad task id: $bad"
    bad=$(jq -r 'map(select(.size | test("^[SML]$") | not) | .id) | join(" ")' <<<"$ts")
    [[ -z "$bad" ]] || die "plan.md ## Task index: size must be S, M or L for: $bad"
    bad=$(jq -r 'map(select(.goal == "") | .id) | join(" ")' <<<"$ts")
    [[ -z "$bad" ]] || die "plan.md ## Task index: no goal for: $bad"
    bad=$(jq -r 'group_by(.id) | map(select(length > 1) | .[0].id) | join(" ")' <<<"$ts")
    [[ -z "$bad" ]] || die "plan.md ## Task index: duplicate id: $bad"
    bad=$(jq -r 'map(.id) as $ids | map(. as $t | .deps[] | . as $d | select(($ids | index($d)) == null) | "\($t.id)→\($d)") | join(" ")' <<<"$ts")
    [[ -z "$bad" ]] || die "plan.md ## Task index: depends on a task that doesn't exist: $bad"
    bad=$(jq -r -L "$SLIB" 'include "view"; cycle_ids | join(" ")' <<<"$ts")
    [[ -z "$bad" ]] || die "plan.md ## Task index: dependency cycle through: $bad"
    local mids; mids=$(if [[ "$ms" != null ]]; then jq -c 'map(.id)' <<<"$ms"; else store_load "$slug" | jq -c '.milestones | map(.id)'; fi)
    bad=$(jq -r --argjson m "$mids" 'map(. as $t | .milestones[] | . as $x | select(($m | index($x)) == null) | "\($t.id)→\($x)") | join(" ")' <<<"$ts")
    [[ -z "$bad" ]] || die "plan.md ## Task index: names a milestone that isn't in requirements.md: $bad"
  fi
  store_update "$slug" sync '
    (if ($title != "" and .title == "") then .title = $title else . end)
    | (if $ms != null then
         . as $o
         | reduce ($ms[] | . as $n | ($o.milestones | map(select(.id == $n.id))[0]) as $p
                   | select($p != null and $p.target != $n.target) | {what: "target", id: .id, name: .name, from: $p.target, to: .target}) as $e (.; hist($e))
         | .milestones = ($ms | map(. as $n | ($o.milestones | map(select(.id == $n.id))[0] // {}) as $p | $n + {done_at: ($p.done_at // null)}))
       else . end)
    | (if $ts != null then
         .tasks as $old
         | ($ts | map(.id)) as $ids
         | .tasks = (($ts | map(. as $n | ($old | map(select(.id == $n.id))[0] // {status: "pending", reason: null, owner: null, branch: null, started: null, finished: null}) as $p
                       | ($p | del(.removed_from_plan, .tasks_md)) + $n))
                     + ($old | map(select((.id as $i | $ids | index($i)) == null and .status != "pending") | . + {removed_from_plan: true})))
       else . end)' \
    --arg title "$title" --argjson ms "$ms" --argjson ts "$ts"
  refresh_decision_links "$slug"
  store_load "$slug" | jq -r '"synced \(.slug): \(.milestones | length) milestones, \(.tasks | length) tasks" + (([.tasks[] | select(.removed_from_plan) | .id]) as $r | if ($r | length) > 0 then " (no longer in plan.md but already started, kept: \($r | join(" ")))" else "" end)'
}
cmd_sync() {
  local slug=${1:-}; [[ -n "$slug" ]] || die "usage: kit-status sync <slug>"
  check_slug "$slug"; require_writable; sync_slug "$slug"
}

# ---- set: pipeline transitions -----------------------------------------------------------------
set_phase() {
  local slug=$1 p=$2 cur
  is_phase "$p" || die "unknown phase '$p' (one of: ${PHASES[*]})"
  [[ "$HUMAN_PHASES" != *" $p "* ]] || die "'$p' is the user's to report, because agents never open PRs, merge or deploy. Give the user the exact command: kit-status mark $slug $p"
  cur=$(store_load "$slug" | jq -r .phase)
  [[ "$HUMAN_PHASES" != *" $cur "* ]] || die "The user marked this spec '$cur'. Only the user can move it back (kit-status mark $slug phase $p)."
  # Approval is the user's step (D-2 A). CLAUDECODE is a hint an agent session carries, not a boundary.
  if [[ -n "${CLAUDECODE:-}" ]] && [[ "$p" == approved || ( "$cur" == drafting && "$p" != drafting ) ]]; then die "Approving a spec is the user's. Give the user the exact command: kit-status mark $slug approved"; fi
  if [[ "$p" == planned ]]; then
    sync_slug "$slug" >/dev/null
    [[ "$(store_load "$slug" | jq '.tasks | length')" -gt 0 ]] || die "can't mark '$slug' planned: plan.md has no ## Task index to import (columns: id | size | deps | milestones | goal)"
  fi
  store_update "$slug" set 'if .phase == $p then . else .phase = $p | hist({what: "phase", to: $p}) end' --arg p "$p"
  echo "$slug: phase $p"
}
set_task() {
  local slug=$1 id=$2 action=${3:-} owner="" branch="" reason="" reason_file="" at; at=$(now_ts)
  shift 3 || die "usage: kit-status set <slug> task <id> start|done|block|unblock|reset [flags]"
  while (( $# )); do
    case "$1" in
      --owner) owner=${2:-}; shift 2 || die "--owner needs a value" ;;
      --branch) branch=${2:-}; shift 2 || die "--branch needs a value" ;;
      --reason) reason=${2:-}; shift 2 || die "--reason needs text" ;;
      --reason-file) reason_file=${2:-}; shift 2 || die "--reason-file needs a path" ;;
      --at) at=$(at_ts "${2:-}") || exit 2; shift 2 ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  store_load "$slug" | jq -e --arg id "$id" '.tasks | map(.id) | index($id) != null' >/dev/null \
    || die "'$slug' has no task '$id'. Tasks come from plan.md's ## Task index: run kit-status sync $slug."
  reason=$(read_text "$reason" "$reason_file") || exit 2
  case "$action" in
    block) [[ -n "${reason// /}" ]] || die "a blocked task needs a reason (--reason or --reason-file)" ;;
    start|done|unblock|reset) ;;
    *) die "unknown task action '$action' (start, done, block, unblock, reset)" ;;
  esac
  store_update "$slug" set '
    .tasks |= map(if .id != $id then . else
        (if $owner != "" then .owner = $owner else . end) | (if $branch != "" then .branch = $branch else . end)
        | if $action == "start" then .status = "in_progress" | .started = $at | .finished = null | .reason = null
          elif $action == "done" then .status = "done" | .started = (.started // $at) | .finished = $at | .reason = null
          elif $action == "block" then .status = "blocked" | .reason = $reason
          elif $action == "unblock" then .status = (if .started then "in_progress" else "pending" end) | .reason = null
          else .status = "pending" | .started = null | .finished = null | .reason = null end
      end)
    | (if $action == "start" and (.phase == "approved" or .phase == "planned") then .phase = "in-progress" | hist({what: "phase", to: "in-progress"}) else . end)
    | hist({what: "task", id: $id, action: $action})' \
    --arg id "$id" --arg action "$action" --arg owner "$owner" --arg branch "$branch" --arg reason "$reason" --arg at "$at"
  echo "$slug: $id $action"
}
cmd_set() {
  local slug=${1:-} what=${2:-}
  [[ -n "$slug" && -n "$what" ]] || die "usage: kit-status set <slug> phase|task|link|stages ..."
  check_slug "$slug"; shift 2; require_writable; store_load "$slug" >/dev/null
  case "$what" in
    phase) [[ $# -eq 1 ]] || die "usage: kit-status set <slug> phase <phase>"; set_phase "$slug" "$1" ;;
    task) [[ $# -ge 2 ]] || die "usage: kit-status set <slug> task <id> <action>"; set_task "$slug" "$@" ;;
    link)
      [[ $# -eq 2 && ( "$1" == review || "$1" == evidence ) ]] || die "usage: kit-status set <slug> link review|evidence <path>"
      store_update "$slug" set '.links[$k] = $v' --arg k "$1" --arg v "${2#"$MAIN"/}"
      echo "$slug: $1 → ${2#"$MAIN"/}" ;;
    stages)
      [[ $# -eq 1 ]] || die "usage: kit-status set <slug> stages <a,b,c>"
      store_update "$slug" set '.stages = ($s | split(",") | map(select(. != "")))' --arg s "$1"
      echo "$slug: stages $1" ;;
    *) die "unknown: kit-status set <slug> $what" ;;
  esac
}

# ---- mark: what only the user does ------------------------------------------------------------------
cmd_mark() {
  local slug=${1:-} what=${2:-} arg="" cur at; at=$(now_ts)
  [[ -n "$slug" && -n "$what" ]] || die "usage: kit-status mark <slug> approved|pr-open|merged|closed | deployed <stage> | milestone <id> | phase <phase> [--at <date>]"
  check_slug "$slug"; shift 2
  case "$what" in
    deployed|milestone|phase) arg=${1:-}; [[ -n "$arg" && "$arg" != --* ]] || die "kit-status mark $slug $what needs a value"; shift ;;
    approved|pr-open|merged|closed) ;;
    *) die "unknown mark '$what' (approved, pr-open, merged, deployed <stage>, closed, milestone <id>, phase <phase>)" ;;
  esac
  while (( $# )); do
    case "$1" in
      --at) at=$(at_ts "${2:-}") || exit 2; shift 2 ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  require_writable; store_load "$slug" >/dev/null
  case "$what" in
    approved)
      cur=$(store_load "$slug" | jq -r .phase)
      [[ "$cur" == drafting || "$cur" == approved ]] || die "$slug is already $cur; to correct it: kit-status mark $slug phase <phase you want>"
      store_update "$slug" mark '.phase = "approved" | .history += [{at: $at, by: "mark", what: "phase", to: "approved"}]' --arg at "$at"
      echo "$slug: marked approved" ;;
    pr-open|merged|closed)
      store_update "$slug" mark '.phase = $p | .history += [{at: $at, by: "mark", what: "phase", to: $p}]' --arg p "$what" --arg at "$at"
      echo "$slug: marked $what" ;;
    deployed)
      store_update "$slug" mark '.phase = "deployed" | .deployed[$s] = {at: $at} | .history += [{at: $at, by: "mark", what: "deployed", stage: $s}]' --arg s "$arg" --arg at "$at"
      echo "$slug: marked deployed to $arg" ;;
    milestone)
      store_load "$slug" | jq -e --arg m "$arg" '.milestones | map(.id) | index($m) != null' >/dev/null || die "'$slug' has no milestone '$arg'"
      store_update "$slug" mark '.milestones |= map(if .id == $m then .done_at = $at else . end) | .history += [{at: $at, by: "mark", what: "milestone", id: $m}]' --arg m "$arg" --arg at "$at"
      echo "$slug: milestone $arg done" ;;
    phase)
      is_phase "$arg" || die "unknown phase '$arg' (one of: ${PHASES[*]})"
      store_update "$slug" mark '.phase = $p | .history += [{at: $at, by: "mark", what: "phase", to: $p, correction: true}]' --arg p "$arg" --arg at "$at"
      echo "$slug: phase corrected to $arg" ;;
  esac
}
