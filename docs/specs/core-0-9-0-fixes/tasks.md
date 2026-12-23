# core-0-9-0-fixes: tasks

Stage S8 of core-0-9-0. Before the night: this spec, its decisions, the plan and the planner's locked-test recount on
main and pushed, and the locked edits (R24) made by the user on the stage branch before `moab prep`.

Tests come first, each in a new file, from a test-writer, on both mock kits (`tests/mocks/web`, `tests/mocks/workspace`)
where the case applies to both. Brief every agent with S6's and S7's lessons:
- Run `shellcheck -x -S style` on a new test file from the repo root before its first commit; the test guard locks it
  after that commit.
- Prefix every local in a shared, sourced file (SC2153 fires in its sourcers), and run the whole `tests/run.sh`
  shellcheck list.
- A loop over a here-string runs zero times when bash can't create its temp file: put `|| fail` after `done`, with the
  body ending in status 0.
- Every review round compares the head with main, not only with the last round.
- Don't run agent-verify (the lead runs it after each merge). Call `code <name> <want>` with two arguments. Show each
  new check red on main. Edit with the file tools.

T1 closes the red window of the locked edits, so it goes first (S7's lesson). T2 to T6 touch disjoint files.

- [ ] T1: The second-opinion ask default (R1 to R5, B-137). Files: `lib/adapter.sh` (one default), ADAPTER.md (two rows),
  MIGRATION.md (`## 0.8.3 to 0.9.0`, and the 0.8.0 key row's default cell at :143, which `tests/test-migration.sh`
  checks), `tests/test-second-opinion-default-0-9-0.sh`. Size S. Verify: that test (the new
  ask default and the unchanged review default; a stub `codex` on PATH that fails without `--skip-git-repo-check` at a
  non-repo workspace root, run with the rendered default; the value matching `codex exec *`; a kit's own value
  unchanged; `kit-info health` and the dry run) and every `tests/test-second-opinion*.sh`, `tests/test-review-keys*.sh`,
  `tests/test-hawthorne-second-opinion*.sh`, `tests/test-kit-info.sh` and `tests/test-pipeline-isolation.sh` pass, with
  the user's locked edits.
- [ ] T2: Local edits under INSTALL_HOME (R6 to R11, B-139), +1 review. Files: `tools/kit-install.sh`, `lib/install/` (a new
  `home.sh` if wanted), `tests/test-install-home-edits-0-9-0.sh`. Size M. Verify: that test (an edited, an added and an
  untouched file after a second install; no manifest; a failed save refuses with INSTALL_HOME unchanged; a symlink not
  followed; modes) and every `tests/test-install*.sh` and `tests/test-tools-install.sh` pass.
- [ ] T3: A pinned row bounded to sum lines (R12 to R15, B-51), +1 review. Files: `lib/plan-pins.sh`,
  `hooks/kit-guard-tests.sh`, `tests/test-pinned-bounded-0-9-0.sh`. Size M. Verify: that test (Write, Edit and MultiEdit
  changing a named source's sum on both mocks' lines allowed; another source's line, a comment, an added or removed line,
  and a reorder refused; `old_string` not found refused; a bounded and a whole-file row on one file bounded; a bad list
  refused by `pp_table`) and every `tests/test-plan-pins*.sh`, `tests/test-kit-guard-tests*.sh` and
  `tests/test-hawthorne-pinned-run*.sh` pass.
- [ ] T4: Later tasks at `moab close` (R16 to R19, B-57). Files: `lib/moab/checkin.sh`, and with D-2 A `bin/moab` and
  `lib/moab/campaign.sh`, `tests/test-moab-close-followups-0-9-0.sh`. Size S. Verify: that test (follow-ups filed with
  their B-ids in the final report and absent from the lessons proposal; the third of four filings failing stops before the
  archive, and a second close files only the rest) and `tests/test-moab*.sh` pass.
- [ ] T5: kit-status (R20 to R22, B-67, B-73). Files: `lib/status/backlog.sh`, `lib/status/store.sh`, `lib/status/view.jq`,
  `tests/test-status-backlog-rows-0-9-0.sh`. Size S. Verify: that test (B-67's H and I two lines, J and K one; a roadmap
  with open, specced and done `(B-<n>)` rows, and one with none, `--line` and the screen agreeing; no backlog) and every
  `tests/test-status*.sh` and `tests/test-backlog*.sh` pass.
- [ ] T6: `steps_review_units` (R23, B-229). Files: `lib/steps.sh`, `tests/test-steps-review-units-0-9-0.sh`. Size S. Verify:
  that test (exit 3 with the file unlinked prints `undefined`; exit 0 with it unlinked prints `bad`; other statuses) and
  every `tests/test-steps*.sh` and `tests/test-hawthorne-report*.sh` pass.
- [ ] T7: Release notes and the stage's review with the Codex second opinion, the fix round reviewed again before the merge
  (R24 to R27). Files: `docs/specs/core-0-9-0-fixes/release-notes.md`. Size M. Depends on T1 to T6. Verify:
  `tests/run.sh` passes with shellcheck run, and `tests/test-clean.sh` passes.
