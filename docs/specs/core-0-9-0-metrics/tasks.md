# core-0-9-0-metrics: tasks

Stage S5 of core-0-9-0. Before the night: this spec, its plan and decisions are committed on main, and main is pushed.
No locked edit is planned, and no adapter key is added. The planner recounts the locked tests against every test file on
HEAD, because R11, R18 and R19 rest on `tests/test-metrics.sh`, `tests/test-metrics-workspace.sh` and
`tests/test-release-files.sh` passing unchanged.

No task is +1 review. Tests come first, each in a new file, from a test-writer, on both mock kits (`tests/mocks/web`,
`tests/mocks/workspace`), with synthetic fixtures only (new files under `tests/fixtures/metrics/`), never a real
transcript, stream or run file. New array locals in shared libraries get a prefix (S4's journal: an unprefixed one broke
shellcheck in locked tests), and every implementer runs the shellcheck slice of `tests/run.sh`, not only its own files.
T2 and T3 both edit AGENTS.md (one `--help` range each), so they run in a chain after T1.

- [ ] T1: The history readers, `km_history` (R1 to R6). Files: `lib/metrics/history.sh`, `tests/fixtures/metrics/`
  (new), `tests/test-metrics-history-0-9-0.sh`. Size M. Verify: that test passes, with the R2 marker property, the R3
  hostile-value property, R5's de-duplication and R4's skipped counts.
- [ ] T2: `kit-metrics report` (R7 to R11, R18 for kit-metrics). Files: `lib/metrics/report.jq`, `bin/kit-metrics`,
  `AGENTS.md` (the `kit-metrics` range only), `README.md` (a new kit-metrics bullet and `metrics/` in the Layout `lib/` row), `tests/test-metrics-report-0-9-0.sh`.
  Size M. Depends on T1. Verify: that test, `tests/test-metrics.sh`, `tests/test-metrics-workspace.sh` and
  `tests/test-release-files.sh` pass.
- [ ] T3: `kit-status estimate` (R12 to R17, R18 for kit-status). Files: `lib/status/estimate.jq`, `lib/status/estimate.sh`
  (the verb and its budget parser), `bin/kit-status` (dispatch and header), `AGENTS.md` (the `kit-status` range only),
  `README.md` (the kit-status bullet), `tests/test-status-estimate-0-9-0.sh`. Size M. Depends on T1, T2. Verify: that
  test, every `tests/test-status*.sh` and `tests/test-release-files.sh` pass.
- [ ] T4: Release notes and the stage's review (R19). Files: `docs/specs/core-0-9-0-metrics/release-notes.md`. Size M.
  Depends on T3. Verify: `tests/run.sh` passes with shellcheck run, and `tests/test-clean.sh` passes.
