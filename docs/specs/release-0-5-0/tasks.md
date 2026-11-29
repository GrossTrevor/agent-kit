# release-0-5-0: tasks

These run last in S5, after core-status-people's T8 and its review rounds.

- [ ] T1: The vendored-copy check (R8, design). It lists every `tests/*.sh` that reads `docs/specs/`, and runs each on a
  copy of the core without `docs/specs/`. Files: none committed. Verify: every listed file exits 0 there, or each
  failure is written up in `docs/proposals/release-0-5-0-<n>.md`.
- [ ] T2: The release files: VERSION `0.5.0`, CHANGELOG `## 0.5.0 (<date -u +%F>)` (R2-R4), and MIGRATION
  `## 0.4.0 to 0.5.0` (R5). Before committing:
  - read every release-notes bullet against the entry;
  - diff `KA_KEYS` and `KA_FUNCTIONS` against 0.4.0's release commit (R6);
  - read every added line for kit, person, host and cloud names (R7).

  Needs every core-pipeline-places and core-status-people task, and T1. R1-R7. Files: `VERSION`, `CHANGELOG.md`,
  `MIGRATION.md`. Verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash
  tests/test-clean.sh && agent-verify full`.
- [ ] T3: Only after the stage's last review round and its fixes (S3's lesson: `tools/make-release.sh` refuses to
  overwrite without `--force`, so a tarball built earlier goes stale). If a fix lands after the tarball, say so in the
  journal and the evidence: the user rebuilds it.
  `tools/release-check.sh` in the background on the committed T2. When it prints `release-check: PASS 0.5.0`,
  run `tools/make-release.sh`. The path and sha256 go in the stage journal. Never `--force`, never sync, install, tag
  or push (R10). R9-R10. Files: none committed. Verify: `tools/release-check.sh` prints `release-check: PASS 0.5.0`,
  and `tools/make-release.sh` prints the `dist/agent-kit-core-0.5.0.tar.gz` sha256.
