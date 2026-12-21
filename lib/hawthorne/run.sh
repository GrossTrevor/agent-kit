# shellcheck shell=bash
# shellcheck disable=SC2016,SC2015  # single quotes hold jq; in "A && check ok || check bad", check never fails
# hawthorne's state: the run file and what the lead asks and tells it. A script owns this rather than the lead's
# memory, so retries and stop conditions hold through compaction, a crash or a confused model.

die() { printf 'hawthorne: %s\n' "$*" >&2; exit 2; }
say() { printf '%s\n' "$*"; }
# The 12 stop reasons (R24): a run's stop_reason is null or one of these. ADAPTER.md's Notifier section names them too.
HW_STOP_REASONS=(stopped budget all-done all-parked same-failure lead-stalled spend-cap usage-limit verify-broken context usage other)
hw_stop_reason_ok() {  # hw_stop_reason_ok <text>: exactly one of the 12
  local x; for x in "${HW_STOP_REASONS[@]}"; do [[ "$1" == "$x" ]] && return 0; done
  return 1
}
LOCKED=""
hw_unlock() { if [[ -n "$LOCKED" ]]; then kc_lock_release "$LOCKED"; LOCKED=""; fi; return 0; }
trap hw_unlock EXIT

hw_env() {  # sets ROOT, MAIN, HW_DIR, OVERLAY, BASE, SPECS, PREFIX, VC and the verify command
  local marker hint; marker=$(ka_get ENABLE_MARKER); hint=$(ka_get ENABLE_HINT)
  if kc_multi; then
    ROOT=$(kc_find_root "$PWD") || die "not inside a $(ka_get KIT_NAME) workspace (no $marker here or above): $hint first"
  else
    ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git repo"
    kc_find_root "$ROOT" >/dev/null || die "this repo isn't kit-enabled (no $marker): $hint first"
  fi
  MAIN=$(kc_main "$ROOT")
  HW_DIR="$MAIN/.agent/hawthorne"; OVERLAY="$HW_DIR/settings.json"
  # In a workspace each repo has its own base; BASE is the first repo's, for the run file and messages.
  if kc_multi; then local first; first=$(hw_repos | head -n1); BASE=$(if [[ -n "$first" ]]; then hw_base_of "$first"; else cfg_get "$MAIN" BASE_BRANCH; fi); BASE=${BASE:-main}
  else BASE=$(base_branch "$MAIN"); fi
  SPECS=$(kc_specs_dir "$MAIN")
  PREFIX=$(ka_get BRANCH_PREFIX); VC=$(ka_get VERIFY_CMD); FAST=$(ka_get VERIFY_FAST_MODE)
  read -ra HW_VERIFY <<<"$(ka_get VERIFY_BIN)"
  mkdir -p "$HW_DIR" 2>/dev/null || true
}
hw_repos() { kc_repos "$MAIN"; }
hw_base_of() { base_branch "$1" "$MAIN"; }  # hw_base_of <repo>
hw_label() { if kc_multi; then printf '%s: ' "$(kc_repo_name "$1" "$MAIN")"; fi; }  # "<repo>: " in a workspace
hw_repo_with_branch() {  # hw_repo_with_branch <branch>: the first repo that has it
  local r
  while IFS= read -r r; do
    git -C "$r" rev-parse --verify -q "refs/heads/$1" >/dev/null && { echo "$r"; return 0; }
  done < <(hw_repos)
  return 1
}
hw_base_shas() {  # the base's commit; in a workspace "<repo> <sha>" a line. Fails when a base is missing.
  if ! kc_multi; then git -C "$MAIN" rev-parse --verify -q "$BASE"; return; fi
  local r s rc=0
  while IFS= read -r r; do
    s=$(git -C "$r" rev-parse --verify -q "$(hw_base_of "$r")") || { rc=1; s=missing; }
    printf '%s %s\n' "$(kc_repo_name "$r" "$MAIN")" "$s"
  done < <(hw_repos)
  return $rc
}
require_main_checkout() {
  is_linked_worktree "$PWD" && die "this is an agent worktree. Only the lead in the main checkout records run state: put this in your final message."
  return 0
}
hw_now() { echo "${HAWTHORNE_NOW:-$(date +%s)}"; }
hw_ts() { jq -rn --argjson t "${1:-$(hw_now)}" '$t | todate'; }
hw_seconds() {  # 8h, 90m, 1h30m, 45s, or plain seconds
  local s=$1 total=0 n u
  [[ "$s" =~ ^[0-9]+$ ]] && { echo "$s"; return 0; }
  [[ "$s" =~ ^([0-9]+[hms])+$ ]] || return 1
  while [[ "$s" =~ ^([0-9]+)([hms])(.*)$ ]]; do
    n=${BASH_REMATCH[1]}; u=${BASH_REMATCH[2]}; s=${BASH_REMATCH[3]}
    case "$u" in h) total=$((total + n * 3600)) ;; m) total=$((total + n * 60)) ;; s) total=$((total + n)) ;; esac
  done
  echo "$total"
}
hw_duration() {  # seconds → 1h 05m
  # Callers pass whole seconds; anything else (run-file text) never reaches bash arithmetic unchecked (B-180)
  [[ "${1-}" =~ ^[0-9]{1,10}$ ]] || { printf '?'; return; }
  local s=$((10#$1)); printf '%dh %02dm' "$((s / 3600))" "$(((s % 3600) / 60))"
}
hw_kit() { ( cd "$MAIN" && "$CORE_HOME/bin/kit-status" "$@" ); }
hw_verify() { ( cd "$MAIN" && "${HW_VERIFY[@]}" "$@" ); }

hw_lock() {  # kc_lock_try (lib/common.sh); the run has one lead, but the supervisor and `hawthorne stop` write too
  local l="$HW_DIR/.lock" i
  for (( i = 0; i < 100; i++ )); do
    if kc_lock_try "$l"; then LOCKED=$l; return 0; fi
    sleep 0.1
  done
  die "another hawthorne holds $l. If none is running, remove it: $(kc_lock_remove_cmd "$l")"
}

# ---- Which run --------------------------------------------------------------------------------------
hw_run() {  # hw_run [id or run file]: sets RUN, RUN_JSON, RUN_MD
  local a=${1:-}
  if [[ -z "$a" ]]; then
    [[ -f "$HW_DIR/current" ]] || die "no run here yet: start with /hawthorne prep"
    a=$(cat "$HW_DIR/current")
  fi
  a=$(basename "$a"); a=${a%.md}; a=${a%.json}; RUN=${a#run-}
  RUN_JSON="$HW_DIR/run-$RUN.json"; RUN_MD="$HW_DIR/run-$RUN.md"
  [[ -f "$RUN_JSON" ]] || die "no such run: $RUN"
}
st() { jq "$@" "$RUN_JSON"; }
st_update() {  # st_update <jq filter> [jq args...]: filter sees $at (timestamp) and note(text)
  local filter=$1 tmp; shift
  hw_lock
  tmp=$(mktemp "$HW_DIR/.tmp.XXXXXX") || { hw_unlock; die "can't write in $HW_DIR"; }
  if jq --arg at "$(hw_ts)" "$@" 'def note($t): .log += [{at: $at, text: $t}]; '"$filter" "$RUN_JSON" > "$tmp" && jq -e '.schema == 1' "$tmp" >/dev/null; then
    mv "$tmp" "$RUN_JSON" || { rm -f "$tmp"; hw_unlock; die "couldn't update $RUN_JSON; nothing was changed"; }
  else
    rm -f "$tmp"; hw_unlock; die "couldn't update $RUN_JSON; nothing was changed"
  fi
  hw_render
  hw_unlock
}
# The run file is what the user reads and what `hawthorne status` tails. It is always rendered, never edited.
hw_render() {
  local tmp rules; tmp=$(mktemp "$HW_DIR/.tmp.XXXXXX") || return 0
  rules=$(jq -r '.permissions.allow[]? | "- `\(.)`"' "$OVERLAY" 2>/dev/null); rules=${rules:-"(no overlay yet)"}
  jq -r --arg rules "$rules" --arg self "$(if [[ "$(jq -r '.campaign.name // ""' "$RUN_JSON" 2>/dev/null)" != "" ]]; then echo "moab start $(jq -r .campaign.name "$RUN_JSON")"; else echo "hawthorne start $RUN"; fi)" '
    def clean: tostring | gsub("[\u0000-\u0008\u000b-\u001f\u007f]"; "");
    "# Hawthorne run \(.id)", "",
    "**State:** \(if .finished_at then "finished, stopped: \(.stop_reason // "unknown")" elif .segment_started then "running" else "not started" end)  ·  **Approved:** \(if .approved then .approved.at else "no" end)  ·  **Base:** \(.base)", "",
    (if .campaign then ("**Campaign:** \(.campaign.name), stage \(.campaign.stage). Read `moab journal \(.campaign.name)` first; record lessons there, and this stage'"'"'s exit criteria with `moab exit` before the run ends.", "") else empty end),
    "## Scope", "",
    "| spec | task | status | tries | branch | goal |", "|---|---|---|---|---|---|",
    (.tasks[] | "| \(.slug) | \(.id) | \(.status) | \(.attempts) | \(.branch // "-") | \(.goal | clean | gsub("\\|"; "/")) |"), "",
    (if any(.specs[]; (.notes | type) == "object" and (.notes | length) > 0) then
      ("## Notes", "", (.specs[] | .slug as $s | select((.notes | type) == "object") | .notes | to_entries[]
        | "- \($s): \(.key | clean): \(.value | clean)"), "")
     else empty end),
    # type checks: a lead-written value of another type must not stop the whole file from rendering
    (if any(.tasks[]; (.parked | type) == "object" and (.parked.branch | type) == "string") then
      ("## Wip branches", "", (.tasks[] | select((.parked | type) == "object" and (.parked.branch | type) == "string")
        | "- \(.slug)/\(.id): `\(.parked.branch | clean)`"), "")
     else empty end),
    (if any(.specs[]; ((.folds // []) | length) > 0) then
      ("## Folds", "",
       (.specs[] | .slug as $s | (.folds // [])[]
        | "- \($s): \(if (.repo // ".") != "." then "\(.repo | clean): " else "" end)`\(.branch | clean)` "
          + (if .outcome == "folded" then "\((.before // "")[0:7]) → \((.after // "")[0:7]), \(.fixups) fixups"
             else "fold refused: \((.reason // "no reason recorded") | clean)" end)),
       "")
     else empty end),
    "## Budget", "",
    "- Time: \(.budget_seconds) seconds, used \(.used_seconds | floor)",
    "- Retries per task: \(.retries)",
    "- Spend cap: \(if .max_usd then "$\(.max_usd)" else "none" end)",
    "- Heartbeat: \(if .heartbeat_seconds > 0 then "every \(.heartbeat_seconds) seconds, if a notifier is set up" else "off" end)", "",
    "## Delegation rules", "", (.delegation | clean), "",
    "## Overlay rules", "", $rules, "",
    "## Start command", "", "```", $self, "```", "",
    "## Log", "", (.log[] | "- \(.at) \(.text | clean)")
  ' "$RUN_JSON" > "$tmp" 2>/dev/null
  if [[ -s "$tmp" ]]; then mv "$tmp" "$RUN_MD"; else rm -f "$tmp"; fi
}

hw_tree_dirty() {  # paths git counts as changed; sandbox masks (devices that git lists as untracked) don't count
  local e p r pre
  while IFS= read -r r; do
    pre=""; kc_multi && pre="$(kc_repo_name "$r" "$MAIN")/"
    while IFS= read -r -d '' e; do
      p=${e:3}
      [[ -e "$r/$p" && ! -f "$r/$p" && ! -L "$r/$p" ]] && continue
      printf '%s\n' "$pre${p//$'\n'/\\n}"
    done < <(git -C "$r" status --porcelain -z --untracked-files=all)
  done < <(hw_repos)
}
# hw_spec_src <slug> <file> [<ship>]: where hw_spec_cat reads from: the run's --ship branch first (a Moab stage's plan
# lives only there, B-107), then $PREFIX<slug>, the tree, the base. A workspace's specs aren't in git.
hw_spec_src() {
  local rel="$SPECS/$1/$2" b
  if kc_multi; then [[ -f "$MAIN/$rel" ]] && echo "$MAIN/$rel"; return 0; fi
  for b in ${3:+"$3"} "$PREFIX$1"; do
    if git -C "$MAIN" cat-file -e "$b:$rel" 2>/dev/null; then echo "$b"; return 0; fi
  done
  if [[ -f "$MAIN/$rel" ]]; then echo "the working tree"; return 0; fi
  if git -C "$MAIN" cat-file -e "$BASE:$rel" 2>/dev/null; then echo "$BASE"; fi
  return 0
}
hw_spec_cat() {  # hw_spec_cat <slug> <file> [<ship>]: the live copy, wherever it is.
  local src rel="$SPECS/$1/$2"
  src=$(hw_spec_src "$@")
  [[ -n "$src" ]] || return 0
  if kc_multi; then cat "$src"
  elif [[ "$src" == "the working tree" ]]; then cat "$MAIN/$rel"
  else git -C "$MAIN" show "$src:$rel"; fi
}
# Under SPECS_TRACKED=no: the repos (and a workspace's root) where git would see SPECS_DIR, one a line. Nothing under yes.
hw_specs_unignored() {
  local r list
  [[ "$(ka_get SPECS_TRACKED)" == no ]] || return 0
  list=$(hw_repos) || return 1
  [[ -n "$list" ]] || return 1   # no repos to check is not "all ignored"
  if kc_multi; then list=$MAIN$'\n'$list; fi
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    kc_specs_ignored "$r" "$MAIN" || printf '%s\n' "$r"
  done <<<"$list"
}
hw_exclude_line() {  # hw_exclude_line <repo>: the lines its .git/info/exclude needs for SPECS_DIR (kc_specs_exclude); 1 if none
  local l; l=$(kc_specs_exclude "$1" "$MAIN") && [[ -n "$l" ]] || return 1
  printf '%s\n' "$l"
}
hw_exclude_file() {  # hw_exclude_file <repo>: the absolute path of its .git/info/exclude
  local f; f=$(git -C "$1" rev-parse --path-format=absolute --git-path info/exclude 2>/dev/null) || f="$1/.git/info/exclude"
  printf '%s\n' "$f"
}
hw_refs_hash() {
  local r
  while IFS= read -r r; do git -C "$r" for-each-ref --format='%(refname) %(objectname)' refs/remotes; done < <(hw_repos) | sha256sum | cut -d' ' -f1
}

# ---- prep ---------------------------------------------------------------------------------------------
cmd_preflight() {
  (( $# )) || die "usage: hawthorne preflight <slug...>"
  # Moab passes on only ok, FAIL and note lines, so the refusal below wouldn't reach its user.
  [[ ! -e "$MAIN/.agent/allow-test-edits" ]] || say "note  .agent/allow-test-edits exists: delete it, and pin the locked edits in plan.md"
  hw_refuse_override
  local bad=0 slug j phase dirty help cur r b lab onbase=1
  check() { if [[ "$1" == ok ]]; then say "ok    $2"; else say "FAIL  $2"; bad=1; fi; }
  help=$(claude --help 2>&1 || true)
  if grep -q -- '--settings' <<<"$help" && grep -q -- '--permission-prompts' <<<"$help" && grep -q -- '--disallowedTools' <<<"$help"; then check ok "claude has --settings, --permission-prompts and --disallowedTools"
  else check bad "this claude lacks --settings, --permission-prompts or --disallowedTools: a run depends on all three. Update Claude Code."; fi
  local sb sf
  if sb=$(hw_settings_bad); then
    if [[ -z "$sb" ]]; then check ok "settings files parse"
    else while IFS= read -r sf; do check bad "${sf/#"$HOME"/\~} isn't valid JSON: fix it, or a run goes without its rules"; done <<<"$sb"; fi
  else check bad "can't list the settings files: a run needs to know which rules apply"; fi
  if kc_multi; then
    [[ -n "$(hw_repos | head -n1)" ]] && check ok "workspace is kit-enabled, with $(hw_repos | wc -l | tr -d ' ') repos" || check bad "workspace has no repos: see WORKSPACE_REPOS in the kit's adapter"
  else check ok "repo is kit-enabled"; fi
  while IFS= read -r r; do
    lab=$(hw_label "$r"); b=$(hw_base_of "$r")
    [[ -n "$(base_ref "$r" "$MAIN")" ]] && check ok "${lab}base branch $b exists" || check bad "${lab}base branch $b doesn't exist: set BASE_BRANCH in $(kc_config_name)"
  done < <(hw_repos)
  if [[ "$(ka_get SPECS_TRACKED)" == no ]]; then
    local unig
    if ! unig=$(hw_specs_unignored); then check bad "SPECS_TRACKED=no: can't list the repos to check that git ignores $SPECS/"
    elif [[ -z "$unig" ]]; then check ok "SPECS_TRACKED=no: git ignores $SPECS/ wherever a repo holds it"
    else
      local xl
      while IFS= read -r r; do
        if xl=$(hw_exclude_line "$r"); then
          check bad "$(hw_label "$r")$SPECS/ isn't ignored by git (SPECS_TRACKED=no): add ${xl//$'\n'/ and } to $(hw_exclude_file "$r"); hawthorne init prints the step"
        else
          check bad "$(hw_label "$r")can't tell whether git ignores $SPECS/ there (SPECS_TRACKED=no): check that repo by hand"
        fi
      done <<<"$unig"
    fi
  fi
  dirty=$(hw_tree_dirty)
  [[ -z "$dirty" ]] && check ok "working tree is clean" || check bad "working tree isn't clean: $(head -n 5 <<<"$dirty" | tr '\n' ' ')"
  while IFS= read -r r; do
    lab=$(hw_label "$r"); b=$(hw_base_of "$r")
    cur=$(git -C "$r" symbolic-ref --short -q HEAD || echo DETACHED)
    if [[ "$cur" == "$b" ]]; then check ok "${lab}on the base branch"
    else
      onbase=0
      if kc_multi; then check bad "${lab}on $cur, not $b: git -C $(kc_repo_name "$r" "$MAIN") switch $b, so verify checks what the run builds on"
      else check bad "on $cur, not $b: git switch $b, so verify checks what the run builds on"; fi
    fi
  done < <(hw_repos)
  for slug in "$@"; do
    if ! j=$(hw_kit "$slug" --json 2>/dev/null); then check bad "$slug has no status file: kit-status init $slug && kit-status sync $slug"; continue; fi
    phase=$(jq -r .phase <<<"$j")
    case "$phase" in
      drafting) check bad "$slug is still being drafted: approve the spec first" ;;
      pr-open|merged|deployed|closed) check bad "$slug is already $phase" ;;
      *) check ok "$slug is approved (phase $phase)" ;;
    esac
    if [[ "$(jq '[.tasks[] | select(.source != "tasks.md")] | length' <<<"$j")" -gt 0 ]]; then check ok "$slug has a plan with $(jq '.tasks | length' <<<"$j") tasks"
    else check bad "$slug has no plan with a ## Task index: run $(ka_get AGENT_PLANNER) now, so its questions come up while the user is here"; fi
    if hw_repo_with_branch "$PREFIX$slug" >/dev/null; then say "note  $PREFIX$slug exists: the run continues on it"; fi
  done
  if (( onbase )) && [[ -z "$dirty" ]]; then
    local vout vrc tf
    if [[ "$(ka_get PREFLIGHT_VERIFY)" == stamp && -n "${CLAUDECODE:-}" ]]; then
      # Inside Claude Code the check reads the trusted stamp and never builds. Any path that can't be read FAILs.
      if [[ -z "$(ka_get VERIFY_STAMP_TRUSTED)" ]]; then check bad "PREFLIGHT_VERIFY=stamp needs VERIFY_STAMP_TRUSTED"
      elif ! . "$CORE_HOME/lib/kit-common.sh" 2>/dev/null || ! declare -F kit_stamp_ok kit_trusted_stamp_file >/dev/null; then
        check bad "PREFLIGHT_VERIFY=stamp: can't load lib/kit-common.sh to read the trusted stamp"
      elif kit_stamp_ok "$MAIN"; then
        tf=$(kit_trusted_stamp_file "$MAIN")
        check ok "verify stamp matches the base (recorded $(hw_ts "$(hw_mtime "$tf")"))"
      else
        check bad "no trusted verify stamp matches the base"
        say "  Step 1 — run this as a bare Bash tool call in this session, with nothing around it:"
        say "    $VC $FAST"
        say "  Step 2 — then rerun hawthorne preflight $*"
      fi
    else
      vout=$(hw_verify "$FAST" 2>&1); vrc=$?
      if (( vrc == 0 )); then check ok "$(grep -E "$(ka_get VERIFY_LINE_REGEX)" <<<"$vout" | tail -n1)"
      else check bad "$VC $FAST fails on the base: $(tail -n1 <<<"$vout")"; fi
    fi
  else
    check bad "$VC $FAST not run: the tree must be clean and on $(if kc_multi; then echo "each repo's base"; else echo "$BASE"; fi) first"
  fi
  local fp=""
  if (( bad == 0 )); then
    # After verify, which may write files. An empty fingerprint is never a match, so it can't be recorded.
    fp=$(kit_fingerprint "$MAIN") || fp=""
    [[ -n "$fp" ]] || check bad "no fingerprint of the source tree (see FINGERPRINT_EXCLUDE), so a pass can't be recorded"
  fi
  if (( bad == 0 )); then
    # init reads this: a run on a base that already fails would park every task and waste the night. Docs aren't in the
    # fingerprint, so the decisions.md commit prep makes after this doesn't invalidate it.
    { printf '%s\n' "$fp"; printf '%s\n' "$@"; } > "$HW_DIR/preflight-ok"
    say "preflight: PASS"
  else
    rm -f "$HW_DIR/preflight-ok"; say "preflight: FAIL"; exit 1
  fi
}

cmd_questions() {
  (( $# )) || die "usage: hawthorne questions <slug...>"
  local slug s found=0 txt f j v plan ids src ct
  section() { found=$((found + 1)); printf '\n### %s\n%s\n' "$1" "$2"; }
  txt=$(hw_kit decision list repo --open 2>/dev/null | grep -v '^no decisions' || true)
  [[ -z "$txt" ]] || section "Open decisions, repo log" "$txt"
  for slug in "$@"; do
    txt=$(hw_kit decision list "$slug" --open 2>/dev/null | grep -v '^no decisions' || true)
    [[ -z "$txt" ]] || section "$slug: open decisions (/decide $slug)" "$txt"
    txt=$(hw_spec_cat "$slug" plan.md 2>/dev/null | awk '/^## /{on = (tolower($0) ~ /^## open questions/); next} on && /[^[:space:]]/' || true)
    grep -qiE '^[-* ]*(none|n/a)\.?$' <<<"$txt" && txt=""
    [[ -z "$txt" ]] || section "$slug: plan.md open questions" "$txt"
    for s in requirements.md design.md tasks.md; do
      txt=$(hw_spec_cat "$slug" "$s" 2>/dev/null | grep -nE '(^|[^A-Za-z])(TBD|TODO|FIXME|XXX)([^A-Za-z]|$)|\?\?\?|[Oo]pen question' || true)
      [[ -z "$txt" ]] || section "$slug: unclear items in $s" "$txt"
    done
    if j=$(hw_kit "$slug" --json 2>/dev/null); then
      v=$(hw_plan_verifies "$slug" "$(jq -r '[.tasks[].id] | join(" ")' <<<"$j")" | jq -Rn '[inputs | split("\t") | select(.[1] != null and .[1] != "") | .[0]]') || v='[]'
      txt=$(jq -r --argjson v "$v" '[.tasks[] | select(.eff != "done" and (.id as $i | $v | index($i) | not)) | .id] | join(", ")' <<<"$j") || txt=""
      [[ -z "$txt" ]] || section "$slug: tasks with no verify command in plan.md" "$txt"
      plan=$(hw_spec_cat "$slug" plan.md 2>/dev/null) || plan=""
      ids=$(jq -r '[.tasks[] | select(.eff != "done") | .id] | join(" ")' <<<"$j") || ids=""
      txt=$(pp_unflagged "$slug" "$plan" "$MAIN" "$MAIN" "$ids") || txt=""
      [[ -z "$txt" ]] || section "$slug: tasks that own a locked file plan.md doesn't pin" "${txt//$'\t'/: }"
      txt=$(jq -r '.tasks[] | select(.eff == "blocked" or (.eff != "done" and ((.waiting // []) | length) > 0))
        | "\(.id) — " + (if ((.waiting // []) | length) > 0 then "waiting on \(.waiting | join(", "))" else (.reason // "blocked") end)' <<<"$j") || txt=""
      [[ -z "$txt" ]] || section "$slug: tasks already blocked" "$txt"
    fi
    # R18. A source that is the working tree or nothing has no last commit to compare with, and a workspace's specs
    # aren't in git. +1 s keeps a test added in plan.md's own commit out of the list.
    txt=""; src=$(hw_spec_src "$slug" plan.md)
    if ! kc_multi && [[ -n "$src" && "$src" != "the working tree" ]]; then
      ct=$(git -C "$MAIN" log -1 --format=%ct "$src" -- "$SPECS/$slug/plan.md" 2>/dev/null) || ct=""
      if [[ "$ct" =~ ^[0-9]+$ ]]; then
        # A failed git log must not read as "none added": it ends the stream with a record no path can equal.
        while IFS= read -r -d '' f; do
          [[ "$f" != //failed ]] || { txt=""; break; }
          [[ -n "$f" && $'\n'"$txt" != *$'\n'"$f"$'\n'* ]] || continue
          pp_locked "$MAIN" "$f" "$MAIN" && txt+=$f$'\n'
        done < <(git -C "$MAIN" log --no-renames --diff-filter=A --format= --name-only -z --since="@$((ct + 1))" "$BASE" -- 2>/dev/null \
                 || printf '//failed\0')
      fi
    fi
    [[ -z "$txt" ]] || section "$slug: tests locked since plan.md was last committed" "${txt%$'\n'}"
    for f in "$MAIN/$SPECS/$slug"/questions-*.md; do
      [[ -f "$f" ]] && section "$slug: unfiled question from a test-writer: ${f#"$MAIN"/}" "$(cat "$f")"
    done
  done
  for f in "$MAIN/$(ka_get PROPOSALS_DIR)"/*.md; do
    [[ -f "$f" ]] && section "Unfiled proposal: ${f#"$MAIN"/}" "$(head -n 3 "$f")"
  done
  printf '\nquestions: %d groups\n' "$found"
}

# Pulls each task's verify command out of plan.md. The planner writes prose around it, so this reads the line
# after a heading whose first word names a task id (a bullet that names one, like `- deps: T2`, doesn't count), and takes the backticked text when there is some.
hw_plan_verifies() {  # hw_plan_verifies <slug> <ids, space separated> [<ship>] → "<id>\t<command>"
  hw_spec_cat "$1" plan.md "${3:-}" 2>/dev/null | awk -v ids="$2" '
    BEGIN { n = split(ids, a, " "); for (i = 1; i <= n; i++) known[a[i]] = 1 }
    /^\|/ { next }
    /^#+ / {
      line = $0; gsub(/[*`:,()\[\]]/, " ", line); split(line, w, " ")
      cur = (w[2] in known) ? w[2] : ""
    }
    tolower($0) ~ /^[-* ]*`?\*{0,2}verify\*{0,2}`?\*{0,2}[ ]*:/ && cur != "" {
      v = $0; sub(/^[^:]*:[ ]*/, "", v)
      if (match(v, /`[^`]+`/)) v = substr(v, RSTART + 1, RLENGTH - 2)
      gsub(/\t/, " ", v); if (v != "") print cur "\t" v
    }'
}

# hw_plan_pins <slug> [<ship>]: pp_table over the plan.md that hw_plan_verifies reads. A read that fails refuses, so it
# can't pass as "nothing pinned"; a spec with no plan.md at the source has no table (0.8.1: init still goes ahead).
hw_plan_pins() {
  local plan n tmp
  # bash drops a NUL, so a cell would be read as another one. Only a plan with the section can be misread that way.
  # One read into a file, so the count and the text come from the same bytes and a failed read still refuses.
  tmp=$(mktemp) || { echo "plan.md can't be read" >&2; return 1; }
  if ! hw_spec_cat "$1" plan.md "${2:-}" >"$tmp" 2>/dev/null; then rm -f -- "$tmp"; echo "plan.md can't be read" >&2; return 1; fi
  n=$(LC_ALL=C tr -dc '\000' <"$tmp" | wc -c) || { rm -f -- "$tmp"; echo "plan.md can't be read" >&2; return 1; }
  plan=$(LC_ALL=C tr -d '\000' <"$tmp") || { rm -f -- "$tmp"; echo "plan.md can't be read" >&2; return 1; }
  rm -f -- "$tmp"
  if [[ "$n" =~ ^[0-9]+$ ]] && (( n > 0 )) && grep -qi '^## pinned locked edits' <<<"$plan"; then
    echo "plan.md holds a NUL byte, so its ## Pinned locked edits can't be read" >&2; return 1
  fi
  pp_table <<<"$plan"
}
hw_refuse_override() {
  [[ ! -e "$MAIN/.agent/allow-test-edits" ]] || die "refused: .agent/allow-test-edits exists, which unlocks every existing test. Delete it, and pin the locked edits in plan.md's ## Pinned locked edits instead."
}
hw_print_pins() {  # hw_print_pins [<run file or pinned.json>]: the rows the user approves; nothing pinned prints nothing
  # The lead can write the run file, so no control character reaches the terminal, a newline in a field included.
  jq -r 'def clean: tostring | gsub("[\u0000-\u001f\u007f]"; "?");
    (if type == "array" then . else .pinned // [] end) | select(length > 0)
    | "pinned locked edits (the test guard unlocks these files for this run only):",
      (.[] | map_values(clean) | "  \(.slug) \(.task)  \(.file)  (\(.change))")' "${1:-$RUN_JSON}"
}

# hw_recorded <campaign> <repo> <branch> <start>: 0 when a tip that a merged stage of the campaign recorded in this repo
# holds the branch (R6): a stage that was squashed and changed its tasks' lines again leaves nothing git can match. The
# record says only that the base has the work, so the start must be the base or contain its tip. Anything unreadable
# adds nothing.
hw_recorded() {
  local f=$MAIN/.agent/moab/$1/campaign.json label=. repo=$2 br=$3 st=$4 bs tips sha
  [[ -n "$1" && -f "$f" ]] || return 1
  kc_multi && label=$(kc_repo_name "$repo" "$MAIN")
  tips=$(jq -r --arg l "$label" '.stages[] | select(.merged_at != null and .merged_at != false) | .tips[]
    | select(.repo == $l and (.sha | type == "string" and test("^[0-9a-f]{40,64}$"))) | .sha' <"$f" 2>/dev/null) || return 1
  [[ -n "$tips" ]] || return 1
  bs=$(base_ref "$repo" "$MAIN"); [[ -n "$bs" ]] || return 1
  git -C "$repo" merge-base --is-ancestor "$bs" "$st" 2>/dev/null || return 1
  while IFS= read -r sha; do
    git -C "$repo" merge-base --is-ancestor "refs/heads/$br" "$sha" 2>/dev/null && return 0
  done <<<"$tips"
  return 1
}

hw_unmerged_done() {  # hw_unmerged_done <slug> <status json> <ship> <from> [<campaign name>]: dies when a done task's branch isn't in the start (FB-3)
  local slug=$1 j=$2 ship=${3:-$PREFIX$1} from=$4 camp=${5:-} id br r st b refusals=""
  while IFS=$'\t' read -r id br; do
    [[ -n "$br" ]] || continue
    while IFS= read -r r; do  # a branch gone from every repo counts as merged; each repo that has it is checked against its own start
      git -C "$r" rev-parse --verify -q "refs/heads/$br" >/dev/null || continue
      st="" b=base
      if git -C "$r" rev-parse --verify -q "refs/heads/$ship^{commit}" >/dev/null; then st=$ship; b="its ship branch $ship"
      elif [[ -n "$from" ]] && git -C "$r" rev-parse --verify -q "refs/heads/$from^{commit}" >/dev/null; then st=$from; b="--from $from"
      else st=$(base_ref "$r" "$MAIN"); b="the base ${st:-?}"; fi
      [[ -n "$st" ]] || continue
      git_holds "$r" "$st" "refs/heads/$br" && continue
      hw_recorded "$camp" "$r" "$br" "$st" && continue
      refusals+="  $slug $id: branch $br is not in $b$(kc_multi && printf ' of %s' "$(kc_repo_name "$r" "$MAIN")")"$'\n'
    done < <(hw_repos)
  done < <(jq -r '.tasks[] | select(.eff == "done" and (.branch // "") != "") | [.id, .branch] | @tsv' <<<"$j")
  [[ -z "$refusals" ]] || die "$slug has a done task whose branch isn't merged into where this run starts, so a new ship branch would lack its code:
${refusals}Either merge the branch into the start (git merge <branch>), or start the run on a branch that holds it: hawthorne init $slug --from <a branch that holds it>
A branch squash-merged or rebased into the start counts as merged, unless the code it changed was changed again since: then rename or delete the branch, or give --campaign <campaign>/<stage> when a merged stage of that campaign holds it."
}

cmd_init() {
  hw_refuse_override
  local budget="" retries=3 max_usd="" hb=7200 delegation="" a kv only='{}' ships='{}' froms='{}' campaign=null; local -a slugs=()
  # --only, --ship and --from take <slug>=<value>: a Moab stage covers some of a spec's tasks, on its own branch,
  # stacked on another branch if the user chose that. Without them a run is exactly as before.
  pair() { kv=${2:-}; [[ "$kv" == ?*=?* ]] || die "$1 takes <slug>=<value>"; }
  while (( $# )); do
    a=$1
    case "$a" in
      --only) pair --only "${2:-}"; only=$(jq -c --arg k "${kv%%=*}" --arg v "${kv#*=}" '.[$k] = ($v | split(",") | map(select(. != "")))' <<<"$only"); shift 2 ;;
      --ship|--from)
        pair "$a" "${2:-}"; git check-ref-format --branch "${kv#*=}" >/dev/null 2>&1 || die "$a: '${kv#*=}' isn't a valid branch name"
        if [[ "$a" == --ship ]]; then ships=$(jq -c --arg k "${kv%%=*}" --arg v "${kv#*=}" '.[$k] = $v' <<<"$ships")
        else froms=$(jq -c --arg k "${kv%%=*}" --arg v "${kv#*=}" '.[$k] = $v' <<<"$froms"); fi
        shift 2 ;;
      --campaign)
        kv=${2:-}; [[ "$kv" =~ ^[a-z0-9][a-z0-9-]*/[A-Za-z0-9][A-Za-z0-9-]*$ ]] || die "--campaign takes <campaign>/<stage>"
        campaign=$(jq -cn --arg c "${kv%%/*}" --arg s "${kv#*/}" '{name: $c, stage: $s}'); shift 2 ;;
      --budget) budget=${2:-}; shift 2 || die "--budget needs a value" ;;
      --retries) retries=${2:-}; shift 2 || die "--retries needs a value" ;;
      --max-usd) max_usd=${2:-}; shift 2 || die "--max-usd needs a value" ;;
      --heartbeat) hb=$(hw_seconds "${2:-}") || die "--heartbeat: use 2h, 90m or 0"; shift 2 ;;
      --delegation-file) delegation=${2:-}; shift 2 || die "--delegation-file needs a path" ;;
      -*) die "unknown flag: $a" ;;
      *) slugs+=("$a"); shift ;;
    esac
  done
  (( ${#slugs[@]} )) || die "usage: hawthorne init <slug...> --budget 8h --delegation-file <f> [--retries 3] [--max-usd N] [--heartbeat 2h] [--only <slug>=<T1,T2>] [--ship <slug>=<branch>] [--from <slug>=<branch>] [--campaign <c>/<stage>]"
  require_main_checkout
  local secs; secs=$(hw_seconds "$budget") && (( secs > 0 )) || die "--budget is required: use 8h, 90m or 1h30m"
  [[ "$retries" =~ ^[1-9][0-9]*$ ]] || die "--retries must be a positive whole number"
  [[ -z "$max_usd" || "$max_usd" =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "--max-usd must be a number"
  [[ -f "$delegation" ]] || die "--delegation-file is required: it records what the run may decide and what must park"
  grep -qiE '^#+ *may decide' "$delegation" && grep -qiE '^#+ *must park' "$delegation" || die "the delegation file needs '## May decide' and '## Must park' sections"
  # SPECS_TRACKED=no (R12, D-1 A, D-4 A): stop while git can see the specs, with one append step per repo. It only reads,
  # so it comes before the preflight check: preflight FAILs on this too, and sends the user here for the step.
  local unig r xl i xargs_q
  local -a xrepos=() xlines=()
  unig=$(hw_specs_unignored) || die "SPECS_TRACKED=no: can't list the repos to check that git ignores $SPECS/"
  if [[ -n "$unig" ]]; then
    while IFS= read -r r; do
      xl=$(hw_exclude_line "$r") || die "SPECS_TRACKED=no: git can see $SPECS/ in $(kc_repo_name "$r" "$MAIN"), and the line its exclude file needs can't be worked out: check that repo by hand"
      xrepos+=("$r"); xlines+=("$xl")
    done <<<"$unig"
    {
      say "hawthorne: SPECS_TRACKED=no, but git can see $SPECS/: its untracked spec files would make the tree dirty or get committed. Add it to the exclude file of each repo below, then run hawthorne init again."
      steps_reset
      for i in "${!xrepos[@]}"; do
        steps_step --suffix "(expect: no output)" "Keep $SPECS/ out of git in $(kc_repo_name "${xrepos[$i]}" "$MAIN")"
        xargs_q=""
        while IFS= read -r xl; do xargs_q+=" $(printf %q "$xl")"; done <<<"${xlines[$i]}"
        printf '%s\n' "printf '%s\\n'$xargs_q >> $(printf %q "$(hw_exclude_file "${xrepos[$i]}")")" | steps_body bash
      done
      steps_end
    } >&2
    exit 2
  fi
  local pf="$HW_DIR/preflight-ok" s
  local fp; fp=$(kit_fingerprint "$MAIN") || fp=""
  [[ -n "$fp" && -f "$pf" && "$(head -n1 "$pf")" == "$fp" ]] || die "the code hasn't passed preflight as it stands now. First: hawthorne preflight ${slugs[*]}"
  local passed; passed=$(tail -n +2 "$pf")
  for s in "${slugs[@]}"; do grep -qxF -- "$s" <<<"$passed" || die "$s hasn't been through preflight. First: hawthorne preflight ${slugs[*]}"; done
  for s in $(jq -r '[keys[]] | unique | .[]' <<<"$(jq -sc 'add' <<<"$only $ships $froms")"); do
    printf '%s\n' "${slugs[@]}" | grep -qxF -- "$s" || die "--only, --ship and --from name $s, which isn't in this run"
  done

  local slug j verifies tasks='[]' specs='[]' scoped pinned='[]' pins
  for slug in "${slugs[@]}"; do
    j=$(hw_kit "$slug" --json) || die "$slug has no status file: kit-status init $slug && kit-status sync $slug"
    [[ "$(jq '[.tasks[] | select(.source != "tasks.md")] | length' <<<"$j")" -gt 0 ]] || die "$slug has no plan with a ## Task index: run $(ka_get AGENT_PLANNER) during prep"
    verifies=$(hw_plan_verifies "$slug" "$(jq -r '[.tasks[].id] | join(" ")' <<<"$j")" "$(jq -r --arg s "$slug" '.[$s] // empty' <<<"$ships")" | jq -Rn '[inputs | split("\t") | {(.[0]): .[1]}] | add // {}')
    pins=$(hw_plan_pins "$slug" "$(jq -r --arg s "$slug" '.[$s] // empty' <<<"$ships")" 2>&1) || die "refused: $slug: $pins"
    # A process substitution, not --argjson: one argument holds 128 KiB at most.
    pinned=$(jq -Rnc --arg s "$slug" --slurpfile p <(printf '%s' "$pinned") '$p[0] + [inputs | select(. != "") | split("\t") | {slug: $s, file: .[0], task: .[1], change: .[2]}]' <<<"$pins") || die "$slug: couldn't read the pinned locked edits"
    hw_unmerged_done "$slug" "$j" "$(jq -r --arg s "$slug" '.[$s] // empty' <<<"$ships")" "$(jq -r --arg s "$slug" '.[$s] // empty' <<<"$froms")" "$(jq -r '.name // empty' <<<"$campaign")"
    local o; o=$(jq -c --arg s "$slug" '.[$s] // null' <<<"$only")
    [[ "$o" == null ]] || for a in $(jq -r '.[]' <<<"$o"); do
      jq -e --arg i "$a" 'any(.tasks[]; .id == $i)' <<<"$j" >/dev/null || die "--only: $slug has no task $a"
    done
    scoped=$(jq -c --arg slug "$slug" --argjson v "$verifies" --argjson only "$o" '
      [.tasks[] | select(.eff == "done") | .id] as $done
      | [.tasks[] | select(.eff != "done") | select($only == null or (.id as $i | $only | index($i)))
         | {slug: $slug, id, goal, size, deps: ((.deps // []) - $done), verify: ($v[.id] // null),
            status: (if ((.waiting // []) | length > 0) or .eff == "blocked" then "parked" else "pending" end), attempts: 0, failures: [],
            parked: (if (.waiting // []) | length > 0 then {kind: "decision", d: .waiting[0], waiting: "You: /decide \($slug) \(.waiting | join(", "))", command: null, log: null}
                     elif .eff == "blocked" then {kind: "hand", d: null, waiting: "You: \(.reason // "blocked by hand"); then kit-status set \($slug) task \(.id) unblock", command: null, log: null}
                     else null end),
            branch: null, verify_line: null, started: null, finished: null}]' <<<"$j")
    tasks=$(jq -c --argjson add "$scoped" '. + $add' <<<"$tasks")
    specs=$(jq -c --arg slug "$slug" --arg t "$(jq -r .title <<<"$j")" --arg p "$PREFIX" --argjson ships "$ships" --argjson froms "$froms" --argjson o "$o" '
      . + [{slug: $slug, title: $t, ship: ($ships[$slug] // "\($p)\($slug)"), from: ($froms[$slug] // null), scoped: ($o != null),
            finished: false, verify_line: null, evidence: null, level: null, change_report: null, partial: false}]' <<<"$specs")
  done

  local id now; now=$(hw_now); id=$(jq -rn --argjson t "$now" '$t | strftime("%Y%m%dT%H%M%SZ")')
  RUN=$id; RUN_JSON="$HW_DIR/run-$RUN.json"; RUN_MD="$HW_DIR/run-$RUN.md"
  [[ ! -e "$RUN_JSON" ]] || die "a run called $RUN already exists"
  jq -n --arg id "$id" --arg at "$(hw_ts "$now")" --arg base "$BASE" --argjson secs "$secs" --argjson retries "$retries" \
    --argjson max "${max_usd:-null}" --argjson hb "$hb" --rawfile deleg "$delegation" --argjson specs "$specs" --argjson tasks "$tasks" \
    --argjson campaign "$campaign" --slurpfile pinned <(printf '%s' "$pinned") '
    {schema: 1, id: $id, created: $at, base: $base, base_sha: null, refs_sha: null, approved: null, campaign: $campaign,
     budget_seconds: $secs, used_seconds: 0, retries: $retries, max_usd: $max, spent_usd: 0, heartbeat_seconds: $hb, delegation: $deleg,
     specs: $specs, tasks: $tasks, pinned: $pinned[0], decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: null,
     session: null, restarts: 0, safety: null, log: [{at: $at, text: "run created"}]}' > "$RUN_JSON" || { rm -f "$RUN_JSON"; die "couldn't write $RUN_JSON"; }
  printf '%s\n' "$RUN" > "$HW_DIR/current"
  hw_render
  say "run $RUN: $(jq '.tasks | length' "$RUN_JSON") tasks, $(jq '[.tasks[] | select(.status == "parked")] | length' "$RUN_JSON") already waiting on a decision"
  say "run file: ${RUN_MD#"$MAIN"/}"
  hw_warn_notifier
  hw_warn_no_verify
  hw_print_pins
}

# A task with no verify command can't be checked by the run. Said once per spec, after the run file exists, so init's
# exit code and stdout stay as before; a wrong plan.md source would otherwise go unseen.
hw_warn_no_verify() {
  local slug miss src
  while IFS= read -r slug; do
    miss=$(jq -r --arg s "$slug" '[.tasks[] | select(.slug == $s and .verify == null) | .id] | join(" ")' "$RUN_JSON")
    [[ -n "$miss" ]] || continue
    src=$(hw_spec_src "$slug" plan.md "$(jq -r --arg s "$slug" '.specs[] | select(.slug == $s) | .ship' "$RUN_JSON")")
    printf 'hawthorne: %s: no verify command in plan.md for %s (plan.md read from %s)\n' "$slug" "$miss" "${src:-nowhere}" >&2
  done < <(jq -r '.specs[].slug' "$RUN_JSON")
}

# ---- What the lead does next -------------------------------------------------------------------------
hw_deadline() {  # seconds of budget left, or empty when no segment is running; 0 when it can't be worked out (null, NaN, text)
  jq -r --argjson now "$(hw_now)" 'if .segment_started then ((try (.budget_seconds - .used_seconds - ($now - .segment_started)) catch 0) | if type == "number" and (isnan | not) and (fabs <= 1e12) then floor else 0 end) else empty end' "$RUN_JSON"
}
hw_int() {  # hw_int <jq filter>: the run file's value as a whole number, or 0. Read once: the text checked is the text bash gets
  local v; v=$(st -r "$1" 2>/dev/null)
  if [[ "$v" =~ ^[0-9]{1,10}$ ]]; then printf '%s\n' "$((10#$v))"; else printf '0\n'; fi
}
# One definition of "this session has finished its share" (C-39, D-4 A), shared by cmd_next and the supervisor, which
# reads it after the session ended. A null or 0 .per_session never matches: jq's `0 >= null` is true.
HW_CHECKPOINT_JQ='
  def hw_finished: [.tasks[] | select(.status == "done" or .status == "parked")] | length;
  def hw_since: hw_finished - (.finished_at_launch // 0);
  def hw_due: (.per_session // 0) > 0 and hw_since >= .per_session;'
cmd_next() {
  hw_run "${1:-}"
  local left stopped="" out reason
  [[ -f "$HW_DIR/stop" ]] && stopped=$(cat "$HW_DIR/stop" 2>/dev/null); [[ -f "$HW_DIR/stop" && -z "$stopped" ]] && stopped=stopped
  local clamped=0   # R25: anything but an exact reason (trailing newlines aside) reads as other, without its text
  if [[ -n "$stopped" ]] && ! hw_stop_reason_ok "$stopped"; then stopped=other; clamped=1; fi
  left=$(hw_deadline)
  [[ -z "$stopped" && -n "$left" ]] && (( ${left%.*} <= 0 )) && stopped=budget
  out=$(jq -c --arg stopped "$stopped" "$HW_CHECKPOINT_JQ"'
    . as $r
    | ((.base_sha // "") as $b | if $b == "" then null
         elif ($b | test(" ")) then [$b | split("\n")[] | select(. != "") | capture("^(?<r>.*) (?<s>[^ ]+)$") | {(.r): .s}] | add
         else $b end) as $base
    | ([.tasks[] | select(.status == "done") | "\(.slug)/\(.id)"]) as $done
    | def ready($slug): [$r.tasks[] | select(.slug == $slug)
        | select(.status == "running" or (.status == "pending" and (all(.deps[]?; . as $d | "\($slug)/\($d)" | IN($done[])))))] | .[0] // null;
      def stop($why): {action: "stop", reason: $why,
        then: "Finish the step you are on, commit what passed, then end your turn. The supervisor writes the report."};
    if .stop_reason then stop(.stop_reason)
    elif $stopped != "" then stop($stopped)
    else
      (([.specs[] | select(.finished | not) | . as $s
        | ready($s.slug) as $t
        | if $t then {action: "task", spec: $s.slug, ship: $s.ship, from: ($s.from // null), start: ($s.from // $base), task: $t.id, goal: $t.goal, verify: $t.verify, attempt: ($t.attempts + 1), of: $r.retries, resuming: ($t.status == "running")}
          elif ([$r.tasks[] | select(.slug == $s.slug and .status == "done")] | length) > 0 then
            {action: "spec", spec: $s.slug, ship: $s.ship,
             complete: ([$r.tasks[] | select(.slug == $s.slug and .status != "done")] | length == 0)}
          else empty end] | .[0]) // (
        if ([.tasks[] | select(.status != "done")] | length) == 0 then stop("all-done") else stop("all-parked") end)) as $act
      # Only a would-be task or spec is replaced, so a stop always wins; no segment means no checkpoint (R23).
      | if ($act.action == "task" or $act.action == "spec") and .segment_started != null and hw_due
        then {action: "checkpoint", finished: hw_since,
          then: "Commit what passed, then end your turn. Say nothing further. The supervisor starts a fresh session, which picks up from the run file."}
        else $act end
    end' "$RUN_JSON") || die "couldn't read $RUN_JSON"
  if [[ "$(jq -r .action <<<"$out")" == stop ]]; then
    reason=$(jq -r .reason <<<"$out")
    if [[ "$(st -r '.stop_reason // ""')" != "$reason" ]]; then
      st_update '.stop_reason = $r | note("stopping: \($r)")' --arg r "$reason"
      if (( clamped )) && [[ "$reason" == other ]]; then st_update 'note("the stop file held an unknown reason; read as other")'; fi
    fi
  fi
  printf '%s\n' "$out"
}

# ---- Tasks ---------------------------------------------------------------------------------------------
hw_task_exists() {
  st -e --arg s "$1" --arg i "$2" 'any(.tasks[]; .slug == $s and .id == $i)' >/dev/null \
    || die "this run has no task $1/$2. See its run file: ${RUN_MD#"$MAIN"/}"
}
hw_kit_task() {  # the status file follows the run; a failure here is reported and doesn't stop the night
  hw_kit set "$@" >/dev/null 2>"$HW_DIR/.kit-err" || { say "warning: kit-status set $* failed: $(tail -n1 "$HW_DIR/.kit-err")"; st_update 'note($t)' --arg t "kit-status set failed for $3: $(tail -n1 "$HW_DIR/.kit-err")"; }
  rm -f "$HW_DIR/.kit-err"
}
hw_park() {  # hw_park <slug> <id> <parked json> <why, one line>
  local slug=$1 id=$2 parked=$3 why=$4 f
  st_update '.tasks |= map(if .slug == $s and .id == $i then .status = "parked" | .parked = $p else . end) | note("\($s)/\($i) parked: \($w)")' \
    --arg s "$slug" --arg i "$id" --argjson p "$parked" --arg w "$why"
  f=$(mktemp); printf 'Parked by Hawthorne: %s\n' "$why" > "$f"
  hw_kit_task "$slug" task "$id" block --reason-file "$f"; rm -f "$f"
}
cmd_task() {
  local slug=${1:-} id=${2:-} action=${3:-}
  [[ -n "$slug" && -n "$id" && -n "$action" ]] || die "usage: hawthorne task <slug> <id> start|done|fail|park [flags]"
  shift 3
  require_main_checkout; hw_run ""; hw_task_exists "$slug" "$id"
  case "$action" in
    start)
      local sj; sj=$(hw_start_lookup "$slug") || sj='{"starts": {}, "notes": []}'
      st_update '.tasks |= map(if .slug == $s and .id == $i then .status = "running" | .started = (.started // $at) else . end)
        | .specs |= map(if .slug == $s then .starts = (($sj.starts | map_values(. + {at: $at})) + (.starts // {})) else . end)
        | reduce $sj.notes[] as $n (.; note($n)) | note("\($s)/\($i) started")' --arg s "$slug" --arg i "$id" --argjson sj "$sj"
      hw_kit_task "$slug" task "$id" start --owner hawthorne
      say "$slug/$id running" ;;
    done) task_done "$slug" "$id" "$@" ;;
    fail) task_fail "$slug" "$id" "$@" ;;
    park) task_park "$slug" "$id" "$@" ;;
    *) die "unknown task action '$action' (start, done, fail, park)" ;;
  esac
}
task_done() {
  local slug=$1 id=$2 branch="" line=""; shift 2
  while (( $# )); do
    case "$1" in
      --branch) branch=${2:-}; shift 2 || die "--branch needs a name" ;;
      --verify-line) line=${2:-}; shift 2 || die "--verify-line needs the summary line" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  grep -Eq -- "$(ka_get VERIFY_PASS_REGEX)" <<<"$line" || die "--verify-line must be $VC's passing summary, pasted$(hw_example_line). If it didn't pass, this is hawthorne task $slug $id fail."
  [[ -n "$branch" ]] && hw_repo_with_branch "$branch" >/dev/null || die "--branch must name the task's local branch"
  local ship r merged=0; ship=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | .ship'); ship=${ship:-$PREFIX$slug}
  # In a workspace the same branch name can exist in several repos: any one with it merged into the ship branch counts.
  while IFS= read -r r; do
    git -C "$r" rev-parse --verify -q "refs/heads/$branch" >/dev/null && git -C "$r" merge-base --is-ancestor "$branch" "$ship" 2>/dev/null && { merged=1; break; }
  done < <(hw_repos)
  (( merged )) || die "$branch isn't merged into $ship yet. Merge it, run $VC $FAST, then mark it done."
  st_update '.tasks |= map(if .slug == $s and .id == $i then .status = "done" | .branch = $b | .verify_line = $l | .finished = $at | .parked = null else . end) | note("\($s)/\($i) done: \($l)")' \
    --arg s "$slug" --arg i "$id" --arg b "$branch" --arg l "$line"
  hw_kit_task "$slug" task "$id" "done" --branch "$branch"
  say "$slug/$id done"
}
hw_example_line() {  # what a pasted summary line looks like, for messages; only the core's own format is known
  [[ "$(ka_source VERIFY_PASS_REGEX)" == default ]] && printf ': VERIFY %s: PASS (...)' "$FAST"
  return 0
}
task_fail() {
  local slug=$1 id=$2 log="" infra="" note="" n max; shift 2
  while (( $# )); do
    case "$1" in
      --log) log=${2:-}; shift 2 || die "--log needs a path" ;;
      --infra) infra=${2:-}; shift 2 || die "--infra needs a short name, such as dependency-install" ;;
      --note) note=${2:-}; shift 2 || die "--note needs text" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ -n "$log" ]] || die "--log is required: the failure's log path, so the user can read it in the morning"
  st_update '.tasks |= map(if .slug == $s and .id == $i then .status = "pending" | .attempts += 1 | .failures += [{at: $at, log: $l, infra: (if $x == "" then null else $x end), note: $n}] else . end) | note("\($s)/\($i) failed: \($l)")' \
    --arg s "$slug" --arg i "$id" --arg l "$log" --arg x "$infra" --arg n "$note"
  # The same infrastructure failure on a second task means tomorrow's tasks will fail the same way: stop.
  if [[ -n "$infra" ]] && st -e --arg x "$infra" '[.tasks[] | select(any(.failures[]; .infra == $x)) | "\(.slug)/\(.id)"] | unique | length >= 2' >/dev/null; then
    st_update '.stop_reason = "same-failure" | .stop_detail = $x | note("stopping: \($x) failed on more than one task")' --arg x "$infra"
    say "STOP: $infra failed on more than one task. Commit what passed and end your turn."
    return 0
  fi
  n=$(st -r --arg s "$slug" --arg i "$id" '.tasks[] | select(.slug == $s and .id == $i) | .attempts'); max=$(st -r .retries)
  if (( n >= max )); then
    hw_park "$slug" "$id" "$(jq -cn --arg l "$log" --argjson n "$n" '{kind: "retries", d: null, waiting: "You: read the log and say how to proceed", command: null, log: $l, attempts: $n}')" "failed $n times, the limit; last log $log"
    say "PARK: $slug/$id used all $max attempts. It's parked with its last log. Move on: hawthorne next"
  else
    say "RETRY: $slug/$id attempt $n of $max failed. Go again with the failure in hand: the limit decides when a failing task parks, not a guess that it can't work."
  fi
}
task_park() {
  local slug=$1 id=$2 kind="" waiting="" brief="" d="" cfile="" log="" cmd=null wb="" hasb=0 wrepo=""; shift 2
  while (( $# )); do
    case "$1" in
      --kind) kind=${2:-}; shift 2 || die "--kind needs a value" ;;
      --waiting) waiting=${2:-}; shift 2 || die "--waiting needs text" ;;
      --brief-file) brief=${2:-}; shift 2 || die "--brief-file needs a path" ;;
      --d) d=${2:-}; shift 2 || die "--d needs a decision id" ;;
      --command-file) cfile=${2:-}; shift 2 || die "--command-file needs a path" ;;
      --log) log=${2:-}; shift 2 || die "--log needs a path" ;;
      --branch) wb=${2-}; hasb=1; shift 2 || die "--branch needs a branch name" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  # Before hw_file_brief: a refusal must leave the run file and decisions.md as they were.
  if (( hasb )); then wrepo=$(hw_wip_branch "$slug" "$wb") || exit 2; fi
  case "$kind" in
    question|decision)
      if [[ -n "$brief" ]]; then
        [[ -f "$brief" ]] || die "no such file: $brief"
        d=$(hw_file_brief "$slug" "$brief") || exit 2
      fi
      [[ -n "$d" ]] || die "--kind $kind needs --brief-file (a decision brief) or --d D-<n>: the user gets the brief in the morning"
      waiting=${waiting:-"You: /decide $slug $d"} ;;
    blocked)
      [[ -f "$cfile" ]] || die "--kind blocked needs --command-file, holding the exact blocked command: write it with the Write tool, because the guard scans command lines"
      cmd=$(jq -Rs 'sub("\\s+$"; "")' "$cfile")
      waiting=${waiting:-"You: run it yourself, or say how else to do this"} ;;
    *) die "--kind must be question, decision or blocked" ;;
  esac
  hw_park "$slug" "$id" "$(jq -cn --arg k "$kind" --arg d "$d" --arg w "$waiting" --arg l "$log" --argjson c "$cmd" --arg b "$wb" --arg r "$wrepo" '{kind: $k, d: (if $d == "" then null else $d end), waiting: $w, command: $c, log: (if $l == "" then null else $l end)} + (if $r == "" then {} else {branch: $b, repo: $r} end)')" "$waiting"
  say "$slug/$id parked. Move on: hawthorne next"
}
hw_wip_branch() {  # hw_wip_branch <slug> <branch>: R12's checks; prints the repo holding the branch ("." in one repo), or dies
  local b=$2 r x ship
  [[ "$b" != -* ]] && git check-ref-format --branch "$b" >/dev/null 2>&1 || die "--branch: '$b' isn't a valid branch name"
  r=$(hw_repo_with_branch "$b") || die "--branch: no repo of this run has a branch $b"
  ship=$(st -r --arg s "$1" '.specs[] | select(.slug == $s) | .ship'); ship=${ship:-$PREFIX$1}
  [[ "$b" != "$ship" ]] || die "--branch: $b is the spec's ship branch; name the branch the unfinished work is on"
  [[ "$b" != "$(st -r .base)" ]] || die "--branch: $b is the run's base"
  if kc_multi; then
    while IFS= read -r x; do [[ "$b" != "$(hw_base_of "$x")" ]] || die "--branch: $b is $(kc_repo_name "$x" "$MAIN")'s base"; done < <(hw_repos)
    kc_repo_name "$r" "$MAIN"
  else echo .; fi
}

# ---- Decisions the run may make ------------------------------------------------------------------------
hw_brief_reversible() {  # hw_brief_reversible <brief text>: is its heading marked [reversible: yes]?
  local line
  while IFS= read -r line; do
    [[ "$line" == "### D-"* ]] || continue
    [[ "$line" =~ \[reversible:[[:space:]]*yes[[:space:]]*\] ]]; return
  done <<<"$1"
  return 1
}
# The rest of the floor (C-19, D-1 A: every kit): high or medium confidence, the brief's own recommendation, never the
# deferral, never a question for someone else. Prints the reason and returns 1 on the first rule that fails.
# An option is one capital letter: "B", "Option B" and "(B)" all name B. The answer's Option field is scanned in full and
# is refused if it names a second option; a Recommendation is refused only for a second option letter of the brief joined
# to its leading letter by or/and (any case) or one of / + & , ; | (markdown or quotes around either letter), so a reason
# that mentions another option ("A because B needs a migration") or a capital that isn't an option is decided. Every
# capital in a joined run is checked ("A or X or B"), the Option prefix in any case ("A or OPTION B"), and the leading
# letter repeated ("A or A") isn't a second choice.
hw_letter() {  # hw_letter <text>: the one option letter the text opens with, or nothing
  local re='^[[:space:]*(]*([Oo]ption[[:space:]]+)?[(]?([A-Z])([^A-Za-z0-9]|$)'
  [[ "$1" =~ $re ]] && printf '%s' "${BASH_REMATCH[2]}"
  return 0
}
hw_conf_present() {  # hw_conf_present <line>: does it hold the Confidence field? (LC_ALL=C: ASCII only)
  # The key counts only after a line start, whitespace or exactly one of * ( [ >, and one _ (italics) may sit between.
  # No letter, digit, - / . or non-ASCII byte is a boundary: Over-confidence:, over_confidence: and 2confidence: aren't it.
  local re='(^|[[:space:]*(>[])_?[Cc][Oo][Nn][Ff][Ii][Dd][Ee][Nn][Cc][Ee][*]*:'
  [[ "$1" =~ $re ]]
}
hw_confs() {  # hw_confs <line>: the value after every "confidence:" on it (any case, whatever precedes it) up to . ; or ,, one per line
  local s=$1 v re='[Cc][Oo][Nn][Ff][Ii][Dd][Ee][Nn][Cc][Ee][*]*:[*]*[[:space:]]*([^.;,]*)(.*)$'
  while [[ "$s" =~ $re ]]; do  # a value is read after Overconfidence: too, so it can only make the floor stricter
    v=${BASH_REMATCH[1]}; s=${BASH_REMATCH[2]}
    v=${v,,}; v=${v//\*/}; v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
    while [[ "$v" == *']' || "$v" == *')' ]]; do v=${v%?}; v=${v%"${v##*[![:space:]]}"}; done  # [Confidence: low] and (…)
    printf '%s\n' "${v:-missing}"
  done
}
hw_names_other() {  # hw_names_other <text> <letters> <the chosen letter>: does the text name another of the brief's options?
  local x re
  for x in $2; do
    [[ "$x" == "$3" ]] && continue
    re="(^|[^A-Za-z])${x}([^A-Za-z]|\$)"
    [[ "$1" =~ $re ]] && return 0
  done
  return 1
}
hw_brief_floor() {  # hw_brief_floor <brief text> <answer's Option: text>
  local LC_ALL=C  # R1's labels and the option letters are ASCII, whatever the locale
  local line head="" next=0 inopts=0 defer=" " letters=" " ask="" o="" ul lc l t rest nrec=0 recs="" confs="" tag present=0
  local ore='^[[:space:]]*([-*+][[:space:]]+)?([*][*])?([(])?([*][*])?([A-Z])([*][*])?[.):]'
  local dre="^[[:space:]*_(\`\"']*defer" joined=0  # one level of backticks or quotes before the word
  local sep='([Oo][Rr]|[Aa][Nn][Dd]|/|\+|&|,|;|\|)' re1 re2 rtexts=() rt s lead
  re1='^[[:space:]*(]*([Oo]ption[[:space:]]+)?[(]?([A-Z])'
  re2="^[^A-Za-z]*(${sep}[^A-Za-z]*)+([Oo][Pp][Tt][Ii][Oo][Nn][Ss]?[^A-Za-z]+)?([A-Z])([^A-Za-z]|\$)"
  local tre='\[[[:space:]]*[Aa][Ss][Kk][[:space:]]*:[[:space:]]*([^]]*[^][:space:]])[[:space:]]*\]'
  ul=$(ka_get USER_LABEL)  # the same fallback as dec_user_label (lib/status/decisions.sh): a bad label means "user"
  [[ "$ul" =~ ^[A-Za-z][A-Za-z0-9._-]{0,31}$ ]] || ul=user
  o=$(hw_letter "$2")
  while IFS= read -r line; do
    # Before any pattern touches it: a Recommendation line, or the one after it, over 8 KB (bytes, under LC_ALL=C)
    if (( next )) || [[ "$line" == '**Recommendation:**'* ]]; then
      if (( ${#line} > 8192 )); then echo "a Recommendation line is too long (over 8192 bytes) to check: leave it open"; return 1; fi
    fi
    if [[ -z "$head" && "$line" == "### D-"* ]]; then head=$line; continue; fi
    if (( next )); then next=0; confs+=$(hw_confs "$line")$'\n'; hw_conf_present "$line" && present=1; fi
    if [[ "$line" == '**Options:**'* ]]; then inopts=1; continue; fi
    if [[ "$line" == '**'* ]]; then inopts=0; fi
    if (( inopts )) && [[ "$line" =~ $ore ]]; then
      l=${BASH_REMATCH[5]}; letters+="$l "
      rest=${line#"${BASH_REMATCH[0]}"}; lc=${rest,,}
      # The deferral is a parenthesised option, or one whose text starts "defer" (bullets and markdown aside).
      if [[ -n "${BASH_REMATCH[3]}" || "$lc" =~ $dre ]]; then defer+="$l "; fi
    fi
    if [[ "$line" =~ ^\*\*Recommendation:\*\*(.*)$ ]]; then
      t=${BASH_REMATCH[1]}; nrec=$((nrec + 1))
      rtexts+=("$t")
      l=$(hw_letter "$t"); recs+="${l:--} "
      confs+=$(hw_confs "$line")$'\n'; next=1; hw_conf_present "$line" && present=1
    fi
  done <<<"$1"
  # A second choice joined to the leading letter counts only when that letter is one of the brief's options.
  # Walk every capital in the joined run: the first that is another of the brief's options is a second choice; a
  # non-option capital is stepped over only when another separator chain follows it; the leading letter repeated isn't.
  for rt in "${rtexts[@]}"; do
    [[ "$rt" =~ $re1 ]] || continue
    lead=${BASH_REMATCH[2]}; s=${rt:${#BASH_REMATCH[0]}}
    while [[ "$s" =~ $re2 ]]; do
      l=${BASH_REMATCH[4]}
      if [[ "$l" != "$lead" && "$letters" == *" $l "* ]]; then joined=1; break; fi
      s=${s:${#BASH_REMATCH[0]}-${#BASH_REMATCH[5]}}
    done
  done
  # Every [ask:] tag in the heading, in any case, with spaces inside the bracket: one naming someone else is a refusal.
  rest=$head
  while [[ "$rest" =~ $tre ]]; do
    tag=${BASH_REMATCH[1]}; rest=${rest#*"${BASH_REMATCH[0]}"}
    [[ -z "$ask" && "$tag" != user && "$tag" != "$ul" ]] && ask=$tag
  done
  # An [ask:] tag, or what the status views would read as one (they fold case, so a Kelvin sign spells "ask"), may hold
  # only ASCII: any bracket group with a colon and a byte above 0x7F is refused.
  local gre='\[[^]]*[^] -~][^]]*\]'
  rest=$head
  while [[ "$rest" =~ $gre ]]; do
    tag=${BASH_REMATCH[0]}; rest=${rest#*"$tag"}
    if [[ "$tag" == *:* ]]; then echo "the brief has a bracketed tag with a non-ASCII character, which may be an [ask:] for someone else, not you"; return 1; fi
  done
  # Confidence: every value, on the recommendation and the line after it, is exactly high or medium, and they agree.
  local cv="" bad="" c n=0
  while IFS= read -r c; do
    [[ -n "$c" ]] || continue
    n=$((n + 1))
    if [[ "$c" != high && "$c" != medium ]]; then bad=$c; break; fi
    if [[ -n "$cv" && "$cv" != "$c" ]]; then bad="unclear (both $cv and $c)"; break; fi
    cv=$c
  done <<<"$confs"
  (( n && present )) || bad=missing
  if [[ -n "$bad" ]]; then echo "confidence is $bad: only high or medium is decided overnight"; return 1; fi
  local rec=${recs%% *} r
  for r in $recs; do
    [[ "$r" == "$rec" ]] || { echo "the brief has $nrec recommendations that don't agree (${recs% })"; return 1; }
  done
  if [[ -z "$o" || "$o" != "$rec" ]]; then echo "option ${o:-none} isn't the brief's recommendation (${rec/#-/none})"; return 1; fi
  if [[ "$letters" != *" $o "* ]] || hw_names_other "$2" "$letters" "$o" || (( joined )); then
    echo "option $o: the answer or the recommendation names no option of the brief, or more than one"; return 1
  fi
  if [[ "$defer" == *" $o "* ]]; then echo "option $o is the deferral: leave it open"; return 1; fi
  if [[ -n "$ask" ]]; then echo "the brief asks $ask, not you"; return 1; fi
  return 0
}

# Prints the D-id for this brief. A lead that already filed it with kit-status gets its open entry back, rather than a dead end;
# a question that's been answered stays answered.
hw_file_brief() {  # hw_file_brief <slug> <brief>
  local out dup
  if out=$(hw_kit decision add "$1" --file "$2" --by hawthorne 2>&1); then grep -oE 'D-[0-9]+' <<<"$out" | head -n1; return 0; fi
  dup=$(sed -nE 's/.*already asked: (D-[0-9]+) \(open\).*/\1/p' <<<"$out" | head -n1)
  [[ -n "$dup" ]] && { printf '%s\n' "$dup"; return 0; }
  grep -q 'already asked' <<<"$out" && die "this was already answered: follow it, don't decide it again. See: kit-status decision list $1"
  die "$out"
}

cmd_decide() {
  local slug=${1:-} brief="" afile="" risk="" task=""; [[ -n "$slug" ]] || die "usage: hawthorne decide <slug> --brief-file <f> --answer-file <f> --risk low|medium|high [--task <id>]"
  shift
  while (( $# )); do
    case "$1" in
      --brief-file) brief=${2:-}; shift 2 || die "--brief-file needs a path" ;;
      --answer-file) afile=${2:-}; shift 2 || die "--answer-file needs a path" ;;
      --risk) risk=${2:-}; shift 2 || die "--risk needs a value" ;;
      --task) task=${2:-}; shift 2 || die "--task needs an id" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  require_main_checkout; hw_run ""
  [[ -f "$brief" && -f "$afile" ]] || die "--brief-file and --answer-file are required. Answer file lines: Option:, Why:, Reverse:, Cost:"
  # The floor under the delegation rules: nothing irreversible or high risk, whatever the lead believes.
  if ! hw_brief_reversible "$(cat "$brief")"; then
    say "OUTSIDE THE RULES: only a decision marked [reversible: yes] can be made tonight. Park the task with this brief: hawthorne task <slug> <id> park --kind decision --brief-file $brief"; exit 3
  fi
  case "$risk" in
    low|medium) ;;
    high) say "OUTSIDE THE RULES: a high-risk decision waits for the user. Park the task with this brief: hawthorne task <slug> <id> park --kind decision --brief-file $brief"; exit 3 ;;
    *) die "--risk must be low, medium or high" ;;
  esac
  local opt why rev cost
  field() { sed -nE "s/^$1:[[:space:]]*(.*)$/\1/p" "$afile" | head -n1; }
  opt=$(field Option); why=$(field Why); rev=$(field Reverse); cost=$(field Cost)
  [[ -n "$opt" && -n "$why" && -n "$rev" && -n "$cost" ]] || die "the answer file needs four lines: Option:, Why:, Reverse:, Cost:"
  local floor
  if ! floor=$(hw_brief_floor "$(cat "$brief")" "$opt"); then
    say "OUTSIDE THE RULES: $floor. Park the task with this brief: hawthorne task <slug> <id> park --kind decision --brief-file $brief"; exit 3
  fi
  local d tmp
  d=$(hw_file_brief "$slug" "$brief") || exit 2
  # An entry already in the log keeps its own reversibility: rewording a brief mustn't lift the floor.
  # Captured first: under pipefail, a reader that stops at the first line can kill the writer and read as "no".
  local entry; entry=$(hw_kit decision show "$slug" "$d")
  if ! hw_brief_reversible "$entry"; then
    say "OUTSIDE THE RULES: $d isn't marked [reversible: yes] in the log. Park the task with this brief: hawthorne task <slug> <id> park --kind decision --d $d"; exit 3
  fi
  if ! floor=$(hw_brief_floor "$entry" "$opt"); then
    say "OUTSIDE THE RULES: $d in the log: $floor. Park the task with this brief: hawthorne task <slug> <id> park --kind decision --d $d"; exit 3
  fi
  tmp=$(mktemp); printf 'Option %s. %s\nTo reverse: %s (cost: %s)\n' "$opt" "$why" "$rev" "$cost" > "$tmp"
  if ! hw_kit decision answer "$slug" "$d" --status decided-by-hawthorne --answer-file "$tmp" >/dev/null; then rm -f "$tmp"; die "couldn't record the answer to $d"; fi
  rm -f "$tmp"
  st_update '.decisions += [{slug: $s, d: $d, task: (if $t == "" then null else $t end), option: $o, why: $w, reverse: $r, cost: $c, risk: $k, at: $at}] | note("\($s) \($d) decided by hawthorne: option \($o)")' \
    --arg s "$slug" --arg d "$d" --arg t "$task" --arg o "$opt" --arg w "$why" --arg r "$rev" --arg c "$cost" --arg k "$risk"
  say "$d decided-by-hawthorne (review in the morning). Continue, and commit decisions.md with the task."
}

# hw_review_path <slug> <ship>: the review the gate reads. The status file's link wins, even when it names a file that
# isn't there; else the first REVIEW_PATHS file that exists, with {branch} the run's ship branch (a stage's reviewer
# writes under the stage branch, not <prefix><slug>), else the first path, as the place to say it looked.
hw_review_path() {
  local l p first="" f; l=$(jq -r '.links.review // empty' "$MAIN/.agent/status/$1.json" 2>/dev/null)
  [[ -n "$l" ]] && { printf '%s\n' "$l"; return; }
  while IFS= read -r p; do
    p=${p//\{slug\}/$1}; p=${p//\{branch\}/$2}; first=${first:-$p}
    f=$p; [[ "$f" == /* ]] || f="$MAIN/$f"
    [[ -e "$f" ]] && { printf '%s\n' "$p"; return; }
  done < <(ka_get REVIEW_PATHS)
  printf '%s\n' "$first"
}

hw_note_clean() {  # stdin to stdout: control, C1 and direction characters become spaces, one line, trimmed
  jq -Rrs 'gsub("[\u0000-\u001f\u007f-\u009f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]"; " ") | sub("^ +"; "") | sub(" +$"; "")'
}
hw_spec_note() {  # hw_spec_note <slug> <key> (--text <t> | --text-file <f>)
  local slug=$1 key=${2-} text="" file="" ht=0 hf=0 clean n size
  shift 2 2>/dev/null || die "usage: hawthorne spec <slug> note <KEY> --text <t>|--text-file <f>"
  while (( $# )); do
    case "$1" in
      --text) (( $# >= 2 )) || die "--text needs text"; text=$2; ht=$((ht + 1)); shift 2 ;;
      --text-file) (( $# >= 2 )) || die "--text-file needs a path"; file=$2; hf=$((hf + 1)); shift 2 ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ "$key" =~ ^[A-Z][A-Z0-9_]{0,31}$ ]] || die "a note's key is [A-Z][A-Z0-9_]{0,31}"
  (( ht + hf == 1 )) || die "give exactly one of --text and --text-file"
  if (( hf )); then
    [[ -f "$file" && -r "$file" ]] || die "--text-file must be a readable file: $file"
    size=$(wc -c < "$file") || die "can't read $file"
    (( size <= 4096 )) || die "--text-file is over 4096 bytes"
    clean=$(hw_note_clean < "$file") || die "can't clean the note"
  else
    clean=$(printf '%s' "$text" | hw_note_clean) || die "can't clean the note"
  fi
  [[ -n "$clean" ]] || die "the note is empty"
  n=$(jq -rn --arg t "$clean" '$t | length')
  [[ "$n" =~ ^[0-9]+$ ]] && (( n <= 200 )) || die "the note is over 200 characters"
  require_main_checkout; hw_run ""
  st -e --arg s "$slug" 'any(.specs[]; .slug == $s)' >/dev/null || die "this run has no spec $slug"
  st -e --arg s "$slug" --arg k "$key" '.specs[] | select(.slug == $s) | (.notes // {}) | if type == "object" then has($k) or length < 20 else true end' >/dev/null \
    || die "$slug already has 20 notes"
  st_update '.specs |= map(if .slug == $s then .notes = ((if (.notes | type) == "object" then .notes else {} end) + {($k): $t}) else . end) | note("\($s): note \($k) recorded")' \
    --arg s "$slug" --arg k "$key" --arg t "$clean"
  say "$slug: note $key recorded."
}

cmd_spec() {
  if [[ "${2:-}" == note && -n "${1:-}" ]]; then hw_spec_note "$1" "${@:3}"; return; fi
  local slug=${1:-} what=${2:-} line="" ev="" partial=false; [[ -n "$slug" && "$what" == "done" ]] || die "usage: hawthorne spec <slug> done --verify-line <line> [--evidence <path>] [--partial] | note <KEY> --text <t>|--text-file <f>"
  shift 2
  while (( $# )); do
    case "$1" in
      --verify-line) line=${2:-}; shift 2 || die "--verify-line needs the summary line" ;;
      --evidence) ev=${2:-}; shift 2 || die "--evidence needs a path" ;;
      --partial) partial=true; shift ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  require_main_checkout; hw_run ""
  st -e --arg s "$slug" 'any(.specs[]; .slug == $s)' >/dev/null || die "this run has no spec $slug"
  grep -Eq -- "$(ka_get VERIFY_LINE_REGEX)" <<<"$line" || die "--verify-line must be $VC's summary line, pasted"
  # A review that doesn't approve refuses the first call (D-1): the lead gets one chance to fix and re-review, then the
  # spec finishes as not ready, so a review that never approves can't hold up a run.
  local scoped notready=false verdict="" rpath="" ship rfile shown
  scoped=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | .scoped // false')
  if [[ "$partial" == false ]]; then
    ship=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | .ship // empty'); ship=${ship:-$PREFIX$slug}
    rpath=$(hw_review_path "$slug" "$ship"); rfile=$rpath; [[ "$rfile" == /* ]] || rfile="$MAIN/$rfile"
    if [[ -e "$rfile" ]]; then
      verdict=$(head -n1 "$rfile" 2>/dev/null || true); verdict=${verdict%$'\r'}; verdict=${verdict:0:500}
      case "${verdict,,}" in
        approve*) ;;
        spec-question*) notready=true ;;
        *)
          if [[ "$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | has("review_refused")')" == true ]]; then notready=true
          else
            shown=$(hw_clean <<<"${verdict:-(nothing)}")
            st_update '.specs |= map(if .slug == $s then .finished = false | .review_refused = {at: $at, verdict: $v, path: $p} | del(.not_ready) else . end) | note("\($s) refused: the review says \($c)")' \
              --arg s "$slug" --arg v "$verdict" --arg p "$rpath" --arg c "$shown"
            [[ "$scoped" == true ]] || hw_kit set "$slug" phase review >/dev/null 2>&1 || true
            say "$slug isn't finished: its review says \`$shown\` ($rpath)."
            say "Run the $(ka_get AGENT_REVIEWER) again on $ship's head, after the fixes, and have it write its new verdict in that same file. Never edit the verdict by hand."
            say "The next call to this command finishes $slug either way, as not ready if the verdict still isn't approve."
            exit 2
          fi ;;
      esac
    else
      say "No review found for $slug (looked for $rpath), so it's finished without one."
    fi
  fi
  # The change report is rewritten for each spec, so each one is kept with the run.
  local keep="" level=null src; src="$MAIN/$(ka_get RISK_REPORT_FILE)"
  if [[ -f "$src" ]]; then
    keep=".agent/hawthorne/change-$RUN-$slug.md"; cp "$src" "$MAIN/$keep"
    level=$(head -n1 "$src" | jq -Rs --arg re "$(ka_get RISK_LEVEL_REGEX)" 'sub("\\s+$"; "") | (match($re) | .captures[0].string) // null' 2>/dev/null) || level=null
    [[ -n "$level" ]] || level=null
  fi
  st_update '.specs |= map(if .slug == $s then .finished = true | .verify_line = $l | .evidence = (if $e == "" then null else $e end) | .level = $v | .change_report = (if $k == "" then null else $k end) | .partial = $p | del(.not_ready) | if $nr then .not_ready = {verdict: $rv, path: $rp} else . end else . end) | note("\($s) wrapped up: \($l)")' \
    --arg s "$slug" --arg l "$line" --arg e "$ev" --argjson v "$level" --arg k "$keep" --argjson p "$partial" \
    --argjson nr "$notready" --arg rv "$verdict" --arg rp "$rpath"
  # The whole spec went through review and the verifier: its status moves on with it, or kit-status still says
  # "integrate, then review" in the morning. A partial run, or a campaign stage covering some tasks, isn't finished.
  if [[ "$partial" == false && "$scoped" != true ]]; then
    local phase=verified first=""
    if [[ "$notready" == true ]]; then phase=review
    elif [[ -n "$ev" ]]; then
      [[ "$ev" == /* ]] || ev="$MAIN/$ev"
      first=$(head -n1 "$ev" 2>/dev/null || true)
      [[ -f "$ev" && "$first" != "NOT READY"* ]] && phase=handoff
    fi
    hw_kit set "$slug" phase "$phase" >/dev/null 2>&1 || say "(kit-status kept $slug's phase; kit-status $slug --line says where it stands)"
  fi
  say "$slug wrapped up. Next: hawthorne next"
}

cmd_halt() {
  local why=${1:-} detail=""; [[ -n "$why" ]] || die "usage: hawthorne halt verify-broken|same-failure|context|usage|other [--detail <text>]"
  shift
  case "$why" in verify-broken|same-failure|context|usage|other) ;; *) die "unknown reason '$why'" ;; esac
  while (( $# )); do
    case "$1" in
      --detail) detail=${2:-}; shift 2 || die "--detail needs text" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  require_main_checkout; hw_run ""
  st_update '.stop_reason = (.stop_reason // $w) | .stop_detail = (.stop_detail // (if $d == "" then null else $d end)) | note("halted: \($w) \($d)")' --arg w "$why" --arg d "$detail"
  say "halted: $why. Commit what passed and end your turn."
}

# ---- The fold (RUN_FOLD_FIXUPS=on) -----------------------------------------------------------------------
hw_fold_name() { if kc_multi; then kc_repo_name "$1" "$MAIN"; else echo .; fi; }  # the repo's key in .starts and --repo
# hw_start_lookup <slug>: {starts: {<repo>: {branch, sha}}, notes: [...]} for each repo with no start yet: the ship
# branch's sha, else the from branch's, else the base's. A failed lookup records nothing and adds a note.
hw_start_lookup() {
  local slug=$1 ship from have list r name sha starts='{}' notes='[]' b
  ship=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | .ship // empty'); ship=${ship:-$PREFIX$slug}
  from=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | .from // empty')
  have=$(st -c --arg s "$slug" '[.specs[] | select(.slug == $s) | .starts // {}] | .[0] // {}') || return 1
  list=$(hw_repos) || return 1
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    name=$(hw_fold_name "$r")
    jq -e --arg n "$name" 'has($n)' <<<"$have" >/dev/null && continue
    sha=""
    if ! sha=$(git -C "$r" rev-parse --verify -q "refs/heads/$ship^{commit}"); then
      sha=""
      if [[ -n "$from" ]]; then sha=$(git -C "$r" rev-parse --verify -q "refs/heads/$from^{commit}") || sha=""; fi
      if [[ -z "$sha" ]]; then b=$(base_ref "$r" "$MAIN"); [[ -z "$b" ]] || sha=$(git -C "$r" rev-parse --verify -q "$b^{commit}") || sha=""; fi
    fi
    if [[ -n "$sha" ]]; then starts=$(jq -c --arg n "$name" --arg b "$ship" --arg h "$sha" '.[$n] = {branch: $b, sha: $h}' <<<"$starts")
    else notes=$(jq -c --arg t "$slug: no start recorded in $name (no $ship, from or base sha): the fold refuses there" '. + [$t]' <<<"$notes"); fi
  done <<<"$list"
  jq -cn --argjson s "$starts" --argjson n "$notes" '{starts: $s, notes: $n}'
}
hw_repo_dirty() {  # hw_repo_dirty <repo>: hw_tree_dirty's read, for that repo only; fails when git can't say
  local e p fin=""
  # No temp file: nothing another process can unlink or replace between the write and the read (R6-2)
  while IFS= read -r -d '' e || { fin=$e; false; }; do
    p=${e:3}
    # A sandbox mask is always untracked (??): any tracked change, a submodule's included, counts
    [[ "${e:0:2}" == '??' && -e "$1/$p" && ! -f "$1/$p" && ! -L "$1/$p" ]] && continue
    printf '%s\n' "${p//$'\n'/\\n}"
  done < <(git -C "$1" status --porcelain -z --untracked-files=all 2>/dev/null; printf 'status-exit=%s' "$?")
  [[ "$fin" == status-exit=0 ]] || return 1
}
hw_repo_busy() {  # hw_repo_busy <repo>: the first operation in progress, or nothing; fails when git can't say
  local s f
  for s in rebase-merge rebase-apply MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD sequencer BISECT_LOG; do
    f=$(git -C "$1" rev-parse --path-format=absolute --git-path "$s" 2>/dev/null) && [[ -n "$f" ]] || return 1
    [[ -e "$f" ]] && { echo "$s"; return 0; }
  done
  return 0
}
hw_fold_record() {  # hw_fold_record <slug> <json>
  st_update '.specs |= map(if .slug == $s then .folds = ((.folds // []) + [$f + {at: $at}]) else . end)
    | note("\($s) fold \($f.outcome) in \($f.repo)\(if $f.reason then ": \($f.reason)" else "" end)")' --arg s "$1" --argjson f "$2"
}
FOLD_SLUG="" FOLD_NAME="" FOLD_SHIP="" FOLD_START="" FOLD_LAB="" FOLD_HALTED=0
hw_fold_refuse() {  # hw_fold_refuse <reason> [<before> [<after>]]: print, record, return 3
  say "${FOLD_LAB}fold refused: $1"
  hw_fold_record "$FOLD_SLUG" "$(jq -cn --arg r "$FOLD_NAME" --arg b "$FOLD_SHIP" --arg st "$FOLD_START" --arg why "$1" --arg pre "${2:-}" --arg aft "${3:-}" \
    '{repo: $r, branch: $b, start: (if $st == "" then null else $st end), before: (if $pre == "" then null else $pre end),
      after: (if $aft == "" then null else $aft end), fixups: 0, outcome: "refused", reason: $why}')"
  return 3
}
hw_fold_inprogress() { local s f; for s in rebase-merge rebase-apply; do f=$(git -C "$1" rev-parse --path-format=absolute --git-path "$s" 2>/dev/null) || return 0; [[ -e "$f" ]] && return 0; done; return 1; }
hw_fold_back() {  # hw_fold_back <repo> <pre> <tree>: abort and reset; 0 only when HEAD is the ship branch at pre, tree as before
  local r=$1 pre=$2 tree=$3 ok=0 busy
  if hw_fold_inprogress "$r"; then git -C "$r" rebase --abort >/dev/null 2>&1 || return 1; fi
  hw_fold_inprogress "$r" && return 1
  # The reset only ever runs on the ship branch: when HEAD is anywhere else, nothing is reset and the caller halts
  [[ "$(git -C "$r" symbolic-ref -q HEAD 2>/dev/null)" == "refs/heads/$FOLD_SHIP" ]] || return 1
  git -C "$r" reset -q --hard "$pre" >/dev/null 2>&1 || ok=1
  [[ "$(git -C "$r" symbolic-ref -q HEAD 2>/dev/null)" == "refs/heads/$FOLD_SHIP" ]] || ok=1
  [[ "$(git -C "$r" rev-parse --verify -q "refs/heads/$FOLD_SHIP" 2>/dev/null)" == "$pre" ]] || ok=1
  [[ "$(git -C "$r" rev-parse --verify -q "refs/heads/$FOLD_SHIP^{tree}" 2>/dev/null)" == "$tree" ]] || ok=1
  busy=$(hw_repo_busy "$r") && [[ -z "$busy" ]] || ok=1
  return $ok
}
hw_fold_halt() {  # hw_fold_halt <repo> <pre> <why>: the reset didn't hold
  local now h; now=$(git -C "$1" rev-parse --verify -q "refs/heads/$FOLD_SHIP" 2>/dev/null || echo unknown)
  h=$(git -C "$1" symbolic-ref -q --short HEAD 2>/dev/null) || h=detached
  ( hw_fold_refuse "$3; the reset to $2 didn't hold: $FOLD_SHIP is at $now, and HEAD is on $h" "$2" "$now" )
  # In a subshell: a halt that can't be written (the lock held) must never end the verb with exit 2
  ( cmd_halt other --detail "$FOLD_NAME $FOLD_SHIP at $now, wanted $2; HEAD is on $h" ) \
    || say "halted: other, but the run file couldn't record it: $FOLD_SHIP is at $now, wanted $2. Stop: end your turn."
  FOLD_HALTED=1  # cmd_fold folds no further repo after a halt
  return 3
}
# hw_fold_held <repo> <ship> <commit>: what holds the commit besides the ship branch (nothing when nothing does); fails
# when it can't tell. It doesn't read a worktree through its directory or `worktree list`: it reads every admin dir
# under the common dir's worktrees/ itself, whatever its gitdir file says, with git told that dir by --git-dir. The
# entries are listed with find (NUL-separated), whatever their names or the shell's glob options. Find's output is
# read without a temp file, and a find that fails (or a read that ends early) makes the function fail. Held
# means: any ref this checkout sees, each other worktree's HEAD, and its own refs (refs/worktree, refs/bisect,
# refs/rewritten). Refused (held): a worktree whose gitdir file is missing, whose directory is gone, whose common dir
# isn't this repo's or whose HEAD git can't read; an environment that moves git's dirs (GIT_DIR, GIT_COMMON_DIR,
# GIT_WORK_TREE, GIT_INDEX_FILE, GIT_OBJECT_DIRECTORY, GIT_ALTERNATE_OBJECT_DIRECTORIES, GIT_NAMESPACE,
# GIT_REPLACE_REF_BASE, GIT_GRAFT_FILE, GIT_SHALLOW_FILE); a grafts file; a shallow repository. History is read
# without replace refs. GIT_CONFIG_PARAMETERS and GIT_CONFIG_COUNT aren't refused: Claude Code's sandbox sets them.
hw_fold_held() {
  local r=$1 ship=$2 c=$3 held v common d g wh own rc fin
  local -a ents=()
  for v in GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES \
           GIT_NAMESPACE GIT_REPLACE_REF_BASE GIT_GRAFT_FILE GIT_SHALLOW_FILE; do
    [[ -z "${!v+x}" ]] || { printf 'the environment (%s is set)\n' "$v"; return 0; }
  done
  common=$(git -C "$r" rev-parse --path-format=absolute --git-common-dir) && [[ -n "$common" && -d "$common" ]] || return 1
  [[ ! -e "$common/info/grafts" ]] || { printf 'a grafts file (%s)\n' "$common/info/grafts"; return 0; }
  [[ "$(git -C "$r" rev-parse --is-shallow-repository)" == false ]] || { printf 'a shallow repository\n'; return 0; }
  held=$(git -C "$r" --no-replace-objects for-each-ref --contains "$c" --format='%(refname)') || return 1
  held=$(grep -vxF "refs/heads/$ship" <<<"$held" || true)
  [[ -z "$held" ]] || { printf '%s\n' "$(head -n 3 <<<"$held" | tr '\n' ' ')"; return 0; }
  [[ -e "$common/worktrees" || -L "$common/worktrees" ]] || return 0
  [[ -d "$common/worktrees" && ! -L "$common/worktrees" ]] || { printf '%s, which is not a directory\n' "$common/worktrees"; return 0; }
  # Every entry, whatever its name and whatever the shell's glob options (noglob, failglob, dotglob): find, NUL-separated
  [[ -r "$common/worktrees" && -x "$common/worktrees" ]] || { printf '%s, which cannot be listed\n' "$common/worktrees"; return 0; }
  # No temp file: nothing another process can unlink or replace between the write and the read (R6-1)
  fin=""
  while IFS= read -r -d '' d || { fin=$d; false; }; do ents+=("$d"); done \
    < <(find "$common/worktrees" -mindepth 1 -maxdepth 1 -print0 2>/dev/null; printf 'find-exit=%s' "$?")
  [[ "$fin" == find-exit=0 ]] || return 1
  for d in "${ents[@]+"${ents[@]}"}"; do
    [[ -d "$d" && ! -L "$d" ]] || { printf 'the worktree admin entry %s, which is not a directory\n' "$d"; return 0; }
    g=$(cat "$d/gitdir" 2>/dev/null) && [[ -n "$g" ]] || { printf 'the worktree %s, whose gitdir file is missing\n' "$d"; return 0; }
    [[ "$g" == /* ]] || g="$d/$g"  # git reads a relative gitdir file against the admin dir
    [[ -d "${g%/.git}" ]] || { printf 'the worktree %s, whose directory is missing\n' "${g%/.git}"; return 0; }
    [[ "$(git --git-dir="$d" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" -ef "$common" ]] \
      || { printf 'the worktree %s, whose common dir is not this repo'"'"'s\n' "$d"; return 0; }
    wh=$(git --git-dir="$d" rev-parse --verify -q 'HEAD^{commit}' 2>/dev/null) && [[ -n "$wh" ]] \
      || { printf 'the worktree %s, whose HEAD git cannot read\n' "$d"; return 0; }
    git -C "$r" --no-replace-objects merge-base --is-ancestor "$c" "$wh" 2>/dev/null && rc=0 || rc=$?
    case $rc in 0) printf 'the worktree %s (HEAD)\n' "${g%/.git}"; return 0 ;; 1) ;; *) return 1 ;; esac
    own=$(git --git-dir="$d" --no-replace-objects for-each-ref --contains "$c" --format='%(refname)' refs/worktree refs/bisect refs/rewritten) || return 1
    [[ -z "$own" ]] || { printf 'the worktree %s (%s)\n' "${g%/.git}" "$(head -n 3 <<<"$own" | tr '\n' ' ')"; return 0; }
  done
  return 0
}
hw_fold_repo() {  # hw_fold_repo <slug> <ship> <repo>: 0 folded or nothing to fold (or skipped), 3 refused
  local slug=$1 ship=$2 r=$3 start base head busy dirty merges oldest held line n i j t s total older
  FOLD_SLUG=$slug FOLD_SHIP=$ship FOLD_NAME=$(hw_fold_name "$r") FOLD_START="" FOLD_LAB=$(hw_label "$r")
  # 1. the ship branch exists
  if ! git -C "$r" rev-parse --verify -q "refs/heads/$ship^{commit}" >/dev/null; then
    if kc_multi; then return 0; fi
    hw_fold_refuse "there is no branch $ship"; return 3
  fi
  # 2. a recorded start
  start=$(st -r --arg s "$slug" --arg n "$FOLD_NAME" '[.specs[] | select(.slug == $s) | .starts[$n].sha // empty] | .[0] // empty')
  [[ "$start" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] || { hw_fold_refuse "the run recorded no start for $ship here"; return 3; }
  FOLD_START=$start
  # 3. the start is an ancestor of the ship branch
  git -C "$r" merge-base --is-ancestor "$start" "refs/heads/$ship" 2>/dev/null || { hw_fold_refuse "the recorded start $start isn't an ancestor of $ship"; return 3; }
  # 4. anything to fold
  local subj; subj=$(git -C "$r" log --reverse --format='%H %s' "$start..refs/heads/$ship") || { hw_fold_refuse "can't read the commits in $start..$ship"; return 3; }
  if ! grep -q '^[0-9a-f]* fixup!' <<<"$subj"; then say "${FOLD_LAB}nothing to fold on $ship"; return 0; fi
  # 5. HEAD is the ship branch, and it isn't the base
  head=$(git -C "$r" symbolic-ref -q HEAD 2>/dev/null) || head=""
  [[ "$head" == "refs/heads/$ship" ]] || { hw_fold_refuse "$ship isn't checked out here (HEAD is ${head:-detached})"; return 3; }
  if kc_multi; then base=$(hw_base_of "$r"); else base=$BASE; fi
  [[ "$ship" != "$base" ]] || { hw_fold_refuse "$ship is the base branch"; return 3; }
  # 6. a clean tree, nothing in progress
  dirty=$(hw_repo_dirty "$r") || { hw_fold_refuse "can't read the tree's state"; return 3; }
  [[ -z "$dirty" ]] || { hw_fold_refuse "the tree isn't clean: $(head -n 5 <<<"$dirty" | tr '\n' ' ')"; return 3; }
  busy=$(hw_repo_busy "$r") || { hw_fold_refuse "can't tell whether an operation is in progress"; return 3; }
  [[ -z "$busy" ]] || { hw_fold_refuse "an operation is in progress ($busy)"; return 3; }
  # 7. no merge in the range (D-2 A)
  merges=$(git -C "$r" rev-list --merges "$start..refs/heads/$ship") || { hw_fold_refuse "can't list merges"; return 3; }
  [[ -z "$merges" ]] || { hw_fold_refuse "the range holds a merge commit ($(head -c 12 <<<"$merges"))"; return 3; }
  # 8. nothing else holds a commit of the range
  oldest=$(head -n1 <<<"$subj"); oldest=${oldest%% *}
  held=$(hw_fold_held "$r" "$ship" "$oldest") || { hw_fold_refuse "can't list the refs and worktrees that might hold the range"; return 3; }
  [[ -z "$held" ]] || { hw_fold_refuse "the range is held by $held"; return 3; }
  # 9. subjects
  local -a shas=() subs=()
  while IFS= read -r line; do shas+=("${line%% *}"); subs+=("${line#* }"); done <<<"$subj"
  n=0
  for i in "${!subs[@]}"; do
    s=${subs[$i]}
    case "$s" in
      squash!*|amend!*) hw_fold_refuse "'$s' is a squash! or amend! commit: only fixup! is folded"; return 3 ;;
      # git skips every space after the prefix, so check 9 would aim it elsewhere than git does
      "fixup! "[[:space:]]*) hw_fold_refuse "'$s' has more than one space after fixup!"; return 3 ;;
      "fixup! "*) ;;
      fixup!*) hw_fold_refuse "'$s' has no space after fixup!"; return 3 ;;
      *) continue ;;
    esac
    t=${s#fixup! }
    case "$t" in fixup!*|squash!*|amend!*) hw_fold_refuse "'$s' is a nested fixup"; return 3 ;; esac
    total=0 older=0
    for j in "${!subs[@]}"; do
      [[ "${subs[$j]}" == "$t" ]] || continue
      total=$((total + 1)); (( j < i )) && older=$((older + 1))
    done
    (( total > 0 )) || { hw_fold_refuse "'$s': no commit '$t' in the range since the start"; return 3; }
    (( total == 1 )) || { hw_fold_refuse "'$s': $total commits '$t' in the range"; return 3; }
    (( older == 1 )) || { hw_fold_refuse "'$s' is older than '$t'"; return 3; }
    n=$((n + 1))
  done
  # The fold, then the proof
  local pre tree after atree left log rrc before cnt anc
  pre=$(git -C "$r" rev-parse --verify -q "refs/heads/$ship") && tree=$(git -C "$r" rev-parse --verify -q "$pre^{tree}") || { hw_fold_refuse "can't read $ship"; return 3; }
  before=$(git -C "$r" rev-list --count "$start..refs/heads/$ship") || { hw_fold_refuse "can't count the commits in $start..$ship"; return 3; }
  # The first write comes before the rebase: a lock or write that fails dies here, with nothing changed
  st_update 'note($t)' --arg t "$slug fold of $ship in $FOLD_NAME starting at $pre"
  log=$(GIT_SEQUENCE_EDITOR=: GIT_EDITOR=: git -C "$r" rebase -i --autosquash --no-update-refs "$start" 2>&1) && rrc=0 || rrc=$?
  if (( rrc != 0 )); then
    hw_fold_back "$r" "$pre" "$tree" || { hw_fold_halt "$r" "$pre" "the rebase stopped"; return 3; }
    ( hw_fold_refuse "the rebase stopped ($(tail -n1 <<<"$log")); $ship is back at $pre" "$pre" ); return 3
  fi
  after=$(git -C "$r" rev-parse --verify -q "refs/heads/$ship") || after=""
  atree=$(git -C "$r" rev-parse --verify -q "refs/heads/$ship^{tree}") || atree=""
  # Every read must succeed and agree; an empty or failed read is a difference (capture first, then compare)
  left=$(git -C "$r" log --format=%s "$start..refs/heads/$ship" 2>/dev/null) && left=$(grep -c '^fixup!' <<<"$left" || true) || left=""
  cnt=$(git -C "$r" rev-list --count "$start..refs/heads/$ship" 2>/dev/null) || cnt=""
  anc=ok; git -C "$r" merge-base --is-ancestor "$start" "refs/heads/$ship" 2>/dev/null || anc=""
  # Check 8 again: a ref or worktree that came to hold a pre-fold commit during the fold (a hook) is a difference
  held=$(hw_fold_held "$r" "$ship" "$oldest") || held="(can't tell)"
  if [[ -z "$after" || -z "$atree" || "$atree" != "$tree" || "$left" != 0 || "$cnt" != "$((before - n))" || -z "$anc" || -n "$held" \
        || "$(git -C "$r" symbolic-ref -q HEAD 2>/dev/null)" != "refs/heads/$ship" ]]; then
    local stat; stat=$(git -C "$r" diff --stat "$pre" "${after:-HEAD}" 2>&1)
    hw_fold_back "$r" "$pre" "$tree" || { hw_fold_halt "$r" "$pre" "the fold changed the tree, left a fixup! or was held"; return 3; }
    say "$stat"
    # The branch is back at pre, so the record's after is pre's too (the report reads a different after as "left there")
    ( hw_fold_refuse "the fold changed the tree, left a fixup! or was held$(if [[ -n "$held" ]]; then echo " (by $held)"; fi), so $ship is back at $pre: $(tr '\n' ' ' <<<"$stat")" "$pre" ); return 3
  fi
  if ! ( hw_fold_record "$slug" "$(jq -cn --arg r "$FOLD_NAME" --arg b "$ship" --arg st "$start" --arg pre "$pre" --arg aft "$after" --argjson n "$n" \
    '{repo: $r, branch: $b, start: $st, before: $pre, after: $aft, fixups: $n, outcome: "folded", reason: null}')" ); then
    hw_fold_back "$r" "$pre" "$tree" || { hw_fold_halt "$r" "$pre" "the fold couldn't be recorded"; return 3; }
    ( hw_fold_refuse "the fold couldn't be recorded, so $ship is back at $pre" "$pre" ); return 3
  fi
  say "${FOLD_LAB}folded $n fixups on $ship: $(git -C "$r" rev-parse --short "$pre") -> $(git -C "$r" rev-parse --short "$after")"
  return 0
}
cmd_fold() {
  local slug="" only="" ship list r rc=0 names=""
  while (( $# )); do
    case "$1" in
      --repo) only=${2:-}; [[ -n "$only" ]] || die "--repo needs a repo's name"; shift 2 ;;
      -*) die "unknown flag: $1" ;;
      *) [[ -z "$slug" ]] || die "usage: hawthorne fold <slug> [--repo <r>]"; slug=$1; shift ;;
    esac
  done
  [[ "$(ka_get RUN_FOLD_FIXUPS)" == on ]] || die "fold is off for this kit (RUN_FOLD_FIXUPS isn't on): nothing was changed"
  [[ -n "$slug" ]] || die "usage: hawthorne fold <slug> [--repo <r>]"
  require_main_checkout; hw_run ""
  st -e --arg s "$slug" 'any(.specs[]; .slug == $s)' >/dev/null || die "this run has no spec $slug"
  ship=$(st -r --arg s "$slug" '.specs[] | select(.slug == $s) | .ship // empty'); [[ -n "$ship" ]] || die "the run names no ship branch for $slug"
  list=$(hw_repos) || die "can't list the repos"
  [[ -n "$list" ]] || die "no repos to fold in"
  local -a repos=()
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    names+=" $(hw_fold_name "$r")"
    [[ -z "$only" || "$(hw_fold_name "$r")" == "$only" ]] && repos+=("$r")
  done <<<"$list"
  (( ${#repos[@]} )) || die "--repo $only: no such repo (repos:$names)"
  for r in "${repos[@]}"; do
    hw_fold_repo "$slug" "$ship" "$r" || rc=3
    (( FOLD_HALTED == 0 )) || break
  done
  exit "$rc"
}
