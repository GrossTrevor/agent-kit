# core-0-9-0-locked: tasks

Stage S3 of core-0-9-0. Before the night: S2 is merged on main, and this spec, its plan and decisions are committed on
main. No locked edit is planned, unless the planner's recount finds one.

T2 changes the test guard and is +1 review: its fix round gets its own review before the merge. Tests come first, each
in a new file, from a test-writer, on both mock kits (`tests/mocks/web`, `tests/mocks/workspace`).

- [ ] T1: The shared library and the table at init. `lib/plan-pins.sh` (`pp_table`, `pp_owns`, `pp_locked`,
  `pp_unflagged`). `cmd_init` reads, checks and stores `.pinned` and prints it, `cmd_overlay` prints it, and the approval
  hash covers it (R1 to R5, R20). Files: `lib/plan-pins.sh` (new), `bin/hawthorne` (the source line), `lib/hawthorne/run.sh`
  (`cmd_init`), `lib/hawthorne/overlay.sh` (`hw_approval_hash`, `cmd_overlay`), `tests/test-plan-pins.sh`. Size M.
  Verify: that test, `tests/test-hawthorne-approved-copy.sh` and `tests/test-contract.sh` pass.
- [ ] T2: The test guard in a run (+1 review). It includes the override ignored while `HAWTHORNE_APPROVED` is set, and the pinned
  unlock (R9 to R14). R14's property case runs at least 100 generated pinned lists and paths. Needs T1. Files:
  `hooks/kit-guard-tests.sh`, `lib/kit-common.sh` (`kit_test_edits_allowed`), `lib/plan-pins.sh` (`pp_pinned_ok`),
  `tests/test-kit-guard-tests-pinned.sh`. Size M. Verify: that test, `tests/test-kit-guard-tests.sh`,
  `tests/test-kit-guard-bash.sh`,
  `tests/test-kit-guard-tests-inplace.sh`, `tests/test-kit-guard-tests-repo-globs-order.sh` and
  `tests/test-kit-hooks-health.sh` pass.
- [ ] T3: Start, resume and the approved directory. Covers `pinned.json` and `pinned_sha`, the supervisor's check, the table
  re-read at start and resume, and the override refused at preflight, init and start (R6 to R8, R15, R16). Needs T2. Files:
  `lib/hawthorne/overlay.sh` (`hw_write_approved`, `hw_check_copy`), `lib/hawthorne/session.sh` (`cmd_start`,
  `cmd_resume`, `hw_refuse_weakened`), `lib/hawthorne/run.sh` (`cmd_preflight`, and `cmd_init`'s first check),
  `tests/test-hawthorne-pinned-run.sh`. Size M. Verify: that test, `tests/test-hawthorne-approved-copy.sh`,
  `tests/test-hawthorne-approved-copy-sessions.sh`, `tests/test-moab.sh` and `tests/test-contract.sh` pass.
- [ ] T4: B-50, flagging. Adds `questions`' two sections and `--check`'s notes (R17 to R19). Needs T1. Files:
  `lib/hawthorne/run.sh` (`cmd_questions`), `lib/status/check.sh`, `bin/kit-status` (the source line),
  `tests/test-plan-pins-flag.sh`. Size S. Verify: that test, `tests/test-status-check-workspace-owns.sh`,
  `tests/test-status-check-workspace.sh` and `tests/test-contract.sh` pass.
- [ ] T5: `release-notes.md` and MIGRATION.md's lines (R21). Needs T3, T4. Files:
  `docs/specs/core-0-9-0-locked/release-notes.md`, `MIGRATION.md`. Size S. Verify: `bash tests/test-clean.sh` and
  `tests/test-migration.sh` pass.
