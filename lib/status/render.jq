# kit-status: turning a view into text. Everything that came from a file goes through `clean`, so a stray
# escape sequence in a plan or brief can't drive the terminal.
include "view";

def rep($n): if $n <= 0 then "" else . * $n end;
def bar($d; $t):
  (if $t == 0 then 0 else ($d * 10 / $t | floor) end) as $f
  | "[" + ("#" | rep($f)) + ("-" | rep(10 - $f)) + "]";
def phase_text: (.phase | phase_label) + (if (.deployed | length) > 0 then " (" + (.deployed | keys | join(", ")) + ")" else "" end);
def tally: if .counts.total == 0 then "no tasks yet" else "\(.counts.done)/\(.counts.total) tasks" end;
def plural($n; $w): "\($n) \($w)" + (if $n == 1 then "" else "s" end);
def days_late: (((.forecast.date + "T00:00:00Z" | fromdateiso8601) - (.target + "T00:00:00Z" | fromdateiso8601)) / 86400 | floor);
def ms_status:
  if .state == "done" then "done \(.done_at[:10])" + (if .done_by == "phase" then " (phase \(.done_when))" elif .done_by == "stage" then " (stage \(.done_when[9:]))" else "" end)
  elif .state == "tasks-done" then "tasks done, not yet marked (kit-status mark … milestone \(.id))"
  elif .state == "missed" then (if (.left | length) == 0 and (.tasks | length) > 0 then "target passed; tasks done, not yet marked" else "target passed, \(plural(.left | length; "task")) left" end)
  elif .state == "at-risk" and (.hand_blocked | length) > 0 then "at risk: blocked by hand (\(.hand_blocked | join(", ")))"
  elif (.tasks | length) == 0 then "no tasks mapped to it yet, so no estimate"
  elif .forecast == null then "no estimate yet"
  elif .target == null then "no target; estimate \(.forecast.date)"
  elif .state == "at-risk" then "estimate \(.forecast.date): at risk, about \(plural(days_late; "day")) late"
  else "estimate \(.forecast.date): on track" end
  + (if (.blockers | length) > 0 and .forecast != null and (.state != "at-risk" or (.hand_blocked | length) == 0) then "; assumes blocked work clears now (\(.blockers | join(", ")))" else "" end);
def ms_line: "\(.id) \(.name | clean) · target \(.target // "none") · " + ms_status;
def task_line:
  (.eff | if . == "in_progress" then "doing  " elif . == "blocked" then "blocked" elif . == "done" then "done   " else "pending" end) as $w
  | "  \($w)  \(.id)  \(.size // "-")  \(.goal | clean)"
    + (if .external then "  [ticked in tasks.md]" else "" end)
    + (if .owner then "  (\(.owner | clean))" else "" end)
    + (if (.deps | length) > 0 then "  after \(.deps | join(", "))" else "" end)
    + (if .eff == "blocked" then "\n           why: " + (if .reason then (.reason | clean) else "waiting on \(.waiting | join(", "))" end) else "" end);
def why: if .reason then (.reason | clean) else "waiting on \(.waiting | join(", "))" end;

def block:
  "\(.slug)  \(phase_text)  \(bar(.counts.done; .counts.total)) \(tally)  last activity \(.last_activity)",
  ((.tasks | map(select(.eff == "in_progress")) | select(length > 0)) | "  in progress: " + (map("\(.id) \(.goal | clean)") | join("; "))),
  ((.tasks | map(select(.eff == "blocked")) | select(length > 0)) | "  blocked: " + (map("\(.id) — \(why)") | join("; "))),
  ((.open_decisions | select(length > 0)) | (map(select(.ask == null) | .id) | join(", ")) as $mine
     | "  decisions: \(length) open"
     + (if $mine != "" then ", waiting on you: " + $mine else "" end)
     + (map(select(.ask != null) | "; get \(.id) answered by \(.ask | clean)") | join(""))),
  ((.next_milestone | select(. != null)) | "  next milestone: " + ms_line),
  "  next: \(.next.owner) — \(.next.action | clean)",
  (.ready_qualifier | select(. != null) | "  READY — \(. | clean)");

def line:
  (.open_decisions | map(select(.ask == null))) as $mine
  | (.open_decisions | map(select(.ask != null))) as $theirs
  | "\(.slug): \(phase_text) · \(tally)"
  + (if ($mine | length) > 0 then " · \(plural($mine | length; "decision")) waiting on you" else "" end)
  + ($theirs | map(" · get \(.id) answered by \(.ask | clean)") | join(""))
  + (if .counts.blocked > 0 then " · \(.counts.blocked) blocked" else "" end)
  + (if .next_milestone then " · \(.next_milestone.id) \(.next_milestone.target // "no target") \(.next_milestone.state | if . == "unknown" then "no estimate" else gsub("-"; " ") end)" else "" end)
  + (if .ready_qualifier != null then " · READY — \(.ready_qualifier | clean)" else "" end)
  + " · next: \(.next.owner) — \(.next.action | clean)";

def detail:
  "\(.slug) — \(.title | clean)",
  "Phase: \(phase_text)    Progress: \(tally)    Last activity: \(.last_activity)",
  "Next: \(.next.owner) — \(.next.action | clean)",
  "",
  "Tasks, in DAG order:",
  (if (.tasks | length) == 0 then "  none yet" else (.tasks[] | task_line) end),
  (if .counts.unmatched_ticked > 0 then "  note: \(plural(.counts.unmatched_ticked; "ticked box")) in tasks.md match no plan task" else empty end),
  (if (.critical.path | length) > 0 then "Critical path: \(.critical.path | join(" → ")) (\(plural(.critical.len; "point")) left)" else empty end),
  "",
  "Milestones:",
  (if (.milestones | length) == 0 then "  none set" else (.milestones[] | ("  " + ms_line), (if (.critical.path | length) > 0 and .state != "done" then "    critical path: \(.critical.path | join(" → "))" else empty end)) end),
  "  forecast basis: \(.throughput.note)" + (if .metrics_rows > 0 then "; \(plural(.metrics_rows; "spec")) logged in kit-metrics" else "" end),
  "",
  "Decisions:",
  (if (.decisions | length) == 0 then "  none" else (.decisions[] | "  \(.id)  \(.status)  [blocks: \(.blocks | join(", "))]  \(.question | clean)"
     + (if .status == "open" and .ask != null then "  (get \(.id) answered by \(.ask | clean))" else "" end)) end),
  "",
  "Files:",
  "  review: \(.review.path)\(if .review.first == "" then " (not written yet)" else ": \(.review.first | clean), \(.review.confirmed) confirmed" end)",
  "  evidence: \(.evidence.path)\(if .evidence.first == "" then " (not written yet)" else ": \(.evidence.first | clean)" end)",
  (if (.stages | length) > 0 or (.deployed | length) > 0 then "Deploy stages: planned \(.stages | join(", ")); done \(.deployed | keys | join(", "))" else empty end);
