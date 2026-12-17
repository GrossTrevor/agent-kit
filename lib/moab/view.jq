# Where a Moab campaign stands, computed from its state file. `moab status`, the check-in and `kit-status campaign` all
# start here, so they can't disagree. Inputs: the state as `.`, $now (epoch seconds), $sha (campaign.md's sha256
# now, "" if it's gone) and $approved (the prepared stages' runs the user has approved, by id).

def day_of($t): ($t | strftime("%Y-%m-%d") | strptime("%Y-%m-%d") | mktime);
def days_between($a; $b): (((day_of($b) - day_of($a)) / 86400) | floor);
def ago($t): ($now - $t) as $s
  | if $s < 3600 then "\(($s / 60) | floor)m ago" elif $s < 172800 then "\(($s / 3600) | floor)h ago" else "\(($s / 86400) | floor) days ago" end;
def usd: if . == null then "-" else "$\((. * 100 | round) / 100)" end;
def stage_line: "\(.id) \(.title): \(.status)\(if .merged_at then ", merged" else "" end)\(if .outcome then " (\(.outcome.done)/\(.outcome.total) tasks, \(.outcome.parked) parked, stopped: \(.outcome.stop_reason))" else "" end)";

# A night with nothing for the user: the bar for skipping a check-in (UNATTENDED_NIGHTS=2).
def clean_night: .outcome != null and .outcome.stop_reason == "all-done" and .outcome.parked == 0
  and ([.outcome.decisions[]? | select(.risk != "low")] | length) == 0
  and (.exit | length) > 0 and all(.exit[]; .result == "pass");

def view:
  . as $c
  | [.stages[] | select(.status == "finished")] as $fin
  | (.started) as $start
  | ([.stages[] | select(.status == "finished") | .finished_at] | max) as $last
  | ([.checkins[]?.at] | max) as $lastcheck
  | (if $start then days_between($start; $now) + 1 else 0 end) as $day
  | ([.stages[] | .outcome.spent_usd // 0] | add // 0) as $spent
  | ([.stages[] | select(.status != "finished")] | length) as $left
  | (if ($fin | length) > 0 and $start then (($last - $start) / ($fin | length)) else null end) as $avg
  # One stage a night: however fast the finished ones went, each stage left takes at least a day.
  | (if $avg == null then null else ([$avg, 86400] | max) end) as $per
  | {
      name, title, status,
      approved: (.approved != null and .approved.sha == $sha),
      edited: (.approved != null and .approved.sha != $sha),
      stages_total: (.stages | length), stages_done: ($fin | length),
      day: $day, days_budget: .budget.days,
      spent_usd: $spent, usd_total: .budget.usd_total, usd_night: .budget.usd_night,
      forecast: (if $per == null then {date: null, basis: "no estimate yet: no stage has finished"}
        else {date: ((($last // $now) + $per * $left) | strftime("%Y-%m-%d")),
              basis: "an estimate, from \($fin | length) finished stage\(if ($fin | length) == 1 then "" else "s" end) averaging \((($avg / 86400) * 10 | round) / 10) days each, check-ins included\(if $avg < 86400 and $left > 0 then "; one stage a night, so a day for each stage left" else "" end)"} end),
      over_budget: (if $per == null or .budget.days == null then false
        else ((days_between($start; (($last // $now) + $per * $left)) + 1) > .budget.days) end),
      running: ([.stages[] | select(.status == "running") | .id] | first),
      next: ([.stages[] | select(.status == "pending" or .status == "prepped") | .id] | first),
      verdict: ((.checkins // []) | last),
      checkin_due: ($last != null and ($lastcheck == null or $lastcheck < $last)),
      last_preflight: ((.preflight // []) | last),
      stages: [.stages[] | {id, title, status, merged: (.merged_at != null), run, outcome, exit, branches, clean: clean_night}],
      waiting: [
        (if .status == "closed" then empty
         elif .approved == null then "approve campaign.md from your own shell: moab approve \(.name)"
         elif .approved.sha != $sha then "campaign.md changed since you approved it: moab approve \(.name) (or undo the edit)"
         else empty end),
        (if .status == "paused" then "the campaign is paused: moab resume \(.name)" else empty end),
        (if $last != null and ($lastcheck == null or $lastcheck < $last) and .status != "closed" then "check in: /moab checkin \(.name)" else empty end),
        (.stages[] | select(.status == "finished" and .outcome.parked > 0 and (.parked_resolved | not))
          | "\(.outcome.parked) parked item\(if .outcome.parked == 1 then "" else "s" end) from \(.id): /decide, at the check-in"),
        (.stages[] | select(.status == "finished" and (.merged_at | not)) | . as $s
          | [$c.stages[] | select((.deps | index($s.id)) and .status != "finished" and .from != $s.id) | .id] as $d
          | select($d | length > 0)
          | "merge \($s.id)'s review before \($d | join(", ")) can start from the base"),
        (.stages[] | select(.status == "stopped") | "\(.id) was stopped mid-stage: moab resume \($c.name)"),
        (((.preflight // []) | last) as $p | if $p and ($p.ok | not) and ([$c.stages[] | select(.started_at != null and .started_at > $p.at)] | length) == 0
          then "\($p.stage)'s preflight failed: \([$p.lines[] | select(startswith("FAIL"))] | first // "see moab status")" else empty end),
        (.stages[] | select(.status == "prepped")
          | if (.run as $r | $approved | index($r)) then "\(.id) is prepared and approved: from your own shell: moab start \($c.name)"
            else "\(.id) is prepared: hawthorne approve \(.run), then from your own shell: moab start \($c.name)" end)
      ]
    };

def render:
  view as $v
  | "# Moab campaign: \($v.title) (\($v.name))  [experimental]", "",
    "**State:** \($v.status)\(if $v.running then ", \($v.running) running" else "" end)  ·  **Stages:** \($v.stages_done)/\($v.stages_total) done  ·  **Day:** \($v.day) of \($v.days_budget)  ·  **Spend:** \($v.spent_usd | usd)\(if $v.usd_total then " of \($v.usd_total | usd)" else "" end)",
    "**Forecast finish:** \($v.forecast.date // "-") (\($v.forecast.basis))\(if $v.over_budget then ". Past the day budget." else "" end)",
    (if $v.verdict then "**Last check-in:** \($v.verdict.verdict), \($v.verdict.why) (\(ago($v.verdict.at)))" else "**Last check-in:** none yet" end), "",
    "## Waiting on you", "",
    (if ($v.waiting | length) == 0 then "Nothing." else ($v.waiting[] | "- \(.)") end), "",
    "## Stages", "",
    (.stages[] | "- \(stage_line)",
      (.exit[]? | "  - exit \(.n): \(.text) — \(.result // "not checked")\(if .note then " (\(.note))" else "" end)")),
    "";

def line:
  view as $v
  | "\($v.name): \($v.stages_done)/\($v.stages_total) stages, day \($v.day) of \($v.days_budget)\(if $v.running then ", \($v.running) running" else "" end)\(if $v.verdict then ", \($v.verdict.verdict)" else "" end) · next: \(if ($v.waiting | length) > 0 then "you — \($v.waiting[0])" elif $v.next then $v.next else "close it: moab close \($v.name)" end)";

# For kit-status --report: no paths or ids, just where it stands.
def report_lines:
  view as $v
  | "- **\($v.title):** \($v.stages_done) of \($v.stages_total) stages done, day \($v.day) of \($v.days_budget)\(if $v.verdict then "; last check-in: \($v.verdict.verdict)" else "" end). Forecast finish \($v.forecast.date // "not yet estimated") (\($v.forecast.basis))\(if $v.over_budget then ", past the day budget" else "" end)\(if ($v.waiting | length) > 0 then ". Waiting on me: \($v.waiting | length) item\(if ($v.waiting | length) == 1 then "" else "s" end)" else "" end).";
