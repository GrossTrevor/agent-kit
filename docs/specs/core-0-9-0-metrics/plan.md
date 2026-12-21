# core-0-9-0-metrics: plan

Stage S5 of the campaign core-0-9-0: the metrics report (IA-7, B-21) and the run estimate (IB-10, B-22). One spec, one
stage branch, four tasks, run as one Hawthorne night, one foreground task at a time.
Inputs: requirements.md (R1-R19, M1, M2), design.md, tasks.md (T1-T4), decisions.md (D-1 A, D-2 A, D-3 A, all decided),
campaign.md (S5's exit criteria, Scope limits, Delegation). Every decision in the `repo` log is decided. Line numbers are
main's at `1fd9c3a`, which holds S1 to S4.

## Open questions

None. D-1 (A: `kit-status estimate <slug>`), D-2 (A: markdown on stdout, `--json` twin) and D-3 (A: this repo's history
only) are decided. Every gap the spec leaves is settled under "Defaults taken", inside the campaign's Delegation ("where
new code sits", "names of private functions", "test file layout and fixtures", "message wording"). Nothing here needs a
production action. Pushes, PRs, merges and installs are the user's.

## Needs attention

1. **No locked edit.** The recount below found no locked test, fixture, render sum or pinned source that this plan turns
   red, provided each task keeps the constraints it names there. The tightest three:
   - `kit-metrics --help` is the whole contiguous comment block from line 3 (`tests/test-metrics.sh:218-232`), and
     AGENTS.md's `kit-metrics` range must equal it; `kit-status --help` is the block from line 2
     (`tests/test-status-all.sh:118-128`), and AGENTS.md's `kit-status` range must equal it. Both headers grow, so T2 moves
     `3,13` and T3 moves `2,43`, each in the same commit as its header and its `sed -n` line.
   - `kit-status --check` must not load `lib/kit-common.sh` (`tests/test-plan-pins-flag.sh:235-240`): T3's code never
     sources it, and loads `lib/metrics/history.sh` only inside `estimate`.
   - `kit-metrics log` and `show` keep every exit code and byte (`tests/test-metrics.sh`, `tests/test-metrics-workspace.sh`):
     T2 adds a `report)` arm and touches no other.
2. **The order is tasks.md's: T1 → T2 → T3 → T4, a chain.** T2 and T3 both edit `AGENTS.md` (line 33 and line 32) and
   `README.md`, and T3 reads T2's `lib/metrics/` conventions; nothing runs side by side.
3. **Spec facts the design gets wrong or leaves open,** each settled under "Defaults taken" (read from real files by
   field name only, never their text):
   - the seven-day figure is at `rate_limit_info.unifiedWindows.seven_day.utilization`, a fraction from 0 to 1, not at
     `unifiedWindows…` (design.md, Streams);
   - a transcript's `startTime` is a number of epoch milliseconds (13 digits), not an ISO date;
   - a run file has no `date` or top-level `stage`: its date is `created` (ISO), and `campaign` is `null` or
     `{name, stage}`;
   - a task's `attempts` counts failed tries (0 when the first try finished; `run.sh:612` runs attempt `attempts + 1`), so
     R7's "took more than one attempt" is `attempts >= 1`;
   - design.md says numbers pass `tonumber? // empty` (which turns `"12"` into 12) and also "a string where a number
     belongs: skipped"; R4 ("of the right types") decides: only JSON numbers count;
   - `hw_seconds` (`run.sh:61-70`) errors on `08h`, overflows on huge groups, and accepts `0`, which `hawthorne init`
     then refuses (`run.sh:479`);
   - R13 gives attended work a cost and a limit share though attended work isn't measured per task;
   - README.md has no kit-metrics line to edit (tasks.md T2): only the Layout block's `bin/` row names it, and a locked test
     pins that row;
   - R18 names `test-metrics.sh` and `test-release-files.sh`; `test-status-all.sh` (R34) and `test-status-handoff.sh:455-457`
     pin `kit-status --help` too.
4. **No e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec adds
   two read-only CLI verbs and changes no user journey; the new tests drive the real `kit-metrics` and `kit-status` on
   scratch copies of both mocks.
5. **Privacy (campaign Risks, Scope limits).** T1 reads Claude Code transcripts, which hold real conversation text. Every
   fixture is synthetic and hand-written; the reviewer checks the stage's diff for transcript text, home-directory paths
   and real session ids. A real transcript, stream or run file is never copied, quoted or summarised into a commit.
6. **`agent-verify fast` takes about 15 minutes here, `full` longer** (S4 measured 27-28). Start each in the background
   and wait for its notification. Never run two at once, or beside another test run. The lead runs `fast` after each
   merge into the stage branch and `full` once per reviewed head; tasks run in worktrees, where `full` doesn't run.
7. **Tonight's `kit-metrics` and `kit-status` on PATH are the installed release (0.8.3),** so the lead can't quote the new
   verbs from PATH; S5's code is exercised by its tests, which call `$CORE/bin/…` by path.
8. **The review** goes at `.agent/review/ship/core-0-9-0-s5-core-0-9-0-metrics.md` (the stage branch's name; S1b
   journal), written to the main checkout's absolute path. No task is +1 review; budget three rounds anyway (S2 to S4 each
   took three).
9. **The exit criteria map to tasks** as follows:
   - "every core-0-9-0-metrics task is done, and `tests/run.sh` passes on the stage branch with shellcheck run": T1-T4,
     then the lead's `fast` (it runs `tests/run.sh`; check its shellcheck line isn't "NOT RUN").
   - "`kit-metrics report` and the run estimate read only synthetic fixture transcripts in tests, and the estimate labels
     its basis and says when there is too little history": T1's and T2's fixtures (under a scratch `HOME` and
     `KIT_METRICS_TRANSCRIPTS`), T3's R14 cases.
   - "no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source": this plan has
     none; each task commits only new test files and new fixture files besides its owned code.
   - `release-notes.md` and the review with the Codex second opinion: T4, then the lead.

## Locked-file recount (every test file on `1fd9c3a`)

Searched every tracked file under `tests/` (434 files: 391 `test-*.sh`, `tests/lib.sh`, `tests/run.sh`,
`tests/stub-claude.sh`, `tests/install-fixtures.sh`, `tests/slot-fixtures.sh`, 21 mock files, 17 fixtures) for:
- every test that runs `kit-metrics` (`test-metrics.sh`, `test-metrics-workspace.sh`) or greps text naming it
  (`test-release-files.sh`, `test-pipeline-ship.sh`, which reads skill sources only);
- every test that pins a `--help` header or AGENTS.md's ranges (`test-metrics.sh:218-232`, `test-status-all.sh:118-128`,
  `test-release-files.sh:107-124`, `test-status-handoff.sh:455-457`);
- every test that runs `kit-status <word>` (181 test files run `kit-status`; the words they pass as slugs are `demo`,
  `miss`, `get`, `fixdraft`, `risk`, `reqdraft`, `prop`, `nosuchspec`, `next`, `neither`, `mapped`, `loose`, `items`,
  `hand`, `forbidden`, `dep`, `col`, `bare` and the mocks' slugs); no test, mock or fixture names a spec `estimate`;
- every test that traces or counts what `kit-status` loads (`test-plan-pins-flag.sh:235-240`), or sources a
  `lib/status/` file (`test-redaction-scrub-order.sh:38`, `test-redaction-edges.sh:89`, `test-kit-info-bug-report.sh:290`,
  all `report.sh`, which nothing here changes);
- every test that reads `--quiet-if-none` output (`test-status-repo-log.sh:232-269`) or the forecast
  (`test-status-workdays.sh`, `test-status-milestones-auto.sh`, `fixtures/status-decisions-0.4.0.txt`);
- every fixture naming `METRICS_FILE` (`keys-0.2.3.tsv`, `kit-info-defaults.tsv`, `kit-info-full.tsv`): no key changes.

All five pinning tests pass on `1fd9c3a` (`test-metrics.sh` 75/75, `test-metrics-workspace.sh` 41/41,
`test-release-files.sh` 44/44, `test-status-all.sh` 101/101, `test-status-handoff.sh` 111/111).

**The edits the night would need: none.** No locked test, fixture (`kit-info-*.tsv`, `keys-0.2.3.tsv`,
`render-0.4.0.sha256`, `status-*.txt`), stub, mock line or pinned source has to change. No adapter key is added.

**No edit, but each holds the implementer to something:**

| locked test | what it pins | the constraint |
|---|---|---|
| `test-metrics.sh:218-232` | `--help` from anywhere exits 0; it holds `kit-metrics log <slug> [review_minutes] [escaped_defects]` and `kit-metrics show`; it is exactly the contiguous `#` block from the line starting `# kit-metrics` (line 3); AGENTS.md's `kit-metrics` range is that block | T2 keeps the header one contiguous block starting at line 3, keeps the `log` and `show` lines, and updates `sed -n '3,13p'` (`bin/kit-metrics:28`) and AGENTS.md:33 together |
| `test-metrics.sh:122-144`, `:146-163`, `:165-181` | `kit-metrics frobnicate` and no argument exit 2; `log` refusals write nothing; `show` and `log` outside a kit repo exit 1 naming ENABLE_HINT; `show` writes nothing | T2 adds one `report)` arm to the `case` at `bin/kit-metrics:27-38`; the `*)` arm still dies with exit 2; `log` and `show` lines aren't touched |
| `test-metrics-workspace.sh` | `log` sums per repo in a workspace and from a linked worktree | `log`'s code (`bin/kit-metrics:54-87`) isn't touched; `report` writes nothing in any checkout |
| `test-status-all.sh:118-128` | `kit-status --help` is the contiguous `#` block from line 2, lists `kit-status [--all]`, and AGENTS.md's `kit-status` range is `2,<its last line>` | T3 adds its line(s) inside the block, keeps the `[--all]` line, and updates `sed -n '2,43p'` (`bin/kit-status:62`) and AGENTS.md:32 together |
| `test-status-handoff.sh:455-457` | `--help` holds `kit-status handoff <slug>` | that line stays |
| `test-release-files.sh:107-124` | AGENTS.md's `--help` line (the lines from "header comment doubles as its" to the first line holding `).`) names `kit-info` and `kit-metrics`; every range it names prints exactly `bin/<x> --help` | both ranges stay on AGENTS.md lines 32-33, and no edit puts `).` on line 32 |
| `test-release-files.sh:85-103` | README's Layout block names `bin/kit-metrics` in the `bin/` row and `lib/install/` in the `lib/` row | T2 adds `metrics/` to the `lib/` row and changes no other row |
| `test-plan-pins-flag.sh:235-240` | `kit-status --check` on a plan with no owned path never loads `lib/kit-common.sh` | `lib/status/estimate.sh` and `lib/metrics/history.sh` never source `lib/kit-common.sh`; `history.sh` is sourced inside `cmd_estimate` only |
| `test-status-repo-log.sh:232-269` | `--line --quiet-if-none` prints exactly the repo line, or nothing | whatever T3 loads prints nothing when sourced |
| `test-status-workdays.sh`, `test-status-milestones-auto.sh`, `fixtures/status-decisions-0.4.0.txt` | the forecast, its basis line and the detail screen | `view.jq`, `render.jq`, `render.sh` and `store.sh` aren't edited; `estimate` reads `view_json`'s output only |
| shellcheck in `tests/run.sh:41-56` (every `bin/*`, `lib/*.sh`, `lib/*/*.sh`, `tests/*.sh`, `-x`) | a lib a checked file sources is checked as part of it | new array locals and globals in `lib/metrics/` and `lib/status/estimate.sh` carry a prefix (Traps), so `bin/kit-metrics`' and `bin/kit-status`' string variables (`f`, `a`, `r`, `c`, `n`, `p`, `m`, `s`) can't collide (S4's lesson) |

## Defaults taken (so nobody asks)

- *Sizes count the new tests and fixtures*, as S1 to S4 did. T1 to T3 are M (T1 at the top of M); T4 is M where
  tasks.md says S (S4's notes ran 111 lines).
- *Where code sits:* `lib/metrics/history.sh` (T1) holds `km_history` and its private helpers (`_kmh_*`), and a jq
  program it needs may sit beside it as `lib/metrics/history.jq`. `lib/metrics/report.jq` (T2). `lib/status/estimate.sh`
  and `lib/status/estimate.jq` (T3). `bin/kit-status` dispatches `estimate) shift; . "$SLIB/estimate.sh"; cmd_estimate
  "$@"`, before `-*)` and `*) cmd_detail`, so other verbs load nothing new; `cmd_estimate` sources `history.sh`.
- *Field names the readers use* (design.md, corrected under Needs attention 3):
  - run file: `created` (ISO, the run's date), `campaign` (`null` or `{name, stage}`), `spent_usd`, `used_seconds`,
    `tasks[]` with `size`, `status`, `attempts`, `parked` (`null` or an object with `kind`), `started`, `finished`;
  - stream (`stream-<run id>.jsonl` beside the run file, the run id being the file's `run-<id>.json`): `type == "result"`
    events with `session_id`, `total_cost_usd` and `modelUsage.<model>.{inputTokens, outputTokens,
    cacheReadInputTokens, cacheCreationInputTokens, costUSD}`, the last per `session_id` (as `session.sh:325`);
    `type == "rate_limit_event"` with `rate_limit_info.unifiedWindows.seven_day.utilization` (0 to 1);
  - transcript: lines selected by `grep -F '"type":"cost-state"'`, then `.type == "cost-state"` checked after parsing,
    with `sessionId`, `startTime` (epoch ms), `totalCostUSD`, `modelUsage` as above; the last per file.
- *A readable number* is a JSON number (not a string), finite, and within a bound: tokens 0 to 1e12, $ 0 to 1e6, minutes
  0 to 1e6, utilization 0 to 1, epoch ms 0 to 1e14. Anything else makes its record unreadable (skipped and counted).
  The bound makes `1e400` unreadable on a jq that clamps it to a finite value (jq 1.7) as well as on one that keeps it
  infinite (jq 1.8.1, here).
- *Text kept* (R2): model ids matching `^[A-Za-z0-9._:-]{1,80}$` (else `other`); campaign and stage names and METRICS_FILE
  spec names matching `^[A-Za-z0-9._-]{1,64}$` (else `?`), so no value can add a `|` to a table; dates as `YYYY-MM-DD`.
- *Which transcript directories* (R1, D-3 A): the encoding of each path in this set, and each encoding followed by
  `--claude-worktrees-` and anything: the main checkout (or workspace root), and every path in
  `git -C <repo> worktree list --porcelain` for the main checkout, or in a workspace for each repo `kc_repos` lists.
  Both the path as given and `pwd -P`'s form are encoded when they differ (a guess at how Claude Code names them; a miss
  shows as fewer attended sessions, never as another repo's). A git failure gives fewer paths, never a prefix match.
- *Unreadable sources* (R4): `skipped` counts records per source; `unrecognised` lists a source with at least one file
  and no readable record. A stream line that isn't JSON is skipped silently (crash tails); a result event without its
  numbers counts. A missing transcripts root or `.agent/hawthorne` is empty, not unrecognised.
- *R5:* a transcript whose `sessionId` is any stream's `session_id` is dropped from attended work; its numbers come from
  the stream. Session ids never leave `km_history`.
- *`--since`* keeps a run by its `created` date (its tasks and stream numbers go with it), a session by its `startTime`
  date, a METRICS_FILE row by its `date` column. A bad date (`valid_date`'s rule, `store.sh:36`) exits 2.
- *The report's numbers* (R7): percentiles are nearest-rank on sorted values; a task's minutes are `finished - started`
  for `status == "done"`; "seven-day limit used during the run" is `last - first` as a percentage, and `reset` when
  `last < first` (the window rolled over); `$ per finished task` is `-` for a run with none; cache-hit ratio is
  cache-read over (input + cache-read + cache-write); attended months are `startTime`'s `YYYY-MM`; Reviews show each
  spec's last METRICS_FILE row, and an empty `review_minutes` or `escaped_defects` as `not recorded`. Section headings are
  `## Hawthorne runs`, `## Tasks by size`, `## Tokens and cost by model`, `## Attended sessions`, `## Reviews`,
  `## Unreadable`; the `--json` keys are `runs`, `sizes`, `models`, `attended`, `reviews`, `unreadable`.
- *The estimate's history* (R13, R14): a run counts when it is readable and has at least one done task. "Too little
  history" is fewer than 5 done tasks or fewer than 3 such runs. The serial ratio's median skips runs with
  `used_seconds` 0. A size with no done task uses M's figures scaled by points (S = M/2, L = 2M), and when M has none
  either, the pooled per-point figure of every done task; the output says which. The seven-day share uses runs whose
  change isn't `reset`.
- *R13 for attended work:* wall time is "not estimated" (R13). Cost and the limit share are R13's figures for the same
  tasks (history's $ per finished task times the tasks left; the per-night change times Moab's nights), labelled "from
  Hawthorne runs; attended work isn't measured per task". Hawthorne's limit share is one night's; Moab's is times its
  nights; every share is labelled a lower bound.
- *The tasks left* (R12): with a status file, `view_json`'s tasks whose status isn't `done`, sizes as imported (a null
  size counts as M). Without a status file but with plan.md, its `## Task index` through `md_table`/`task_rows`
  (`write.sh:31-56`), done when tasks.md ticks the item. With neither, tasks.md's unticked boxes, as M. The output names
  which it used. No spec directory (`spec_exists_anywhere` false): exit 2.
- *Open decisions* (R15 rule 1): the spec log's entries with status `open` (`dec_json`, `decisions.sh:47`).
- *`--budget`* (R12, R16): `lib/status/estimate.sh` holds a copy of `hw_seconds` that also refuses what would break it:
  0, a total of 0, a group with a leading zero, a group or plain value over 6 digits. Each refusal exits 2. The test
  holds the copy equal to `hw_seconds` on every input `hw_seconds` accepts cleanly (plain 1 to 6 digits, groups of 1 to
  6 digits without a leading zero, `h` `m` `s` in any order and repeated, as `hw_seconds` allows). Default `8h`.
- *Recommendation* (R15): rule 3 compares the Hawthorne time's p75 with the budget; rule 4's stages are
  `ceil(p75 / budget)`. Rules 3 and 4 with too little history print `Hawthorne or Moab: too little history to say`.
- *Exit codes:* `kit-metrics report` 0, 1 (not kit-enabled), 2 (usage), 3 (a source unrecognised, after printing). `kit-status
  estimate` 0 (including too little history and nothing left), 2 (no spec, bad `--budget`, unknown flag or argument,
  outside a kit repo as `status_env` does). `estimate --json` with too little history prints the basis and
  `"too_little_history": true` and no figures.
- *The clock:* `estimate` reads only `today`/`now_ts` (`store.sh:29-35`), so `KIT_STATUS_NOW` fixes it (R17).
- *No formal model* (design.md).

## How the tasks run

- One package; `agent-verify paths` shows no package graph. A task's verify is its named test files, run with `bash` from
  the repo root, plus the shellcheck slice. The lead runs `agent-verify fast` in the background after each merge into the
  stage branch, and `full` once per reviewed head.
- **Order: T1 → T2 → T3 → T4, one at a time.** Each task starts from a stage branch holding every task before it. A task
  edits only what it owns; one that needs another task's file stops and reports it.
- Inside each id, tests come first. The test-writer commits only its new test file and its new fixture files,
  `test(Tn): …`, red where the plan says so, after proving it green on a throwaway prototype (S2's lesson). The implementer
  runs `git merge --ff-only <the test-writer's branch>`, changes only what it owns, and commits `feat(Tn): …` (T4:
  `docs(T4): …`). Only the implementer's branch merges into the stage branch. Each agent commits before it reports. A
  wrong committed test is fixed in another new file, never edited (AGENTS.md, D-1, R45).
- **The shellcheck slice** every implementer and test-writer runs, from the repo root, besides its verify (about 15 s):
  `shellcheck -x -S style bin/kit-metrics bin/kit-status lib/metrics/*.sh lib/status/*.sh tests/test-metrics*.sh tests/test-status*.sh tests/test-release-files.sh tests/test-plan-pins-flag.sh tests/test-redaction-scrub-order.sh tests/test-redaction-edges.sh tests/test-kit-info-bug-report.sh`
  and also every tracked file that sources a file the task changed (`git grep -l` for its path). The lead's `fast` runs
  the whole of `tests/run.sh`'s shellcheck.
- **For test-writers:**
  - Fixtures are synthetic and hand-written, as new files under `tests/fixtures/metrics/` (T1 `history/`, T2 `report/`,
    T3 `estimate/`). Never copy, quote or trim a real transcript, stream or run file; the shapes are the field names
    under "Defaults taken" and nothing else. A later task adds its own fixture files and never edits an earlier task's
    (a committed fixture is locked like a test).
  - Synthetic values only: model ids such as `model-large-1` and `model-small-1` (and one valid id with `.` and `:`),
    session ids such as `sess-a1`, slugs such as `demo`. No home-directory path, user name or host in a fixture: the
    transcript directory names are built at test time from `$WORK` paths (every character outside `[A-Za-z0-9]` becomes
    `-`), and fixture files are copied into them.
  - Tests set `KIT_METRICS_TRANSCRIPTS` to a scratch directory, and one case leaves it unset under `tests/lib.sh`'s
    throwaway `HOME` (`$HOME/.claude/projects`). Never point a test at the real `~/.claude`.
  - Hostile values (R3) and marker strings (R2) are generated at test time where a property case needs 100 or more;
    committed fixtures hold a few of each.
  - Every new test file: mode 100755 before its first commit (`git ls-files -s`); `shellcheck -x -S style` clean from the
    repo root (shellcheck 0.11: SC2329, and SC2154 for `printf -v` names); no number of exactly twelve digits in the test
    or a fixture (write `touch -d @<epoch>`; a 13-digit epoch-ms value is fine); no email outside `@example.(invalid|com|org)`;
    `bash tests/test-clean.sh` passes. It sources `tests/lib.sh`, unsets `HAWTHORNE_APPROVED`, `HAWTHORNE_RUN`,
    `HAWTHORNE_NOW`, `METRICS_FILE` and `KIT_METRICS_TRANSCRIPTS` at the top, calls the core by path (`$CORE/bin/…`), and
    runs on both mocks (`tests/mocks/web`, `tests/mocks/workspace`) under `$WORK` with no git history needed. It captures
    output first, then greps it. Each refusal has its nearest neighbour that passes.
  - Property cases (R2, R3, R14) use a fixed seed, print the seed and any failing case, and fail if fewer than 100 cases
    ran. They drive the library through a child bash that sources `lib/adapter.sh`, `lib/common.sh` and
    `lib/metrics/history.sh` (as `test-hawthorne-approved-copy-sessions.sh:83-96` does for Hawthorne), plus a few
    end-to-end cases with the real commands.
  - Write fixtures and test files with the file tools, never a heredoc: the run's guard reads the bare word for the CLI,
    `.kit/` paths and env-file names on a Bash command line (CLAUDE.local.md).
- Commit named paths only, never `-A` or `.`.

### For the implementer briefs (S1b to S4 journals, AGENTS.md Traps)

- No value read from a run file, stream, transcript or METRICS_FILE reaches `$(( ))`, `(( ))`, `[[ -lt ]]`, an array
  subscript or `eval` (R3). Every number is computed in jq; bash only passes JSON through.
- New array locals and any globals in `lib/metrics/` and `lib/status/estimate.sh` carry a prefix (`_kmh_`, `_kse_`,
  `KM_`): an unprefixed array named like a string in a file that sources the lib fails shellcheck there (S4 T5).
- Feed run files, streams and transcripts to jq on stdin or by path, never through `--argjson` (128 KiB). Large
  transcripts go through `grep -F` first (R6).
- List files with `find … -maxdepth 1 -type f -print0`, never a glob; skip symlinks (`! -L`). Capture a command's output
  before looping over it: a `< <(cmd)` loop hides `cmd`'s failure.
- Under `pipefail`, `cmd | grep -q` fails when grep exits early: capture first. `x=$(fn) || exit 2` where a failure must
  stop.
- Both commands write nothing: temp files under `$TMPDIR` (`mktemp`), removed on exit; nothing under the repo's
  `.agent/`.

## Tasks

### T1: The history readers, `km_history`
- goal: one function reads this repo's run files, their streams, METRICS_FILE and this repo's transcripts into one JSON
  document of numbers, counting what it can't read
- requirements: R1, R2, R3, R4, R5, R6
- size: M (code ~150 lines, the top of M; the test ~260 and fixtures ~40 lines)
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-metrics-history-0-9-0.sh` (new); `tests/fixtures/metrics/history/` (new files)
  - implementer: `lib/metrics/history.sh` (new); `lib/metrics/history.jq` (new, if used)
- verify: `bash tests/test-metrics-history-0-9-0.sh && bash tests/test-metrics.sh && bash tests/test-metrics-workspace.sh && bash tests/test-clean.sh`, then the shellcheck slice
- risk: high. It reads the user's real transcripts (privacy: R2 is all that keeps prompt text out of the output) and
  untrusted run-file values (R3: a value reaching bash arithmetic runs a command). Read-only, no data written.
- **Red before the change** (both mocks; a driver that sources the libs and calls `km_history <main> [since]`, then
  checks the JSON with jq):
  - R1: run files and streams in the scratch main checkout's `.agent/hawthorne/` are read; a run file in a linked
    worktree's `.agent/hawthorne/` isn't. Transcripts under the main checkout's encoded directory, a linked worktree's,
    and `<encoded main>--claude-worktrees-x` are read; `<encoded main>-old`, another repo's, and `<session>/subagents/`
    aren't. In the workspace mock, the root's runs and transcripts are read.
  - R2 [PROPERTY]: at least 100 cases plant a random marker in every text field of a transcript's and a stream's lines
    (message content, prompts, tool input and output, titles, file paths, `cwd`, `sessionId`, `session_id`, `uuid`, an
    unknown key, a model id that fails the pattern); no marker appears anywhere in the output.
  - R3 [PROPERTY]: at least 100 cases put `a[$(touch <canary>)]`, `$(touch <canary>)`, a backquoted command, `1e400`,
    `-1`, `"12"`, `null`, `[]`, `{}` and `NaN` text into each numeric field of a run file, a result event, a
    `cost-state` line and a METRICS_FILE row: the canary never appears, the record is counted under `skipped`, and the
    other records are still read.
  - R4: a run file without `tasks`, or with `spent_usd` as a string, is skipped and counted under `runs`; when every run
    file is corrupt, `unrecognised` holds `runs`; a missing `.agent/hawthorne` or transcripts root gives an empty list
    and no `unrecognised` entry. A stream ending mid-line counts nothing for that line.
  - R5: a session id present in a stream and in a transcript is counted once, in the run; a stream with two result
    events for one session counts the last.
  - R6: a transcript holding a 5 MB line that isn't JSON plus a valid `cost-state` line is read, with nothing counted as
    skipped for the big line (proof it was never parsed). A `cost-state` text inside an escaped string isn't selected.
  - `since`: records before the date are left out, on every source.
- **Green already, pinned:** `kit-metrics log` and `show` (the locked metrics tests).
- **Traps:** `history.sh` sources nothing (both callers have `lib/adapter.sh` and `lib/common.sh` loaded) and never
  `lib/kit-common.sh`. Its JSON goes to stdout only; diagnostics to stderr. `git worktree list` fails in a workspace root
  that isn't a repo: that gives fewer paths, not an error.

### T2: `kit-metrics report`
- goal: `kit-metrics report [--since D] [--json]` prints R7's six sections as markdown tables, or one JSON object, from
  `km_history`, writing nothing
- requirements: R7, R8, R9, R10, R11, R18 (kit-metrics), R19
- size: M (code ~140 lines, most in `report.jq`; the test ~230 and fixtures ~40 lines)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-metrics-report-0-9-0.sh` (new); `tests/fixtures/metrics/report/` (new files)
  - implementer: `lib/metrics/report.jq` (new); `bin/kit-metrics` (the header at `:3-13`, the `usage` line, the `report)`
    arm, `sed -n` at `:28`, and the report's code after the `show` block); `AGENTS.md` (`:33`, the `kit-metrics` range
    only); `README.md` (a new `**kit-metrics**` bullet after kit-status's at `:16-17`, and `metrics/` in the Layout's
    `lib/` row at `:33`)
- verify: `bash tests/test-metrics-report-0-9-0.sh && bash tests/test-metrics-history-0-9-0.sh && bash tests/test-metrics.sh && bash tests/test-metrics-workspace.sh && bash tests/test-release-files.sh && bash tests/test-pipeline-ship.sh && bash tests/test-clean.sh`, then the shellcheck slice
- risk: medium. A new verb on a locked command, whose `--help` range two locked tests pin; it prints numbers derived
  from transcripts, so R2 must hold end to end.
- **Red before the change** (both mocks; fixtures copied into a scratch repo's `.agent/hawthorne/` and a scratch
  transcripts root):
  - R7: the six headings in order; a fixture of three runs (one with a campaign and stage) gives the expected rows,
    totals, p50 and p90 minutes per size, parked share by kind, retry share (`attempts >= 1`), tokens and $ per model, the
    cache-hit ratio, attended sessions by month, the review rows with `not recorded`, and `Unreadable: none`.
  - `--since`: rows before the date go from every section; the totals agree with the rows.
  - R8: `--json` prints one object with the six keys and the same numbers as the markdown (checked by jq against the
    markdown's cells), and nothing else on stdout.
  - R9: an empty repo prints each section's "no … yet" line and exits 0.
  - R4: a corrupt run file is named with its count under Unreadable; all run files corrupt: `runs` named as
    unrecognised, exit 3, the rest printed.
  - R10: `--since 2026-13-01`, `--since x`, `--frob`, an extra argument: exit 2 and empty stdout; outside a kit repo:
    exit 1 naming ENABLE_HINT; `snap` of the repo before and after any `report` is equal.
  - R2 end to end: the marker fixture through `report` and `report --json`: no marker in either.
  - R18: `--help` lists `kit-metrics report`, and AGENTS.md's range prints exactly `--help`.
- **Green already, pinned:** R11: `log` and `show` byte for byte (the locked metrics tests).
- **Traps:** the header stays one contiguous `#` block from line 3 (the locked test finds its end by the first non-`#`
  line). `report` parses its flags before finding the root, as `log` does. A table cell never holds a raw text value
  (Defaults: text kept). `KIT_METRICS_TRANSCRIPTS` goes in the header, not in an adapter key.

### T3: `kit-status estimate`
- goal: `kit-status estimate <slug> [--budget D] [--json]` prints time, $ and seven-day-limit ranges per run mode for the
  spec's tasks left, under a basis line, with a recommended mode and its reason
- requirements: R12, R13, R14, R15, R16, R17, R18 (kit-status), R19
- size: M (code ~160 lines, most in `estimate.jq`; the test ~250 and fixtures ~40 lines)
- milestones: M2
- deps: T1, T2
- owns:
  - test-writer: `tests/test-status-estimate-0-9-0.sh` (new); `tests/fixtures/metrics/estimate/` (new files)
  - implementer: `lib/status/estimate.jq` (new); `lib/status/estimate.sh` (new: `cmd_estimate`, the budget parser);
    `bin/kit-status` (the header at `:2-43`, `sed -n` at `:62`, one dispatch line in the `case` at `:73-90`); `AGENTS.md`
    (`:32`, the `kit-status` range only); `README.md` (the kit-status bullet at `:16-17`)
- verify: `bash tests/test-status-estimate-0-9-0.sh && bash tests/test-metrics-history-0-9-0.sh && bash tests/test-metrics-report-0-9-0.sh && bash tests/test-release-files.sh && bash tests/test-plan-pins-flag.sh && bash tests/test-clean.sh`, then every `tests/test-status*.sh` (35 files, several minutes: run the loop in the background) and the shellcheck slice
- risk: medium. A new verb ahead of the slug fallthrough (it shadows a spec slugged `estimate`; none exists), and
  figures a planner may quote: a wrong label would pass an estimate off as a measurement.
- **Red before the change** (both mocks; a spec with a status file and a plan in a scratch repo, run-file fixtures
  with epoch-sized times):
  - R12: tasks left from plan.md's sizes; without a status file, from plan.md's Task index; with no plan, tasks.md's
    boxes as M with the output saying so; `--budget` named in the output, default `8h`.
  - R13: with a fixed history, the Hawthorne range equals the hand-computed p25 and p75 over the ratio; Moab's nights are
    `ceil`; attended wall time is "not estimated" with its reason; $ and limit ranges match; the limit share says lower
    bound; a size with no history says it was scaled.
  - R14 [PROPERTY]: at least 100 generated histories: every number printed sits under the basis line with the right
    counts and dates; with fewer than 5 done tasks or 3 runs, "too little history" with both counts and thresholds, and
    no time, $ or limit figure (checked in markdown and `--json`).
  - R15: each rule wins in order: an open decision → attended after `/decide <slug>`; 3 tasks, none L → attended; p75
    within budget → Hawthorne; otherwise Moab with its stages; too little history with 6 tasks → `Hawthorne or Moab: too
    little history to say`.
  - R16: an unknown slug: exit 2; every task done: exit 0 with `nothing left to estimate`; `--budget 0`, `--budget 08h`,
    `--budget x`, `--frob`: exit 2. Neighbours: `--budget 90m`, `--budget 1h30m` pass. The budget parser equals
    `hw_seconds` on its clean inputs (a child bash sources `lib/hawthorne/run.sh` alone, another `estimate.sh`).
  - R17: `--json` is one object (basis, per-mode figures, recommendation, reason) and nothing else on stdout;
    `KIT_STATUS_NOW` gives the same output twice.
  - R18: `--help` lists `kit-status estimate`, AGENTS.md's range prints exactly `--help`.
- **Green already, pinned:** the forecast, the detail screen, `--quiet-if-none`, `--check`'s loads (the locked status
  tests).
- **Traps:** `estimate.sh` is sourced at dispatch only and sources `lib/metrics/history.sh` inside `cmd_estimate`; neither
  sources `lib/kit-common.sh`. Its input reaches `estimate.jq` as one object on stdin (`view_json`, `dec_json`,
  `km_history` and the budget), never `--argjson`. Nothing in `view.jq`, `render.*` or `store.sh` changes.

### T4: Release notes
- goal: `release-notes.md` covers the stage: CHANGELOG lines, MIGRATION text (no new key; two new verbs), the test files,
  D-1 to D-3, the Defaults that change what a user sees, and the known limits
- requirements: R19 (stated, from the locked tests' results); every requirement's user-facing text
- size: M (docs ~100 lines)
- milestones: M2
- deps: T3
- owns: `docs/specs/core-0-9-0-metrics/release-notes.md` (new). No test-writer: it changes no code.
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh`; then the lead runs `agent-verify fast` in the
  background (it runs `tests/run.sh` with shellcheck) and checks its shellcheck line isn't "NOT RUN"
- risk: low. Docs only; S9 copies the notes into CHANGELOG.md.
- **Must hold:**
  - the format of `docs/specs/core-0-9-0-report/release-notes.md`; no edit to CHANGELOG.md, VERSION, MIGRATION.md or
    ADAPTER.md (S9's);
  - the test files from `git diff --name-only main HEAD -- tests/` on the stage branch, checked again after every fix
    round;
  - known limits: attended wall time isn't estimated; history is this repo's only (D-3 A; the fallback is in the
    backlog); transcript directories are matched by Claude Code's path encoding, so a renamed checkout loses its
    attended history; Codex sessions aren't read; `review_minutes` and `escaped_defects` stay unfilled; the estimate
    isn't wired into the planner or `/hawthorne prep` (IB-8); open review findings, since the lead can't file backlog
    entries (CLAUDE.local.md, 0.8.0).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | History readers: km_history over run files, streams, transcripts and METRICS_FILE |
| T2 | M | T1 | M2 | kit-metrics report: six sections as markdown tables or --json |
| T3 | M | T1,T2 | M2 | kit-status estimate: time, cost and limit ranges per run mode, basis line, recommendation |
| T4 | M | T3 | M2 | Release notes for the stage |

```mermaid
graph LR
  T1["T1 history readers"] --> T2["T2 kit-metrics report"]
  T1 --> T3["T3 kit-status estimate"]
  T2 --> T3
  T3 --> T4["T4 release notes"]
```
