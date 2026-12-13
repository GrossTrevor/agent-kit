# core-0-8-0-lean: release notes

The CHANGELOG lines and MIGRATION text for release-0-8-0 (which owns CHANGELOG.md, VERSION, README.md and
MIGRATION.md), the new test files and the known limits. Built from requirements.md (R1-R20), plan.md's "Needs
attention" and decisions D-1 and D-2, and the merged `feat(Tn)` commits, with the wording read from `ADAPTER.md`,
`MIGRATION.md`, `rules/`, `agents/`, `skills/`, `bin/kit-info`, `lib/result/` and `lib/verify/run.sh`.

## CHANGELOG lines

A minor release addition: agents are told to write less code and fewer comments, a task-size key, advisory findings,
and four fixes from review r2.

**New: `TASK_SIZE_NOTE` (default `~200 changed lines per task`)**
- One phrase, used by the planner's `- <note>.` line and by WORKFLOW-RULES' "Small tasks (<note>)". A kit with a
  stricter rule states it there.
- `kit-info health` FAILs it when it is empty, holds `{{` or holds a backtick (one line each, nothing printed when valid).
  The `{{` check reads the raw value, so a value naming any template key (`{{KIT_NAME}}`, an unknown key, itself) gets
  its one line and never aborts health (review r1).

**Changed: WORKFLOW-RULES' rendered line**
- At the default, "Small tasks (~200 lines)" now reads "Small tasks (~200 changed lines per task)" (D-1 A). The
  planner's line is unchanged in meaning.

**New: lean, comments, advisory and backlog text in the agents and skills**
- Implementer: write the least code that does the task, reuse what the repo or platform has, never cut validation,
  security, accessibility or error handling to save lines; comments say why, not what.
- CORE-RULES gains `## Code comments` (comment the why; no restating or change-narrating comments; docstrings on public
  interfaces only; a contradicted comment is a bug).
- Reviewer: bloat is reported as a `- [advisory]` line (file:line, what to reuse or remove), never changes the verdict,
  and an `advisory` finding in the JSON twin carries `status` `advisory`. The reviewer lists out-of-scope findings under
  `## Backlog` at the end of the review file.
- The result schema (`agent-kit-result/1`) accepts finding `status` `advisory`, which needs only `status`, `title` and
  `source`. ADAPTER.md's Results section says so.
- The ship skill sends advisory lines to the implementer when the fix is small and inside the task's files; the ship,
  hawthorne and moab skills file backlog entries with `kit-status backlog add` (listing them under Known limits when a
  run can't).

**New: guidance for a multi-repo workspace's second opinion (B-102)**
- ADAPTER.md and MIGRATION.md say to set `SECOND_OPINION_CMD` to `codex -C <repo> review --base <base>` and to allow
  and sandbox-exclude `codex -C * review *`, never `codex -C *`.

**Fixed: review r2 (R17-R20)**
- A step label holding a control character (0x01-0x1f) is escaped in the result record, so the file is written and
  the label comes back whole (R17).
- The summary's control characters become spaces, so `kit-info result-check` accepts a failing run's summary (R18).
- A `$ref` is decoded only as `#/$defs/<name>` (one segment, `~1` and `~0` decoded); anything else exits 2 naming the
  `$ref` (R19).
- `kit-info result-check` refuses the non-JSON number forms `01`, `+1`, `1.`, `.5` and `-01` with exit 2, as it did
  Infinity and NaN. `-0`, `1e5`, `1E+2`, `0.5e-3` and `-1.5` stay valid (R20).

## MIGRATION text

For MIGRATION.md's "0.7.0 to 0.8.0" section (the `TASK_SIZE_NOTE` row and the `SECOND_OPINION_CMD` addition are
already in its table):

Nothing is required. At the default, the planner reads as on 0.7.0, and only WORKFLOW-RULES' line is reworded.

- A kit with a stricter task-size rule sets `TASK_SIZE_NOTE` (for example `~150 changed lines of code and ~150 of tests
  per task`) instead of editing its own copy of the planner. It must not be empty or hold `{{` or a backtick.
- A workspace kit sets `SECOND_OPINION_CMD` to `codex -C <repo> review --base <base>`, and changes its allow rule and
  `sandbox.excludedCommands` entry to `codex -C * review *`.
- A kit that pins the old "~200 lines" wording in its own tests updates it.

## Test files

New under `tests/` on this branch (`git diff --name-only main...HEAD -- tests/`):
- `tests/fixtures/kit-info-defaults.tsv`
- `tests/fixtures/kit-info-full.tsv`
- `tests/fixtures/render-0.4.0.sha256`
- `tests/mocks/web/kit/adapter.conf`
- `tests/test-core-rules-comments-0-8-0.sh`
- `tests/test-lean-keys-0-8-0.sh`
- `tests/test-lean-keys-r1-0-8-0.sh`
- `tests/test-pipeline-agents.sh`
- `tests/test-pipeline-rules.sh`
- `tests/test-pipeline.sh`
- `tests/test-result-advisory-0-8-0.sh`
- `tests/test-result-r2-fixes-0-8-0.sh`

Of these, five are new test files: `test-result-advisory-0-8-0.sh` (T4), `test-lean-keys-0-8-0.sh` (T6),
`test-core-rules-comments-0-8-0.sh` (T8), `test-result-r2-fixes-0-8-0.sh` (T11) and `test-lean-keys-r1-0-8-0.sh` (review r1). The three `tests/test-pipeline*.sh`
files and the three fixtures are the user's locked T1 edit, and the web mock's `adapter.conf` is T2's `TASK_SIZE_NOTE`
value. Re-check this list against the diff after any fix round.

## Known limits

- B-105: R13's workspace WARN for a `SECOND_OPINION_CMD` that names no `<repo>` is deferred (D-2 B): it needs edits to
  locked tests. A workspace kit at the default key gets the guidance above, not a health warning.
- B-106: a bash string can't hold NUL, so R17 covers 0x01-0x1f; a label can't hold 0x00.
- The summary blanking uses `[[:cntrl:]]`, so DEL (0x7f) and, in a UTF-8 locale, C1 characters also become spaces: wider
  than R18's "below 0x20", and still one line.
- The lean and comment rules are agent text. Nothing measures them; only the reviewer's `[advisory]` lines act on them,
  and they never change a verdict.
