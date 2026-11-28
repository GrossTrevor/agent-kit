# release-0-4-0: tasks

These run last in S3, after core-verify-kit's T12 and its review rounds, because the release files describe what S3
built. R1 (`tests/lib.sh`) and R1b (the two release-notes checks, `docs/proposals/release-0-4-0-3.patch`) are the
user's edits at S3's check-in. They aren't tasks, and no agent makes them. A new test that reads `docs/specs/` skips
when it is absent, as `tests/test-release-files.sh` does, or release-check fails in the vendored copy.

- Test files are new, mode 100755, `shellcheck -x -S style` clean from the repo root, with no run of twelve digits
  (R18). They call the core by path and use `tests/lib.sh`'s `HOME` and both mocks.
- `agent-verify fast` runs `tests/run.sh` in parallel, about 4-5 minutes (D-5 A): run the next task's test-writer while
  it runs.

- [ ] T1: Tests for the guard keys (R3-R6), as design §1's "The test" lists them. They cover:
  - the four keys don't reach `EXTRA_FAST_CMD` or a plan step;
  - a sentinel key and the module's `plan` verb still see the config;
  - a key from agent-verify's own environment passes through;
  - D-7's repro: a scratch repo's built-in protected test is still refused from inside a step.

  Files: `tests/test-verify-config-guard-keys.sh` (new). Verify: it fails until T2.
- [ ] T2: `AV_GUARD_KEYS`, `av_guard_env_init` and `av_guard_unexport`, and `run_in` (design §1), plus ADAPTER.md's
  "Repo config keys" note (R7) and `docs/specs/release-0-4-0/release-notes.md` (its CHANGELOG lines). Before
  committing, run these unchanged:
  - `tests/test-verify-core.sh` and `tests/test-verify-scan.sh`, which pin R5;
  - `tests/test-verify-stacks.sh`, `tests/test-verify-modes.sh`, `tests/test-verify-graph.sh` and `tests/test-slots.sh`;
  - core-verify-kit's new `tests/test-verify-plan-root.sh` and `tests/test-verify-kit-modes.sh`.

  Needs core-verify-kit T8 (`lib/verify/run.sh`) and T4 (`bin/agent-verify`). R3-R7. Files: `lib/verify/config.sh`,
  `lib/verify/run.sh`, `bin/agent-verify` (one call line), `ADAPTER.md`, `docs/specs/release-0-4-0/release-notes.md`.
  Verify: `bash tests/test-verify-config-guard-keys.sh && agent-verify fast`.
- [ ] T3: The release files (design §2):
  - VERSION `0.4.0`;
  - CHANGELOG `## 0.4.0 (<date -u +%F>)` from the four `release-notes.md` files and R10's non-spec changes (R9-R11);
  - MIGRATION `## 0.3.2 to 0.4.0` (R12).

  Before committing:
  - read every bullet of each `release-notes.md` against the entry;
  - diff `KA_KEYS` and `KA_FUNCTIONS` against `git show 5107c87:lib/adapter.sh` and check each is in MIGRATION's
    section (R13);
  - read every added line for kit, person, host and cloud names (R14).

  Needs every core-config-trust (S2c's T14 included), core-stamp-trust (S2c's T10 included), core-verify-kit and release-0-4-0 T1-T2 task.
  R8-R14. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`. Verify:
  `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-clean.sh && agent-verify full`.
- [ ] T4: The release check and the tarball (design §3). Start `tools/release-check.sh` in the background on the
  committed T3. When it prints `release-check: PASS 0.4.0`, run `tools/make-release.sh`. Put the tarball's path and
  sha256 in the stage journal (`moab journal core-0-4-0 add`) for the morning report. Never `--force`, never sync,
  install, tag or push (R17). R15-R17. Files: none committed (`dist/` is ignored). Verify: `tools/release-check.sh`
  prints `release-check: PASS 0.4.0`, and `tools/make-release.sh` prints the `dist/agent-kit-core-0.4.0.tar.gz` sha256.
