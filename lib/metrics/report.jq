# Reads km_history's document on stdin; --arg json is "" (markdown) or "1" (one JSON object). Every number is computed here, never in bash.
def kept: if type == "string" and test("\\A[A-Za-z0-9._-]{1,64}\\z") then . else "?" end;
def r2: (. * 100 | round) / 100;
def r1: (. * 10 | round) / 10;
def pctile($p): sort | if length == 0 then null else .[(((($p / 100) * length) | ceil) - 1) | if . < 0 then 0 else . end] end;
def share($n; $d): if $d == 0 then null else ($n / $d * 100 | r1) end;
def money: if . == null then "-" else "$" + (r2 | tostring) end;
def num: if . == null then "-" else tostring end;
def pc: if . == null then "-" elif type == "string" then . else (tostring + "%") end;
def row: "| " + (map(tostring) | join(" | ")) + " |";
def table($h; $rows): [($h | row), ("|" + ($h | map("---") | join("|")) + "|")] + [$rows[] | row];
def zero: {input_tokens: 0, output_tokens: 0, cache_read_tokens: 0, cache_write_tokens: 0, usd: 0};
def addm($a; $b): {input_tokens: ($a.input_tokens + $b.input_tokens), output_tokens: ($a.output_tokens + $b.output_tokens),
  cache_read_tokens: ($a.cache_read_tokens + $b.cache_read_tokens), cache_write_tokens: ($a.cache_write_tokens + $b.cache_write_tokens),
  usd: ($a.usd + $b.usd)};

. as $h
| ($h.runs | sort_by(.date, .id)) as $rs
| [$rs[] | ([.tasks[] | select(.status == "done")] | length) as $d
    | {date, campaign: (if .campaign == null then null else (.campaign | kept) end),
       stage: (if .stage == null then null else (.stage | kept) end),
       tasks_done: $d, tasks_total: (.tasks | length), parked: ([.tasks[] | select(.parked_kind != null)] | length),
       spent_usd: (.spent_usd | r2), hours: (.used_seconds / 3600 | r2),
       usd_per_task: (if $d > 0 then (.spent_usd / $d | r2) else null end),
       limit7_pct: (if .limit7 == null then null elif .limit7.last < .limit7.first then "reset"
                    else ((.limit7.last - .limit7.first) * 100 | r1) end)}] as $runs
| (if ($runs | length) == 0 then null else
    {tasks_done: ([$runs[].tasks_done] | add), tasks_total: ([$runs[].tasks_total] | add), parked: ([$runs[].parked] | add),
     spent_usd: ([$rs[].spent_usd] | add | r2), hours: ([$rs[].used_seconds] | add / 3600 | r2)}
    | .usd_per_task = (if .tasks_done > 0 then (([$rs[].spent_usd] | add) / .tasks_done | r2) else null end) end) as $total
| [$rs[].tasks[]] as $ts
| [("S", "M", "L") as $s | [$ts[] | select(.size == $s)] as $t | ($t | length) as $n
    | [$t[] | select(.status == "done") | .minutes | select(. != null)] as $m
    | {size: $s, tasks: $n, finished: ([$t[] | select(.status == "done")] | length),
       p50_minutes: ($m | pctile(50) | if . == null then null else r1 end), p90_minutes: ($m | pctile(90) | if . == null then null else r1 end),
       parked_pct: ([$t[] | .parked_kind | select(. != null)] | group_by(.) | map({key: .[0], value: share(length; $n)}) | from_entries),
       retried_pct: share([$t[] | select(.attempts >= 1)] | length; $n)}] as $sizes
| (reduce (([$rs[].models] + [$h.attended[].models])[] | to_entries[]) as $x ({}; .[$x.key] = addm(.[$x.key] // zero; $x.value))) as $mm
| [$mm | to_entries | sort_by(.key)[] | .value as $v
    | {model: .key, input_tokens: $v.input_tokens, output_tokens: $v.output_tokens, cache_read_tokens: $v.cache_read_tokens,
       cache_write_tokens: $v.cache_write_tokens, usd: ($v.usd | r2),
       cache_hit_pct: share($v.cache_read_tokens; $v.input_tokens + $v.cache_read_tokens + $v.cache_write_tokens)}] as $models
| [$h.attended | group_by(.date[0:7])[] | {month: (.[0].date[0:7]), sessions: length, total_usd: (map(.usd) | add | r2),
     median_usd: (map(.usd) | pctile(50) | r2)}] as $att
| (reduce $h.metrics[] as $m ({}; .[$m.spec | kept] = $m)) as $last
| [$last | to_entries | sort_by(.key)[] | {spec: .key, findings: .value.findings, review_minutes: .value.review_minutes,
     escaped_defects: .value.escaped_defects}] as $reviews
| {skipped: $h.skipped, unrecognised: $h.unrecognised} as $unr
| if $json == "1" then
    {runs: {rows: $runs, total: $total}, sizes: (if ($ts | length) == 0 then [] else $sizes end), models: $models,
     attended: $att, reviews: $reviews, unreadable: $unr}
  else
    (["## Hawthorne runs", ""]
     + (if ($runs | length) == 0 then ["no Hawthorne runs yet"] else
         table(["date", "campaign", "stage", "tasks done", "parked", "$ spent", "hours", "$ per finished task", "seven-day limit"];
           [$runs[] | [.date, (.campaign // "-"), (.stage // "-"), "\(.tasks_done)/\(.tasks_total)", .parked, (.spent_usd | money),
             (.hours | num), (.usd_per_task | money), (.limit7_pct | pc)]]
           + [$total | ["total", "-", "-", "\(.tasks_done)/\(.tasks_total)", .parked, (.spent_usd | money), (.hours | num),
             (.usd_per_task | money), "-"]]) end)
     + ["", "## Tasks by size", ""]
     + (if ($ts | length) == 0 then ["no Hawthorne tasks yet"] else
         table(["size", "tasks", "finished", "p50 min", "p90 min", "parked", "retried"];
           [$sizes[] | [.size, .tasks, .finished, (.p50_minutes | num), (.p90_minutes | num),
             (if (.parked_pct | length) == 0 then "-" else (.parked_pct | to_entries | map("\(.key) \(.value)%") | join(", ")) end),
             (.retried_pct | pc)]]) end)
     + ["", "## Tokens and cost by model", ""]
     + (if ($models | length) == 0 then ["no model usage yet"] else
         table(["model", "input", "output", "cache read", "cache write", "$", "cache hit"];
           [$models[] | [.model, .input_tokens, .output_tokens, .cache_read_tokens, .cache_write_tokens, (.usd | money),
             (.cache_hit_pct | pc)]]) end)
     + ["", "## Attended sessions", ""]
     + (if ($att | length) == 0 then ["no attended sessions yet"] else
         table(["month", "sessions", "total $", "median $"]; [$att[] | [.month, .sessions, (.total_usd | money), (.median_usd | money)]]) end)
     + ["", "## Reviews", ""]
     + (if ($reviews | length) == 0 then ["no reviews yet"] else
         table(["spec", "findings", "review minutes", "escaped defects"];
           [$reviews[] | [.spec, .findings, (.review_minutes // "not recorded"), (.escaped_defects // "not recorded")]]) end)
     + ["", "## Unreadable", ""]
     + ([$unr.skipped | to_entries[] | select(.value > 0 or (.key as $k | $unr.unrecognised | index($k)))] as $u
        | if ($u | length) == 0 and ($unr.unrecognised | length) == 0 then ["none"] else
            table(["source", "skipped", "format"]; [$u[] | [.key, .value,
              (if (.key as $k | $unr.unrecognised | index($k)) then "not recognised" else "-" end)]]) end))
    | .[]
  end
