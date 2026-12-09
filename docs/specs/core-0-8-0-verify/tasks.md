# core-0-8-0-verify: tasks

**Order:**
- The guard first (T1, T2): it is the "+1 review" row, so its fix round gets the most time.
- `ADAPTER.md`: T2 → T4 → T6 → T10. `lib/verify/scan.sh`: T4 → T6 → T8. `lib/verify/run.sh` and `modes.sh`: T8 → T10.
- Each test task owns only its new files, so the test tasks can run side by side once their writer's order allows.
- **+1 review:** T2 (it changes `av_extra_fast_guard`, a guard). Budget a second review round for it before the merge.
- **Locked edits:** the two fixture lines in design.md, "Locked edits", made by the user at the check-in before S1, on
  the stage branch as `test(T5)`. No other task owns a locked test or a pinned source.

**Every task:**
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of twelve-digit runs,
  and need no git history. They call the core by path (`$CORE/bin/agent-verify`, `$CORE/bin/kit-info`), cover both
  mocks (`tests/mocks/web`, `tests/mocks/workspace`, copied to `$WORK`), stub semgrep, gitleaks and bwrap (never the
  network), and build their own scratch adapters for `kit_probe_tool` cases (never edit `tests/mocks/web/kit/adapter.sh`).
- Before committing, run the locked tests the task's files touch, unchanged (R22). `agent-verify fast` takes about 15
  minutes here: start it in the background and write the next test task meanwhile.
- Commit subjects `test(Tn): …` and `feat(Tn): …`.

**Tasks:**

- [ ] T1: Tests for the guard (R1-R4): each line of the B-68 review refused, naming its key, with the step not run;
  the round-7 and round-8 controls still run (`"$SPECS_DIR$SUFFIX"`, `grep '^BASE_BRANCH$'`, `test "$BASE_BRANCH" =
  main`, `--base=${BASE_BRANCH:-main}`, `MY_BASE_BRANCH=x`, `grep -- BASE_BRANCH f`); the documented false refusals
  refused (R5's examples); the property (R4): at least 200 generated lines, the verdict matching bash. Files:
  `tests/test-verify-guard-keys-b68-0-8-0.sh` (new). Verify: it fails until T2.
- [ ] T2: The guard (design §2) and its docs (R5). **+1 review.** Files: `lib/verify/config.sh`, `ADAPTER.md` (the
  `EXTRA_FAST_CMD` paragraph). Verify: `bash tests/test-verify-guard-keys-b68-0-8-0.sh && bash
  tests/test-verify-guard-keys-d13-r7-0-6-2.sh && bash tests/test-verify-guard-keys-d13-r8-0-6-2.sh && agent-verify fast`.
- [ ] T3: Tests for the probes (R19-R21): a scratch kit whose `kit_probe_tool` exits 4 for a required tool and an
  optional one (rows `-`, "not applicable here: …", not in Needs attention, exit 0 when nothing else is wrong); ok rows
  end with the stubbed version line (`git version 9.9.9`), cut at 60 characters, after the note or alone; gitleaks'
  and semgrep's core probes print theirs; a probe with no output adds nothing; `agent-verify paths`' tool rows are
  unchanged. Files: `tests/test-tools-na-version-0-8-0.sh` (new). Verify: it fails until T4.
- [ ] T4: Probes (design §6). Files: `lib/install/tools.sh`, `lib/verify/scan.sh` (`av_gitleaks_ok`,
  `av_semgrep_probe` only), `ADAPTER.md` (`kit_probe_tool` row). Verify: `bash tests/test-tools-na-version-0-8-0.sh &&
  bash tests/test-tools-check.sh && bash tests/test-tools-install.sh && bash tests/test-verify-paths.sh && agent-verify
  fast`.
- [ ] T5: Tests for the semgrep probe and the excludes (R10-R14, R23): `kit_probe_tool semgrep` exits 0, 1, 3, 4, 7, a
  sleep past `KI_TOOL_TIMEOUT=1` and a crash, each giving `full`'s and `paths`' semgrep verdict; untracked items
  excluded from semgrep (a stub records its arguments) and from `audit`'s gitleaks config, never from `full`'s; a
  tracked item warned and scanned; each invalid shape warned, and health FAILs it; the key unread from a repo's config
  and the environment; the property (R14): at least 50 generated cases; `kit-info get SCAN_EXCLUDES_UNTRACKED` on both
  mocks. Files: `tests/test-verify-scan-excludes-0-8-0.sh`, `tests/test-verify-semgrep-probe-kit-0-8-0.sh`,
  `tests/test-kit-info-scan-excludes-0-8-0.sh` (new), plus the user's two fixture lines. Verify: they fail until T6.
- [ ] T6: The semgrep probe and the excludes (design §4). Files: `lib/verify/scan.sh`, `lib/verify/paths.sh`,
  `lib/verify/audit.sh`, `lib/adapter.sh`, `bin/kit-info` (health), `ADAPTER.md` (the key's row), `MIGRATION.md` (its
  row), `tests/mocks/web/kit/adapter.conf` (one added line). Verify: the three T5 files, `bash tests/test-kit-info.sh
  && bash tests/test-migration.sh && bash tests/test-verify-scan.sh && bash tests/test-verify-audit.sh && bash
  tests/test-slot-suggest.sh && agent-verify fast`.
- [ ] T7: Tests for every scanner (R15-R18): on both mocks, every subset of {code, secrets, values} failing (stubs), in
  one repo and across two workspace repos: each failed scanner's tail and log path shown, the FAIL line's first label
  and `; also failed:` list in run order, exit 1 and no stamp (R17, at least 30 cases); "secret scan" skipped after
  "gitleaks works" fails; one failing scanner gives today's FAIL line byte for byte; a failing test step stops before
  any scanner (R18). Files: `tests/test-verify-scanners-all-0-8-0.sh` (new). Verify: it fails until T8.
- [ ] T8: Every scanner (design §5). Files: `lib/verify/run.sh` (`scan_step`), `lib/verify/scan.sh` (`av_scan`),
  `lib/verify/modes.sh` (`av_scan_fail_if_any`), `lib/verify/workspace.sh` (only if the walk needs it). Verify: `bash
  tests/test-verify-scanners-all-0-8-0.sh && bash tests/test-verify-scan.sh && bash tests/test-verify-exit.sh && bash
  tests/test-verify-review-s2e.sh && bash tests/test-verify-stamp.sh && agent-verify fast`.
- [ ] T9: Tests for `attention` (R6-R9): the workspace mock's `stack-demo.sh` answers from `.demo/attention` (lines,
  exit 0, exit 3, exit 2, an `AV_SECTION` file, a stale section file from an earlier run); the change report's lines,
  level and `### stack-demo` section; 201 section lines cut to 200; `full` prints the lines before the summary and a
  failing call writes no stamp; per repo in a workspace, prefixed; on the web mock (js, py: exit 3) the report is as on
  0.7.0. Files: `tests/test-verify-attention-0-8-0.sh` (new). Verify: it fails until T10.
- [ ] T10: `attention` (design §3). Files: `lib/verify/diff.sh`, `lib/verify/stacks.sh`, `lib/verify/modes.sh`,
  `lib/verify/run.sh` (`finish`), `ADAPTER.md` (verb and environment rows). Verify: `bash
  tests/test-verify-attention-0-8-0.sh && bash tests/test-verify-diff.sh && bash tests/test-verify-workspace.sh && bash
  tests/test-verify-stacks.sh && agent-verify fast`.
- [ ] T11: `release-notes.md` (R24): every behaviour change, the key, the verb, exit 4, the guard's refusals and false
  refusals, and the test files from `git diff --name-only main -- tests/`. Files:
  `docs/specs/core-0-8-0-verify/release-notes.md` (new). Verify: `bash tests/test-clean.sh && agent-verify fast`.
