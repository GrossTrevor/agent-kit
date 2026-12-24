# shellcheck shell=bash
# shellcheck disable=SC2016  # single quotes hold jq and markdown
# The daily check-in, status and close. The check-in prints what the script knows; /moab checkin walks the user
# through it and records the verdict. Needs campaign.sh and stage.sh.

mb_section() {  # mb_section <file> <heading>: one "## heading" section of a markdown file, heading excluded
  awk -v h="## $2" '$0 == h {on = 1; next} on && /^## / {exit} on' "$1" 2>/dev/null
}
# The questions still open in the specs a stage covered. A follow-up that blocks nothing is still the user's to answer,
# and the run's own lists (parked, decided for you) never show it.
mb_open_questions() {  # mb_open_questions <stage>
  local slug any=0 lines
  while IFS= read -r slug; do
    [[ -n "$slug" ]] || continue
    lines=$( (cd "$MAIN" && "$CORE_HOME/bin/kit-status" decision list "$slug" --open --json) 2>/dev/null \
      | jq -r '.[]? | "- \(.spec) \(.id): \(.question) [blocks: \(.blocks | join(" "))]"' 2>/dev/null)
    [[ -z "$lines" ]] || { printf '%s\n' "$lines"; any=1; }
  done < <(st -r --arg s "$1" '[.stages[] | select(.id == $s) | .covers[].slug] | unique | .[]')
  (( any )) || say "Nothing open."
}
# What a stage's night filed for later: backlog entries above the mark in its run file (R23). Quiet on any failure.
mb_filed_later() {  # mb_filed_later <run json>
  local mark bl lines
  mark=$(jq -r '.backlog_at_start | if type == "number" and . == floor and . >= 0 then tostring else empty end' "$1" 2>/dev/null) || mark=""
  if [[ ! "$mark" =~ ^[0-9]+$ ]]; then say "Not recorded for this run."; return 0; fi
  bl=$( (cd "$MAIN" && "$CORE_HOME/bin/kit-status" backlog list --status all --json) 2>/dev/null) || bl=""
  lines=$(jq -r --argjson m "$mark" '[.[]? | select(.num > $m)] | sort_by(.num) | .[] | "- B-\(.num) (\(.kind)): \(.title)"' <<<"$bl" 2>/dev/null) || lines=""
  if [[ -z "$lines" ]]; then say "Nothing was filed for later."
  else printf '%s\n' "$lines"; say 'Look at them with `kit-status backlog list`.'; fi
  return 0
}
mb_last_finished() { st -r '[.stages[] | select(.finished_at != null)] | sort_by(.finished_at) | last | .id // empty'; }

cmd_checkin() {
  mb_campaign "${1:-}"; mb_need_state; shift
  if [[ "${1:-}" == --record ]]; then shift; mb_checkin_record "$@"; return; fi
  [[ -z "${1:-}" ]] || die "usage: moab checkin <campaign> [--record --verdict on-track|at-risk|off-track --why <text>|--why-file <f> [--merged S1,S2]]"
  mb_require_main; mb_sync
  local v last rj rep since
  v=$(mb_view view); last=$(mb_last_finished)
  say "# Check-in: $(st -r .title) ($C), day $(jq -r .day <<<"$v") of $(jq -r .days_budget <<<"$v")  [Moab is experimental]"
  say ""
  if [[ -n "$last" ]]; then
    rj=$(mb_run_json "$(st -r --arg s "$last" '.stages[] | select(.id == $s) | .run')"); rep=$(st -r --arg s "$last" '.stages[] | select(.id == $s) | .outcome.report')
    say "## Last night: $last, $(st -r --arg s "$last" '.stages[] | select(.id == $s) | .title')"
    say ""
    st -r --arg s "$last" '.stages[] | select(.id == $s) | .outcome | "- \(.done)/\(.total) tasks done, \(.parked) parked; stopped: \(.stop_reason); spend $\((.spent_usd * 100 | round) / 100); \((.used_seconds / 3600 * 10 | round) / 10)h used"'
    say "- Hawthorne's report: \`$rep\`"
    say ""
    say "## Parked: walk the user through each (/decide where there's a decision)"; say ""
    jq -r '[.tasks[] | select(.status == "parked")] | if length == 0 then "Nothing parked." else .[] | "- \(.slug) \(.id): \(.goal). \(.parked.waiting // "see the report")" end' "$rj"
    say ""
    say "## Decided for the user: confirm or reverse each"; say ""
    jq -r 'if (.decisions | length) == 0 then "Nothing was decided." else .decisions[] | "- \(.slug) \(.d) (\(.risk // "risk not recorded")): option \(.option). \(.why) To reverse: \(.reverse)" end' "$rj"
    say ""
    say "## Still open: questions in $last's specs (/decide, even when they block nothing)"; say ""
    mb_open_questions "$last"
    say ""
    say "## Filed for later: $last's night"; say ""
    mb_filed_later "$rj"
    say ""
    say "## Exit criteria"; say ""
    st -r --arg s "$last" '.stages[] | select(.id == $s) | .exit[] | "- \(.n). \(.text): \(.result // "not checked")\(if .note then " (\(.note))" else "" end)"'
    say ""
    say "## Morning actions, from Hawthorne's report"; say ""
    mb_section "$MAIN/$rep" "Morning actions" | sed '/^$/N;/^\n$/D'
  else
    say "No stage has run yet."
  fi
  say ""
  say "## Reviews to merge"; say ""
  st -r '[.stages[] | select(.status == "finished" and .merged_at == null)] | if length == 0 then "None waiting." else .[] | "- \(.id): \([.branches[].branch] | join(", ")). Once it is merged into the base, Moab sees it in git; record a squash or rebase merge with the verdict: --merged \(.id)" end'
  say ""
  since=$(st -r '([.checkins[]?.at] + [.approved.at] | map(select(. != null)) | max) // 0 | todate')
  say "## Journal since the last check-in"; say ""
  awk -v since="${since:0:16}" '/^- [0-9]{4}-/ && $2 >= since' "$JOURNAL" | grep . || say "Nothing new."
  say ""
  say "## Preflight failures since the last check-in"; say ""
  st -r --argjson k "$(st -r '([.checkins[]?.at] + [.approved.at] | map(select(. != null)) | max) // 0')" \
    '[.preflight[] | select(.at >= $k and (.ok | not))] | if length == 0 then "None." else .[] | "- \(.at | todate) \(.stage): \([.lines[] | select(startswith("FAIL"))] | join("; "))" end'
  say ""
  say "## Course check"; say ""
  jq -r '"- Progress: \(.stages_done)/\(.stages_total) stages done; day \(.day) of \(.days_budget)",
    "- Spend: $\((.spent_usd * 100 | round) / 100)\(if .usd_total then " of $\(.usd_total)" else "" end)\(if .stages_done > 0 then ", about $\((.spent_usd / .stages_done * 100 | round) / 100) a stage" else "" end)",
    "- Forecast finish: \(.forecast.date // "-") (\(.forecast.basis))\(if .over_budget then ". PAST THE DAY BUDGET: propose a re-plan" else "" end)"' <<<"$v"
  st -r --arg c "$C" '[.stages[] | select(.status != "finished")] | if length == 0 then "- Remaining stages: none. Close it: /moab close \($c)" else "- Remaining stages:", (.[] | "  - \(.id) \(.title) (covers \([.covers[] | .slug + (if .tasks then ": " + (.tasks | join(" ")) else "" end)] | join("; ")); depends on \(if (.deps | length) == 0 then "nothing" else .deps | join(", ") end))") end'
  if [[ -n "$last" ]] && [[ "$(st -r --arg s "$last" '.stages[] | select(.id == $s) | (.outcome.parked > 0) or any(.exit[]; .result != "pass")')" == true ]]; then
    say "- $last didn't finish clean: check the stages after it still make sense, and propose a re-plan of campaign.md if not"
  fi
  [[ -z "$(awk -v since="${since:0:16}" '/\*\*(lesson|dead-end):\*\*/ && $2 >= since' "$JOURNAL")" ]] \
    || say "- New lessons or dead ends above: weigh them against the remaining stages"
  say ""
  say "## Tonight"; say ""
  local next deps; next=$(mb_next_stage)
  if [[ -z "$next" ]]; then say "Every stage has finished: /moab close $C"
  else
    deps=$(mb_deps_state "$next")
    case "$deps" in
      ok) say "- Next: $next, from the base. Prepare it: moab prep $C" ;;
      stack\ *) say "- Next: $next. It depends on ${deps#stack }, which isn't merged: merge that first, or stack $next on it: moab prep $C --stack" ;;
      no\ *) say "- Next: $next can't start yet: ${deps#no }" ;;
    esac
    if [[ "$(st -r .options.unattended_nights)" == 2 ]]; then
      local why; why=$(mb_unattended_ok)
      if [[ -z "$why" ]]; then say "- UNATTENDED_NIGHTS=2: tomorrow may skip its check-in if tonight is clean too"
      else say "- UNATTENDED_NIGHTS=2, but the next night needs a check-in: $(tr '\n' ';' <<<"$why" | sed 's/;$//; s/;/; /g')"; fi
    fi
  fi
  say ""
  say "Then record the verdict: moab checkin $C --record --verdict on-track|at-risk|off-track --why '<one line>'|--why-file <f> [--merged <stages>]"
}
mb_checkin_record() {
  local verdict="" why="" wf="" merged="" has_why=0 has_wf=0
  while (( $# )); do
    case "$1" in
      --verdict) verdict=${2:-}; shift 2 || die "--verdict needs a value" ;;
      --why) why=${2:-}; has_why=1; shift 2 || die "--why needs text" ;;
      --why-file) wf=${2:-}; has_wf=1; shift 2 || die "--why-file needs a path" ;;
      --merged) merged=${2:-}; shift 2 || die "--merged needs stage ids" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  case "$verdict" in on-track|at-risk|off-track) ;; *) die "--verdict is on-track, at-risk or off-track" ;; esac
  (( has_why && has_wf )) && die "--why and --why-file are alternatives: give one"
  if (( has_wf )); then
    [[ -n "$wf" ]] || die "--why-file needs a path"
    [[ -f "$wf" && -r "$wf" ]] || die "--why-file: can't read $wf"
    # Command substitution drops trailing newlines; a newline left inside is a second line.
    why=$(<"$wf")
    [[ "$why" != *$'\n'* ]] || die "--why-file: one line on why, not several"
    [[ "$why" == *[![:space:]]* ]] || why=""
  fi
  [[ -n "$why" ]] || die "--why or --why-file: one line on why"
  mb_require_main; mb_sync
  local m; for m in ${merged//,/ }; do
    st -e --arg m "$m" 'any(.stages[]; .id == $m and .status == "finished")' >/dev/null || die "--merged $m: no finished stage $m"
  done
  mb_update '.checkins += [{at: $now, verdict: $v, why: $w, merged: ($m | split(",") | map(select(. != "")))}]
    | (.stages[] | select(.id as $i | $m | split(",") | index($i))) |= (.merged_at = $now)
    | (.stages[] | select(.status == "finished")) |= (.parked_resolved = true)
    | note("check-in: \($v)")' --arg v "$verdict" --arg w "$why" --arg m "$merged"
  say "$C: ${verdict//-/ }: $why"
}

cmd_status() {
  mb_campaign "${1:-}"; mb_need_state; shift
  [[ -f "$STATE" ]] && ! is_linked_worktree "$PWD" && mb_sync
  case "${1:-}" in
    --json) mb_view view ;;
    --line) mb_view line ;;
    "") mb_view render ;;
    *) die "usage: moab status <campaign> [--json|--line]" ;;
  esac
}

# ---- close: the final report, the lessons to keep, the archive -------------------------------------------------
mb_fu_locale() {  # a UTF-8 locale this machine really has; prints nothing when there is none
  local mb_fu_l mb_fu_n
  for mb_fu_l in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
    # bash counts é as one character only if the locale loaded; a missing one warns and counts bytes.
    mb_fu_n=$({ LC_ALL=$mb_fu_l "$BASH" -c 'echo "${#1}"' _ é; } 2>/dev/null)
    [[ "$mb_fu_n" != 1 ]] || { printf '%s' "$mb_fu_l"; return 0; }
  done
}
# The journal's follow-ups, filed in the backlog once each. MB_FILED: the final report's lines.
# A source names its journal line, so an entry that was filed but not recorded (a crash in between) is found again.
mb_file_followups() {
  local mb_fu_rows mb_fu_row mb_fu_n mb_fu_src mb_fu_bl mb_fu_id mb_fu_title mb_fu_txt mb_fu_out mb_fu_loc mb_fu_max=1000
  MB_FILED=""
  mb_fu_rows=$(jq -Rnc --arg c "$C" '[inputs] | to_entries[] | (.key + 1) as $n | .value
    | capture("^- [^ ]+ \\[(?<s>[^\\]]+)\\] \\*\\*follow-up:\\*\\* (?<text>.*\\S.*)$")
    | {n: $n, src: "campaign \($c) journal line \($n) (\(.s))", text}' < "$JOURNAL") || die "not closed: couldn't read $JOURNAL, so nothing was filed"
  [[ -n "$mb_fu_rows" ]] || return 0
  # backlog add limits a title to 120 of the locale's characters. With no UTF-8 locale those are bytes, so cut by bytes.
  mb_fu_loc=$(mb_fu_locale)
  [[ -n "$mb_fu_loc" ]] || mb_fu_max=90
  mb_fu_txt=$(mktemp "$CD/.followup.XXXXXX") || die "not closed: couldn't make a scratch file in $CD, so nothing was filed"
  while IFS= read -r mb_fu_row; do
    mb_fu_title=""
    mb_fu_n=$(jq -r .n <<<"$mb_fu_row") && mb_fu_src=$(jq -r .src <<<"$mb_fu_row") \
      && mb_fu_id=$(st -r --arg n "$mb_fu_n" '.closed_items[$n] // empty') \
      || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "couldn't read the journal line or the state"
    mb_fu_bl=$( (cd "$MAIN" && "$CORE_HOME/bin/kit-status" backlog list --status all --json </dev/null) 2>/dev/null) \
      || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "couldn't list the backlog (kit-status backlog list says why)"
    if [[ -z "$mb_fu_id" ]]; then
      mb_fu_id=$(jq -r --arg s "$mb_fu_src" '[.[] | select(.source == $s) | .id] | first // empty' <<<"$mb_fu_bl") \
        || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "couldn't parse the backlog list"
      if [[ -z "$mb_fu_id" ]]; then
        # The title is settled before the add: backlog add refuses a repeated one (whatever its case or spacing), its
        # own field separator and an empty one, and any of those would block every later close.
        mb_fu_title=$(printf '%s\n%s\n' "$mb_fu_row" "$mb_fu_bl" | jq -rn --argjson max "$mb_fu_max" '
          def norm: ascii_downcase | gsub("\\s+"; " ") | sub("^ "; "") | sub(" $"; "");
          input as $r | [input[] | .title | norm] as $have
          | ($r.text | gsub("[[:cntrl:]]"; " ") | gsub(" · \\*\\*"; " - **") | sub("(?<a>\\.)\\s.*$"; .a)
             | .[:80] | until(utf8bytelength <= $max; .[:-1]) | sub("\\s+$"; "")
             | if test("\\S") then . else "journal line \($r.n)" end) as $t
          | first(($t, "\($t) (journal line \($r.n))", (range(2; ($have | length) + 3) | "\($t) (journal line \($r.n), \(.))"))
              | select(norm as $x | $have | index([$x]) | not))') \
          || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "couldn't make a title"
        # A line starting "### " would split the backlog entry.
        jq -r '.text | sub("^### "; " ### ")' <<<"$mb_fu_row" > "$mb_fu_txt" \
          || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "couldn't write $mb_fu_txt"
        mb_fu_out=$( (cd "$MAIN" && LC_ALL=${mb_fu_loc:-C} "$CORE_HOME/bin/kit-status" backlog add --kind follow-up \
            --title "$mb_fu_title" --text-file "$mb_fu_txt" --source "$mb_fu_src" --by moab </dev/null) 2>&1) \
          && [[ "$mb_fu_out" =~ (B-[0-9]+)\ added ]] \
          || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "$mb_fu_out"
        mb_fu_id=${BASH_REMATCH[1]}
      fi
      # mb_update doesn't report a failed write, so read the record back.
      (mb_update '.closed_items = ((.closed_items // {}) + {($n): $id})' --arg n "$mb_fu_n" --arg id "$mb_fu_id")
      [[ "$(st -r --arg n "$mb_fu_n" '.closed_items[$n] // empty')" == "$mb_fu_id" ]] \
        || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "couldn't record $mb_fu_id in $STATE" "$mb_fu_n" "$mb_fu_id"
    fi
    # Empty title: filed by an earlier close, so the list has it.
    [[ -n "$mb_fu_title" ]] || mb_fu_title=$(jq -r --arg id "$mb_fu_id" '[.[] | select(.id == $id) | .title] | first // empty' <<<"$mb_fu_bl") \
      || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "couldn't parse the backlog list"
    MB_FILED+="${MB_FILED:+$'\n'}- $mb_fu_id: ${mb_fu_title:-no longer in the backlog}"
  done <<<"$mb_fu_rows" || mb_fu_stop "$mb_fu_txt" "$mb_fu_rows" "couldn't loop over the journal's follow-ups"
  rm -f "$mb_fu_txt"
}
# mb_fu_stop <scratch> <rows> <why> [<line> <id>: filed, but not in the state]
mb_fu_stop() {
  local mb_fu_list
  rm -f "$1"
  mb_fu_list=$(jq -rn --slurpfile s "$STATE" --arg n "${4:-}" --arg id "${5:-}" '
    [inputs] as $rows | (($s[0].closed_items // {}) + (if $n == "" then {} else {($n): $id} end)) as $f
    | def list: if length == 0 then "none" else join(", ") end;
    "  filed:   \([$rows[] | .n | tostring | select($f[.]) | "journal line \(.) (\($f[.]))"] | list)",
    "  unfiled: \([$rows[] | .n | tostring | select($f[.] | not) | "journal line \(.)"] | list)"' <<<"$2")
  die "not closed: a follow-up couldn't be filed in the backlog: $3
$mb_fu_list
  Fix that and run it again: nothing is filed twice."
}
cmd_close() {
  mb_campaign "${1:-}"; mb_need_state; mb_require_main; mb_sync
  [[ "$(st -r .status)" != closed ]] || die "campaign $C is already closed"
  [[ -z "$(st -r '[.stages[] | select(.status == "running" or .status == "stopped")] | first | .id // empty')" ]] \
    || die "a stage is running or stopped mid-stage: let it finish (or moab stop $C, then decide) before closing"
  [[ ! -e "$MB_DIR/archive/$C" ]] || die "$MB_DIR/archive/$C already exists: move it away first"
  mb_file_followups
  local rep="$CD/final-report.md" les="$CD/lessons-proposal.md" v; v=$(mb_view view)
  # By the entry's own kind: a follow-up whose text holds another kind's marker is still not a lesson.
  local mb_fu_re='^- [^ ]+ \[[^]]+\] \*\*follow-up:\*\*'
  {
    say "# Final report: $(st -r .title) ($C)"; say ""
    say "**Goal:** $(mb_parse < "$MDFILE" | jq -r .goal)"; say ""
    say "## Definition of done"; say ""; mb_parse < "$MDFILE" | jq -r .done; say ""
    jq -r '"## Where it ended", "",
      "- \(.stages_done) of \(.stages_total) stages finished, over \(.day) of \(.days_budget) days",
      "- Spend: $\((.spent_usd * 100 | round) / 100)\(if .usd_total then " of $\(.usd_total)" else "" end)"' <<<"$v"
    say ""
    say "## Stages"; say ""
    say "| stage | status | tasks | parked | exit criteria | branches | merged |"; say "|---|---|---|---|---|---|---|"
    st -r '.stages[] | "| \(.id) \(.title) | \(.status) | \(.outcome.done // "-")/\(.outcome.total // "-") | \(.outcome.parked // "-") | \([.exit[] | .result // "?"] | map(if . == "pass" then "✓" elif . == "fail" then "✗" else "?" end) | join(" ")) | \([.branches[].branch] | join(", ")) | \(if .merged_at then "yes" else "no" end) |"'
    say ""
    say "## Decided without the user"; say ""
    st -r '[.stages[] | .outcome.decisions[]? as $d | "- \(.id): \($d.slug) \($d.d), option \($d.option) (\($d.risk // "risk not recorded"))"] | if length == 0 then "None." else .[] end'
    say ""
    say "## Check-ins"; say ""
    st -r 'if (.checkins | length) == 0 then "None." else .checkins[] | "- \(.at | todate | .[0:10]): \(.verdict), \(.why)" end'
    say ""
    say "## Re-plans"; say ""
    st -r 'if (.replans | length) == 0 then "None." else .replans[] | "- \(.at | todate | .[0:10]): \(.stages | join(", "))" end'
    say ""
    say "## Left undone"; say ""
    st -r '[.stages[] | select(.status != "finished") | "- \(.id) \(.title): \(.status)"] | if length == 0 then "Nothing: every stage finished." else .[] end'
    say ""
    say "## Filed in the backlog"; say ""
    say "${MB_FILED:-None.}"
    say ""
    say "The journal: \`.agent/moab/archive/$C/campaign-journal.md\`. Lessons proposed for the repo's agent docs: \`.agent/moab/archive/$C/lessons-proposal.md\`."
  } > "$rep"
  {
    say "# Lessons from $C, proposed for the repo's agent docs"; say ""
    say "Moab proposes; the user approves. Each one below would go into AGENTS.md (facts every agent needs) or CLAUDE.local.md"
    say "(this machine's quirks). Edit, drop or keep each, then apply the ones the user approves."; say ""
    say "## For AGENTS.md"; say ""
    grep -vE "$mb_fu_re" "$JOURNAL" | grep -E '\*\*(lesson|dead-end|decision):\*\*' | sed -E 's/^- [^ ]+ \[([^]]+)\] \*\*([a-z-]+):\*\* (.*)$/- \3 (from \1, \2)/' || say "Nothing."
    say ""
    say "## For CLAUDE.local.md"; say ""
    grep -vE "$mb_fu_re" "$JOURNAL" | grep -E '\*\*quirk:\*\*' | sed -E 's/^- [^ ]+ \[([^]]+)\] \*\*([a-z-]+):\*\* (.*)$/- \3 (from \1)/' || say "Nothing."
  } > "$les"
  mb_update '.status = "closed" | .closed_at = $now | note("closed: the final report and lessons proposal are written")'
  mkdir -p "$MB_DIR/archive"
  mv "$CD" "$MB_DIR/archive/$C"
  say "moab: $C closed and archived in .agent/moab/archive/$C/"
  say "  final report:     .agent/moab/archive/$C/final-report.md"
  say "  lessons proposal: .agent/moab/archive/$C/lessons-proposal.md  (the user approves each before it goes into AGENTS.md or CLAUDE.local.md)"
}
