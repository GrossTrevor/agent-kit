# core-0-9-0-metrics: the metrics report and run estimate

Stage S5 of the campaign `docs/specs/core-0-9-0/campaign.md`: roadmap rows IA-7 (backlog B-21) and IB-10 (backlog
B-22). It depends on no other stage and starts from main (S1 to S4 merged).

No task is +1 review: nothing here changes a guard, a hook, the overlay or the installer.

Decisions, in `decisions.md` (all decided by the user at the 2026-12-21 check-in):
- D-1 A: the run estimate is `kit-status estimate <slug>`, beside the forecast.
- D-2 A: the report is markdown tables on stdout, with `--json` carrying the same numbers.
- D-3 A: history is this repo's only (main checkout and its worktrees); the fallback to other repos goes to the backlog.

## Context

- **IA-7 (INBOX.md 7).** `kit-metrics` logs one row per shipped spec and `show` prints them (`bin/kit-metrics`). No
  one can see what a night, a task or a session cost, or how long a task of each size takes, without reading run files
  by hand. The data is already on disk: Hawthorne's run files keep each task's size, start, finish, attempts and parked
  state, and each run's `spent_usd` and `used_seconds`. Each run's `stream-<run>.jsonl` holds result events (`modelUsage`
  per model: tokens and `costUSD`) and `rate_limit_event` lines (five-hour and seven-day utilization). Claude Code's
  session transcripts hold `cost-state` lines (`totalCostUSD`, `modelUsage`) for attended work.
- **IB-10 (INBOX-2 10).** Planners work out stage hours by hand, and nothing says what a spec will cost or which run mode
  fits it. The kit-status forecast gives dates only (`lib/status/view.jq`, 5 tasks over 3 days minimum). INBOX-2 10
  measured 163 tasks over 30 nights on this machine: per-size task times, about $18 fixed plus $2 a task per night, and
  task time over night time of about 0.65 (mostly serial).
- **Transcripts hold real conversation text** (campaign Risks, Scope limits). The readers keep numbers only, and tests use
  synthetic fixtures only.
- **Run-file values are untrusted input** (B-180, S4): a value reaching bash arithmetic can run a command. Every number
  here is computed in jq.

The users are the user, who chooses a run mode and watches spend, and the check-in and planning skills, which can quote
the estimate (wiring it into skills is out of scope; see below).

## Requirements

### The history readers (shared)

R1. WHEN `kit-metrics report` or `kit-status estimate` runs THE readers SHALL read only: the Hawthorne run files in the main checkout (or
the workspace root) and their `stream-<run>.jsonl`, `METRICS_FILE`, and the Claude
Code transcripts whose project directory belongs to this repo's main checkout or one of its linked worktrees, under
`$KIT_METRICS_TRANSCRIPTS` when set, else `$HOME/.claude/projects`.

R2. [PROPERTY] THE readers SHALL keep from transcripts and streams only numbers, model ids, timestamps and event types.
No output of either command SHALL contain any other text from a transcript or stream line (message content, prompts,
tool input or output, titles, file paths, session ids), whatever that text holds.

R3. [PROPERTY] No value read from a run file, stream, transcript or `METRICS_FILE` SHALL reach bash arithmetic, `eval` or
an array subscript. A value such as `a[$(touch x)]`, `$(touch x)` or `1e400` SHALL never run a command, and it SHALL
count as unreadable.

R4. WHEN a run file, stream line or transcript line doesn't have the fields a reader needs, of the right types, THE
reader SHALL skip it and count it, and the output SHALL name each source with a count of what was skipped. IF a source
has files but nothing in them could be read THEN the output SHALL say that source's format wasn't recognised, and
`kit-metrics report` SHALL exit 3.

R5. THE readers SHALL count a session once: a transcript whose session id appears in a stream file SHALL count as part of
that Hawthorne run, not as attended work, and a stream's session SHALL count by its last result event (as
`lib/hawthorne/session.sh` totals `spent_usd`).

R6. THE readers SHALL read a transcript by first selecting its `cost-state` lines with a fixed-string match, so a large
transcript is not parsed in full.

### kit-metrics report (IA-7)

R7. WHEN the user runs `kit-metrics report [--since <YYYY-MM-DD>] [--json]` THE command SHALL print, without writing
anything, these sections in this order, each limited to data on or after `--since` when given:
  1. **Hawthorne runs:** one row per run (date, campaign and stage when set, tasks done of total, parked, $ spent, hours
     used, $ per finished task, seven-day limit used during the run), then totals.
  2. **Tasks by size:** for S, M and L, the number finished and the p50 and p90 minutes from start to finish, the parked
     share by `parked.kind`, and the share of tasks that took more than one attempt.
  3. **Tokens and cost by model:** input, output, cache-read and cache-write tokens and $ per model, from streams and
     transcripts, with the cache-hit ratio (cache-read over all input tokens).
  4. **Attended sessions:** the number of sessions, total and median $ per session, by month.
  5. **Reviews:** per spec in `METRICS_FILE`, the confirmed review findings, and `review_minutes` and `escaped_defects`
     shown as "not recorded" when empty.
  6. **Unreadable:** R4's counts, or "none".

R8. WHEN `--json` is given THE command SHALL print one JSON object with one key per section and the same numbers, and
nothing else on stdout.

R9. WHEN a section has no data THE command SHALL say so in that section ("no Hawthorne runs yet"), and exit 0.

R10. IF `--since` isn't a valid `YYYY-MM-DD` date, or an unknown flag or argument is given, THEN `kit-metrics report`
SHALL exit 2 and print nothing on stdout. Outside a kit-enabled repo it SHALL exit 1, as `log` and `show` do.

R11. `kit-metrics log` and `kit-metrics show` SHALL behave exactly as in 0.8.3, and `METRICS_FILE`'s columns SHALL not
change.

### kit-status estimate (IB-10)

R12. WHEN the user runs `kit-status estimate <slug> [--budget <duration>] [--json]` THE command SHALL print, without
writing anything, an estimate for the spec's tasks not yet done, from plan.md's Task index sizes (tasks.md's tasks
count as M when there is no plan, and the output says so). `--budget` is one night's length, parsed as Hawthorne parses
it (`8h`, `90m`, `1h30m`), default 8h, and the output names it.

R13. THE estimate SHALL give, for each run mode (attended, Hawthorne, Moab):
  - wall-clock time as a p25 to p75 range: Hawthorne's from the per-size task times in history, divided by history's
    median task-time-to-night-time ratio; Moab's as Hawthorne's, with the number of nights (Hawthorne time over the
    budget, rounded up); attended's as "not estimated" with the reason (attended wall time isn't measured);
  - cost as a p25 to p75 $ range, from history's $ per finished task across runs times the tasks left;
  - the seven-day limit share as a range, from history's per-night utilization change, labelled as a lower bound for
    this plan.

R14. [PROPERTY] Every number the estimate prints SHALL sit under a basis line, "based on <n> finished tasks over <m>
nights in this repo, <first date> to <last date>". WHEN history has fewer than 5 finished tasks or fewer than 3 runs
THE estimate SHALL print "too little history" with the counts and the threshold, and no time, $ or limit figure.

R15. THE estimate SHALL recommend one mode, with its reason, by the first rule that applies:
  1. the spec has an open decision in its log → attended, after `/decide <slug>`;
  2. 3 or fewer tasks left, none of them L → attended (a night's fixed cost doesn't pay off);
  3. the Hawthorne time's p75 fits within the budget → Hawthorne;
  4. otherwise → Moab, with the number of stages.
  Rules 1 and 2 apply with too little history; rules 3 and 4 then give "Hawthorne or Moab: too little history to say".

R16. IF the slug has no spec directory, or the spec has no task left, THEN `kit-status estimate` SHALL say so: exit 2
for no spec, and exit 0 with "nothing left to estimate" for no task left. A bad `--budget` or an unknown flag SHALL exit 2.

R17. WHEN `--json` is given THE estimate SHALL print one JSON object (basis, per-mode figures, recommendation and
reason) and nothing else on stdout. `KIT_STATUS_NOW` SHALL fix the clock, as for the forecast.

### Help, docs, compatibility

R18. `kit-metrics --help` and `kit-status --help` SHALL list the new verbs, and AGENTS.md's `--help` ranges for both SHALL
match their headers (the locked `tests/test-metrics.sh` and `tests/test-release-files.sh` check this).

R19. With nothing else changed, every locked test SHALL pass unchanged on both mock kits. No adapter key is added (a new
key would need a locked fixture edit).

## What changes

- New: `lib/metrics/` (readers: run files, streams, transcripts; the report's jq), `lib/status/estimate.jq`, and new
  test files with synthetic fixtures under `tests/fixtures/metrics/` (new files only).
- Changed: `bin/kit-metrics` (the `report` verb and header), `bin/kit-status` (the `estimate` verb and header),
  `lib/status/` (dispatch only), `AGENTS.md` (the two `--help` ranges), `README.md`'s kit-metrics and kit-status lines.
- Must not change: `kit-metrics log`/`show`, `METRICS_FILE`'s columns, the kit-status forecast, any hook, guard, Hawthorne
  or Moab script, any `agents/*.md` or `skills/*/SKILL.md` source, any locked test, fixture or mock line.

## Out of scope

- Calling the estimate from the planner, `/hawthorne prep` (pre-filling `--budget`/`--max-usd`) or `/moab plan`: those are
  pinned skill and agent sources. It belongs with IB-8 (mode entry, v0.10.0). Filed in the backlog at approval.
- New instrumentation: verify step history (`.agent/metrics/verify.tsv`) and Stop gate logging (INBOX.md 7, metrics 5 and
  6). The Stop gate is a hook (+1 review); a later spec.
- Filling or dropping `review_minutes` and `escaped_defects`; reading attended cost into `kit-metrics log`: both change
  the locked `METRICS_FILE` contract.
- Codex sessions (`~/.codex/sessions`); an HTML report or a published artifact (D-2); history from other repos (D-3).
- Moab preflight checking the weekly limit (INBOX-2 10's last open decision).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-21 |
| M2 | S5 merged on main after its review | 2026-12-23 |
