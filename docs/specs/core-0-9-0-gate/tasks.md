# core-0-9-0-gate: tasks

Stage S7 of core-0-9-0. Before the night: this spec, its decision, plan and the planner's locked-test recount on main and
pushed. One locked edit, the user's, on the stage branch before prep (D-3 A, plan.md).

Every task is +1 review: it changes what the Stop gate reads or prints. Tests come first, each in a new file, from a
test-writer, on both mock kits (`tests/mocks/web`, `tests/mocks/workspace`). Brief every agent with S6's lessons:
- Run `shellcheck -x -S style` on a new test file from the repo root before its first commit. The test guard locks it
  after that commit, and `tests/run.sh` fails on info notes too.
- Prefix every local in `lib/common.sh` and `lib/kit-common.sh`, because SC2153 fires in their sourcers. Run the whole
  `tests/run.sh` shellcheck list, not only your own files.
- Don't run agent-verify (the lead runs it after each merge). Call `code <name> <want>` with two arguments. Show each
  new check red on main. Edit with the file tools.

T1 and T2 both edit `lib/common.sh`, and T2 and T3 both edit `lib/kit-common.sh`, so the tasks run as one chain.

- [ ] T1: The fingerprint (R1 to R6, B-159, B-162, B-163), +1 review. Files: `lib/common.sh` (`kc_repos`, `kc_repo_lines`,
  `kit_fingerprint`), the comments in `lib/verify/ratchet.sh`, `lib/verify/workspace.sh` and `lib/hawthorne/policy.sh`
  that describe `kc_repos`' status, `tests/test-fingerprint-repos-0-9-0.sh`. Size M. Verify: that test (an empty list
  and a failed list give no fingerprint, the injected kill of `regular_files_z`, `a|;d;#` and the other hostile names
  under R5, and R6's byte-identity against a copy of 0.8.3's `kit_fingerprint`) and every `tests/test-fingerprint*.sh`,
  `tests/test-kit-common.sh`, `tests/test-stamp*.sh`, `tests/test-kit-info-tidy*.sh`, `tests/test-plan-pins*.sh`,
  `tests/test-status-check-workspace*.sh`, `tests/test-status-handoff.sh` and `tests/test-verify-workspace.sh` pass.
- [ ] T2: One exclude, raw names, C locale (R7 to R11, B-161, B-145), +1 review. Files: `lib/common.sh` (the shared
  exclude, and `kc_repo_lines` using it), `lib/kit-common.sh` (`kc_nul_paths`, `kc_changed_paths`, `kc_repo_changed`),
  `tests/test-changed-exclude-0-9-0.sh`. Size M. Depends on T1. Verify: that test (`x-a.b$` and `x-a..b$` agreeing,
  R8's property over generated patterns and names, B-145's trigger in a UTF-8 locale, R9 against 0.8.3's copies, R11's
  three caller states) and every `tests/test-changed-paths*.sh`, `tests/test-fingerprint*.sh`,
  `tests/test-kit-stop-gate*.sh` and `tests/test-verify-changed-fail.sh` pass.
- [ ] T3: Escape control bytes where names are printed (R12, R13, B-146), +1 review. Files: `lib/kit-common.sh` (the print
  function only), `hooks/kit-require-verify.sh`, `lib/verify/diff.sh`, `tests/test-path-print-0-9-0.sh`. Size S. Depends
  on T2. Verify: that test (an escape sequence, `\x01`, a tab and DEL in a name, in the gate's message and in the
  report's risk, vendored, removed and untested lines, with the decision unchanged) and every `tests/test-kit-stop-gate*.sh`,
  `tests/test-changed-paths*.sh` and `tests/test-verify-diff*.sh` pass.
- [ ] T4: Release notes and the stage's review with the Codex second opinion, the fix round reviewed again before the
  merge (R14 to R17). Files: `docs/specs/core-0-9-0-gate/release-notes.md`. Size M. Depends on T1, T2, T3. Verify:
  `tests/run.sh` passes with shellcheck run, and `tests/test-clean.sh` passes.
