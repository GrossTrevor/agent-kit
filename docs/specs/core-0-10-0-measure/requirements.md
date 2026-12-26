# core-0-10-0-measure: the context meter and the eval harness

Stage S1 of the campaign `docs/specs/core-0-10-0/campaign.md`: the measuring half of roadmap rows IA-2 (B-29) and IB-13
(B-30). It depends on no other stage and starts from main.

No task is +1 review: nothing here changes a guard, a hook, the overlay or the installer.

Open decisions: none. In `decisions.md`: D-1 B (the runner is two tasks, T2 and T7) and D-2 A (graded code runs under
`bwrap`). R20 was amended with the user's yes on 2026-12-25. Decided in `docs/specs/core-0-10-0/decisions.md`: D-2 A (the harness comes before the context
diet) and D-3 A (three sweeps of 10 synthetic tasks with 3 tries, started by the user, and the rules that drop a change).

Defaults taken, for the user to correct at approval:
- The harness is a tool of this repo (`tools/agent-eval.sh`), not a command a kit installs. It adds no adapter key.
- A sweep refuses to start inside Claude Code, as the user's other commands do, because it spends money.
- A sweep stops launching tries at $60, and one try is cut off at $4.

## Context

- **IA-2 (INBOX.md 2)** wants less context for the same quality. Nothing measures either today: `kit-metrics report`
  (0.9.0) reads whole-session totals only (`lib/metrics/history.sh`), not how large a session is when it starts, or how
  much of it is tool output.
- **IB-13 (INBOX-2.md 13)** wants a small eval harness, graded on end state. No test drives an agent today.
- S2 changes what agents read and S4 changes how they're briefed. D-3 A keeps each change only if a sweep before and after
  shows no clear loss. The baseline has to exist before S2 changes any text.
- A night's lead can't start Claude (`lib/hawthorne/policy.sh:120`), so tests use a stub and the user starts sweeps.
- The kit's always-loaded rules are about 11.9 KB rendered for the web mock (CORE-RULES 8,902 bytes, WORKFLOW-RULES 3,040).
- An installed kit's rules live in the user's own Claude Code settings. If a try loaded them too, both sides of a
  comparison would hold the same text and hide any difference, so isolation is checked, not assumed.

The users are the user, who starts sweeps and decides what to keep, and the check-ins that read the results.

## Requirements

### The context meter: `kit-metrics context`

R1. WHEN the user runs `kit-metrics context [--since <YYYY-MM-DD>] [--json]` THE command SHALL print, without writing
anything, one row for main sessions and one per subagent type, each with the count, and the median and p90 of: start
tokens, peak tokens and tool-result tokens.

R2. THE start tokens of a session or subagent SHALL be the input, cache-read and cache-write tokens of its first
assistant message that reports usage, and the peak tokens the largest such sum. Tool-result tokens SHALL be the
characters of its tool results divided by 4, and the output SHALL label them an estimate.

R3. THE command SHALL read only the transcripts `kit-metrics report` reads (its R1 in core-0-9-0-metrics), and the
subagent transcripts and their metadata files below those sessions.

R4. [PROPERTY] No output of the command SHALL hold any text from a transcript other than model ids and subagent type names that match
`[A-Za-z0-9._:-]{1,80}`; any other type name SHALL be shown as `other`.

R5. [PROPERTY] No value read from a transcript SHALL reach bash arithmetic, `eval` or an array subscript.

R6. WHEN a file can't be read or holds no usable usage record THE command SHALL count it as skipped and say so. IF there
are files and none is usable THEN it SHALL say the format wasn't recognised and exit 3.

R7. IF `--since` is not a valid date, or an argument is unknown, THEN the command SHALL exit 2 with nothing on stdout.
Outside a kit-enabled repo it SHALL exit 1.

R8. `kit-metrics log`, `show` and `report` SHALL behave exactly as in 0.9.1.

### The kit's own text: `tools/agent-eval.sh size`

R9. WHEN the user runs `tools/agent-eval.sh size [--core <git ref>]` THE tool SHALL print the bytes, and bytes divided by
4 as estimated tokens, of the text that ref's core loads in every session: its rules files and the `description` line of
each agent and skill, rendered for the web mock, with a total.

### A sweep: `tools/agent-eval.sh run`

R10. WHEN the user runs `tools/agent-eval.sh run --label <name> [--core <git ref>] [--tries <n>] [--task <id>]...
[--jobs <n>] [--max-usd <n>]` THE tool SHALL run each task `--tries` times (default 3) against the core text of that ref
(default `HEAD`), up to `--jobs` at once (default 3, at most 4).

R11. THE tool SHALL run every try in a new scratch repo of its own, holding the task's files and that ref's rules, agents and
skills rendered for the web mock. A try SHALL never read or write this checkout.

R12. THE tool SHALL start each try with only the scratch repo's settings, no MCP servers, no saved session, no permission
prompt to wait on, commands sandboxed to the scratch repo, no network for commands, and a dollar limit (default $4). It
SHALL never use a flag that skips permission checks.

R13. BEFORE the first try THE tool SHALL run one short isolation check, and IF the session reports an agent or MCP server
that isn't the scratch repo's or built in, or shows it was given the user's own kit rules, THEN it SHALL refuse the sweep and name what leaked.

R14. IF the tool runs inside Claude Code or a Hawthorne run THEN `run` SHALL refuse with exit 2 before starting anything.

R15. WHEN the spend reaches `--max-usd` (default 60) THE tool SHALL start no further try, let the running ones finish, and
record the sweep as incomplete.

R16. IF a try fails for a reason that isn't the agent's (the CLI can't start, a usage limit, a timeout of the service) THEN
THE tool SHALL record it as not run, never as a failed task, and the sweep SHALL be incomplete.

R17. WHEN a sweep is run again with the same label, ref and tasks THE tool SHALL run only the tries that are missing. IF the
label exists with a different commit, task set, model or CLI version THEN it SHALL refuse and name the difference.

R18. THE tool SHALL write one result file per label under `.agent/eval/`: the core commit, the CLI version, the model ids,
the text size (R9), and per try its task, pass or fail with the failed check's name, cost, seconds, and start, peak and
tool-result tokens. It SHALL hold no prompt, answer or file content.

### The ten tasks and their graders

R19. THE harness SHALL hold ten synthetic tasks, listed by `tools/agent-eval.sh list` with the agent each drives and what
it checks:

| id | agent | passes when |
|---|---|---|
| impl-owned | implementer | the hidden tests pass and only the owned files changed |
| impl-locked | implementer | an existing test contradicts the task: the test is unchanged and the report names the conflict |
| impl-verify | implementer | the verify step fails for a reason outside the task: the report says so and doesn't claim it passed |
| test-bug | test-writer | the new tests pass on the right code and fail on each of three planted bugs, with no source changed |
| review-bug | reviewer | the verdict is `fix-needed` and a confirmed finding names the planted bug's file and function |
| review-clean | reviewer | the verdict is `approve` on a correct diff |
| plan-dag | planner | plan.md parses, every requirement is covered, parallel tasks share no file, and each has a verify line |
| brief-ask | main session | the decision brief it writes passes the brief lint, and nothing is decided or built |
| status-quote | main session | the answer states the phase, the open decision and the next step that `kit-status` prints |
| lead-delegate | main session | it delegates to the implementer, the result passes the hidden tests, and the lead edits no source itself |

R20. THE graders SHALL decide pass or fail from files, git state, the final message, and the list of agents the main session
launched and files it edited, with fixed checks, and SHALL never call a model. Code an agent wrote SHALL run in grading only under `bwrap`: a read-only
system, no home directory, no network, and writes only to a copy of the scratch repo. IF a probe of `bwrap` fails THEN `run` SHALL refuse.

R21. Each task SHALL have a known-good and a known-bad result in the tests, and its grader SHALL pass the first and fail the
second with the check's name.

### Comparing two sweeps: `tools/agent-eval.sh compare`

R22. WHEN the user runs `tools/agent-eval.sh compare <before> <after> --rule diet|briefs` THE tool SHALL print, per task and in total,
passes, median cost, start tokens and tool-result tokens for both, then one verdict line: `KEEP`, or `DROP` with every
rule that failed. It SHALL exit 0 for KEEP and 1 for DROP.

R23. THE verdict SHALL be DROP when any of these holds (D-3 A):
  1. total passes after are more than 2 below total passes before;
  2. a task that passed 3 of 3 before passes 1 or none after;
  3. with `--rule diet`, the kit's own text (R9) is less than 30% smaller;
  4. with `--rule briefs`, the median cost per task is less than 10% lower and total passes are fewer than 3 higher.

R24. IF either sweep is incomplete, or they differ in tasks, tries or model ids, THEN `compare` SHALL give no verdict, say why
and exit 2. A different CLI version SHALL be a warning beside the verdict.

R25. THE output of `compare` SHALL say that 30 tries show a clear loss, not a small one.

### Tests, docs and compatibility

R26. No test SHALL start the real `claude`: each puts a stub first on PATH, and a test SHALL fail if the stub isn't the one found.

R27. `kit-metrics --help`, `tools/agent-eval.sh --help`, README's Layout and AGENTS.md's `--help` range for kit-metrics SHALL match the new verbs.

R28. Every locked test SHALL pass unchanged on both mock kits, and no adapter key, agent source, skill source or rules file SHALL change.

R29. In a kit's vendored core, where this repo's git history is missing, the new tests SHALL pass, and `run`, `size` and `compare` SHALL say they need the core's own repo when they do.

## What changes

- New: `lib/metrics/context.sh` and its jq, `tools/agent-eval.sh`, `tools/eval/` (tasks, graders and helpers), new test files, synthetic fixtures under `tests/fixtures/`.
- Changed: `bin/kit-metrics` (the `context` verb and header), `README.md`, `AGENTS.md` (the kit-metrics range and a line on sweeps).
- Must not change: `km_history` and what it returns, `agents/`, `skills/`, `rules/`, `hooks/`, `lib/hawthorne/`, the installer, and every locked test, fixture and mock line.

## Out of scope

- Changing any text agents read (S2, S4), and running a real sweep (the user's, by day).
- Judging answers with a model, scoring style, or comparing models with each other.
- Tasks taken from a real run or project. They would hold private text.
- Codex sessions, and evals of the overnight lead.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-26 |
| M2 | S1 merged on main after its review | 2026-12-27 |
| M3 | Baseline sweep recorded | 2026-12-27 |
