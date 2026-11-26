# core-stamp-trust: tasks

Order: the payload probe and interface first, then tests and code for recording, then the gate and guards, then
preflight. Every task after T2 needs core-config-trust merged. The review and its extra round are the stage's, after T9.

- Test files are new, mode 100755, `shellcheck -x -S style` clean from the repo root, with no run of twelve digits
  (core-config-trust R27). Tests call the core by path and use `tests/lib.sh`'s `HOME` and both mocks.
- Hook fixtures that name a deploy command or env file are written with the file tools (CLAUDE.local.md).
- `agent-verify fast` runs `tests/run.sh`, about 30 minutes: run the next test task while it runs.

- [ ] T1: Tests for the interface, and the payload probe (R1, R2, R16, R23, R24).
  - Cases: `kit-info` lists both keys with their defaults; the registry has `record-verify` with its `needs`;
    MIGRATION.md has both rows; health FAILs on `PREFLIGHT_VERIFY=stamp` with `VERIFY_STAMP_TRUSTED` empty, and on a
    bad `PREFLIGHT_VERIFY` value.
  - Payload (design §1): before writing the hook's test payloads, check Claude Code's hook documentation for the
    PostToolUse Bash payload's output field, and write what it says, with where it says it, in the test's header. No
    test starts a real `claude`. If the docs don't settle it, keep the guess and say so in the stage's journal.

  Files: `tests/test-kit-info-stamp-trust.sh` (new). Verify: it fails until T2.
- [ ] T2: The interface (design §4): `KA_KEYS` rows, the registry entry with a stub `hooks/kit-record-verify.sh` that
  exits 0, ADAPTER.md, MIGRATION.md, the fixtures, and `release-notes.md`. Run `tests/test-install-hooks.sh`,
  `tests/test-kit-hooks-health.sh`, `tests/test-install.sh`, `tests/test-migration.sh` and `tests/test-kit-info.sh`
  before committing: they are locked and must pass unchanged. R1, R2, R16, R23-R26. Files: `lib/adapter.sh`,
  `hooks/kit-hooks.json`, `hooks/kit-record-verify.sh`, `ADAPTER.md`, `MIGRATION.md`, `tests/fixtures/kit-info-defaults.tsv`,
  `tests/fixtures/kit-info-full.tsv`, `docs/specs/core-stamp-trust/release-notes.md`. Verify:
  `bash tests/test-kit-info-stamp-trust.sh && agent-verify fast`.
- [ ] T3: Tests for recording (R3-R6, R13, R14). Payloads to the hook, on both mocks, with stub verify output:
  - a bare `fast` and a bare `full --all` pass records, with mode 0700 and the right name;
  - none of these record: piped, `cd x &&`, `; true`, `|| true`, `&`, `FOO=1 …`, `bash -c '…'`, a failing run, a
    passing line for the other mode, a `SKIPPED BY` line, `paths`, `diff`, an `echo` of a passing line, and a
    fingerprint that differs from the in-checkout stamp's;
  - with the key empty, nothing records and no library loads (an unloadable library still exits 0).

  Files: `tests/test-kit-record-verify.sh` (new). Verify: it fails until T4.
- [ ] T4: The record hook and its library functions (design §1). R3-R6, R13, R14. Files: `hooks/kit-record-verify.sh`,
  `lib/kit-common.sh`. Verify: `bash tests/test-kit-record-verify.sh && agent-verify fast`.
- [ ] T5: Tests for the gate and the guards (R7-R12):
  - with the key set, an agent-written in-checkout stamp doesn't pass Stop, and a recorded one does;
  - the block message names the bare-command rule;
  - Write, Edit and MultiEdit under the directory are blocked, by both spellings;
  - `echo x > <dir>/f`, `tee`, `rm`, `cp` into it are refused, and `cat` of it is allowed;
  - the generated settings layer has the deny when the directory is outside `~/.config/<KIT_NAME>/`, and not twice
    when inside;
  - `hw_protected_globs` prints it;
  - with the key empty, all of this is as 0.3.2.

  Files: `tests/test-kit-stamp-trusted.sh` (new). Verify: it fails until T6.
- [ ] T6: The gate, the guards, settings and protected paths (design §2). R7-R12. Files: `lib/kit-common.sh`,
  `hooks/kit-require-verify.sh`, `hooks/kit-guard-tests.sh`, `hooks/kit-guard-bash.sh`, `lib/kit-rules.sh`,
  `lib/install/settings.sh`, `lib/hawthorne/policy.sh`. Verify: `bash tests/test-kit-stamp-trusted.sh && bash
  tests/test-kit-record-verify.sh && agent-verify fast`.
- [ ] T7: Tests for preflight (R17-R21), with a verify stub that fails if it's called:
  - under `CLAUDECODE`, a matching trusted stamp passes without calling verify;
  - a stale, missing or in-checkout-only stamp FAILs with the numbered step;
  - without `CLAUDECODE`, verify runs;
  - `run` is as 0.3.2;
  - in the workspace mock, the root's stamp is the one read.

  Files: `tests/test-hawthorne-preflight-stamp.sh` (new). Verify: it fails until T8.
- [ ] T8: Preflight and health (design §3), and the prep step's text. R17-R22. Files: `lib/hawthorne/run.sh`,
  `bin/kit-info`, `skills/hawthorne/SKILL.md`. Verify: `bash tests/test-hawthorne-preflight-stamp.sh && agent-verify
  fast`.
- [ ] T9: Health for the trusted directory (R15), and the release notes' last lines (R26). Files: `bin/kit-info`,
  `docs/specs/core-stamp-trust/release-notes.md`. Tests in `tests/test-kit-info-stamp-dir.sh` (new), written first in
  this task. Verify: `bash tests/test-kit-info-stamp-dir.sh && agent-verify fast`.
