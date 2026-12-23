# shellcheck shell=bash
# shellcheck disable=SC2016  # single quotes hold jq
# A stage is one Hawthorne run. Moab prepares it, checks it may start, starts it with `hawthorne start`, and reads the
# outcome back from the run file. There is no other runner. Needs campaign.sh.

HW() { "$CORE_HOME/bin/hawthorne" "$@"; }
mb_run_json() { echo "$MAIN/.agent/hawthorne/run-$1.json"; }
mb_repos() { if kc_multi; then kc_repos "$MAIN"; else echo "$MAIN"; fi; }
mb_base_of() { base_branch "$1" "$MAIN"; }
mb_branch_for() {  # mb_branch_for <stage> <slug>: the stage's review branch for that spec
  local s; s=$(tr '[:upper:]' '[:lower:]' <<<"$1"); echo "${PREFIX}${C}-${s}-${2}"
}

# Reads each started stage's outcome from its run file. A run stopped by the user is resumable; any other end is final.
mb_sync() {
  local id run rj
  while IFS=$'\t' read -r id run; do
    [[ -n "$id" ]] || continue
    rj=$(mb_run_json "$run"); [[ -f "$rj" ]] || continue
    if [[ "$(jq -r '.finished_at // ""' "$rj")" == "" ]]; then continue; fi
    mb_update '(.stages[] | select(.id == $id)) |= (
        .status = (if $r.stop_reason == "stopped" then "stopped" else "finished" end)
        | .finished_at = (if $r.stop_reason == "stopped" then null else $now end)
        | .outcome = {stop_reason: $r.stop_reason, total: ($r.tasks | length), done: ([$r.tasks[] | select(.status == "done")] | length),
                      parked: ([$r.tasks[] | select(.status == "parked")] | length),
                      decisions: [$r.decisions[] | {slug, d, task, option, risk: (.risk // null)}],
                      spent_usd: ($r.spent_usd // 0), used_seconds: ($r.used_seconds // 0), report: ".agent/hawthorne/report-\($r.id).md"})
      | (if all(.stages[]; .status == "finished") and .status == "running" then .status = "approved" else . end)
      | (if .status == "running" and ([.stages[] | select(.status == "running")] | length) == 0 then .status = "approved" else . end)
      | (if $r.stop_reason == "stopped" then . else (.stages[] | select(.id == $id)) |= (.tips = $tips) end)
      | note("\($id) \(if $r.stop_reason == "stopped" then "stopped mid-stage" else "finished, stopped: \($r.stop_reason)" end)")' \
      --arg id "$id" --argjson r "$(jq -c . "$rj")" --argjson tips "$(mb_stage_tips_json "$id")"
  done < <(st -r '.stages[] | select(.status == "running") | [.id, .run] | @tsv')
  mb_detect_merges
}
# Where each of a stage's branches ended, per repo: [{repo, branch, sha}]. Kept when the stage finishes, so a merge
# is still seen after the user deletes the branch, and still seen when they add commits to it before merging.
mb_stage_tips() {  # mb_stage_tips <stage>
  local b r sha
  while IFS= read -r b; do
    [[ -n "$b" ]] || continue
    while IFS= read -r r; do
      sha=$(git -C "$r" rev-parse --verify -q "refs/heads/$b") || continue
      jq -cn --arg r "$(if kc_multi; then kc_repo_name "$r" "$MAIN"; else echo .; fi)" --arg b "$b" --arg s "$sha" '{repo: $r, branch: $b, sha: $s}'
    done < <(mb_repos)
  done < <(st -r --arg s "$1" '.stages[] | select(.id == $s) | .branches[].branch')
}
mb_stage_tips_json() { mb_stage_tips "$1" | jq -cs .; }
# A finished stage is merged once everything its branches held is in the base, in every repo. The user merges in git;
# recording it with `moab checkin --merged` is then optional. A squash or rebase merge is seen too (git_holds), unless
# the code was changed again since; --merged covers that.
mb_detect_merges() {
  local id tips r sha all n
  while IFS=$'\t' read -r id tips; do
    [[ -n "$id" ]] || continue
    [[ "$tips" == "[]" || "$tips" == null ]] && tips=$(mb_stage_tips_json "$id")
    all=1; n=0
    while IFS=$'\t' read -r r sha; do
      [[ -n "$sha" ]] || continue
      n=$((n + 1)); [[ "$r" == . ]] && r=$MAIN || r=$MAIN/$r
      git_holds "$r" "$(mb_base_of "$r")" "$sha" || { all=0; break; }
    done < <(jq -r '.[] | [.repo, .sha] | @tsv' <<<"$tips")
    (( all && n > 0 )) || continue
    mb_update '(.stages[] | select(.id == $id)) |= (.merged_at = $now) | note("\($id) is merged into the base (seen in git)")' --arg id "$id"
  done < <(st -r '.stages[] | select(.status == "finished" and .merged_at == null) | [.id, (.tips // [] | tojson)] | @tsv')
}

mb_next_stage() {  # the earliest stage that isn't finished: prints its id, or nothing
  st -r '[.stages[] | select(.status == "pending" or .status == "prepped" or .status == "stopped")] | first | .id // empty'
}
mb_deps_state() {  # mb_deps_state <stage>: "ok", or "stack <dep>" when one unmerged dep can be stacked on, or "no <why>"
  st -r --arg s "$1" '
    . as $c | (.stages[] | select(.id == $s)) as $t
    | [$t.deps[] as $d | $c.stages[] | select(.id == $d)] as $deps
    | ([$deps[] | select(.status != "finished")] | map(.id)) as $unfinished
    | ([$deps[] | select(.status == "finished" and .merged_at == null)] | map(.id)) as $unmerged
    | if ($unfinished | length) > 0 then "no \($s) waits for \($unfinished | join(", ")) to finish"
      elif ($unmerged | length) == 0 then "ok"
      elif ($unmerged | length) == 1 then "stack \($unmerged[0])"
      else "no \($s) waits for \($unmerged | join(", ")) to be merged (only one stage can be stacked on)" end'
}
mb_checked_in() {  # 0 when no stage has finished since the last check-in (approval counts as the first)
  st -e '([.stages[] | .finished_at // empty] | max) as $f | ([.checkins[]?.at] + [.approved.at] | max) as $k
    | ($f == null) or ($k != null and $k >= $f)' >/dev/null
}
mb_unattended_ok() {  # prints why tonight can't skip its check-in, one reason a line; silent when it may
  st -r --argjson max "$(ka_get MOAB_MAX_UNATTENDED_NIGHTS)" '
    ([.stages[] | select(.finished_at != null)] | sort_by(.finished_at) | last) as $f
    # The last stage was attended when a check-in (or the approval) came after the stage before it finished, and before it started.
    | ([.stages[] | select(.finished_at != null and .id != $f.id and .finished_at <= $f.started_at) | .finished_at] | max) as $prev
    | ([(.checkins[]?.at), .approved.at] | map(select(. != null and . <= $f.started_at)) | max) as $k
    | [ (if ([.options.unattended_nights, $max] | min) < 2 then "UNATTENDED_NIGHTS is 1: every night starts after a check-in" else empty end),
        (if $k != null and ($prev == null or $k >= $prev) then empty else "\($f.id) itself ran without a check-in: never more than 2 nights in a row" end),
        (if $f.outcome.parked > 0 then "\($f.id) parked \($f.outcome.parked) task\(if $f.outcome.parked == 1 then "" else "s" end)" else empty end),
        (if ([$f.outcome.decisions[]? | select(.risk != "low")] | length) > 0 then "\($f.id) decided something of medium or high risk" else empty end),
        (if ($f.exit | length) == 0 or any($f.exit[]; .result != "pass") then "\($f.id) didn'"'"'t pass every exit criterion" else empty end),
        (if $f.outcome.stop_reason != "all-done" then "\($f.id) stopped on \($f.outcome.stop_reason), not all-done" else empty end)
      ] | .[]'
}

# ---- prep: at a check-in, with the user there ---------------------------------------------------------------------
mb_delegation_file() {  # mb_delegation_file <stage> → path: the campaign's delegation rules and scope limits, for init
  local f="$CD/delegation-$1.md" parsed; parsed=$(mb_parse < "$MDFILE")
  { jq -r '.delegation' <<<"$parsed"; printf '\n## Scope limits (the campaign'"'"'s: never cross them)\n%s\n' "$(jq -r .limits <<<"$parsed")"; } > "$f"
  echo "$f"
}
cmd_prep() {
  mb_campaign "${1:-}"; mb_need_state; shift
  local want="" stack=0
  while (( $# )); do
    case "$1" in
      --stage) want=${2:-}; shift 2 || die "--stage needs an id" ;;
      --stack) stack=1; shift ;;
      *) die "unknown argument: $1 (moab prep <campaign> [--stage <id>] [--stack])" ;;
    esac
  done
  mb_require_main; mb_sync
  case "$(st -r .status)" in closed) die "campaign $C is closed" ;; draft) die "approve campaign.md first, from your own shell: moab approve $C" ;; paused) die "the campaign is paused: moab resume $C" ;; esac
  [[ "$(st -r .approved.sha)" == "$(mb_sha)" ]] || die "campaign.md changed since it was approved. Show the user the diff; they approve it from their shell: moab approve $C"
  [[ -z "$(st -r '[.stages[] | select(.status == "running")] | first | .id // empty')" ]] || die "a stage is running: moab status $C"
  local s; s=${want:-$(mb_next_stage)}; [[ -n "$s" ]] || die "every stage has finished: close the campaign with /moab close $C"
  local status; status=$(st -r --arg s "$s" '.stages[] | select(.id == $s) | .status'); [[ -n "$status" ]] || die "no stage $s"
  [[ "$status" != finished ]] || die "$s has finished"
  [[ "$status" != stopped ]] || die "$s was stopped mid-stage: continue it with moab resume $C"
  if ! mb_checked_in; then
    local why; why=$(mb_unattended_ok)
    [[ -z "$why" ]] || die "check in first: a stage finished since the last check-in. (Skipping it needs UNATTENDED_NIGHTS=2 and a clean night: $(tr '\n' ';' <<<"$why" | sed 's/;$//; s/;/; /g').)"
  fi
  local deps from_stage=""; deps=$(mb_deps_state "$s")
  case "$deps" in
    ok) (( stack == 0 )) || die "$s has nothing unmerged to stack on: leave out --stack" ;;
    stack\ *) from_stage=${deps#stack }; (( stack )) || die "$s depends on $from_stage, which isn't merged yet. Merge its review first (then record it: moab checkin $C --record ... --merged $from_stage), or stack $s on it: moab prep $C --stack" ;;
    no\ *) die "${deps#no }" ;;
  esac
  # The stage's scope as Hawthorne flags: its specs, any task subset, its own branch, and the branch it stacks on.
  local -a slugs=() args=(); local slug tasks b fb _mbs_stk _mbs_on
  _mbs_stk=$(st -c --arg s "$s" '.stages[] | select(.id == $s) | .stack // []')
  while IFS=$'\t' read -r slug tasks; do
    slugs+=("$slug"); b=$(mb_branch_for "$s" "$slug"); args+=(--ship "$slug=$b")
    [[ "$tasks" == "-" ]] || args+=(--only "$slug=$tasks")
    _mbs_on=$(jq -r --arg sl "$slug" 'map(select(.slug == $sl)) | first | .on // empty' <<<"$_mbs_stk")
    if [[ -n "$_mbs_on" ]]; then
      args+=(--from "$slug=$(mb_branch_for "$s" "$_mbs_on")")
    elif [[ -n "$from_stage" ]]; then
      fb=$(st -r --arg d "$from_stage" --arg sl "$slug" '.stages[] | select(.id == $d) | (.branches | map(select(.slug == $sl)) | first | .branch) // (if (.branches | length) == 1 then .branches[0].branch else empty end)')
      [[ -n "$fb" ]] || die "$from_stage has several branches and none for $slug: $s can't be stacked on it"
      args+=(--from "$slug=$fb")
    fi
  done < <(st -r --arg s "$s" '.stages[] | select(.id == $s) | .covers[] | [.slug, (if .tasks then (.tasks | join(",")) else "-" end)] | @tsv')
  local deleg budget; deleg=$(mb_delegation_file "$s"); budget=$(st -r '.budget.hours * 60 | floor')m
  args+=(--budget "$budget" --delegation-file "$deleg" --campaign "$C/$s")
  [[ "$(st -r '.budget.usd_night // ""')" == "" ]] || args+=(--max-usd "$(st -r .budget.usd_night)")
  say "== hawthorne preflight ${slugs[*]}"
  HW preflight "${slugs[@]}" || die "Hawthorne's preflight failed (above), so $s isn't prepared"
  local out run; out=$(HW init "${slugs[@]}" "${args[@]}") || die "hawthorne init failed: $out"
  say "$out"; run=$(cat "$MAIN/.agent/hawthorne/current")
  say "== hawthorne dry-run"; HW dry-run "$run" || die "the dry run failed, so $s isn't prepared"
  say "== hawthorne overlay"; HW overlay "$run" || die "the overlay failed, so $s isn't prepared"
  mb_update '(.stages[] | select(.id == $s)) |= (.status = "prepped" | .run = $run | .prepped_at = $now | .from = (if $f == "" then null else $f end)
      | .branches = $b) | note("\($s) prepared: run \($run)\(if $f != "" then ", stacked on \($f)" else "" end)")' \
    --arg s "$s" --arg run "$run" --arg f "$from_stage" \
    --argjson b "$(jq -c '[.specs[] | {slug, branch: .ship, from}]' "$(mb_run_json "$run")")"
  say ""
  say "$s is prepared: run $run. Read the dry run and overlay with the user. Then the user approves and starts it:"
  say "  hawthorne approve $run"
  say "  moab start $C        (from their own shell)"
}

# ---- preflight: every check, from the user's shell ----------------------------------------------------------------
PF_BAD=0 PF_LINES=()
pf() { PF_LINES+=("$1  $2"); say "$1  $2"; [[ "$1" != FAIL ]] || PF_BAD=1; }
mb_remote_of() {  # mb_remote_of <repo> <branch>: its upstream remote, else origin, else nothing
  local r; r=$(git -C "$1" config --get "branch.$2.remote" 2>/dev/null) && { echo "$r"; return; }
  git -C "$1" remote get-url origin >/dev/null 2>&1 && echo origin
}
mb_pull_base() {  # mb_pull_base <repo>: fetch and fast-forward the base only. Never forces, never merges into it.
  local r=$1 b rem lab l t
  b=$(mb_base_of "$r"); lab=""; kc_multi && lab="$(kc_repo_name "$r" "$MAIN"): "
  rem=$(mb_remote_of "$r" "$b")
  if [[ -z "$rem" ]]; then pf note "${lab}no remote: $b is used as it is"; return; fi
  if ! git -C "$r" fetch -q "$rem" "$b" 2>/dev/null; then pf FAIL "${lab}couldn't fetch $b from $rem: check the network and your git credentials"; return; fi
  l=$(git -C "$r" rev-parse -q --verify "refs/heads/$b") || { pf FAIL "${lab}no local $b"; return; }
  t=$(git -C "$r" rev-parse -q --verify FETCH_HEAD) || { pf FAIL "${lab}the fetch gave no $b"; return; }
  if [[ "$l" == "$t" ]]; then pf ok "${lab}$b is up to date with $rem"
  elif git -C "$r" merge-base --is-ancestor "$l" "$t"; then
    if [[ "$(git -C "$r" symbolic-ref --short -q HEAD)" == "$b" ]]; then git -C "$r" merge -q --ff-only "$t" || { pf FAIL "${lab}couldn't fast-forward $b"; return; }
    else git -C "$r" update-ref "refs/heads/$b" "$t" "$l" || { pf FAIL "${lab}couldn't fast-forward $b"; return; }; fi
    pf ok "${lab}pulled $b: $(git -C "$r" rev-list --count "$l..$t") new commit(s) from $rem"
  elif git -C "$r" merge-base --is-ancestor "$t" "$l"; then pf FAIL "${lab}$b has commits $rem doesn't: push or drop them first, so every stage starts from what's reviewed"
  else pf FAIL "${lab}$b and $rem/$b have diverged: sort that out by hand"; fi
}
mb_merge_base_into() {  # mb_merge_base_into <repo> <branch> [<create from>]: the base, merged into a stage branch, without a checkout
  local r=$1 br=$2 from=${3:-} b lab out rc tree c cur
  b=$(mb_base_of "$r"); lab=""; kc_multi && lab="$(kc_repo_name "$r" "$MAIN"): "
  if ! git -C "$r" rev-parse -q --verify "refs/heads/$br" >/dev/null; then
    [[ -n "$from" ]] || return 0  # not created yet: the lead creates it from the base
    git -C "$r" rev-parse -q --verify "refs/heads/$from" >/dev/null || return 0
    git -C "$r" branch -q "$br" "$from" || { pf FAIL "${lab}couldn't create $br from $from"; return; }
    pf ok "${lab}created $br from $from (stacked)"
  fi
  if git -C "$r" merge-base --is-ancestor "$b" "$br"; then pf ok "${lab}$br already has $b"; return; fi
  out=$(git -C "$r" merge-tree --write-tree --name-only "$br" "$b" 2>&1); rc=$?
  if (( rc == 1 )); then
    pf FAIL "${lab}merging $b into $br conflicts in: $(sed -n '2,/^$/p' <<<"$out" | grep -v '^$' | head -n 10 | paste -sd' ')  (parked, not guessed: resolve it by hand, or re-plan)"
    return
  fi
  (( rc == 0 )) || { pf FAIL "${lab}git merge-tree failed: $(tail -n1 <<<"$out")"; return; }
  tree=$(head -n1 <<<"$out"); cur=$(git -C "$r" rev-parse "refs/heads/$br")
  if ! c=$(git -C "$r" commit-tree "$tree" -p "$cur" -p "$b" -m "Merge $b into $br (moab preflight)") \
     || ! git -C "$r" update-ref "refs/heads/$br" "$c" "$cur"; then
    pf FAIL "${lab}couldn't write the merge of $b into $br"; return
  fi
  pf ok "${lab}merged $b into $br"
}
mb_preflight() {  # mb_preflight <stage> <usage-reset 0|1>: sets PF_BAD and PF_LINES; records the result
  local s=$1 reset=$2 run rj hours out rc line
  PF_BAD=0; PF_LINES=()
  run=$(st -r --arg s "$s" '.stages[] | select(.id == $s) | .run // empty'); rj=$(mb_run_json "$run")
  hours=$(st -r '.budget.hours')
  # Checks without side effects first: if any fails, nothing is fetched or merged.
  if [[ -n "$run" && -f "$rj" && "$(jq -r '.approved.sha // ""' "$rj")" != "" ]]; then pf ok "run $run is approved"
  else pf FAIL "the stage's run isn't approved: hawthorne approve $run"; fi
  # Budget: days, money, and last night's usage limit.
  local day days spent cap total
  day=$(mb_view 'view | .day'); days=$(st -r .budget.days)
  if (( day > days )); then pf FAIL "no days left: day $day of a $days-day budget. Re-plan or close: /moab checkin $C"
  else pf ok "day $(( day > 0 ? day : 1 )) of $days"; fi
  spent=$(mb_view 'view | .spent_usd'); cap=$(st -r '.budget.usd_night // ""'); total=$(st -r '.budget.usd_total // ""')
  if [[ -n "$total" ]]; then
    if jq -en --argjson s "$spent" --argjson c "${cap:-0}" --argjson t "$total" '$t - $s >= $c and $t - $s > 0' >/dev/null; then
      pf ok "spend: \$$spent of \$$total, enough for a night$([[ -n "$cap" ]] && printf ' (\$%s)' "$cap")"
    else pf FAIL "spend: \$$spent of \$$total leaves less than a night's \$${cap:-0}"; fi
  fi
  if [[ "$(st -r '([.stages[] | select(.finished_at != null)] | sort_by(.finished_at) | last | .outcome.stop_reason) // ""')" == usage-limit ]] && (( ! reset )); then
    pf FAIL "the last stage stopped on a usage limit. Once it has reset, start with: moab start $C --usage-reset"
  fi
  # Credentials: Claude's login always; the kit's own, or its statement that it has none.
  out=$(kc_claude_login "$hours"); rc=$?
  case $rc in 0) pf ok "claude: ${out#OK }" ;; *) pf FAIL "claude: ${out#* } (re-plan the stage if it can't be renewed)" ;; esac
  out=$("$CORE_HOME/bin/kit-info" credentials "$hours" 2>&1); rc=$?
  case $rc in
    0) pf ok "credentials: ${out#OK }" ;;
    3) pf FAIL "credentials: ${out#UNKNOWN } UNKNOWN means stop: if the kit needs none, its adapter says KIT_CREDENTIALS=none" ;;
    *) pf FAIL "credentials: ${out#EXPIRED }: renew them, or re-plan the stage so it doesn't need them" ;;
  esac
  # Tools, disk and the kit's own checks.
  while IFS= read -r line; do
    case "$line" in FAIL\ *) pf FAIL "health: ${line#FAIL }" ;; WARN\ *) pf note "health: ${line#WARN }" ;; esac
  done < <(cd "$MAIN" && "$CORE_HOME/bin/kit-info" health --no-verify 2>&1)
  # Then the base: pulled, and merged into the stage's branches; then Hawthorne's own preflight, which runs verify on it.
  if (( PF_BAD == 0 )); then
    local r slug br from
    while IFS= read -r r; do mb_pull_base "$r"; done < <(mb_repos)
    while IFS=$'\t' read -r slug br from; do
      while IFS= read -r r; do mb_merge_base_into "$r" "$br" "${from#-}"; done < <(mb_repos)
    # A branch stacked on another branch of this stage is cut by the lead at its first task, from the tip that holds the
    # night's work: creating it here would cut it from the other branch before that work exists.
    done < <(st -r --arg s "$s" '.stages[] | select(.id == $s) | [.branches[].branch] as $own | .branches[]
      | (.from // "-") as $f | [.slug, .branch, (if ($own | index($f)) != null then "-" else $f end)] | @tsv')
  fi
  if (( PF_BAD == 0 )); then
    local -a slugs; mapfile -t slugs < <(st -r --arg s "$s" '.stages[] | select(.id == $s) | .covers[].slug')
    out=$(cd "$MAIN" && HW preflight "${slugs[@]}" 2>&1); rc=$?
    while IFS= read -r line; do
      case "$line" in "ok    "*) pf ok "${line#ok    }" ;; "FAIL  "*) pf FAIL "${line#FAIL  }" ;; "note  "*) pf note "${line#note  }" ;; esac
    done <<<"$out"
    (( rc == 0 )) || PF_BAD=1
  fi
  mb_update '.preflight += [{at: $now, stage: $s, ok: ($bad == "0"), lines: $l}] | note("\($s) preflight: \(if $bad == "0" then "PASS" else "FAIL" end)")' \
    --arg s "$s" --arg bad "$PF_BAD" --argjson l "$(printf '%s\n' "${PF_LINES[@]}" | jq -Rn '[inputs]')"
}
cmd_preflight() {
  mb_campaign "${1:-}"; mb_need_state; shift; mb_refuse_if_agent "preflight $C"
  local reset=0; [[ "${1:-}" == --usage-reset ]] && reset=1
  mb_sync
  local s; s=$(st -r '[.stages[] | select(.status == "prepped")] | first | .id // empty'); [[ -n "$s" ]] || die "no stage is prepared: /moab checkin $C"
  mb_preflight "$s" "$reset"
  if (( PF_BAD )); then say "preflight $s: FAIL"; exit 1; fi
  say "preflight $s: PASS"
}

# ---- start, stop, resume ---------------------------------------------------------------------------------------
cmd_start() {
  mb_campaign "${1:-}"; mb_need_state; shift; mb_refuse_if_agent "start $C"
  # Moab doesn't check N: hawthorne refuses a bad value in its own words.
  local reset=0 hwf=()
  while (( $# )); do
    case "$1" in
      --usage-reset) reset=1 ;;
      --per-session) [[ $# -ge 2 ]] || die "--per-session needs a value"; hwf+=("$1" "$2"); shift ;;
      -*) die "moab start: unknown flag $1" ;;
    esac
    shift
  done
  mb_sync
  case "$(st -r .status)" in closed) die "campaign $C is closed" ;; draft) die "approve campaign.md first: moab approve $C" ;; paused) die "the campaign is paused: moab resume $C" ;; esac
  [[ "$(st -r .approved.sha)" == "$(mb_sha)" ]] || die "campaign.md changed since you approved it. Read the change, then: moab approve $C"
  [[ -z "$(st -r '[.stages[] | select(.status == "running")] | first | .id // empty')" ]] || die "a stage is already running: moab status $C"
  [[ -z "$(st -r '[.stages[] | select(.status == "stopped")] | first | .id // empty')" ]] || die "a stage was stopped mid-stage: continue it with moab resume $C"
  local s; s=$(st -r '[.stages[] | select(.status == "prepped")] | first | .id // empty')
  [[ -n "$s" ]] || die "no stage is prepared. At the check-in: /moab checkin $C"
  if ! mb_checked_in; then
    local why; why=$(mb_unattended_ok)
    [[ -z "$why" ]] || die "no check-in since the last stage finished, and tonight can't skip it: $(tr '\n' ';' <<<"$why" | sed 's/;$//; s/;/; /g'). Check in: /moab checkin $C"
    say "no check-in since the last stage: allowed, because UNATTENDED_NIGHTS=2 and last night was clean"
  fi
  say "== preflight $s"
  mb_preflight "$s" "$reset"
  if (( PF_BAD )); then say "preflight $s: FAIL. The stage doesn't start; the reasons are in the next check-in."; exit 1; fi
  local run; run=$(st -r --arg s "$s" '.stages[] | select(.id == $s) | .run')
  say "== hawthorne start $run"
  MOAB_STAGE_RUN=$run HW start "$run" ${hwf[@]+"${hwf[@]}"} || die "hawthorne start refused (above). $s stays prepared."
  mb_update '(.stages[] | select(.id == $s)) |= (.status = "running" | .started_at = $now) | .started = (.started // $now) | .status = "running"
    | note("\($s) started: run \(.stages[] | select(.id == $s) | .run)")' --arg s "$s"
  say "moab: $C stage $s started. Tomorrow: /moab checkin $C"
}
cmd_stop() {
  mb_campaign "${1:-}"; mb_need_state; mb_sync
  local s run; s=$(st -r '[.stages[] | select(.status == "running")] | first | .id // empty')
  if [[ -n "$s" ]]; then
    run=$(st -r --arg s "$s" '.stages[] | select(.id == $s) | .run')
    HW stop "$run" || die "hawthorne couldn't be asked to stop (above)"
  fi
  mb_update '.status = (if .status == "closed" then .status else "paused" end) | note("paused by the user\(if $s != "" then ", stopping \($s)" else "" end)")' --arg s "$s"
  if [[ -n "$s" ]]; then say "moab: $C paused. $s finishes its current step and checkpoints; continue it with: moab resume $C"
  else say "moab: $C paused. Nothing was running. Continue with: moab resume $C"; fi
}
cmd_resume() {
  mb_campaign "${1:-}"; mb_need_state; shift; mb_refuse_if_agent "resume $C"
  local hwf=()
  while (( $# )); do
    case "$1" in
      --new-overlay) hwf+=("$1") ;;
      --per-session) [[ $# -ge 2 ]] || die "--per-session needs a value"; hwf+=("$1" "$2"); shift ;;
      -*) die "moab resume: unknown flag $1" ;;
    esac
    shift
  done
  mb_sync
  [[ "$(st -r .status)" != closed ]] || die "campaign $C is closed"
  [[ -z "$(st -r '[.stages[] | select(.status == "running")] | first | .id // empty')" ]] || die "$(st -r '[.stages[] | select(.status == "running")] | first | .id') is still stopping. Wait for it: moab status $C"
  local s run; s=$(st -r '[.stages[] | select(.status == "stopped")] | first | .id // empty')
  if [[ -z "$s" ]]; then
    (( ${#hwf[@]} )) && say "moab: ${hwf[*]} wasn't used: no stage was mid-way"
    mb_update '.status = (if .started then "running" else "approved" end) | .status = (if ([.stages[] | select(.status == "running")] | length) == 0 then "approved" else .status end) | note("resumed by the user")'
    say "moab: $C resumed. Nothing was mid-stage; the next stage starts after a check-in: /moab checkin $C"; return 0
  fi
  [[ "$(st -r .approved.sha)" == "$(mb_sha)" ]] || die "campaign.md changed since you approved it: moab approve $C"
  run=$(st -r --arg s "$s" '.stages[] | select(.id == $s) | .run')
  MOAB_STAGE_RUN=$run HW resume "$run" ${hwf[@]+"${hwf[@]}"} || die "hawthorne couldn't resume run $run (above). The campaign stays paused."
  mb_update '(.stages[] | select(.id == $s)) |= (.status = "running") | .status = "running" | note("\($s) resumed by the user")' --arg s "$s"
  say "moab: $C resumed: $s continues (run $run)."
}
