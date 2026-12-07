# shellcheck shell=bash
# shellcheck disable=SC2154,SC2016  # MAIN, SPECS_DIR, ... come from store.sh; single quotes hold jq and markdown
# The decision log. Each spec has <spec>/decisions.md; "repo" is the cross-cutting <specs dir>/decisions.md.
# Agents add entries here rather than writing the file: the planner, reviewer and verifier have Write but no
# Edit, so a direct write could replace the whole log, and only this assigns ids safely.

# R12: one path for every reader and writer of the repo log: REPO_DECISIONS_FILE when it is relative with no .. component,
# else <specs dir>/decisions.md (unset, empty and invalid values all fall back).
dec_repo_rel() {
  local v; ka_val v REPO_DECISIONS_FILE || v=""
  if [[ -n "$v" ]] && kc_relpath_ok "$v"; then printf '%s\n' "$v"; else printf '%s\n' "$SPECS_DIR/decisions.md"; fi
}
dec_rel() { if [[ "$1" == repo ]]; then dec_repo_rel; else echo "$SPECS_DIR/$1/decisions.md"; fi; }
dec_cat() {
  if [[ "$1" == repo ]]; then local f; f="$MAIN/$(dec_rel repo)"; [[ -f "$f" ]] && cat "$f"; return 0; fi
  spec_cat "$1" decisions.md 2>/dev/null || true
}
# R3, D-2 A: a label R1 allows, or the legacy "<name, may hold spaces>, <anything without )>" form. Group 1 is the whole label.
# The letters are spelled out: a range like A-Z widens under some locales (en_US.UTF-8 takes 'é'), and R1 means ASCII.
# The legacy name is anything before the first ', ' that holds no ( ) or ,: "O'Connor" and "José" read as names.
DEC_ALPHA='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
DEC_ANSWER_ERE="^\\*\\*Answer \\(([$DEC_ALPHA][${DEC_ALPHA}0-9._-]{0,31}|[^[:space:],()][^,()]*, [^)]*)\\):\\*\\*"
DEC_LABEL_ERE="^[$DEC_ALPHA][${DEC_ALPHA}0-9._-]{0,31}\$"
dec_user_label() { local l; l=$(ka_get USER_LABEL); [[ "$l" =~ $DEC_LABEL_ERE ]] || l=user; printf '%s\n' "$l"; }
dec_parse() {  # stdin: decisions.md → JSON array of entries (metadata only)
  awk 'function flush() { if (head != "") print head "\t" meta "\t" ans }
       /^### D-[0-9]+:/ { flush(); head = $0; gsub(/\t/, " ", head); meta = ""; ans = ""; next }
       head != "" && meta == "" && /^\*\*Status:\*\*/ { meta = $0; gsub(/\t/, " ", meta) }
       head != "" && ans == "" && /^\*\*Answer \(/ { ans = $0; gsub(/\t/, " ", ans) }
       END { flush() }' \
  | jq -Rn --arg ere "$DEC_ANSWER_ERE" --arg ul "$(dec_user_label)" '[inputs | split("\t") | .[0] as $h | (.[1] // "") as $m | (.[2] // "") as $a
      | ([$a | match($ere) | .captures[0].string] | .[0] // null | if . == null then null else sub(", .*$"; "") end) as $name
      | ($h | capture("^### D-(?<n>[0-9]+):\\s*(?<rest>.*)$")) as $c
      | {num: ($c.n | tonumber), id: "D-\($c.n)",
         question: ($c.rest | gsub("\\[(blocks|reversible):[^\\]]*\\]"; "") | gsub("\\[\\s*ask\\s*:[^\\]]*\\]"; ""; "i") | gsub("\\s+$"; "") | gsub("[[:cntrl:]]"; " ")),
         blocks: (($c.rest | capture("\\[blocks:\\s*(?<b>[^\\]]*)\\]").b // "") | [splits("[,/\\s]+")] | map(select(. != "" and . != "none" and . != "-"))),
         blocks_text: (($c.rest | capture("\\[blocks:\\s*(?<b>[^\\]]*)\\]").b // "") | [splits("[,;]")] | map(gsub("^\\s+|\\s+$"; "")) | map(select(. != "" and . != "none" and . != "-"))),
         reversible: (($c.rest | capture("\\[reversible:\\s*(?<r>[^\\]]*)\\]").r // "") | gsub("\\s"; "")),
         status: (($m | capture("^\\*\\*Status:\\*\\*\\s*(?<s>[a-z-]+)").s) // ""),
         raised: (($m | capture("\\*\\*Raised:\\*\\*\\s*(?<d>[0-9-]+)").d) // null),
         decided: ((($m | capture("\\*\\*(Decided|Deferred|Superseded):\\*\\*\\s*(?<d>[0-9-]+)").d)
                    // ($m | capture("^\\*\\*Status:\\*\\*\\s*decided\\s+(?<d>[0-9]{4}-[0-9]{2}-[0-9]{2})\\s+\\([A-Z]\\)").d)) // null)}
        + (if $name == null or $name == "user" or $name == $ul or ($name | ascii_downcase) == "hawthorne" then {} else {answered_by: $name} end)
        + ([$c.rest | match("\\[\\s*ask\\s*:\\s*(?<a>[^\\]]*)\\]"; "gi") | .captures[0].string | gsub("^\\s+|\\s+$"; "")
            | select(. != "" and . != "user" and . != $ul)] | if length == 0 then {} else {ask: .[0]} end)]'
}
dec_json() { dec_cat "$1" | dec_parse; }

# Never a bare question: an entry missing part of the format doesn't get in.
dec_lint() {  # dec_lint <file>; prints each problem
  local f=$1 head words
  head=$(grep -m1 -E '[^[:space:]]' "$f")
  grep -Eq '^### D-[^:]*:[[:space:]]*[^[:space:]]' <<<"$head" || echo "the first line must be '### D-<n>: <the decision, as a question>  [blocks: …]  [reversible: …]'"
  grep -Eq '\[blocks:[^]]*[^][:space:]+[^]]*\]' <<<"$head" || echo "the heading needs [blocks: <task ids / phase>]"
  grep -Eq '\[reversible:[[:space:]]*(yes|costly|no)[[:space:]]*\]' <<<"$head" || echo "the heading needs [reversible: yes/costly/no]"
  (( $(grep -cE '^### D-' "$f") == 1 )) || echo "one decision per file: found more than one '### D-' heading"
  grep -Eq '^\*\*Why it matters now:\*\*[[:space:]]*[^[:space:]]' "$f" || echo "missing **Why it matters now:**"
  grep -Eq '^\*\*Context:\*\*' "$f" || echo "missing **Context:**"
  grep -Eq '^\*\*Options:\*\*' "$f" || echo "missing **Options:**"
  (( $(grep -cE '^[[:space:]]*\(?[A-Z]\.[[:space:]]+[^[:space:]]' "$f") >= 2 )) || echo "needs at least two options, as 'A. <option> — effect, cost, risk'"
  grep -Eq '^\*\*Recommendation:\*\*[[:space:]]*[^[:space:]]' "$f" || echo "missing **Recommendation:**"
  LC_ALL=C grep -Eiq '(^|[[:space:]*(>[])_?Confidence[*]*:[*]*[[:space:]]*(high|medium|low)' "$f" || echo "the recommendation needs 'Confidence: high/medium/low'"
  grep -Eq 'What would change it:[[:space:]]*[^[:space:]]' "$f" || echo "the recommendation needs 'What would change it:'"
  grep -Eq 'If it turns out wrong:[[:space:]]*[^[:space:]]' "$f" || echo "the recommendation needs 'If it turns out wrong:'"
  grep -Eq '^\*\*Timeline impact:\*\*[[:space:]]*[^[:space:]]' "$f" || echo "missing **Timeline impact:**"
  grep -Eq '<(option|reason|the decision|the fact|task ids)[^>]*>' "$f" && echo "still has template placeholders such as <option>"
  grep -Eq '^\*\*Status:\*\*' "$f" && echo "leave out **Status:**; kit-status adds it"
  words=$(wc -w < "$f")
  (( words <= 260 )) || say_err "note: this brief is $words words; aim for about 200"
}
# The live copy may be on ship/<slug>; writing to an older copy here would fork the log.
dec_write_guard() {
  [[ "$1" == repo ]] && return 0
  ship_elsewhere "$1" || return 0  # never true in a workspace, where the log is a plain file at its root
  die "$PREFIX$1 has the live decisions.md, and this checkout is on $(current_branch). Switch first: git switch $PREFIX$1"
}
refresh_decision_links() {
  local slug=$1 ids; [[ "$slug" == repo ]] && return 0
  store_exists "$slug" || return 0
  ids=$(dec_json "$slug" | jq -c 'map(select(.status == "open") | .id)')
  store_update "$slug" decisions '.links.decisions_open = $ids' --argjson ids "$ids"
}
normalize_q() { tr '[:upper:]' '[:lower:]' <<<"$1" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//'; }

cmd_dec_add() {
  local log=${1:-} file="" by="" sup=""; [[ -n "$log" ]] || die "usage: kit-status decision add <log> --file <brief.md> [--by <agent>] [--supersedes D-<n>]"
  shift
  while (( $# )); do
    case "$1" in
      --file) file=${2:-}; shift 2 || die "--file needs a path" ;;
      --by) by=${2:-}; shift 2 || die "--by needs a value" ;;
      --supersedes) sup=${2:-}; shift 2 || die "--supersedes needs a D-id" ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ "$log" == repo ]] || check_slug "$log"
  [[ -n "$file" && -f "$file" ]] || die "kit-status decision add needs --file <brief.md> (write the brief with the Write tool: the shell guard scans command lines)"
  local problems l; problems=$(dec_lint "$file")
  [[ -z "$problems" ]] || { printf 'kit-status: this brief is not complete, so it was not added:\n' >&2; while IFS= read -r l; do printf '  - %s\n' "$l" >&2; done <<<"$problems"; exit 2; }
  require_writable; dec_write_guard "$log"
  local path entries n q dup; path="$MAIN/$(dec_rel "$log")"
  entries=$(dec_json "$log")
  n=$(jq -r '(map(.num) | max // 0) + 1' <<<"$entries")
  q=$(sed -nE '/^### D-[^:]*:/{s/^### D-[^:]*:[[:space:]]*//; s/\[(blocks|reversible|ask):[^]]*\]//g; s/\[[[:space:]]*[Aa][Ss][Kk][[:space:]]*:[^]]*\]//g; p; q;}' "$file")
  local qn cand id st; qn=$(normalize_q "$q")
  while IFS=$'\t' read -r id st cand; do
    [[ -n "$id" && "$id" != "$sup" && "$st" != superseded ]] || continue
    [[ "$(normalize_q "$cand")" != "$qn" ]] && continue
    dup="$id ($st)"; break
  done < <(jq -r '.[] | [.id, .status, .question] | @tsv' <<<"$entries")
  [[ -z "${dup:-}" ]] || die "this was already asked: $dup in $(dec_rel "$log"). Decided questions stay decided; if new facts contradict the answer, add it again with --supersedes and say what changed."
  if [[ -n "$sup" ]]; then
    jq -e --arg s "$sup" 'map(.id) | index($s) != null' <<<"$entries" >/dev/null || die "--supersedes: no $sup in $(dec_rel "$log")"
  fi
  mkdir -p "$(dirname "$path")"
  if [[ ! -s "$path" ]]; then
    printf '# Decisions — %s\n\nEvery question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide %s`.\n' "$log" "$log" > "$path"
  fi
  local tmp="$CTX/add.md"
  {
    cat "$path"; echo
    awk -v n="$n" -v st="**Status:** open · **Raised:** $(today)${by:+ by $by}${sup:+ · **Supersedes:** $sup}" '
      !done && /^### D-[^:]*:/ { sub(/^### D-[^:]*:/, "### D-" n ":"); print; print st; done = 1; next }
      done { sub(/\r$/, ""); print }' "$file"
  } > "$tmp"
  cp "$tmp" "$path" || die "can't write $path"
  [[ -n "$sup" ]] && dec_set_status "$path" "$sup" superseded "**Superseded:** $(today) by D-$n" ""
  refresh_decision_links "$log"
  echo "D-$n added to $(dec_rel "$log")${sup:+ (supersedes $sup)}. The user answers with /decide $log"
}

# Rewrites one entry's status line, optionally adding an answer block right below it.
dec_set_status() {  # dec_set_status <path> <D-id> <status> <extra meta> <answer block>
  local path=$1 id=$2 tmp="$CTX/status.md" before after
  before=$(grep -cE '^### D-[0-9]+:' "$path")
  ST="$3" EXTRA="$4" BLOCK="$5" awk -v h="### $id:" '
    index($0, h) == 1 { inside = 1; fix = 0; print; next }
    /^### D-[0-9]+:/ { inside = 0; fix = 0 }
    inside && /^\*\*Status:\*\*/ {
      line = $0; sub(/^\*\*Status:\*\* *[a-z-]+/, "**Status:** " ENVIRON["ST"], line)
      extra = ENVIRON["EXTRA"]
      # Confirming a Hawthorne answer: the status line already has **Decided:**, so its date is replaced, not added to,
      # the user answer goes above Hawthorne answer, and Hawthorne **Unblocked:** goes (the new block has the one).
      if (extra ~ /^\*\*Decided:\*\*/ && line ~ /\*\*Decided:\*\* *[0-9-]+/) {
        sub(/\*\*Decided:\*\* *[0-9-]+/, extra, line); extra = ""; fix = 1
      }
      print line (extra != "" ? " · " extra : "")
      if (ENVIRON["BLOCK"] != "") print ENVIRON["BLOCK"]
      inside = 0; next
    }
    fix && /^\*\*Unblocked:\*\*/ { fix = 0; next }
    fix && !/^\*\*Answer \(Hawthorne/ && !/^  / { fix = 0 }
    { print }' "$path" > "$tmp"
  after=$(grep -cE '^### D-[0-9]+:' "$tmp")
  [[ "$before" == "$after" ]] || die "refusing to rewrite $path: the entry count changed (kit bug). Nothing was written."
  cp "$tmp" "$path" || die "can't write $path"
}

cmd_dec_answer() {
  local log=${1:-} id=${2:-} status="" answer="" afile="" at; at=$(today)
  [[ -n "$log" && -n "$id" ]] || die "usage: kit-status decision answer <log> D-<n> --status decided|deferred-with-default|superseded|decided-by-hawthorne (--answer-file <f> | --answer <text>)"
  shift 2
  while (( $# )); do
    case "$1" in
      --status) status=${2:-}; shift 2 || die "--status needs a value" ;;
      --answer) answer=${2:-}; shift 2 || die "--answer needs text" ;;
      --answer-file) afile=${2:-}; shift 2 || die "--answer-file needs a path" ;;
      --at) at=$(at_ts "${2:-}") || exit 2; at=${at:0:10}; shift 2 ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ "$log" == repo ]] || check_slug "$log"
  [[ "$id" =~ ^D-[0-9]+$ ]] || die "'$id' isn't a decision id (D-<n>)"
  case "$status" in decided|deferred-with-default|superseded|decided-by-hawthorne) ;; *) die "--status must be decided, deferred-with-default, superseded or decided-by-hawthorne" ;; esac
  answer=$(read_text "$answer" "$afile") || exit 2; [[ -n "${answer//[[:space:]]/}" ]] || die "an answer is required: the user's words, or the default that applies"
  require_writable; dec_write_guard "$log"
  local path entries cur; path="$MAIN/$(dec_rel "$log")"
  [[ -f "$path" ]] || die "no $(dec_rel "$log") in this checkout"
  entries=$(dec_json "$log") || die "can't read $(dec_rel "$log")"
  cur=$(jq -r --arg id "$id" 'map(select(.id == $id))[0].status // "missing"' <<<"$entries") || die "can't read the statuses in $(dec_rel "$log")"
  case "$cur" in
    missing) die "no $id in $(dec_rel "$log")" ;;
    decided|superseded) die "$id is already $cur. Decided questions stay decided; if new facts contradict it, raise a new entry with --supersedes $id and say what changed." ;;
    decided-by-hawthorne) [[ "$status" != decided-by-hawthorne ]] || die "$id was already decided by Hawthorne. It's the user's to confirm or change now." ;;
  esac
  # Continuation lines are indented, so an answer can't fake an entry heading or status line.
  local block label meta="**Decided:** $at" unblocked
  label="Answer ($(dec_user_label))"
  [[ "$status" == deferred-with-default ]] && { label="Deferred (user)"; meta="**Deferred:** $at"; }
  [[ "$status" == superseded ]] && { label="Superseded (user)"; meta="**Superseded:** $at"; }
  # An overnight run's answer, inside the rules the user set. It stays visibly not theirs until the user confirms or changes it.
  [[ "$status" == decided-by-hawthorne ]] && label="Answer (Hawthorne, review in the morning)"
  block="**$label:** $(printf '%s\n' "$answer" | sed '1!s/^/  /')"
  # What this unblocked: every item it named (as written) that no other open decision still holds. An item is held when
  # any of its words is in another open decision's tokens. Tasks are matched as in 0.3.0, on the answered decision's
  # tokens that no other open decision holds.
  # The log is jq's stdin and never goes on its command line: one argument is capped at 128 KiB, which a long log passes.
  # A jq that fails stops the command before anything is written; an empty result must never read as "nothing else".
  local others tasks res; others=$(jq -c --arg id "$id" 'map(select(.status == "open" and .id != $id))' <<<"$entries") || die "can't list the other open decisions in $(dec_rel "$log")"
  tasks=$(if [[ "$log" != repo ]] && store_exists "$log"; then store_load "$log" | jq -c .tasks; else echo '[]'; fi) || die "can't read the tasks of $log"
  res=$(jq -c --arg id "$id" --argjson o "$others" '
    . as $all | ($all | map(select(.id == $id))[0].blocks_text // [])
    | map({item: ., toks: ([splits("[,/\\s]+")] | map(select(. != "")))}
        | . as $i | . + {by: [$o[] | select(.blocks as $b | any($i.toks[]; . as $t | $b | index($t) != null)) | .id]})
    | {free: map(select(.by | length == 0)), held: map(select(.by | length > 0))}
    | {free: (.free | map(.item)), held: .held}
    | . + {tokens: ((($all | map(select(.id == $id))[0].blocks) // []) | map(select(. as $t | $o | all(.blocks | index($t) == null))))}' <<<"$entries") || die "can't work out what $id unblocked in $(dec_rel "$log")"
  [[ -n "$res" ]] || die "can't work out what $id unblocked in $(dec_rel "$log")"
  unblocked=$(jq -r '.free | join(", ")' <<<"$res") || die "can't read what $id unblocked"
  if [[ "$status" != superseded ]]; then block+=$'\n'"**Unblocked:** ${unblocked:-nothing else}"; fi
  dec_set_status "$path" "$id" "$status" "$meta" "$block"
  refresh_decision_links "$log"
  # A hand-blocked task whose reason names this decision, and no other, is released by its answer (R9). A reason with
  # no D-id, or with two, stays blocked until the lead clears it.
  local freed=""
  if [[ "$log" != repo && "$status" != superseded ]] && store_exists "$log"; then
    freed=$(store_load "$log" | jq -r --arg id "$id" '[.tasks[] | select(.status == "blocked"
      and (([(.reason // "") | scan("(?<![A-Za-z0-9-])D-[0-9]+(?![A-Za-z0-9])")] | unique) == [$id])) | .id] | join(", ")') || die "can't read the blocked tasks of $log"
    if [[ -n "$freed" ]]; then
      store_update "$log" decision '
        .tasks |= map(if .status == "blocked" and (([(.reason // "") | scan("(?<![A-Za-z0-9-])D-[0-9]+(?![A-Za-z0-9])")] | unique) == [$id])
          then .status = (if .started then "in_progress" else "pending" end) | .reason = null else . end)
        | reduce ($ids | split(", ")[]) as $t (.; hist({what: "task", id: $t, action: "unblock", decision: $id}))' \
        --arg id "$id" --arg ids "$freed" || die "couldn't unblock the tasks $id answered in $log"
      tasks=$(store_load "$log" | jq -c .tasks) || die "can't read the tasks of $log"
      echo "Unblocked by the answer: $freed"
    fi
  fi
  echo "$id $status (recorded in $(dec_rel "$log"))"
  jq -r --argjson tasks "$tasks" '
    . as $r | $r.tokens as $free
    | "Unblocked: " + (if ($r.free | length) > 0 then ($r.free | join(", ")) else "nothing yet" end),
      ($r.held | map("\(.item) (still waiting on \(.by | join(", ")))") | select(length > 0) | "Still waiting: " + join("; ")),
      ($tasks | map(select(.status == "blocked" and (.id as $t | $free | index($t)))) | select(length > 0)
        | "Marked blocked by hand, so still blocked until the lead clears them: " + (map("\(.id) (\(.reason))") | join("; ")))' <<<"$res"
  if [[ "$log" != repo ]] && store_exists "$log"; then
    view_json "$log" | jq -r '"Open decisions left: \(.open_decisions | length)", "Next: \(.next.owner) — \(.next.action)"'
  else
    jq -r --arg id "$id" '"Open decisions left: \(map(select(.status == "open" and .id != $id)) | length)"' <<<"$entries"
  fi
}

# Earliest-blocking first: spec work, then planning, tasks in DAG order, review, verify, hand-off, merge, deploy.
dec_sorted() {  # dec_sorted <log> → entries with spec and rank, sorted
  local log=$1 tasks='[]'
  [[ "$log" != repo ]] && store_exists "$log" && tasks=$(store_load "$log" | jq -c .tasks)
  dec_json "$log" | jq -L "$SLIB" --arg log "$log" --argjson tasks "$tasks" 'include "view"; ranked($tasks) | map(. + {spec: $log}) | sort_by(.rank, .num)'
}
cmd_dec_list() {
  local target=${1:-} open=0 review=0 json=0 s; [[ -n "$target" ]] || die "usage: kit-status decision list <log>|--all [--open] [--review] [--json]"
  shift
  while (( $# )); do
    case "$1" in
      --open) open=1; shift ;;
      --review) review=1; shift ;;
      --json) json=1; shift ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  local out="$CTX/list.json"; echo '[]' > "$out"
  if [[ "$target" == --all ]]; then
    for s in repo $(active_slugs) $(untracked_specs); do
      dec_sorted "$s" | jq -s '.[0] + .[1]' "$out" - > "$out.n" && mv "$out.n" "$out"
    done
    jq 'sort_by(.rank, .spec, .num)' "$out" > "$out.n" && mv "$out.n" "$out"
  else
    [[ "$target" == repo ]] || check_slug "$target"
    dec_sorted "$target" > "$out"
  fi
  (( open )) && { jq 'map(select(.status == "open"))' "$out" > "$out.n" && mv "$out.n" "$out"; }
  (( review )) && { jq 'map(select(.status == "decided-by-hawthorne"))' "$out" > "$out.n" && mv "$out.n" "$out"; }
  if (( json )); then cat "$out"; return 0; fi
  jq -r 'if length == 0 then "no decisions here" else .[] | "\(.spec) \(.id)  \(.status)  [blocks: \(.blocks | join(", "))]  [reversible: \(.reversible)]  \(.question)" end' "$out"
}
cmd_dec_show() {
  local log=${1:-} id=${2:-}; [[ -n "$log" && "$id" =~ ^D-[0-9]+$ ]] || die "usage: kit-status decision show <log> D-<n>"
  [[ "$log" == repo ]] || check_slug "$log"
  local out; out=$(dec_cat "$log" | awk -v h="### $id:" 'index($0, h) == 1 { on = 1; print; next } /^### D-[0-9]+:/ { on = 0 } on { print }')
  [[ -n "$out" ]] || die "no $id in $(dec_rel "$log")"
  printf '%s\n' "$out"
}
cmd_decision() {
  local sub=${1:-}; shift || true
  case "$sub" in
    add) cmd_dec_add "$@" ;;
    answer) cmd_dec_answer "$@" ;;
    list) cmd_dec_list "$@" ;;
    show) cmd_dec_show "$@" ;;
    *) die "usage: kit-status decision add|answer|list|show ..." ;;
  esac
}
