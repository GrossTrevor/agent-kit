# core-0-9-0-report: tasks

Stage S4 of core-0-9-0. Before the night: this spec, its plan and decisions are committed on main, and main is pushed.
No locked edit is planned. The planner recounts the locked tests against every test file on HEAD, because R20 and R32
rest on the existing report and handoff tests passing unchanged.

T6 changes the run launcher and is +1 review: its fix round gets its own review before the merge. Tests come first, each
in a new file, from a test-writer, on both mock kits (`tests/mocks/web`, `tests/mocks/workspace`). A mock's new
`kit_review_units` answers only when a test sets its variable, and exits 3 otherwise, so existing tests see 0.8.3.
The order puts B-180 first and B-74 last, so a short night leaves the launcher change for another stage.
plan.md runs them as one chain, T1, T3, T4, T2, T5, T6, T7, because T1 to T4 share `lib/hawthorne/report.sh` and
`run.sh`, and its verify commands add the locked tests that pin the changed code.

- [ ] T1: Report numbers through `hw_int`, and `hw_duration` refusing anything but whole seconds (R1 to R3, B-180).
  Files: `lib/hawthorne/report.sh`, `lib/hawthorne/run.sh` (`hw_duration` only),
  `tests/test-hawthorne-report-numbers.sh`. Size S. Verify: that test and `tests/test-hawthorne-report-redaction.sh`
  pass.
- [ ] T2: Run notes: the `note` action, its checks and cleaning, the template's `NOTE_*` variables, render, and the
  report's note lines (R4 to R10). Files: `lib/hawthorne/run.sh` (`cmd_spec`), `lib/steps.sh`, `bin/kit-info`
  (`cmd_render`, `is_derived`), `lib/hawthorne/report.sh` (the notes' lines and the call), `bin/hawthorne` (`--help`, on
  its existing lines: a locked test pins its length), `tests/test-hawthorne-notes.sh`. Size M. Verify: that test, `tests/test-kit-info.sh` and every
  `tests/test-*handoff*.sh` pass.
- [ ] T3: Wip branches: `park --branch`, its checks, the parked line, and the cleanup keeping them (R11 to R14). Needs
  T1 (both edit `report.sh`). Files: `lib/hawthorne/run.sh` (`task_park`), `lib/hawthorne/report.sh` (the parked section,
  `hw_cleanup_lines`), `tests/test-hawthorne-wip-branch.sh`. Size S. Verify: that test and every
  `tests/test-hawthorne-report*.sh` pass.
- [ ] T4: The night's action scripts in the report (R15 to R18). Needs T3. Files: `lib/hawthorne/report.sh`
  (`hw_action_scripts`, its calls), `tests/test-hawthorne-report-actions.sh`. Size S. Verify: that test and every
  `tests/test-hawthorne-report*.sh` pass.
- [ ] T5: Review units: `kit_review_units`, `unit-step:` and `spec-step:`, the spec pass in a workspace, the handoff,
  render, and the mocks' function (R19 to R25). Needs T2 (both edit `lib/steps.sh` and `bin/kit-info`) and T4. Files:
  `lib/steps.sh`, `lib/hawthorne/report.sh` (`hw_section_actions`, `hw_review_units`), `lib/status/handoff.sh`,
  `bin/kit-info`, `tests/mocks/web/kit/adapter.sh` and `tests/mocks/workspace/kit/adapter.sh` (additions),
  `tests/test-review-units.sh`. Size M. Verify: that test, `tests/test-kit-info.sh`, every
  `tests/test-*handoff*.sh` and every `tests/test-hawthorne-report*.sh` pass.
- [ ] T6: The lead's structured output (+1 review): the schema file, the `--help` check, the flag, `hw_record_session`,
  and the Timeline's session lines (R26 to R31). R29's property case runs at least 100 generated results. Needs T5
  (both edit `report.sh`). Files: `lib/hawthorne/lead-result.schema.json` (new), `lib/hawthorne/session.sh`,
  `lib/hawthorne/report.sh` (`hw_section_timeline`), `tests/test-hawthorne-lead-result.sh`. Size M. Verify: that test,
  `tests/test-hawthorne-session-env.sh` and `tests/test-hawthorne-session-time-0-9-0.sh` pass.
- [ ] T7: Docs: ADAPTER.md (the function, the template syntax and variables), MIGRATION.md (no new key; the new verbs,
  the template prefixes, the run file's new fields), and `release-notes.md` for this spec, with R32 checked on both mock
  kits. Needs T6. Files: `ADAPTER.md`, `MIGRATION.md`, `docs/specs/core-0-9-0-report/release-notes.md`. Size S. Verify:
  `tests/test-clean.sh` and `tests/test-migration.sh` pass.
