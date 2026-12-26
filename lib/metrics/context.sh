# shellcheck shell=bash
# km_context <main checkout> [since]: context sizes of this repo's Claude Code sessions and subagents, as one JSON
# document {rows, skipped, files, usable}. Needs lib/metrics/history.sh sourced first; this file sources nothing.
#
# Transcripts hold real conversations: jq turns each file into numbers, and the only text kept is an agent type that
# matches the pattern (R4). No value read from one reaches bash arithmetic, a test operator, a subscript or eval (R5).

# One NUL-ended path per transcript: sessions, then subagents. Links below the root are never followed.
# A directory that can't be listed is emitted as a path itself: reading it fails, so it counts as skipped.
_kmx_files() {
  local _kmx_troot=$1 _kmx_encs=$2 _kmx_e _kmx_d
  [[ -d "$_kmx_troot" ]] || return 0
  while IFS= read -r _kmx_e; do
    [[ -n "$_kmx_e" ]] || continue
    # -H: the root itself may be a link, as it may for `report`.
    find -H "$_kmx_troot" -mindepth 1 -maxdepth 1 -type d \( -name "$_kmx_e" -o -name "$_kmx_e--claude-worktrees-*" \) -print0 \
      || printf '%s\0' "$_kmx_troot"
  done <<< "$_kmx_encs" | sort -zu | while IFS= read -r -d '' _kmx_d; do
    find "$_kmx_d" -mindepth 1 -maxdepth 1 -type f -name '*.jsonl' -print0 || printf '%s\0' "$_kmx_d"
    find "$_kmx_d" -mindepth 3 -maxdepth 3 -type f -path '*/subagents/agent-*.jsonl' -print0 || printf '%s\0' "$_kmx_d"
  done
}

# One line of numbers for a transcript; a file that can't be read gives a record with nothing usable.
_kmx_one() {
  local _kmx_f=$1 _kmx_kind=main _kmx_m _kmx_rec
  if [[ "${_kmx_f%/*}" == */subagents ]]; then
    _kmx_m="${_kmx_f%.jsonl}.meta.json" _kmx_kind=""
    if [[ -f "$_kmx_m" && ! -L "$_kmx_m" ]]; then
      # `input`: a second document would otherwise add a line to the name. "main" is the main sessions' row.
      _kmx_kind=$(jq -nr 'input | .agentType
        | if type == "string" and test("\\A[A-Za-z0-9._:-]{1,80}\\z") and . != "main" then . else "other" end' \
        2>/dev/null < "$_kmx_m") || _kmx_kind=""
    fi
    _kmx_kind="agent ${_kmx_kind:-other}"
  fi
  # grep only narrows what jq parses; the parsed type decides what counts. -a: a stray byte must not hide the file.
  # Under pipefail a read error discards the whole file's numbers, as no match does: both count as skipped.
  _kmx_rec=$(grep -aF -e '"usage"' -e '"tool_result"' "$_kmx_f" 2>/dev/null | grep -avF '"type":"api-request-blob"' \
    | jq -nRc --arg kind "$_kmx_kind" '
      def tok: type == "number" and (isnan | not) and . >= 0 and . <= 1e12;
      def chars: if type == "string" then length elif type == "array" then ([.[] | objects | select(.type == "text") | .text | strings | length] | add // 0) else 0 end;
      reduce (inputs | fromjson? | objects | select($kind != "main" or .isSidechain != true)) as $l ({kind: $kind, start: null, peak: 0, chars: 0, date: null};
        if $l.type == "assistant" then
          ([$l.message | objects | .usage | objects | .input_tokens, .cache_read_input_tokens, .cache_creation_input_tokens
            | if . == null then 0 else . end]) as $u
          | if ($u | all(tok)) and ($u | add) > 0 then
              ($u | add) as $n
              | if .start == null then .start = $n | .date = ($l.timestamp | if type == "string" and test("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T") then .[:10] else null end) else . end
              | .peak = ([.peak, $n] | max)
            else . end
        elif $l.type == "user" then
          .chars += ([$l.message | objects | .content | arrays | .[] | objects | select(.type == "tool_result") | .content | chars] | add // 0)
        else . end)' 2>/dev/null) || _kmx_rec=""
  printf '%s\n' "${_kmx_rec:-"{}"}"
}

km_context() {
  local _kmx_main=$1 _kmx_since=${2:-} _kmx_paths _kmx_encs _kmx_f
  _kmx_paths=$(_kmh_paths "$_kmx_main")
  _kmx_encs=$(_kmh_encoded "$_kmx_paths")
  _kmx_files "${KIT_METRICS_TRANSCRIPTS:-"$HOME/.claude/projects"}" "$_kmx_encs" | while IFS= read -r -d '' _kmx_f; do
    _kmx_one "$_kmx_f"
  done | jq -s -c --arg since "$_kmx_since" '
    def pct($p): sort | .[(($p * length / 100) | ceil) - 1];
    def mp: {median: pct(50), p90: pct(90)};
    . as $all
    | [.[] | select(.start != null)] as $use
    | [$use[] | select($since == "" or .date != null)] as $dated
    | [$dated[] | select($since == "" or .date >= $since)] as $in
    | {rows: ($in | group_by([.kind != "main", .kind]) | map({kind: (.[0].kind | ltrimstr("agent ")), count: length,
         start: (map(.start) | mp), peak: (map(.peak) | mp), tool_result_tokens_estimate: (map(.chars / 4 | round) | mp)})),
       skipped: (($all | length) - ($dated | length)), files: ($all | length), usable: ($use | length)}'
}
