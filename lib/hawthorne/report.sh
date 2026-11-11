# shellcheck shell=bash
# shellcheck disable=SC2016,SC1003  # single quotes hold jq, markdown and a lone backslash
# The morning report. It is computed from the run file, git, kit-status and the gate log, so it exists and is
# right even when the lead died mid-run. The lead's own account of the night isn't an input.

hw_clean() { LC_ALL=C sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g' | LC_ALL=C tr -d '\000-\010\013-\037\177'; }
hw_blocks_of() {  # hw_blocks_of <slug> <id>: everything in this run that can't start until this task finishes
  st -r --arg s "$1" --arg i "$2" '
    [.tasks[] | select(.slug == $s)] as $ts
    | def down($ids): ([$ts[] | select(any(.deps[]?; . as $d | $ids | index($d))) | .id] - $ids) as $new
        | if ($new | length) == 0 then $ids else down($ids + $new) end;
      (down([$i]) - [$i]) | if length == 0 then "nothing else in this run" else join(", ") end'
}
hw_section_needs() {
  local n=0 slug id goal kind d waiting cmd log
  say "## Needs you"; say ""
  while IFS=$'\t' read -r slug id goal kind d waiting cmd log; do
    [[ -n "$slug" ]] || continue
    n=$((n + 1))
    say "### $slug $id: $goal"
    say "- **Parked because:** $(case "$kind" in retries) echo "it failed the retry limit" ;; blocked) echo "a guard or the sandbox blocked a command" ;; *) echo "it needs a decision outside the rules" ;; esac)"
    say "- **Waiting on:** $waiting"
    say "- **Blocks:** $(hw_blocks_of "$slug" "$id")"
    [[ "$log" == - ]] || say "- **Last failure log:** \`$log\`"
    # Read straight from the run file: through @tsv it came back double-escaped, a literal \n, cut at the first quote.
    # It's the whole command file (the command, then # lines with what was seen), so it goes in a fence as it is.
    if [[ "$cmd" == 1 ]]; then
      say "- **Blocked command:**"; say ""; say '```'
      st -r --arg s "$slug" --arg i "$id" '.tasks[] | select(.slug == $s and .id == $i) | .parked.command | tostring' | hw_clean | sed 's/^```/` ``/'
      say '```'
    fi
    if [[ "$d" != - ]]; then say ""; hw_kit decision show "$slug" "$d" 2>/dev/null | hw_clean; fi
    say ""
  done < <(st -r '.tasks[] | select(.status == "parked") | [.slug, .id, (.goal | gsub("\t"; " ")), .parked.kind, (.parked.d // "-"), (.parked.waiting // "-"), (if .parked.command then 1 else "-" end), (.parked.log // "-")] | @tsv')
  # Anything denied in the night that no parked task accounts for: the user sees it either way.
  local denied parked_cmds unaccounted
  parked_cmds=$(st -r '[.tasks[] | select(.parked.command) | .parked.command] | join("\n")')
  denied=$(hw_denied_commands)
  unaccounted=$(while IFS= read -r c; do [[ -n "$c" ]] && ! grep -qxF -- "$c" <<<"$parked_cmds" && printf '%s\n' "$c"; done <<<"$denied")
  if [[ -n "$unaccounted" ]]; then
    say "### Denied during the run, with no task parked on it"
    say "A subagent or the lead may have found another way, or dropped the step. Worth a look."; say ""
    say '```'; hw_clean <<<"$unaccounted"; say '```'; say ""
  fi
  local stuck; stuck=$(st -r '[.tasks[] | select(.status == "running") | "\(.slug) \(.id)"] | join(", ")')
  [[ -z "$stuck" ]] || { say "### In hand when the run stopped"; say "$stuck: not finished. \`hawthorne resume\` restarts it."; say ""; }
  (( n > 0 )) || [[ -n "$unaccounted$stuck" ]] || { say "Nothing is parked."; say ""; }
}
hw_denied_commands() {  # from the gate log and the stream's permission denials, this run only
  {
    tail -n +"$(( $(st -r '.gate_lines_at_start // 0') + 1 ))" "$HW_DIR/gate.log" 2>/dev/null | awk -F'\t' '$2 == "deny" || $2 == "block" { print $4 }'
    jq -R -r 'fromjson? | select(.type == "result") | (.permission_denials // [])[] | (.tool_input.command // empty | gsub("[\n\t]"; " ") | .[:300])' "$HW_DIR/stream-$RUN.jsonl" 2>/dev/null
  } | sort -u
}
hw_section_decided() {
  say "## Decided for you"; say ""
  if [[ "$(st '.decisions | length')" == 0 ]]; then say "Nothing was decided for you."; say ""; return; fi
  st -r '.decisions[] | "### \(.slug) \(.d)\(if .task then " (\(.task))" else "" end): option \(.option)\n- **Why:** \(.why)\n- **To reverse it:** \(.reverse)\n- **What that costs:** \(.cost)\n"' | hw_clean
  say "These are \`decided-by-hawthorne\`: go through them with \`/decide <spec>\`, or change one with \`kit-status decision add <spec> --file <brief> --supersedes D-<n>\`."; say ""
}
# The kit's morning-actions template, filled in. Text for the user to read; nothing ever runs it.
hw_actions_for() {  # hw_actions_for <slug> <title> <ship> <base> <evidence or -> <repo>
  local slug=$1 ship=$3 base=$4 ev=$5 repo=$6 tpl line t evq="" unit
  tpl=$(ka_get MORNING_ACTIONS_TEMPLATE); unit=$(ka_get REVIEW_UNIT)
  [[ -f "$tpl" ]] || { say "# the kit's morning-actions template is missing: $tpl"; return 0; }
  t=$(hw_clean <<<"$2" | tr -d '"$`\\'); [[ "$ev" == - ]] || printf -v evq '%q' "$ev"
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      "{{?EVIDENCE}}"*) [[ "$ev" != - ]] || continue; line=${line#"{{?EVIDENCE}}"} ;;
      "{{!EVIDENCE}}"*) [[ "$ev" == - ]] || continue; line=${line#"{{!EVIDENCE}}"} ;;
    esac
    line=${line//"{{SHIP}}"/"$ship"}; line=${line//"{{BASE}}"/"$base"}; line=${line//"{{SLUG}}"/"$slug"}
    line=${line//"{{TITLE}}"/"$t"}; line=${line//"{{EVIDENCE_Q}}"/"$evq"}; line=${line//"{{EVIDENCE}}"/"${ev#-}"}
    line=${line//"{{REPO}}"/"$repo"}; line=${line//"{{REVIEW_UNIT}}"/"$unit"}
    say "$line"
  done < "$tpl"
}
hw_section_actions() {
  local slug title ship partial ev done_n stages b any=0 r from scoped camp onto
  camp=$(st -r '.campaign.name // ""')
  say "## Morning actions"; say ""
  say "Hawthorne pushed nothing, opened nothing, merged nothing and deployed nothing. These are yours, in order. Read the evidence file first."; say ""
  while IFS=$'\t' read -r slug title ship partial ev from scoped; do
    [[ -n "$slug" ]] || continue
    [[ "$from" == - ]] && from=""
    done_n=$(st --arg s "$slug" '[.tasks[] | select(.slug == $s and .status == "done")] | length')
    if ! hw_repo_with_branch "$ship" >/dev/null || (( done_n == 0 )); then continue; fi
    any=1
    say "### $slug"
    [[ "$partial" == false ]] || say "Partial: some tasks are parked. Push this only if you want an early review."
    [[ -z "$from" ]] || say "Stacked: it starts from \`$from\`, so review it onto that branch, after that one."
    [[ "$ev" == - ]] || say "Evidence: \`$ev\`"
    say ""; say '```bash'
    if kc_multi; then
      # Each repo the spec touched has its own ship branch, and each needs its own review.
      while IFS= read -r r; do
        git -C "$r" rev-parse --verify -q "refs/heads/$ship" >/dev/null || continue
        say "# $(kc_repo_name "$r" "$MAIN")"; say "cd $(printf '%q' "$r")"
        onto=${from:-$(hw_base_of "$r")}; git -C "$r" rev-parse --verify -q "refs/heads/$onto" >/dev/null || onto=$(hw_base_of "$r")
        hw_actions_for "$slug" "$title" "$ship" "$onto" "$ev" "$(kc_repo_name "$r" "$MAIN")"
      done < <(hw_repos)
      say "cd $(printf '%q' "$MAIN")"
    else
      hw_actions_for "$slug" "$title" "$ship" "${from:-$(st -r .base)}" "$ev" .
    fi
    # A campaign stage that covers only part of a spec doesn't finish it: the check-in records the merge instead.
    if [[ -n "$camp" ]] && [[ "$scoped" == true || "$partial" != false ]]; then
      say "# once it's merged, the next check-in picks it up: moab checkin $camp"
      say '```'; say ""; continue
    fi
    say "kit-status mark $slug pr-open"
    say "# once it's merged:"
    say "kit-status mark $slug merged"
    stages=$(hw_kit "$slug" --json 2>/dev/null | jq -r '(.stages // []) | join(" ")')
    if [[ -n "$stages" ]]; then for b in $stages; do say "# deploy to $b (the kit doesn't know this repo's deploy command: see the evidence file), then:"; say "kit-status mark $slug deployed $b"; done
    else say "# deploy (the kit doesn't know this repo's deploy command: see the evidence file), then:"; say "kit-status mark $slug deployed <stage>"; fi
    say '```'; say ""
  done < <(st -r '.specs[] | [.slug, .title, .ship, .partial, (.evidence // "-"), (.from // "-"), (.scoped // false)] | @tsv')
  (( any )) || { say "Nothing finished, so there's nothing to push."; say ""; }
  local branches; branches=$(st -r '[.tasks[] | select(.branch) | .branch] | unique | join(" ")')
  if [[ -n "$branches" ]]; then
    say "### Clean up merged worktree branches"; say ""
    say '```bash'
    if kc_multi; then
      local mine n
      while IFS= read -r r; do
        mine=""; for b in $branches; do git -C "$r" rev-parse --verify -q "refs/heads/$b" >/dev/null && mine+=" $b"; done
        [[ -n "$mine" ]] || continue
        n=$(printf '%q' "$(kc_repo_name "$r" "$MAIN")"); say "git -C $n worktree prune && git -C $n branch -D${mine}"
      done < <(hw_repos)
    else say "git worktree prune && git branch -D $branches"; fi
    say '```'; say ""
  fi
}
hw_section_evidence() {
  say "## Evidence"; say ""
  say "| spec | task | branch | verify |"; say "|---|---|---|---|"
  st -r '.tasks[] | select(.status == "done") | "| \(.slug) | \(.id) | \(.branch // "-") | \(.verify_line // "-" | gsub("\\|"; "/")) |"' | hw_clean
  say ""
  local slug ship stat r s rc full
  while IFS=$'\t' read -r slug ship; do
    if [[ -n "$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | .change_report // .level // .verify_line // ""')" ]]; then
      st -r --arg s "$slug" '.specs[] | select(.slug == $s) | "- **\(.slug):** change report \(.level // "not recorded")\(if .change_report then " (`\(.change_report)`)" else "" end)\(if .verify_line then "; \(.verify_line)" else "" end)"' | hw_clean
      continue
    fi
    # A run that stops first (budget, say) never reaches a spec's wrap-up, and its blast radius still matters.
    if kc_multi; then
      stat=$(while IFS= read -r r; do
        s=$(git -C "$r" diff --shortstat "$(hw_base_of "$r")...$ship" 2>/dev/null | sed 's/^ *//')
        [[ -z "$s" ]] || printf '%s: %s; ' "$(kc_repo_name "$r" "$MAIN")" "$s"
      done < <(hw_repos)); stat=${stat%; }
    else stat=$(git -C "$MAIN" diff --shortstat "$(st -r .base)...$ship" 2>/dev/null | sed 's/^ *//'); fi
    rc=$(ka_get RISK_REPORT_CMD); full=""; [[ -z "$rc" ]] || full=" For the full report: \`git switch $ship && $rc\`"
    if [[ -n "$stat" ]]; then say "- **$slug:** no change report, because the run stopped first. So far on \`$ship\`: $stat.$full" | hw_clean
    else say "- **$slug:** no change report: nothing reached \`$ship\`." | hw_clean; fi
  done < <(st -r '.specs[] | [.slug, .ship] | @tsv')
  say ""
  local s; s=$(st -c '.safety // empty')
  if [[ -n "$s" ]]; then
    say "- **Base branch \`$(st -r .base)\`:** $(if jq -e .base_moved <<<"$s" >/dev/null; then echo "MOVED during the run: check it"; else echo "unchanged"; fi)"
    say "- **Remote-tracking refs:** $(if jq -e .remote_refs_moved <<<"$s" >/dev/null; then echo "MOVED during the run: check what was pushed or fetched"; else echo "unchanged"; fi)"
    say "- **Pushes the gate approved:** $(jq -r .pushes_approved <<<"$s")"
  else
    say "- **Safety checks:** not run yet, because the run hasn't finished."
  fi
  say "- **Gate log:** \`.agent/hawthorne/gate.log\`  ·  **Full stream:** \`.agent/hawthorne/stream-$RUN.jsonl\`"
  say ""
}
hw_section_timeline() {
  local used done_n slug j
  used=$(st -r '.used_seconds | floor'); done_n=$(st '[.tasks[] | select(.status == "done")] | length')
  say "## Timeline"; say ""
  say "- **Time used:** $(hw_duration "$used") of $(hw_duration "$(st -r .budget_seconds)")"
  say "- **Tasks per hour:** $(jq -n --argjson d "$done_n" --argjson u "$used" 'if $u < 60 then "not enough time to say" else (($d / ($u / 3600) * 10 | round) / 10 | tostring) end' -r)"
  say "- **Spend:** $(st -r '"$\(.spent_usd * 100 | round / 100)" + (if .max_usd then " of a $\(.max_usd) cap" else "" end)'), as Claude Code estimates it"
  say "- **Lead sessions restarted:** $(st -r .restarts)"
  for slug in $(st -r '.specs[].slug'); do
    j=$(hw_kit "$slug" --json 2>/dev/null) || continue
    say "- **$slug:** $(jq -r '.throughput.note' <<<"$j")"
    jq -r '.milestones[]? | "  - \(.id) \(.name): target \(.target // "none"), forecast \(.forecast.date // "none"), \(.state)"' <<<"$j"
  done
  say ""
}
hw_section_next() {
  local slugs; slugs=$(st -r '[.specs[].slug] | join(" ")')
  say "## Next run"; say ""
  st -r '
    [.tasks[] | select(.status == "parked") | "\(.slug) \(.id)"] as $p
    | [.tasks[] | select(.status == "pending" or .status == "running") | "\(.slug) \(.id)"] as $q
    | (if ($p | length) > 0 then "- **Answer or unblock first:** \($p | join(", "))" else empty end),
      (if ($q | length) > 0 then "- **Not finished:** \($q | join(", "))" else empty end),
      (if ($p | length) == 0 and ($q | length) == 0 then "- Everything in scope finished." else empty end)'
  say "- **Then:** \`/decide\` for what's waiting, and \`/hawthorne prep $slugs\` if work is left."
  say ""
}
hw_write_report() {
  local out="$HW_DIR/report-$RUN.md" tmp slug state; tmp=$(mktemp "$HW_DIR/.tmp.XXXXXX") || die "can't write in $HW_DIR"
  state=$(st -r '.stop_reason // empty'); state=${state:-"still running"}
  {
    say "# Hawthorne report $RUN"; say ""
    st -r --arg state "$state" '"**\([.tasks[] | select(.status == "done")] | length)/\(.tasks | length) tasks, \([.tasks[] | select(.status == "parked")] | length) parked, stopped: \($state)**\(if .stop_detail then " (\(.stop_detail))" else "" end)"' | hw_clean
    say ""
    for slug in $(st -r '.specs[].slug'); do hw_kit "$slug" --line 2>/dev/null | hw_clean; done
    say ""
    hw_section_needs
    hw_section_decided
    hw_section_actions
    hw_section_evidence
    hw_section_timeline
    hw_section_next
  } > "$tmp"
  mv "$tmp" "$out"
}
cmd_report() {
  hw_run "${1:-}"
  hw_write_report
  cat "$HW_DIR/report-$RUN.md"
}
