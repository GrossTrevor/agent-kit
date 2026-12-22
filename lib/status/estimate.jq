# Input: one object {slug, source, budget, secs, open, json, tasks, hist}. Every number is computed here, never in bash.
def pct($p): sort as $s | ($s | length) as $n | if $n == 0 then null else $s[([(($p / 100 * $n) | ceil), 1] | max) - 1] end;
def pts: {"S": 1, "M": 2, "L": 4}[.];
def hm: round as $m | "\($m / 60 | floor)h \($m % 60 | tostring | if length < 2 then "0" + . else . end)m";
def usd: "$" + ((. * 100 | round) / 100 | tostring);
def pc: ((. * 1000 | round) / 10 | tostring) + "%";
def rng(f): "\(.p25 | f) to \(.p75 | f)";

def estimate:
  . as $i
  | [$i.hist.runs[] | select(any(.tasks[]; .status == "done"))] as $runs
  | [$runs[].tasks[] | select(.status == "done") | .size = (.size // "M")] as $done
  | ($done | length) as $n | ($runs | length) as $m
  | ([$runs[].date] | sort) as $dates
  | {tasks: $n, nights: $m, first: ($dates[0] // null), last: ($dates[-1] // null)} as $basis
  | ($n < 5 or $m < 3) as $tl
  | ($i.tasks | map(.size | if . == "S" or . == "M" or . == "L" then . else "M" end)) as $left
  | {S: ($left | map(select(. == "S")) | length), M: ($left | map(select(. == "M")) | length), L: ($left | map(select(. == "L")) | length)} as $sizes
  | ($left | length) as $count
  | {"status": "the status file", "plan": "plan.md's Task index", "tasks": "tasks.md's unticked boxes, each counted as M"}[$i.source] as $srctext
  | [$done[] | select(.minutes != null)] as $dm
  | ([$dm[] | select(.size == "M") | .minutes] | if length > 0 then {p25: pct(25), p75: pct(75)} else null end) as $fm
  | ([$dm[] | select(.size | pts) | .minutes / (.size | pts)] | if length > 0 then {p25: pct(25), p75: pct(75)} else null end) as $pp
  | (reduce ("S", "M", "L") as $z ({};
      .[$z] = ([$dm[] | select(.size == $z) | .minutes] | if length > 0 then {p25: pct(25), p75: pct(75), how: null}
               elif $fm != null then {p25: ($fm.p25 * ($z | pts) / 2), p75: ($fm.p75 * ($z | pts) / 2), how: "scaled from M"}
               elif $pp != null then {p25: ($pp.p25 * ($z | pts)), p75: ($pp.p75 * ($z | pts)), how: "scaled per point from every finished task"}
               else null end))) as $fig
  | ([$runs[] | select(.used_seconds > 0) | (([.tasks[] | select(.status == "done") | .minutes // 0] | add) / (.used_seconds / 60)) | select(. > 0)] | pct(50)) as $ratio
  | (if $tl or $ratio == null then null else {p25: ([$left[] | $fig[.].p25] | add // 0) / $ratio, p75: ([$left[] | $fig[.].p75] | add // 0) / $ratio} end) as $hw
  | ([$runs[] | .spent_usd / ([.tasks[] | select(.status == "done")] | length)] | if length > 0 then {p25: (pct(25) * $count), p75: (pct(75) * $count)} else null end) as $usd
  | ([$runs[] | .limit7 | select(. != null and .last >= .first) | .last - .first] | if length > 0 then {p25: pct(25), p75: pct(75)} else null end) as $l1
  | (if $hw then {p25: ($hw.p25 * 60 / $i.secs | ceil), p75: ($hw.p75 * 60 / $i.secs | ceil)} else null end) as $nights
  | (if $l1 and $nights then {p25: ($l1.p25 * $nights.p25), p75: ($l1.p75 * $nights.p75)} else null end) as $lm
  | (if $i.open > 0 then {r: "attended", s: null, why: "the spec has an open decision: run /decide \($i.slug) first"}
     elif $count <= 3 and $sizes.L == 0 then {r: "attended", s: null, why: "3 or fewer tasks left, none of them L: a night's fixed cost doesn't pay off"}
     elif $tl or $hw == null then {r: "hawthorne or moab", s: null, why: "too little history to say"}
     elif $hw.p75 * 60 <= $i.secs then {r: "hawthorne", s: null, why: "the Hawthorne time's p75 (\($hw.p75 | hm)) fits in the budget (\($i.budget))"}
     else {r: "moab", s: ($hw.p75 * 60 / $i.secs | ceil), why: "the Hawthorne time's p75 (\($hw.p75 | hm)) is over the budget (\($i.budget))"} end) as $rec
  | ([("S", "M", "L") | select($sizes[.] > 0 and $fig[.] != null and $fig[.].how != null)]) as $scaled
  | ([($i.hist.unrecognised // [])[] | select(. == ("runs", "streams", "transcripts", "metrics"))]) as $unrec
  | if $count == 0 and ($i.json | not) then "nothing left to estimate for \($i.slug)"
    elif $count == 0 then
      {slug: $i.slug, budget: $i.budget, budget_seconds: $i.secs, nothing_left: true,
       tasks_left: {source: $i.source, count: 0, sizes: $sizes},
       basis: $basis, unrecognised: $unrec, too_little_history: $tl, thresholds: {tasks: 5, nights: 3}, scaled: [], modes: null,
       recommendation: null, stages: null, reason: null}
      | tojson
    elif $i.json then
      {slug: $i.slug, budget: $i.budget, budget_seconds: $i.secs,
       tasks_left: {source: $i.source, count: $count, sizes: $sizes},
       basis: $basis, unrecognised: $unrec, too_little_history: $tl, too_little_time_history: ($tl | not) and ($hw == null), thresholds: {tasks: 5, nights: 3},
       scaled: (if $tl then [] else $scaled end),
       modes: (if $tl then null else
         {attended: {minutes: null, time: "not estimated: attended wall time isn't measured", usd: $usd, limit7: $lm, note: "from Hawthorne runs; attended work isn't measured per task; the limit share is a lower bound"},
          hawthorne: {minutes: $hw, usd: $usd, limit7: $l1},
          moab: {minutes: $hw, nights: $nights, usd: $usd, limit7: $lm}} end),
       recommendation: $rec.r, stages: $rec.s, reason: $rec.why}
      | tojson
    else
      ["# Estimate: \($i.slug)", "",
       "tasks left: \($count) (S \($sizes.S), M \($sizes.M), L \($sizes.L)), from \($srctext)",
       "budget: \($i.budget) a night",
       "based on \($n) finished tasks over \($m) nights in this repo" + (if $m > 0 then ", \($basis.first) to \($basis.last)" else "" end)]
      + (if ($unrec | length) > 0 then ["history not recognised: \($unrec | join(", ")) (see kit-metrics report)"] else [] end)
      + [""]
      + (if $tl then ["too little history: \($n) finished tasks (needs 5) and \($m) nights (needs 3); no time, cost or limit figures", ""]
         else (if $hw == null then ["too little history for time: no run has finished tasks with a positive total of timed minutes and a recorded night length; no time figure", ""] else [] end)
              + ["| mode | time | nights | cost | seven-day limit (lower bound) |", "|---|---|---|---|---|",
               "| Attended | not estimated: attended wall time isn't measured | - | \($usd | rng(usd)) | \(if $lm then ($lm | rng(pc)) else "-" end) |",
               "| Hawthorne | \(if $hw then ($hw | rng(hm)) else "too little history" end) | 1 | \($usd | rng(usd)) | \(if $l1 then ($l1 | rng(pc)) else "-" end) |",
               "| Moab | \(if $hw then ($hw | rng(hm)) else "too little history" end) | \(if $nights then ($nights | rng(tostring)) else "-" end) | \($usd | rng(usd)) | \(if $lm then ($lm | rng(pc)) else "-" end) |", ""]
              + [$scaled[] | "\(.): no finished \(.) task in history; \($fig[.].how)"]
              + ["Attended cost and limit: from Hawthorne runs; attended work isn't measured per task.",
                 "Every seven-day limit share is a lower bound for this plan.", ""] end)
      + ["recommendation: " + (if $rec.r == "hawthorne or moab" then "Hawthorne or Moab: too little history to say"
                               else ($rec.r[0:1] | ascii_upcase) + $rec.r[1:] + (if $rec.s then ", \($rec.s) stages" else "" end) + ": " + $rec.why end)]
      | join("\n")
    end;
