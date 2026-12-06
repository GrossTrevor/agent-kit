# core-0-7-0-status: tasks

**Order:**
- The keys first (T1, T2): three rows read them. Then the edit hint (RD-4), which only needs its key.
- Then the kit-status rows in the order they share files. `lib/status/view.jq`: T6 → T8 → T10 → T12 → T14.
  `check.sh`: T6 → T8 → T14 → T16. `write.sh`: T6 → T8 → T14. `render.sh`: T8 → T10 → T16. `render.jq` and
  `report.jq`: T10 → T14 → T16. `store.sh`: T6 → T8 → T12. `decisions.sh`: T16 → T18.
- Then kit-info. `bin/kit-info`: T2 → T20 → T22. `ADAPTER.md`: T2 → T4 → T22. `lib/common.sh`: T2 → T4.
  `lib/status/report.sh`: T16 → T20. `AGENTS.md` (help ranges): T10 → T20 → T22.
- Each test task can run as soon as the order allows its writer to start; the test tasks own only new files, so they
  can run side by side.
- No task is "+1 review": none touches a guard, a hook or the installer.

**Every task:**
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of twelve-digit runs,
  and need no git history (R33). They call the core by path (`$CORE/bin/kit-status`), run under `tests/lib.sh`'s
  scratch `HOME`, set `KIT_STATUS_NOW` for dates, and cover both mocks (`tests/mocks/web`, `tests/mocks/workspace`)
  where the row reads a repo.
- Write a deploy command, an env-file name or a hook-skip option in a fixture from pieces, as existing tests do: the
  guards read test authors' command lines too.
- Before committing, run the locked tests the task's files touch, unchanged (R33). `agent-verify fast` takes about 4-5
  minutes: write the next test task while it runs.
- Commit subjects `test(Tn): …` and `feat(Tn): …`, so `kit-status --check` finds them after the branches are gone.

**Tasks:**

- [ ] T1: Tests for the three keys (R1, R2; design §1): defaults as `kit-info get` and `--json` show them; the web
  mock's values; `health` FAILs `adapter` on `REPO_CONFIG_EDIT` not in `REPO_CONFIG`, on `FORECAST_WORKDAYS` values
  `mon-`, `funday`, `,` and empty-after-trim, and on `REPO_DECISIONS_FILE` absolute or with `..`, each in a scratch copy
  of the mock; `kc_workdays` on `mon-fri`, `sun-thu`, `fri-mon`, `mon,tue,thu`, `MON-FRI`.
  Files: `tests/test-kit-info-0-7-0-keys.sh` (new). Verify: it fails until T2.
- [ ] T2: The keys, their validation and health checks, and ADAPTER.md's rows (design §1). Files: `lib/adapter.sh`,
  `lib/common.sh` (`kc_config_edit`, `kc_config_edit_ok`, `kc_relpath_ok`, `kc_workdays`), `bin/kit-info` (the health
  checks), `ADAPTER.md`, `MIGRATION.md` (one "New adapter keys" row per key; the locked `tests/test-migration.sh`
  fails without them), `tests/mocks/web/kit/adapter.conf` (three added lines, design §1). Verify: `bash
  tests/test-kit-info-0-7-0-keys.sh && bash tests/test-migration.sh && agent-verify fast`.
- [ ] T3: Tests for the edit hint (R3): with `REPO_CONFIG_EDIT` set, a slot fix, the /onboard e2e brief, a base-branch
  error and a report warning all name it; unset, each names the first `REPO_CONFIG` entry, as in 0.6.2; set to a file
  not in `REPO_CONFIG`, each names the first entry; ADAPTER.md's "Approved config" holds R4's two sentences. Files:
  `tests/test-config-edit-hint.sh` (new). Verify: it fails
  until T4.
- [ ] T4: Both helpers read `kc_config_edit`; ADAPTER.md's "Approved config" sentence (R3, R4; design §2). Before
  committing, run the locked `tests/test-slot*.sh` and `tests/test-kit-info*.sh`. Files: `lib/common.sh`
  (`kc_config_name`), `lib/slots.sh` (`ks__repo_cfg`), `ADAPTER.md`. Verify: `bash tests/test-config-edit-hint.sh &&
  agent-verify fast`.
- [ ] T5: Tests for the tasks.md column (R5 to R8, R31; design §3): a mapped task ticked only when all its items are;
  `2.1` and `T2.1` the same box; an unknown item is a `--check` MISMATCH; an edited mapping asks for sync; a bad item
  and a `tasks.md` column before goal are refused; the unmatched-ticked note counts by mapping; `agents/planner.md`
  shows the sixth column (R8). R31: 0.6.2's Task index
  parse kept in the test as a function, and at least 2000 generated tables (fixed seed) imported the same by both.
  Files: `tests/test-status-tasksmd-column.sh` (new). Verify: it fails until T6, except R31's rows.
- [ ] T6: The column: `md_header`, sync's parse, the view's matching, `--check`, the planner's paragraph (design §3).
  Files: `lib/status/write.sh`, `lib/status/store.sh` (the shared key normaliser), `lib/status/view.jq`,
  `lib/status/check.sh`, `agents/planner.md`. Verify: `bash tests/test-status-tasksmd-column.sh && agent-verify fast`.
- [ ] T7: Tests for spec shapes (R16, R17): a bugfix spec's next action, `--check` and sync (title, milestones); an
  untracked spec's detail and `--line` (with and without tasks.md, exit 0); `--json` still exits 2; the screen's
  "Specs with no status file:" line unchanged. Files: `tests/test-status-spec-shapes.sh` (new). Verify: it fails
  until T8.
- [ ] T8: `spec_reqs`, and the untracked detail (design §6). Files: `lib/status/store.sh`, `lib/status/view.jq` (if the
  files flag needs it), `lib/status/check.sh`, `lib/status/write.sh`, `lib/status/render.sh`. Verify: `bash
  tests/test-status-spec-shapes.sh && agent-verify fast`.
- [ ] T9: Tests for the evidence qualifier and `--all` (R18, R25, R26): each dash spelling; only in verified, handoff and
  pr-open; plain `READY` adds nothing; the report's risk line; `--all` lists a closed spec and a spec deployed to every
  stage under `Finished:`; without it the screen is unchanged; a pr-open spec "needs reviewers" in the report;
  `kit-status --help` lists `--all` and ends at the header's last line (R34). Files:
  `tests/test-status-ready-qualifier.sh`, `tests/test-status-all.sh` (new). Verify: they fail until T10.
- [ ] T10: The qualifier, `--all` and "needs reviewers" (design §7, §10); `bin/kit-status`'s header gains `--all`, and
  AGENTS.md's `kit-status` range follows. Files: `lib/status/view.jq`, `lib/status/render.jq`, `lib/status/report.jq`,
  `lib/status/render.sh`, `bin/kit-status`, `AGENTS.md`. Verify: `bash tests/test-status-ready-qualifier.sh && bash
  tests/test-status-all.sh && agent-verify fast`.
- [ ] T11: Tests for working days (R19 to R21): with `mon-fri`, the pace over a span holding a weekend, a milestone
  estimate that would land on Saturday, the forecast note; unset, a fixture's numbers equal 0.6.2's (literal values
  in the test); invalid, calendar days. R21: at least 5000 generated (value, start, d) triples, fixed seed, checked
  against a day-by-day count in the test. Files: `tests/test-status-workdays.sh` (new). Verify: it fails until T12.
- [ ] T12: `workdays_between`, the throughput span and the estimate walk (design §8). Files: `lib/status/store.sh`
  (pass the key), `lib/status/view.jq`. Verify: `bash tests/test-status-workdays.sh && agent-verify fast`.
- [ ] T13: Tests for milestones done by phase or stage (R22 to R24): `done when` merged, pr-open, closed and
  `deployed:prod`; dated by the first history entry; a `mark milestone` date wins; corrected back, not done; a closed
  spec that never merged doesn't satisfy `merged`; bad values refused; `--check` asks for sync on an edited column; a
  hand-blocked task makes a milestone at-risk and is named in the detail, screen and report; a task only waiting on a
  decision doesn't. Files: `tests/test-status-milestones-auto.sh` (new). Verify: it fails until T14.
- [ ] T14: `done_when` in sync and check, `auto_done_at` and the at-risk rule in the view, and the text (design §9).
  Files: `lib/status/write.sh`, `lib/status/check.sh`, `lib/status/view.jq`, `lib/status/render.jq`,
  `lib/status/report.jq`. Verify: `bash tests/test-status-milestones-auto.sh && agent-verify fast`.
- [ ] T15: Tests for the repo log (R12 to R15): `REPO_DECISIONS_FILE` moves every reader and writer; the screen line, the
  `--line` segment, the prefix count unchanged; no active spec with an open repo entry (screen, `--line`,
  `--quiet-if-none`); an `[ask:]` repo entry not counted; `--check` on a decided entry with no answer, a deferred one
  with no default, a duplicate id; the report's two sections. Files: `tests/test-status-repo-log.sh` (new). Verify: it
  fails until T16.
- [ ] T16: `dec_repo_rel`, the screen and line, `check_repo_log`, the report (design §5). Before committing, run the
  locked `tests/test-status-*.sh`. Files: `lib/status/decisions.sh`, `lib/status/render.sh`, `lib/status/check.sh`,
  `lib/status/report.sh`, `lib/status/report.jq`. Verify: `bash tests/test-status-repo-log.sh && agent-verify fast`.
- [ ] T17: Tests for blocked tasks (R9 to R11, R32): an answer unblocks a task whose reason names only it (pending, or
  in_progress when started) and prints the line; deferred-with-default and decided-by-hawthorne do too; superseded and
  a repo-log answer don't; R32: at least 1000 generated reasons (other ids, two ids, `repo-D-n`, `D-nx`, no id), fixed
  seed, none unblocked. Hawthorne: init parks a hand-blocked task with kind `hand` and the report gives its reason;
  `questions` lists tasks with no verify and tasks already blocked. Both mocks. Files:
  `tests/test-status-answer-unblocks.sh`, `tests/test-hawthorne-init-blocked.sh` (new). Verify: they fail until T18.
- [ ] T18: The answer's unblock, init's `hand` park, the report's line and `questions`' two sections (design §4). Before
  committing, run the locked `tests/test-status-decision*.sh`, `tests/test-contract*.sh` and `tests/test-hawthorne*.sh`.
  Files: `lib/status/decisions.sh`, `lib/hawthorne/run.sh`, `lib/hawthorne/report.sh`. Verify: `bash
  tests/test-status-answer-unblocks.sh && bash tests/test-hawthorne-init-blocked.sh && agent-verify fast`.
- [ ] T19: Tests for `kit-info bug-report` (R27 to R29; D-1 A): sections present; output from `--output-file` and from
  stdin; a host name, user, home path, repo name, email, IP and an `IDENTIFIER_PATTERNS` match each replaced; a bad
  `IDENTIFIER_PATTERNS` writes nothing (exit 2); `--cmd` holding a command that would write a marker file is never run;
  mode 600; `.agent/` excluded; in a linked worktree, written at the worktree's top; outside git, exit 2; the closing
  line; `report_scrub`'s output unchanged on the locked report fixtures; `kit-info --help` lists it (R34). Files: `tests/test-kit-info-bug-report.sh` (new). Verify: it fails until T20.
- [ ] T20: `redact_scrub` moved to `lib/redact.sh`, `report_scrub` calling it, `cmd_bug_report`, kit-info's header and
  AGENTS.md's range (design §11). Before committing, run the locked `tests/test-status-report*.sh`. Files:
  `lib/redact.sh`, `lib/status/report.sh`, `bin/kit-info`, `AGENTS.md`. Verify: `bash tests/test-kit-info-bug-report.sh
  && agent-verify fast`.
- [ ] T21: Tests for `kit-info notify-test` (R30): a notifier that exits 0, 3, sleeps past the timeout (set short for
  the test through the same variable the heartbeat tests use), isn't found, isn't executable, and none set; the line
  it received is exactly the pinned shape; exit codes; `kit-info --help` lists it and ends at the header's last line
  (R34). Files: `tests/test-kit-info-notify-test.sh` (new). Verify: it
  fails until T22.
- [ ] T22: `lib/notify.sh`, `hw_notifier`, `hw_heartbeat` and `health_notifier` calling it, `notify-test`, kit-info's
  header and AGENTS.md's range, ADAPTER.md's Notifier sentence (design §12). Before committing, run the locked
  `tests/test-hawthorne*.sh`, `tests/test-contract.sh` and `tests/test-kit-info*.sh`. Files: `lib/notify.sh` (new),
  `lib/hawthorne/session.sh`, `bin/kit-info`, `AGENTS.md`, `ADAPTER.md`. Verify: `bash tests/test-kit-info-notify-test.sh
  && agent-verify fast`.
- [ ] T23: The skills say what changed: `skills/status` (`--all`, the repo line, the qualifier, done-when milestones,
  working days), `skills/hawthorne` (the `hand` park kind, the new `questions` sections), `skills/decide` (an answer can
  unblock a task). Files: `skills/status/SKILL.md`, `skills/hawthorne/SKILL.md`, `skills/decide/SKILL.md`. Verify:
  `agent-verify fast`.

- [ ] T24: Release notes for REL-0.7.0: `docs/specs/core-0-7-0-status/release-notes.md` names every behaviour change
  (the six of D-3 A among them) and each new key with its default (added at planning; campaign.md, Scope limits).
  Files: `docs/specs/core-0-7-0-status/release-notes.md` (new). Verify: `bash tests/test-clean.sh`.

The review and `agent-verify full` are the stage's, after T24. REL-0.7.0 (VERSION, CHANGELOG, MIGRATION, release-check,
tarball) is its own spec.
