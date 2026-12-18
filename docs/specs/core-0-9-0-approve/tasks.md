# core-0-9-0-approve: tasks

Stage S2 of core-0-9-0. Before the night: the user makes design.md's "Locked edits" item 1 on S2's stage branch (the
hawthorne skill's checkpoint text and its two render sums). S1 and S1b are merged on main first.

T1 and T2 are C-32 and +1 review: their fix round gets its own review before the merge. Tests come first, each in a new
file, from a test-writer, on both mock kits (`tests/mocks/web`, `tests/mocks/workspace`). T1 to T3 all edit
`lib/hawthorne/session.sh`, so they run in order. Implementer briefs carry design.md's "For the implementer briefs".

- [ ] T1: C-32, the copy at start and resume. `.approved.in_claude_code`, the approval line at launch,
  `hw_approved_dir`, `hw_approval_hash_of`, `hw_write_approved`, `hw_check_copy`, `start` writing the copy, `resume`
  refusing a changed overlay, `--new-overlay` with its diff, the record rewritten on `--budget`, and a copy written for
  a run that has none (R1 to R9). Files: `lib/hawthorne/overlay.sh` (`cmd_approve` and the new functions),
  `lib/hawthorne/session.sh` (`cmd_start`, `cmd_resume`), `bin/hawthorne` (help lines 5 and 8 only),
  `tests/test-hawthorne-approved-copy.sh`. Size M. Verify: that test,
  `tests/test-hawthorne-overlay-cross-session.sh`, `tests/test-hawthorne-heartbeat-notes.sh`,
  `tests/test-hawthorne-session-env.sh` and `tests/test-contract.sh` pass.
- [ ] T2: C-32, every session on the copy. The supervisor's check before each session and its stop as `other`, the
  copy in `--settings`, `HAWTHORNE_APPROVED`, and the gate reading it and denying when it can't (R10 to R16). R15's
  property case runs at least 100 generated write sequences (overwrite, delete, add a rule, change one byte, forge
  `.approved.sha`). Needs T1. Files: `lib/hawthorne/session.sh` (`hw_segment`, `hw_supervise`),
  `hooks/hawthorne-gate.sh`, `tests/test-hawthorne-approved-copy-sessions.sh`. Size S. Verify: that test,
  `tests/test-hawthorne-ask-rules.sh`, `tests/test-hawthorne-guard-tighten.sh`, `tests/test-agents-one-git-command.sh`
  and `tests/test-contract.sh` pass.
- [ ] T3: C-39, per-session checkpoints. `--per-session N` on start and resume, `.finished_at_launch`, the checkpoint
  in `hawthorne next`, and the supervisor's fresh session without a stall (R17 to R23). Needs T2. Files:
  `lib/hawthorne/run.sh` (`cmd_next` only), `lib/hawthorne/session.sh` (`cmd_start`, `cmd_resume` flag parsing,
  `hw_segment`, `hw_supervise`), `tests/test-hawthorne-per-session.sh`. Size S. Verify: that test,
  `tests/test-hawthorne-heartbeat-contract.sh`, `tests/test-hawthorne-ship-base-sha.sh` and `tests/test-contract.sh`
  pass. The skill text (R24) is the user's locked edit, already on the branch.
- [ ] T4: Moab passes the flags on: `--per-session N` on `moab start` and `resume`, and `--new-overlay` on `moab
  resume`, plus help lines 14 and 18 (R25, R26). Needs T3. Files: `lib/moab/stage.sh` (`cmd_start`, `cmd_resume`),
  `bin/moab` (help lines 14 and 18 only), `tests/test-moab-flags-0-9-0.sh`. Size S. Verify: that test and
  `tests/test-moab.sh` pass.
- [ ] T5: `release-notes.md` and `MIGRATION.md`'s lines. These cover the behaviour changes, the copy's path, the new
  flags and the known limits (R27). Needs T4. Files: `docs/specs/core-0-9-0-approve/release-notes.md`,
  `MIGRATION.md`. Size S. Verify: `bash tests/test-clean.sh` and `tests/test-migration.sh` pass.
