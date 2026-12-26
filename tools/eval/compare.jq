# Judges two sweeps' result files (core-0-10-0-measure R22 to R25, by core-0-10-0 D-3 A).
# Input: none (-n); $b and $a are the two files' raw text (--rawfile), before and after. $bl and $al are their labels,
# $rule is diet or briefs. Output: {error} or {lines, drop}. A bad value is never repeated: it could hold anything.
#
# The result file, .agent/eval/<label>.json, as `run` writes it. Every field is required and others are ignored. Every
# number is a JSON number from 0 to 1e12; "whole" also means an integer.
#   schema         1
#   label          the file's own name without .json: [a-z0-9][a-z0-9.-]{0,63}
#   core_commit, harness_commit   40 lowercase hex
#   tasks_sum      64 lowercase hex
#   cli_version    one line, [A-Za-z0-9 ().+_-], at most 80, without a verdict word
#   models         model ids, at least one, all different; an id may end in [1m]
#   tasks          task ids [a-z0-9][a-z0-9-]{0,63}, at least one, all different
#   text_bytes, tries   whole, 1 or more
#   spent_usd      0 or more
#   records        one object for each task and try run so far, none twice:
#     task         one of tasks
#     try          whole, 1 to tries
#     state        passed, failed or not-run
#     check        [a-z0-9-]{1,40} when failed, null when passed, anything when not-run
#     usd          0 or more
#     seconds, start_tokens, peak_tokens, tool_result_tokens   whole, 0 or more
#     models       as models above and only ids listed there; [] is allowed when not-run

def whole(lo): type == "number" and . >= lo and . <= 1e12 and . == floor;
def money: type == "number" and . >= 0 and . <= 1e12;
def id(re): type == "string" and test("\\A(?:" + re + ")\\z");
def ids(re): type == "array" and length > 0 and all(.[]; id(re)) and (unique | length) == length;
def model: "[A-Za-z0-9][A-Za-z0-9._:/@-]{0,79}(\\[[a-z0-9]{1,8}\\])?";
def need(ok; what): if ok then . else error("\(what) is missing or not valid") end;

def valid($l):
  need(type == "object"; "the document")
  | need(.schema == 1; "schema")
  | need(.label == $l; "label")
  | need(.core_commit | id("[0-9a-f]{40}"); "core_commit")
  | need(.harness_commit | id("[0-9a-f]{40}"); "harness_commit")
  | need(.tasks_sum | id("[0-9a-f]{64}"); "tasks_sum")
  | need(.cli_version | id("[A-Za-z0-9][A-Za-z0-9 ().+_-]{0,79}") and (test("KEEP|DROP") | not); "cli_version")
  | need(.models | ids(model); "models")
  | need(.tasks | ids("[a-z0-9][a-z0-9-]{0,63}"); "tasks")
  | need(.text_bytes | whole(1); "text_bytes")
  | need(.tries | whole(1); "tries")
  | need(.spent_usd | money; "spent_usd")
  | need(.records | type == "array"; "records")
  | . as $d
  | reduce (.records | to_entries[]) as {key: $i, value: $r} (.;
      need($r | type == "object"; "record \($i + 1)")
      | need($r.task | type == "string" and IN($d.tasks[]); "record \($i + 1): task")
      | need($r.try | whole(1) and . <= $d.tries; "record \($i + 1): try")
      | need($r.state | type == "string" and IN("passed", "failed", "not-run"); "record \($i + 1): state")
      | need($r | has("check") and (if .state == "failed" then .check | id("[a-z0-9-]{1,40}")
          elif .state == "passed" then .check == null else true end); "record \($i + 1): check")
      | need($r.usd | money; "record \($i + 1): usd")
      | reduce ("seconds", "start_tokens", "peak_tokens", "tool_result_tokens") as $f (.;
          need($r[$f] | whole(0); "record \($i + 1): \($f)"))
      # An id the sweep doesn't list would hide a model change from the comparison of the two lists.
      | need($r | (.state == "not-run" and .models == []) or ((.models | ids(model)) and .models - $d.models == []);
          "record \($i + 1): models"))
  | need((.records | map([.task, .try]) | unique | length) == (.records | length); "a record given twice: records");

def load($text; $l): try ($text | fromjson | valid($l)) catch
  error("\($l): " + (if type == "string" and endswith("is missing or not valid") then . else "not one JSON document" end));

# From the records, never a stored flag.
def complete($l):
  if (.records | length) != (.tasks | length) * .tries or any(.records[]; .state == "not-run")
  then error("\($l) is incomplete: \([.records[] | select(.state != "not-run")] | length) of \((.tasks | length) * .tries) tries finished")
  else . end;

# Nearest rank.
def median: sort | .[((length + 1) / 2 | floor) - 1];
# Money is compared in whole millionths of a dollar, so binary fractions can't move a limit.
def micro: . * 1e6 | round;
def stats: . as $d | .tasks | map(. as $t | [$d.records[] | select(.task == $t)]
  | { key: $t, value: { passes: (map(select(.state == "passed")) | length), usd: (map(.usd | micro) | median),
      start: (map(.start_tokens) | median), tool: (map(.tool_result_tokens) | median) } }) | from_entries;
def total: [.[]] | { passes: (map(.passes) | add), usd: (map(.usd) | median), start: (map(.start) | median),
  tool: (map(.tool) | median) };

def dollars: tostring | if length < 7 then "0" * (7 - length) + . else . end | .[:-6] + "." + .[-6:];
def pad(n): tostring | . + (" " * ([n - length, 0] | max) // "");
def row(name; cells): (name | pad(16)) + " " + (cells | map(pad(11)) | join(" "));
def line(name; $x; $y):
  row(name; [$x.passes, $y.passes, ($x.usd | dollars), ($y.usd | dollars), $x.start, $y.start, $x.tool, $y.tool]);

try (
  (load($b; $bl) | complete($bl)) as $x | (load($a; $al) | complete($al)) as $y
  | if ($x.tasks | sort) != ($y.tasks | sort) then error("the sweeps ran different tasks")
    elif $x.tries != $y.tries then error("the sweeps have different numbers of tries")
    elif $x.tasks_sum != $y.tasks_sum then error("the tasks' checksum differs")
    elif ($x.models | sort) != ($y.models | sort) then error("the sweeps used different models") else . end
  | ($x | stats) as $xs | ($y | stats) as $ys | ($xs | total) as $xt | ($ys | total) as $yt
  # Each rule stands alone, so that every one that failed is named.
  | [ (if $yt.passes < $xt.passes - 2 then "rule 1 (passes fell from \($xt.passes) to \($yt.passes))" else empty end),
      ([$x.tasks[] | select($x.tries == 3 and $xs[.].passes == 3 and $ys[.].passes <= 1)]
        | if length > 0 then "rule 2 (from 3 of 3 to 1 or none: \(join(", ")))" else empty end),
      (if $rule == "diet" and $y.text_bytes * 10 > $x.text_bytes * 7
        then "rule 3 (the text went from \($x.text_bytes) to \($y.text_bytes) bytes, less than 30% smaller)" else empty end),
      # Nothing is 10% cheaper than free.
      (if $rule == "briefs" and ($xt.usd == 0 or $yt.usd * 10 > $xt.usd * 9) and $yt.passes < $xt.passes + 3
        then "rule 4 (median cost not 10% lower, and fewer than 3 more passes)" else empty end)
    ] as $failed
  | { drop: ($failed | length > 0),
      lines: ([ "\($bl) (before) and \($al) (after); medians a task, before then after",
        row("task"; ["passes", "", "cost $", "", "start tok", "", "tool tok", ""]),
        ($x.tasks[] as $t | line($t; $xs[$t]; $ys[$t])), line("total"; $xt; $yt),
        (if $failed == [] then "KEEP" else "DROP: " + ($failed | join("; ")) end),
        (if $x.cli_version != $y.cli_version
          then "warning: the CLI version differs: \($x.cli_version), then \($y.cli_version)" else empty end),
        (if ($x.tasks | length) != 10 or $x.tries != 3
          then "note: the limits were set for 30 tries, ten tasks by three" else empty end),
        "30 tries show a clear loss, not a small one." ]) }
) catch { error: . }
