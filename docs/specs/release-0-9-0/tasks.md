# release-0-9-0: tasks

T1 to T4 run on S9's ship branch, from main after the user merges S8 (the 2026-12-24 check-in). T5 is the lead's, on
main, at the check-in after S9.

- [ ] T1: The vendored-copy check (R12). List every `tests/*.sh` that reads `docs/specs/`, and run each on a
  `git archive HEAD` copy of the core, which leaves `docs/specs/` out. Files: none committed. Size S. Verify: every
  listed file exits 0 there, or each failure is written up in `docs/proposals/release-0-9-0-<n>.md` as a brief that
  passes `dec_lint`, and the task parks.
- [ ] T2: The release files: VERSION `0.9.0` (R1), CHANGELOG `## 0.9.0 (<date -u +%F>)` (R2 to R5), MIGRATION
  `## 0.8.3 to 0.9.0` completed (R6), and README.md and AGENTS.md read under R8. Before committing:
  - read every release-notes.md bullet of the eight specs against the entry (R4), and run the bold-span check (R5);
  - diff `KA_KEYS` (names, defaults, kinds) and `KA_FUNCTIONS` against the `v0.8.3` tag (R7);
  - read `hw_approval_hash` and the overlay and templates diff for MIGRATION's re-approval line (R6);
  - read every added line for kit, person, host and cloud names (R9).

  Needs T1. R1 to R9, R16. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md` (README.md, AGENTS.md only under R8).
  Size M. Verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh &&
  bash tests/test-clean.sh`.
- [ ] T3: Tick the twelve v0.9.0 rows (R10, design "The roadmap"). Needs T2 (so the ticks name a release that exists on
  the branch). Files: `docs/specs/roadmap-1-0/tasks.md`. Size S. Verify: 12 ticked rows and no open row under
  `## v0.9.0`, and `bash tests/test-backlog-seed.sh && bash tests/test-clean.sh`.
- [ ] T4: Only after the review of T2 and T3 with the Codex second opinion, briefed as R13 says, and any fix (R13,
  R14). Run `tools/release-check.sh` in the background on the branch's head. When it prints
  `release-check: PASS 0.9.0`, run `tools/make-release.sh`, and put the path and sha256 in the evidence. Never
  `--force`, sync, install, tag, push or open the PR (R15). Needs T2, T3. R14, R15. Files: none committed. Size S.
  Verify: `tools/release-check.sh` prints `release-check: PASS 0.9.0`, and `tools/make-release.sh` prints the sha256
  of `dist/agent-kit-core-0.9.0.tar.gz`, matching its `.sha256`.
- [ ] T5: The backlog's `done` sets (R11), by the lead on main at the check-in after S9, never in the night. Files:
  `docs/specs/backlog.md` (kit-status only). Size S. Verify: `kit-status backlog list --status all --json` shows each
  entry R11 names `done`, naming where it landed, or open with a note where its spec closed only part of it.
