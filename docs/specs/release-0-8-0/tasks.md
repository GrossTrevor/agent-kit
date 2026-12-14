# release-0-8-0: tasks

T1 is the user's, on main at S7's check-in. T2 to T5 run on S7's ship branch, from main after the user merges S6 and T1
lands (campaign D-9 A).

- [ ] T1: The user's locked edit (B-78, R11, design "The locked edit"): `bash .agent/actions/15-s7-b78-locked.sh` on
  main, committing `test(T1)`. Then the lead, on main: `kit-status backlog set B-51 target v0.9.0`, `B-52 target
  v0.10.0`, `B-78 done "core 0.8.0, release-0-8-0 T1"`. Files: `tests/test-backlog-seed.sh` (the user's),
  `docs/specs/backlog.md` (kit-status only). Size S. Verify: `bash tests/test-backlog-seed.sh` prints `# fail 0` with
  48 tests, and `kit-status backlog show B-51` and `B-52` show the new targets.
- [ ] T2: The vendored-copy check (R13). List every `tests/*.sh` that reads `docs/specs/`, and run each on a
  `git archive HEAD` copy of the core, which leaves `docs/specs/` out. Files: none committed. Size S. Verify: every
  listed file exits 0 there, or each failure is written up in `docs/proposals/release-0-8-0-<n>.md` as a brief that
  passes `dec_lint`, and the task parks.
- [ ] T3: The release files: VERSION `0.8.0` (R1), CHANGELOG `## 0.8.0 (<date -u +%F>)` (R2 to R5), MIGRATION
  `## 0.7.0 to 0.8.0` (R6), and README.md and AGENTS.md read under R8. Before committing:
  - read every release-notes.md bullet of the six specs against the entry (R4), and run the bold-span check (R5);
  - diff `KA_KEYS` and `KA_FUNCTIONS` against `0082910` (R7);
  - read `hw_approval_hash` and the overlay and templates diff for MIGRATION's re-approval line (R6);
  - read every added line for kit, person, host and cloud names (R9).

  Needs T2. R1 to R9, R17. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md` (README.md, AGENTS.md only under R8).
  Size M. Verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh &&
  bash tests/test-clean.sh`.
- [ ] T4: Tick the fourteen v0.8.0 rows (R10, design "The roadmap"). Needs T3 (so the ticks name a release that exists
  on the branch). Files: `docs/specs/roadmap-1-0/tasks.md`. Size S. Verify: 14 ticked rows and no open row under
  `## v0.8.0`, and `bash tests/test-backlog-seed.sh && bash tests/test-clean.sh`.
- [ ] T5: Only after the review of T3 and T4 with the Codex second opinion, and any fix (R14, R15). Run
  `tools/release-check.sh` in the background on the branch's head. When it prints `release-check: PASS 0.8.0`, run
  `tools/make-release.sh`, and put the path and sha256 in the evidence. Never `--force`, sync, install, tag, push or
  open the PR (R16). Needs T3, T4. R15, R16. Files: none committed. Size S. Verify: `tools/release-check.sh` prints
  `release-check: PASS 0.8.0`, and `tools/make-release.sh` prints the sha256 of `dist/agent-kit-core-0.8.0.tar.gz`,
  matching its `.sha256`.
- [ ] T6: The backlog's `done` sets (R12), by the lead on main at the check-in after S7 (D-1 A), never in the night. Files: `docs/specs/backlog.md` (kit-status
  only). Size S. Verify: `kit-status backlog list --status all --json` shows B-1 to B-14, B-54, B-68, B-90 and B-96
  `done`, each naming where it landed.
