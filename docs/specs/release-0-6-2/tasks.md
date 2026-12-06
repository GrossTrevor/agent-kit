# release-0-6-2: tasks

These run on the branch D-1 names: under D-1 A, `ship/release-0-6-2` from `origin/main`, after the user merges
core-0-6-2's PR.

- [ ] T1: The vendored-copy check (R10, design). It lists every `tests/*.sh` that reads `docs/specs/`, and runs each
  on a `git archive HEAD` copy of the core, which leaves `docs/specs/` out. Needs D-1. Files: none committed.
  Size S. Verify: every listed file exits 0 there, or each failure is written up in
  `docs/proposals/release-0-6-2-<n>.md` as a brief that passes `dec_lint`.
- [ ] T2: The release files: VERSION `0.6.2` (R1), CHANGELOG `## 0.6.2 (<date -u +%F>)` (R2 to R5), MIGRATION
  `## 0.6.1 to 0.6.2` (R6), and README.md and AGENTS.md read under R8. Before committing:
  - read every release-notes.md bullet against the entry (R4), and run the bold-span check (R5);
  - diff `KA_KEYS` and `KA_FUNCTIONS` against `a653147` (R7);
  - read `hw_approval_hash` for MIGRATION's re-approval line (R6);
  - read every added line for kit, person, host and cloud names (R9).

  Needs T1. R1 to R9, R13. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md` (README.md, AGENTS.md only under R8).
  Size S. Verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh &&
  bash tests/test-clean.sh && agent-verify full`.
- [ ] T3: Only after T2's review and any fix (R11). Run `tools/release-check.sh` in the background on the committed T2.
  When it prints `release-check: PASS 0.6.2`, run `tools/make-release.sh`, and put the path and sha256 in the
  hand-off. Never `--force`, sync, install, tag, push or open the PR (R12). Needs T2. R11, R12. Files: none
  committed. Size S. Verify: `tools/release-check.sh` prints `release-check: PASS 0.6.2`, and `tools/make-release.sh`
  prints the sha256 of `dist/agent-kit-core-0.6.2.tar.gz`, matching its `.sha256`.
