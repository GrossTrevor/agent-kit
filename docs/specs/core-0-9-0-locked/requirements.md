# core-0-9-0-locked: locked test edits a plan pins

Stage S3 of the campaign `docs/specs/core-0-9-0/campaign.md`: backlog B-136 and B-50. B-51 moved to S8 (D-1 B). B-136
changes the test guard (`hooks/kit-guard-tests.sh`), so it is +1 review: its fix round gets its own review before the
merge. It builds on core-0-9-0-approve (S2: the approved copy and `HAWTHORNE_APPROVED`), which the user merges into
main before the night.

Decisions, in `decisions.md`, none open:
- D-1 B: B-136 and B-50 tonight; B-51 moves to S8, after the pinned table is merged.
- D-2 B: `pinned.json` and `pinned_sha` are written only when the run pins something (R7, R8).

## Context

Tests that exist on the base branch are locked: `hooks/kit-guard-tests.sh` blocks an Edit or Write of any file the
repo's test globs match (`kit_protected_test`, `lib/kit-common.sh:367`) once it exists on the base. The only way past
is the human override `.agent/allow-test-edits` (`kit_test_edits_allowed`, `lib/kit-common.sh:40`), which unlocks
every test in the checkout until someone deletes it.

A Hawthorne night and that override don't fit together (B-136, from a kit's triage of two reports):
- `hawthorne start` refuses while a file the kit's `WEAKENED_FILES` lists exists (`hw_refuse_weakened`,
  `lib/hawthorne/session.sh:72`), and kits list the override there. But `preflight`, `init` and the dry run pass with
  it, so a stage whose plan needs a locked edit has the user delete the flag to start, then create it again before the
  first task reaches the edit. Created mid-run, it unlocks every test for the rest of the night, which core-workflow
  D-1 passed over (its option C). A lead can create it too: the sandbox lets it write `.agent/`.
- A task that owns a locked test the plan didn't flag shows up only when it turns the suite red at night, and parks.
  That cost one campaign three nights. B-50 (from campaign core-0-7-0 D-7 A) asks for a flag up front, at planning and
  in `kit-status --check`.

The fix: plan.md pins each locked edit in a table (file, task, what changes). Prep shows it, the approval hash covers
it, and `start` writes it next to S2's approved copy, where the lead can't write. While a run's session has
`HAWTHORNE_APPROVED` set, the test guard unlocks exactly the pinned files, and ignores the override. Prep and
`kit-status --check` flag a task that owns a locked file its plan doesn't pin.

The users are the user, who reads the table at prep, approves it and starts the run from their own shell; the planner
(or the lead at prep), who writes the table; and the night's agents, whose edits the guard checks.

## Requirements

### The pinned table (B-136)

- R1. THE plan format SHALL have an optional `## Pinned locked edits` section holding one Markdown table with the
  columns `file`, `task` and `change`, one row per locked file a task may change: `file` a repo-relative path in
  backticks (in a workspace, relative to the workspace root, as `- owns:` paths are), `task` a task id of the plan,
  `change` one line saying what changes. A plan without the section pins nothing.
- R2. IF the section exists and a row has an empty field, a `file` that is absolute, holds `..`, a glob character
  (`*?[`) or a control character, or a `task` that isn't in the plan's `## Task index`, THEN `hawthorne init` SHALL
  refuse, naming the row, and write no run file.
- R3. WHEN `hawthorne init` creates a run, THE run file SHALL hold `.pinned`: an array of `{slug, file, task, change}`
  in the plan's row order, for every spec in the run, read from the same plan.md source as the verify commands
  (`hw_plan_verifies`), and `[]` when no spec pins anything.
- R4. WHEN `hawthorne init` has written the run file, AND `.pinned` isn't empty, THE launcher SHALL print the rows
  under a `pinned locked edits (the test guard unlocks these files for this run only):` line; AND `hawthorne overlay`
  SHALL print them again, in the same form, before its "Ask the user" line.
- R5. THE approval hash SHALL cover `.pinned` WHEN it isn't empty; WHEN it is empty or absent, THE hash SHALL equal
  0.8.3's for the same overlay and run file (so every run with nothing pinned keeps its approval).
- R6. WHEN `hawthorne start` or `hawthorne resume` runs, THE launcher SHALL re-read each spec's table from the source
  `init` used AND SHALL refuse, naming the spec and saying to run `/hawthorne prep` again, unless it equals the run
  file's `.pinned` for that spec.
- R7. WHEN `hawthorne start` or `resume` writes the approved copy (core-0-9-0-approve R3, R7, R8, R9), AND the run
  file's `.pinned` isn't empty (D-2 B), THE launcher SHALL also write `pinned.json`, the run file's `.pinned`, to the same directory, mode 600, through a temp file and
  `mv`, AND the copy's `record.json` SHALL gain `pinned_sha`, its sha256. IF it can't be written or read back THEN THE
  launcher SHALL refuse to launch, naming the path.
- R8. WHEN the supervisor checks the copy before a session (core-0-9-0-approve R11), THE check SHALL also fail when
  the record names `pinned_sha` and `pinned.json` is missing or its sha256 differs from it, or when the record names
  none and `pinned.json` exists (D-2 B), and the run SHALL stop as R12 there says.

### The test guard in a run (B-136, +1 review)

- R9. WHILE `HAWTHORNE_APPROVED` is set and not empty, THE test guard SHALL ignore `.agent/allow-test-edits`
  everywhere it looks today (the root, its main checkout, the workspace root).
- R9a. WHILE `HAWTHORNE_APPROVED` is set and not empty, THE shell guard's snapshot-rewrite rule SHALL also ignore
  `.agent/allow-test-edits`, through the same check; unset, it SHALL behave as 0.8.3's.
- R10. WHILE `HAWTHORNE_APPROVED` is set, THE test guard SHALL allow an Edit or Write of a file it would otherwise
  block as a locked test only IF all of these hold: `HAWTHORNE_APPROVED` is an absolute path under
  `$HOME/.local/state/<KIT_NAME>/hawthorne/approved/` with no `..`, naming a regular file; `pinned.json` in its
  directory is a regular file holding a JSON array of objects whose `file` fields are strings; and the edited file's
  path, relative to the run's checkout as R1 writes it (a linked worktree's path maps to the main checkout's), equals a
  row's `file` exactly.
- R11. IF any condition of R10 fails, or reading `pinned.json` fails, THEN THE test guard SHALL block the edit exactly
  as it blocks a locked test today, saying that the file isn't pinned for this run (fail-closed: a broken pin unlocks
  nothing, and never turns into a guard failure that refuses unrelated edits).
- R12. THE pinned unlock SHALL apply only to the lock on locked tests (the base and the implementer's HEAD rule). It
  SHALL NOT pass an edit under `VERIFY_STAMP_TRUSTED`, a vendored path's ask, or a `kit_test_globs` crash, which keep
  their answers and their order.
- R13. WHILE `HAWTHORNE_APPROVED` is unset or empty, THE test guard SHALL behave exactly as 0.8.3's, override
  included.
- R14. [PROPERTY] For any pinned list and any edited path, under `HAWTHORNE_APPROVED`, an edit of a locked test is
  allowed only when the path is exactly a pinned `file` in the approved directory's `pinned.json`; editing plan.md,
  the run file or `.agent/allow-test-edits` after `start` never widens what is allowed.

### The blanket override at prep and start (B-136)

- R15. WHILE `.agent/allow-test-edits` exists in the main checkout, `hawthorne preflight` and `hawthorne init` SHALL
  refuse, naming the file and saying to pin the edit in plan.md instead (R1).
- R16. WHILE `.agent/allow-test-edits` exists in the main checkout, `hawthorne start` and `resume` SHALL refuse even
  when the kit's `WEAKENED_FILES` doesn't list it. WHEN the kit lists it, THE refusal SHALL keep the kit's text
  (`refused: <file> exists, which <what>. Delete it.`), as today.

### Flagging a task that owns a locked file (B-50)

- R17. WHEN `hawthorne questions <slug>` runs, THE output SHALL hold a section `<slug>: tasks that own a locked file
  plan.md doesn't pin`, listing `<task>: <file>` for each task not yet done, and each path in backticks on its
  `- owns:` bullet (and its more-indented continuation lines) that the repo's test globs match and that exists on the
  base branch, but that no row of the table pins to that task. No such path: no section.
- R18. WHEN `hawthorne questions <slug>` runs, THE output SHALL hold a section `<slug>: tests locked since plan.md was
  last committed`, listing each file the repo's test globs match that the base branch added after plan.md's last
  commit on the source `init` reads. None, or plan.md not committed: no section.
- R19. WHEN `kit-status --check` checks a spec, THE output SHALL give one `note` per task and file R17 would list,
  worded `<task> owns <file>, a locked test plan.md doesn't pin`. These SHALL be notes, not mismatches: the exit code
  doesn't change.
- R20. THE reading of `- owns:` paths, of the table and of the test globs SHALL be one shared implementation, used by
  `init`, `questions`, the guard (globs only) and `--check`.

### Docs and release

- R21. `release-notes.md` SHALL describe the table, the guard's unlock and the override's refusal, with the known
  limits; MIGRATION.md's `0.8.3 to 0.9.0` section SHALL say that a plan needing a locked edit pins it instead of the
  override, and that `preflight` and `init` now refuse while the override exists.
- R22. THE spec SHALL add no adapter key, no `kit-status` verb, and no `hawthorne` or `moab` flag.

## Which parts change

Change: `lib/hawthorne/run.sh` (`cmd_init`, `cmd_questions`, `cmd_preflight`), `lib/hawthorne/overlay.sh`
(`hw_approval_hash`, `hw_write_approved`, `hw_check_copy`, `cmd_overlay`), `lib/hawthorne/session.sh` (`cmd_start`,
`cmd_resume`, `hw_refuse_weakened`), `hooks/kit-guard-tests.sh`, `lib/kit-common.sh` (the override check), a new
shared library for the table and `- owns:` paths, `lib/status/check.sh`, `MIGRATION.md`, new test files.

Must not change: every locked test file, `tests/lib.sh`, the fixtures and render sums, `agents/*.md` and
`skills/*/SKILL.md` (pinned sources), the adapter keys, `hooks/kit-guard-bash.sh` (whose snapshot rule changes only
through the shared check, R9a), `hooks/kit-require-verify.sh`,
the run's own hooks, `lib/moab/`.

## Out of scope

- B-51 (a pinned row bounded to recomputed sum lines): S8 (D-1 B).
- The planner writing the table by itself: `agents/planner.md` is a pinned source. Until a check-in changes it, the
  lead writes the table at prep, or briefs the planner with design.md's format.
- B-136's later ideas: a scratch dry run at prep naming each locked suite a task would turn red, and one brief for all
  unpinned rows once a run hits the first.
- Per-task unlocks: a pinned file is unlocked for the whole run (the guard can't tell which task an agent works on).
- Edits through Bash (`sed -i`): the test guard covers Edit and Write only, as today.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, S2 merged on main | 2026-12-19 |
| M2 | S3 merged on main after its reviews | 2026-12-21 |
