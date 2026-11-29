# core-status-people: tasks

Order: the interface first, then each item's test and implementation. C-19 comes last, because its review gets the
extra round (campaign S5). The review is the stage's, after T8.

- Test files are new, mode 100755, `shellcheck -x -S style` clean from the repo root, with no run of twelve digits.
  A test that reads `docs/specs/` skips without it.
- `agent-verify fast` takes about 4-5 minutes (D-5 A): run the next test task while it runs.

- [ ] T1: Tests for the interface (R16-R18). They check:
  - `kit-info` lists `USER_LABEL` and `CHECK_WORKSPACE_REPOS` with their defaults, and the mock values;
  - MIGRATION.md rows marked `(0.5.0)`;
  - health on a bad label and a bad value.

  Files: `tests/test-kit-info-status-people.sh` (new). Verify: it fails until T2.
- [ ] T2: The interface (design §4), with ADAPTER.md, MIGRATION.md, the fixtures, the mocks' additions, the health
  lines in `bin/kit-info`, and `release-notes.md`. Before committing, run every locked `tests/test-kit-info*.sh` and
  `tests/test-migration.sh` unchanged. Files: `lib/adapter.sh`, `bin/kit-info`, `ADAPTER.md`, `MIGRATION.md`,
  `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`, `tests/mocks/web/kit/adapter.conf`,
  `tests/mocks/workspace/kit/adapter.conf`, `docs/specs/core-status-people/release-notes.md`. Verify:
  `bash tests/test-kit-info-status-people.sh && agent-verify fast`.
- [ ] T3: Tests for C-11 (R1-R5). They check:
  - the default log is byte-identical to 0.4.0's;
  - the label is written;
  - legacy `Answer (Name, date)` and `Status: decided <date> (B)` entries pass `--check` and show in the report;
  - Hawthorne answers in any case;
  - F-17's guard case.

  Files: `tests/test-status-answer-label.sh` (new). Verify: it fails until T4.
- [ ] T4: C-11 (design §1). Before committing, run every locked `tests/test-status-*.sh` and `tests/test-decide*.sh`
  unchanged. Files: `lib/status/decisions.sh`, `lib/status/check.sh` (the answer line only), `lib/status/view.jq`,
  `lib/status/report.jq`. Verify: `bash tests/test-status-answer-label.sh && agent-verify fast`.
- [ ] T5: Tests for C-12 (R6-R9), on `tests/mocks/workspace` and a scratch copy with `on`. They check:
  - per-repo task commits are found;
  - a missing branch in one repo is a MISMATCH;
  - file checks run at the root;
  - "plan.md without a status file" is a MISMATCH;
  - `off` is byte-identical.

  Files: `tests/test-status-check-workspace.sh` (new). Verify: it fails until T6.
- [ ] T6: C-12 (design §2). Files: `lib/status/check.sh` (`cmd_check`, `check_tasks_ws`), `lib/status/store.sh` if
  needed. Verify: `bash tests/test-status-check-workspace.sh && agent-verify fast`.
- [ ] T7: Tests for C-19 (R10-R15). They check:
  - each of the four refusals, on both mock kits, and the allowed case;
  - a brief reworded to lift the floor, refused on the logged entry;
  - `[ask:]` routing in `--line`, the report and "waiting on you";
  - no tag means byte-identical output;
  - a both-sides case for the run rule.

  Files: `tests/test-hawthorne-decide-floor.sh`, `tests/test-status-ask-tag.sh` (new). Verify: both fail until T8.
- [ ] T8: C-19 (design §3), and the release notes' last lines. Before committing, run every locked
  `tests/test-hawthorne-*.sh`, `tests/test-moab.sh` and `tests/test-contract.sh` unchanged. Files:
  `lib/hawthorne/run.sh` (`cmd_decide`, `hw_brief_floor`), `lib/status/decisions.sh` and `lib/status/view.jq` (the
  `ask` parse), `lib/status/render.jq`, `lib/status/report.jq`, `skills/decide/SKILL.md`, `skills/hawthorne/SKILL.md`,
  `docs/specs/core-status-people/release-notes.md`. Verify: `bash tests/test-hawthorne-decide-floor.sh && bash
  tests/test-status-ask-tag.sh && agent-verify fast`.

Added at S5's check-in (D-4 A), for stage S5b (campaign D-14 A). They run on main after S5's merge (campaign D-15 A).

- [ ] T10: Land fix round 3 as built (D-4 A, review round 3's R3-1 and R3-2). Cherry-pick its two commits from
  `worktree-agent-a46d801a7ab87a812` with `-n`, each committed under this task's subject: c55e0b9 as
  `test(T10): …` (it adds `tests/test-status-people-review-s5-r3.sh`, new, mode 100755), then 131cc39 as
  `feat(T10): …`. No other change. Files: `tests/test-status-people-review-s5-r3.sh`, `lib/hawthorne/run.sh`,
  `lib/status/decisions.sh`, `docs/specs/core-status-people/release-notes.md`. Verify: `bash
  tests/test-status-people-review-s5-r3.sh && agent-verify fast`.
- [ ] T11: Tests for round 2's finding 2 (a false refusal). They check:
  - allowed: each of finding 2's repro forms (`A because B needs a migration`, `A over B because it's smaller`,
    `B over A because …`, `A, not C: …`, `A because C-19's floor …`, `A because it keeps plan B open`,
    `A because the A/B test …`, `A because a B-tree supports range scans`), with `Option:` matching;
  - refused: `A or B`, `A/B`, `A and B`, `Option A or Option B`, `A, B` and `A & C`;
  - the Option field's full scan unchanged, and every refusal of the r1, r2 and r3 files still holding.

  Files: `tests/test-status-people-review-s5b.sh` (new). Verify: it fails until T12.
- [ ] T12: The fix (finding 2's "Fix", `lib/hawthorne/run.sh`, the Recommendation scan only), and the release notes'
  Known limits: round 2's findings 3-8, R3-3, and fix round 3's narrower boundary set (`[Confidence: medium]` and
  `smaller.Confidence: high` are refused: fails closed). Before committing, run every locked
  `tests/test-hawthorne-*.sh`, `tests/test-status-people-review-s5-r*.sh` and `tests/test-contract.sh` unchanged.
  Files: `lib/hawthorne/run.sh` (`hw_brief_floor`, `hw_names_other` if needed),
  `docs/specs/core-status-people/release-notes.md`. Verify: `bash tests/test-status-people-review-s5b.sh && agent-verify
  fast`.
