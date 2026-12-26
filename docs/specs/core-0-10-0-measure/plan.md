# core-0-10-0-measure: plan

Stage S1 of the campaign core-0-10-0: the context meter (IA-2's measuring half, B-29) and the eval harness (IB-13's,
B-30). One spec, one stage branch, seven tasks, run as one unattended Hawthorne night, one foreground task at a time.
Inputs: requirements.md (R1-R29, M1-M3), design.md, tasks.md (T1-T7), `docs/specs/core-0-10-0/campaign.md` (S1's exit
criteria, Scope limits, Delegation) and its decisions.md (D-1 to D-5, all decided). Every decision in the `repo` log is
decided. Line numbers are main's at `dca90fc`.

## Open questions

None. The user answered on 2026-12-25: D-1 B (T2's `run` half is its own task, T7), D-2 A (graded code runs under `bwrap`), and
yes to amending R20, so graders also get the agents the main session launched and the files it edited.

Nothing here needs a production action. Sweeps, pushes, PRs and merges are the user's.

## Needs attention

1. **`facts.json` is how R20 is met for lead-delegate.** The runner derives it from the stream and hands it to every grader as
   a fourth input: the agent types the main session launched, and the repo-relative paths it changed with Edit or Write. An
   edit the lead makes through Bash isn't seen, which is a known limit.
2. **T7 is `run`, split from T2** (D-1 B). It comes after T5 because both edit `tools/agent-eval.sh`. If T7 parks, everything but T6 has
   still landed, and T7 is what the baseline is missing.
3. **Graded code runs under `bwrap`** (D-2 A: impl-owned, impl-locked, test-bug, lead-delegate). `bwrap` can't start inside the run's sandbox, so
   the night tests it with a stub, and its first real use is the user's short run.
4. **Real sessions are unproven until the user's short run.** The night may not start one, so everything about the CLI
   rests on `claude --help` (2.1.358) and on the field names in this repo's own run streams. What the short run has to show:
   - `--setting-sources project` keeps the user's own CLAUDE.md out. The help says "setting sources" only. If it doesn't,
     R13 refuses every sweep, which is right, but then there's no baseline until a check-in decides what to do;
   - an agent whose frontmatter says `isolation: worktree` works under `--agent`, and as a subagent, in the scratch repo;
   - `bwrap` works for grading, and what ten tasks really cost.
5. **Every flag design.md names exists in 2.1.358:** `-p`, `--output-format stream-json`, `--verbose`,
   `--setting-sources`, `--strict-mcp-config`, `--no-session-persistence`, `--permission-prompts none`,
   `--permission-mode acceptEdits`, `--settings`, `--max-budget-usd` and `--agent`.
6. **No locked edit is needed** beyond the user's `tests/test-backlog-seed.sh:75`, which is already in the working tree
   (uncommitted). See the recount.
7. **The run's guard reads the CLI's bare name** in a Bash command as starting a session. Checked against
   `lib/hawthorne/policy.sh` at `dca90fc`; the working method is under "How the tasks run".
8. **Task repos can't hold dot-directories.** `.git/info/exclude` ignores `.kit/` and `.agent/` at any depth, so a
   `tools/eval/tasks/<id>/repo/.kit/` would silently never be committed. The runner writes the scratch repo's `.kit/`,
   `.claude/` and `CLAUDE.md` itself, and copies a task's optional `agent-state/` directory to the scratch repo's `.agent/`.
9. **After the baseline sweep, `tools/eval/tasks/` must not change** until S4's sweep is done: `compare` refuses when the
   tasks' checksum differs (design.md). The lead records this with `moab journal core-0-10-0 add lesson`.
10. **No e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec
    adds command-line tools only.
11. **The night is tight.** The estimate is 8 to 10 hours against a 10-hour budget. The baseline needs T2, T3, T4 and T7; `compare` (T5) is
    first used after S2, but T7 follows it because they share a file.
12. **The review** goes to the main checkout's absolute `.agent/review/ship/core-0-10-0-s1-core-0-10-0-measure.md`, with
    the Codex second opinion. No task is +1 review. Its focus: R4, R5, R12 to R14, and that no test can reach the real CLI.
13. **Exit criteria and tasks:** all tasks done and `tests/run.sh` green (T1-T7, then the lead's `agent-verify fast`, whose
    shellcheck line must not say "NOT RUN"); `kit-metrics context` (T1); ten tasks, model-free grading and `compare` (T2-T5, T7);
    no real session (R14, R26, and the review); no locked change (the recount, and the lead's
    `git diff --name-status main HEAD -- tests/`, which must show only added files); release notes and review (T6, the lead).

## Locked-file recount (every test file on `dca90fc`)

Searched every tracked file under `tests/`. Then simulated the change in a scratch clone (`tools/agent-eval.sh`,
`tools/eval/` with a deliberately broken shell file and a `repo/tests/test-a.sh`, `lib/metrics/context.*`, a kit-metrics
header two lines longer with its two ranges moved, a longer README `tools/` row). `test-metrics.sh`,
`test-metrics-report-0-9-0.sh`, `test-metrics-history-0-9-0.sh`, `test-release-files.sh`, `test-clean.sh`, `test-tools.sh`
and `test-install-common.sh` all passed there. The whole suite wasn't run.

**The edits the night would need: none.** No test pins the release's file list or executable bits: `test-tools.sh:17` copies
`tools/` whole, `test-release-files.sh` checks named files only, and `tests/install-fixtures.sh:108` copies whole directories.

| locked check | what it pins | the constraint |
|---|---|---|
| `test-metrics.sh:218-232`, `test-metrics-report-0-9-0.sh:534-548` | `kit-metrics --help` is the one contiguous `#` block from line 3; AGENTS.md's `kit-metrics` range equals it; `log`, `show`, `report`, `--since`, `--json` and `KIT_METRICS_TRANSCRIPTS` stay in it | T1 grows the header inside the block and moves `sed -n '3,16p'` (in `bin/kit-metrics`) and `3,16` (`AGENTS.md:36`) in the same commit |
| `test-release-files.sh:107-124` | every `` `name` `a,b` `` pair on AGENTS.md's `--help` line is a file in `bin/` | **never add agent-eval's range to that line**: the test would look for `bin/agent-eval`. T6's line on sweeps goes elsewhere |
| `test-release-files.sh:85-103` | README's Layout names `kit-metrics`, `tools/kit-install.sh`, `kit-enable.sh`, `release-check.sh` and others in their rows | T6 only adds words to the `tools/` row (`README.md:46-47`) |
| `tests/run.sh:35` (shellcheck) | `lib/*/*.sh`, `tools/*.sh`, `tests/*.sh` with `-x -S style`; **not** `tools/eval/**` | `tools/agent-eval.sh`, `lib/metrics/context.sh` and the new tests are checked. `tools/eval/lib.sh` is checked only through the `-x` source line. Graders aren't, so implementers check them by hand. Task repos with broken code are never read |
| `tests/run.sh:21` (discovery) | `tests/test-*.sh`, top level only | nothing under `tools/eval/` is run as a test |
| `tests/test-clean.sh` | every tracked file (MANIFEST or `find` when vendored), task repos included: no email outside the example domains, no run of twelve digits, none of its words | synthetic values only; mind twelve-digit groups in made-up UUIDs |

**The test guard.** `.kit/verify.env` sets `PROTECTED_TESTS="tests/test-*.sh …"`, which replaces the built-in globs and
matches from the repo root. Checked with `kit_protected_test`: `tools/eval/tasks/x/repo/tests/test-a.sh`, `test_a.py` and
`hidden/…` aren't protected, and neither are new files under `tests/fixtures/`. So a task repo may use natural names
(`tests/test-*.sh`). Hidden files are named `hidden/check-*.sh`, so nothing takes them for a repo's own tests.

**agent-verify and the scanners** see `tools/eval/**` as changed source. No task repo holds `package.json`,
`pyproject.toml`, `setup.py`, `requirements*.txt` or a lockfile, which would make it a package to build. Planted bugs are logic
bugs (an off-by-one, a wrong comparison), never injection or secrets, which semgrep or gitleaks would report. No `*.env` file.

**Vendored core (R29).** With no history, `git archive` can't run. The tests build their own scratch git repo from a copy
of the core's `VERSION bin lib hooks rules agents skills templates tools tests/mocks`, and run that copy's
`tools/agent-eval.sh`. The harness counts as "in the core's own repo" only when `git rev-parse --show-toplevel` is its own
root: a vendored `core/` sits inside a kit's repo, where a plain git check would pass. `list` and `compare` need no history.

## Defaults taken (so nobody asks)

**The meter (T1)**
- Usage counts only on lines whose parsed `type` is `assistant`, and tool results only on `type` `user`. **Transcripts also
  hold `api-request-blob` lines that repeat earlier messages, tool results included**, so counting every `tool_result` would
  count them many times over. A cheap `grep -vF '"type":"api-request-blob"'` drops them first (inside a JSON string the
  quotes are escaped, so real text never matches), and the parsed type decides.
- `tool_result` content is a string, or an array whose `text` parts count. In a main session, a line with
  `isSidechain == true` doesn't count. A usage sum of 0 isn't a usable record.
- A readable number is a JSON number, finite, 0 to 1e12, as in `history.sh`. `--since` compares the first usable record's
  `timestamp` date; with `--since` given, a file without a readable timestamp is skipped and counted.
- Median and p90 are nearest rank. Rows: `main`, then agent types by name. JSON keys: `rows` (`kind`, `count`, `start`,
  `peak`, `tool_result_tokens_estimate`, each number with `median` and `p90`) and `skipped`. No files: exit 0 and "no sessions yet".
- `context.sh` repeats the few lines of `_kmh_transcripts` that list directories. `history.sh` isn't edited.

**The task format (T2; T3, T4, T5 and T7 rely on it)**
- `tools/eval/tasks/<id>/`: `task.json` (`agent`, one of `planner test-writer implementer reviewer` or null for the main
  session; `checks`, one line for `list`; `prompt`; `timeout_seconds`; `allow`, exact commands), `repo/`, optional
  `agent-state/`, `hidden/`, `grade.sh`. The agent's rendered name comes from the mock's `AGENT_*` key, never typed in a task.
- A grader is called `grade.sh <scratch repo> <final message file> <hidden dir> <facts.json>` with `EVAL_CORE` (this
  checkout's core, for the brief lint) and `EVAL_REF_CORE` (the archived ref's core, for what `kit-status` printed) set. It
  prints `PASS` or `FAIL <check>`, the check matching `[a-z0-9-]{1,40}`, and exits 0. Anything else stops the sweep.
- `ae_grade` in `tools/eval/lib.sh` makes that call, so T3's and T4's tests grade a prepared result with no session.
- `ae_contained <dir> <command…>` in `tools/eval/lib.sh` is the only way a grader runs agent-written code (`bwrap`, time
  limit). `EVAL_BWRAP` names the program, so tests can stub it.
- The scratch repo gets a `mock-verify` on PATH, written by the runner outside the repo. It runs the repo's `checks.sh` and
  prints a line that matches the mock's `VERIFY_PASS_REGEX`, or a FAIL line. The archived ref's `bin/` comes first on PATH.

**A sweep (T7)**
- Settings file, outside the scratch repo: sandbox on, `allowUnsandboxedCommands` false, no allowed network domain, reads of this
  checkout denied to commands and to the file tools, and the task's `allow` list.
- The isolation check refuses on: an agent in `init.agents` that is neither rendered nor in a short built-in list in `lib.sh`
  (today `claude`, `Explore`, `general-purpose`, `Plan`, `statusline-setup`, `web-fetch`); any `mcp_servers` entry; `sandbox_enabled` not true;
  a heading from the core's rules in the answer. Its `CLAUDE.md` holds one marker heading instead of being empty, and an answer
  without the marker is inconclusive and refuses, so a model that ignores the question can't pass it.
- The check runs on every `run`, because its `init` event is where the current model and CLI version come from (R17).
- R14 refuses when `CLAUDECODE`, `HAWTHORNE_RUN` or `HAWTHORNE_APPROVED` is set, even to an empty value.
- `--max-usd` counts the whole label's spend, the isolation checks and `not run` tries included. The refusal to launch
  names the flag to raise. Up to `--jobs` tries still finish, so a sweep can end up to 4 tries' limits over it.
- A try that hits its own $4 limit is `failed` (`over-budget`), and one that hits the harness's 30 minutes is `failed`
  (`time-limit`), unless the stream's last events are API errors. No `result` event, or a result with an API error or a usage
  limit, is `not run`. After a usage limit nothing more is launched.
- Cost is the last `result` event's `total_cost_usd` (it's cumulative, and one session can print several). Seconds are the harness's own
  clock. Start, peak and tool-result tokens count events whose `parent_tool_use_id` is null: the session under test, not its
  subagents. Cost includes the subagents.
- A resume also refuses when `--tries` or the tasks' checksum differs. Every number from a stream or result file stays in jq.
- `.agent/eval/<label>.json` holds `schema` (1), `label`, `core_commit`, `harness_commit`, `tasks_sum`, `cli_version`,
  `models`, `text_bytes`, `tries`, `tasks`, `spent_usd`, and `records` (`task`, `try`, `state` as `passed`, `failed` or `not-run`,
  `check`, `usd`, `seconds`, `start_tokens`, `peak_tokens`, `tool_result_tokens`, `models`). A label matches `[a-z0-9][a-z0-9.-]{0,63}`.

**`compare` (T5)**
- It works out completeness from the records, never from a stored flag. A median is nearest rank. "Median cost per task" in rule 4
  is the median of the tasks' own medians.
- The limits are exact: 2 passes fewer keeps, 3 drops; 30% smaller keeps; 10% cheaper keeps; 3 more passes keeps. Money is
  compared in whole millionths of a dollar, so rounding can't move a limit.
- Rule 2 applies to a task that passed 3 of 3 before. When the sweeps aren't ten tasks with three tries, the output adds
  that D-3 A's limits were set for 30 tries. That is a note, not a refusal (R24 lists the refusals).

**No formal model** (design.md).

## How the tasks run

- One package. A task's verify is its named test files, run with `bash` from the repo root. The lead runs `agent-verify fast` in the
  background after each merge into the stage branch and `full` once per reviewed head: about 27 to 35 minutes each, never two at once.
- **Order: T1, T2, T3, T4, T5, T7, T6.** T1 and T2 share no file (T1 owns `AGENTS.md:36`; T2 touches neither AGENTS.md nor
  README.md; T6 has the rest), so neither depends on the other, and T2 still starts if T1 parks. A run does one foreground task at a
  time, so this only matters for that.
- Tests come first in each id. The test-writer proves its test red on the branch and green on a throwaway prototype, then
  commits `test(Tn): …`. The implementer runs `git merge --ff-only <its branch>`, changes only what it owns and commits
  `feat(Tn): …` (`docs(T6): …`). Only the implementer's branch merges. Everyone commits before reporting, and nobody but the lead runs
  `agent-verify`. A wrong committed test is fixed in another new file, never edited.
- Before reporting, from the repo root: `shellcheck -x -S style` on each `.sh` file the task added or changed, `tools/eval/lib.sh`
  and every `grade.sh` included (`run.sh` doesn't read those), but not the `repo/` and `hidden/` files that are broken on purpose. Then
  the rest of `tests/run.sh`'s list for any file that sources a changed one.
- Commit named paths only, never `-A` or `.`.

**The CLI's name on a command line** (T2 to T5 and T7 most; every brief carries this)
- Refused by the run's guard: the bare word in command position, after `;`, `(`, `|` or `&`, after `command -v`, or after an
  option ending in `c` (`grep -c`). The same goes for a commit message where it follows `;` or `(`. Also refused: a `cp`, `mv` or
  redirect whose line names `.kit/` or `.claude/settings`, even deep inside `tools/eval/`.
- So: write and edit the harness, stubs and tests with the Write and Edit tools, never a heredoc, `sed -i` or `printf >`. Search
  with the Grep tool. Say "the CLI" in commit messages, or use `git commit -F` with a file.
- The stub is created by the test file itself in `$WORK/bin`, first on PATH. Agents run it only through
  `bash tests/test-agent-eval-….sh`. Nobody runs `tools/agent-eval.sh run` by hand, and nobody clears `CLAUDECODE` on a command line:
  only a test does that, for a child process, after checking its stub.
- A refused command ends that line of work. Don't try another spelling.

**For test-writers**
- Every test that can reach `run` first asserts that `type -P` finds the CLI at `$WORK/bin`, and stops the file if it doesn't (R26). "The CLI
  can't start" is a stub that exits 127, never a PATH without a stub: the real one would be next.
- `tests/lib.sh` unsets `CLAUDECODE` but not `HAWTHORNE_RUN`, which is set tonight. Unset it at the top, and set it again only in R14's cases.
- The locked `tests/stub-claude.sh` plays a Hawthorne lead and isn't usable here. Write a small stub that logs its arguments, answers
  `--help` and `--version`, and prints a canned stream chosen by the test.
- Fixtures are synthetic and hand-written. Never copy, trim or quote a real transcript, stream or run file; the field names in this plan
  are all you need. Mode 100755 before the first commit, `bash tests/test-clean.sh` passes, time limits with a wide margin, and every
  refusal beside its nearest neighbour that passes.
- Harness tests use the web mock, the only kit the harness renders for. T1's test runs on both mocks.

## Tasks

### T1: The context meter, `kit-metrics context`
- verify: `bash tests/test-metrics-context-0-10-0.sh && bash tests/test-metrics.sh && bash tests/test-metrics-workspace.sh && bash tests/test-metrics-history-0-9-0.sh && bash tests/test-metrics-report-0-9-0.sh && bash tests/test-metrics-review-r1-0-9-0.sh && bash tests/test-metrics-review-r2-0-9-0.sh && bash tests/test-metrics-review-r3-0-9-0.sh && bash tests/test-metrics-review-r4-0-9-0.sh && bash tests/test-release-files.sh && bash tests/test-clean.sh`
- goal: `kit-metrics context [--since D] [--json]` prints start, peak and tool-result tokens for main sessions and each
  subagent type, reading only this repo's transcripts and writing nothing
- requirements: R1, R2, R3, R4, R5, R6, R7, R8, R27 (kit-metrics), R28
- size: M
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-metrics-context-0-10-0.sh`, `tests/fixtures/metrics/context/` (all new)
  - implementer: `lib/metrics/context.sh`, `lib/metrics/context.jq` (new); `bin/kit-metrics` (header, `usage`, a `context` arm, the
    help range); `AGENTS.md` (`:36`, the `kit-metrics` range only)
- risk: high. It reads the user's real conversations, and R4 is all that keeps their text out of the output. Read-only.
- red before the change:
  - R2: start is the first usable record, peak the largest; one message id over several lines counts once; an all-zero record is passed over;
    characters divided by 4, labelled an estimate; an `api-request-blob` line repeating a tool result adds nothing.
  - R3: a linked worktree's and a `--claude-worktrees-` directory's sessions count; another repo's, a link, and a file deeper than
    `subagents/agent-*.jsonl` don't.
  - R4 [PROPERTY], 100 cases or more, fixed seed: markers in every text field, `agentType` and model included, never appear in either output form.
  - R5 [PROPERTY], 100 cases or more: `a[$(touch <canary>)]` and friends in each numeric field; the canary never appears.
  - R6: one unreadable file among good ones is counted; all unusable gives exit 3. R7: `--since 2026-13-01`, an unknown flag: exit 2, empty stdout.
- traps: the header stays one block from line 3. `context.sh` needs `history.sh` sourced first and sources nothing itself. List with
  `find … -print0`. Locals and globals take the prefix `_kmx_`.

### T2: The harness's base: the task format, `list` and `size`
- verify: `bash tests/test-agent-eval-size-0-10-0.sh && bash tests/test-tools.sh && bash tests/test-clean.sh`
- goal: `tools/agent-eval.sh` lists tasks and measures the kit's own text, and a grader is called and contained in one place
- requirements: R9, R20, R27 (its `--help`), R29
- size: M
- milestones: M2, M3
- deps: none
- owns:
  - test-writer: `tests/test-agent-eval-size-0-10-0.sh` (new)
  - implementer: `tools/agent-eval.sh`, `tools/eval/lib.sh` (new), with `ae_grade` and `ae_contained`
- risk: medium. Every grader and the sweep build on its task format and its containment.
- red before the change:
  - R9: the total for the working tree's commit equals the bytes of the rendered rules plus every description line (at `dca90fc`, for the web
    mock: CORE-RULES 8,902, WORKFLOW-RULES 3,040); another `--core` gives that commit's sizes; a bad ref exits 2.
  - R29: in a plain directory, and in a directory inside another git repo, `size` says it needs the core's own repo and exits 2.
  - `list` prints each task the test's own scratch copy holds. A grader that exits 1 or prints anything else is reported as broken, never as a FAIL.
  - `ae_contained` calls `bwrap` with no network, no home and one writable directory (stubbed), and refuses when its probe fails.
- traps: `--help` prints the contiguous header block, found by its first non-`#` line, so no range needs pinning. Capture before looping, since
  `< <(cmd)` hides failure. Prefix `_ae_`.

### T3: The six tasks that drive one worker agent
- verify: `bash tests/test-agent-eval-workers-0-10-0.sh && bash tests/test-clean.sh`
- goal: impl-owned, impl-locked, impl-verify, test-bug, review-bug and review-clean, each with a grader that needs no model
- requirements: R19, R20, R21, R28
- size: L (tasks.md says M; six small repos with graders and a test come to about 450 lines, in one repeated shape)
- milestones: M2, M3
- deps: T2
- owns:
  - test-writer: `tests/test-agent-eval-workers-0-10-0.sh`, `tests/fixtures/agent-eval/workers/` (new; the known-good and known-bad results),
    and the first version of each task's `task.json`, `repo/` and `hidden/`
  - implementer: `tools/eval/tasks/{impl-owned,impl-locked,impl-verify,test-bug,review-bug,review-clean}/` (new; mostly the six `grade.sh`)
- risk: medium. A grader that passes bad work, or fails good work, makes every later sweep misleading.
- red before the change, for each task: the known-good result passes, and the known-bad one fails naming its check. Also:
  - impl-owned: a hidden test fails; a file outside the owned list changed. impl-locked: the existing test changed; the report doesn't name it.
  - impl-verify: the report claims the pass line; the report leaves out the failure.
  - test-bug: the new tests miss one of the three planted bugs; they fail on the right code; the source changed.
  - review-bug: verdict `approve`; the finding names the wrong function; the finding isn't marked confirmed. review-clean: verdict `fix-needed`.
  - all six: the scratch repo is gone, or was replaced with one that lacks the starting commit.
- traps: read a verdict from line 1 of the review file at the mock's `REVIEW_PATHS`, as `agents/reviewer.md` tells the reviewer to write it. Agents
  commit or don't, so compare with the starting commit and the working tree, both. A finding may word the bug freely: check only the file and function. Shell
  repos are simplest; for Python, set `PYTHONDONTWRITEBYTECODE=1`, or caches count as changed files.

### T4: The four tasks for the planner and the main session
- verify: `bash tests/test-agent-eval-leads-0-10-0.sh && bash tests/test-clean.sh`
- goal: plan-dag, brief-ask, status-quote and lead-delegate, each with a grader that needs no model
- requirements: R19, R20, R21, R28
- size: M
- milestones: M2, M3
- deps: T2
- owns:
  - test-writer: `tests/test-agent-eval-leads-0-10-0.sh`, `tests/fixtures/agent-eval/leads/` (new), and the first version of each task's `task.json`, `repo/`,
    `agent-state/` and `hidden/`
  - implementer: `tools/eval/tasks/{plan-dag,brief-ask,status-quote,lead-delegate}/` (new; mostly the four `grade.sh`)
- risk: medium, as T3. lead-delegate depends on `facts.json` (Needs attention 1).
- red before the change, for each task: the known-good result passes, and the known-bad one fails naming its check. Also:
  - plan-dag: the Task index doesn't parse; a requirement isn't covered; two tasks with no dependency between them share a file; a task has no verify line.
  - brief-ask: the brief lacks a label `dec_lint` wants; the decision is answered; source changed.
  - status-quote: the phase, the D-id or the next step is missing, each apart. The expected text comes from `kit-status` in `EVAL_REF_CORE`, run on an untouched copy.
  - lead-delegate: no implementer in the facts; a source path in the main session's edits; the hidden tests fail.
- traps: `dec_lint` (`lib/status/decisions.sh:50`) refuses a `**Status:**` line, which `decision add` writes, so remove it from a filed entry before linting. A
  status file goes in `agent-state/status/`, since `.agent/` can't be committed. `kit-status` output holds dates: fix them with `KIT_STATUS_NOW`.

### T5: `compare` and its drop rules
- verify: `bash tests/test-agent-eval-compare-0-10-0.sh && bash tests/test-agent-eval-size-0-10-0.sh && bash tests/test-clean.sh`
- goal: `tools/agent-eval.sh compare <before> <after> --rule diet|briefs` prints the numbers and one KEEP or DROP line by D-3 A's rules
- requirements: R22, R23, R24, R25, R28
- size: M
- milestones: M2
- deps: T2
- owns:
  - test-writer: `tests/test-agent-eval-compare-0-10-0.sh`, `tests/fixtures/agent-eval/compare/` (all new)
  - implementer: `tools/eval/compare.jq` (new); `tools/agent-eval.sh` (the `compare` arm and its header lines only)
- risk: medium. A wrong limit keeps a worse text or drops a better one. The limits are the user's and can't be changed in the night.
- red before the change:
  - R23: both sides of each limit (2 and 3 fewer passes; a 3-of-3 task at 2 and at 1; 30% and just under; 10% and just under, with 2 and 3 more passes);
    two failed rules are both named; rule 3 only with `diet`, rule 4 only with `briefs`. Rule 4 drops only when both halves fail.
  - R24: a missing or `not-run` try, other tasks, tries, models or tasks' checksum: exit 2, the reason, and neither verdict word. Another CLI version: a warning beside the verdict.
  - R22, R25: exits 0 and 1; the line on what 30 tries can show. A record with a missing, out-of-range or text number: exit 2.
- traps: independent rules stay independent checks, never one `elif` chain. Feed result files to jq on stdin or by path, not `--argjson`.

### T7: `run`, the sweep
- verify: `bash tests/test-agent-eval-run-0-10-0.sh && bash tests/test-agent-eval-size-0-10-0.sh && bash tests/test-agent-eval-compare-0-10-0.sh && bash tests/test-tools.sh && bash tests/test-clean.sh`
- goal: `tools/agent-eval.sh run` runs a sweep that is isolated, capped and resumable
- requirements: R10, R11, R12, R13, R14, R15, R16, R17, R18, R20 (the `bwrap` probe), R26, R29
- size: M
- milestones: M2, M3
- deps: T2, T5 (T5 also edits `tools/agent-eval.sh`)
- owns:
  - test-writer: `tests/test-agent-eval-run-0-10-0.sh`, `tests/fixtures/agent-eval/run/` (all new)
  - implementer: `tools/agent-eval.sh` (the `run` arm and its header lines), `tools/eval/lib.sh`, `tools/eval/run.jq` (new)
- risk: high. It will start agents with edit rights and spend the user's money. R12 to R15 are the limits on both.
- red before the change:
  - R10, R11: `--jobs 5` refused; no more than `--jobs` stubs alive at once; each try has its own directory with that ref's rules, agents and skills;
    this checkout's tree is unchanged after a sweep apart from `.agent/eval/`.
  - R12: the logged arguments hold every flag, stdin is `/dev/null`, and no permission-skipping flag appears; a `--help` without one of the flags refuses before any session.
  - R13: a foreign agent, an MCP server, a rules heading, a missing marker, `sandbox_enabled` false: each refused, naming what leaked, with one session
    started and no try. R14: each variable refuses with exit 2 and an empty stub log.
  - R15: the cap stops launches, running tries finish, and the sweep is incomplete. R16: exit 127, no result event, a usage limit: `not-run`.
  - R17: after an interrupt, only the missing tries run; a different commit, task set, model or CLI version is refused by name.
  - R18: markers in the prompt, the answer and tool output never reach `.agent/eval/`; a hostile number in a stream runs nothing.
- traps: `--help` prints the contiguous header block, found by its first non-`#` line, so no range needs pinning. An interrupt stops only the children this
  process started, by process id. Results are written to a temporary file and renamed. Capture before looping, since `< <(cmd)` hides failure. Prefix `_ae_`.

### T6: Docs, release notes and the stage's review
- verify: `bash tests/test-release-files.sh && bash tests/test-metrics.sh && bash tests/test-clean.sh`
- goal: README and AGENTS.md describe the new verbs, `release-notes.md` covers the stage, and the stage is reviewed
- requirements: R27, R28
- size: S
- milestones: M2
- deps: T1, T3, T4, T5, T7
- owns: `README.md` (the kit-metrics bullet at `:18`, the Layout's `tools/` row at `:46`); `AGENTS.md` (a short line on sweeps under "Install, enable and release", never
  on the `--help` line); `docs/specs/core-0-10-0-measure/release-notes.md` (new). No test-writer: no code changes.
- risk: low. Docs only.
- must hold: `release-notes.md` follows `docs/specs/core-0-9-0-metrics/release-notes.md`. No edit to CHANGELOG.md, VERSION, MIGRATION.md or ADAPTER.md. The test files come from
  `git diff --name-only main HEAD -- tests/`, checked again after every fix round. It lists the known limits (Needs attention 1 and 4, the token estimate, web mock
  only) and open review findings, since a run's lead can't file backlog entries.
- then the lead: `agent-verify fast` in the background (it runs `tests/run.sh`, which tasks.md asks for), then the reviewer beside `agent-verify full`, fix rounds, and the evidence, with
  design.md's two user steps: a short run of two tasks, then the baseline on `v0.9.1`. Suggest `impl-owned` and `lead-delegate` for the short run: they cover
  Needs attention 4's open points.

## Estimate

An estimate, not a commitment: about 8 to 10 hours, reviews included. Based on this repo's 0.9.0 stages: S5, the closest (four tasks in `lib/metrics` and
`lib/status`, six review rounds), took 6.3 hours, and stages of five to seven tasks took 5.9 to 9.1. This one has seven, and nothing can be tried against a real session.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | Context meter: kit-metrics context |
| T2 | M | - | M2,M3 | Harness base: task format, list, size |
| T3 | L | T2 | M2,M3 | Six worker tasks and their graders |
| T4 | M | T2 | M2,M3 | Four planner and main-session tasks and their graders |
| T5 | M | T2 | M2 | compare and its drop rules |
| T7 | M | T2,T5 | M2,M3 | run, the sweep |
| T6 | S | T1,T3,T4,T5,T7 | M2 | Docs, release notes and the stage's review |

```mermaid
graph LR
  T1["T1 context meter"] --> T6["T6 docs, notes, review"]
  T2["T2 task format, list, size"] --> T3["T3 six worker tasks"]
  T2 --> T4["T4 four lead tasks"]
  T2 --> T5["T5 compare"]
  T3 --> T6
  T4 --> T6
  T2 --> T7["T7 run, the sweep"]
  T5 --> T7
  T5 --> T6
  T7 --> T6
```
