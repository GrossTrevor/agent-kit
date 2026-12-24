# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # single quotes hold jq; PREFIX and friends are read by stage.sh and checkin.sh
# Moab's campaign: the plan the user approved (<specs>/<campaign>/campaign.md), its state (.agent/moab/<campaign>/),
# the journal, and exit criteria. A script owns the state for the same reason Hawthorne's does: the rules have to hold
# when the model doesn't. Needs lib/adapter.sh and lib/common.sh.

die() { printf 'moab: %s\n' "$*" >&2; exit 2; }
say() { printf '%s\n' "$*"; }
MB_LOCKED=""
mb_unlock() { if [[ -n "$MB_LOCKED" ]]; then kc_lock_release "$MB_LOCKED"; MB_LOCKED=""; fi; return 0; }
trap mb_unlock EXIT

mb_env() {  # sets ROOT, MAIN, SPECS, PREFIX, MB_DIR
  local marker hint; marker=$(ka_get ENABLE_MARKER); hint=$(ka_get ENABLE_HINT)
  [[ "$(ka_get MOAB_STATUS)" != off ]] || die "Moab is off in this kit (MOAB_STATUS=off in its adapter)."
  if kc_multi; then
    ROOT=$(kc_find_root "$PWD") || die "not inside a $(ka_get KIT_NAME) workspace (no $marker here or above): $hint first"
  else
    ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git repo"
    kc_find_root "$ROOT" >/dev/null || die "this repo isn't kit-enabled (no $marker): $hint first"
  fi
  MAIN=$(kc_main "$ROOT"); SPECS=$(kc_specs_dir "$MAIN"); PREFIX=$(ka_get BRANCH_PREFIX)
  MB_DIR="$MAIN/.agent/moab"
}
mb_campaign() {  # mb_campaign <name>: sets C, CD, STATE, MDFILE, JOURNAL
  C=${1:-}; [[ "$C" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "a campaign name is lowercase letters, digits and dashes, like 'checkout-rework'"
  CD="$MB_DIR/$C"; STATE="$CD/campaign.json"; MDFILE="$MAIN/$SPECS/$C/campaign.md"; JOURNAL="$CD/campaign-journal.md"
}
mb_need_state() { [[ -f "$STATE" ]] || die "no campaign $C here yet: write $SPECS/$C/campaign.md with /moab plan, then: moab init $C"; }
mb_refuse_if_agent() {
  [[ -z "${CLAUDECODE:-}" ]] || die "The user runs this from their own shell. Give the user the exact command: moab $1"
}
mb_require_main() {
  is_linked_worktree "$PWD" && die "this is an agent worktree. Only the lead in the main checkout records campaign state: put this in your final message."
  return 0
}
mb_ts() { jq -rn --argjson t "$(kc_now)" '$t | todate'; }
mb_sha() { if [[ -f "$MDFILE" ]]; then sha256sum "$MDFILE" | cut -d' ' -f1; else echo ""; fi; }
st() { jq "$@" "$STATE"; }
mb_lock() {
  local i; mkdir -p "$CD"
  for (( i = 0; i < 100; i++ )); do kc_lock_try "$CD/.lock" && { MB_LOCKED="$CD/.lock"; return 0; }; sleep 0.1; done  # lib/common.sh
  die "the campaign's state is locked ($CD/.lock): another moab command is running. If none is, remove it: $(kc_lock_remove_cmd "$CD/.lock")"
}
mb_update() {  # mb_update <jq filter> [jq args...]: under the lock. The filter sees $now (epoch) and note(text).
  local filter=$1 tmp; shift
  mb_lock; tmp=$(mktemp "$CD/.tmp.XXXXXX")
  if jq --argjson now "$(kc_now)" "$@" "def note(\$t): .log += [{at: \$now, text: \$t}]; $filter" "$STATE" > "$tmp" && [[ -s "$tmp" ]]; then
    mv "$tmp" "$STATE"
  else rm -f "$tmp"; mb_unlock; die "couldn't update $STATE (a bug: the state is unchanged)"; fi
  mb_unlock; mb_render
}
mb_view() {  # mb_view <filter: view|render|line|report_lines>
  jq -r -L "$CORE_HOME/lib/moab" --argjson now "$(kc_now)" --arg sha "$(mb_sha)" --argjson approved "$(kc_approved_runs "$MAIN" "$STATE")" \
    "include \"view\"; $1" "$STATE"
}
mb_render() { mb_view render > "$CD/status.md.tmp" 2>/dev/null && mv "$CD/status.md.tmp" "$CD/status.md"; rm -f "$CD/status.md.tmp"; }

# ---- campaign.md -------------------------------------------------------------------------------------------------
# The plan is prose for the user and structure for this script: these headings, these bullet labels. /moab plan writes it.
mb_parse() {  # mb_parse < campaign.md → JSON
  jq -Rs '
    def trim: sub("^\\s+"; "") | sub("\\s+$"; "");
    def secname: ascii_downcase | trim
      | if startswith("goal") then "goal" elif startswith("definition of done") or . == "done" then "done"
        elif startswith("scope") then "limits" elif startswith("budget") then "budget" elif startswith("option") then "options"
        elif startswith("stage") then "stages" elif startswith("risk") then "risks" elif startswith("rollback") then "rollback"
        elif startswith("delegation") then "delegation" elif startswith("decision") then "decisions" else "other:" + . end;
    def bullets: [.[] | select(test("^\\s*[-*] ")) | sub("^\\s*[-*] +"; "") | trim];
    def kv: [.[] | select(test("^\\s*[-*]?\\s*[A-Za-z_ ]+\\s*[:=]")) | sub("^\\s*[-*]?\\s*"; "")
             | capture("^(?<k>[A-Za-z_ ]+?)\\s*[:=]\\s*(?<v>.*)$") | {key: (.k | ascii_downcase | gsub(" "; "_")), value: (.v | trim)}] | from_entries;
    def num: if . == null or . == "" then null else (sub("^\\$"; "") | sub("\\s.*$"; "") | tonumber? // "bad") end;
    split("\n")
    | reduce .[] as $l ({title: null, sec: null, sections: {}, stages: []};
        if .title == null and ($l | test("^# ")) then .title = ($l | sub("^# +"; "") | sub("^[Cc]ampaign: *"; "") | trim)
        elif ($l | test("^## ")) then .sec = ($l | sub("^## +"; "") | secname)
        elif .sec == "stages" and ($l | test("^### ")) then .stages += [{head: ($l | sub("^### +"; "") | trim), lines: []}]
        elif .sec == "stages" and (.stages | length) > 0 then .stages[-1].lines += [$l]
        elif .sec != null then .sections[.sec] = ((.sections[.sec] // []) + [$l])
        else . end)
    | .sections as $s
    | ($s.budget // [] | kv) as $b
    | {
        title,
        sections: ($s | keys),
        goal: (($s.goal // []) | join("\n") | trim), done: (($s.done // []) | join("\n") | trim),
        limits: (($s.limits // []) | join("\n") | trim), risks: (($s.risks // []) | join("\n") | trim),
        rollback: (($s.rollback // []) | join("\n") | trim), delegation: (($s.delegation // []) | join("\n") | trim),
        decisions: (($s.decisions // []) | join("\n") | trim),
        budget: {days: ($b.days | num), hours: (($b.hours_a_night // $b.hours) | num),
                 usd_night: (($b.usd_a_night // $b.usd_per_night) | num), usd_total: ($b.usd_total | num)},
        options: (($s.options // []) | kv),
        stages: [.stages[] | (.head | capture("^(?<id>[A-Za-z][A-Za-z0-9-]*)\\s*[:.—-]+\\s*(?<title>.*)$") // {id: null, title: .}) as $h
          | .lines as $ls
          | ([$ls | to_entries[] | select(.value | test("^\\s*[-*]\\s*exit criteria\\s*:"; "i")) | .key] | first) as $ex
          | {id: $h.id, title: ($h.title | trim),
             covers: ([$ls[] | select(test("^\\s*[-*]\\s*covers\\s*:"; "i")) | sub("^\\s*[-*]\\s*covers\\s*:\\s*"; ""; "i")] | first // ""
                      | split(";") | map(trim | select(. != "")
                      | if test(":") then {slug: (split(":")[0] | trim), tasks: (split(":")[1] | trim | [splits("[ ,]+")] | map(select(. != "")))}
                        else {slug: ., tasks: null} end)),
             deps: ([$ls[] | select(test("^\\s*[-*]\\s*depends on\\s*:"; "i")) | sub("^\\s*[-*]\\s*depends on\\s*:\\s*"; ""; "i")] | first // ""
                    | [splits("[ ,]+")] | map(select(. != "" and (ascii_downcase != "none")))),
             stack: [$ls[] | select(test("^[-*]\\s*stack\\s*:"; "i")) | sub("^[-*]\\s*stack\\s*:\\s*"; ""; "i") | trim | . as $t
                     | [splits("\\s+")] as $w
                     | if ($w | length) == 3 and $w[1] == "on" and ($w[0] | test("^[a-z0-9][a-z0-9._-]*$")) and ($w[2] | test("^[a-z0-9][a-z0-9._-]*$"))
                       then {slug: $w[0], on: $w[2]} else {bad: $t} end],
             exit: (if $ex == null then [] else [$ls[($ex + 1):][] | select(test("^\\s{2,}[-*] ")) | sub("^\\s+[-*] +"; "") | trim] end)}]
      }'
}
mb_lint_json() {  # stdin: mb_parse's JSON → one problem a line (empty: fine)
  jq -r --argjson maxun "$(ka_get MOAB_MAX_UNATTENDED_NIGHTS)" '
    def need($k; $what): if (.[$k] // "") == "" then "missing: a ## \($what) section" else empty end;
    (if (.title // "") == "" then "missing: a # title line" else empty end),
    need("goal"; "Goal"), need("done"; "Definition of done (measurable)"), need("limits"; "Scope limits"),
    need("risks"; "Risks (the risk register)"), need("rollback"; "Rollback plan"), need("delegation"; "Delegation"),
    (if (.sections | index("decisions")) == null then "missing: a ## Decisions up front section (\"None\" is fine)" else empty end),
    (if (.delegation | test("(^|\\n)#+ *may decide"; "i") | not) or (.delegation | test("(^|\\n)#+ *must park"; "i") | not)
     then "Delegation needs ### May decide and ### Must park" else empty end),
    (if (.budget.days | type) != "number" or .budget.days < 1 then "Budget needs \"- Days: <n>\", the calendar days" else empty end),
    (if (.budget.hours | type) != "number" or .budget.hours <= 0 then "Budget needs \"- Hours a night: <n>\"" else empty end),
    (if (.budget.usd_night != null and (.budget.usd_night | type) != "number") or (.budget.usd_total != null and (.budget.usd_total | type) != "number")
     then "Budget: USD a night and USD total must be numbers" else empty end),
    (.options | to_entries[] | select(.key | ascii_downcase != "unattended_nights") | "unknown option \(.key): the only one is UNATTENDED_NIGHTS"),
    (.options.unattended_nights // .options.UNATTENDED_NIGHTS // "1" | tostring) as $u
    | (if ($u | test("^[12]$") | not) then "UNATTENDED_NIGHTS must be 1 or 2: never more than 2 nights without a check-in"
       elif ($u | tonumber) > $maxun then "UNATTENDED_NIGHTS=\($u) is more than this kit allows (MOAB_MAX_UNATTENDED_NIGHTS=\($maxun))" else empty end),
    (if (.stages | length) == 0 then "Stages: at least one ### S1: <title>" else empty end),
    ([.stages[].id] | group_by(.) | map(select(length > 1) | .[0]) | .[] | "stage \(.) appears twice"),
    (. as $c | .stages | to_entries[] | .key as $i | .value
      | (if .id == null then "stage \"\(.title)\": its heading must be ### <id>: <title>" else empty end),
        (if (.covers | length) == 0 then "\(.id): needs \"- Covers: <spec>\" (or <spec>: T1 T2)" else empty end),
        (if (.exit | length) == 0 then "\(.id): needs \"- Exit criteria:\" with at least one indented bullet" else empty end),
        (.deps[] as $d | if ([$c.stages[:$i][].id] | index($d)) == null then "\(.id) depends on \($d), which is not an earlier stage" else empty end),
        ([.covers[].slug] as $cv | .id as $sid | (.stack // []) as $st
         | ($st | map(select(.bad == null)) | map({(.slug): .on}) | add // {}) as $on
         | ($st | length) as $n
         | $st | to_entries[] | .key as $k | .value as $e
         | if $e.bad != null then "\($sid): Stack: \($e.bad): needs <spec> on <spec>"
           else $e.slug as $a | $e.on as $b | "\($sid): Stack: \($a) on \($b): " as $p
             | ($st[:$k] | map(.slug)) as $before
             | ([$a, $b] | unique | .[] | select(. as $x | ($cv | index($x)) == null) | $p + "\(.) isn'"'"'t in Covers"),
               (if $a == $b then $p + "a spec can'"'"'t stack on itself" else empty end),
               (if ($before | index($a)) != null then $p + "\($a) is stacked twice" else empty end),
               (if ($cv | index($a)) != null and ($cv | index($b)) != null and ($cv | index($b)) > ($cv | index($a))
                then $p + "\($b) comes after \($a) in Covers" else empty end),
               (if $a != $b then
                  ([limit($n + 1; $a | recurse($on[.]; . != null))] | .[1:]) as $path
                  | if ($path | index($a)) != null then
                      ([$st | to_entries[] | select(.value.slug as $x | $x == $a or ($path | index($x)) != null) | .key] | min) as $first
                      | if $first == $k then $p + "a cycle" else empty end
                    else empty end
                else empty end)
           end))'
}

# ---- state -------------------------------------------------------------------------------------------------------
mb_stage_fields() {  # stdin: parsed JSON → the stages as the state keeps them
  jq -c '[.stages[] | {id, title, covers, deps, stack: [(.stack // [])[] | {slug, on}], exit: [.exit | to_entries[] | {n: (.key + 1), text: .value, result: null, note: null}],
     status: "pending", run: null, from: null, branches: [], prepped_at: null, started_at: null, finished_at: null,
     merged_at: null, outcome: null, parked_resolved: false}]'
}
cmd_init() {
  mb_campaign "${1:-}"; mb_require_main
  [[ ! -f "$STATE" ]] || die "campaign $C already exists. After editing campaign.md: moab approve $C"
  [[ -f "$MDFILE" ]] || die "no $SPECS/$C/campaign.md: write it with /moab plan first"
  local parsed problems; parsed=$(mb_parse < "$MDFILE") || die "couldn't read $MDFILE"
  problems=$(mb_lint_json <<<"$parsed")
  [[ -z "$problems" ]] || { printf '%s\n' "$problems" | sed 's/^/FAIL  /'; die "campaign.md isn't complete yet. Fix it, then: moab init $C"; }
  mkdir -p "$CD"
  jq -n --argjson p "$parsed" --argjson stages "$(mb_stage_fields <<<"$parsed")" --argjson now "$(kc_now)" '
    {schema: 1, name: $ARGS.named.c, title: $p.title, created: $now, status: "draft", approved: null, started: null,
     budget: $p.budget, options: {unattended_nights: (($p.options.unattended_nights // $p.options.UNATTENDED_NIGHTS // "1") | tonumber)},
     stages: $stages, checkins: [], preflight: [], replans: [], closed_at: null,
     log: [{at: $now, text: "campaign created from campaign.md"}]}' --arg c "$C" > "$STATE" || die "couldn't write $STATE"
  [[ -f "$JOURNAL" ]] || printf '# Campaign journal: %s\n\nDecisions, lessons, dead ends, quirks and follow-ups, oldest first. Every stage reads this before its first task.\n\n' "$(jq -r .title "$STATE")" > "$JOURNAL"
  mb_render
  say "campaign $C: $(st '.stages | length') stages, $(st -r '.budget.days') days. Next, from your own shell: moab approve $C"
}
cmd_lint() {
  mb_campaign "${1:-}"
  [[ -f "$MDFILE" ]] || die "no $SPECS/$C/campaign.md yet"
  local problems; problems=$(mb_parse < "$MDFILE" | mb_lint_json) || die "couldn't read $MDFILE"
  if [[ -z "$problems" ]]; then say "campaign.md: complete"; return 0; fi
  printf '%s\n' "$problems" | sed 's/^/FAIL  /'; exit 1
}
cmd_approve() {
  mb_campaign "${1:-}"; mb_need_state; mb_refuse_if_agent "approve $C"
  [[ "$(st -r .status)" != closed ]] || die "campaign $C is closed"
  local parsed problems open
  parsed=$(mb_parse < "$MDFILE") || die "couldn't read $MDFILE"
  problems=$(mb_lint_json <<<"$parsed")
  [[ -z "$problems" ]] || { printf '%s\n' "$problems" | sed 's/^/FAIL  /'; die "campaign.md isn't complete: nothing is approved"; }
  # Up-front decisions are up front: none may still be open when the campaign is approved.
  open=$("$CORE_HOME/bin/kit-status" decision list "$C" --open 2>/dev/null | grep -E '^[^ ]+ +D-[0-9]+' || true)
  [[ -z "$open" ]] || die "the campaign's decisions aren't all answered yet ($(wc -l <<<"$open" | tr -d ' ') open): /decide $C first"
  # Stages that have started keep their record and their definition; the others take campaign.md's.
  local merged
  merged=$(jq -c --argjson new "$(mb_stage_fields <<<"$parsed")" '
    .stages as $old
    | ($old | map(select(.status != "pending" and .status != "prepped")) | map({(.id): .}) | add // {}) as $kept
    | [$new[] | . as $n | ($kept[$n.id] // (($old[] | select(.id == $n.id)) // null)) as $o
       | if $kept[$n.id] then $kept[$n.id]
         elif $o != null and ($o | {covers, deps, stack: (.stack // []), exit: [.exit[].text], title}) == ($n | {covers, deps, stack: (.stack // []), exit: [.exit[].text], title}) then $o
         else $n end]
    | . as $stages
    | {stages: $stages,
       dropped: [$old[] | select(.status != "pending" and .status != "prepped") | .id | select(([$stages[].id] | index(.)) == null)],
       changed: [$new[] | . as $n | select(any($old[]; .id == $n.id and .status != "pending" and .status != "prepped") | not)
                 | select((any($old[]; .id == $n.id and (({covers, deps, stack: (.stack // []), exit: [.exit[].text], title}) == ($n | {covers, deps, stack: (.stack // []), exit: [.exit[].text], title})))) | not) | .id]}' "$STATE")
  [[ "$(jq '.dropped | length' <<<"$merged")" == 0 ]] || die "campaign.md drops $(jq -r '.dropped | join(", ")' <<<"$merged"), which already ran: a stage's record stays"
  local was changed; was=$(st -r '.approved.sha // ""'); changed=$(jq -r '.changed | join(", ")' <<<"$merged")
  mb_update '.stages = $m.stages | .title = $p.title | .budget = $p.budget
    | .options.unattended_nights = (($p.options.unattended_nights // $p.options.UNATTENDED_NIGHTS // "1") | tonumber)
    | .approved = {sha: $sha, at: $now} | .status = (if .status == "draft" then "approved" else .status end)
    | (if $was != "" and $changed != "" then .replans += [{at: $now, stages: ($changed | split(", "))}] | note("re-planned: \($changed)") else . end)
    | note("campaign.md approved by the user")' \
    --argjson m "$merged" --argjson p "$parsed" --arg sha "$(mb_sha)" --arg was "$was" --arg changed "$changed"
  if [[ -n "$was" && -n "$changed" ]]; then say "approved, re-planned: $changed"; else say "approved: campaign $C, $(st '.stages | length') stages"; fi
  say "Prepare the first stage at a check-in: /moab checkin $C"
}

# ---- journal and exit criteria: what a stage's lead may write --------------------------------------------------
cmd_journal() {
  mb_campaign "${1:-}"; mb_need_state; shift
  if (( $# == 0 )); then cat "$JOURNAL"; return 0; fi
  [[ "${1:-}" == add ]] || die "usage: moab journal <campaign> [add decision|lesson|dead-end|quirk|follow-up --text <t> | --file <f>]"
  local kind=${2:-} text="" stage; shift 2 || die "usage: moab journal <campaign> add <kind> --text <t>"
  case "$kind" in decision|lesson|dead-end|quirk|follow-up) ;; *) die "a journal entry is a decision, lesson, dead-end, quirk or follow-up" ;; esac
  while (( $# )); do
    case "$1" in
      --text) text=${2:-}; shift 2 || die "--text needs a value" ;;
      --file) [[ -f "${2:-}" ]] || die "--file: no such file"; text=$(cat "$2"); shift 2 ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  text=$(tr '\n' ' ' <<<"$text" | sed -E 's/[[:space:]]+$//')
  [[ -n "$text" ]] || die "an empty entry says nothing"
  mb_require_main
  stage=$(st -r '[.stages[] | select(.status == "running") | .id] | first // "check-in"')
  mb_lock; printf -- '- %s [%s] **%s:** %s\n' "$(mb_ts | cut -c1-16)" "$stage" "$kind" "$text" >> "$JOURNAL"; mb_unlock
  mb_update '.journal_entries = ((.journal_entries // 0) + 1)'
  say "journal: $kind recorded ($stage)"
}
cmd_exit() {  # moab exit <campaign> <stage> <n|all> pass|fail [--note <t>]
  mb_campaign "${1:-}"; mb_need_state
  local stage=${2:-} n=${3:-} result=${4:-} note=""; shift 4 2>/dev/null || die "usage: moab exit <campaign> <stage> <n|all> pass|fail [--note <t>]"
  while (( $# )); do case "$1" in --note) note=${2:-}; shift 2 || die "--note needs text" ;; *) die "unknown argument: $1" ;; esac; done
  [[ "$result" == pass || "$result" == fail ]] || die "a criterion is pass or fail"
  st -e --arg s "$stage" 'any(.stages[]; .id == $s)' >/dev/null || die "no stage $stage in $C"
  [[ "$n" == all || "$n" =~ ^[1-9][0-9]*$ ]] || die "the criterion is its number, or all"
  [[ "$n" == all ]] || st -e --arg s "$stage" --argjson n "$n" '.stages[] | select(.id == $s) | .exit | any(.n == $n)' >/dev/null || die "$stage has no exit criterion $n"
  mb_require_main
  mb_update '(.stages[] | select(.id == $s) | .exit[] | select($n == "all" or (.n | tostring) == $n)) |= (.result = $r | .note = (if $t == "" then .note else $t end))
    | note("\($s) exit \($n): \($r)")' --arg s "$stage" --arg n "$n" --arg r "$result" --arg t "$note"
  say "$stage exit $n: $result"
}
