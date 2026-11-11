# shellcheck shell=bash
# shellcheck disable=SC2016,SC2015  # single quotes hold jq; in "A && check ok || check bad", check never fails
# hawthorne's state: the run file and what the lead asks and tells it. A script owns this rather than the lead's
# memory, so retries and stop conditions hold through compaction, a crash or a confused model.

die() { printf 'hawthorne: %s\n' "$*" >&2; exit 2; }
say() { printf '%s\n' "$*"; }
LOCKED=""
hw_unlock() { if [[ -n "$LOCKED" ]]; then rmdir "$LOCKED" 2>/dev/null; LOCKED=""; fi; return 0; }
trap hw_unlock EXIT

hw_env() {  # sets ROOT, MAIN, HW_DIR, OVERLAY, BASE, SPECS
  ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git repo"
  kit_enabled "$ROOT" || die "this repo isn't kit-enabled (no .kit/verify.env): run enable-repo.sh first"
  MAIN=$(main_root "$ROOT")
  HW_DIR="$MAIN/.agent/hawthorne"; OVERLAY="$HW_DIR/settings.json"
  BASE=$(base_branch "$MAIN")
  SPECS=$(cfg_get "$MAIN" SPECS_DIR); SPECS=${SPECS:-docs/specs}; SPECS=${SPECS%/}
  mkdir -p "$HW_DIR" 2>/dev/null || true
}
require_main_checkout() {
  is_linked_worktree "$ROOT" && die "this is an agent worktree. Only the lead in the main checkout records run state: put this in your final message."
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
  local s=${1%.*}; printf '%dh %02dm' "$((s / 3600))" "$(((s % 3600) / 60))"
}
hw_kit() { ( cd "$MAIN" && "$KIT_HOME/status" "$@" ); }
hw_verify() { ( cd "$MAIN" && "$KIT_HOME/verify" "$@" ); }

hw_lock() {  # mkdir is atomic; the run has one lead, but the supervisor and `hawthorne stop` write too
  local l="$HW_DIR/.lock" i
  for (( i = 0; i < 100; i++ )); do
    if mkdir "$l" 2>/dev/null; then LOCKED=$l; return 0; fi
    sleep 0.1
  done
  die "another hawthorne holds $l. If none is running, remove it: rmdir '$l'"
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
    mv "$tmp" "$RUN_JSON"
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
  jq -r --arg rules "$rules" --arg self "hawthorne start $RUN" '
    def clean: tostring | gsub("[\u0000-\u0008\u000b-\u001f\u007f]"; "");
    "# Hawthorne run \(.id)", "",
    "**State:** \(if .finished_at then "finished, stopped: \(.stop_reason // "unknown")" elif .segment_started then "running" else "not started" end)  ·  **Approved:** \(if .approved then .approved.at else "no" end)  ·  **Base:** \(.base)", "",
    "## Scope", "",
    "| spec | task | status | tries | branch | goal |", "|---|---|---|---|---|---|",
    (.tasks[] | "| \(.slug) | \(.id) | \(.status) | \(.attempts) | \(.branch // "-") | \(.goal | clean | gsub("\\|"; "/")) |"), "",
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
  local e p
  while IFS= read -r -d '' e; do
    p=${e:3}
    [[ -e "$MAIN/$p" && ! -f "$MAIN/$p" && ! -L "$MAIN/$p" ]] && continue
    printf '%s\n' "$p"
  done < <(git -C "$MAIN" status --porcelain -z --untracked-files=all)
}
hw_spec_cat() {  # hw_spec_cat <slug> <file>: the live copy, wherever it is
  local rel="$SPECS/$1/$2"
  if git -C "$MAIN" cat-file -e "ship/$1:$rel" 2>/dev/null; then git -C "$MAIN" show "ship/$1:$rel"; return; fi
  if [[ -f "$MAIN/$rel" ]]; then cat "$MAIN/$rel"; return; fi
  git -C "$MAIN" show "$BASE:$rel" 2>/dev/null
}
hw_refs_hash() { git -C "$MAIN" for-each-ref --format='%(refname) %(objectname)' refs/remotes | sha256sum | cut -d' ' -f1; }

# ---- prep ---------------------------------------------------------------------------------------------
cmd_preflight() {
  (( $# )) || die "usage: hawthorne preflight <slug...>"
  local bad=0 slug j phase dirty help cur
  check() { if [[ "$1" == ok ]]; then say "ok    $2"; else say "FAIL  $2"; bad=1; fi; }
  help=$(claude --help 2>&1 || true)
  if grep -q -- '--settings' <<<"$help" && grep -q -- '--permission-prompts' <<<"$help"; then check ok "claude has --settings and --permission-prompts"
  else check bad "this claude lacks --settings or --permission-prompts: a run depends on both. Update Claude Code."; fi
  check ok "repo is kit-enabled"
  [[ -n "$(base_ref "$MAIN")" ]] && check ok "base branch $BASE exists" || check bad "base branch $BASE doesn't exist: set BASE_BRANCH in .kit/verify.env"
  dirty=$(hw_tree_dirty)
  [[ -z "$dirty" ]] && check ok "working tree is clean" || check bad "working tree isn't clean: $(head -n 5 <<<"$dirty" | tr '\n' ' ')"
  cur=$(git -C "$MAIN" symbolic-ref --short -q HEAD || echo DETACHED)
  [[ "$cur" == "$BASE" ]] && check ok "on the base branch" || check bad "on $cur, not $BASE: git switch $BASE, so verify checks what the run builds on"
  for slug in "$@"; do
    if ! j=$(hw_kit "$slug" --json 2>/dev/null); then check bad "$slug has no status file: kit-status init $slug && kit-status sync $slug"; continue; fi
    phase=$(jq -r .phase <<<"$j")
    case "$phase" in
      drafting) check bad "$slug is still being drafted: approve the spec first" ;;
      pr-open|merged|deployed|closed) check bad "$slug is already $phase" ;;
      *) check ok "$slug is approved (phase $phase)" ;;
    esac
    if [[ "$(jq '[.tasks[] | select(.source != "tasks.md")] | length' <<<"$j")" -gt 0 ]]; then check ok "$slug has a plan with $(jq '.tasks | length' <<<"$j") tasks"
    else check bad "$slug has no plan with a ## Task index: run web-planner now, so its questions come up while the user is here"; fi
    if git -C "$MAIN" rev-parse --verify -q "refs/heads/ship/$slug" >/dev/null; then say "note  ship/$slug exists: the run continues on it"; fi
  done
  if [[ "$cur" == "$BASE" && -z "$dirty" ]]; then
    local vout vrc
    vout=$(hw_verify fast 2>&1); vrc=$?
    if (( vrc == 0 )); then check ok "$(grep -E '^VERIFY|VERIFY fast' <<<"$vout" | tail -n1)"
    else check bad "agent-verify fast fails on the base: $(tail -n1 <<<"$vout")"; fi
  else
    check bad "agent-verify fast not run: the tree must be clean and on $BASE first"
  fi
  if (( bad == 0 )); then
    # init reads this: a run on a base that already fails would park every task and waste the night. Docs aren't in the
    # fingerprint, so the decisions.md commit prep makes after this doesn't invalidate it.
    { kit_fingerprint "$MAIN"; printf '%s\n' "$@"; } > "$HW_DIR/preflight-ok"
    say "preflight: PASS"
  else
    rm -f "$HW_DIR/preflight-ok"; say "preflight: FAIL"; exit 1
  fi
}

cmd_questions() {
  (( $# )) || die "usage: hawthorne questions <slug...>"
  local slug s found=0 txt f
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
    for f in "$MAIN/$SPECS/$slug"/questions-*.md; do
      [[ -f "$f" ]] && section "$slug: unfiled question from a test-writer: ${f#"$MAIN"/}" "$(cat "$f")"
    done
  done
  for f in "$MAIN"/docs/proposals/*.md; do
    [[ -f "$f" ]] && section "Unfiled proposal: ${f#"$MAIN"/}" "$(head -n 3 "$f")"
  done
  printf '\nquestions: %d groups\n' "$found"
}

# Pulls each task's verify command out of plan.md. The planner writes prose around it, so this reads the line
# after a heading or bullet that names a task id, and takes the backticked text when there is some.
hw_plan_verifies() {  # hw_plan_verifies <slug> <ids, space separated> → "<id>\t<command>"
  hw_spec_cat "$1" plan.md 2>/dev/null | awk -v ids="$2" '
    BEGIN { n = split(ids, a, " "); for (i = 1; i <= n; i++) known[a[i]] = 1 }
    /^\|/ { next }
    /^#+ |^[-*] |^\*\*/ {
      line = $0; gsub(/[*`:,()\[\]]/, " ", line); m = split(line, w, " ")
      for (i = 1; i <= m && i <= 4; i++) if (w[i] in known) { cur = w[i]; break }
    }
    tolower($0) ~ /^[-* ]*`?\*{0,2}verify\*{0,2}`?\*{0,2}[ ]*:/ && cur != "" {
      v = $0; sub(/^[^:]*:[ ]*/, "", v)
      if (match(v, /`[^`]+`/)) v = substr(v, RSTART + 1, RLENGTH - 2)
      gsub(/\t/, " ", v); if (v != "") print cur "\t" v
    }'
}

cmd_init() {
  local budget="" retries=3 max_usd="" hb=7200 delegation="" a; local -a slugs=()
  while (( $# )); do
    a=$1
    case "$a" in
      --budget) budget=${2:-}; shift 2 || die "--budget needs a value" ;;
      --retries) retries=${2:-}; shift 2 || die "--retries needs a value" ;;
      --max-usd) max_usd=${2:-}; shift 2 || die "--max-usd needs a value" ;;
      --heartbeat) hb=$(hw_seconds "${2:-}") || die "--heartbeat: use 2h, 90m or 0"; shift 2 ;;
      --delegation-file) delegation=${2:-}; shift 2 || die "--delegation-file needs a path" ;;
      -*) die "unknown flag: $a" ;;
      *) slugs+=("$a"); shift ;;
    esac
  done
  (( ${#slugs[@]} )) || die "usage: hawthorne init <slug...> --budget 8h --delegation-file <f> [--retries 3] [--max-usd N] [--heartbeat 2h]"
  require_main_checkout
  local secs; secs=$(hw_seconds "$budget") && (( secs > 0 )) || die "--budget is required: use 8h, 90m or 1h30m"
  [[ "$retries" =~ ^[1-9][0-9]*$ ]] || die "--retries must be a positive whole number"
  [[ -z "$max_usd" || "$max_usd" =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "--max-usd must be a number"
  [[ -f "$delegation" ]] || die "--delegation-file is required: it records what the run may decide and what must park"
  grep -qiE '^#+ *may decide' "$delegation" && grep -qiE '^#+ *must park' "$delegation" || die "the delegation file needs '## May decide' and '## Must park' sections"
  local pf="$HW_DIR/preflight-ok" s
  [[ -f "$pf" && "$(head -n1 "$pf")" == "$(kit_fingerprint "$MAIN")" ]] || die "the code hasn't passed preflight as it stands now. First: hawthorne preflight ${slugs[*]}"
  local passed; passed=$(tail -n +2 "$pf")
  for s in "${slugs[@]}"; do grep -qxF -- "$s" <<<"$passed" || die "$s hasn't been through preflight. First: hawthorne preflight ${slugs[*]}"; done

  local slug j verifies tasks='[]' specs='[]' scoped
  for slug in "${slugs[@]}"; do
    j=$(hw_kit "$slug" --json) || die "$slug has no status file: kit-status init $slug && kit-status sync $slug"
    [[ "$(jq '[.tasks[] | select(.source != "tasks.md")] | length' <<<"$j")" -gt 0 ]] || die "$slug has no plan with a ## Task index: run web-planner during prep"
    verifies=$(hw_plan_verifies "$slug" "$(jq -r '[.tasks[].id] | join(" ")' <<<"$j")" | jq -Rn '[inputs | split("\t") | {(.[0]): .[1]}] | add // {}')
    scoped=$(jq -c --arg slug "$slug" --argjson v "$verifies" '
      [.tasks[] | select(.eff == "done") | .id] as $done
      | [.tasks[] | select(.eff != "done")
         | {slug: $slug, id, goal, size, deps: ((.deps // []) - $done), verify: ($v[.id] // null),
            status: (if (.waiting // []) | length > 0 then "parked" else "pending" end), attempts: 0, failures: [],
            parked: (if (.waiting // []) | length > 0 then {kind: "decision", d: .waiting[0], waiting: "You: /decide \($slug) \(.waiting | join(", "))", command: null, log: null} else null end),
            branch: null, verify_line: null, started: null, finished: null}]' <<<"$j")
    tasks=$(jq -c --argjson add "$scoped" '. + $add' <<<"$tasks")
    specs=$(jq -c --arg slug "$slug" --arg t "$(jq -r .title <<<"$j")" '. + [{slug: $slug, title: $t, ship: "ship/\($slug)", finished: false, verify_line: null, evidence: null, level: null, change_report: null, partial: false}]' <<<"$specs")
  done

  local id now; now=$(hw_now); id=$(jq -rn --argjson t "$now" '$t | strftime("%Y%m%dT%H%M%SZ")')
  RUN=$id; RUN_JSON="$HW_DIR/run-$RUN.json"; RUN_MD="$HW_DIR/run-$RUN.md"
  [[ ! -e "$RUN_JSON" ]] || die "a run called $RUN already exists"
  jq -n --arg id "$id" --arg at "$(hw_ts "$now")" --arg base "$BASE" --argjson secs "$secs" --argjson retries "$retries" \
    --argjson max "${max_usd:-null}" --argjson hb "$hb" --rawfile deleg "$delegation" --argjson specs "$specs" --argjson tasks "$tasks" '
    {schema: 1, id: $id, created: $at, base: $base, base_sha: null, refs_sha: null, approved: null,
     budget_seconds: $secs, used_seconds: 0, retries: $retries, max_usd: $max, spent_usd: 0, heartbeat_seconds: $hb, delegation: $deleg,
     specs: $specs, tasks: $tasks, decisions: [], stop_reason: null, stop_detail: null, finished_at: null, segment_started: null,
     session: null, restarts: 0, safety: null, log: [{at: $at, text: "run created"}]}' > "$RUN_JSON" || die "couldn't write $RUN_JSON"
  printf '%s\n' "$RUN" > "$HW_DIR/current"
  hw_render
  say "run $RUN: $(jq '.tasks | length' "$RUN_JSON") tasks, $(jq '[.tasks[] | select(.status == "parked")] | length' "$RUN_JSON") already waiting on a decision"
  say "run file: ${RUN_MD#"$MAIN"/}"
}

# ---- What the lead does next -------------------------------------------------------------------------
hw_deadline() {  # seconds of budget left, or empty when no segment is running
  jq -r --argjson now "$(hw_now)" 'if .segment_started then (.budget_seconds - .used_seconds - ($now - .segment_started)) else empty end' "$RUN_JSON"
}
cmd_next() {
  hw_run "${1:-}"
  local left stopped="" out reason
  [[ -f "$HW_DIR/stop" ]] && stopped=$(cat "$HW_DIR/stop" 2>/dev/null); [[ -f "$HW_DIR/stop" && -z "$stopped" ]] && stopped=stopped
  left=$(hw_deadline)
  [[ -z "$stopped" && -n "$left" ]] && (( ${left%.*} <= 0 )) && stopped=budget
  out=$(jq -c --arg stopped "$stopped" '
    . as $r
    | ([.tasks[] | select(.status == "done") | "\(.slug)/\(.id)"]) as $done
    | def ready($slug): [$r.tasks[] | select(.slug == $slug)
        | select(.status == "running" or (.status == "pending" and (all(.deps[]?; . as $d | "\($slug)/\($d)" | IN($done[])))))] | .[0] // null;
      def stop($why): {action: "stop", reason: $why,
        then: "Finish the step you are on, commit what passed, then end your turn. The supervisor writes the report."};
    if .stop_reason then stop(.stop_reason)
    elif $stopped != "" then stop($stopped)
    else
      ([.specs[] | select(.finished | not) | . as $s
        | ready($s.slug) as $t
        | if $t then {action: "task", spec: $s.slug, ship: $s.ship, task: $t.id, goal: $t.goal, verify: $t.verify, attempt: ($t.attempts + 1), of: $r.retries, resuming: ($t.status == "running")}
          elif ([$r.tasks[] | select(.slug == $s.slug and .status == "done")] | length) > 0 then
            {action: "spec", spec: $s.slug, ship: $s.ship,
             complete: ([$r.tasks[] | select(.slug == $s.slug and .status != "done")] | length == 0)}
          else empty end] | .[0]) // (
        if ([.tasks[] | select(.status != "done")] | length) == 0 then stop("all-done") else stop("all-parked") end)
    end' "$RUN_JSON") || die "couldn't read $RUN_JSON"
  if [[ "$(jq -r .action <<<"$out")" == stop ]]; then
    reason=$(jq -r .reason <<<"$out")
    [[ "$(st -r '.stop_reason // ""')" == "$reason" ]] || st_update '.stop_reason = $r | note("stopping: \($r)")' --arg r "$reason"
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
      st_update '.tasks |= map(if .slug == $s and .id == $i then .status = "running" | .started = (.started // $at) else . end) | note("\($s)/\($i) started")' --arg s "$slug" --arg i "$id"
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
  grep -Eq 'VERIFY [a-z0-9]+: PASS' <<<"$line" || die "--verify-line must be agent-verify's passing summary, pasted: VERIFY fast: PASS (...). If it didn't pass, this is hawthorne task $slug $id fail."
  [[ -n "$branch" ]] && git -C "$MAIN" rev-parse --verify -q "refs/heads/$branch" >/dev/null || die "--branch must name the task's local branch"
  git -C "$MAIN" merge-base --is-ancestor "$branch" "ship/$slug" 2>/dev/null || die "$branch isn't merged into ship/$slug yet. Merge it, run agent-verify fast, then mark it done."
  st_update '.tasks |= map(if .slug == $s and .id == $i then .status = "done" | .branch = $b | .verify_line = $l | .finished = $at | .parked = null else . end) | note("\($s)/\($i) done: \($l)")' \
    --arg s "$slug" --arg i "$id" --arg b "$branch" --arg l "$line"
  hw_kit_task "$slug" task "$id" "done" --branch "$branch"
  say "$slug/$id done"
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
  local slug=$1 id=$2 kind="" waiting="" brief="" d="" cfile="" log="" cmd=null; shift 2
  while (( $# )); do
    case "$1" in
      --kind) kind=${2:-}; shift 2 || die "--kind needs a value" ;;
      --waiting) waiting=${2:-}; shift 2 || die "--waiting needs text" ;;
      --brief-file) brief=${2:-}; shift 2 || die "--brief-file needs a path" ;;
      --d) d=${2:-}; shift 2 || die "--d needs a decision id" ;;
      --command-file) cfile=${2:-}; shift 2 || die "--command-file needs a path" ;;
      --log) log=${2:-}; shift 2 || die "--log needs a path" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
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
  hw_park "$slug" "$id" "$(jq -cn --arg k "$kind" --arg d "$d" --arg w "$waiting" --arg l "$log" --argjson c "$cmd" '{kind: $k, d: (if $d == "" then null else $d end), waiting: $w, command: $c, log: (if $l == "" then null else $l end)}')" "$waiting"
  say "$slug/$id parked. Move on: hawthorne next"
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
  local d tmp
  d=$(hw_file_brief "$slug" "$brief") || exit 2
  # An entry already in the log keeps its own reversibility: rewording a brief mustn't lift the floor.
  # Captured first: under pipefail, a reader that stops at the first line can kill the writer and read as "no".
  local entry; entry=$(hw_kit decision show "$slug" "$d")
  if ! hw_brief_reversible "$entry"; then
    say "OUTSIDE THE RULES: $d isn't marked [reversible: yes] in the log. Park the task with this brief: hawthorne task <slug> <id> park --kind decision --d $d"; exit 3
  fi
  tmp=$(mktemp); printf 'Option %s. %s\nTo reverse: %s (cost: %s)\n' "$opt" "$why" "$rev" "$cost" > "$tmp"
  if ! hw_kit decision answer "$slug" "$d" --status decided-by-hawthorne --answer-file "$tmp" >/dev/null; then rm -f "$tmp"; die "couldn't record the answer to $d"; fi
  rm -f "$tmp"
  st_update '.decisions += [{slug: $s, d: $d, task: (if $t == "" then null else $t end), option: $o, why: $w, reverse: $r, cost: $c, at: $at}] | note("\($s) \($d) decided by hawthorne: option \($o)")' \
    --arg s "$slug" --arg d "$d" --arg t "$task" --arg o "$opt" --arg w "$why" --arg r "$rev" --arg c "$cost"
  say "$d decided-by-hawthorne (review in the morning). Continue, and commit decisions.md with the task."
}

cmd_spec() {
  local slug=${1:-} what=${2:-} line="" ev="" partial=false; [[ -n "$slug" && "$what" == "done" ]] || die "usage: hawthorne spec <slug> done --verify-line <line> [--evidence <path>] [--partial]"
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
  grep -Eq 'VERIFY [a-z0-9]+: (PASS|FAIL)' <<<"$line" || die "--verify-line must be agent-verify's summary line, pasted"
  # The change report is rewritten for each spec, so each one is kept with the run.
  local keep="" level=null src="$MAIN/.agent/change-report.md"
  if [[ -f "$src" ]]; then
    keep=".agent/hawthorne/change-$RUN-$slug.md"; cp "$src" "$MAIN/$keep"
    level=$(sed -nE '1s/^# Change report: ([A-Z]+).*/\1/p' "$src" | jq -Rs 'sub("\\s+$"; "") | if . == "" then null else . end')
  fi
  st_update '.specs |= map(if .slug == $s then .finished = true | .verify_line = $l | .evidence = (if $e == "" then null else $e end) | .level = $v | .change_report = (if $k == "" then null else $k end) | .partial = $p else . end) | note("\($s) wrapped up: \($l)")' \
    --arg s "$slug" --arg l "$line" --arg e "$ev" --argjson v "$level" --arg k "$keep" --argjson p "$partial"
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
