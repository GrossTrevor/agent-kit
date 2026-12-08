# core-0-7-0-backlog: tasks

**Order:**
- No attended task: nothing here needs a locked edit (requirements.md, "Locked-file pre-scan"; D-5 B).
- Tests first for each component: T1 before T2, T3 before T4, T5 before T6, T7 before T8. T1, T3, T5 and T7 can run
  in parallel; so can T6 and T8 once T2 lands.
- `lib/status/backlog.sh`: T2, then T4. `bin/kit-status`, `AGENTS.md` and `README.md`: T2 only.
- T9 is the lead's, in the main checkout on the stage branch, after T2 and T4 merge: `kit-status backlog add` refuses
  in a worktree (R9).
- T10 is last, after the review's fix round (S2b's journal lesson: re-list the test files then).
- No task is "+1 review": none touches a guard, a hook or the installer.

**Every task:**
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of twelve-digit
  runs, and need no git history (R31). They call the core by path (`$CORE/bin/...`), run under `tests/lib.sh`'s
  scratch `HOME`, and cover both mocks (`tests/mocks/web`, `tests/mocks/workspace`) copied to `$WORK`. The mocks take
  no edit, and `KIT_STATUS_NOW` fixes the date.
- Before committing, run the task's verify and `bash tests/test-status-all.sh`.
- Commit subjects `test(Tn): …`, `feat(Tn): …` or `docs(Tn): …`.

**Tasks:**

- [ ] T1: (M) Tests for the store and the commands: R1-R11, R14, R15, R19, and the [PROPERTY] tests R3 and R4 (design
  section 11). Owns: `tests/test-status-backlog.sh`, `tests/test-status-backlog-props.sh`. Verify: both run and fail
  only on the missing `backlog` verb (`bash tests/test-status-backlog.sh; bash tests/test-status-backlog-props.sh`).
- [ ] T2: (L) `kit-status backlog add|set|list|show` (design sections 2-5). Owns: `lib/status/backlog.sh`,
  `bin/kit-status`, `AGENTS.md` (the `--help` range, R32, and one line in the kit-status section), `README.md` (the
  command list). Deps: T1. Verify: `bash tests/test-status-backlog.sh && bash tests/test-status-backlog-props.sh && bash tests/test-status-all.sh`.
- [ ] T3: (M) Tests for kit issues, the export and `--check`: R12, R13, R16-R18 (R17 [PROPERTY]), R20. Owns:
  `tests/test-status-backlog-export.sh`, `tests/test-status-backlog-check.sh`. Verify: both run and fail only on the
  missing export and checks.
- [ ] T4: (M) Kit-issue redaction, `kit-status backlog export` and the `--check` problems (design sections 3 and 8).
  Owns: `lib/status/backlog.sh` (after T2), `lib/status/check.sh`. Deps: T2, T3. Verify:
  `bash tests/test-status-backlog-export.sh && bash tests/test-status-backlog-check.sh && bash tests/test-kit-info-bug-report.sh && bash tests/test-status-all.sh`.
- [ ] T5: (M) Tests for the run wiring: R21-R23, from fixture run and campaign files. Owns:
  `tests/test-hawthorne-report-backlog.sh`, `tests/test-moab-checkin-backlog.sh`. Verify: both run and fail only on
  the missing field and sections.
- [ ] T6: (M) `backlog_at_start`, the morning report's `## Filed for later` and the check-in's section (design section
  6). Owns: `lib/hawthorne/session.sh`, `lib/hawthorne/report.sh`, `lib/moab/checkin.sh`. Deps: T2, T5. Verify:
  `bash tests/test-hawthorne-report-backlog.sh && bash tests/test-moab-checkin-backlog.sh && bash tests/test-hawthorne-fold-report.sh`.
- [ ] T7: (S) Test for the rule: R24, R25, in the source and in a scratch install. Owns:
  `tests/test-core-rules-backlog.sh`. Verify: it runs and fails only on the missing section.
- [ ] T8: (S) CORE-RULES' `## Backlog` section, last (design section 6). Owns: `rules/CORE-RULES.md`. Deps: T7.
  Verify: `bash tests/test-core-rules-backlog.sh && bash tests/test-core-rules-background.sh`.
- [ ] T9: (M, the lead) The seed, IB-12.1 (R26-R29, design section 7). In the main checkout on the stage branch: write
  `docs/specs/core-0-7-0-backlog/seed.tsv`, run one `kit-status backlog add` per line, add ` (B-<n>)` to each seeded
  roadmap row and the per-item line to each follow-ups file, and write the regression test. Owns:
  `docs/specs/backlog.md`, `docs/specs/core-0-7-0-backlog/seed.tsv`, `docs/specs/roadmap-1-0/tasks.md`,
  `docs/proposals/core-0-4-0-followups.md`, `docs/proposals/capability-slots-followups.md`,
  `tests/test-backlog-seed.sh`. Deps: T2, T4. Verify: `bash tests/test-backlog-seed.sh && bash tests/test-clean.sh`,
  and `kit-status --check` shows no `MISMATCH backlog` line (other specs' lines are S4's).
- The stage's review: every confirmed finding left unfixed and every out-of-scope `[dropped]` line is filed with
  `kit-status backlog add` from the main checkout, not as a brief (R34); a brief is only for a choice.
- [ ] T10: (S) `release-notes.md` for S4 (R33): CHANGELOG lines, no MIGRATION key row, and "Test files" matching
  `git diff main --name-only -- tests/` after the fix round. Owns: `docs/specs/core-0-7-0-backlog/release-notes.md`.
  Deps: T1-T9 and the review. Verify: `bash tests/test-release-files.sh`, and the test-file list matches the diff.
