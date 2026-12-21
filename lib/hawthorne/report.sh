# shellcheck shell=bash
# shellcheck disable=SC2016,SC1003  # single quotes hold jq, markdown and a lone backslash
# The morning report. It is computed from the run file, git, kit-status and the gate log, so it exists and is
# right even when the lead died mid-run. The lead's own account of the night isn't an input.

# shellcheck source-path=SCRIPTDIR
# shellcheck source=../steps.sh
. "$CORE_HOME/lib/steps.sh"
# shellcheck source=../redact.sh
. "$CORE_HOME/lib/redact.sh"

HW_NOTES_JQ='[.specs[] | select(.slug == $s) | (.notes // {}) | if type == "object" then to_entries[] else empty end
  | select(.key | test("^[A-Z][A-Z0-9_]{0,31}$"))
  | .value |= (tostring | gsub("[\u0000-\u001f\u007f-\u009f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]"; " "))]'
hw_clean() { LC_ALL=C sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g' | LC_ALL=C tr -d '\000-\010\013-\037\177'; }
hw_hand_reason() {  # hw_hand_reason <slug> <id> <waiting>: the reason alone, from init's "You: <reason>; then kit-status set <slug> task <id> unblock"
  local r=${3#"You: "}; r=${r%"; then kit-status set $1 task $2 unblock"}
  printf 'it was blocked before the run: %s\n' "$r"
}
hw_blocks_of() {  # hw_blocks_of <slug> <id>: everything in this run that can't start until this task finishes
  st -r --arg s "$1" --arg i "$2" '
    [.tasks[] | select(.slug == $s)] as $ts
    | def down($ids): ([$ts[] | select(any(.deps[]?; . as $d | $ids | index($d))) | .id] - $ids) as $new
        | if ($new | length) == 0 then $ids else down($ids + $new) end;
      (down([$i]) - [$i]) | if length == 0 then "nothing else in this run" else join(", ") end'
}
hw_section_needs() {
  local n=0 slug id goal kind d waiting cmd log wb wrepo wr wn wship
  say "## Needs you"; say ""
  while IFS=$'\t' read -r slug id goal kind d waiting cmd log wb wrepo; do
    [[ -n "$slug" ]] || continue
    n=$((n + 1))
    say "### $slug $id: $goal"
    say "- **Parked because:** $(case "$kind" in retries) echo "it failed the retry limit" ;; blocked) echo "a guard or the sandbox blocked a command" ;; hand) hw_hand_reason "$slug" "$id" "$waiting" ;; *) echo "it needs a decision outside the rules" ;; esac)"
    say "- **Waiting on:** $waiting"
    say "- **Blocks:** $(hw_blocks_of "$slug" "$id")"
    if [[ "$wb" != - ]]; then
      wr=$MAIN; [[ "$wrepo" == . || "$wrepo" == - ]] || wr="$MAIN/$wrepo"
      wship=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | .ship')
      # A missing ship branch or repo is "?", never a guess; only digits reach the line.
      wn=$(git -C "$wr" rev-list --count "refs/heads/$wship..refs/heads/$wb" 2>/dev/null) || wn="?"
      [[ "$wn" =~ ^[0-9]{1,10}$ ]] || wn="?"
      say "- **Unfinished work:** \`$wb\`$(if kc_multi; then echo " ($wrepo)"; fi), $wn commits ahead of \`$wship\`" | hw_clean
    fi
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
  done < <(st -r '.tasks[] | select(.status == "parked") | [.slug, .id, (.goal | gsub("\t"; " ")), .parked.kind, (.parked.d // "-"), (.parked.waiting // "-"), (if .parked.command then 1 else "-" end), (.parked.log // "-"), (.parked.branch // "-"), (.parked.repo // "-")] | @tsv')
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
    tail -n +"$(( $(hw_int '.gate_lines_at_start // 0') + 1 ))" "$HW_DIR/gate.log" 2>/dev/null | awk -F'\t' '$2 == "deny" || $2 == "block" { print $4 }'
    jq -R -r 'fromjson? | select(.type == "result") | (.permission_denials // [])[] | (.tool_input.command // empty | gsub("[\n\t]"; " ") | .[:300])' "$HW_DIR/stream-$RUN.jsonl" 2>/dev/null
  } | sort -u
}
hw_section_decided() {
  say "## Decided for you"; say ""
  if [[ "$(st '.decisions | length')" == 0 ]]; then say "Nothing was decided for you."; say ""; return; fi
  st -r '.decisions[] | "### \(.slug) \(.d)\(if .task then " (\(.task))" else "" end): option \(.option)\n- **Why:** \(.why)\n- **To reverse it:** \(.reverse)\n- **What that costs:** \(.cost)\n"' | hw_clean
  say "These are \`decided-by-hawthorne\`: go through them with \`/decide <spec>\`, or change one with \`kit-status decision add <spec> --file <brief> --supersedes D-<n>\`."; say ""
}
# The kit's morning-actions template, filled in, as steps (steps_from_template, lib/steps.sh, which kit-status handoff
# shares). Text for the user to read; nothing ever runs it. Called in the current shell, so STEPS_N survives.
hw_actions_for() {  # hw_actions_for <slug> <title> <ship> <base> <evidence or -> <repo> [<units> <pass>]
  local tpl t notes
  tpl=$(ka_get MORNING_ACTIONS_TEMPLATE); t=$(hw_clean <<<"$2")
  notes=$(st -r --arg s "$1" "$HW_NOTES_JQ"' | map("\(.key)\u001f\(.value)") | join("\u001e")') || notes=""
  steps_from_template "$tpl" "$1" "$t" "$3" "$4" "$5" "$6" "$(ka_get REVIEW_UNIT)" "$notes" "${7:-undefined}" "${8:-all}" || HW_TPL_MISSING=$tpl
  return 0
}
# The kit's review units for a spec (steps_review_units, lib/steps.sh), given the run's repos and base.
hw_review_units() {  # hw_review_units <slug> <ship>
  local repos r
  if kc_multi; then repos=$(while IFS= read -r r; do kc_repo_name "$r" "$MAIN"; done < <(hw_repos)); else repos=.; fi
  steps_review_units "$1" "$2" "$(st -r .base)" "$repos"
}
hw_cmd_step() {  # hw_cmd_step [--suffix <text>] <title> <command> [<prose>...]: one step with one command line
  local -a opt=(); local title cmd
  if [[ ${1-} == --suffix ]]; then opt=("$1" "$2"); shift 2; fi
  title=$1 cmd=$2; shift 2
  steps_step ${opt[@]+"${opt[@]}"} "$title" "$@"; steps_body bash <<<"$cmd"
}
# A repo with no remote has nowhere to push and nobody to open a review for: the review is the user reading the branch,
# and the merge is local. The kit's template assumes a remote, so this takes its place.
hw_no_remote() { [[ -z "$(git -C "$1" remote 2>/dev/null)" ]]; }
hw_local_actions() {  # hw_local_actions <ship> <onto> <evidence or -> [<git, with -C for a workspace repo>]
  local g=${4:-git}
  hw_cmd_step "Read the change" "$g diff $2...$1" \
    "This repo has no remote, so the review is yours, locally: read$(if [[ "$3" != - ]]; then echo " $3, then"; fi) the change."
  hw_cmd_step "Merge it into $2" "$g switch $2 && $g merge --no-ff --no-edit $1"
}
hw_tpl_missing() {  # prose in the spec's section, after its steps, when a repo's template wasn't there
  [[ -z "$HW_TPL_MISSING" ]] || { say "The kit's morning-actions template is missing: $HW_TPL_MISSING"; say ""; }
}
# The night's folds for one spec (hawthorne fold): a line each, then a step each that undoes a fold. Lines first, so no
# prose follows a step's block. A spec with no folds prints nothing. Shas are short: a full one can hold the twelve
# digits redact_ids replaces.
hw_fold_actions() {  # hw_fold_actions <slug>
  local slug=$1 recs repo ship before after n outcome reason r path lab sb sa i now on
  local -a steps=() cand=()
  local -A last=()
  recs=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | (.folds // [])[]
    | [(.repo // "."), (.branch // ""), (.before // ""), (.after // ""), (.fixups // 0 | tostring), (.outcome // ""),
       ((.reason // "") | tostring | gsub("[\u0000-\u001f\u007f]"; " "))] | join("\u001f")') || return 0
  [[ -n "$recs" ]] || return 0
  while IFS=$'\x1f' read -r repo ship before after n outcome reason; do
    [[ -n "$repo" ]] || continue
    path="" lab=""
    if kc_multi; then
      lab="$repo: "
      while IFS= read -r r; do [[ "$(kc_repo_name "$r" "$MAIN")" == "$repo" ]] && { path=$r; break; }; done < <(hw_repos)
    else path=$MAIN; fi
    if [[ "$outcome" == folded ]]; then
      if [[ -n "$path" ]] && sb=$(git -C "$path" rev-parse --short "$before" 2>/dev/null) && [[ -n "$sb" ]] \
        && sa=$(git -C "$path" rev-parse --short "$after" 2>/dev/null) && [[ -n "$sa" ]]; then
        say "Folded: $lab\`$ship\` $sb → $sa, $n fixups." | hw_clean
        cand+=("$repo"$'\x1f'"$path"$'\x1f'"$ship"$'\x1f'"$sb"$'\x1f'"$after"$'\x1f'"$sa"); last[$repo]=$(( ${#cand[@]} - 1 ))
      else
        # No short sha to print, so no undo step: the run file holds the full ones.
        say "Folded: $lab\`$ship\`, $n fixups. The report couldn't read the shas; the undo is in the run file." | hw_clean
      fi
    elif [[ -z "$after" || "$after" == "$before" ]]; then
      say "Fold refused$(if [[ -n "$lab" ]]; then echo " in $repo"; fi): $reason; the fixups are still on \`$ship\`." | hw_clean
    else
      sa=$(git -C "${path:-.}" rev-parse --short "$after" 2>/dev/null) || sa=${after:0:7}
      say "Fold refused$(if [[ -n "$lab" ]]; then echo " in $repo"; fi): $reason; \`$ship\` was left at $sa, not at its pre-fold sha." | hw_clean
    fi
  done <<<"$recs"
  # An undo step only for each repo's newest fold, and only while the branch is still where that fold left it
  for i in "${!cand[@]}"; do
    IFS=$'\x1f' read -r repo path ship sb after sa <<<"${cand[$i]}"
    [[ "${last[$repo]}" == "$i" ]] || continue
    now=$(git -C "$path" rev-parse --verify -q "refs/heads/$ship" 2>/dev/null) || now=""
    if [[ -n "$now" && "$now" == "$after" ]]; then steps+=("${cand[$i]}"); continue; fi
    on=""
    if [[ -n "$now" ]] && git -C "$path" merge-base --is-ancestor "$after" "$now" 2>/dev/null; then
      on=" ($(git -C "$path" rev-list --count "$after..$now" 2>/dev/null) commits on top)"
    fi
    say "\`$ship\`$(if kc_multi; then echo " in $repo"; fi) has moved since the fold$on, so there's no step to undo it: the fold started at $sb." | hw_clean
  done
  local s
  for s in "${steps[@]+"${steps[@]}"}"; do
    IFS=$'\x1f' read -r repo path ship sb after sa <<<"$s"
    hw_cmd_step --suffix '(optional: only to undo the fold, before you push)' \
      "Undo the fold of $ship$(if kc_multi; then echo " in $repo"; fi)" "git -C $(printf '%q' "$path") branch -f $(printf '%q' "$ship") $(printf '%q' "$sb")" \
      "Only while \`$ship\` is still at $sa. If git says \`$ship\` is checked out, switch that checkout to its base first."
  done
}
hw_section_actions() {
  local slug title ship partial ev done_n stages b any=0 r from scoped camp onto loc nr as_shown="" units uses
  camp=$(st -r '.campaign.name // ""')
  steps_reset
  say "## Morning actions"; say ""
  say "Hawthorne pushed nothing, opened nothing, merged nothing and deployed nothing. These are yours, in order. Read the evidence file first."
  say "Blocks with \`#\` lines are for bash; in zsh, run \`setopt interactivecomments\` first."; say ""
  while IFS=$'\t' read -r slug title ship partial ev from scoped; do
    [[ -n "$slug" ]] || continue
    [[ "$from" == - ]] && from=""
    done_n=$(st --arg s "$slug" '[.tasks[] | select(.slug == $s and .status == "done")] | length')
    if ! hw_repo_with_branch "$ship" >/dev/null || (( done_n == 0 )); then continue; fi
    any=1; HW_TPL_MISSING=""
    say "### $slug"
    # A refusal the run never followed up with a second call (a stop between them) is as unready as a finished one.
    nr=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | (.not_ready // (select(.finished | not) | .review_refused)) // empty | [.path, .verdict] | map(gsub("\n"; "\\n") | gsub("\t"; " ")) | join("\t")')
    if [[ -n "$nr" ]]; then
      say "**Not ready:** the review's verdict is \`$(hw_clean <<<"${nr#*$'\t'}")\` (\`$(hw_clean <<<"${nr%%$'\t'*}")\`). Read it before you push this."
    fi
    [[ "$partial" == false ]] || say "Partial: some tasks are parked. Push this only if you want an early review."
    [[ -z "$from" ]] || say "Stacked: it starts from \`$from\`, so review it onto that branch, after that one."
    [[ "$ev" == - ]] || say "Evidence: \`$ev\`"
    st -r --arg s "$slug" "$HW_NOTES_JQ"' | .[] | "- \(.key): \(.value)"' 2>/dev/null
    hw_fold_actions "$slug"
    units=undefined uses=0
    if kc_multi; then
      while IFS= read -r r; do
        git -C "$r" rev-parse --verify -q "refs/heads/$ship" >/dev/null && ! hw_no_remote "$r" && uses=1
      done < <(hw_repos)
    else hw_no_remote "$MAIN" || uses=1; fi
    # The spec pass and the units exist only where the template runs: a repo with a remote (R22).
    if (( uses )); then units=$(hw_review_units "$slug" "$ship"); fi
    [[ "$units" != none ]] || say "The kit lists no review unit left to open for this spec."
    [[ "$units" != bad ]] || say "The kit's review units couldn't be read, so there's no step to open them."
    if kc_multi; then
      # Each repo the spec touched has its own ship branch, and each needs its own review.
      loc=1
      while IFS= read -r r; do
        git -C "$r" rev-parse --verify -q "refs/heads/$ship" >/dev/null || continue
        hw_cmd_step "Go to $(kc_repo_name "$r" "$MAIN")" "cd $(printf '%q' "$r")"
        onto=${from:-$(hw_base_of "$r")}; git -C "$r" rev-parse --verify -q "refs/heads/$onto" >/dev/null || onto=$(hw_base_of "$r")
        if hw_no_remote "$r"; then hw_local_actions "$ship" "$onto" "$ev"
        else loc=0; hw_actions_for "$slug" "$title" "$ship" "$onto" "$ev" "$(kc_repo_name "$r" "$MAIN")" "$units" repo; fi
      done < <(hw_repos)
      hw_cmd_step "Go back to the workspace root" "cd $(printf '%q' "$MAIN")"
      (( ! uses )) || hw_actions_for "$slug" "$title" "$ship" "${from:-$(st -r .base)}" "$ev" . "$units" spec
    elif hw_no_remote "$MAIN"; then
      loc=1; hw_local_actions "$ship" "${from:-$(st -r .base)}" "$ev"
    else
      loc=0; hw_actions_for "$slug" "$title" "$ship" "${from:-$(st -r .base)}" "$ev" . "$units" all
    fi
    hw_action_scripts "$slug"; as_shown+=" $slug"
    # A campaign stage that covers only part of a spec doesn't finish it: the check-in records the merge instead.
    if [[ -n "$camp" ]] && [[ "$scoped" == true || "$partial" != false ]]; then
      steps_step "Once it's merged, the next check-in picks it up" "The check-in (\`moab checkin $camp\`) sees the merge."
      steps_end; hw_tpl_missing
      continue
    fi
    (( loc )) || hw_cmd_step "Record that the $(ka_get REVIEW_UNIT) is open" "kit-status mark $slug pr-open"
    hw_cmd_step "Once it's merged, record it" "kit-status mark $slug merged"
    stages=$(hw_kit "$slug" --json 2>/dev/null | jq -r '(.stages // []) | join(" ")')
    if [[ -n "$stages" ]]; then
      for b in $stages; do
        hw_cmd_step --suffix "(optional: skip if you don't deploy this)" "Once it's deployed to $b, record it" "kit-status mark $slug deployed $b" \
          "The kit doesn't know this repo's deploy command: see the evidence file."
      done
    else
      hw_cmd_step --suffix "(optional: skip if you don't deploy this)" "Once it's deployed, record it" "kit-status mark $slug deployed <stage>" \
        "The kit doesn't know this repo's deploy command or stages: see the evidence file, and put the stage's name in place of \`<stage>\`."
    fi
    steps_end; hw_tpl_missing
  done < <(st -r '.specs[] | [.slug, .title, .ship, .partial, (.evidence // "-"), (.from // "-"), (.scoped // false)] | @tsv')
  (( any )) || { say "Nothing finished, so there's nothing to push."; say ""; }
  hw_action_scripts --rest "$as_shown"
  local r out="" lines
  while IFS= read -r r; do
    lines=$(hw_cleanup_lines "$r") || continue
    [[ -z "$lines" ]] || out+="$lines"$'\n'
  done < <(hw_repos)
  if [[ -n "$out" ]]; then
    say "### Clean up merged worktree branches"
    steps_step "Remove the night's merged worktrees and branches"
    steps_body bash <<<"${out%$'\n'}"
    steps_end
  fi
}
# The worktrees and branches the night left in one repo, once their work is on a ship branch. Task branches come from
# the run file; the rest are worktrees inside the repo (where Claude Code puts its agents') whose branch the ship branch
# holds, such as a test-writer's or a review fix's. A branch checked out in a worktree can't be deleted, so the worktree
# goes first. One holding files git doesn't track needs --force, and the report names them so they're read first.
# One copy of the cleanup's rules, read by hw_cleanup_lines and by anything that must know which worktrees go. One record
# per candidate branch, tab-separated: delete|keep-unmerged|keep-wip, the branch, its worktree's absolute path ("-" if none).
hw_cleanup_plan() {  # hw_cleanup_plan <repo>
  local r=$1 ships b wt path k wips
  wips=$(st -r '.tasks[] | select(.status == "parked") | .parked.branch // empty')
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
    # A parked task's unfinished work outlives the night, merged into a ship branch or not (R14).
    if grep -qxF -- "$b" <<<"$wips"; then printf 'keep-wip\t%s\t%s\n' "$b" "${wt_of[$b]:--}"; continue; fi
    k=0; while IFS= read -r wt; do [[ -n "$wt" ]] && git -C "$r" merge-base --is-ancestor "$b" "$wt" 2>/dev/null && { k=1; break; }; done <<<"$ships"  # wt: a ship branch
    if (( ! k )); then printf 'keep-unmerged\t%s\t%s\n' "$b" "${wt_of[$b]:--}"; continue; fi
    printf 'delete\t%s\t%s\n' "$b" "${wt_of[$b]:--}"
  done
}
hw_cleanup_lines() {  # hw_cleanup_lines <repo>: prints the commands, nothing when there's nothing to clean
  local r=$1 g act b wtp path dirty names rel del="" kept="" wkept="" plan
  if kc_multi; then g="git -C $(printf '%q' "$(kc_repo_name "$r" "$MAIN")")"; else g=git; fi
  plan=$(hw_cleanup_plan "$r") || return 1
  while IFS=$'\t' read -r act b wtp; do
    [[ -n "$act" ]] || continue
    case "$act" in
      keep-unmerged) kept+=" $b"; continue ;;
      keep-wip) wkept+=" $b"; continue ;;
    esac
    if [[ "$wtp" != - ]]; then
      path=$wtp; rel=${path#"$r"/}; [[ "$rel" == "$path" ]] || path=$rel
      dirty=$(git -C "$wtp" status --porcelain --untracked-files=all 2>/dev/null)
      if [[ -n "$dirty" ]]; then
        names=$(cut -c4- <<<"$dirty" | head -n 3 | paste -sd' '); (( $(wc -l <<<"$dirty") > 3 )) && names+=" ..."
        say "# $path holds files git doesn't have ($names): read them, then"
        say "$g worktree remove --force $(printf '%q' "$path")"
      else say "$g worktree remove $(printf '%q' "$path")"; fi
    fi
    del+=" $b"
  done <<<"$plan"
  [[ -z "$del" ]] || say "$g worktree prune && $g branch -D${del}"
  [[ -z "$kept" ]] || say "# kept, because no ship branch holds them yet:${kept}"
  [[ -z "$wkept" ]] || say "# kept, because each is a parked task's unfinished work:${wkept}"
}
# The scripts the night wrote into ACTIONS_DIR, one record each: <spec or -><TAB><abs path><TAB><worktree the cleanup
# removes, or ->. Files are only listed and their first 20 lines read: nothing here runs, sources or copies one, and no
# glob is used (noglob turns it off). A file whose name holds a control character is skipped: the records are
# tab- and newline-delimited, and such a name can't be a step title.
hw_action_records() {
  local start ad r plan act b wtp base gone d f line spec slugs repos fin newer=()
  start=$(st -r '[(.log // [])[] | select(.text == "started")][0].at // empty | try fromdate catch empty' 2>/dev/null) || return 0
  [[ "$start" =~ ^[0-9]{1,10}$ ]] || return 0
  fin=$(st -r '.finished_at // empty | try fromdate catch empty' 2>/dev/null) || fin=""
  # A finished run's report is rebuilt on every read: scripts written after the end are not the night's.
  if [[ "$fin" =~ ^[0-9]{1,10}$ ]]; then newer=(! -newermt "@$((fin + 1))"); fi
  ad=$(ka_get ACTIONS_DIR); [[ -n "$ad" && "$ad" != /* ]] || return 0
  slugs=$(st -r '.specs[].slug') || return 0
  repos=$(hw_repos) || return 0
  local -a bases=("$MAIN"$'\t'-) files=()
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    bases+=("$r"$'\t'-)
    plan=$(hw_cleanup_plan "$r") || continue
    while IFS=$'\t' read -r act b wtp; do
      [[ -n "$act" && "$wtp" != - ]] || continue
      if [[ "$act" == delete ]]; then bases+=("$wtp"$'\t'"$wtp"); else bases+=("$wtp"$'\t'-); fi
    done <<<"$plan"
  done <<<"$repos"
  for b in "${bases[@]}"; do
    base=${b%%$'\t'*} gone=${b#*$'\t'}; d="$base/$ad"
    [[ -d "$d" && ! -L "$d" ]] || continue
    files=(); mapfile -d '' files < <(find "$d" -maxdepth 1 -type f -newermt "@$start" ${newer[@]+"${newer[@]}"} -print0 2>/dev/null)
    for f in "${files[@]+"${files[@]}"}"; do
      [[ -f "$f" && ! -L "$f" && "$f" != *[[:cntrl:]]* ]] || continue
      spec=-
      while IFS= read -r line; do
        if [[ "$line" =~ ^#\ spec:\ ([^[:space:]]+)[[:space:]]*$ ]] && grep -qxF -- "${BASH_REMATCH[1]}" <<<"$slugs"; then spec=${BASH_REMATCH[1]}; break; fi
      done < <(head -n 20 -- "$f")
      printf '%s\t%s\t%s\n' "$spec" "$f" "$gone"
    done
  done | sort -u -t$'\t' -k2,2
}
hw_action_scripts() {  # hw_action_scripts <slug> | --rest <shown slugs>: the night's action scripts as steps (R15-R18)
  local want=$1 shown=${2:-} recs spec f gone line i any=0
  local -a pr=()
  recs=$(hw_action_records)
  while IFS=$'\t' read -r spec f gone; do
    [[ -n "$f" ]] || continue
    if [[ "$want" == --rest ]]; then [[ "$spec" == - || " $shown " != *" $spec "* ]] || continue
    else [[ "$spec" == "$want" ]] || continue; fi
    if [[ "$want" == --rest ]] && (( ! any )); then say "### Action scripts the night wrote"; fi
    any=1
    pr=("The night wrote this: read it before you run it.") i=0
    while IFS= read -r line; do
      i=$((i + 1))
      if (( i == 1 )) && [[ "$line" == '#!'* ]]; then continue; fi
      [[ "$line" == '#'* ]] || break
      (( ${#pr[@]} < 6 )) || break
      line=${line#\#}; line=${line# }
      pr+=("> $(hw_clean <<<"$line")")
    done < <(head -n 20 -- "$f")
    [[ "$gone" == - ]] || pr+=("It's in $(hw_clean <<<"$gone"), which the cleanup step removes: copy it out first, or it's lost.")
    hw_cmd_step "Run $(hw_clean <<<"$(basename -- "$f")")" "bash $(printf '%q' "$f")" "${pr[@]}"
  done <<<"$recs"
  if [[ "$want" == --rest ]] && (( any )); then steps_end; fi
  return 0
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
  used=$(hw_int '.used_seconds | floor'); done_n=$(st '[.tasks[] | select(.status == "done")] | length')
  say "## Timeline"; say ""
  say "- **Time used:** $(hw_duration "$used") of $(hw_duration "$(hw_int '.budget_seconds | floor')")"
  say "- **Tasks per hour:** $(jq -n --argjson d "$done_n" --argjson u "$used" 'if $u < 60 then "not enough time to say" else (($d / ($u / 3600) * 10 | round) / 10 | tostring) end' -r)"
  say "- **Spend:** $(st -r '"$\(.spent_usd * 100 | round / 100)" + (if .max_usd then " of a $\(.max_usd) cap" else "" end)'), as Claude Code estimates it"
  say "- **Lead sessions restarted:** $(st -r .restarts)"
  if [[ "$(st -r '.json_schema // ""')" == on ]]; then
    # The run file is the lead's to write: only known outcomes and whole numbers print, each text on one line.
    local ls; ls=$(st -r 'def one: tostring | gsub("[\n\r\u2028\u2029]"; " ");
      (.sessions // []) | if type == "array" then . else [] end
      | map(select(type == "object" and (.n | type == "number" and . == floor and . >= 0)
          and (.outcome | IN("none", "stop-said", "checkpoint", "halted", "context", "other"))))
      | select(any(.[]; .outcome != "none")) | "- **Lead sessions:**",
        (.[] | "  - \(.n): \(.outcome)" + (if .outcome == "none" then "" else ", \(.summary // "" | one)" end)
          + (if (.differs | type) == "string" then "; differs from the run file: \(.differs | one)" else "" end))' 2>/dev/null | hw_clean) || ls=""
    [[ -z "$ls" ]] || say "$ls"
  fi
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
# R22: what the night filed for later: backlog entries above the mark cmd_start recorded. Never dies, always returns 0.
hw_section_later() {
  local mark bl lines
  say "## Filed for later"; say ""
  mark=$(st -r '.backlog_at_start | if type == "number" and . == floor and . >= 0 then tostring else empty end' 2>/dev/null) || mark=""
  if [[ ! "$mark" =~ ^[0-9]+$ ]]; then say "Not recorded for this run."; say ""; return 0; fi
  bl=$(hw_kit backlog list --status all --json 2>/dev/null) || bl=""
  lines=$(jq -r --argjson m "$mark" '[.[]? | select(.num > $m)] | sort_by(.num) | .[] | "- B-\(.num) (\(.kind)): \(.title)"' <<<"$bl" 2>/dev/null) || lines=""
  if [[ -z "$lines" ]]; then say "Nothing was filed for later."
  else printf '%s\n' "$lines" | hw_clean; say 'Look at them with `kit-status backlog list`.'; fi
  say ""
  return 0
}
hw_write_report() {
  local out="$HW_DIR/report-$RUN.md" tmp slug state; tmp=$(mktemp "$HW_DIR/.tmp.XXXXXX") || die "can't write in $HW_DIR"
  state=$(st -r '.stop_reason // empty'); state=${state:-"still running"}
  {
    say "# Hawthorne report $RUN"; say ""
    st -r --arg state "$state" '"**\([.tasks[] | select(.status == "done")] | length)/\(.tasks | length) tasks, \([.tasks[] | select(.status == "parked")] | length) parked, stopped: \($state)**\(if .stop_detail then " (\(.stop_detail))" else "" end)"' | hw_clean
    say ""
    # R27: heartbeats that weren't sent, with why (the run's notes; never the notifier's output)
    st -r '[.log[].text | select(startswith("heartbeat sent") or startswith("heartbeat not sent"))] as $h
      | [$h[] | select(startswith("heartbeat not sent"))] as $n
      | if ($n | length) == 0 then empty
        else "Heartbeats: \($n | length) of \($h | length) not sent (\([$n[] | ltrimstr("heartbeat not sent: ")] | unique_by(.) | join("; ")))" end' | hw_clean
    [[ -z "$(st -r '[.log[].text | select(startswith("heartbeat not sent"))] | first // empty')" ]] || say ""
    for slug in $(st -r '.specs[].slug'); do hw_kit "$slug" --line 2>/dev/null | hw_clean; done
    say ""
    hw_section_needs
    hw_section_decided
    hw_section_later
    hw_section_actions
    hw_section_evidence
    hw_section_timeline
    hw_section_next
  } > "$tmp"
  local red="$tmp.red" wf="$tmp.warn" src rc=0 warn
  redact_ids "$MAIN" < "$tmp" > "$red" || rc=$?
  src=$red; warn=""
  if (( rc == 3 )); then
    warn="**Warning:** the kit's IDENTIFIER_PATTERNS couldn't be applied, so only the built-in id rules ran. Check that value in $(kc_config_name)."
  elif (( rc != 0 )); then  # a night's report is never lost, but it says so when it couldn't be redacted
    src=$tmp  # $red is partial or empty: the unredacted report is the only full copy, and nothing below overwrites it
    warn="**Warning:** id redaction failed, so this report may still hold account ids and ARNs. Don't forward it as it is."
  fi
  if [[ -n "$warn" ]]; then
    # Before the first section; if that can't be done, the warning goes on top of the file instead; if that can't
    # be done either, the report goes out without it. The warning goes into its own file: $src is never rewritten.
    if awk -v w="$warn" '!d && /^## / { print w; print ""; d=1 } { print } END { if (!d) { print ""; print w } }' "$src" > "$wf" \
      || { printf '%s\n\n' "$warn"; cat "$src"; } > "$wf"; then
      src=$wf
    fi
  fi
  mv "$src" "$out"; rm -f "$tmp" "$red" "$wf"
}
cmd_report() {
  hw_run "${1:-}"
  hw_write_report
  cat "$HW_DIR/report-$RUN.md"
}
