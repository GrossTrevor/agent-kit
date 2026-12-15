# core-0-8-1: tasks

0.8.0's release commit is `016c5f1` (tag `v0.8.0`). T1 to T6 are independent fixes, each with its tests first in a
new file. T7 is the user's locked edit. T8 is the release; T9 is the lead's, on main, after the user merges.

- [ ] T1: K-12 (B-85): `ship_of` and every ship-branch read in `--check` (R1 to R4, design "K-12"). Files:
  `lib/status/check.sh`, `lib/status/store.sh` (only if the helper lives there), `tests/test-status-check-run-ship-0-8-1.sh`.
  Size S. Verify: `bash tests/test-status-check-run-ship-0-8-1.sh` and the locked `tests/test-status-*.sh` pass.
- [ ] T2: K-13 (B-107): `hw_spec_cat` and `hw_plan_verifies` take the run's ship branch, init warns on a task with no
  verify line, and AGENTS.md's B-107 lesson is updated (R5 to R7). Files: `lib/hawthorne/run.sh`, `AGENTS.md`,
  `tests/test-hawthorne-init-ship-plan-0-8-1.sh`. Size S. Verify: that test and the locked
  `tests/test-hawthorne-plan-verifies.sh` and `tests/test-hawthorne-init-*.sh` pass.
- [ ] T3: K-14 (B-123): `moab checkin --record --why-file` (R8 to R10, repo D-10 A). Files: `lib/moab/checkin.sh`,
  `bin/moab` (header line 10 only), `skills/moab/SKILL.md`, `tests/test-moab-why-file-0-8-1.sh`. Size S. Verify: that
  test passes; `bin/moab --help` still prints lines 2 to 24.
- [ ] T4: K-15 (B-108): `health_key_refs` (R11, R12). Files: `bin/kit-info`, `tests/test-kit-info-health-key-refs-0-8-1.sh`.
  Size S. Verify: that test passes on both mocks, and the locked `tests/test-kit-info.sh` passes.
- [ ] T5: K-16 (B-116): the SubagentStop line (R13, R14; D-1). +1 review. Files: `hooks/kit-require-verify.sh`,
  `tests/test-kit-stop-gate-lead-verify-0-8-1.sh`. Size S. Verify: that test and the locked
  `tests/test-kit-stop-gate.sh` and `tests/test-kit-fail-closed.sh` pass.
- [ ] T6: K-17 (B-95): the bounded second opinion in three sources (R15 to R17). Files: `agents/reviewer.md`,
  `skills/decide/SKILL.md`, `skills/formal-model/SKILL.md`, `tests/test-second-opinion-timeout-0-8-1.sh`. The R17
  backlog entry is the lead's (`kit-status backlog add`, on main). Size S. Verify: that test and the locked
  `tests/test-review-keys-0-8-0.sh`, `tests/test-pipeline-agents.sh` and `tests/test-hawthorne-second-opinion-0-8-0.sh` pass.
- [ ] T7: The user's locked edit (R18, design "The locked edit"): 8 render sums and a header line in
  `tests/fixtures/render-0.4.0.sha256`, from the lead's action script, committed `test(T7): …`. Needs T3, T6. Size S.
  Verify: `bash tests/test-pipeline-isolation.sh`, `test-pipeline-places-review-s4-r2.sh`, `test-pipeline-notes-file.sh`
  and `test-hawthorne-fold-report.sh` pass.
- [ ] T8: REL-0.8.1: VERSION, CHANGELOG `## 0.8.1`, MIGRATION `## 0.8.0 to 0.8.1`, the seven roadmap ticks, the review
  (with second opinion; +1 for a T5 fix round), then release-check in the background and make-release once (R19 to
  R25, R27). Test files in CHANGELOG from `git diff --name-only 016c5f1 HEAD -- tests/`, re-run after every fix round.
  Needs T1 to T7. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `docs/specs/roadmap-1-0/tasks.md`. Size M. Verify:
  `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh && bash
  tests/test-clean.sh`, then `release-check: PASS 0.8.1` and the tarball's sha256 matching its `.sha256`.
- [ ] T9: The backlog's `done` sets (R26): B-85, B-107, B-123, B-108, B-116, B-95 `done "core 0.8.1, core-0-8-1"`, by
  the lead on main after the user merges. Files: `docs/specs/backlog.md` (kit-status only). Size S. Verify:
  `kit-status backlog list --status all --json` shows the six `done`.
