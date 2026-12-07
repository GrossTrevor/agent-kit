# kit-status --report: a plain-language update. Input: an array of views. No task ids, no paths, no decision ids:
# the reader is a manager. report.sh then strips anything path- or identifier-shaped that came from a goal or reason.
include "view";

def since_ok($since): $since == "" or . > $since;
def days_late: (((.forecast.date + "T00:00:00Z" | fromdateiso8601) - (.target + "T00:00:00Z" | fromdateiso8601)) / 86400 | floor);
def n_of($n; $w): "\($n) \($w)" + (if $n == 1 then "" else "s" end);
def phase_plain:
  {"drafting":"writing the spec","approved":"spec approved, planning next","planned":"planned, ready to build",
   "in-progress":"in development","review":"in review","verified":"verified, preparing hand-off",
   "handoff":"ready for pull request","pr-open":"pull request open","merged":"merged","deployed":"deployed"}[.] // .;
def bullets($empty): if length == 0 then "- \($empty)" else .[] | "- \(.)" end;

def report($since; $today; $seen; $repo):
  . as $views
  | [$views[] | select(.active)] as $active
  | [$views[] | . as $v
      | (.title | clean) as $t
      | ( (.tasks[] | select(.finished != null and .eff == "done" and (.finished | since_ok($since))) | "\($t): finished \(.goal | clean)"),
          (.tasks[] | select(.external and (.id as $i | ($seen[$v.slug] // []) | index($i) | not)) | "\($t): finished \(.goal | clean) (done outside the usual flow; exact date not recorded)"),
          (.history[] | select(.what == "phase" and (.to | IN("approved","pr-open","merged","closed")) and (.at | since_ok($since)) and (.correction | not))
             | "\($t): " + ({"approved":"spec approved","pr-open":"pull request opened","merged":"merged","closed":"closed"}[.to]) + " on \(.at[:10])"),
          (.history[] | select(.what == "deployed" and (.at | since_ok($since))) | "\($t): deployed to \(.stage | clean) on \(.at[:10])"),
          (.milestones[] | select(.done_at and (.done_at | since_ok($since))) | "\($t): reached \(.name | clean) on \(.done_at[:10])"),
          (.decisions[] | select(.decided and .status != "superseded" and ((.decided + "T23:59:59Z") | since_ok($since)))
             | if .status == "decided" then "\($t): decision made" + (if .answered_by then " by \(.answered_by | clean)" else "" end) + " on \"\(.question | clean)\"" elif .status == "decided-by-hawthorne" then "\($t): decision made overnight, to be reviewed, on \"\(.question | clean)\"" else "\($t): took the default on \"\(.question | clean)\"" end) )]
    + [$repo[] | select(.decided and .status != "superseded" and ((.decided + "T23:59:59Z") | since_ok($since)))
        | "Across the project: "
          + (if .status == "decided" then "decision made" + (if .answered_by then " by \(.answered_by | clean)" else "" end) + " on \"\(.question | clean)\""
             elif .status == "decided-by-hawthorne" then "decision made overnight, to be reviewed, on \"\(.question | clean)\""
             else "took the default on \"\(.question | clean)\"" end)] as $done
  | [$active[] | (.title | clean) as $t
      | select(.phase != "merged" and .phase != "deployed")
      | "\($t): \(.phase | phase_plain), \(.counts.done) of \(n_of(.counts.total; "task")) done"
        + ((.tasks | map(select(.eff == "in_progress") | .goal | clean)) as $g | if ($g | length) > 0 then ". Working on: \($g | join("; "))" else "" end)] as $wip
  | [$active[] | "\(.title | clean): \(.next.plain | clean)"] as $next
  | [$active[] | (.title | clean) as $t
      | . as $v
      | ( (.milestones[] | select(.state == "at-risk" and (.hand_blocked | length) > 0)
           | "\($t): \(.name | clean) has a target of \(.target), and work on it is blocked by hand: \([.hand_blocked[] as $b | $v.tasks[] | select(.id == $b) | .goal | clean] | join("; "))"),
          (.milestones[] | select(.state == "at-risk" and (.hand_blocked | length) == 0 and .forecast != null) | "\($t): \(.name | clean) has a target of \(.target), and the estimate is \(.forecast.date), about \(n_of(days_late; "day")) late"),
          (.milestones[] | select(.state == "missed") | "\($t): the \(.target) target for \(.name | clean) has passed" + (if (.left | length) > 0 then " with \(n_of(.left | length; "task")) left" else "; the tasks are done, but it isn't marked reached" end)),
          (.ready_qualifier | select(. != null) | "\($t): verified, with a caveat: \(. | clean)"),
          (.tasks[] | select(.eff == "blocked" and .reason) | "\($t): blocked on \(.goal | clean): \(.reason | clean)"),
          (.history[] | select(.what == "target" and (.at | since_ok($since))) | "\($t): the target for \(.name | clean) moved from \(.from // "none") to \(.to // "none")") )] as $risks
  | [$active[] | (.title | clean) as $t
      | (.open_decisions[] | "\($t): \(.question | clean)" + (if .ask != null then " (for \(.ask | clean) to answer)" else "" end)),
        (select(.phase == "pr-open") | "\($t): the pull request needs reviewers")]
    + [$repo[] | select(.status == "open") | "Across the project: \(.question | clean)" + (if .ask != null then " (for \(.ask | clean) to answer)" else "" end)] as $help
  | [$views[] | select(.active or (.milestones | any(.done_at and (.done_at | since_ok($since))))) | (.title | clean) as $t | .milestones[]
      | "| \($t) | \(.name | clean) | \(.target // "none") | "
        + (if .done_at then "done \(.done_at[:10])" elif .forecast then "\(.forecast.date) (estimate)" else "no estimate yet" end) + " | "
        + (if .state == "done" then "done" elif .state == "tasks-done" then "tasks done" elif .state == "on-track" then "on track"
           elif .state == "at-risk" then "at risk" elif .state == "missed" then "target passed" else "not enough data" end) + " |"] as $dates
  | "## Project update, \($today)",
    (if $since == "" then "Covers everything so far." else "Covers \($since[:10]) to \($today)." end),
    "",
    "**Done**", ($done | bullets("Nothing finished in this period.")),
    "",
    "**In progress**", ($wip | bullets("Nothing in progress.")),
    "",
    "**Next**", ($next | bullets("Nothing planned.")),
    "",
    "**Risks to dates**", ($risks | bullets("None known.")),
    "",
    "**Decisions or help needed**", ($help | bullets("None right now.")),
    "",
    "**Dates**",
    (if ($dates | length) == 0 then "No target dates set."
     else "| Work | Milestone | Target | Estimate | Status |", "|---|---|---|---|---|", $dates[] end),
    "",
    (($views[0].throughput // {ok: false}) as $tp
     | if $tp.ok then "Estimates assume the recent pace continues (\(n_of($tp.tasks; "task")) finished over the last \(n_of($tp.span_days; if ($tp.note | contains("working days (")) then "working day" else "day" end))). They cover build work, not review or deployment."
       else "Not enough history yet to estimate dates (\(n_of($tp.tasks // 0; "task")) finished recently)." end);
