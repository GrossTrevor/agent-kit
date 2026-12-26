# core-0-10-0-context: tasks

Stage S2 of core-0-10-0. Before the night: S1's follow-up (F4 and D-5) is merged, the baseline sweep is recorded, the user has
applied `docs/proposals/core-0-10-0-context-locked-edit.patch` on main (R12, R14), this spec and its plan are committed on main,
and main is pushed.

Tests come first, each in a new file. New locals in shared libraries get a prefix, and implementers run the whole shellcheck list
of `tests/run.sh`. No agent starts a Claude session or a sweep.

- [ ] T1: `kit-status decision template` (R3 to R6). Files: `templates/decision-brief.md`, `lib/status/decisions.sh`,
  `bin/kit-status`, `AGENTS.md` (the kit-status range), `tests/test-status-decision-template-0-10-0.sh`. Size S. Verify: that
  test and every `tests/test-status-decision*.sh` pass, on both mocks, with R6's property and a comparison with the 0.9.1 section
  held in the test's own fixture.
- [ ] T2: The overlay line (R8). **+1 review.** Files: `lib/hawthorne/overlay.sh`,
  `tests/test-hawthorne-overlay-brief-template-0-10-0.sh`. Size S. Depends on T1. Verify: that test, every
  `tests/test-hawthorne-overlay*.sh` and `tests/test-kit-info-overlay-keys-0-9-0.sh` pass, with a case on both sides.
- [ ] T3: CORE-RULES.md, five commits: Decision briefs, Unattended runs, Campaigns, Status, Copy-ready steps (R2, R7, R9, R11).
  Files: `rules/CORE-RULES.md`, `tests/test-core-rules-diet-0-10-0.sh`. Size M. Depends on T1, T2. Verify: that test,
  `tests/test-core-rules-*.sh`, `tests/test-steps-docs.sh` and `tests/test-pipeline-review.sh` pass.
- [ ] T4: WORKFLOW-RULES.md, one commit, and the size limit (R1, R2, R11, R12's YAML check). Files: `rules/WORKFLOW-RULES.md`,
  `tests/test-context-size-0-10-0.sh`. Size S. Depends on T3. Verify: that test, `tests/test-pipeline-rules.sh`,
  `tests/test-pipeline-review.sh` and `tests/test-lean-keys-0-8-0.sh` pass. The size test must not need this repo's git history,
  because it also runs inside a kit.
- [ ] T5: Docs, release notes and the stage's review (R10, R13, R14). Files: `README.md`,
  `docs/specs/core-0-10-0-context/release-notes.md`. Size S. Depends on T1 to T4. Verify: `tests/run.sh` passes with
  shellcheck run; the release notes list every removed rule with its place.

By day, after the night: the user runs the sweep on the stage branch (R15), then merges on KEEP.
