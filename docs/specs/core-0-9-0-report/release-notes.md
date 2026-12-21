# core-0-9-0-report: release notes

The CHANGELOG lines and MIGRATION text for release 0.9.0 (S9 owns CHANGELOG.md, VERSION and README.md), the test files and
the known limits. Built from requirements.md (R1-R33), plan.md's "Defaults taken", D-1 A, D-2 A and the code on the stage
branch. It closes C-34 (B-18), B-138, B-74 and B-180.

## CHANGELOG lines

The morning report reads every run-file number through `hw_int`, shows the lead's notes, wip branches and action scripts,
and repeats a template's review-unit steps from an optional kit function. Without notes, wip branches, changed action
scripts, `kit_review_units` and a CLI with `--json-schema`, the report is byte-identical to 0.8.3's (R32).

**Fixed: run-file numbers in the report (B-180; R1 to R3)**
- `gate_lines_at_start`, `budget_seconds` and `used_seconds` go through `hw_int`, so a value that isn't 1 to 10 digits counts
  as 0 and no array subscript runs a command substitution, outside the sandbox. This was the last known way around the
  approved copy; 0.8.3 has it too.
- `hw_duration` prints `?` for anything but a whole number of seconds.

**New: run notes (C-34; R4 to R10)**
- `hawthorne spec <slug> note <KEY> --text <t>|--text-file <f>` records a note; the same key replaces it. Refused (exit 2,
  run file unchanged): a key outside `[A-Z][A-Z0-9_]{0,31}`, empty or over-200-character text after cleaning, a spec not in
  the run, a 21st note. Control, C1 and direction characters become a space and newlines are joined.
- Templates take `{{NOTE_<KEY>}}`, `{{?NOTE_<KEY>}}` and `{{!NOTE_<KEY>}}`; `kit-info render` accepts them. The report lists
  each spec's notes under its morning actions.

**New: wip branches (C-34; R11 to R14)**
- `hawthorne task ... park ... --branch <b>` records where unfinished work is committed. Refused: an invalid name, a branch
  no repo of the run has, the ship branch or a base branch. The report shows the branch with the parked task (the repo in a
  workspace, commits ahead of the ship branch), and its cleanup step never deletes it or removes its worktree.

**New: the night's action scripts (C-34; R15 to R18)**
- A file in `ACTIONS_DIR` changed during the run is listed as a step: its header comment as prose and `bash <absolute path>`
  as the block, under its spec when it has a `# spec: <slug>` header, else under its own heading. The report says the night
  wrote it and to read it first, quotes the path, cleans the prose, never runs it, and warns when the cleanup removes the
  worktree holding it.

**New: review units (B-138; R19 to R25)**
- Optional `kit_review_units <slug> <ship> <base>` (ADAPTER.md). `unit-step:` repeats per unit and `spec-step:` prints once
  per spec, after the per-repo steps in a workspace. Undefined or exit 3: 0.8.3's output. No lines: the report says none is
  left. Anything else, a bad line or the 10 s timeout: the report says the units couldn't be read.

**New: the lead's structured output (B-74, +1 review; R26 to R31)**
- When the CLI's `--help` lists `--json-schema`, each lead session gets the core's result schema (`outcome`, `summary`,
  `tasks`). The supervisor records the result per session (or `none`) and the Timeline lists them, only when at least one
  exists, and says when a session's outcome disagrees with the run file. The run file stays the only authority (R29).
- D-1 A: on a CLI without the flag the session starts as 0.8.3's and the run file records `json_schema: "off"`.

D-2 A: the hawthorne skill's text for the new verbs waits for S6's check-in, with one sums update. Until then only
`hawthorne --help` names them.

## R32 and R33

R32 holds on both mocks (`tests/mocks/web`, `tests/mocks/workspace`): the mocks' new `kit_review_units` exits 3 unless its
own variable is set and never writes `MOCK_CALL_LOG`, and the stub CLI lists no `--json-schema`. The locked tests that
compare the report and handoff byte for byte stayed green on every task: `tests/test-steps-report.sh`,
`tests/test-steps-report-edges.sh`, `tests/test-status-handoff.sh`, `tests/test-hawthorne-fold-report.sh` and
`tests/test-pipeline-ship-handoff.sh`.

R33: no locked test, fixture, render sum or pinned source changed. `hawthorne --help` stays at 29 lines.

## MIGRATION text

Under `## 0.8.3 to 0.9.0` in MIGRATION.md: no new adapter key; the new verbs, template prefixes and variables, the run
file's new fields and the `--json-schema` use. ADAPTER.md has the `kit_review_units` row and the template syntax.

## Test files

New: `tests/test-hawthorne-report-numbers.sh`, `tests/test-hawthorne-wip-branch.sh`,
`tests/test-hawthorne-report-actions.sh`, `tests/test-hawthorne-notes.sh`, `tests/test-review-units.sh`,
`tests/test-hawthorne-lead-result.sh`.

Mock additions (one function appended each): `tests/mocks/web/kit/adapter.sh`, `tests/mocks/workspace/kit/adapter.sh`.

## Known limits

- Action scripts are selected by mtime: one whose mtime the night set back isn't listed.
- A CLI that lists `--json-schema` but rejects it fails the session at launch; `--help` is read again only on the next
  supervisor start.
- A spec's notes show in the report only when the spec has a Morning actions section; the run file's `.md` always shows them.
- R20 holds for templates without `unit-step:` or `spec-step:` lines: 0.8.3 printed those lines as commands.
- The lead's structured result is the lead's claim, recorded and reported only (R29).
- The hawthorne skill doesn't mention the new verbs until S6's check-in (D-2 A).
- The recorder caps a task id at 200 characters, stricter than the schema, which has no per-id length.
- `hw_classify_end` and `hw_record_session` each read the stream's last result event; a later change could parse it once.
- T2's R9 said `{{NOTE_lower}}` exits 2, but `kit-info render` leaves it as literal text and exits 0 (render's regex only
  catches upper-case names). Unchanged.
- Where `--json-schema`'s result sits in a stream-json event is unprobed: the recorder reads `.structured_output`, else
  `.result` parsed as an object.
- The review's open findings will be added by the lead.
