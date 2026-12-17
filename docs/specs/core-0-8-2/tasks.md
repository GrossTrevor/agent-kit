# core-0-8-2: tasks

0.8.1's release is the tag `v0.8.1`. T1 to T4 write their tests first, each in a new file. T5 is the user's locked edit
(D-2). T6 is the release; T7 is the lead's, on main, after the user merges.

- [ ] T1: K-18 (B-132): the waiting line skips a dependent stacked on the stage (R1 to R3). Files: `lib/moab/view.jq`,
  `tests/test-moab-status-stacked-0-8-2.sh`. Size S. Verify: that test and the locked `tests/test-moab.sh` pass.
- [ ] T2: K-19 (B-133): `git_holds`, used by init and by Moab's merge detection, plus the campaign's record (R4 to R9).
  Files: `lib/common.sh`, `lib/hawthorne/run.sh` (`hw_unmerged_done` and its call), `lib/moab/stage.sh`,
  `tests/test-git-holds-0-8-2.sh`, `tests/test-hawthorne-init-squash-merged-0-8-2.sh`. Size M. Verify: those tests and
  the locked `tests/test-hawthorne-init-unmerged-done.sh` and `tests/test-moab.sh` pass.
- [ ] T3: K-20 (B-134): the verdict gate, the not-ready finish, the report line and the two skills' text (R10 to R17;
  D-1, D-2). Needs T2. Files: `lib/hawthorne/run.sh` (`cmd_spec`), `lib/hawthorne/report.sh`,
  `skills/hawthorne/SKILL.md`, `skills/moab/SKILL.md`, `tests/test-hawthorne-spec-verdict-0-8-2.sh`. Size M. Verify:
  that test and the locked `tests/test-contract.sh`, `tests/test-steps-report.sh` and `tests/test-steps-report-edges.sh`
  pass.
- [ ] T4: K-21 (B-135): `kc_changed_paths` and its callers (R18 to R24). +1 review for a fix round. Files:
  `lib/kit-common.sh`, `lib/verify/diff.sh`, `lib/verify/scan.sh`, `tests/test-changed-paths-0-8-2.sh`,
  `tests/test-verify-diff-paths-0-8-2.sh`. Size M. Verify: those tests and the locked `tests/test-verify-diff.sh`,
  `tests/test-verify-changed-fail.sh`, `tests/test-verify-graph.sh`, `tests/test-kit-common.sh`,
  `tests/test-kit-fail-closed.sh`, `tests/test-kit-review-fixes.sh` and `tests/test-kit-stop-gate.sh` pass.
- [ ] T5: The user's locked edit (R25): 4 render sums and a header line in `tests/fixtures/render-0.4.0.sha256`, from the
  lead's action script, committed `test(T5): …`. Needs T3. Size S. Verify: `bash tests/test-pipeline-isolation.sh`
  passes, with every other test that reads the fixture (recounted on the branch's HEAD).
- [ ] T6: REL-0.8.2: VERSION, CHANGELOG, MIGRATION, the roadmap ticks, the review, release-check in the background, then
  make-release once (R26 to R30, R32). Needs T1 to T5. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`,
  `docs/specs/roadmap-1-0/tasks.md`. Size M. Verify: `bash tests/test-release-files.sh`, `bash
  tests/test-migration.sh`, `bash tests/test-kit-info.sh` and `bash tests/test-clean.sh` pass, then `release-check: PASS
  0.8.2`.
- [ ] T7: The backlog, on main after the user merges (R31): B-132 to B-135 `done "core 0.8.2, core-0-8-2"`, and the two
  entries "Out of scope" names filed. Files: `docs/specs/backlog.md` (kit-status only). Size S. Verify: `kit-status
  backlog list --status all` shows the four done.
