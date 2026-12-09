# release-0-7-0: tasks

These run on S4's ship branch, from main after the user merges S3 (campaign D-2 A).

- [ ] T1: The vendored-copy check (R12, design). List every `tests/*.sh` that reads `docs/specs/`, and run each on a
  `git archive HEAD` copy of the core, which leaves `docs/specs/` out. Files: none committed. Size S. Verify: every
  listed file exits 0 there, or each failure is written up in `docs/proposals/release-0-7-0-<n>.md` as a brief that
  passes `dec_lint`, and the task parks.
- [ ] T2: The release files: VERSION `0.7.0` (R1), CHANGELOG `## 0.7.0 (<date -u +%F>)` (R2 to R5), MIGRATION
  `## 0.6.2 to 0.7.0` (R6), and README.md and AGENTS.md read under R8. Before committing:
  - read every release-notes.md bullet of the four specs against the entry (R4), and run the bold-span check (R5);
  - diff `KA_KEYS` and `KA_FUNCTIONS` against `b104cd2` (R7);
  - read `hw_approval_hash` and the overlay and templates diff for MIGRATION's re-approval line (R6);
  - read every added line for kit, person, host and cloud names (R9).

  Needs T1. R1 to R9, R16. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md` (README.md, AGENTS.md only under R8).
  Size M. Verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh &&
  bash tests/test-clean.sh && agent-verify full`.
- [ ] T3: Tick the roadmap's covered v0.7.0 rows (R10, R11, design "The roadmap"). Needs T2 (so the ticks name a
  release that exists on the branch). Files: `docs/specs/roadmap-1-0/tasks.md`. Size S. Verify: 16 ticked rows under
  `## v0.7.0`, FB-6 and IA-3 still `- [ ]` and unchanged, and `bash tests/test-backlog-seed.sh && bash
  tests/test-clean.sh`.
- [ ] T4: Only after the review of T2 and T3 with the Codex second opinion, and any fix (R13, R14). Run
  `tools/release-check.sh` in the background on the branch's head. When it prints `release-check: PASS 0.7.0`, run
  `tools/make-release.sh`, and put the path and sha256 in the evidence. Never `--force`, sync, install, tag, push or
  open the PR (R15). Needs T2, T3. R14, R15. Files: none committed. Size S. Verify: `tools/release-check.sh` prints
  `release-check: PASS 0.7.0`, and `tools/make-release.sh` prints the sha256 of `dist/agent-kit-core-0.7.0.tar.gz`,
  matching its `.sha256`.
