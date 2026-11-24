# core-0.3.1: tasks

All tasks are S. The order: T1 first, because it's the one edit to a locked test and has to be approved before
anything else lands. Then six independent pairs, each a test task first and its implementation second, in disjoint
files. The release comes last.

- Test files are new: existing ones are locked (AGENTS.md, "Tests (D-1, R45)").
- Each new test file is mode 100755, `shellcheck -x -S style` clean, and holds no literal 12-digit run (R29).
- Tests call the core by path (`$CORE/...`) and run under `tests/lib.sh`'s throwaway `HOME`.
- Anything that reads the adapter runs against both `tests/mocks/web` and `tests/mocks/workspace`.
- `agent-verify fast` runs `tests/run.sh`, which takes about 3 minutes.

- [ ] T1: The approved edit to `tests/test-release-files.sh` (D-1 must be A; needs `touch .agent/allow-test-edits` from
  the user, removed after). Change only the R54 block and the header's first bullet:
  - VERSION is `MAJOR.MINOR.PATCH`;
  - the first heading is `## <VERSION> (YYYY-MM-DD)` with a real date;
  - no Unreleased heading is left.

  Before committing, check that it still passes on 0.3.0 and fails on a scratch copy with VERSION `0.3.1` and no
  matching CHANGELOG heading (RELEASE_ROOT). R1, R2. Files: `tests/test-release-files.sh`. Verify:
  `bash tests/test-release-files.sh`.
- [ ] T2: Tests for C-17. Manifests are created in reverse and in shuffled order in `$WORK`, on both mocks. The cases:
  - the one-line form and the "N manifests, e.g." form print sorted;
  - two runs give byte-identical output.

  R3. Files: `tests/test-slot-brief-manifest-order.sh` (new). Verify: it fails until T3, on the order cases only.
- [ ] T3: Sort `KSB_MAN` once after the scan in `ksb_brief` (`lib/slots/brief.sh`; design §2). R3, R4. Files:
  `lib/slots/brief.sh`. Verify: `bash tests/test-slot-brief-manifest-order.sh && bash
  tests/test-slot-brief-library-length.sh && agent-verify fast`.
- [ ] T4: Tests for C-25: semgrep with the js pack's `rules.yml` on fixture files in `$WORK`, with metrics off.
  - Not flagged: `new Function(this, id, { a: 1 })`, and the same with a member expression as the id.
  - Flagged: each of R6's cases.
  - With no working semgrep it prints `# SKIP` and counts nothing (design §3).

  R5, R6. Files: `tests/test-verify-js-ts-eval-construct.sh` (new). Verify: it fails until T5, on the not-flagged case
  only.
- [ ] T5: Add `pattern-not: new Function(this, $ID, {...})` to `ts-eval`, with a comment that names the construct
  shape and no library. R5, R6, R30. Files: `lib/stacks/js/rules.yml`. Verify:
  `bash tests/test-verify-js-ts-eval-construct.sh && agent-verify fast`. The verifier pastes one run where semgrep
  really ran.
- [ ] T6: Tests for C-16. Ids are built at run time (`printf '%s%s' 123456 789012`).
  - Status report:
    - two ids one character apart (a space, a comma) both become `[id]`;
    - an id inside a 13-digit run doesn't;
    - scrubbing twice changes nothing;
    - a bad `IDENTIFIER_PATTERNS` dies naming the first `REPO_CONFIG` entry on each mock.
  - Morning report, from a synthetic run state:
    - ARNs, ids and pattern matches are redacted;
    - every step's command line and every path survives byte-for-byte;
    - a bad pattern still writes the report, with the warning.

  R7-R10. Files: `tests/test-status-report-adjacent-ids.sh` and `tests/test-hawthorne-report-redaction.sh` (new).
  Verify: both fail until T7, on the redaction cases only.
- [ ] T7: The new `lib/redact.sh` (`redact_ids`, the `REDACT_*` expressions). `report_scrub` takes its ARN and
  12-digit rules from it (looped), and line 40 names `kc_config_name`. `hw_write_report` pipes the report through
  `redact_ids` (design §4). R7-R10. Files: `lib/redact.sh`, `lib/status/report.sh`, `lib/hawthorne/report.sh`.
  Verify: `bash tests/test-status-report-adjacent-ids.sh && bash tests/test-hawthorne-report-redaction.sh &&
  agent-verify fast`.
- [ ] T8: Tests for C-29. A stub `claude` first on PATH records its environment and argv.
  - A segment's session has `HAWTHORNE_RUN` set to the run id.
  - argv holds `--disallowedTools=AskUserQuestion`, and the prompt is still the last argument.
  - CORE-RULES' Unattended runs section names `HAWTHORNE_RUN`.

  R11, R12. Files: `tests/test-hawthorne-session-env.sh` (new). Verify: it fails until T9.
- [ ] T9: `hw_segment` exports `HAWTHORNE_RUN` and adds `--disallowedTools=AskUserQuestion`. CORE-RULES gets its one
  line (design §5). R11, R12. Files: `lib/hawthorne/session.sh`, `rules/CORE-RULES.md`. Verify:
  `bash tests/test-hawthorne-session-env.sh && agent-verify fast`.
- [ ] T10: Tests for C-30 and for C-29's preflight check, with `HW_EXTRA_MANAGED_DIR` pointed into `$WORK` (add-only, R15).
  - Settings files:
    - a non-JSON user or project settings file: the dry run warns naming it, and preflight FAILs naming it;
    - an empty one is still skipped silently;
    - `managed-settings.d/b.json` and `a.json` are read after `managed-settings.json`, in the order `a`, `b`;
    - a deny rule from a drop-in shows in the dry run;
    - a non-JSON drop-in FAILs preflight.
  - A stub `claude` whose `--help` lacks `--disallowedTools` FAILs preflight.

  R13-R16, R11. Files: `tests/test-hawthorne-settings-files.sh` (new). Verify: it fails until T11.
- [ ] T11: `hw_settings_files` with drop-ins and `HW_EXTRA_MANAGED_DIR`, `hw_settings_bad`, the dry-run warning, and
  preflight's parse check and `--disallowedTools` check (design §5, §6). R13-R16. Files: `lib/hawthorne/overlay.sh`,
  `lib/hawthorne/run.sh`. Verify: `bash tests/test-hawthorne-settings-files.sh && agent-verify fast`.
- [ ] T12: Tests for C-14. Stub `bwrap` and `uname` come first on PATH, with `KI_PROBE_SLEEP=0`.
  - A bwrap that fails once and then works gives true.
  - [PROPERTY] R21: all 32 combinations of existing (true, false, absent, unreadable) × outcome (try 1, 2, 3, never) ×
    opt-in, so false is never written over true or unknown without the opt-in.
  - A fresh install with a failing probe gives false, with 0.3.0's warning.
  - The probe's argv is the full form.
  - A full `tools/kit-install.sh` run under the scratch `HOME` with an existing `true` and a failing bwrap keeps
    `true`.
  - `tests/test-install-hooks.sh` still passes unchanged.

  R17-R21. Files: `tests/test-install-sandbox-retry.sh` (new). Verify: it fails until T13.
- [ ] T13: `ki_sandbox_setting` in `lib/install/hooks.sh`, called from `tools/kit-install.sh:158`, and
  `lib/install/settings.sh` only if the merge order needs it (design §7). It's the installer, so it gets **one more
  review round** before the merge (AGENTS.md). R17-R21. Files: `lib/install/hooks.sh`, `tools/kit-install.sh`, and
  maybe `lib/install/settings.sh`. Verify: `bash tests/test-install-sandbox-retry.sh && bash
  tests/test-install-hooks.sh && agent-verify fast`.
- [ ] T14: (D-2 = A only) Tests for K-1 and K-2, on a scratch spec in `$WORK`, with the briefs written as files.
  - `[blocks: core 0.3.1]` answers "Unblocked: core 0.3.1".
  - `[blocks: T3, T4 follow-up; M2]` gives three items.
  - An item whose token another open decision holds is listed under "Still waiting".
  - Confirming a `decided-by-hawthorne` entry leaves one `**Decided:**` and one `**Unblocked:**`, with the user's
    answer above Hawthorne's.
  - The task-blocking output is unchanged.

  R22-R24. Files: `tests/test-status-decision-unblocked.sh` (new). Verify: it fails until T15.
- [ ] T15: (D-2 = A only) `blocks_text` in `dec_json`, item-based Unblocked, and `dec_set_status` replacing the
  Decided date on confirmation (design §8). R22-R24. Files: `lib/status/decisions.sh`. Verify:
  `bash tests/test-status-decision-unblocked.sh && agent-verify fast`.
- [ ] T16: The release.
  - VERSION is `0.3.1`.
  - CHANGELOG `## 0.3.1 (<date>)` calls out every behaviour change (R25).
  - MIGRATION.md gets its "0.3.0 to 0.3.1" section (R27).
  - ADAPTER.md documents `KI_ALLOW_SANDBOX_FAIL_OPEN` and `HAWTHORNE_RUN` as environment, not keys (R26).
  - Read every added line for kit, person, host and cloud names (R30).
  - Then `tools/release-check.sh`, run in the background.

  Needs T1-T13, and T14-T15 if D-2 is A. R25-R28. Files: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `ADAPTER.md`.
  Verify: `agent-verify full`, then `tools/release-check.sh` prints `release-check: PASS 0.3.1`.
