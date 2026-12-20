# shellcheck shell=bash
# shellcheck disable=SC2154  # MAIN, SPECS_DIR, CTX, ... come from store.sh
# kit-status --check: the status file against git and the files on disk. It reports, and never repairs.
# MISMATCH = the status claims something reality contradicts (exit 1). note = worth knowing, not wrong.

MISMATCHES=0; NOTES=0; CHECK_SLUG=""; CHECK_SHIP=""; CHECK_BRANCH=""
mismatch() { printf 'MISMATCH  %s: %s\n' "$CHECK_SLUG" "$*"; MISMATCHES=$((MISMATCHES + 1)); }
cnote() { printf 'note      %s: %s\n' "$CHECK_SLUG" "$*"; NOTES=$((NOTES + 1)); }
now_epoch() { jq -n --arg n "$(now_ts)" '$n | fromdateiso8601'; }
rank_of() { jq -r -L "$SLIB" 'include "view"; .phase | phase_rank' "$1"; }

# The ship branch a spec's checks read. A Hawthorne stage's branch is ship/<campaign>-sN-<slug>, which no prefix and
# slug give, so when <prefix><slug> is missing the newest run file naming the slug says which branch it is (B-85).
# Each file is read alone: one damaged file must not hide the others.
ship_of() {
  local slug=$1 f rows="" out
  if has_branch "$PREFIX$slug"; then echo "$PREFIX$slug"; return; fi
  while IFS= read -r -d '' f; do
    out=$(jq -c --arg s "$slug" 'select(type == "object") | (.created // "" | tostring) as $c
      | .specs[]? | select(type == "object" and .slug == $s and (.ship | type) == "string" and .ship != "") | {c: $c, ship}' < "$f" 2>/dev/null) || continue
    [[ -n "$out" ]] && rows+=$out$'\n'
  done < <(find "$MAIN/.agent/hawthorne" -maxdepth 1 -type f -name 'run-*.json' -print0 2>/dev/null)
  out=$(jq -rs 'sort_by(.c) | last.ship // empty' <<<"$rows" 2>/dev/null) || out=""
  echo "${out:-$PREFIX$slug}"
}

# Captured first and then grepped: `git log | grep -q` under pipefail fails when grep exits early (SIGPIPE).
cwr_on() { [[ "$(ka_get CHECK_WORKSPACE_REPOS)" == on ]]; }
rhas() { git -C "$1" rev-parse --verify -q "refs/heads/$2" >/dev/null; }  # rhas <repo> <branch>
ws_repos() { local x; x=$(kc_repos "$MAIN") || return 1; printf '%s\n' "$x"; }
task_evidence() {  # task_evidence <slug> <task id> <branch or -> <created> [<repo>]: is there real work behind this task?
  local slug=$1 id=$2 branch=$3 created=$4 g=${5:-$MAIN} base into subjects re
  base=$(base_ref "$g" "$MAIN"); into=$base
  rhas "$g" "$CHECK_SHIP" && into="$CHECK_SHIP"
  [[ -n "$into" ]] || return 1
  # An unmerged branch: its own commits. Measured from ship/<slug>, because a branch cut from it inherits its history.
  if [[ "$branch" != - ]] && rhas "$g" "$branch" \
     && (( $(git -C "$g" rev-list --count "$into..$branch" 2>/dev/null || echo 0) > 0 )); then return 0; fi
  # Worktree branches are deleted after merging, so subjects are the lasting trace: feat(T3): … or the merge itself.
  re="^[a-z]+\\(${id//./\\.}\\)"
  [[ "$branch" != - ]] && re="$re|^Merge branch '${branch//./\\.}'"
  if [[ "$into" == "$CHECK_SHIP" && -n "$base" ]]; then subjects=$(git -C "$g" log --format=%s "$base..$into" 2>/dev/null)
  else subjects=$(git -C "$g" log --format=%s --since="$created" "$into" 2>/dev/null); fi
  grep -Eq "$re" <<<"$subjects" && return 0
  # After the merge, ship/<slug> has nothing left beyond the base: look at the base itself.
  [[ -n "$base" ]] && subjects=$(git -C "$g" log --format=%s --since="$created" "$base" 2>/dev/null) && grep -Eq "$re" <<<"$subjects"
}
evidence_any() {  # evidence_any <task_evidence args>: in a workspace, in any repo
  local r rs
  if main_is_repo; then task_evidence "$@"; return; fi
  rs=$(ws_repos) || return 1
  while IFS= read -r r; do [[ -n "$r" ]] && task_evidence "$@" "$r" && return 0; done <<<"$rs"
  return 1
}
check_branches_ws() {  # check_branches_ws <slug>: the ship branch in every repo plan.md names, or in none
  local slug=$1 plan owns rs r n esc re have="" miss=""
  plan=$(spec_cat "$slug" plan.md 2>/dev/null || true)
  [[ -n "$plan" ]] || return 0
  rs=$(ws_repos) || return 0
  # Repo paths come from the `- owns:` bullets and their more-indented continuation lines (design §2); a plan with
  # no owns bullet is read whole, as in 0.6.0.
  owns=$(awk '
    { match($0, /^[ \t]*/); ind = RLENGTH }
    cont && NF && ind > oind { print; next }
    { cont = 0 }
    $0 ~ /^[ \t]*[-*][ \t]+owns:/ { cont = 1; oind = ind; print }
  ' <<<"$plan")
  [[ -z "$owns" ]] || plan=$owns
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    n=$(kc_repo_name "$r" "$MAIN")
    # The repo path starts a path token: src/app/ is not src/web/src/app/. A prose mention still counts (the plan's reading).
    esc=$(printf '%s' "$n" | sed 's/[].[*^$+?(){}|\\]/\\&/g')
    re="(^|[[:space:]\`'\"(\\[])${esc}/"
    [[ "$plan" =~ $re ]] || continue
    if rhas "$r" "$CHECK_SHIP"; then have+=", $n"; else miss+=", $n"; fi
  done <<<"$rs"
  [[ -n "$have" && -n "$miss" ]] && mismatch "$CHECK_SHIP is in ${have#, } but not in ${miss#, }, which the plan also touches"
  return 0
}

check_tasks() {  # check_tasks <slug> <view file>
  local slug=$1 v=$2 rank merged=0 created nowe id status eff branch ticked has_box age dep_bad why unticked=""
  rank=$(rank_of "$v")
  (( rank >= 8 )) && merged=1
  created=$(jq -r .created "$v"); nowe=$(now_epoch)
  while IFS=$'\t' read -r id status eff branch ticked has_box age dep_bad; do
    [[ -n "$id" ]] || continue
    if [[ "$status" == "done" ]]; then
      if ! evidence_any "$slug" "$id" "$branch" "$created"; then
        if [[ "$ticked" == true ]]; then cnote "$id is marked done with no commits found; it is ticked in tasks.md, so it may have been done outside the pipeline"
        elif (( merged )); then cnote "$id: can't confirm from git after the merge (squashed, or branches deleted)"
        elif [[ "$branch" == - ]]; then mismatch "$id marked done, but no branch was recorded and no commit named '($id)' exists on $CHECK_SHIP"
        elif has_branch "$branch"; then mismatch "$id marked done, but its branch $branch has no commits"
        else mismatch "$id marked done, but its branch $branch doesn't exist and no commit named '($id)' exists on $CHECK_SHIP"; fi
      fi
      [[ "$has_box" == true && "$ticked" != true ]] && unticked+=" $id"
    fi
    if [[ "$status" == in_progress ]]; then
      [[ "$branch" != - ]] && ! has_branch "$branch" && mismatch "$id in progress, but its branch $branch doesn't exist"
      (( age >= 3 )) && cnote "$id has been in progress for $age days"
    fi
    if [[ "$ticked" == true && "$status" != "done" ]]; then
      if [[ "$status" == blocked ]]; then mismatch "$id is marked blocked, but it's ticked done in tasks.md"
      else cnote "$id is ticked in tasks.md but '$status' here: counted as done outside the pipeline"; fi
    fi
    [[ "$dep_bad" != - && ( "$status" == "done" || "$status" == in_progress ) ]] && mismatch "$id is '$status' while what it depends on isn't done: $dep_bad"
    (( rank >= 4 && rank <= 7 )) && [[ "$eff" != "done" ]] && mismatch "phase is $(jq -r .phase "$v"), but $id is still '$eff'"
  done < <(jq -r --argjson n "$nowe" '
      (.tasks | map(select(.eff == "done") | .id)) as $d
      | .tasks[] | [.id, .status, .eff, (.branch // "-"), .ticked, .has_box,
                    (if .started then (($n - (.started | fromdateiso8601)) / 86400 | floor) else 0 end),
                    (((.deps // []) - $d) | if length > 0 then join(",") else "-" end)] | @tsv' "$v")
  [[ -n "$unticked" ]] && cnote "done but unticked in tasks.md:$unticked (normal for pipeline tasks: only Kiro ticks boxes)"
  while read -r why; do [[ -n "$why" ]] && cnote "$why no longer appears in plan.md's ## Task index, but has already started"; done < <(jq -r '.tasks[] | select(.removed_from_plan) | .id' "$v")
  local n; n=$(jq -r .counts.unmatched_ticked "$v"); (( n > 0 )) && cnote "$n ticked box(es) in tasks.md match no plan task"
  # Notes only (R19): an unreadable plan reads as nothing to flag, and --check's exit code stays what it was.
  local plan ids rows tid tf
  plan=$(spec_cat "$slug" plan.md 2>/dev/null) || plan=""
  ids=$(jq -r '[.tasks[] | select(.eff != "done") | .id] | join(" ")' "$v") || ids=""
  rows=$(pp_unflagged "$slug" "$plan" "$MAIN" "$MAIN" "$ids") || rows=""
  while IFS=$'\t' read -r tid tf; do
    [[ -z "$tid" ]] || cnote "$tid owns $tf, a locked test plan.md doesn't pin"
  done <<<"$rows"
  return 0
}
check_sources() {  # the committed tables vs. what was imported
  local slug=$1 v=$2 plan reqs a b id why
  local missing; missing=$(jq -r '.missing_boxes[]? | [.task, .item] | @tsv' "$v") || return 1
  while IFS=$'\t' read -r id why; do
    [[ -n "$id" ]] && mismatch "$id maps to tasks.md item $why, which isn't a box in tasks.md"
  done <<<"$missing"
  # check_tasks gives this note, last (0.6.2's place). Where it doesn't run (a workspace with CHECK_WORKSPACE_REPOS off)
  # 0.6.2 gave none; the note is given here only for a plan that maps tasks to tasks.md items, which is new.
  if kc_multi && ! cwr_on && jq -e '.tasks | any((.tasks_md | type) == "array")' "$v" >/dev/null; then
    local n; n=$(jq -r .counts.unmatched_ticked "$v"); (( n > 0 )) && cnote "$n ticked box(es) in tasks.md match no plan task"
  fi
  plan=$(spec_cat "$slug" plan.md 2>/dev/null || true)
  if [[ -n "$plan" ]] && has_section "Task index" <<<"$plan"; then
    local hdr; hdr=$(md_header "Task index" <<<"$plan") || hdr='[]'
    a=$(md_table "Task index" <<<"$plan" | task_rows "$hdr" | jq -c 'map([.id, .size, (.tasks_md // null)]) | sort') || a=""
    b=$(jq -c '.tasks | map(select((.removed_from_plan | not) and .source == null) | [.id, .size, (.tasks_md // null)]) | sort' "$v")
    [[ "$a" == "$b" ]] || mismatch "plan.md's ## Task index differs from the status file (ids or sizes). Run: kit-status sync $slug"
  fi
  reqs=$(spec_reqs "$slug" 2>/dev/null || true)
  if [[ -n "$reqs" ]] && has_section Milestones <<<"$reqs"; then
    a=$(md_table Milestones <<<"$reqs" | milestone_rows "$(md_header Milestones <<<"$reqs")" | jq -c 'map([.id, .target, (.done_when // null)]) | sort')
    b=$(jq -c '.milestones | map([.id, .target, (.done_when // null)]) | sort' "$v")
    [[ "$a" == "$b" ]] || mismatch "requirements.md's ## Milestones differs from the status file (ids or dates). Run: kit-status sync $slug"
  fi
}
check_phase() {
  local slug=$1 v=$2 phase rank base ship=0 ahead=0 all_ext rv ev rfirst efirst
  phase=$(jq -r .phase "$v")
  rank=$(rank_of "$v")
  has_branch "$CHECK_SHIP" && ship=1
  if main_is_repo; then
    base=$(base_ref "$MAIN")
    (( ship )) && [[ -n "$base" ]] && ahead=$(git -C "$MAIN" rev-list --count "$base..$CHECK_SHIP" 2>/dev/null || echo 0)
  else
    local r rs a
    rs=$(ws_repos) || rs=""
    while IFS= read -r r; do
      [[ -n "$r" ]] || continue
      rhas "$r" "$CHECK_SHIP" || continue
      base=$(base_ref "$r" "$MAIN"); [[ -n "$base" ]] || continue
      a=$(git -C "$r" rev-list --count "$base..$CHECK_SHIP" 2>/dev/null || echo 0); ahead=$((ahead + a))
    done <<<"$rs"
  fi
  all_ext=$(jq -r '(.tasks | length) > 0 and (.tasks | all(.eff != "done" or .external))' "$v")
  (( rank >= 1 )) && ! spec_reqs "$slug" >/dev/null 2>&1 && mismatch "phase is $phase, but neither requirements.md nor bugfix.md is in the checkout, on $PREFIX$slug or on the base branch"
  (( rank >= 2 )) && ! spec_has "$slug" plan.md && [[ "$all_ext" != true ]] && mismatch "phase is $phase, but there's no plan.md"
  if (( rank >= 4 && rank <= 7 && ! ship )); then
    if [[ "$all_ext" == true ]]; then cnote "no $CHECK_SHIP branch; the tasks were all done outside the pipeline"
    else mismatch "phase is $phase, but $CHECK_SHIP doesn't exist"; fi
  fi
  rv=$(jq -r .review.path "$v"); rfirst=$(jq -r .review.first "$v")
  ev=$(jq -r .evidence.path "$v"); efirst=$(jq -r .evidence.first "$v")
  if (( rank >= 5 )); then
    if [[ ! -f "$MAIN/$rv" ]]; then mismatch "phase is $phase, but the review file $rv doesn't exist"
    elif ! grep -qi '^approve' <<<"$rfirst"; then mismatch "phase is $phase, but the review verdict is '$rfirst'"; fi
    if [[ ! -f "$MAIN/$ev" ]]; then mismatch "phase is $phase, but the evidence file $ev doesn't exist"
    elif ! grep -q '^READY' <<<"$efirst"; then mismatch "phase is $phase, but the evidence file says '$efirst'"; fi
    local doc; doc=$(ka_get EVIDENCE_DOCUMENTED); [[ -n "$doc" ]] && doc=$(path_of "$doc" "$slug")
    [[ -z "$doc" || -n "$CHECK_BRANCH" || "$ev" == "$doc" ]] || [[ ! -f "$MAIN/$ev" ]] || cnote "evidence is at $ev; $(ka_get SKILL_SHIP) and the README name $doc"
  fi
  local l; for l in review evidence; do
    local p; p=$(jq -r --arg l "$l" '.links[$l] // empty' "$(status_file "$slug")")
    [[ -n "$p" && ! -f "$MAIN/$p" ]] && mismatch "the $l link points at $p, which doesn't exist"
  done
  if (( ship && ahead > 0 && rank >= 8 && rank <= 9 )); then
    mismatch "marked $phase, but $CHECK_SHIP has $ahead commits that aren't on the base branch (if you squash-merged, this is expected)"
  elif (( ship && ahead == 0 && rank >= 6 && rank <= 7 )); then
    mismatch "phase is $phase, but $CHECK_SHIP is already on the base branch. If it merged: kit-status mark $slug merged"
  fi
  (( rank >= 8 && ! ship )) && cnote "$CHECK_SHIP is gone, so the merge can't be confirmed from git"
  local s; for s in $(jq -r 'if (.stages | length) > 0 then (.deployed | keys) - .stages | .[] else empty end' "$v"); do
    cnote "deployed to $s, which isn't one of the planned stages"
  done
  while IFS=$'\t' read -r s; do [[ -n "$s" ]] && cnote "$s"; done < <(jq -r '.milestones[] | select(.state == "missed") | "milestone \(.id) target \(.target) has passed with \(.left | length) tasks left"' "$v")
  return 0
}
check_decisions() {
  local slug=$1 v=$2 rank id st snap live
  rank=$(rank_of "$v")
  while IFS=$'\t' read -r id st; do
    [[ -n "$id" ]] || continue
    case "$st" in
      open) (( rank >= 6 )) && mismatch "$id is still open at phase $(jq -r .phase "$v")" ;;
      decided) grep -Eq -e "$DEC_ANSWER_ERE" -e '^\*\*Status:\*\*[[:space:]]*decided[[:space:]]+[0-9]{4}-[0-9]{2}-[0-9]{2}[[:space:]]+\([A-Z]\)' <<<"$(cmd_dec_show "$slug" "$id")" || mismatch "$id is decided, but has no recorded answer" ;;
      deferred-with-default) grep -Eq '^\*\*Deferred \([A-Za-z]+\):\*\*' <<<"$(cmd_dec_show "$slug" "$id")" || mismatch "$id is deferred, but records no default" ;;
      decided-by-hawthorne) grep -q '^\*\*Answer (Hawthorne' <<<"$(cmd_dec_show "$slug" "$id")" || mismatch "$id is decided by Hawthorne, but has no recorded answer" ;;
      superseded) ;;
      *) mismatch "$id has no valid status line ('$st') in decisions.md" ;;
    esac
  done < <(jq -r '.decisions[] | [.id, (if .status == "" then "-" else .status end)] | @tsv' "$v")
  while read -r id; do [[ -n "$id" ]] && mismatch "two decisions share the id $id"; done < <(jq -r '.decisions | group_by(.id) | map(select(length > 1) | .[0].id) | .[]' "$v")
  while IFS=$'\t' read -r id st; do [[ -n "$id" ]] && mismatch "$id blocks $st, which isn't a task in this plan"; done < <(jq -r '
    if (.tasks | length) == 0 then empty else (.tasks | map(.id)) as $t | .decisions[] | select(.status == "open") | .id as $i
      | .blocks[] | select(test("^T[0-9]") and (. as $b | $t | index($b) | not)) | [$i, .] | @tsv end' "$v")
  snap=$(jq -c '.links.decisions_open | sort' "$(status_file "$slug")")
  live=$(jq -c '.open_decisions | map(.id) | sort' "$v")
  [[ "$snap" == "$live" ]] || mismatch "the status file lists open decisions $snap, but decisions.md has $live (hand-edited?). Run: kit-status sync $slug"
  return 0
}
check_repo_log() {  # R14: the repo decision log, under the slug "repo", worded as check_decisions
  local f entries id st shown
  f="$MAIN/$(dec_rel repo)"
  [[ -f "$f" ]] || return 0
  entries=$(dec_json repo) || { mismatch "can't read $(dec_rel repo)"; return 0; }
  while IFS=$'\t' read -r id st; do
    [[ -n "$id" ]] || continue
    case "$st" in
      open|superseded) ;;
      decided) shown=$(cmd_dec_show repo "$id"); grep -Eq -e "$DEC_ANSWER_ERE" -e '^\*\*Status:\*\*[[:space:]]*decided[[:space:]]+[0-9]{4}-[0-9]{2}-[0-9]{2}[[:space:]]+\([A-Z]\)' <<<"$shown" || mismatch "$id is decided, but has no recorded answer" ;;
      deferred-with-default) shown=$(cmd_dec_show repo "$id"); grep -Eq '^\*\*Deferred \([A-Za-z]+\):\*\*' <<<"$shown" || mismatch "$id is deferred, but records no default" ;;
      decided-by-hawthorne) shown=$(cmd_dec_show repo "$id"); grep -q '^\*\*Answer (Hawthorne' <<<"$shown" || mismatch "$id is decided by Hawthorne, but has no recorded answer" ;;
      *) mismatch "$id has no valid status line ('$st') in $(dec_rel repo)" ;;
    esac
  done < <(jq -r '.[] | [.id, (if .status == "" then "-" else .status end)] | @tsv' <<<"$entries")
  while read -r id; do [[ -n "$id" ]] && mismatch "two decisions share the id $id"; done < <(jq -r 'group_by(.id) | map(select(length > 1) | .[0].id) | .[]' <<<"$entries")
  return 0
}
check_verify() {  # how stale is the last passing verify in this checkout? Only for a kit whose verify leaves a stamp.
  local slug=$1 v=$2 rank stamp age cur fp="" vc
  [[ -n "$(ka_get VERIFY_STAMP)" ]] || return 0
  rank=$(rank_of "$v"); vc=$(ka_get VERIFY_CMD)
  stamp="$MAIN/$(ka_get VERIFY_STAMP)"; cur=$(current_branch)
  (( rank >= 4 && rank <= 6 )) && [[ "$cur" == "$PREFIX$slug" ]] || return 0
  if [[ ! -f "$stamp" ]]; then mismatch "phase is $(jq -r .phase "$v"), but $vc has no passing run in this checkout"; return 0; fi
  fp=$(kit_fingerprint "$MAIN") || fp=""
  [[ -n "$fp" && "$fp" == "$(cat "$stamp")" ]] || { age=$(( ( $(now_epoch) - $(epoch_of "$stamp") ) / 86400 )); mismatch "phase is $(jq -r .phase "$v"), but source changed since the last passing $vc ($age days ago). Run: $vc $(ka_get VERIFY_FULL_MODE)"; }
  return 0
}
check_one() {
  local slug=$1 v="$CTX/check-$1.json"
  CHECK_SLUG=$slug
  CHECK_SHIP=$(ship_of "$slug"); CHECK_BRANCH=""
  [[ "$CHECK_SHIP" == "$PREFIX$slug" ]] || CHECK_BRANCH=$CHECK_SHIP
  if ! jq -e 'select(.schema == 1)' "$(status_file "$slug")" >/dev/null 2>&1; then
    mismatch "$(status_file "$slug") is corrupt or from a newer kit"; return 0
  fi
  view_json "$slug" > "$v" || return 0
  check_sources "$slug" "$v"
  if ! kc_multi; then check_tasks "$slug" "$v"; check_phase "$slug" "$v"
  elif cwr_on; then check_phase "$slug" "$v"; check_tasks "$slug" "$v"; check_branches_ws "$slug"; fi
  check_decisions "$slug" "$v"
  check_verify "$slug" "$v"
}
count_of() { if (( $1 == 1 )); then printf '%d %s' "$1" "$2"; else printf '%d %s' "$1" "$3"; fi; }

cmd_check() {
  local slug=${1:-} s count=0 stamp age fp
  if [[ -n "$slug" ]]; then
    check_slug "$slug"; store_exists "$slug" || die "no status for '$slug' — run: kit-status init $slug"
    check_one "$slug"; count=1
  else
    for s in $(active_slugs); do
      jq -e 'select(.phase != "closed")' "$(status_file "$s")" >/dev/null 2>&1 || { jq -e . "$(status_file "$s")" >/dev/null 2>&1 && continue; }
      check_one "$s"; count=$((count + 1))
    done
    CHECK_SLUG=repo
    check_repo_log
    CHECK_SLUG=backlog
    bl_check
    CHECK_SLUG=repo
    for s in $(untracked_specs); do
      if cwr_on && spec_has "$s" plan.md; then mismatch "$s has plan.md but no status file (kit-status init $s && kit-status sync $s)"
      else cnote "$s has a spec but no status file (kit-status init $s && kit-status sync $s)"; fi
    done
  fi
  CHECK_SLUG=repo; local vc; vc=$(ka_get VERIFY_CMD)
  kc_multi && ! cwr_on && cnote "git checks not run in multi-repo-workspace mode: task commits, branches and merges are for you to confirm"
  if [[ -n "$(ka_get VERIFY_STAMP)" ]]; then
    stamp="$MAIN/$(ka_get VERIFY_STAMP)"
    if [[ -f "$stamp" ]]; then
      age=$(( ( $(now_epoch) - $(epoch_of "$stamp") ) / 86400 ))
      (( age < 0 )) && age=0
      fp=$(kit_fingerprint "$MAIN") || fp=""
      if [[ -n "$fp" && "$fp" == "$(cat "$stamp")" ]]; then cnote "last passing $vc: $(count_of "$age" day days) ago, on this exact tree ($(current_branch))"
      else cnote "last passing $vc: $(count_of "$age" day days) ago; source has changed since ($(current_branch))"; fi
    else cnote "no passing $vc run in this checkout yet"; fi
  fi
  printf 'CHECK: %s, %s (%s)\n' "$(count_of "$MISMATCHES" mismatch mismatches)" "$(count_of "$NOTES" note notes)" "$(count_of "$count" spec specs)"
  (( MISMATCHES == 0 )) || exit 1
}
