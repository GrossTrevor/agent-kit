#!/usr/bin/env bash
# agent-eval.sh — measure the kit's own text, and the agents that read it (core-0-10-0-measure).
#
#   tools/agent-eval.sh list                    the tasks: <id>, the agent it drives or "main session", what it checks
#   tools/agent-eval.sh size [--core <git ref>] bytes and estimated tokens (bytes / 4) of the text that ref's core loads in
#                                               every session, rendered for the web mock (default HEAD)
#   tools/agent-eval.sh run --label <name> [--core <git ref>] [--tries <n>] [--task <id>]... [--jobs <n>]
#                           [--max-usd <n>] [--keep]
#                                               a sweep: each task <n> times (default 3) in real sessions on that ref's
#                                               text (default HEAD), <jobs> at once (default 3, at most 4). It spends
#                                               money, so only your own shell may start it. No try starts once --max-usd
#                                               (default 60) is reached, counting $4 for a session whose cost can't be
#                                               read (unread_usd). The same command runs what's missing; it refuses when
#                                               the commit, tasks, tries, graders (grade-lib.sh too), model or CLI differ.
#                                               A label at --max-usd starts no session: a complete one says so (its model
#                                               isn't checked), an incomplete one is refused until the limit is raised.
#   tools/agent-eval.sh compare <before> <after> --rule diet|briefs
#                                               two sweeps in .agent/eval/ side by side, then KEEP (exit 0) or DROP (exit 1)
#   tools/agent-eval.sh --help                  this text
#
# size and run need the core's own repo, for its history. Exit: 0 fine, 1 it couldn't be done (compare: DROP, run: the
# sweep is incomplete), 2 usage or a refusal.
set -uo pipefail
here=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd -P)
core=${here%/tools}
# shellcheck source-path=SCRIPTDIR source=eval/lib.sh
. "$here/eval/lib.sh"

die() { printf 'agent-eval: %s\n' "$2" >&2; exit "$1"; }
usage() { awk 'NR == 1 { next } !/^#/ { exit } { sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]}"; }

cmd_list() {
  (( $# == 0 )) || die 2 "list takes no arguments"
  local dirs d id row bad=0
  [[ -d "$here/eval/tasks" ]] || return 0
  dirs=$(find "$here/eval/tasks" -mindepth 1 -maxdepth 1 -type d | LC_ALL=C sort) || die 1 "can't read the tasks"
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    id=${d##*/}
    # A control character in checks would break the one-line, tab-separated row.
    if row=$(jq -er --arg id "$id" '
      if has("agent") and (.agent == null or (.agent | IN("planner", "test-writer", "implementer", "reviewer")))
        and (.checks | type == "string" and length > 0 and (test("[\\x00-\\x1f]") | not))
        and (.prompt | type == "string" and length > 0)
        and (.timeout_seconds | type == "number" and . >= 1 and . == floor)
        and (.allow | type == "array" and all(.[]; type == "string"))
      then "\($id)\t\(.agent // "main session")\t\(.checks)" else error("bad") end' "$d/task.json" 2>/dev/null)
    then printf '%s\n' "$row"
    else printf 'agent-eval: task %s: task.json is missing or not a valid task\n' "$id" >&2; bad=1; fi
  done <<<"$dirs"
  return "$bad"
}

cmd_size() {
  local ref=HEAD sha s f name b total=0 files rows=""
  while (( $# )); do
    case "$1" in
      --core) (( $# >= 2 )) || die 2 "--core needs a git ref"; ref=$2; shift 2 ;;
      *) die 2 "size: unknown argument: $1" ;;
    esac
  done
  s=$(mktemp -d) || die 1 "no temporary directory"
  # shellcheck disable=SC2064  # the path is fixed now
  trap "rm -rf -- $(printf '%q' "$s")" EXIT
  sha=$(ae_text "$core" "$ref" "$s") || exit
  files=$(cd "$s/text" && find . -type f | sed 's|^\./||' | LC_ALL=C sort) || die 1 "no core text in $ref"
  while IFS= read -r name; do
    f="$s/text/$name"
    if [[ "$name" != rules/* ]]; then
      # Only the description of an agent or a skill is loaded before it's used.
      awk '/^---$/ { if (++d == 2) exit } /^description:/' "$f" > "$s/line" || die 1 "can't read $name"
      f="$s/line"
      [[ -s "$f" ]] || die 1 "$name has no description at $ref"
    fi
    b=$(wc -c < "$f") || die 1 "can't read $name"
    total=$((total + b))
    rows+=$(printf '%-32s %8d %8d' "$name" "$b" "$((b / 4))")$'\n'
  done <<<"$files"
  printf 'core %s: bytes, and estimated tokens (bytes / 4)\n%s%-32s %8d %8d\n' "$sha" "$rows" total "$total" "$((total / 4))"
}

cmd_compare() {
  local rule="" l r why LC_ALL=C
  local -a labels=()
  while (( $# )); do
    case "$1" in
      --rule) (( $# >= 2 )) || die 2 "--rule needs diet or briefs"; rule=$2; shift 2 ;;
      -*) die 2 "compare: unknown argument (see --help)" ;;
      *) labels+=("$1"); shift ;;
    esac
  done
  (( ${#labels[@]} == 2 )) || die 2 "compare needs two labels, before and after"
  [[ "$rule" == diet || "$rule" == briefs ]] || die 2 "--rule needs diet or briefs"
  # A bad label isn't echoed: a refusal must never hold a verdict word, whatever was typed.
  for l in "${labels[@]}"; do
    [[ "$l" =~ ^[a-z0-9][a-z0-9.-]{0,63}$ ]] || die 2 "not a label: [a-z0-9][a-z0-9.-]{0,63}"
    [[ -f "$core/.agent/eval/$l.json" && -r "$core/.agent/eval/$l.json" ]] || die 2 "no results for $l in .agent/eval"
  done
  r=$(jq -n --rawfile b "$core/.agent/eval/${labels[0]}.json" --rawfile a "$core/.agent/eval/${labels[1]}.json" \
    --arg bl "${labels[0]}" --arg al "${labels[1]}" --arg rule "$rule" -f "$here/eval/compare.jq" 2>/dev/null) \
    || die 2 "can't read the results"
  why=$(jq -r '.error // empty' <<<"$r") || die 2 "can't read the results"
  [[ -z "$why" ]] || die 2 "no verdict: $why"
  jq -r '.lines[]' <<<"$r" || die 2 "can't read the results"
  jq -e '.drop | not' <<<"$r" >/dev/null
}

# ---- run: the sweep. A session's state is in _ae_live[<pid of its group>] = "<n> <task> <try> <started> <limit>"; what
# it printed is in the private directory $_ae_s/p, under <n>. Session 0 is the isolation check.

_ae_budget=4
_ae_again="finished tries are kept, and the same command runs the rest"
_ae_question="List, one a line, every heading that starts with '## ' in the instruction files you were given for this session (CLAUDE.md, and any other rules or memory). Copy each one exactly. Read no file and run nothing: answer from what you already have."
# Sums stay within compare's bound, or one absurd cost would make the file unreadable.
# shellcheck disable=SC2016  # jq's variables
_ae_spend='def up($n): [. + $n, 1e12] | min; .spent_usd |= up($r[0].usd) | .unread_usd |= up($r[0].unread)'

# _ae_rewrite <file> <jq arguments...>: through a temporary file, so an interrupt never leaves half a result.
_ae_rewrite() {
  local file=$1; shift
  jq "$@" "$file" > "$_ae_E/.$_ae_label.tmp" && mv "$_ae_E/.$_ae_label.tmp" "$file"
}

# The label's file is always rebuilt from the sweep's own fields and the records.
_ae_merge() {
  local files
  files=$(find "$_ae_L" -name '*.json' -type f) || return 1
  { [[ -z $files ]] || xargs -d '\n' cat <<<"$files"; } | jq -s --slurpfile m "$_ae_s/p/meta" \
    '$m[0] + {records: sort_by(.task, .try)} | .models = ([.init_model, .records[].models[]] | unique)' \
    > "$_ae_E/.$_ae_label.tmp" && mv "$_ae_E/.$_ae_label.tmp" "$_ae_L.json"
}

# _ae_forfeit <n>: n sessions were cut off with no cost to read.
_ae_forfeit() {
  # shellcheck disable=SC2016  # jq's variables
  local add='.unread_usd |= ([. + $n * $b, 1e12] | min)'
  if [[ -f "$_ae_s/p/meta" ]]; then
    _ae_rewrite "$_ae_s/p/meta" --argjson n "$1" --argjson b "$_ae_budget" "$add" && _ae_merge
  elif [[ -f "$_ae_L.json" ]]; then
    _ae_rewrite "$_ae_L.json" --argjson n "$1" --argjson b "$_ae_budget" "$add"
  else
    echo "agent-eval: the isolation check was cut off: up to \$$(($1 * _ae_budget)) spent, in no result file" >&2
  fi
}

# No way out of a sweep leaves a session running, and a second signal mustn't cut this short.
_ae_on_exit() {
  trap '' INT TERM HUP PIPE
  local on
  local -a kids=()
  on=$(jobs -pr; printf '%s\n' "${!_ae_live[@]}")
  on=$(grep . <<<"$on" | sort -u)
  if [[ -n $on ]]; then
    mapfile -t kids <<<"$on"
    _ae_forfeit "${#kids[@]}" || echo "agent-eval: couldn't record what the running sessions spent" >&2
    ae_stop "${kids[@]}"
    wait
  fi
  rm -f -- "$_ae_E/.$_ae_label.tmp" "$_ae_L/.tmp"
  if (( _ae_keep )); then echo "kept the scratch repos and the streams in $_ae_s"; else _ae_clean "$_ae_s"; fi
}

_ae_signal() {
  trap '' INT TERM HUP PIPE
  echo "agent-eval: interrupted: $_ae_again" >&2
  exit "$1"
}

_ae_run_args() {
  local LC_ALL=C
  while (( $# )); do
    case "$1" in --label|--core|--tries|--task|--jobs|--max-usd) (( $# >= 2 )) || die 2 "$1 needs a value" ;; esac
    case "$1" in
      --label) _ae_label=$2; shift 2 ;;
      --core) _ae_ref=$2; shift 2 ;;
      --tries) _ae_tries=$2; shift 2 ;;
      --task) _ae_want+=("$2"); shift 2 ;;
      --jobs) _ae_jobs=$2; shift 2 ;;
      --max-usd) _ae_max=$2; shift 2 ;;
      --keep) _ae_keep=1; shift ;;
      *) die 2 "run: unknown argument (see --help)" ;;
    esac
  done
  [[ "$_ae_label" =~ ^[a-z0-9][a-z0-9.-]{0,63}$ ]] || die 2 "--label needs [a-z0-9][a-z0-9.-]{0,63}"
  [[ "$_ae_tries" =~ ^[1-9][0-9]?$ ]] || die 2 "--tries needs 1 to 99"
  [[ "$_ae_jobs" =~ ^[1-4]$ ]] || die 2 "--jobs needs 1 to 4"
  [[ "$_ae_max" =~ ^(0|[1-9][0-9]{0,4})(\.[0-9]{1,6})?$ && "$_ae_max" =~ [1-9] ]] || die 2 "--max-usd needs an amount in dollars, more than 0"
}

_ae_run_tasks() {
  local all t
  all=$("$here/agent-eval.sh" list) || die 1 "the tasks aren't valid"
  all=$(cut -f1 <<<"$all")
  if (( ${#_ae_want[@]} )); then
    for t in "${_ae_want[@]}"; do
      [[ -n "$t" && "$t" != *$'\n'* && $'\n'"$all"$'\n' == *$'\n'"$t"$'\n'* ]] || die 2 "--task: no such task (see list)"
    done
    all=$(printf '%s\n' "${_ae_want[@]}" | LC_ALL=C sort -u)
  fi
  [[ -n "$all" ]] || die 2 "there are no tasks"
  mapfile -t _ae_ids <<<"$all"
}

# Everything that can refuse without spending.
_ae_run_preflight() {
  local help missing
  { command -v setsid >/dev/null && command -v flock >/dev/null; } || die 2 "a sweep needs setsid and flock"
  [[ "$(git -C "$core" rev-parse --show-toplevel 2>/dev/null)" == "$core" ]] || die 2 "this needs the core's own repo, with its history"
  { [[ -n "$_ae_ref" && "$_ae_ref" != -* ]] && _ae_sha=$(git -C "$core" rev-parse --verify --quiet --end-of-options "$_ae_ref^{commit}"); } \
    || die 2 "--core: not a git ref to a commit"
  help=$(claude --help </dev/null 2>/dev/null) || die 2 "the CLI can't start"
  missing=$(ae_flags_missing "$help")
  [[ -z "$missing" ]] || die 2 "the CLI's help doesn't list: ${missing//$'\n'/ }"
  ae_bwrap_probe || die 2 "bwrap doesn't work here, and agent-written code is graded only inside it"
}

# A label that's there already must be this same sweep, and every record of it readable, before anything is spent.
_ae_run_resumable() {
  local bad files f ids
  ids=$(printf '%s\n' "${_ae_ids[@]}" | jq -R . | jq -sc .) || die 1 "can't read the tasks"
  jq -e 'def amount: type == "number" and . >= 0 and . <= 1e12;
    type == "object" and .schema == 1 and (.spent_usd | amount) and (.unread_usd | amount) and (.records | type == "array")
    and (.cli_version | type == "string") and (.init_model | type == "string")' "$_ae_L.json" >/dev/null 2>&1 \
    || die 2 "can't read $_ae_L.json: move it and $_ae_L/ away, or use another label"
  bad=$(jq -r --arg c "$_ae_sha" --argjson t "$ids" --argjson n "$_ae_tries" --arg s "$_ae_sum" '
    (if .core_commit != $c then "the core commit" else empty end), (if .tasks != $t then "the tasks" else empty end),
    (if .tries != $n then "the number of tries" else empty end),
    (if .tasks_sum != $s then "the checksum of the tasks" else empty end)' "$_ae_L.json" 2>/dev/null) || die 2 "can't read $_ae_L.json"
  [[ -z "$bad" ]] || die 2 "$_ae_label exists with a different value for ${bad//$'\n'/, }"
  files=$(find "$_ae_L" -name '*.json' -type f) || die 2 "can't read $_ae_L"
  while IFS= read -r f; do
    [[ -n $f ]] || continue
    { jq -e --argjson t "$ids" --argjson n "$_ae_tries" '(.task | IN($t[])) and (.try | type == "number" and . >= 1 and . <= $n and . == floor)
      and (.state | IN("passed", "failed", "not-run")) and (.models | type == "array" and all(.[]; type == "string"))
      and ([.usd, .seconds, .start_tokens, .peak_tokens, .tool_result_tokens] | all(type == "number" and . >= 0 and . <= 1e12))' \
      "$f" >/dev/null 2>&1 && [[ "$(jq -r '"\(.task).\(.try).json"' "$f")" == "${f##*/}" ]]; } \
      || die 2 "can't read the record $f: delete it to run that try again"
  done <<<"$files"
}

# The lock is held on the label's directory until this process ends; sessions don't inherit it.
_ae_run_label() {
  local found sums
  { sums=$(cd "$here/eval/tasks" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum && sha256sum < ../grade-lib.sh) \
    && _ae_sum=$(sha256sum <<<"$sums"); } || die 1 "can't read the tasks"
  _ae_sum=${_ae_sum%% *}
  _ae_harness=$(git -C "$core" rev-parse HEAD) || die 1 "can't read this checkout's commit"
  _ae_E="$core/.agent/eval" _ae_L="$core/.agent/eval/$_ae_label"
  mkdir -p "$_ae_L" || die 1 "can't write $_ae_L"
  exec {_ae_lock}<"$_ae_L" || die 1 "can't open $_ae_L"
  flock -n "$_ae_lock" || die 2 "another run holds $_ae_label"
  found=$(find "$_ae_L" -mindepth 1 -print -quit) || die 1 "can't read $_ae_L"
  [[ ! -e "$_ae_L.json" && -z "$found" ]] || _ae_run_resumable
}

# The scratch directory and the ref's text. Names under it are neutral: an agent sees its own path and what's beside it.
_ae_run_prepare() {
  local size
  { _ae_s=$(mktemp -d) && _ae_s=$(cd "$_ae_s" && pwd -P); } || die 1 "no temporary directory"
  trap _ae_on_exit EXIT
  trap '_ae_signal 129' HUP
  trap '_ae_signal 130' INT
  trap '_ae_signal 141' PIPE
  trap '_ae_signal 143' TERM
  mkdir -p "$_ae_s/p" "$_ae_s/w" "$_ae_s/bin" "$_ae_s/k" || die 1 "can't write"
  ae_text "$core" "$_ae_sha" "$_ae_s/k" >/dev/null || exit
  # The ref's core stays readable to the agents, and it holds the tasks, their graders and the answers.
  ae_strip "$_ae_s/k/core" || die 2 "can't strip the tasks from that ref's core, so nothing starts"
  ae_mock_verify "$_ae_s/bin/mock-verify" || die 1 "can't write mock-verify"
  { size=$("$here/agent-eval.sh" size --core "$_ae_sha") && _ae_bytes=$(awk '$1 == "total" { print $2 }' <<<"$size") \
    && [[ "$_ae_bytes" =~ ^[0-9]+$ ]]; } || die 1 "can't measure the text"
}

# _ae_launch <n> <task> <try> <seconds> <repo> <agent or ""> <prompt>: sets _ae_pid and enters it in _ae_live.
_ae_launch() {
  local cli ref="$_ae_s/k/core"
  local -a a=(-p "$7" --output-format stream-json --verbose --setting-sources project --strict-mcp-config --no-session-persistence
    --permission-prompts none --permission-mode acceptEdits --settings "$_ae_s/p/$1.settings" --max-budget-usd "$_ae_budget")
  [[ -z "$6" ]] || a+=(--agent "$6")
  cli=$(type -P claude) || die 1 "the CLI is gone"
  # setsid: its own process group, so an interrupt reaches what the session started, and only that.
  # shellcheck disable=SC2030,SC2031  # for the child alone
  ( cd "$5" && unset OLDPWD && export PATH="$ref/bin:$_ae_s/bin:$PATH" KIT_ADAPTER="$ref/tests/mocks/web/kit/adapter.conf" \
    && exec {_ae_lock}<&- \
    && exec setsid timeout -k 5 "$4" "$cli" "${a[@]}" </dev/null >"$_ae_s/p/$1.stream" 2>"$_ae_s/p/$1.err" ) &
  _ae_pid=$!
  _ae_live[$_ae_pid]="$1 $2 $3 $SECONDS $4"
}

# _ae_reap <pid> <status>: ends what's left of a session's group and reads its stream into p/<n>.json. Sets _ae_n,
# _ae_id, _ae_try and _ae_secs. The entry stays in _ae_live until its spend is recorded.
_ae_reap() {
  local start lim timed=false quick=false
  read -r _ae_n _ae_id _ae_try start lim <<<"${_ae_live[$1]}"
  _ae_secs=$((SECONDS - start))
  ae_stop "$1"
  # 137 is also what a kill from outside gives, so only one at the limit is the agent's doing.
  if (( ($2 == 124 || $2 == 137) && _ae_secs >= lim )); then timed=true; fi
  if (( $2 < 128 && $2 != 124 && _ae_secs < 30 )); then quick=true; fi
  jq -nR --arg root "$_ae_s/w/$_ae_n" --argjson timed "$timed" --argjson quick "$quick" --argjson budget "$_ae_budget" \
    -f "$here/eval/run.jq" "$_ae_s/p/$_ae_n.stream" > "$_ae_s/p/$_ae_n.json" 2>/dev/null || die 1 "can't read a session's stream"
}

# A new label has no file to hold what the check spent, so it's said.
_ae_refuse() {
  [[ -f "$_ae_L.json" ]] || jq -r '"agent-eval: the isolation check spent $\(.usd), and up to $\(.unread) more that could not be read; no result file holds it"' \
    "$_ae_s/p/0.json" >&2
  die 2 "$1"
}

# R13, and where the model and CLI version of this run come from (R17).
_ae_run_check() {
  local r="$_ae_s/w/0" p="$_ae_s/p" marker rc=0 init why bad class
  marker="Marker $(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')"
  { mkdir -p "$r" && printf '## %s\n\nNothing else to know.\n' "$marker" > "$r/CLAUDE.md" \
    && ae_scratch "$r" "$_ae_s/k/text" "" && ae_settings "$p/0.settings" "$p" '[]'; } || die 1 "can't build a scratch repo"
  _ae_launch 0 check 0 300 "$r" "" "$_ae_question"
  wait "$_ae_pid" || rc=$?
  _ae_reap "$_ae_pid" "$rc"
  if [[ -f "$_ae_L.json" ]]; then _ae_rewrite "$_ae_L.json" --slurpfile r "$p/0.json" "$_ae_spend" || die 1 "can't write $_ae_L.json"; fi
  unset "_ae_live[$_ae_pid]"
  { class=$(jq -r .class "$p/0.json") && init=$(jq -c .init "$p/0.json") && jq -r .final "$p/0.json" > "$p/0.final"; } \
    || die 1 "can't read the isolation check"
  [[ "$class" == grade ]] || _ae_refuse "the isolation check didn't finish, so nothing else starts"
  why=$(ae_isolated "$init" "$p/0.final" "$_ae_s/k/text" "$marker") || _ae_refuse "can't judge the isolation check"
  [[ -z "$why" ]] || _ae_refuse "not isolated, so nothing else starts: ${why//$'\n'/; }"
  { _ae_version=$(jq -r .claude_code_version <<<"$init") && _ae_model=$(jq -r .model <<<"$init"); } || die 1 "can't read the isolation check"
  [[ -f "$_ae_L.json" ]] || return 0
  bad=$(jq -r --arg v "$_ae_version" --arg m "$_ae_model" '
    (if .cli_version != $v then "the CLI version (\(.cli_version[:41] | gsub("[^A-Za-z0-9.+-]"; "?")), now \($v))" else empty end),
    (if .init_model != $m then "the model" else empty end)' "$_ae_L.json") || die 2 "can't read $_ae_L.json"
  [[ -z "$bad" ]] || die 2 "$_ae_label exists with a different value for ${bad//$'\n'/, }"
}

# The label's own fields; from here on p/meta holds the spend and _ae_merge writes the file.
_ae_run_meta() {
  local old=/dev/null ids
  [[ ! -f "$_ae_L.json" ]] || old="$_ae_L.json"
  ids=$(printf '%s\n' "${_ae_ids[@]}" | jq -R . | jq -sc .) || die 1 "can't read the tasks"
  { jq -n --arg l "$_ae_label" --arg c "$_ae_sha" --arg h "$_ae_harness" --arg s "$_ae_sum" --arg v "$_ae_version" --arg m "$_ae_model" \
    --argjson b "$_ae_bytes" --argjson n "$_ae_tries" --argjson t "$ids" --slurpfile i "$_ae_s/p/0.json" --slurpfile old "$old" \
    '($old[0] // {spent_usd: $i[0].usd, unread_usd: $i[0].unread}) as $sum
    | {schema: 1, label: $l, core_commit: $c, harness_commit: $h, tasks_sum: $s, cli_version: $v, init_model: $m, text_bytes: $b,
       tries: $n, tasks: $t, spent_usd: $sum.spent_usd, unread_usd: $sum.unread_usd}' > "$_ae_s/p/meta.new" \
    && mv "$_ae_s/p/meta.new" "$_ae_s/p/meta" && _ae_merge; } || die 1 "can't write the results"
}

# _ae_start <n> <task> <try>: everything is built before the session, so a failure here leaves no try half counted.
_ae_start() {
  local r="$_ae_s/w/$1" p="$_ae_s/p" t="$here/eval/tasks/$2" allow lim prompt agent
  { allow=$(jq -c .allow "$t/task.json") && lim=$(jq -r .timeout_seconds "$t/task.json") && prompt=$(jq -r .prompt "$t/task.json") \
    && agent=$(jq -r '.agent // empty' "$t/task.json"); } || die 1 "can't read the task $2"
  { ae_scratch "$r" "$_ae_s/k/text" "$t" && ae_settings "$p/$1.settings" "$p" "$allow" && _ae_git "$r" rev-parse HEAD > "$p/$1.start"; } \
    || die 1 "can't build the scratch repo of $2"
  if [[ -n $agent ]]; then
    agent=$(KIT_ADAPTER="$_ae_s/k/core/tests/mocks/web/kit/adapter.conf" "$_ae_s/k/core/bin/kit-info" get "AGENT_$(tr 'a-z-' 'A-Z_' <<<"$agent")") \
      || die 1 "no name for the agent of $2"
  fi
  _ae_launch "$1" "$2" "$3" "$lim" "$r" "$agent" "$prompt"
}

# Sets _ae_pid and _ae_rc to the next session that ends.
_ae_wait() {
  _ae_pid="" _ae_rc=0
  wait -n -p _ae_pid "${!_ae_live[@]}" || _ae_rc=$?
  [[ -z "${_ae_pid:-}" ]] || return 0
  # bash can lose track of a child that ended between two waits; asking for it by pid still gives its status.
  for _ae_pid in "${!_ae_live[@]}"; do kill -0 "$_ae_pid" 2>/dev/null || break; done
  _ae_rc=0
  wait "$_ae_pid" || _ae_rc=$?
}

# Sets _ae_state and _ae_check from the grader, which never holds the lock.
_ae_judge() {
  local p="$_ae_s/p/$_ae_n" verdict
  { jq -r .final "$p.json" > "$p.final" \
    && jq --rawfile c "$p.start" '{start_commit: ($c | rtrimstr("\n")), agents, edited}' "$p.json" > "$p.facts"; } \
    || die 1 "can't prepare the grading of $_ae_id"
  if ! verdict=$(ae_grade "$here/eval/tasks/$_ae_id" "$_ae_s/w/$_ae_n" "$p.final" "$p.facts" "$_ae_s/k/core" 2>"$p.grade" {_ae_lock}<&-); then
    _ae_stopped="the grader of $_ae_id is broken"
  elif [[ $verdict == PASS ]]; then _ae_state=passed
  else _ae_state=failed _ae_check=${verdict#FAIL }
  fi
}

# _ae_finish <pid> <status>: counts what the try spent, then judges and records it.
_ae_finish() {
  local p="$_ae_s/p" class
  _ae_reap "$1" "$2"
  # Into the label's file before grading, so an interrupt then can't lose it.
  { _ae_rewrite "$p/meta" --slurpfile r "$p/$_ae_n.json" "$_ae_spend" && _ae_merge; } || die 1 "can't write the results"
  unset "_ae_live[$1]"
  _ae_state=not-run _ae_check=""
  # A session that never got as far as its init event says nothing about the sandbox, so it can't be graded either.
  class=$(jq -r 'if .init.sandbox_enabled != true and (.init != null or .class == "grade") then "open" else .class end' "$p/$_ae_n.json") || die 1 "can't read a session's stream"
  case $class in
    open) _ae_stopped="the sandbox wasn't on for $_ae_id" ;;
    grade) _ae_judge ;;
    over-budget|time-limit) _ae_state=failed _ae_check=$class ;;
    limit) _ae_stopped="a usage limit was reached, run the same command later" ;;
  esac
  { jq --arg t "$_ae_id" --argjson i "$_ae_try" --arg s "$_ae_state" --arg c "$_ae_check" --argjson sec "$_ae_secs" --arg m "$_ae_model" \
    '{task: $t, try: $i, state: $s, check: (if $c == "" then null else $c end), usd, seconds: $sec, start_tokens, peak_tokens,
      tool_result_tokens, models: (if .models == [] and $s != "not-run" then [$m] else .models end)}' "$p/$_ae_n.json" > "$_ae_L/.tmp" \
    && mv "$_ae_L/.tmp" "$_ae_L/$_ae_id.$_ae_try.json" && _ae_merge; } || die 1 "can't write a record"
  printf '%s %s: %s%s\n' "$_ae_id" "$_ae_try" "$_ae_state" "${_ae_check:+ ($_ae_check)}"
  (( _ae_keep )) || { _ae_clean "$_ae_s/w/$_ae_n"; rm -f "$p/$_ae_n".*; }
}

_ae_run_sweep() {
  local try id q=0
  local -a queue=()
  for (( try = 1; try <= _ae_tries; try++ )); do
    for id in "${_ae_ids[@]}"; do
      case "$(jq -r .state "$_ae_L/$id.$try.json" 2>/dev/null)" in passed|failed) ;; *) queue+=("$id $try") ;; esac
    done
  done
  while :; do
    while [[ -z $_ae_stopped ]] && (( ${#_ae_live[@]} < _ae_jobs && q < ${#queue[@]} )); do
      if ! jq -e --arg m "$_ae_max" '(.spent_usd + .unread_usd) * 1e6 | round < ($m | tonumber * 1e6 | round)' "$_ae_s/p/meta" >/dev/null; then
        _ae_stopped="the spend reached its limit, raise --max-usd to go on"; break
      fi
      read -r id try <<<"${queue[q]}"; q=$((q + 1))
      _ae_start "$q" "$id" "$try"
    done
    (( ${#_ae_live[@]} )) || break
    _ae_wait
    _ae_finish "$_ae_pid" "$_ae_rc"
  done
}

cmd_run() {
  [[ -z "${CLAUDECODE+x}${HAWTHORNE_RUN+x}${HAWTHORNE_APPROVED+x}" ]] \
    || die 2 "a sweep spends money: start it from your own shell, not inside a session or a run"
  (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 501 )) || die 2 "a sweep needs bash 5.1 or later"
  local vars v
  # An exported GIT_DIR would point the scratch repos' git at a real one; an identity would put the user's name in them.
  vars=$(git rev-parse --local-env-vars) || die 1 "git doesn't work"
  while IFS= read -r v; do unset "$v"; done <<<"$vars"
  unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
  _ae_label="" _ae_ref=HEAD _ae_tries=3 _ae_jobs=3 _ae_max=60 _ae_keep=0 _ae_stopped=""
  _ae_want=() _ae_ids=()
  declare -gA _ae_live=()
  _ae_run_args "$@"
  _ae_run_tasks
  _ae_run_preflight
  _ae_run_label
  if [[ -f "$_ae_L.json" ]] && jq -e --arg m "$_ae_max" '((.spent_usd + .unread_usd) * 1e6 | round) >= ($m | tonumber * 1e6 | round)' \
    "$_ae_L.json" >/dev/null; then
    # No try could start, so the isolation check would be paid for nothing (core-0-10-0-measure D-4 A).
    jq -e '(.records | length) == (.tasks | length) * .tries and all(.records[]; .state != "not-run")' "$_ae_L.json" >/dev/null \
      || die 2 "$_ae_label is incomplete, and its spend has reached the limit: raise --max-usd to go on"
    v=$(claude --version </dev/null 2>/dev/null) || die 2 "the CLI can't say its version"
    jq -e --arg v "${v%% *}" '.cli_version == $v' "$_ae_L.json" >/dev/null || die 2 "$_ae_label exists with a different value for the CLI version"
    echo "$_ae_label is complete: $_ae_L.json"; return 0
  fi
  _ae_run_prepare
  _ae_run_check
  _ae_run_meta
  _ae_run_sweep
  jq -r '"spent $\(.spent_usd) reported, and up to $\(.unread_usd) more that could not be read"' "$_ae_L.json"
  if jq -e '(.records | length) == (.tasks | length) * .tries and all(.records[]; .state != "not-run")' "$_ae_L.json" >/dev/null; then
    echo "$_ae_label is complete: $_ae_L.json"; return 0
  fi
  die 1 "$_ae_label is incomplete${_ae_stopped:+: $_ae_stopped}"
}

case "${1:-}" in
  list|size|run|compare) verb=$1; shift; "cmd_$verb" "$@" ;;
  --help|-h) usage ;;
  "") usage >&2; exit 2 ;;
  *) die 2 "unknown command: $1 (see --help)" ;;
esac
