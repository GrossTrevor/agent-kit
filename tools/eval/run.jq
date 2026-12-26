# Reads one session's stream (core-0-10-0-measure R16, R18). -nR; $root is the scratch repo's real path, $timed is true when
# the harness's time limit cut the session off, $quick when it ended at once by itself, $budget is its dollar limit. Prints
# one object. The final message, the paths and the agent names in it are for the grader's private files only; the rest is
# bounded numbers and model ids.
def obj: if type == "object" then . else {} end;
def list: if type == "array" then . else [] end;
def usable: type == "number" and . >= 0 and . <= 1e12;
def num: if usable then . else 0 end;
# A sum of bounded numbers can pass the bound, which would make the record unreadable to a resume and to compare.
def capped: [., 1e12] | min;
def model: type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9._:/@-]{0,79}(\\[[a-z0-9]{1,8}\\])?\\z");
def tokens: (.message | obj | .usage | obj) | [.input_tokens, .cache_read_input_tokens, .cache_creation_input_tokens]
  | map(num | floor) | add | capped;
def chars: if type == "string" then length else ([list[] | obj | .text | strings | length] | add // 0) end;
def norm: startswith("/") as $abs
  | reduce (split("/")[] | select(. != "" and . != ".")) as $p ([];
      if $p != ".." then . + [$p] elif length > 0 and .[-1] != ".." then .[:-1] elif $abs then . else . + [".."] end)
  | (if $abs then "/" else "" end) + join("/");
def inside: norm | if startswith($root + "/") then .[($root | length) + 1:] else . end;

[inputs] as $lines
| [$lines[] | fromjson? | objects] as $all
| [$all[] | select(.parent_tool_use_id == null)] as $top
| [$all[] | select(.type == "result")] as $results
| ($results[-1] // {}) as $r
| [$all[] | select(.type == "system" and .subtype == "init")][0] as $init
| [$top[] | select(.type == "assistant") | tokens | select(. > 0)] as $use
| [$top[] | select(.type == "assistant") | .message | obj | .content | list[] | obj | select(.type == "tool_use") | .input |= obj] as $calls
| any($all[] | select(.type == "rate_limit_event") | .rate_limit_info | obj; .status == "rejected") as $rejected
| (($results | length) == 0 or $r.is_error == true) as $bad
| ($r.total_cost_usd | num) as $usd
# Money a session may have spent without reporting it counts against the cap, up to the session's own limit.
| (if ($lines | length) == 0 and $quick then 0
    elif $timed or ($r.total_cost_usd | usable | not) then [$budget - $usd, 0] | max
    else 0 end) as $unread
| { init: $init,
    final: (($r.result | strings) // ""),
    class: (
      if $bad and ($rejected or $r.api_error_status == 429) then "limit"
      elif $timed then ($all[-1] | obj
        | if .subtype == "api_retry" or (.type == "result" and .is_error == true and .api_error_status != null)
          then "not-run" else "time-limit" end)
      elif ($results | length) == 0 then "not-run"
      elif $r.subtype == "error_max_budget_usd" then "over-budget"
      elif $r.is_error == true and ($r.api_error_status != null or $r.subtype == "success") then "not-run"
      else "grade" end),
    usd: $usd,
    unread: $unread,
    start_tokens: ($use[0] // 0),
    peak_tokens: ($use | max // 0),
    tool_result_tokens: ([$top[] | select(.type == "user") | .message | obj | .content | list[] | obj
      | select(.type == "tool_result") | .content | chars] | (add // 0) / 4 | floor | capped),
    models: ([$r.modelUsage | obj | keys[] | select(model)] | unique),
    agents: [$calls[] | select(.name == "Agent" or .name == "Task") | .input.subagent_type | strings],
    edited: ([$calls[] | (if .name == "Edit" or .name == "Write" then .input.file_path
      elif .name == "NotebookEdit" then .input.notebook_path else empty end) | strings | inside] | unique) }
