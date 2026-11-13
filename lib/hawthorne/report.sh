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
  # Questions the night filed that no parked task waits on: follow-ups from review, say. They block nothing in this
  # run, so nothing above shows them, and they're still the user's to answer.
  local open="" slug parked_ds
  for slug in $(st -r '.specs[].slug'); do
    parked_ds=$(st -r --arg s "$slug" '[.tasks[] | select(.slug == $s and .status == "parked") | .parked.d // empty] | join(" ")')
    open+=$(hw_kit decision list "$slug" --open --json 2>/dev/null | jq -r --arg p " $parked_ds " \
      '.[]? | .id as $id | select($p | contains(" \($id) ") | not) | "- \(.spec) \(.id): \(.question) [blocks: \(.blocks | join(" "))]\n"' 2>/dev/null)
  done
  if [[ -n "$open" ]]; then
    say "### Questions waiting on you"
    say "Nothing in this run waits on these, but they're yours: \`/decide <spec>\`."; say ""
    printf '%s' "$open" | hw_clean; say ""
  fi
  (( n > 0 )) || [[ -n "$unaccounted$stuck$open" ]] || { say "Nothing is parked."; say ""; }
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
# A repo with no remote has nowhere to push and nobody to open a review for: the review is the user reading the branch,
# and the merge is local. The kit's template assumes a remote, so this takes its place.
hw_no_remote() { [[ -z "$(git -C "$1" remote 2>/dev/null)" ]]; }
hw_local_actions() {  # hw_local_actions <ship> <onto> <evidence or -> [<git, with -C for a workspace repo>]
  local g=${4:-git}
  say "# this repo has no remote, so the review is yours, locally: read$(if [[ "$3" != - ]]; then echo " $3, then"; fi) the change"
  say "$g diff $2...$1"
  say "$g switch $2 && $g merge --no-ff --no-edit $1"
}
hw_section_actions() {
  local slug title ship partial ev done_n stages b any=0 r from scoped camp onto loc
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
      loc=1
      while IFS= read -r r; do
        git -C "$r" rev-parse --verify -q "refs/heads/$ship" >/dev/null || continue
        say "# $(kc_repo_name "$r" "$MAIN")"; say "cd $(printf '%q' "$r")"
        onto=${from:-$(hw_base_of "$r")}; git -C "$r" rev-parse --verify -q "refs/heads/$onto" >/dev/null || onto=$(hw_base_of "$r")
        if hw_no_remote "$r"; then hw_local_actions "$ship" "$onto" "$ev"
        else loc=0; hw_actions_for "$slug" "$title" "$ship" "$onto" "$ev" "$(kc_repo_name "$r" "$MAIN")"; fi
      done < <(hw_repos)
      say "cd $(printf '%q' "$MAIN")"
    elif hw_no_remote "$MAIN"; then
      loc=1; hw_local_actions "$ship" "${from:-$(st -r .base)}" "$ev"
    else
      loc=0; hw_actions_for "$slug" "$title" "$ship" "${from:-$(st -r .base)}" "$ev" .
    fi
    # A campaign stage that covers only part of a spec doesn't finish it: the check-in records the merge instead.
    if [[ -n "$camp" ]] && [[ "$scoped" == true || "$partial" != false ]]; then
      say "# once it's merged, the next check-in picks it up: moab checkin $camp"
      say '```'; say ""; continue
    fi
    if (( loc )); then say "# once it's merged:"
    else say "kit-status mark $slug pr-open"; say "# once it's merged:"; fi
    say "kit-status mark $slug merged"
    stages=$(hw_kit "$slug" --json 2>/dev/null | jq -r '(.stages // []) | join(" ")')
    if [[ -n "$stages" ]]; then for b in $stages; do say "# deploy to $b (the kit doesn't know this repo's deploy command: see the evidence file), then:"; say "kit-status mark $slug deployed $b"; done
    else say "# deploy (the kit doesn't know this repo's deploy command: see the evidence file), then:"; say "kit-status mark $slug deployed <stage>"; fi
    say '```'; say ""
  done < <(st -r '.specs[] | [.slug, .title, .ship, .partial, (.evidence // "-"), (.from // "-"), (.scoped // false)] | @tsv')
  (( any )) || { say "Nothing finished, so there's nothing to push."; say ""; }
  local r out="" lines
  while IFS= read -r r; do
    lines=$(hw_cleanup_lines "$r") || continue
    [[ -z "$lines" ]] || out+="$lines"$'\n'
  done < <(hw_repos)
  if [[ -n "$out" ]]; then
    say "### Clean up merged worktree branches"; say ""
    say '```bash'; printf '%s' "$out"; say '```'; say ""
  fi
}
# The worktrees and branches the night left in one repo, once their work is on a ship branch. Task branches come from
# the run file; the rest are worktrees inside the repo (where Claude Code puts its agents') whose branch the ship branch
# holds, such as a test-writer's or a review fix's. A branch checked out in a worktree can't be deleted, so the worktree
# goes first. One holding files git doesn't track needs --force, and the report names them so they're read first.
hw_cleanup_lines() {  # hw_cleanup_lines <repo>: prints the commands, nothing when there's nothing to clean
  local r=$1 g ships b wt path dirty names rel del="" kept="" k
  if kc_multi; then g="git -C $(printf '%q' "$(kc_repo_name "$r" "$MAIN")")"; else g=git; fi
  ships=$(st -r '[.specs[].ship] | unique | .[]' | while IFS= read -r b; do git -C "$r" rev-parse --verify -q "refs/heads/$b" >/dev/null && echo "$b"; done)
  local -A wt_of=()
  # The first entry is the main checkout, never a candidate.
  while IFS=$'\t' read -r path b; do [[ -n "$b" ]] && wt_of[$b]=$path; done < <(git -C "$r" worktree list --porcelain 2>/dev/null \
    | awk '/^worktree / {n++; p = substr($0, 10)} /^branch refs\/heads\// && n > 1 {print p "\t" substr($0, 19)}')
  local -a cand=()
  mapfile -t cand < <( { st -r '.tasks[] | .branch // empty'
    # Never another ship branch, such as the stage a campaign stage was stacked on: that's a review, not a leftover.
    for b in "${!wt_of[@]}"; do [[ "${wt_of[$b]}" == "$r/"* && ( -z "${PREFIX:-}" || "$b" != "$PREFIX"* ) ]] && echo "$b"; done; } | sort -u)
  for b in "${cand[@]+"${cand[@]}"}"; do
    git -C "$r" rev-parse --verify -q "refs/heads/$b" >/dev/null || continue
    grep -qxF -- "$b" <<<"$ships" && continue
    [[ "$b" == "$(if kc_multi; then hw_base_of "$r"; else st -r .base; fi)" ]] && continue
    k=0; while IFS= read -r wt; do [[ -n "$wt" ]] && git -C "$r" merge-base --is-ancestor "$b" "$wt" 2>/dev/null && { k=1; break; }; done <<<"$ships"  # wt: a ship branch
    if (( ! k )); then kept+=" $b"; continue; fi
    if [[ -n "${wt_of[$b]:-}" ]]; then
      path=${wt_of[$b]}; rel=${path#"$r"/}; [[ "$rel" == "$path" ]] || path=$rel
      dirty=$(git -C "${wt_of[$b]}" status --porcelain --untracked-files=all 2>/dev/null)
      if [[ -n "$dirty" ]]; then
        names=$(cut -c4- <<<"$dirty" | head -n 3 | paste -sd' '); (( $(wc -l <<<"$dirty") > 3 )) && names+=" ..."
        say "# $path holds files git doesn't have ($names): read them, then"
        say "$g worktree remove --force $(printf '%q' "$path")"
      else say "$g worktree remove $(printf '%q' "$path")"; fi
    fi
    del+=" $b"
  done
  [[ -z "$del" ]] || say "$g worktree prune && $g branch -D${del}"
  [[ -z "$kept" ]] || say "# kept, because no ship branch holds them yet:${kept}"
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
    jq -r '.checkout[]? | "- **Checkout\(if .repo == "." then "" else " (\(.repo))" end):** " + (if .to then "back on `\(.to)`, from `\(.from)`" else "left on `\(.from)` (\(.kept)): commit or stash there, then `git switch` to the base" end)' <<<"$s" | hw_clean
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
