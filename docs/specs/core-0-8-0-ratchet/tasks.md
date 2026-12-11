# core-0-8-0-ratchet: tasks

**Order:**
- The verb first (T1, T2), then the step hook (T3, T4), then the mode (T5, T6), then the release notes (T7).
- Shared files: `ADAPTER.md` T2 → T4 → T6, and `lib/verify/ratchet.sh` T4 → T6. Each test task owns only its new file,
  so T1, T3 and T5 can be written ahead of their implementers.
- **+1 review:** none (D-1 A). No task changes a guard, a hook or the installer.
- **Locked edits:** none. No task owns a locked test, a fixture, a mock line or a pinned source.

**Every task:**
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), and free of twelve-digit
  runs. They need no git history beyond what they make in `$WORK`, and call the core by path (`$CORE/bin/agent-verify`,
  `$CORE/bin/kit-info`). They cover both mocks (`tests/mocks/web`, `tests/mocks/workspace`, copied to `$WORK`) and stub
  eslint, tsc, ruff, semgrep, gitleaks and bwrap (never the network). They write any file under `.kit/` or `.wskit/`
  with the file tools or from inside the test script, never in a Bash command line that names the path (journal,
  S1 quirk).
- Before committing, run the locked tests the task's files touch, unchanged (R13). `agent-verify fast` takes about 15
  minutes here: start it in the background, and write the next test task meanwhile.
- Commit subjects `test(Tn): …` and `feat(Tn): …`.

**Tasks:**

- [ ] T1: Tests for the `counts` verb (R1-R4). Cover:
  - js lint on fixture eslint JSON: errors, warnings and fatal messages counted, paths root-relative;
  - js lint scripts with `&&`, `;`, `|`, `$(` and a redirection answer 3;
  - js typecheck on fixture `tsc --pretty false` output, with per-file and `-` lines, and a non-tsc script answering 3;
  - py lint on fixture ruff JSON with and without `uv run`, and py typecheck answering 3;
  - a stubbed tool exiting 2 makes the verb exit 2.
  Files: `tests/test-verify-ratchet-counts-0-8-0.sh` (new). Verify: it fails until T2.
- [ ] T2: `js_counts` and `py_counts`, the `counts` verb in each module's dispatch, and the verb's row in ADAPTER.md's
  verb table (R15, part). Files: `lib/stacks/js.sh`, `lib/stacks/py.sh`, `ADAPTER.md`. Verify: `bash
  tests/test-verify-ratchet-counts-0-8-0.sh && bash tests/test-verify-stacks.sh && agent-verify fast`.
- [ ] T3: Tests for the step hook (R5-R8, R12-R14). Use a scratch module that answers `counts` from files. Cover:
  - the baseline taken from the merge-base: a working-tree edit and a branch commit raising it are both ignored;
  - held: WARN plus the warning's totals;
  - risen: FAIL listing the files;
  - counts exits 3, 2, 5, or prints a bad line;
  - a malformed or duplicate baseline;
  - no baseline on both mocks, unchanged from 0.7.0;
  - a passing step untouched, and a `test` step never held;
  - `lint baseline` under "Needs attention" in `diff` and `full`;
  - the workspace mock, per repo;
  - the property (R8): at least 200 generated baselines and counts, the verdict matching "every count at or below".
  Files: `tests/test-verify-ratchet-0-8-0.sh` (new). Verify: it fails until T4.
- [ ] T4: `lib/verify/ratchet.sh` (the baseline read and `av_ratchet_step`, design §1-2), the hook in
  `lib/verify/stacks.sh`, the `lint baseline` rule in `lib/verify/diff.sh` (§5), and ADAPTER.md's baseline paragraph
  (R15, part). Files: `lib/verify/ratchet.sh` (new), `lib/verify/stacks.sh`, `lib/verify/diff.sh`, `ADAPTER.md`,
  `bin/agent-verify` (sourcing `ratchet.sh` only). Verify: `bash tests/test-verify-ratchet-0-8-0.sh && bash
  tests/test-verify-stacks.sh && bash tests/test-verify-diff.sh && bash tests/test-verify-workspace.sh && agent-verify
  fast`.
- [ ] T5: Tests for the mode (R9-R11, R14, R15 help). Cover:
  - `agent-verify ratchet`'s files, summary line and exit codes;
  - `--accept` refused with `CLAUDECODE` set and with no terminal, writing nothing, and accepted under a pty (`script`)
    with `CLAUDECODE` unset, writing the sorted baseline;
  - `kit-info health` FAILing a kit mode named `ratchet`;
  - `--help` naming the mode;
  - the workspace mock.
  Files: `tests/test-verify-ratchet-mode-0-8-0.sh` (new). Verify: it fails until T6.
- [ ] T6: `mode_ratchet` (§4), the mode in `bin/agent-verify` (mode list, `km_res`, help header) and `bin/kit-info`
  (core mode names), the help header kept at 18 lines (plan.md), and `ratchet` as an `AV_MODE` value in ADAPTER.md. Files:
  `lib/verify/ratchet.sh`, `bin/agent-verify`, `bin/kit-info`, `ADAPTER.md`. Verify: `bash
  tests/test-verify-ratchet-mode-0-8-0.sh && bash tests/test-verify-docs.sh && bash tests/test-verify-core.sh && bash
  tests/test-verify-kit-modes.sh && agent-verify fast`.
- [ ] T7: `release-notes.md`: the CHANGELOG lines (the mode, the verb, the step's WARN), the MIGRATION lines (no new
  key; how to adopt it: run `agent-verify ratchet --accept`, then commit the file), the known limits (renames, pyright
  and mypy, direct commits to the base branch), and `## Test files` from `git diff --name-only <stage base> HEAD --
  tests/`. Files: `docs/specs/core-0-8-0-ratchet/release-notes.md` (new). Verify: `bash tests/test-clean.sh`.
