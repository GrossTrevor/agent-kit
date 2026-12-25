# core-0-9-1: tasks

On approval, before T1, the lead adds the v0.9.1 roadmap rows and milestone and sets the
entries `specced core-0-9-1` on main (B-272 is retargeted instead, R12). 0.9.0's release is the tag `v0.9.0`.

Night 1 (2026-12-25) is T1 and T2, and night 2 (2026-12-26) is T3 and T4 (D-3 A). Between them, by day: the user merges,
and release-check runs once on main (AGENTS.md).

- [ ] T1: B-274: the scratch name without a dot (R11). Files: `tools/release-check.sh`,
  `tests/test-release-check-scratch-0-9-1.sh`. Size S. Verify: that test and the locked
  `tests/test-install-review-s4c-round2.sh`, `tests/test-install-review-s4c-round3.sh` and `tests/test-release-files.sh`
  pass.
- [ ] T2: The guard holes, tests first (R1 to R10): B-119, B-120, B-121, B-112, and B-115's rule on where new checks go.
  **+1 review:** every fix round gets its own review before the merge (R17). Files: `lib/verify/config.sh`, `ADAPTER.md`,
  `tests/test-verify-guard-holes-0-9-1.sh`, `tests/test-verify-guard-property-0-9-1.sh`,
  `tests/fixtures/guard-0-9-0-config.sh`. Size L. Verify: both new tests, the 13 locked
  `tests/test-verify-guard-*-0-6-2.sh` and `-0-8-0.sh` files, and the two locked
  `tests/test-verify-config-guard-keys*.sh` files pass.
- [ ] T3: REL-0.9.1's files: VERSION, CHANGELOG `## 0.9.1`, MIGRATION `## 0.9.0 to 0.9.1`, and the roadmap ticks in
  their own commit (R13 to R16). Needs T1 and T2 merged. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`,
  `docs/specs/roadmap-1-0/tasks.md`. Size S. Verify: `bash tests/test-release-files.sh`, `bash tests/test-migration.sh`,
  `bash tests/test-kit-info.sh`, `bash tests/test-backlog-seed.sh` and `bash tests/test-clean.sh` pass, and `KA_KEYS`
  and `KA_FUNCTIONS` equal `v0.9.0`'s.
- [ ] T4: The release review with the Codex second opinion and its fixes, then release-check in the background, then
  make-release once, and the GitHub release's notes file (R17 to R19). Needs T3. Files: none committed. Size S. Verify:
  `release-check: PASS 0.9.1`, and the sha256 of `dist/agent-kit-core-0.9.1.tar.gz` matches its `.sha256`.
- [ ] T6: B-287: the lead's result schema without its `$schema` line (R22, D-6 A), before T3. Files:
  `lib/hawthorne/lead-result.schema.json`, `tests/test-hawthorne-lead-schema-0-9-1.sh`. Size S. Verify: that test and
  `tests/test-hawthorne-lead-result.sh` pass.
- [ ] T5: The backlog, by the lead on main at the check-in after the user merges (R20): B-112, B-115, B-119, B-120,
  B-121, B-274, B-280 and B-287 `done "core 0.9.1, core-0-9-1"`, and any review finding left open filed. Files:
  `docs/specs/backlog.md` (kit-status only). Size S. Verify: `kit-status backlog list --status all --json` shows the eight
  `done` and B-272 open at v0.10.0.
