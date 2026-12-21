# core-0-9-0-report: plan

Stage S4 of the campaign core-0-9-0: the morning report's run-file numbers (B-180), run notes, wip branches and the
night's action scripts (C-34), review units (B-138) and the lead's structured output (B-74, +1 review). One spec, one
stage branch, seven tasks. It runs unattended as one Hawthorne night, one foreground task at a time.
Inputs: requirements.md (R1-R33, M1, M2), design.md, tasks.md (T1-T7), decisions.md (D-1 A and D-2 A, both decided),
campaign.md (S4's exit criteria, Scope limits, Delegation). Every decision in the `repo` log is decided. Line numbers
are main's at `7a5335f`, which holds S2 (core-0-9-0-approve) but not S3 (core-0-9-0-locked, unmerged).

## Open questions

None. D-1 (A: fall back, record `json_schema: "off"`) and D-2 (A: the skill's text at S6's check-in) are decided.
Every gap the spec leaves is settled under "Defaults taken", inside the campaign's Delegation ("where new code sits",
"names of private functions", "message wording"). Nothing here needs a production action. Pushes, PRs, merges and
installs are the user's.

## Needs attention

1. **No locked edit tonight.** The recount below found no locked test, fixture, render sum or pinned source that this
   plan turns red, provided each task keeps the constraints it names there. The tightest three:
   - `hawthorne --help` stays at 29 lines (`tests/test-hawthorne-approved-copy.sh:383`): T2's `note` and T3's
     `--branch` go on the existing lines 25 and 23 of `bin/hawthorne`. tasks.md lets the header grow and AGENTS.md's
     range move; that would turn the locked test red, so this plan forbids it and AGENTS.md doesn't change.
   - Every existing stub `claude` answers `--help` without `--json-schema`, so with D-1 A every existing session's argv
     is 0.8.3's (`test-hawthorne-session-env.sh:79-90`, `test-hawthorne-session-time-0-9-0.sh`,
     `test-hawthorne-approved-copy-sessions.sh:189-193`).
   - The mocks' new `kit_review_units` exits 3 unless its own variable is set, and never writes `MOCK_CALL_LOG`, so the
     byte-for-byte report and handoff fixtures hold (R20, R32).
2. **The order differs from tasks.md: T1 → T3 → T4 → T2 → T5 → T6 → T7, a chain.** tasks.md leaves T2 with no
   dependency, so T2 would sit beside T1, T3 and T4 in the DAG while all four edit `lib/hawthorne/report.sh` and T1, T2
   and T3 edit `lib/hawthorne/run.sh`. Parallel tasks may share no owned file, so the plan chains them. T2 goes after T4,
   not after T1, which keeps tasks.md's property that a parked T2 (notes) doesn't stop wip branches and action scripts.
   B-180 still runs first and the launcher (T6) last. `report.sh` isn't split: within it, each function's lines have the
   owners in "How the tasks run".
3. **+1 review: T6 (the run launcher, B-74).** Its fix round gets its own review before the merge, and that round's
   brief forbids changes beyond the findings it names (AGENTS.md). Budget one more round (M2 on 2026-12-23). The review
   goes at `.agent/review/ship/<stage branch>.md`, written to the main checkout's absolute path (CLAUDE.local.md, 0.8.0).
4. **Tonight's run uses the installed release (0.8.3).** The `hawthorne` on PATH is 0.8.3's, so the night's lead has no
   `note` verb, no `park --branch` and no structured output. S4's code is exercised only by its tests. The skill's text
   (design.md, "The skill's text") waits for S6's check-in (D-2 A).
5. **S3 is unmerged.** S3 also changes `bin/hawthorne` (a source line after `:39`), `lib/hawthorne/run.sh`
   (`cmd_init`, `cmd_preflight`, `cmd_questions`), `lib/hawthorne/session.sh` (`cmd_start`, `cmd_resume`,
   `hw_refuse_weakened`) and MIGRATION.md (lines before "Stage S9 completes this section."). S4 owns none of those
   functions, so those files merge cleanly, except MIGRATION.md: both stages insert at the same place, so whichever
   merges second has a conflict that keeps both blocks. Merged before tonight's start, preflight merges S3 in first.
6. **`agent-verify fast` and `full` take 27-28 minutes.** Start each in the background and wait for it. Never run two at
   once, or beside another test run. `full` runs once per reviewed head. `tests/test-moab.sh` (T6's verify) and
   `tests/test-contract.sh` are the slowest single files.
7. **Where the structured result sits in a stream-json result event hasn't been probed** (design.md). T6 reads
   `.structured_output`, and `.result` when it parses as a JSON object. The lead's hand-off gives the user an optional
   one-call probe as an action script, run from their own shell: one `claude -p --output-format stream-json --verbose
   --json-schema <the schema file's text>` call whose last result event's keys are printed. Review r1 checks the answer.
8. **No e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec
   changes shell libraries and the run launcher, and the new tests drive the real `hawthorne` and `kit-status` on
   scratch copies of both mocks.
9. **Known limits for T7's release notes.** None is fixed tonight, and each is outside what requirements.md lets change:
   - action scripts are selected by mtime: one whose mtime the night set back isn't listed (design.md);
   - a CLI that lists `--json-schema` but rejects it fails the session at launch; `--help` is read again only on the
     next supervisor start (design.md);
   - a spec's notes show in the report only when the spec has a Morning actions section (Defaults); the run file's
     `.md` always shows them;
   - R20 holds for templates without `unit-step:` or `spec-step:` lines: 0.8.3 printed those lines as commands
     (Defaults);
   - the lead's structured result is the lead's claim, recorded and reported only (R29);
   - the hawthorne skill doesn't mention the new verbs until S6's check-in (D-2 A).
10. **The exit criteria map to tasks** as follows:
    - "every core-0-9-0-report task is done, and `tests/run.sh` passes": T1-T7, then the lead's `full`.
    - "with B-138's adapter function undefined, the morning report is byte-identical to 0.8.3's on both mock kits":
      R32, checked in every task's verify by the locked report tests, and stated in T7's release notes.
    - "defined, a step repeats once per planned review unit, once per spec in a workspace": R21, R22, T5.
    - "`lib/hawthorne/report.sh` puts no run-file value into bash arithmetic without `hw_int` ... command substitution
      ... epoch-sized values": R1-R3, T1; every later task keeps it (Traps), and the review checks the whole file.
    - "no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source": R33; this plan
      has none.
    - `release-notes.md`: T7. The review with the Codex second opinion: the lead, after T7.

## Locked-file recount (every test file on `7a5335f`)

Searched every tracked file under `tests/` (420 files: 382 `test-*.sh`, `tests/lib.sh`, `tests/stub-claude.sh`, the
mocks and `tests/fixtures/*`) for:
- every test that compares the morning report, or its Morning actions section, byte for byte or by fixture;
- every test that compares `kit-status handoff` output, or calls `steps_from_template` or sources `lib/steps.sh`;
- every stub `claude` (72 test files install one): how it answers `--help`, and what it records per call;
- every test that reads a session's argv, counts sessions, or compares the run file after a session;
- every test that pins `hawthorne --help`, AGENTS.md's help ranges, or the `cmd_spec`/`task_park` usage text;
- every test that reads `KA_FUNCTIONS`, `kit-info`'s function rows, the mocks' adapter functions or `MOCK_CALL_LOG`;
- every test that runs `kit-info render` with an unknown or derived name;
- every test that reads `hw_duration`'s output or the report's Timeline;
- every test that writes into `ACTIONS_DIR`.

**The edits the night would need: none.** No locked test, fixture (`kit-info-*.tsv`, `render-0.4.0.sha256`,
`steps-report/*.txt`, `morning-actions-0.4.0.txt`), stub or pinned source has to change.

**No edit, but each holds the implementer to something:**

| locked test | what it pins | the constraint |
|---|---|---|
| `test-hawthorne-approved-copy.sh:380-383`; `test-kit-info-fold.sh:154-166`; `test-release-files.sh:107-124` | `--help` is 29 lines, line 4 and line 7 as they are, the fold line under "/hawthorne run", the last line holds `HAWTHORNE_NOW`; AGENTS.md's `hawthorne` `2,30` prints exactly `--help` | T2 and T3 edit `bin/hawthorne:25` and `:23` in place; no line is added or removed; AGENTS.md doesn't change |
| `test-steps-report.sh`, `test-steps-report-edges.sh` (`tests/fixtures/steps-report/*.txt`); `test-status-handoff.sh` (`morning-actions-0.4.0.txt`, and `kit-status handoff` on both mocks); `test-hawthorne-fold-report.sh`; `test-pipeline-ship-handoff.sh` | the Morning actions section's fence lines and step order, the cleanup step, the handoff's steps, all for runs with no notes, no wip branch, no script and no unit function | every new line or step is printed only when its data exists (R32): a note, a `parked.branch`, a script newer than the run's start, a unit function that answers 0 |
| `test-steps.sh:240-270`; `test-status-handoff.sh:357-379` | sourcing `lib/steps.sh` defines no variable but `STEPS_N` and `STEPS_HEADER_ERE`; calling `steps_from_template` leaves none but `STEPS_N`, `BASH_REMATCH`, `_`; its 8-argument call returns 0 | every new variable in `lib/steps.sh` is `local`; new arguments come after the eighth and default to "none"; no global cache |
| `stub-claude.sh:5` and every test's own stub (`test-hawthorne-session-env.sh:24`, `test-hawthorne-session-time-0-9-0.sh:50`, `test-hawthorne-approved-copy.sh:42`, `test-hawthorne-approved-copy-sessions.sh:48`, `test-hawthorne-settings-files.sh:31`, …) | each answers `--help` as its first argument without recording a call, and lists no `--json-schema` | T6 reads help as `claude --help` (that one argument, stdin `/dev/null`), so no stub records it and every run is `off`: argv byte for byte 0.8.3's |
| `test-hawthorne-session-env.sh:79-90`; `test-hawthorne-approved-copy-sessions.sh:189-193` | `--disallowedTools=AskUserQuestion` one word, the prompt last and once, `--settings` once | with `on`, `--json-schema <schema>` goes before the prompt; with `off`, `args` is unchanged |
| `test-hawthorne-approved-copy-sessions.sh:118-150` (driver calling `( hw_segment … )` per case) | a go case: exactly one session, no `stop_reason`; a stop case: no session, `stop_reason` `other` with a detail; the copy and record unchanged | the help read and `json_schema` write come after the copy check and the spend-cap check; `hw_record_session` never sets `stop_reason`, never dies, and writes nothing under `approved/` |
| `test-hawthorne-session-time-0-9-0.sh:186-203` | `hw_sane_numbers` leaves a normal run file byte for byte unchanged | T6 doesn't touch `hw_sane_numbers`; `.sessions` and `.json_schema` are never defaulted in it |
| `test-hawthorne-approve-review-r1-0-9-0.sh:236-256` | hostile `gate_lines_at_start`/`budget_seconds` run nothing at report time; plain numbers print ` of 2h 00m` and `Lead sessions restarted:** 0` | T1 reads `budget_seconds` as `hw_int '.budget_seconds \| floor'`, so a whole budget prints as before |
| `test-hawthorne-approved-copy.sh:373-377` | the approval hash of fixed run files | the hash covers `tasks[{slug,id}]`, `budget_seconds`, `retries`, `max_usd`, `delegation` and a stage's branches (`overlay.sh:440-441`); notes, `parked.branch`, `sessions` and `json_schema` aren't in it, so writing them overnight never voids the approval. Nothing here changes `overlay.sh` |
| `test-install-keys.sh:96-100`, `:145-148`; `test-install-mocks.sh:171-176`; `test-kit-info-config-trust.sh:76-86`; `test-kit-info-pipeline-places.sh:78-81`; `test-contract.sh:75`; `test-kit-info.sh:32`, `:149` | named functions are in `KA_FUNCTIONS` once and listed defined or not per mock; `kit-info`'s table rows by regex | adding `kit_review_units` to `KA_FUNCTIONS` and to both mocks adds a row and a function; no named row changes. The mocks' existing functions and lines stay as they are |
| `test-migration.sh:199-204` | "## New adapter.sh functions" names every `KA_FUNCTIONS` entry 0.2.3 didn't have | T5 adds the `kit_review_units` bullet in the same commit as the `KA_FUNCTIONS` line, so the test never goes red between T5 and T7 |
| `test-kit-info-fold.sh` (render), `test-kit-info.sh:214`, `test-kit-info-pipeline-places.sh:195-201`, `test-enable.sh:317-325`, `test-kit-info-health-key-refs-0-8-1.sh` | unknown names `NO_SUCH_KEY`, `AGENT_IN_PLAC`, `T14_NO_SUCH_KEY`, `NOT_A_KEY` exit 2 | `is_derived` matches `NOTE_[A-Z][A-Z0-9_]{0,31}` and exactly `UNIT`, `UNIT_REPO`, `UNIT_BRANCH`, `UNIT_ONTO`, `UNIT_TITLE`; none of those names match |
| `tests/fixtures/render-0.4.0.sha256` (via the render tests) | the rendered bytes of every agent and skill | no `agents/*.md` or `skills/*/SKILL.md` names a `NOTE_*` or `UNIT*` variable, so their renders don't move; none is edited (D-2 A) |
| `test-hawthorne-overlay-onfailure.sh:191-197` | MIGRATION.md has one `## 0.8.3 to 0.9.0` heading | T7 adds lines inside it, before "Stage S9 completes this section.", and no heading |
| `test-hawthorne-heartbeat-contract.sh:49-63` | one top-level array in `run.sh` holds the stop reasons | T2 and T3 add no top-level array to `run.sh` that holds a stop reason |
| `test-steps-docs.sh` | `ACTIONS_DIR`'s default and the workspace mock's `.agent/for-you` | T4 reads `ACTIONS_DIR` through `ka_get`, relative to each checkout |

No report test writes into `ACTIONS_DIR` (only guard tests name it). No locked test sets a note, parks with `--branch`,
defines a review-unit function, or prints a stub result with `structured_output`.

## Defaults taken (so nobody asks)

- *Sizes count the new tests*, as S1 to S3 did. T1 to T6 are M (two at the top of M); T7 is M where tasks.md says S.
- *The chain* (Needs attention 2): T1 → T3 → T4 → T2 → T5 → T6 → T7.
- *`hawthorne --help` keeps 29 lines.* `bin/hawthorne:25` becomes `hawthorne spec <slug> done --verify-line <line>
  [--evidence <path>] [--partial] | note <KEY> --text <t>|--text-file <f>`, and `:23` ends `park --kind
  question|blocked|decision ... [--branch <b>]`. Wording is the night's; the line count isn't.
- *The run's start, for R15:* the run file has no `started` field (design.md names one). It is the `at` of the first
  `.log` entry whose text is `started` (`cmd_start`, `session.sh:174`), through jq `fromdate`, checked as 1 to 10
  digits. With none (a run never started), no script is listed. Comparison is by `find -newermt "@<epoch>"` (or the
  same in jq); never bash arithmetic on the value.
- *`kit_review_units` joins `KA_FUNCTIONS`* (`lib/adapter.sh:131`, a `# 0.9.0` line), as every documented function
  does, so `kit-info` lists it, and T5 adds its MIGRATION.md bullet (above). It is not an adapter key; no fixture moves.
  `ka_call`'s 127 (not defined) reads as `undefined`, like exit 3; 99 (adapter.sh broken) and a timeout read as `bad`.
- *One reader of the kit's units, in `lib/steps.sh`:* `bin/hawthorne` and `bin/kit-status` both source `lib/adapter.sh`,
  `lib/common.sh` and `lib/steps.sh`, so the call (`ka_call` in a `timeout 10` child, as `_ki_run` does at
  `lib/install/tools.sh:40-44`) and the line checks (five tab-separated fields, the first four non-empty, `<repo>` one
  of the repos the caller passes, `git check-ref-format --branch` on `<branch>` and `<onto>`, no control character)
  live in one function there (its name the night's), with `local`s only. `report.sh`'s `hw_review_units` (design.md)
  is a thin wrapper that passes the run's repos; `handoff.sh` passes the workspace's. The base passed is the run's
  `.base` (handoff: `base_branch "$MAIN"`).
- *`steps_from_template`'s new arguments* come after the eighth: notes (`KEY<US>text` records joined by `<RS>`), units
  (the validated lines, or a marker for `undefined`/`none`/`bad`), and a pass (`all`, `repo`, `spec`). Missing means
  none and `all`, so the 8-argument calls print what they print today.
- *R20 for templates with the new prefixes:* design.md's reading. With `undefined`, `unit-step:` steps aren't printed
  and `spec-step:` reads as `step:`. 0.8.3 printed such lines as commands, so byte-identity is checked on templates
  without them (every existing template).
- *The workspace spec pass* runs after "Go back to the workspace root" only when at least one repo used the template.
  A spec whose repos all have no remote prints as 0.8.3. In a single repo with no remote, there's no template, so no
  unit or spec step.
- *Prose the kit or lead supplies can't forge structure:* a note or unit value on a `step:` or `note:` line loses `*`
  as well as R7's characters, and the section still passes `steps_lint --generated` with values such as `---`,
  `**Step 9 — x**`, three backticks, `$(id)`, backticks and `; rm -rf ~`. An action script's header lines print as
  `> <line>`, so a header can't open a fence, a step or a `---`. Note lines (R10) start with a fixed prefix (`- `).
- *R23 and R24's prose line, and the notes (R10),* go with the spec's prose before its first step, after `Evidence:` and
  the fold lines ("Lines first, so no prose follows a step's block", `report.sh:110-112`).
- *A spec's notes show only in its Morning actions section,* which exists when the spec has a done task on its ship
  branch (`report.sh:175`). The run file's `.md` (`hw_render`) shows every spec's notes and every wip branch, each in a
  block printed only when there is one.
- *Action script steps* go right after the template's steps (and the spec pass) in the spec's section, before the
  `kit-status mark` steps or the campaign's "Once it's merged" step. A script for a spec with no section goes under
  the general heading.
- *R5's details:* exactly one of `--text` and `--text-file`; a `--text-file` that isn't a regular readable file, or is
  over 4096 bytes, refuses (exit 2). After R6's cleaning the text is trimmed; empty refuses. Lengths count characters
  (jq `length`). Direction marks are U+061C, U+200E, U+200F, U+202A-U+202E and U+2066-U+2069. Replacing an existing
  key is allowed with 20 notes. `hw_note_clean` (`run.sh`) is a stdin-to-stdout filter, so the report and T6 reuse it.
- *R12's bases:* `.base`, and in a workspace every repo's `hw_base_of`. `parked.repo` is the repo
  `hw_repo_with_branch` finds first (`.` in a single repo).
- *T3 factors the cleanup's selection out* of `hw_cleanup_lines` into one helper (its name the night's) that says which
  worktrees go and which branches are deleted or kept, and `hw_cleanup_lines` prints from it, byte for byte as before.
  T4 reads that helper for R18, so there is one copy of the rules.
- *R30 is decided when the session is recorded,* not at report time: `hw_record_session` stores, read-only from the run
  file at that moment, whether a task was ready (a spec not finished, a task `running` or `pending` with its deps
  done, no `stop_reason`, no stop file: cmd_next's `ready()` without its writes) and which `tasks` entries weren't done
  or parked. It never calls `cmd_next`, which writes on a stop (`run.sh:557-562`).
- *A session's number* is `hw_int .restarts` + 1 at launch (start 0; each checkpoint, relaunch and resume adds 1).
- *`json_schema`:* `--help` is read once per supervisor process (a shell variable, `${VAR:-}` under `set -u`), right
  before the first launch, after the copy and spend-cap checks; `on` when the help holds the word `--json-schema`.
  A schema file that can't be read as JSON also gives `off`. The value is `jq -c` of the file, one argument. Writing
  `json_schema` and `.sessions` adds no `note()`: the run's log is 0.8.3's.
- *`hw_record_session` never stops the run:* its `st_update` runs in a subshell whose failure is ignored, a `.sessions`
  that isn't an array is replaced by `[]`, and the event reaches jq on stdin (it can pass 128 KiB). A missing field, a
  failed shape check or an extra key records `{n, ended, outcome: "none"}`.
- *The Timeline's session lines* print only when `.json_schema` is `on` and some session's outcome isn't `none`: one
  `- **Lead sessions:**` line, then `  - <n>: <outcome>, <summary>` a session, with `; differs from the run file: <why>`.
- *No formal model* (design.md).

## How the tasks run

- One package; `agent-verify paths` shows no package graph. A task's verify is its named test files, run with bash from
  the repo root. The lead runs `agent-verify fast` in the background after each merge into the stage branch, and
  `full` once per reviewed head. Tasks run in worktrees, where `full` doesn't run.
- **Order: T1 → T3 → T4 → T2 → T5 → T6 → T7, one at a time.** Each task starts from a stage branch holding every task
  before it. Nothing runs side by side, so the shared files below never meet in parallel. Within a shared file, each
  function's lines have these owners, in this order; a task edits only its own lines there:

  | file | T1 | T3 | T4 | T2 | T5 | T6 |
  |---|---|---|---|---|---|---|
  | `lib/hawthorne/report.sh` | `hw_denied_commands`; `hw_section_timeline`'s time lines | `hw_section_needs` (the parked line); `hw_cleanup_lines` and its new selection helper | new `hw_action_scripts`; its two calls in `hw_section_actions` | `hw_section_actions` (note lines); `hw_actions_for` (notes argument) | `hw_section_actions` (units prose, spec pass); `hw_actions_for`; new `hw_review_units` | `hw_section_timeline` (session lines) |
  | `lib/hawthorne/run.sh` | `hw_duration` | `task_park`, and one new helper for R12 | - | `cmd_spec`; new `hw_note_clean` and the note action's helper; `hw_render` | - | - |
  | `lib/steps.sh` | - | - | - | `steps_from_template` (notes) | `steps_from_template` (units, pass); the units reader | - |
  | `bin/kit-info` | - | - | - | `is_derived`, `render_value` (`NOTE_*`) | `is_derived`, `render_value` (`UNIT*`) | - |
  | `bin/hawthorne` | - | `:23` | - | `:25` | - | - |
  | `MIGRATION.md` | - | - | - | - | one bullet in `## New adapter.sh functions` | - |

  T6 alone owns `lib/hawthorne/session.sh`; T5 alone `lib/status/handoff.sh`, `lib/adapter.sh` and the mocks'
  `adapter.sh`; T7 alone ADAPTER.md, the `## 0.8.3 to 0.9.0` lines of MIGRATION.md and `release-notes.md`. A task that
  needs a function it doesn't own stops and reports it.
- Inside each id, tests come first. The test-writer commits only its new test file, `test(Tn): …`, red where the plan
  says so. The implementer runs `git merge --ff-only <the test-writer's branch>`, changes only what it owns, and
  commits `feat(Tn): …` (T7: `docs(T7): …`). Only the implementer's branch merges into the stage branch. Each agent
  commits before it reports. A wrong committed test is fixed in another new file, never edited (AGENTS.md, D-1, R45).
- **Every new test file:**
  - mode 100755 before its first commit;
  - `shellcheck -x -S style` clean from the repo root (shellcheck 0.11: SC2329, and SC2154 for `printf -v` names);
  - no run of twelve digits (write `touch -d @<epoch>`); `tests/test-clean.sh` passes;
  - it sources `tests/lib.sh`, and `unset`s `HAWTHORNE_APPROVED`, `HAWTHORNE_RUN` and `HAWTHORNE_NOW` at the top;
  - it calls the core by path (`$CORE/bin/…`), and installs its own stub `claude` in `$WORK/bin` (never editing
    `tests/stub-claude.sh`), or copies the shared one;
  - it works under `$WORK` with the throwaway `HOME`, on both mocks (`tests/mocks/web`, `tests/mocks/workspace`), with
    synthetic data only and no git history; a template or adapter value it needs goes in a scratch copy of the mock
    kit, never in the mock;
  - it captures output first, then greps it; every report section it checks also passes `steps_lint --generated`;
  - each refusal has its nearest neighbour that passes.
- **Property cases** (R2, R29) use a fixed seed, print the seed and any failing case, and fail if fewer than 100 cases
  ran. They drive the libraries through a driver that sources them, as `test-hawthorne-approved-copy-sessions.sh:83-96`
  does, and add a few end-to-end cases with the real commands; 100 full runs would take minutes per mock.
- Commit named paths only, never `-A` or `.`. A path under `.kit/` on a command line is refused by the shell guard, so
  write such fixtures with the file tools.

### For the implementer briefs (S1b to S3 journals, AGENTS.md Traps)

- No run-file value reaches bash arithmetic (`$(( ))`, `(( ))`, an array subscript, `[[ -lt ]]`) without `hw_int` or
  a `^[0-9]{1,10}$` check and `10#`. This holds for every task's new lines in `report.sh`, not only T1's (exit criterion).
- Capture a command's output before looping over it: a `< <(cmd)` loop hides `cmd`'s failure.
- List files with `find -print0`, never a glob; test `-f` together with `! -L`.
- Feed large JSON to jq on stdin, never through `--argjson` (128 KiB).
- Under `pipefail`, `cmd | grep -q` fails when grep exits early: capture first.
- Text that names a deploy command or env file goes through `--text-file` in tests too.

## Tasks

### T1: Report numbers through `hw_int`, and `hw_duration` refusing anything else (B-180)
- goal: every run-file number the report does arithmetic on is read through `hw_int`; `hw_duration` prints `?` for
  anything but whole seconds
- requirements: R1, R2, R3
- size: M (code ~15 lines; the test ~180, the property case among them)
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-hawthorne-report-numbers.sh` (new)
  - implementer: `lib/hawthorne/report.sh` (`hw_denied_commands` at `:74`; `hw_section_timeline`'s reads at
    `:309-312`); `lib/hawthorne/run.sh` (`hw_duration`, `:71-73`, only)
- verify: `bash tests/test-hawthorne-report-numbers.sh && bash tests/test-hawthorne-report-redaction.sh && bash tests/test-hawthorne-approve-review-r1-0-9-0.sh && bash tests/test-hawthorne-report-backlog.sh && bash tests/test-steps-report.sh`
- risk: medium. It closes the last known way around C-32's approved copy (B-180); the report is what every check-in
  reads, and `hw_duration` is shared with `hawthorne status` and `stop`.
- **Red before the change** (both mocks, a finished run whose run file is edited after the run, then `hawthorne report`
  run by hand):
  - R1, R2: `gate_lines_at_start`, `budget_seconds` and `used_seconds` each set to `a[$(touch <canary>)]`, `x[$(…)]+1`,
    `$(…)`, a backquoted command, `1e300`, `-5`, `12345678901` (11 digits), `"9999999999"` (10 digits), `3.7`, `null`,
    an array and an object: the canary never appears, `report` exits 0, and the report holds `## Timeline` with
    `- **Time used:** <d> of <d>` where `<d>` is `[0-9]+h [0-9]{2}m` or `?`. The R2 property: at least 100 generated
    values (fixed seed) through a driver that sources the libs and calls `hw_section_needs` and
    `hw_section_timeline`, with the same checks.
  - R3: `hw_duration` of `3600.5`, `-1`, `abc`, `1e3`, `$(…)`, empty and 11 digits prints `?`; of `0`, `59`, `3600`,
    `9999999999` prints `0h 00m`, `0h 00m`, `1h 00m`, `2777777h 46m`, and a value with leading zeros reads as base 10.
- **Green already, pinned:** plain numbers print as 0.8.3 (` of 2h 00m`); the denials before the run's start stay out
  of the report and the night's are in it.
- **Traps:** `hw_int` lives in `run.sh` (`:513`), which `bin/hawthorne` sources before `report.sh`; the driver sources
  both. Read `budget_seconds` as `hw_int '.budget_seconds | floor'` (Recount: fractional budgets, a string makes jq
  fail and gives 0). `jq --argjson u` at `:312` gets the `hw_int` value. Nothing in `session.sh` changes.

### T3: Wip branches: `park --branch`, its checks, the parked line, the cleanup keeping them
- goal: `task park … --branch <b>` records where a parked task's work is; the report shows it with its commits ahead,
  and the cleanup step never deletes it or removes its worktree
- requirements: R11, R12, R13, R14
- size: M (code ~70 lines, the cleanup's selection helper among them; the test ~240)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-hawthorne-wip-branch.sh` (new)
  - implementer: `lib/hawthorne/run.sh` (`task_park`, and one new helper for R12's checks); `lib/hawthorne/report.sh`
    (`hw_section_needs`'s parked line; `hw_cleanup_lines` and its new selection helper); `bin/hawthorne` (`:23` only)
- verify: `bash tests/test-hawthorne-wip-branch.sh && bash tests/test-hawthorne-report-numbers.sh && bash tests/test-steps-report.sh && bash tests/test-steps-report-edges.sh && bash tests/test-hawthorne-fold-report.sh && bash tests/test-hawthorne-report-backlog.sh && bash tests/test-hawthorne-init-blocked.sh && bash tests/test-hawthorne-approved-copy.sh && bash tests/test-kit-info-fold.sh && bash tests/test-release-files.sh && bash tests/test-contract.sh`
- risk: medium. The cleanup step prints branch deletes and worktree removals the user runs; a wrong selection deletes
  unfinished work, so the factored helper must print byte for byte what it printed.
- **Red before the change** (both mocks; a stub lead, in the test, that parks a task with `--branch`):
  - R11: `park --kind question --brief-file <f> --branch wip/x-t2` records `parked.branch` and `parked.repo` (`.`, or
    the repo's name in a workspace), for each of the three kinds.
  - R12: each refuses (exit 2), the task stays as it was and the run file is unchanged: an empty value; `bad..name`;
    `-x`; a name in no repo of the run; the spec's ship branch; `.base`; in a workspace, a repo's base. Neighbour: a
    branch that exists only in `src/pkgb` passes and records `pkgb`.
  - R13: the Needs you entry has `Unfinished work: \`wip/x-t2\`` with `N commits ahead of \`<ship>\`` (N from git,
    with the repo in a workspace), and `?` when the ship branch doesn't exist in that repo.
  - R14: a wip branch the ship branch already holds, checked out in a worktree inside the repo: the cleanup has no
    `branch -D` naming it and no `worktree remove` of that worktree, and its kept comment names it as a parked task's
    unfinished work. Neighbour: the same branch without `--branch` is removed and deleted, as 0.8.3 does.
  - `hawthorne --help` names `--branch` on the park line and is still 29 lines.
- **Green already, pinned:** with no wip branch, the Needs you section and the cleanup step are byte for byte 0.8.3's
  (the locked report tests).
- **Traps:** `hw_park` (`run.sh:577`) is shared with `task_fail`; only `task_park` passes the new fields. `task_done`
  sets `.parked = null`, which ends the protection; that is the intent. The parked line's text is cleaned (`hw_clean`)
  and the branch name passes `git check-ref-format` before it is stored. No new top-level array in `run.sh`.

### T4: The night's action scripts in the report
- goal: scripts the night wrote in `ACTIONS_DIR` (main checkout and the night's worktrees) are listed as steps, under
  their spec or a heading of their own, with a warning to read them first
- requirements: R15, R16, R17, R18
- size: M (code ~70 lines; the test ~230)
- milestones: M2
- deps: T3
- owns:
  - test-writer: `tests/test-hawthorne-report-actions.sh` (new)
  - implementer: `lib/hawthorne/report.sh` (new `hw_action_scripts` and its helpers; its two calls in
    `hw_section_actions`: in each spec's section, and the general heading before the cleanup)
- verify: `bash tests/test-hawthorne-report-actions.sh && bash tests/test-hawthorne-wip-branch.sh && bash tests/test-hawthorne-report-numbers.sh && bash tests/test-steps-report.sh && bash tests/test-steps-report-edges.sh && bash tests/test-hawthorne-fold-report.sh && bash tests/test-hawthorne-report-backlog.sh && bash tests/test-status-handoff.sh && bash tests/test-contract.sh`
- risk: medium. It puts text a night wrote in front of the user as a step; it must never run, source or copy the
  script, and its header must not forge a step.
- **Red before the change** (both mocks, `ACTIONS_DIR` as each mock sets it: `.agent/actions`, `.agent/for-you`;
  mtimes set with `touch -d @<epoch>` against the run's fake start):
  - R15: a script written after the start is listed: title `Run <name>`, the prose
    `The night wrote this: read it before you run it.`, its header lines (after the shebang, up to the first
    non-comment line, at most 5, `# ` removed), and a block `bash <absolute path, printf %q>`. One written before the
    start isn't. A symlink, a subdirectory and a file 30 lines down with `# spec:` aren't read past line 20.
  - R16: `# spec: <slug>` naming a spec of the run lists it in that spec's section; naming another slug, or none, under
    `### Action scripts the night wrote`, after every spec and before `### Clean up merged worktree branches`.
  - R17: a script whose path holds a space and a `$`, and whose header holds three backticks, `**Step 9 — x**`, `---`
    and an escape sequence: the path is quoted, the section passes `steps_lint --generated`, numbering stays 1..n, and a
    canary the script would write never appears.
  - R18: a script in a worktree the cleanup removes gets `It's in <worktree>, which the cleanup step removes: copy it
    out first, or it's lost.`; one in a kept worktree (T3's wip branch) doesn't.
  - A run never started (no `started` log entry): nothing listed.
- **Green already, pinned:** no script newer than the start: the section is byte for byte 0.8.3's.
- **Traps:** list with `find "$dir" -maxdepth 1 -type f -print0` (never a glob); skip `ACTIONS_DIR` when it is a
  symlink or not a directory; read headers with `head -n 20`; R18 reads T3's selection helper, never a second copy of
  the cleanup rules. The worktrees looked in are the ones the cleanup reads (inside each repo).

### T2: Run notes: the `note` action, its checks and cleaning, `NOTE_*` in templates and render, the report's lines
- goal: `hawthorne spec <slug> note <KEY> --text|--text-file` stores a cleaned note; templates substitute it quoted per
  line type and drop lines for unset notes; `kit-info render` accepts the names; the report lists each spec's notes
- requirements: R4, R5, R6, R7, R8, R9, R10
- size: M (code ~130 lines, the top of M; the test ~320)
- milestones: M2
- deps: T4
- owns:
  - test-writer: `tests/test-hawthorne-notes.sh` (new)
  - implementer: `lib/hawthorne/run.sh` (`cmd_spec`, new `hw_note_clean` and the note action's helper, `hw_render`);
    `lib/steps.sh` (`steps_from_template`: the notes argument; its header comment's usage line); `bin/kit-info`
    (`is_derived`, `render_value`); `lib/hawthorne/report.sh` (`hw_section_actions`'s note lines, `hw_actions_for`'s
    notes argument); `bin/hawthorne` (`:25` only)
- verify: `bash tests/test-hawthorne-notes.sh && bash tests/test-steps.sh && bash tests/test-status-handoff.sh && bash tests/test-pipeline-ship-handoff.sh && bash tests/test-steps-report.sh && bash tests/test-steps-report-edges.sh && bash tests/test-hawthorne-report-actions.sh && bash tests/test-kit-info.sh && bash tests/test-kit-info-pipeline-places.sh && bash tests/test-kit-info-render-stack.sh && bash tests/test-pipeline-render.sh && bash tests/test-hawthorne-approved-copy.sh && bash tests/test-kit-info-fold.sh && bash tests/test-release-files.sh`
- risk: medium. The lead writes text that the user later pastes; R7's quoting is what keeps it from becoming a command.
  `steps_from_template` is shared with `kit-status handoff`.
- **Red before the change** (both mocks):
  - R4: `note STACK --text feat-x` stores `.specs[].notes.STACK`; a second call replaces it; `--text-file` reads a
    file holding text the shell guard would refuse on a command line.
  - R5: each refuses (exit 2) with the run file byte for byte unchanged: `stack`, `1X`, a 33-character key, `A-B`;
    empty text; whitespace only; 201 characters after cleaning; a spec not in the run; a 21st key; both `--text` and
    `--text-file`; a missing file; a file over 4096 bytes. Neighbours: a 32-character key; 200 characters; replacing a
    key with 20 notes set.
  - R6: NUL is refused by the shell, so the file carries `\x01`, `\x7f`, U+0085, U+009B, U+200E, U+202E, U+2066 and
    newlines: each becomes a space, and the note is one line.
  - R7: a template (in a scratch copy of the mock kit) with `step: Open {{NOTE_STACK}}`, `note: {{NOTE_STACK}}` and a
    command line `gh pr view {{NOTE_STACK}}`: the step and note lines lose `"`, `$`, backticks, backslashes and `*`;
    the command line carries `printf %q` of the value. With values `$(id)`, `a;b`, `` `x` ``, `---` and
    `**Step 9 — x**`, the section passes `steps_lint --generated` and no step is added.
  - R8: a line naming an unset note is left out; `{{?NOTE_K}}` lines stay only when set, `{{!NOTE_K}}` only when not.
    `kit-status handoff` passes no notes, so its `{{?NOTE_K}}` lines drop and `{{!NOTE_K}}` lines stay.
  - R9: `kit-info render` of a file with `{{NOTE_STACK}}`, `{{?NOTE_STACK}}x` and `{{!NOTE_STACK}}y` exits 0, prints
    the inline name as empty, drops the `?` line and keeps `y`. `{{NOTE_lower}}` and `{{NOTES}}` still exit 2.
  - R10: the spec's section lists `STACK: feat-x` once, cleaned, before its first step; the run file's `.md` shows it.
  - `hawthorne --help` names `note` on the spec line and is still 29 lines.
- **Green already, pinned:** no notes: the report, the handoff and every render are byte for byte as before; the
  8-argument `steps_from_template` call leaves no variable behind.
- **Traps:** checks run before `st_update` (R5's "unchanged"). `hw_note_clean` stays apart from `hw_clean` (B-186).
  In `steps_from_template`, the line's type is decided before the value goes in, so a value can't turn a command line
  into a `step:` line. `hw_render` reads `.notes` and `parked.branch` defensively (`type == "object"`), or a
  lead-written value stops the `.md` from rendering. `is_derived` matches only `NOTE_[A-Z][A-Z0-9_]{0,31}`.

### T5: Review units: `kit_review_units`, `unit-step:` and `spec-step:`, the spec pass, the handoff, render, the mocks
- goal: a kit's optional `kit_review_units` drives steps repeated per unit and steps printed once per spec, in the
  report and the handoff, with 0.8.3's output when the function is undefined or exits 3
- requirements: R19, R20, R21, R22, R23, R24, R25
- size: M (code ~170 lines, the top of M; the test ~330)
- milestones: M2
- deps: T2
- owns:
  - test-writer: `tests/test-review-units.sh` (new)
  - implementer: `lib/steps.sh` (`steps_from_template`: units and the pass; the units reader); `lib/hawthorne/report.sh`
    (`hw_section_actions`'s units prose and spec pass, `hw_actions_for`, new `hw_review_units`);
    `lib/status/handoff.sh` (`cmd_handoff`); `bin/kit-info` (`is_derived`, `render_value`: `UNIT*`); `lib/adapter.sh`
    (one `KA_FUNCTIONS` line); `tests/mocks/web/kit/adapter.sh` and `tests/mocks/workspace/kit/adapter.sh` (one new
    function each, appended); `MIGRATION.md` (one bullet in `## New adapter.sh functions`)
- verify: `bash tests/test-review-units.sh && bash tests/test-hawthorne-notes.sh && bash tests/test-steps.sh && bash tests/test-status-handoff.sh && bash tests/test-pipeline-ship-handoff.sh && bash tests/test-steps-report.sh && bash tests/test-steps-report-edges.sh && bash tests/test-hawthorne-fold-report.sh && bash tests/test-kit-info.sh && bash tests/test-kit-info-pipeline-places.sh && bash tests/test-install-keys.sh && bash tests/test-install-mocks.sh && bash tests/test-kit-info-config-trust.sh && bash tests/test-migration.sh && bash tests/test-slots.sh && bash tests/test-contract.sh`
- risk: medium. It changes the shared renderer and the handoff, and calls a kit function from the report: a hang or
  junk must never lose the report (R24's `bad` path, a 10 s timeout).
- **Red before the change** (both mocks; the mocks' function answers from a file named by `MOCK_REVIEW_UNITS`, exits
  with `MOCK_REVIEW_UNITS_EXIT` when set, and exits 3 otherwise; templates in scratch copies of the mock kits):
  - R21: two units: a `unit-step: Open {{UNIT_TITLE}}` step with a command line `gh pr create --head {{UNIT_BRANCH}}
    --base {{UNIT_ONTO}}` repeats twice, each with its unit's fields, shell-quoted on the command line; the step ends
    at the next `step:`, `unit-step:` or `spec-step:`.
  - R22: in a workspace, a `spec-step:` step and the unit steps print once per spec, after `Go back to the workspace
    root`, never per repo; in a single repo, in the template's order. `kit-status handoff` does the same.
  - R23: exit 0 with no lines: no unit step, and one prose line saying the kit lists no review unit left to open.
  - R24: each gives the template's steps without unit steps and one prose line saying the units couldn't be read: exit
    1, exit 99 (a broken adapter.sh), a 4-field line, a 6-field line, an empty `<branch>`, `<repo>` not in the run,
    `bad..branch`, a field with `\x1b`, a hang past 10 s.
  - R25: `kit-info render` accepts `{{UNIT}}` … `{{UNIT_TITLE}}` and passes `unit-step:` and `spec-step:` lines through.
  - `KA_FUNCTIONS` lists `kit_review_units` once; `kit-info` shows it defined on both mocks; MIGRATION.md's functions
    section names it.
- **Green already, pinned:** R20: with the function undefined (a scratch kit without it) or exiting 3 (the mocks as
  they are), the report's Morning actions and `kit-status handoff` are byte for byte 0.8.3's, on both mocks (the locked
  fixtures pin the same).
- **Traps:** the mocks' additions go after their last function, and the new function never writes `MOCK_CALL_LOG`.
  The reader is `local`-only (test-steps.sh R15). The units text reaches `steps_from_template` as an argument; the
  renderer itself never calls the kit. With `undefined`, `spec-step:` reads as `step:` (Defaults).

### T6: The lead's structured output (+1 review)
- goal: when the CLI lists `--json-schema`, each lead session runs with the core's schema; the supervisor records the
  result per session without acting on it; the Timeline lists the results and where they differ from the run file
- requirements: R26, R27, R28, R29, R30, R31; D-1 A
- size: M (code ~90 lines and the schema ~25; the test ~320, the property case among them)
- milestones: M2
- deps: T5
- owns:
  - test-writer: `tests/test-hawthorne-lead-result.sh` (new)
  - implementer: `lib/hawthorne/lead-result.schema.json` (new); `lib/hawthorne/session.sh` (`hw_segment`,
    `hw_classify_end`, new `hw_record_session` and the help reader); `lib/hawthorne/report.sh` (`hw_section_timeline`'s
    session lines)
- verify: `bash tests/test-hawthorne-lead-result.sh && bash tests/test-hawthorne-session-env.sh && bash tests/test-hawthorne-session-time-0-9-0.sh && bash tests/test-hawthorne-approved-copy.sh && bash tests/test-hawthorne-approved-copy-sessions.sh && bash tests/test-hawthorne-approve-review-r1-0-9-0.sh && bash tests/test-hawthorne-per-session.sh && bash tests/test-hawthorne-settings-files.sh && bash tests/test-hawthorne-report-numbers.sh && bash tests/test-steps-report.sh && bash tests/test-contract.sh && bash tests/test-moab.sh`
- risk: high. It changes how every lead session is launched (+1 review, B-74). A wrong argv or a recorder that dies
  costs a night; a recorder that sets `stop_reason` would let the lead steer the supervisor (R29).
- **Before it starts:** D-1 is A (decided).
- **Red before the change** (both mocks; the test's own stub `claude`, whose `--help` lists `--json-schema` when
  `STUB_SCHEMA=on`, records argv, and ends each session with a result event holding the structured output a case
  names):
  - R26: with `on`, argv holds `--json-schema` once, followed by one argument that is the schema file's JSON (enum of
    five outcomes, `summary` `maxLength` 500, `tasks` `maxItems` 50 with the slug/id pattern, all required,
    `additionalProperties: false`); `--disallowedTools=AskUserQuestion` is one word; the prompt is last and once; the
    run file has `json_schema: "on"`.
  - R27: with the stub's help as it is today, argv is byte for byte the argv without this change, and the run file has
    `json_schema: "off"`; the report is unchanged.
  - R28: a valid result records `{n, ended, outcome, summary (cleaned), tasks}`; each records `outcome: "none"`: no
    field, `.result` that isn't JSON, an unknown outcome, a 501-character summary, 51 tasks, a task `x/T1;rm`, an extra
    key, a non-object, a 200 KiB event.
  - R29 [PROPERTY]: at least 100 generated results (valid, invalid, missing, `stop-said` with work left, `halted` with
    nothing done), each recorded on copies of a few fixed run files: the supervisor's inputs (`stop_reason`, the stop
    file, cmd_next's action, the checkpoint test, `hw_progress`) are the same as with no result; plus end-to-end
    twins on both mocks (a run with results, a run without) ending with the same task statuses, `stop_reason`,
    `restarts` and log texts.
  - R30: `stop-said` while a task was ready, and `tasks` naming a pending task, each print `differs from the run file`
    on that session's line.
  - R31: the Timeline gains `- **Lead sessions:**` only when some session's outcome isn't `none`; with every session
    `none`, or `json_schema: "off"`, the Timeline is 0.8.3's.
- **Green already, pinned:** every locked session test: argv, session counts, `hw_sane_numbers`' byte-identical file,
  the driver's go and stop cases.
- **Traps:**
  - `claude --help` is called with that one argument and stdin `/dev/null`, after the copy and spend-cap checks.
  - `hw_record_session` runs after `hw_classify_end`'s own updates, in a subshell whose failure is ignored; it writes
    only `.sessions`, with no `note()`. The relaunch and stop logic in `hw_supervise` and `hw_sane_numbers` are untouched.
  - The event goes to jq on stdin; the summary is cleaned with `hw_note_clean` and capped at 500 characters.
  - A session number from `hw_int .restarts` + 1; no run-file value in arithmetic without `hw_int`.

### T7: Docs: ADAPTER.md, MIGRATION.md and the release notes
- goal: ADAPTER.md documents `kit_review_units`, the template's new prefixes and variables; MIGRATION.md's 0.9.0 section
  names the verbs, the prefixes and the run file's new fields; `release-notes.md` covers the stage, with R32 checked
- requirements: R32 (stated, from the locked tests' results), R33; every requirement's user-facing text
- size: M (docs ~110 lines)
- milestones: M2
- deps: T6
- owns: `ADAPTER.md` (the functions table at `:678-685`, "Reviews" at `:286-291`); `MIGRATION.md` (lines inside
  `## 0.8.3 to 0.9.0`, `:868`, before "Stage S9 completes this section."); `docs/specs/core-0-9-0-report/release-notes.md`
  (new). No test-writer: it changes no code.
- verify: `bash tests/test-clean.sh && bash tests/test-migration.sh && bash tests/test-hawthorne-overlay-onfailure.sh && bash tests/test-release-files.sh && bash tests/test-steps-docs.sh`
- risk: low. Docs only; S9 copies the notes into CHANGELOG.md.
- **Must hold:**
  - ADAPTER.md: the function's row (arguments, the line format, exits 0/3/other, the 10 s timeout, "undefined: 0.8.3's
    steps"); `unit-step:`, `spec-step:` and their order in a workspace; `{{NOTE_<KEY>}}` with `{{?…}}`/`{{!…}}` and
    "don't quote it" (design.md); `{{UNIT}}` … `{{UNIT_TITLE}}`.
  - MIGRATION.md: no new adapter key; the new verbs (`hawthorne spec … note`, `task … park --branch`); the template
    prefixes; the run file's `notes`, `parked.branch`, `sessions` and `json_schema`; `--json-schema` used when the CLI
    lists it. One `## 0.8.3 to 0.9.0` heading.
  - The release notes: each part above; D-1 A and D-2 A; R32 on both mocks, naming the locked tests that check it;
    Needs attention 9's known limits; the test files from `git diff --name-only main HEAD -- tests/`, checked again
    after every fix round; open review findings under Known limits.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | Report numbers through hw_int; hw_duration refuses anything but whole seconds (B-180) |
| T3 | M | T1 | M2 | Wip branches: park --branch, its checks, the parked line, the cleanup keeping them |
| T4 | M | T3 | M2 | The night's action scripts listed in the report |
| T2 | M | T4 | M2 | Run notes: the note action, NOTE_* in templates and render, the report's note lines |
| T5 | M | T2 | M2 | Review units: kit_review_units, unit-step and spec-step, the handoff, render, the mocks |
| T6 | M | T5 | M2 | The lead's structured output: schema, launcher flag, recorder, Timeline lines (+1 review) |
| T7 | M | T6 | M2 | Docs: ADAPTER.md, MIGRATION.md and release-notes.md |

```mermaid
graph LR
  T1["T1 report numbers (B-180)"] --> T3["T3 wip branches"]
  T3 --> T4["T4 action scripts"]
  T4 --> T2["T2 run notes"]
  T2 --> T5["T5 review units"]
  T5 --> T6["T6 structured output (+1 review)"]
  T6 --> T7["T7 docs and release notes"]
```
