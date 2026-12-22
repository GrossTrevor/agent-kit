# core-0-9-0-metrics: release notes

The CHANGELOG lines and MIGRATION text for release 0.9.0 (S9 owns CHANGELOG.md, VERSION and MIGRATION.md; this stage already changed seven lines of README.md for the two verbs), the
test files and the known limits. Built from requirements.md (R1-R19), plan.md's "Defaults taken", D-1 A, D-2 A, D-3 A and
the code on the stage branch. It closes IA-7 (B-21) and IB-10 (B-22).

## CHANGELOG lines

Two read-only verbs read this repo's Hawthorne run files and streams, `METRICS_FILE` and Claude Code transcripts. Neither
writes anything. `kit-metrics log` and `show` are byte for byte as in 0.8.3 (R11).

**New: `kit-metrics report [--since D] [--json]` (IA-7; R1 to R11)**
- Prints six sections as markdown tables: `## Hawthorne runs`, `## Tasks by size`, `## Tokens and cost by model`,
  `## Attended sessions`, `## Reviews` and `## Unreadable`. `--json` prints one object with the keys `runs`, `sizes`, `models`,
  `attended`, `reviews` and `unreadable`, with the same numbers (D-2 A). An empty section prints a "no ... yet" line.
- `--since D` (`YYYY-MM-DD`) drops runs by their `created` date, attended sessions by their start date and `METRICS_FILE` rows
  by their `date`. A bad date, an unknown flag or an extra argument exits 2 with nothing on stdout.
- Exit 0; 1 when not in a kit-enabled repo or workspace; 2 usage; 3 when a source isn't recognised (it has files and none
  can be read), after printing everything it could read.
- Only numbers and a few checked names reach the output (R2): model ids matching `^[A-Za-z0-9._:-]{1,80}$` (else `other`),
  campaign, stage and spec names matching `^[A-Za-z0-9._-]{1,64}$` (else `?`), and dates. Never prompt, message or tool text.
- A value read from a file never reaches shell arithmetic, an array subscript or `eval` (R3). Only JSON numbers inside a
  bound count. An unreadable record is skipped and counted under `## Unreadable`: a run file that is empty or not JSON, a
  malformed `rate_limit_info` (not an object, or a seven-day `utilization` that is present but not a number from 0 to 1; one
  without a seven-day window is fine), a stream file that can't be read, a transcript `grep` can't read, a `METRICS_FILE` that can't be read, whose header isn't
  `kit-metrics`' eleven fields or whose row has another field count. One bad record never drops another source's records.
  A task `size` other than S, M or L reads as none (M in the estimate).

**New: `kit-status estimate <slug> [--budget D] [--json]` (IB-10; R12 to R17)**
- Prints time, dollar and seven-day-limit ranges for the tasks left, per run mode (attended, Hawthorne, Moab), under a basis
  line ("based on N finished tasks over M nights in this repo, first to last"), then a recommended mode and its reason.
  `--budget` is a night's length (`8h` by default, `90m`, `1h30m`); the output names it. `--json` prints one object, also when nothing is left (`"nothing_left": true`); markdown then prints
  "nothing left to estimate".
- Exit 0, including "too little history" and "nothing left to estimate". Exit 2 for an unknown spec, a bad `--budget`
  (0, `08h`, `x`, a group over 6 digits), an unknown flag or argument, or outside a kit repo.
- `KIT_STATUS_NOW` fixes the clock, so the same input prints the same output twice (R17).

## What a user sees (Defaults taken)

- **Thresholds.** A run counts when it is readable and has a done task. With fewer than 5 done tasks or fewer than 3 such
  runs the estimate prints "too little history" with both counts and both thresholds, and no time, dollar or limit figure.
  `--json` then holds the basis and `"too_little_history": true`.
- **Percentiles** are nearest-rank on the sorted values. The ranges are p25 to p75 of the history.
- **A task's minutes** are `finished - started` for a task whose status is `done`. A retry is `attempts >= 1`.
- **The seven-day limit** shows the change in the window's use during a run (`last - first`, as a percentage). When the
  window rolled over mid-run (`last < first`) the run shows `reset` and is left out of the estimate's limit share. Every limit
  share is labelled a lower bound.
- **Text kept** (R2): a model id that fails its pattern shows as `other`, a campaign, stage or spec name that fails its
  pattern as `?`, and a parked kind that fails `^[A-Za-z0-9._-]{1,64}$` as `?`, so no value can add a `|` to a table.
- **Per-size scaling.** A size with no finished task uses M's figures scaled by points (S is M/2, L is 2M), and the output
  says it was scaled. When M has no history either, the pooled per-point figure of every done task is used, and the output
  says so.
- **Tasks left** come from the spec's status file when it has one, else plan.md's Task index (done when tasks.md ticks it),
  else tasks.md's unticked boxes counted as M. The output names which. A null size counts as M.
- **Recommendation rules**, in order: (1) an open decision in the spec's log: attended, after `/decide <slug>`; (2) 3 tasks or
  fewer, none L: attended; (3) the Hawthorne time's p75 within the budget: Hawthorne; (4) otherwise Moab with `ceil(p75 /
  budget)` stages. With too little history, rules 3 and 4 print `Hawthorne or Moab: too little history to say`.
- **Attended work** has no estimated wall time ("not estimated"). Its cost and limit share are the Hawthorne per-task figures
  times the tasks left, labelled "from Hawthorne runs; attended work isn't measured per task".
- **Which transcript directories are read** (D-3 A: this repo only): the encoded path of the main checkout (or the
  workspace root), of each linked worktree, of each repo in a workspace, and any directory named `<encoded path>--claude-worktrees-<name>`.
  `<encoded path>-old`, another repo's directory and a session's `subagents/` are not read. Run files in a linked
  worktree's `.agent/hawthorne/` aren't read either.
- A transcript whose session id appears anywhere in a run's stream (on any line, readable result event or not), is dropped
  from attended work: the stream's numbers count once, the last readable result event per session.
- **Time history.** The Hawthorne time uses runs whose done tasks have a positive total of minutes and whose
  `used_seconds` is above 0 (a run whose lead session never ended records 0). With none, the estimate says "too little
  history for time" and still prints cost and limit.
- A missing `.agent/hawthorne` or transcripts root is empty, not unrecognised.
- `KIT_METRICS_TRANSCRIPTS` sets the transcripts root (default `$HOME/.claude/projects`). It is an environment variable
  named in `kit-metrics --help`, not an adapter key.

D-1 A: the verb is `kit-status estimate`, beside the forecast, not `kit-metrics estimate`. D-2 A: markdown tables on stdout
with a `--json` twin; an HTML report can render from the JSON later. D-3 A: this repo's history only; the basis line says
so, and a repo with too little history gets "too little history". The fallback to other repos is in the backlog.

## R19

No locked test, fixture, render sum or pinned source changed. `kit-status --check` doesn't load `lib/kit-common.sh`;
`lib/metrics/history.sh` loads only inside `estimate`. `kit-status --help` is the contiguous header from line 2 and
`kit-metrics --help` the one from line 3, each ending where AGENTS.md's range says.

## MIGRATION text

Under `## 0.8.3 to 0.9.0` in MIGRATION.md:
- No new adapter key. Two new verbs: `kit-metrics report` and `kit-status estimate`.
- `KIT_METRICS_TRANSCRIPTS` is an environment variable, not an adapter key. No kit sets it; it only moves the transcripts root.
- `kit-status estimate` shadows a spec slugged `estimate`: `kit-status estimate` now runs the verb. No spec of that name
  is known to exist; `kit-status` has no other way to name it.
- AGENTS.md's `--help` ranges moved: `kit-metrics` is `3,16` (was `3,13`) and `kit-status` is `2,44` (was `2,43`).

## Test files

New: `tests/test-metrics-history-0-9-0.sh` (14 fixture files), `tests/test-metrics-report-0-9-0.sh` (16) and
`tests/test-status-estimate-0-9-0.sh` (11) and the review fix rounds' `tests/test-metrics-review-r1-0-9-0.sh`,
`tests/test-metrics-review-r2-0-9-0.sh`, `tests/test-metrics-review-r3-0-9-0.sh` and
`tests/test-metrics-review-r4-0-9-0.sh` (no fixture files; they build their
data; r2 also holds the exit-code checks r1's file wrote in a form that can't fail), with fixtures under `tests/fixtures/metrics/history/`,
`tests/fixtures/metrics/report/` and `tests/fixtures/metrics/estimate/`. All fixtures are synthetic and hand-written.
No mock changed.

## Known limits

- Attended wall time isn't estimated; attended work isn't measured per task.
- History is this repo's only (D-3 A). The fallback to other repos on the machine is in the backlog.
- Transcript directories are matched by Claude Code's path encoding (the path as given and as `pwd -P` prints it). A renamed
  or moved checkout loses its attended history, which shows as fewer attended sessions, never another repo's.
- Codex sessions aren't read.
- `review_minutes` and `escaped_defects` stay unfilled by anything but the user; the report shows `not recorded`.
- The estimate isn't wired into the planner or `/hawthorne prep` (IB-8); it is a command to run.
- Untested default: the pooled per-point fallback when M has no history either. The estimate when every run file is
  corrupt is tested (r4) and names the unrecognised source.
- `kit-metrics` and `kit-status` on PATH are the installed release until the user installs 0.9.0, so the verbs run by path
  (`bash bin/kit-metrics report`) until then.

Open after the review (six review rounds, the last an approve; every confirmed finding in this branch was fixed, these are
follow-ups and limits):
- B-232: `tests/test-metrics-review-r1-0-9-0.sh`'s 20 exit-code checks pass `$rc` as the wanted code and can't fail (the
  file is locked; r2's file holds the same checks correctly). Three locked tests on main share the pattern.
- B-233: in a partly-timed run, an untimed done task counts as 0 minutes, which biases the estimate's time ranges high.
- B-234: an unreadable `.agent/hawthorne` or transcript directory reads as empty, not as unreadable.
- B-235: a live run's stream with no events yet makes `streams` "not recognised" (exit 3) when it is the only stream.
- B-236: the pooled per-point fallback and an empty session id have no direct test case. (Its backlog body still lists
  the all-corrupt estimate too, written before r4 tested and fixed it; narrow it at the check-in.)
