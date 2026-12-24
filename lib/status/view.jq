# kit-status: the numbers. Input to `view` is built by view_json in store.sh; nothing here touches disk.
# jq rather than Bash because this is date arithmetic and graph walking.

def pts: if . == "S" then 1 elif . == "M" then 2 elif . == "L" then 4 else 0 end;
def clean: tostring | gsub("[[:cntrl:]]"; " ");
def phase_order: ["drafting","approved","planned","in-progress","review","verified","handoff","pr-open","merged","deployed","closed"];
def phase_rank: . as $p | phase_order | index($p) // 0;
def phase_label:
  {"drafting":"spec drafting","approved":"spec approved","planned":"planned","in-progress":"tasks in progress",
   "review":"in review","verified":"verified","handoff":"hand-off ready","pr-open":"PR open","merged":"merged",
   "deployed":"deployed","closed":"closed"}[.] // .;

# ---- The task graph ----------------------------------------------------------------------------
def topo:  # stable topological order; tasks left over by a hand-edited cycle stay at the end, in plan order
  . as $all
  | {out: [], left: $all}
  | until((.left | length) == 0;
      (.out | map(.id)) as $done
      | (.left | map(select(((.deps // []) - $done) | length == 0))) as $free
      | if ($free | length) == 0 then .out += .left | .left = []
        else $free[0] as $n | .out += [$n] | .left |= map(select(.id != $n.id)) end)
  | .out;
def cycle_ids:  # plan rows that can never start because they wait on each other
  {done: [], left: .}
  | until((.done as $d | [.left[] | select(((.deps // []) - $d | length) == 0)] | length) == 0;
      .done as $d
      | ([.left[] | select(((.deps // []) - $d | length) == 0) | .id]) as $free
      | .done += $free
      | .left |= map(select(.id as $i | $free | index($i) | not)))
  | .left | map(.id);
def chain($set):  # the longest remaining chain through $set (tasks in topo order), weighted by size
  (reduce $set[] as $t ({};
      . as $m
      | (([($t.deps // [])[] | $m[.] // empty] | max_by(.len)) // {len: 0, path: []}) as $b
      | .[$t.id] = {len: ($b.len + ($t.size | pts)), path: ($b.path + [$t.id])})) as $d
  | ([$d[]] | max_by(.len)) // {len: 0, path: []};
def closure($tasks; $ids):  # $ids plus everything they transitively depend on
  {seen: [], todo: $ids}
  | until((.todo | length) == 0;
      .todo[0] as $x
      | if (.seen | index($x)) != null then .todo |= .[1:]
        else .seen += [$x]
          | .todo = (.todo[1:] + (([$tasks[] | select(.id == $x) | (.deps // [])[]])))
        end)
  | .seen;

# ---- Decisions: earliest-blocking first ----------------------------------------------------------
def block_rank($order):
  ascii_downcase as $b
  | if $order[.] != null then 2 + ($order[.] / 1000)
    elif ($b | test("^(spec|spec-approval|approval|requirements|design|drafting)$")) then 0
    elif ($b | test("^(plan|planning|planned|planner|onboarding)$")) then 1
    elif ($b | test("^(tasks?|implementation|fan-out|in-progress)$")) then 2.9
    elif ($b | test("^review$")) then 3
    elif ($b | test("^(verify|verification|verified)$")) then 4
    elif ($b | test("^(hand-off|handoff)$")) then 5
    elif ($b | test("^(pr|pr-open)$")) then 6
    elif ($b | test("^(merge|merged)$")) then 7
    elif ($b | test("^(deploy|deployed)$")) then 8
    else 9 end;
def ranked($tasks):
  ($tasks | topo | to_entries | map({key: .value.id, value: .key}) | from_entries) as $order
  | map(. + {rank: ((.blocks | map(block_rank($order)) | min) // 9)});

# ---- Forecast: what actually got done lately, never a guess ---------------------------------------
def min_tasks: 5;
def min_days: 3;
def window_days: 28;
def wday: (. + 4) % 7;  # epoch day to weekday, 0 = Sunday (1970-01-01 was a Thursday)
def workdays_between($mask; $a; $b):  # working days in (a, b], epoch days: whole weeks plus the remainder
  ($b - $a) as $n
  | ($mask | map(select(.)) | length) as $per
  | ($n / 7 | floor) as $w
  | $w * $per + ([range(1; $n - $w * 7 + 1) | select($mask[($a + .) | wday])] | length);
def workdays_walk($mask; $e; $d):  # the epoch day $d working days after $e: whole weeks, then single days
  ($mask | map(select(.)) | length) as $per
  | ((($d - 1) / $per) | floor) as $w
  | {e: ($e + $w * 7), left: ($d - $w * $per)}
  | until(.left == 0; .e += 1 | if $mask[.e | wday] then .left -= 1 else . end)
  | .e;
def throughput($hist; $now; $mask; $raw):
  ($now | fromdateiso8601) as $n
  | ($n - window_days * 86400) as $from
  | [$hist[] | select((.finished | fromdateiso8601) as $f | $f > $from and $f <= $n)] as $w
  | ($w | length) as $count
  | ($w | map(.finished[:10]) | unique | length) as $days
  | if $count < min_tasks or $days < min_days then
      {ok: false, tasks: $count, days: $days,
       note: "no forecast: only \($count) tasks finished over \($days) days in the last \(window_days) days; it takes \(min_tasks) over \(min_days)"}
    else
      ($w | map(.size | pts) | add) as $p
      | ([$w[] | .started | fromdateiso8601] | min | if . < $from then $from else . end) as $start
      | (if $mask then (workdays_between($mask; ($start / 86400 | floor); ($n / 86400 | floor)) | if . < 1 then 1 else . end)
         else ((($n - $start) / 86400) | if . < 1 then 1 else . end) end) as $span
      | (if $mask then "working days (\($raw | clean))" else "days" end) as $unit
      | (if $mask then "a working day" else "a day" end) as $per
      | {ok: true, tasks: $count, days: $days, points: $p, span_days: ($span | ceil), per_day: ($p / $span),
         note: "estimate from \($count) tasks finished over the last \($span | ceil) \($unit) in this repo, at \(($p / $span * 10 | round) / 10) points \($per) (S=1 M=2 L=4); tasks only, not review or deploy"}
    end;

# R22: when a milestone's done-when is first reached, from the history; never stored, so a spec corrected back isn't done.
def auto_done($s):
  (.done_when // null) as $dw
  | if $dw == null then null
    elif ($dw | startswith("deployed:")) then (([($s.history // [])[] | select(.what == "deployed" and .stage == $dw[9:]) | .at] | first) // $s.deployed[$dw[9:]].at // null)
    else
      ($dw | phase_rank) as $rp
      | ([($s.history // [])[] | . as $h | ($h.to // (if $h.what == "deployed" then "deployed" else null end)) as $to
          | select($to != null and $to != "closed" and ($to | phase_rank) >= $rp) | $h.at] | first) as $at
      | if $dw == "closed" then (if $s.phase == "closed" then ([($s.history // [])[] | select(.to == "closed") | .at] | first) else null end)
        elif $at == null then null
        elif $s.phase == "closed" or ($s.phase | phase_rank) >= $rp then $at
        else null end
    end;

def milestone_view($tasks; $tp; $today; $mask; $s):
  . as $m
  | auto_done($s) as $auto
  | ($m.done_at // $auto) as $done_at
  | ([$tasks[] | select((.milestones // []) | index($m.id)) | .id]) as $marked
  | closure($tasks; $marked) as $req
  | ([$tasks[] | select(.id as $i | $req | index($i))]) as $all
  | ($all | map(select(.eff != "done"))) as $left
  | ($left | map(.size | pts) | add // 0) as $points
  | ($left | map(select(.eff == "blocked") | .id)) as $blockers
  | ($left | map(select(.status == "blocked") | .id)) as $hb
  | (if $done_at or ($marked | length) == 0 or ($left | length) == 0 or ($tp.ok | not) then null
     else (($points / $tp.per_day) | ceil) as $d
       | (($today + "T00:00:00Z" | fromdateiso8601) / 86400 | floor) as $e
       | {days: $d, date: ((if $mask then workdays_walk($mask; $e; $d) else $e + $d end) * 86400 | strftime("%Y-%m-%d"))} end) as $fc
  | $m + {done_at: $done_at} + (if $m.done_at == null and $auto != null then {auto_done_at: $auto} else {} end)
    + (if $done_at == null then {} elif $m.done_at then (if $m.done_when then {done_by: "mark"} else {} end)
       else {done_by: (if ($m.done_when | startswith("deployed:")) then "stage" else "phase" end)} end)
    + (if ($hb | length) > 0 then {hand_blocked: $hb} else {} end)
    + {
      tasks: ($all | map(.id)), left: ($left | map(.id)), points_left: $points, blockers: $blockers,
      critical: chain($left), forecast: $fc,
      state: (if $done_at then "done"
              elif $m.target and $m.target < $today then "missed"
              elif ($marked | length) > 0 and ($left | length) == 0 then "tasks-done"
              elif $m.target and ($hb | length) > 0 then "at-risk"
              elif $fc != null and $m.target and $fc.date > $m.target then "at-risk"
              elif $fc != null and $m.target then "on-track"
              else "unknown" end)
    };

# ---- Which tasks.md items a task stands for, and which tasks are built from the backlog ----------
def task_boxes($boxes):
  . as $t
  | if ($t.tasks_md | type) == "array" then $boxes | map(select(.key as $k | $t.tasks_md | index($k) != null))
    else $boxes | map(select(.key == $t.id)) end;
# R21: {id, b, spec} when every unticked item (or the goal, with no item) ends in (B-<n>) and that entry is open or
# specced; spec is null while it is only open. One untagged item is still work to start from here.
def backlog_row($boxes; $backlog):
  . as $t
  | task_boxes($boxes)
  | (if length > 0 then map(select(.checked | not) | .text) else [$t.goal // ""] end)
  | map((capture("\\((?<b>B-[0-9]+)\\)\\s*$") // {b: ""}) | .b as $b | {b: $b, st: ($backlog[$b].status // "")})
  | select(length > 0 and all(.st == "open" or (.st | startswith("specced "))))
  | map({id: $t.id, b, spec: (if .st == "open" then null else .st[8:] end)})
  | (map(select(.spec)) + .)[0];

# ---- The single next action, and who owns it -----------------------------------------------------
def next_action($s; $open; $theirs; $tasks; $ready; $rows; $files; $review; $evidence; $names):
  ($s.slug) as $slug
  | ($ready | map(select(.id as $id | $rows | all(.id != $id)))) as $start
  | ($tasks | map(select(.eff == "in_progress"))) as $doing
  | ($tasks | map(select(.eff == "blocked"))) as $blocked
  | (($tasks | length) > 0 and ($tasks | all(.eff == "done"))) as $alldone
  | ($review.first | ascii_downcase) as $rv
  | if $s.phase == "closed" then {owner: "nobody", action: "closed", plain: "Closed."}
    elif ($open | length) > 0 then
      {owner: "you", action: "/decide \($slug) (\($open | length) open, first \($open[0].id))",
       plain: "Waiting on \($open | length) decision\(if ($open | length) == 1 then "" else "s" end) from me."}
    # R13: from hand-off on, --check flags an open entry, so say whose answer it waits on rather than "open the PR".
    elif ($theirs | length) > 0 and ($s.phase | phase_rank) >= 6 then
      {owner: "you", action: "get \($theirs[0].id) answered by \($theirs[0].ask)", plain: "Waiting on \($theirs[0].ask) for \($theirs[0].id)."}
    elif $s.phase == "drafting" then
      (if ($files.requirements and $files.design and $files.tasks) then
         {owner: "you", action: "read the spec and approve it (then: kit-status mark \($slug) approved)", plain: "Spec is written and waiting on my approval."}
       else {owner: "agent", action: "/\($names.spec) \($slug) (finish the spec)", plain: "Finish writing the spec."} end)
    elif $s.phase == "approved" then {owner: "agent", action: "/\($names.ship) \($slug) (plan it)", plain: "Plan the work."}
    # A phase past in-progress with unfinished tasks is wrong (--check says so); the work still comes first.
    elif $s.phase == "planned" or $s.phase == "in-progress"
         or (($s.phase | IN("review", "verified", "handoff")) and ($tasks | length) > 0 and ($alldone | not)) then
      (if $alldone then {owner: "agent", action: "/\($names.ship) \($slug) (integrate, then review)", plain: "Integrate the work and start review."}
       elif ($start | length) > 0 then {owner: "agent", action: "/\($names.ship) \($slug) (start \($start | map(.id) | join(", ")))", plain: "Continue with \($start[0].goal)."}
       elif ($doing | length) > 0 then {owner: "agent", action: "finish \($doing | map(.id) | join(", "))", plain: "Finish \($doing[0].goal)."}
       elif ($blocked | length) > 0 then {owner: "you", action: "unblock \($blocked[0].id): \($blocked[0].reason // "waiting on a decision")", plain: "Clear a blocker: \($blocked[0].reason // "waiting on a decision")."}
       # Something is ready but none of it is startable here: every ready task is a backlog row.
       elif ($ready | length) > 0 then
         (($rows | map(select(.spec)))[0]) as $next
         | {owner: "agent", action: "\($slug): \($rows | length) rows in the backlog\(if $next then "; next: \($next.b) specced in \($next.spec)" else "" end)",
            plain: "Nothing to start here: the ready work is in the backlog."}
       else {owner: "agent", action: "/\($names.ship) \($slug)", plain: "Continue the work."} end)
    elif $s.phase == "review" then
      (if ($rv | test("^fix-needed")) then {owner: "agent", action: "/\($names.ship) \($slug) (fix the confirmed findings, re-review)", plain: "Fix what review found."}
       elif ($rv | test("^spec-question")) then {owner: "you", action: "answer the reviewer's spec question: \($review.path)", plain: "Answer a question from review."}
       elif ($rv | test("^approve")) then {owner: "agent", action: "/\($names.ship) \($slug) (run \($names.verifier))", plain: "Run final verification."}
       else {owner: "agent", action: "/\($names.ship) \($slug) (run \($names.reviewer))", plain: "Finish review."} end)
    elif $s.phase == "verified" then
      (if ($evidence.first | test("^NOT READY")) then {owner: "agent", action: "fix what the verifier found: \($evidence.first)", plain: "Fix what final verification found."}
       else {owner: "agent", action: "/\($names.ship) \($slug) (hand off)", plain: "Prepare the hand-off."} end)
    elif $s.phase == "handoff" then
      {owner: "you", action: "review \($evidence.path), push and open the PR, then: kit-status mark \($slug) pr-open", plain: "Review the work and open the pull request."}
    elif $s.phase == "pr-open" then {owner: "you", action: "merge the PR, then: kit-status mark \($slug) merged", plain: "Get the pull request reviewed and merged."}
    elif $s.phase == "merged" or $s.phase == "deployed" then
      (($s.stages - ($s.deployed | keys)) as $todo
       | if ($todo | length) > 0 then {owner: "you", action: "deploy to \($todo[0]), then: kit-status mark \($slug) deployed \($todo[0])", plain: "Deploy to \($todo[0])."}
         elif ($s.stages | length) > 0 then {owner: "you", action: "kit-status mark \($slug) closed", plain: "Deployed everywhere planned."}
         else {owner: "you", action: "deploy, then kit-status mark \($slug) deployed <stage>; or kit-status mark \($slug) closed", plain: "Deploy it."} end)
    else {owner: "agent", action: "/\($names.ship) \($slug)", plain: "Continue the work."} end;

# ---- The view ------------------------------------------------------------------------------------
def view:
  . as $i | $i.status as $s
  | ($i.now | fromdateiso8601) as $nowe
  | ($s.tasks | topo) as $ts0
  # No plan yet: tasks.md's checkboxes are the task list. They carry no size or times, so no forecast.
  | (if ($ts0 | length) > 0 then $ts0
     else $i.boxes | to_entries | map({id: (.value.key // "box\(.key + 1)"), goal: .value.text, size: null, deps: [], milestones: [],
            status: (if .value.checked then "done" else "pending" end), reason: null, owner: null, branch: null,
            started: null, finished: null, source: "tasks.md"})
     end) as $raw
  | ($i.decisions | ranked($raw) | sort_by(.rank, .num)) as $decs
  | ($decs | map(select(.status == "open"))) as $open
  | ($i.boxes | map(select(.key))) as $boxes
  | ($raw | map(. as $t
      | ($t | task_boxes($boxes)) as $box
      | (if ($t.tasks_md | type) == "array" then (($t.tasks_md | length) > 0 and ($t.tasks_md | all(. as $k | $boxes | any(.key == $k and .checked)))) else ($box | any(.checked)) end) as $ticked
      | ($open | map(select(.blocks | index($t.id)) | .id)) as $waiting
      | $t + {ticked: $ticked, has_box: (($box | length) > 0), waiting: $waiting,
              external: (($t.source == "tasks.md" and $t.status == "done") or ($t.status != "done" and $ticked)),
              eff: (if $t.status == "done" or $ticked then "done"
                    elif $t.status == "blocked" then "blocked"
                    elif $t.status == "in_progress" then "in_progress"
                    elif ($waiting | length) > 0 then "blocked"
                    else "pending" end)})) as $tasks
  | ($tasks | map(select(.eff == "done") | .id)) as $doneids
  | ($tasks | map(select(.eff == "pending" and (((.deps // []) - $doneids) | length == 0)))) as $ready
  | ($tasks | map(select(.eff != "done") | backlog_row($boxes; $i.backlog))) as $rows
  | throughput($i.history; $i.now; $i.workdays; $i.workdays_raw) as $tp
  | ($s.milestones | map(milestone_view($tasks; $tp; $i.today; $i.workdays; $s + {history: ($s.history // [])}))) as $ms
  | ($ms | map(select(.state != "done")) | sort_by(.target // "9999")) as $upcoming
  | ([($s.updated | fromdateiso8601), ($i.git.last_commit // 0)] | max | if . > $nowe then $nowe else . end) as $last
  | (($nowe / 86400 | floor) - ($last / 86400 | floor)) as $agod
  | $s + {
      title: (if ($s.title // "") != "" then $s.title else ($s.slug | gsub("[-_]"; " ")) end),
      tasks: $tasks, ready: ($ready | map(.id)),
      decisions: $decs, open_decisions: $open,
      milestones: $ms, next_milestone: ($upcoming[0] // null),
      critical: chain($tasks | map(select(.eff != "done"))),
      throughput: $tp,
      counts: {total: ($tasks | length),
               done: ($doneids | length),
               in_progress: ($tasks | map(select(.eff == "in_progress")) | length),
               blocked: ($tasks | map(select(.eff == "blocked")) | length),
               pending: ($tasks | map(select(.eff == "pending")) | length),
               external: ($tasks | map(select(.external)) | length),
               unmatched_ticked: (if ($ts0 | length) > 0
                 then ($ts0 | map(select((.tasks_md | type) != "array") | .id)) as $plain | ($ts0 | map(.tasks_md // []) | add // []) as $mapped
                      | ($i.boxes | map(select(.checked and (.key as $k | ($plain | index($k)) == null and ($mapped | index($k)) == null))) | length)
                 else 0 end)},
      last_activity: (if $agod <= 0 then "today" elif $agod == 1 then "yesterday" else "\($agod) days ago" end),
      active: (if $s.phase == "closed" then false
               elif ($s.phase == "merged" or $s.phase == "deployed") and ($s.stages | length) > 0 and (($s.stages - ($s.deployed | keys)) | length) == 0 then false
               else true end),
      next: next_action($s; ($open | map(select(.ask == null))); ($open | map(select(.ask != null))); $tasks; $ready; $rows; $i.files; $i.review; $i.evidence; $i.names),
      review: $i.review, evidence: $i.evidence, files: $i.files, metrics_rows: $i.metrics_rows
    }
  # The caveat after `READY —` in the evidence; the key is there only when there is one (the fixtures pin the view's keys).
  | . + (if ($s.phase | IN("verified", "handoff", "pr-open"))
         then ($i.evidence.first // "" | capture("^READY +(--|—|–|-) *(?<q>.+)$") | {ready_qualifier: .q}) // {}
         else {} end)
  # Mapped tasks naming an item that isn't a box in tasks.md; the key is there only when there are some.
  | . + (([$ts0[] | select((.tasks_md | type) == "array") | . as $t | $t.tasks_md[] | select(. as $k | ($boxes | map(.key) | index($k)) == null) | {task: $t.id, item: .}]) as $mb
         | if ($i.files.tasks // false) and ($mb | length) > 0 then {missing_boxes: $mb} else {} end);
