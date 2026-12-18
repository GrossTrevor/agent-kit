# core-0-9-0-overlay: tasks

Stage S1 of core-0-9-0. Before the night:
- the user makes design.md's "Locked edits" on S1's stage branch (D-3 A);
- the lead runs design.md's "Probe" by day, with the user's OK (R21).

Every task is +1 review: its fix round gets its own review before the merge. Tests come first, each in a new file,
from a test-writer. T1 to T4 all edit `lib/hawthorne/overlay.sh`, so they run in order.

- [ ] T1: The keys, the core's own rules and B-58: three new `KA_KEYS` rows, `GUARD_HOOK` as kind `a`,
  `hw_core_rules` with `kit-status backlog add *`, the health checks, ADAPTER.md and MIGRATION.md rows, and the web
  mock's values (R1, R4, R7, R9, R14 health, R16, R18, R22, R23, R25). Files: `lib/adapter.sh`,
  `lib/hawthorne/overlay.sh` (`hw_needed` and the new `hw_core_rules` only), `bin/kit-info`, `ADAPTER.md`,
  `MIGRATION.md`, `tests/mocks/web/kit/adapter.conf` (added lines only), `tests/test-kit-info-overlay-keys-0-9-0.sh`. Size S.
  Verify: that test, `tests/test-kit-info.sh`, `tests/test-kit-hooks-keys.sh`, `tests/test-contract.sh`,
  `tests/test-contract-fold.sh` and `tests/test-migration.sh` pass.
- [ ] T2: C-31 and C-44: the star rule, the refuse rule and the guard list in `hw_rule_problem`, `hw_guard_passes` and
  `hw_guard_clear_all` (R2 to R6, R8, R17). Needs T1. Files: `lib/hawthorne/overlay.sh`,
  `tests/test-hawthorne-overlay-narrowing.sh`, `tests/test-hawthorne-guard-hooks.sh`. Size S. Verify: those two tests,
  `tests/test-contract.sh`, `tests/test-contract-fold.sh` and `tests/test-hawthorne-overlay-cross-session.sh` pass.
  R8's property case runs at least 200 generated rule bodies.
- [ ] T3: C-33: the ask-rule list in `cmd_overlay`, `refuse` at the dry run, `--add` and the lint, and the gate's deny
  (R10 to R15). Needs T2. Files: `lib/hawthorne/overlay.sh`, `hooks/hawthorne-gate.sh`,
  `tests/test-hawthorne-ask-rules.sh`. Size S. Verify: that test, `tests/test-contract.sh`,
  `tests/test-contract-fold.sh`, `tests/test-agents-one-git-command.sh` and `tests/test-hawthorne-settings-files.sh`
  pass.
- [ ] T4: B-71: `onFailure: "block"` on the run guard's hook object, and the MIGRATION.md re-approval line (R19, R20).
  Parks if the probe found the field ignored (R21). Needs T3. Files: `lib/hawthorne/overlay.sh` (`hw_overlay_json`),
  `MIGRATION.md`, `tests/test-hawthorne-overlay-onfailure.sh`. Size S. Verify: that test,
  `tests/test-hawthorne-overlay-cross-session.sh`, `tests/test-contract.sh`, `tests/test-hawthorne-guard-tighten.sh`
  and `tests/test-moab.sh` pass.
- [ ] T5: `release-notes.md`: behaviour changes, the new keys and defaults, the MIGRATION lines and known limits
  (R27). Needs T4. Files: `docs/specs/core-0-9-0-overlay/release-notes.md`. Size S. Verify: `bash
  tests/test-clean.sh` passes.
