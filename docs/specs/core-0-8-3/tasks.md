# core-0-8-3: tasks

0.8.2's release is the tag `v0.8.2`. T1 and T2 write their tests first, each in a new file. T3 is the release; T4 is the
lead's, on main, after the user merges. The lead adds the v0.8.3 rows and milestone to the roadmap on main
before T1 starts (D-1 A).

- [ ] T1: K-22 and K-23 (B-141, B-142): `kc_exclude_ok`, the change list's refusal, and a fingerprint that covers every
  file or isn't printed (R1, R2, R4 to R6, R7a, R7b, R8 to R10). +1 review for a fix round. Files: `lib/common.sh`,
  `lib/kit-common.sh`, `lib/verify/evidence.sh` (its comment), `tests/test-fingerprint-0-8-3.sh`. Size M. Verify: that
  test and the locked `tests/test-kit-common.sh`, `tests/test-kit-stop-gate.sh`, `tests/test-kit-stamp-trusted.sh`,
  `tests/test-stamp-record.sh`, `tests/test-verify-stamp.sh`, `tests/test-verify-gate.sh`,
  `tests/test-verify-changed-fail.sh`, `tests/test-verify-workspace.sh`, `tests/test-changed-paths-0-8-2.sh` and
  `tests/test-core-0-8-2-review-r1.sh` pass.
- [ ] T2: The callers, the health line and the key's documentation (R3, R7c to R7e, R13). Needs T1. Files:
  `lib/hawthorne/run.sh` (preflight and init), `lib/status/check.sh`, `bin/kit-info` (`cmd_health`), `ADAPTER.md`,
  `tests/test-fingerprint-callers-0-8-3.sh`. Size S. Verify: that test and the locked `tests/test-contract.sh`,
  `tests/test-kit-info.sh`, `tests/test-hawthorne-preflight-stamp.sh`, `tests/test-hawthorne-init-ship-plan-0-8-1.sh` and
  `tests/test-install-mocks.sh` pass.
- [ ] T3: REL-0.8.3: VERSION, CHANGELOG, MIGRATION, the roadmap ticks, the review, release-check in the background, then
  make-release once (R11, R12, R14 to R17). Needs T1 and T2. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`,
  `docs/specs/roadmap-1-0/tasks.md`. Size S. Verify: `bash tests/test-release-files.sh`, `bash tests/test-migration.sh`,
  `bash tests/test-kit-info.sh` and `bash tests/test-clean.sh` pass, then `release-check: PASS 0.8.3`.
- [ ] T4: The backlog, on main after the user merges: B-141 and B-142 `done "core 0.8.3, core-0-8-3"`, and the two
  entries "Out of scope" names filed. Files: `docs/specs/backlog.md` (kit-status only). Size S. Verify: `kit-status
  backlog list --status all` shows both done.
