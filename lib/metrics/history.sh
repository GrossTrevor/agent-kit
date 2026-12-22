# shellcheck shell=bash
# km_history <main checkout> [since]: reads run files, streams, Claude Code transcripts and METRICS_FILE, and prints one
# JSON document on stdout. Callers have lib/adapter.sh and lib/common.sh loaded; this file sources nothing.
#
# Every number is computed in jq. Bash only moves JSON, so no value from those files reaches arithmetic, a test
# operator, a subscript or eval. Reads are bounded: transcripts go through grep -F first (R6), so a huge line that
# isn't a cost-state record is never parsed. Nothing is written.

# Every checkout path whose transcript directory counts: the main checkout (or workspace root), each repo's worktrees
# and each path's pwd -P form. A failed `git worktree list` (a workspace root that isn't a repo) gives fewer paths.
_kmh_paths() {
  local main=$1 repos r p wl
  printf '%s\n' "$main"
  if kc_multi; then
    repos=$(kc_repos "$main") || repos=""
  else
    repos=$main
  fi
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    printf '%s\n' "$r"
    wl=$(git -C "$r" worktree list --porcelain 2>/dev/null) || wl=""
    printf '%s\n' "$wl" | sed -n 's/^worktree //p'
  done <<< "$repos"
}

# Encoded directory names (every character outside [A-Za-z0-9] becomes -), one a line, with duplicates removed.
_kmh_encoded() {
  local p all
  all=$(
    while IFS= read -r p; do
      [[ -n "$p" ]] || continue
      printf '%s\n' "$p"
      ( cd "$p" 2>/dev/null && pwd -P ) || true
    done <<< "$1"
  )
  printf '%s\n' "$all" | sed 's/[^A-Za-z0-9]/-/g' | sort -u
}

# One JSON record a line for the run files and streams under .agent/hawthorne.
_kmh_runs() {
  local hw=$1 f id s rec st
  [[ -d "$hw" ]] || return 0
  find "$hw" -maxdepth 1 -type f ! -type l -name 'run-*.json' -print0 | while IFS= read -r -d '' f; do
    id=${f##*/run-}
    id=${id%.json}
    printf '{"k":"file","src":"runs"}\n'
    # An empty file makes jq print nothing and succeed; that is as unreadable as one that isn't JSON.
    rec=$(jq -c --arg id "$id" '{k: "run", id: $id, v: .}' 2>/dev/null < "$f") && st=0 || st=1
    [[ -z "$rec" ]] || printf '%s\n' "$rec"
    if (( st != 0 )) || [[ -z "$rec" ]]; then
      jq -cn --arg id "$id" '{k: "run", id: $id, bad: true}'
    fi
    s="$hw/stream-$id.jsonl"
    if [[ -f "$s" && ! -L "$s" ]]; then
      printf '{"k":"file","src":"streams"}\n'
      # Every session id on any line (init, assistant, ...) is emitted, so a session killed before its result event is still
      # known to the run (R5). The ids only feed the de-duplication and are never printed.
      rec=$(jq -R -c --arg id "$id" 'fromjson? | select(type == "object")
        | ((select(.session_id | type == "string") | {k: "sid", v: .session_id}),
           (select(.type == "result" or .type == "rate_limit_event") | {k: "ev", id: $id, v: .}))' 2>/dev/null < "$s") && st=0 || st=1
      [[ -z "$rec" ]] || printf '%s\n' "$rec"
      # A stream that can't be read is one bad stream record.
      if (( st != 0 )); then printf '{"k":"sbad"}\n'; fi
    fi
  done
}

# The last cost-state record of each transcript directly inside the directories the encodings name.
_kmh_transcripts() {
  local troot=$1 encs=$2 e d f sel dirs grc
  [[ -d "$troot" ]] || return 0
  dirs=$(
    while IFS= read -r e; do
      [[ -n "$e" ]] || continue
      printf '%s\0' "$troot/$e"
      find "$troot" -mindepth 1 -maxdepth 1 -type d ! -type l -name "$e--claude-worktrees-*" -print0
    done <<< "$encs" | tr '\0' '\n'
  )
  # The names are directory entries under the transcript root; a newline in one splits it into names that don't exist.
  while IFS= read -r d; do
    [[ -d "$d" && ! -L "$d" ]] || continue
    find "$d" -maxdepth 1 -type f ! -type l -name '*.jsonl' -print0 | while IFS= read -r -d '' f; do
      sel=$(grep -F '"type":"cost-state"' "$f" 2>/dev/null) && grc=0 || grc=$?
      # grep exits 1 for no match (nothing to read) and 2 for a file it can't read, which counts as skipped.
      case "$grc" in
        0) ;;
        1) continue ;;
        *) printf '{"k":"file","src":"transcripts"}\n'; continue ;;
      esac
      printf '{"k":"file","src":"transcripts"}\n'
      printf '%s\n' "$sel" | jq -R -c 'fromjson? | select(type == "object" and .type == "cost-state")' 2>/dev/null \
        | tail -n 1 | jq -c '{k: "cs", v: .}' 2>/dev/null
    done
  done <<< "$(printf '%s\n' "$dirs" | sort -u)"
}

# METRICS_FILE's rows, split on commas in jq. A row is marked bad unless the header is kit-metrics' eleven fields and the
# row has as many; a file that can't be read gives one bad record.
_kmh_metrics() {
  local csv=$1 out
  [[ -f "$csv" ]] || return 0
  printf '{"k":"file","src":"metrics"}\n'
  out=$(jq -R -s -c 'split("\n") | map(sub("\r$"; "")) | map(select(length > 0)) | if length == 0 then empty else
    (.[0] | split(",")) as $h
    | ($h == ["date","spec","branch","commits","files","added","removed","change_level","review_findings_confirmed","review_minutes","escaped_defects"]) as $okh
    | if length < 2 then (if $okh then empty else {k: "m", bad: true} end)
      else .[1:][] | split(",") | if ($okh | not) or length != ($h | length) then {k: "m", bad: true} else {k: "m", v: .} end end end' \
    2>/dev/null < "$csv") || { printf '{"k":"m","bad":true}\n'; return 0; }
  [[ -z "$out" ]] || printf '%s\n' "$out"
}

km_history() {
  local main=$1 since=${2:-} troot csv paths encs recs
  troot=${KIT_METRICS_TRANSCRIPTS:-"$HOME/.claude/projects"}
  csv="$main/$(ka_get METRICS_FILE)"
  paths=$(_kmh_paths "$main")
  encs=$(_kmh_encoded "$paths")
  # Each reader's failure stays its own: the others' records are kept.
  recs=$(
    _kmh_runs "$main/.agent/hawthorne" || true
    _kmh_transcripts "$troot" "$encs" || true
    _kmh_metrics "$csv" || true
  )
  printf '%s\n' "$recs" | jq -s -c --arg since "$since" '
    def num($lo; $hi): type == "number" and (isnan | not) and (isinfinite | not) and . >= $lo and . <= $hi;
    def tok: num(0; 1e12);
    def usd: num(0; 1e6);
    def mid: if test("\\A[A-Za-z0-9._:-]{1,80}\\z") then . else "other" end;
    def zero: {input_tokens: 0, output_tokens: 0, cache_read_tokens: 0, cache_write_tokens: 0, usd: 0};
    def addm($a; $b): {input_tokens: ($a.input_tokens + $b.input_tokens), output_tokens: ($a.output_tokens + $b.output_tokens),
      cache_read_tokens: ($a.cache_read_tokens + $b.cache_read_tokens), cache_write_tokens: ($a.cache_write_tokens + $b.cache_write_tokens),
      usd: ($a.usd + $b.usd)};
    def mu: if (.modelUsage | type) != "object" then null else
      [.modelUsage | to_entries[] | .value as $v
        | if ($v | type) == "object" and ($v.inputTokens | tok) and ($v.outputTokens | tok) and ($v.cacheReadInputTokens | tok)
             and ($v.cacheCreationInputTokens | tok) and ($v.costUSD | usd)
          then [(.key | mid), {input_tokens: $v.inputTokens, output_tokens: $v.outputTokens, cache_read_tokens: $v.cacheReadInputTokens,
                 cache_write_tokens: $v.cacheCreationInputTokens, usd: $v.costUSD}]
          else null end] as $l
      | if any($l[]; . == null) then null else reduce $l[] as $x ({}; .[$x[0]] = addm(.[$x[0]] // zero; $x[1])) end end;
    def merge($ms): reduce ($ms[] | to_entries[]) as $x ({}; .[$x.key] = addm(.[$x.key] // zero; $x.value));
    def day: type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}");
    def keep($d): $since == "" or $d >= $since;
    def okrun: type == "object" and (.tasks | type) == "array" and (.spent_usd | usd) and (.used_seconds | num(0; 1e9))
      and (.created | day) and all(.tasks[]; type == "object" and (.attempts | num(0; 1e6)));
    def mins: if .status == "done" and (.started | type) == "string" and (.finished | type) == "string"
      then (try (((.finished | fromdateiso8601) - (.started | fromdateiso8601)) / 60) catch null) | (if . != null and num(0; 1e6) then . else null end)
      else null end;
    def util: try .v.rate_limit_info.unifiedWindows.seven_day.utilization catch null;
    # A window missing from the info is fine (a five-hour-only event); one that is present but unusable is not.
    def badrl: (.v.rate_limit_info | type) != "object"
      or ((try .v.rate_limit_info.unifiedWindows.seven_day.utilization catch "bad") as $u | $u != null and ($u | num(0; 1) | not));
    def okres: (.session_id | type) == "string" and (.total_cost_usd | usd) and (mu != null);
    def okcs: (.sessionId | type) == "string" and (.startTime | num(0; 1e14)) and (.totalCostUSD | usd) and (mu != null);
    def cell: if test("^[0-9]+(\\.[0-9]+)?$") then (tonumber | if num(0; 1e6) then . else "bad" end) else "bad" end;
    def ocell: if . == "" then null else cell end;
    . as $all
    | [$all[] | select(.k == "file") | .src] as $files
    | [$all[] | select(.k == "ev" and .v.type == "result")] as $res
    | ([$all[] | select(.k == "sid") | {key: .v, value: true}] | from_entries) as $streamsess
    | [$all[] | select(.k == "run")] as $runrecs
    | [$runrecs[] | select((.bad // false | not) and (.v | okrun))] as $okruns
    | [$okruns[] | . as $r
        | [$res[] | select(.id == $r.id) | .v | select(okres)] as $ok
        | ([$ok | group_by(.session_id)[] | last | mu]) as $ms
        | [$all[] | select(.k == "ev" and .id == $r.id and .v.type == "rate_limit_event") | util | select(num(0; 1))] as $u
        | {id: $r.id, date: ($r.v.created[0:10]), campaign: ($r.v.campaign.name? // null), stage: ($r.v.campaign.stage? // null),
           tasks: [$r.v.tasks[] | {size: (.size | if . == "S" or . == "M" or . == "L" then . else null end), status, attempts,
                      parked_kind: ((try .parked.kind catch null) | if . == null then null elif type == "string" and test("\\A[A-Za-z0-9._-]{1,64}\\z") then . else "?" end), minutes: mins}],
           spent_usd: $r.v.spent_usd, used_seconds: $r.v.used_seconds,
           limit7: (if ($u | length) > 0 then {first: $u[0], last: $u[-1]} else null end),
           models: merge($ms)}] as $runs
    | [$all[] | select(.k == "cs") | .v] as $cs
    | [$cs[] | select(okcs)] as $okcs
    | [$all[] | select(.k == "m")] as $m
    | [$m[] | select(.bad | not) | .v as $v
        | {date: $v[0], spec: $v[1], findings: ($v[8] | cell), review_minutes: ($v[9] | ocell), escaped_defects: ($v[10] | ocell),
           rest: [$v[3:7][] | cell]}
        | select(.date | day) | select(.findings != "bad" and .review_minutes != "bad" and .escaped_defects != "bad" and all(.rest[]; . != "bad"))] as $okm
    | ($files | map(select(. == "transcripts")) | length) as $tfiles
    | {runs: [$runs[] | select(keep(.date))],
       attended: [$okcs[] | select($streamsess[.sessionId] | not)
          | {date: ((.startTime / 1000 | floor | todate)[0:10]), usd: .totalCostUSD, models: mu} | select(keep(.date))],
       metrics: [$okm[] | select(keep(.date)) | {spec, findings, review_minutes, escaped_defects}],
       skipped: {runs: (($runrecs | length) - ($okruns | length)), streams: ([$res[] | select(.v | okres | not)] | length)
                   + ([$all[] | select(.k == "ev" and .v.type == "rate_limit_event" and badrl)] | length)
                   + ([$all[] | select(.k == "sbad")] | length),
                 transcripts: ($tfiles - ($okcs | length)), metrics: (($m | length) - ($okm | length))},
       unrecognised: ([(if ($runrecs | length) > 0 and ($okruns | length) == 0 then "runs" else empty end),
                       (if ($files | index("streams")) and ([$res[] | select(.v | okres)] | length) == 0 and ([$all[] | select(.k == "ev" and .v.type == "rate_limit_event") | util | select(num(0; 1))] | length) == 0 then "streams" else empty end),
                       (if $tfiles > 0 and ($okcs | length) == 0 then "transcripts" else empty end),
                       (if ($m | length) > 0 and ($okm | length) == 0 then "metrics" else empty end)])}'
}
