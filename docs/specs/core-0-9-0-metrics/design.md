# core-0-9-0-metrics: design

## Components

### `lib/metrics/history.sh` (new): the readers, shared by both commands

One function, `km_history <main checkout> [since]`, prints one JSON document on stdout:

```json
{ "runs":     [ { "id", "date" (from `created`), "campaign", "stage" (from `campaign`: null or {name, stage}), "tasks": [ {"size","status","attempts","parked_kind","minutes"} ],
                  "spent_usd", "used_seconds", "limit7": {"first","last"} | null, "models": { "<id>": {tokens, usd} } } ],
  "attended": [ { "date", "usd", "models": { "<id>": {tokens, usd} } } ],
  "metrics":  [ { "spec", "findings", "review_minutes", "escaped_defects" } ],
  "skipped":  { "runs": n, "streams": n, "transcripts": n, "metrics": n },
  "unrecognised": [ "<source>" ] }
```

- **Run files:** `find <main>/.agent/hawthorne -maxdepth 1 -name 'run-*.json' -print0` (never a glob; AGENTS.md
  Traps), each fed to jq on stdin. A file that isn't an object with `tasks` (array), `spent_usd` and `used_seconds`
  (numbers) is skipped and counted. A task's minutes come from `started` and `finished` (ISO times, jq `fromdateiso8601`),
  only for `status == "done"`.
- **Streams:** `stream-<id>.jsonl` beside each run. jq reads it with `-R 'fromjson?'`, keeping `type == "result"` events
  (last per `session_id`; `modelUsage` numbers only) and `rate_limit_event` (the first and last
  `rate_limit_info.unifiedWindows.seven_day.utilization`, a fraction from 0 to 1). A line that doesn't parse is skipped silently (streams end mid-line on a
  crash); a result event missing the numeric fields counts as skipped.
- **Transcripts:** under `${KIT_METRICS_TRANSCRIPTS:-$HOME/.claude/projects}`, the project directories whose name is
  Claude Code's encoding of the main checkout's path (every character outside `[A-Za-z0-9]` becomes `-`), of a path in
  `git worktree list --porcelain`, or that name followed by `--claude-worktrees-` (worktrees already removed). Exact
  names only, never a bare prefix, so `…-agent-kit-core-old` doesn't match `…-agent-kit-core`. In each `*.jsonl` there
  (listed with `find -print0`), `grep -F '"type":"cost-state"'` selects the lines (R6), and jq keeps the last one per
  file: `sessionId` (used only to drop sessions that a stream also has, R5, never printed), `startTime` (epoch milliseconds) as the date,
  `totalCostUSD` and `modelUsage` numbers. Subagent transcripts (`<session>/subagents/`) are not read: the parent's
  `cost-state` includes them.
- **METRICS_FILE:** read with jq `-R` (split on commas). A row whose field count isn't the header's is skipped and counted
  (INBOX.md's drifted rows).
- `unrecognised` lists a source that had at least one file and no readable record (R4).

Only JSON numbers count (a numeric string is unreadable, R4), and each passes a finite and magnitude check (`isinfinite | not`, `isnan | not`, and a bound, since jq 1.7 clamps `1e400` to a finite value). Nothing
leaves the readers as a bash variable used in arithmetic (R3). Text fields kept: slug, campaign and stage names from run
files (this repo's own state), model ids matching `^[A-Za-z0-9._:-]{1,80}$` (others become `other`), dates. Nothing
else from a transcript or stream is copied (R2).

### `lib/metrics/report.jq` (new) and `bin/kit-metrics report`

`bin/kit-metrics` parses `report [--since D] [--json]`, finds the root as `log` and `show` do, calls `km_history`, and
pipes it into `report.jq` (`--arg json`). Percentiles use nearest-rank on sorted values. The markdown is plain tables,
one per R7 section. Exit 3 when `unrecognised` is non-empty, after printing (R4). The header grows by the `report` line
and the exit-3 line, and AGENTS.md's `kit-metrics` range moves with it.

### `lib/status/estimate.jq` (new) and `kit-status estimate`

`bin/kit-status` dispatches `estimate` before the slug fallthrough (`*) cmd_detail`). The spec's tasks come from
`view_json` (sizes, done or not), the open decisions from the spec's log (`dec_parse`, as `decision list --open`), and
history from `km_history`, all fed to `estimate.jq` on stdin as one object (never `--argjson`, AGENTS.md Traps).
`--budget` is parsed with the same rules as `hw_seconds` (a copy in `lib/status/`, since kit-status doesn't source
Hawthorne's libraries; a test holds the two equal on the same inputs).

Arithmetic, all in jq:
- per-size task minutes: p25 and p75 over history's done tasks of that size; a size with no history uses the M figures
  scaled by the forecast's points (S=1, M=2, L=4), and the output says so;
- serial ratio: the median over runs of (sum of task minutes) / (used_seconds / 60);
- Hawthorne time: sum over tasks left of the size's p25 (and p75), divided by the ratio;
- $: p25 and p75 over runs of `spent_usd / done tasks` (runs with a done task), times the tasks left;
- seven-day share: p25 and p75 over runs of `limit7.last - limit7.first`, times the nights;
- too little history: fewer than 5 done tasks or fewer than 3 runs (R14), mirroring the forecast's 5 over 3.

## State machine

None: both commands are read-only and keep no state.

## Failure modes

| case | behaviour |
|---|---|
| no `.agent/hawthorne` | runs empty; report says "no Hawthorne runs yet"; estimate "too little history" |
| transcripts root missing | attended empty; not unrecognised |
| a corrupt run file | skipped and counted; the rest still read |
| every run file corrupt | `unrecognised: runs`; report exit 3; estimate prints "too little history" and names it |
| a huge transcript | only `cost-state` lines are parsed (R6) |
| `jq` missing | exit 2 with "jq is required", as kit-status does today |
| a hostile value (`$(…)`, `a[$(…)]`) | a string where a number belongs: skipped (R3) |

## Security and privacy

- Transcripts hold the user's prompts. The readers keep numbers, model ids and dates only (R2). A property test plants
  marker strings in every text field of fixture transcripts and streams, and checks that no output contains them.
- Session ids are used only to de-duplicate and never printed.
- All fixtures are synthetic: hand-written JSON lines shaped like the real events, under `tests/fixtures/metrics/`
  (new files). No real transcript, stream or run file is copied (campaign Scope limits). The reviewer checks the diff
  for transcript text.
- No production action.

## Formal model

None: no concurrency or state over time.
