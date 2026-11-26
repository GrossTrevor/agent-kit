# core-verify-kit: tasks

Order: the interface first, then a test task and its implementation per item. C-2 comes first because it changes the
driver's start, and C-18 last, so the check-in can move it out if the night is full (campaign S3's note). The review,
with C-2's extra round, is the stage's, after T12.

- Test files are new, mode 100755, `shellcheck -x -S style` clean from the repo root, with no run of twelve digits
  (core-config-trust R27). Tests call the core by path and use `tests/lib.sh`'s `HOME` and both mocks.
- `agent-verify fast` runs `tests/run.sh`, about 30 minutes: run the next test task while it runs.

- [ ] T1: Tests for the interface (R23, R24). `kit-info` lists the four keys and their defaults, and the web mock's
  values. MIGRATION.md has a row for each. The workspace mock's `stack-demo.sh plan-root fast` exits 3 with no
  `MOCK_PLAN_ROOT`. Files: `tests/test-kit-info-verify-kit.sh` (new). Verify: it fails until T2.
- [ ] T2: The interface (design §6): `KA_KEYS` rows, ADAPTER.md (the keys, the verb table, the plan-line table),
  MIGRATION.md, the fixtures, the mocks' additions (`tests/mocks/web/kit/adapter.conf`, `tests/mocks/web/kit/modes/`,
  `tests/mocks/workspace/kit/stack-demo.sh`), and `release-notes.md`. Run every locked `tests/test-verify-*.sh`,
  `tests/test-kit-info.sh` and `tests/test-migration.sh` before committing: they must pass unchanged, or the mock value
  moves to a scratch copy (R24). R23-R26. Files: `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`,
  `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`, `tests/mocks/web/kit/adapter.conf`,
  `tests/mocks/web/kit/modes/baseline`, `tests/mocks/web/kit/modes/approve-config`,
  `tests/mocks/workspace/kit/stack-demo.sh`, `docs/specs/core-verify-kit/release-notes.md`. Verify:
  `bash tests/test-kit-info-verify-kit.sh && agent-verify fast`.
- [ ] T3: Tests for kit modes (R1-R7). Cases:
  - a kit mode runs with its arguments unchanged, the documented environment and the script's exit status;
  - a core name in the key runs the core mode, and health FAILs;
  - a `user` mode refuses under `CLAUDECODE` and without a terminal (`script` gives one in the allowed case, if present);
  - `before-config` without `user` is refused;
  - an unapproved config refuses a plain kit mode, and not a `user,before-config` one;
  - no stamp of either kind is written by a kit mode;
  - an unknown mode exits 2;
  - `--help` lists the kit's modes.

  Files: `tests/test-verify-kit-modes.sh` (new). Verify: it fails until T4.
- [ ] T4: Kit-mode dispatch, the stamp refusal and health (design §1). R1-R7, R25. Files: `bin/agent-verify`,
  `lib/kit-common.sh`, `bin/kit-info`. Verify: `bash tests/test-verify-kit-modes.sh && agent-verify fast`.
- [ ] T5: Tests for `plan-root` (R8-R11), on the workspace mock with `MOCK_PLAN_ROOT`. Cases:
  - it runs once, before the per-repo steps;
  - a failing root step stops the run before them;
  - `--all` on a clean workspace runs it, and without `--all` a clean workspace still says "nothing to check";
  - a root test log counts as evidence;
  - exit 3 is as 0.3.2;
  - repo mode never calls it.

  Files: `tests/test-verify-plan-root.sh` (new). Verify: it fails until T6.
- [ ] T6: `av_ws_root_plan` and its calls (design §2). R8-R11. Files: `lib/verify/workspace.sh`, `lib/verify/modes.sh`.
  Verify: `bash tests/test-verify-plan-root.sh && agent-verify fast`.
- [ ] T7: Tests for `may-be-missing` (R12-R14). Cases:
  - 127 with the field prints SKIPPED, warns, and the PASS line counts it;
  - 127 without the field fails;
  - 1 with the field fails;
  - the field on a `test` step is rejected at the plan check;
  - the PASS line still matches `VERIFY_PASS_REGEX`.

  Files: `tests/test-verify-lint-skipped.sh` (new). Verify: it fails until T8.
- [ ] T8: The plan check, the step and the summary (design §3). R12-R14. Files: `lib/verify/stacks.sh`,
  `lib/verify/run.sh`. Verify: `bash tests/test-verify-lint-skipped.sh && agent-verify fast`.
- [ ] T9: Tests for evidence (R15-R18). Cases:
  - an extra pattern matches a JUnit-style `Tests run: 3` log;
  - the default still matches;
  - ANSI-coloured `Tests: 3 passed` counts;
  - `Tests run: 0` doesn't count under a `[1-9]` pattern;
  - a repo's `TEST_EVIDENCE_REGEX` replaces the extras;
  - a bad extra is warned, left out, and FAILs health.

  Files: `tests/test-verify-evidence-extra.sh` (new). Verify: it fails until T10.
- [ ] T10: Evidence matching and its health line (design §4). R15-R18. Files: `lib/verify/evidence.sh`,
  `bin/kit-info`. Verify: `bash tests/test-verify-evidence-extra.sh && agent-verify fast`.
- [ ] T11: Tests for C-18 (R19-R22). Cases:
  - a `VALUE_EXCLUDE` path skips VALUE_RULES and IDENTIFIER_PATTERNS in `full`;
  - the same path still trips the `.env` and exposed-name checks;
  - an empty list is as 0.3.2;
  - `AUDIT_VALUES=on` writes redacted `values` rows that `--accept` round-trips, skipping excluded and vendored paths
    and allowed values;
  - `off` is byte-identical to 0.3.2's audit files.

  Files: `tests/test-verify-value-exclude.sh` (new), `tests/test-verify-audit-values.sh` (new). Verify: both fail
  until T12.
- [ ] T12: The value scan and the audit pass (design §5), and the release notes' last lines. R19-R22, R26. Files:
  `lib/verify/scan.sh`, `lib/verify/audit.sh`, `docs/specs/core-verify-kit/release-notes.md`. Verify:
  `bash tests/test-verify-value-exclude.sh && bash tests/test-verify-audit-values.sh && bash tests/test-verify-audit.sh
  && agent-verify fast`.
