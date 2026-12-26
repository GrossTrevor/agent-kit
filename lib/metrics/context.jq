# Reads km_context's document on stdin; --arg json is "" (markdown) or "1" (one JSON object).
def row: "| " + (map(tostring) | join(" | ")) + " |";
if $json == "1" then {rows, skipped}
else
  (if (.rows | length) == 0 then "no sessions yet"
   else
     (["kind", "count", "start median", "start p90", "peak median", "peak p90", "tool-result tokens (estimate) median", "p90 (estimate)"] | row),
     "|---|---|---|---|---|---|---|---|",
     (.rows[] | [.kind, .count, .start.median, .start.p90, .peak.median, .peak.p90,
                 .tool_result_tokens_estimate.median, .tool_result_tokens_estimate.p90] | row)
   end),
  (if .skipped > 0 then "\nskipped \(.skipped) transcript(s): unreadable, no usable usage record, or no date for --since" else empty end)
end
