# core-0-7-0-status: plan

v0.7.0's kit-status rows (C-26, C-35 to C-38, C-45 to C-47) and RD-4, RD-6 and RD-7.2, for Moab campaign core-0-7-0's
stage S1. Inputs: requirements.md (R1-R34, milestone M1), design.md (§1-§12), tasks.md (T1-T23, with the MIGRATION.md
fix of `68d539a`), decisions.md (D-1 A, D-2 A, decided), campaign.md (S1's exit criteria, Scope limits). The code was read on
`spec/core-0-7-0` at `68d539a` (main at `e44402b` plus the campaign).

## Open questions

None. D-3 (R33 against R9-R11, R17, R23 and R26) was answered A by the user on 2026-12-06, before filing: the six rows
win, R33 now names them as exceptions, and T24's notes call them behaviour changes. Brief:
`docs/proposals/core-0-7-0-status-plan-D-3.md`, filed and answered by the lead's script.

## Needs attention

1. **S1 runs whole, on a 10-hour budget (campaign D-5 B, the user, 2026-12-06).** The planner's estimate was 9 to 10 h
   for the 13 tasks (8 L, 3 M, 2 S; 40 points): at this repo's Hawthorne pace (the run files in `.agent/hawthorne/`:
   an L task about 38 minutes, an M about 29, an S about 25, each with its test-writer, implementer, merge and
   `agent-verify fast`) the tasks take about 7.4 h, and the finish (`agent-verify full`, the review with the Codex
   second opinion, one fix round, evidence) 1 to 3 h. A guess from other specs' runs, not this one. The user chose to
   keep S1 whole and raise the campaign's hours a night to 10 rather than split it. The Task index lists T2-T16 first,
   so if the run still ends on its budget, T18-T24 are left unstarted, not half-done, and the check-in moves them to
   an S1b.
2. **T24 was added by this plan. It isn't in tasks.md.** campaign.md's Scope limits put each spec's CHANGELOG lines in
   its own `release-notes.md`, and S1's exit criterion 6 needs that file. T24 owns only
   `docs/specs/core-0-7-0-status/release-notes.md`. tasks.md has no box for it; the lead adds `- [ ] T24: …` there
   when it imports, or leaves T24 out of the box count.
3. **Test ids are folded into the implementer ids, as every spec here has done.** The user gave the same answer each
   time: core-install D-2, core-verify D-2, capability-slots D-2, core-config-trust D-1 A, and core-0-6-1's and
   core-0-6-2's plans. A test-only task merged on its own makes `agent-verify fast` red on the stage branch
   (`tests/run.sh` runs every `tests/test-*.sh`), and Hawthorne runs it after every merge. So T1 is T2's test-writer step,
   T3 is T4's, and so on to T21 in T22. The test-writer commits `test(Tn)` with only the new test files. The implementer
   then commits `feat(Tn)`, where `Tn` is the even id, as `kit-status --check` expects. The Task index has 13 rows, not
   24. The ids, their order and the shared-file chains are tasks.md's.
   - kit-status 0.6.2 matches tasks.md's boxes by id, so ticked odd boxes (T1, T3, …) show in the "ticked box matches no
     plan task" note. This plan doesn't use T6's new `tasks.md` column: the installed 0.6.2 `sync` would read a sixth
     column into the goal.
4. **The spec's web-mock values would fail locked tests, so T2 uses others.** R1 asks for a web-mock value for each of
   the three keys. tasks.md says "two added lines", and design §1 gives `REPO_CONFIG_EDIT=.agent/kit.local.env` and
   `FORECAST_WORKDAYS=mon-fri`. The web mock's `REPO_CONFIG` entries are `.kit/mock.conf` and `.agent/mock.local.conf`
   (`tests/mocks/web/kit/adapter.conf:7-8`). `.agent/kit.local.env` is the adapter's default entry, not one of the
   mock's. So with design's value, `kit-info health` FAILs `adapter` on the web mock, which breaks
   `tests/test-contract.sh:80` ("health passes on a clean base") and `tests/test-kit-health-precommit.sh:987` (health
   equals a pinned copy). With `.agent/mock.local.conf`, every hint on the web mock moves off `.kit/mock.conf`, which
   `tests/test-status-report-adjacent-ids.sh:112`, `tests/test-hawthorne-report-redaction.sh:148`,
   `tests/test-slots-kit-info.sh:211,226` and `tests/test-slots-e2e.sh:231-248` pin. One choice keeps R1, R2 and R33:
   T2 adds three lines, `REPO_CONFIG_EDIT=.kit/mock.conf` (valid, and the same file the default names),
   `REPO_DECISIONS_FILE=docs/specs/decisions.md` (the mock's `SPECS_DIR` plus `decisions.md`, so the same path as the
   default; the locked `tests/test-status-decision-unblocked.sh:223,230` reads the log there), and
   `FORECAST_WORKDAYS=mon-fri` (no locked test reads a forecast note or estimate, except Moab's own view). The
   non-default cases run in scratch copies, as design §1 already does for invalid values. Campaign "May decide" covers
   fixtures, and the mock only gains lines.
5. **Health prints nothing new for a valid or unset key.** `tests/test-kit-health-precommit.sh:973-987` compares
   health's whole output, on both mocks, with a pinned older `kit-info`, dropping only tool, disk and notifier lines.
   So T2's three checks print a `FAIL adapter` line on an invalid value and nothing otherwise, with no PASS line.
6. **Spec fix `68d539a`: T2 also owns MIGRATION.md.** It adds one "New adapter keys" row per key, default
   `(none; <note>)`, with a layer and what a kit does. The locked `tests/test-migration.sh` (R52, `:162-179`) fails
   `tests/run.sh` without them. T2's verify runs it by name.
7. **Eight tasks are L** (about 220-330 lines each, mostly tests: three of them are property tests with thousands of
   generated cases). Each covers one design section. Every split would be a serial task on the same files, so it
   wouldn't run any sooner.
8. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`npx playwright test`), which is for UI
   journeys and HTTP endpoints. This spec changes command-line tools only. Every new test drives `$CORE/bin/*`
   end to end on scratch repos under `tests/lib.sh`'s `HOME`, on both mocks, as core-0-6-1 and core-0-6-2 did.
9. **No row needs the +1 review.** None touches a guard, a hook or the installer (tasks.md; requirements.md, "Must not
   change"). `lib/hawthorne/session.sh` (T22) is the supervisor's notifier call, not a guard. If a task finds it must
   touch `hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh` or `lib/hawthorne/policy.sh`, it stops and parks.
10. **Two `agent-verify` runs in one checkout overwrite each other's logs** (CLAUDE.local.md). Worktrees are fine.
    Read an empty step log as that collision, not as a test failure.

## Settled by the spec, the code, a decision or a precedent (noted so nobody asks again)

- *No task needs a build.* Each verify line is the task's own new tests plus `agent-verify fast`. The lead runs
  `agent-verify full` on the stage branch after the last merge, in the background while the reviewer reads.
- *A live run isn't changed by this branch.* The `hawthorne`, `kit-status` and `kit-info` running tonight come from the
  installed core. The new behaviour takes effect only after REL-0.7.0 syncs.
- *`kc_config_name` keeps its name and its call sites* (T4). Only its body changes. `bin/kit-info:627`,
  `lib/kit-common.sh:51`, `lib/hawthorne/run.sh:204`, `lib/hawthorne/report.sh:351` and `lib/status/report.sh:45`
  call it, and `lib/kit-common.sh` is a guard file nobody here may touch.
- *`--json` keeps refusing an untracked spec* (R17). Hawthorne and Moab read that refusal as "not tracked"
  (`hw_kit "$slug" --json`).
- *The `--help` ranges.* T10 changes `bin/kit-status`'s header, and T20 and T22 change `bin/kit-info`'s. AGENTS.md's
  `sed -n` ranges follow in the same task (R34). That is why AGENTS.md is chained T10 → T20 → T22.
- *AGENTS.md:28 still says a new key gets "a case in `tests/test-kit-info.sh`".* That file is locked (repo D-4). R1's
  new test file is the rule here. Rewording AGENTS.md:28 is out of scope.

## How the plan is built

- **One package.** `agent-verify paths` shows one root with no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 on `bin/*`, `lib/*.sh`, `lib/*/*.sh`, `hooks/*.sh`, `tests/*.sh`,
  `tools/*.sh` and the mocks' scripts. It takes about 4 to 5 minutes. Write the next id's tests while it runs.
- **Verify lines.** Each `- verify:` sits right under its `### Tn` heading, as one backticked command
  (`hw_plan_verifies`, `lib/hawthorne/run.sh:305`).
- **Tests first, inside each id.** The test-writer writes only the files under *tests* (all new) and commits
  `test(Tn): …`. The implementer writes only the files under *code* and commits `feat(Tn): …`. A wrong test goes back
  to the test-writer as a new file. Once committed, a test is locked, and nobody uses `git reset` to edit it.
- **Order.** The Task index lists T2-T16 first, then T18-T24, each in DAG order (campaign D-5 B keeps them in one night). The shared-file chains are
  tasks.md's:
  - `lib/status/view.jq`: T6 → T8 → T10 → T12 → T14.
  - `check.sh`: T6 → T8 → T14 → T16. `write.sh`: T6 → T8 → T14.
  - `render.sh`: T8 → T10 → T16. `render.jq` and `report.jq`: T10 → T14 → T16.
  - `store.sh`: T6 → T8 → T12. `decisions.sh`: T16 → T18. `lib/status/report.sh`: T16 → T20.
  - `bin/kit-info`: T2 → T20 → T22. `ADAPTER.md`: T2 → T4 → T22. `lib/common.sh`: T2 → T4.
  - `AGENTS.md`: T10 → T20 → T22.

  T12 and T16 also read T2's helpers (`kc_workdays`, `kc_relpath_ok`). T23 describes what T10-T18 built.
- **Parallel waves**, with owned files disjoint within each wave (a Hawthorne run takes them one at a time):
  - wave 1: T2, T6;
  - wave 2: T4, T8;
  - wave 3: T10;
  - wave 4: T12;
  - wave 5: T14;
  - wave 6: T16;
  - wave 7: T18, T20;
  - wave 8: T22, T23;
  - wave 9: T24.
- **Frozen here:** every existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh`, `tests/install-fixtures.sh`, the
  existing fixtures, and both mocks' existing lines (T2 only adds three); the guards and hooks (`hooks/`,
  `lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/policy.sh`); the installer and enable (`tools/`,
  `lib/install/`); agent-verify (`bin/agent-verify`, `lib/verify/`, `lib/stacks/`); Moab (`lib/moab/`); the status
  file's `schema` (stays 1); CHANGELOG.md, VERSION and README.md (REL-0.7.0's). A task that needs a file it doesn't own
  stops and reports it.
- **Rules for every task** (tasks.md "Every task", AGENTS.md Traps):
  - A new test file is mode 100755 (`git ls-files -s`), `shellcheck -x -S style` clean from the repo root (0.11:
    SC2329, and SC2154 after `printf -v`), holds no run of twelve digits, and needs no git history (R33).
  - Tests source `tests/lib.sh`, call the core by path (`$CORE/bin/kit-status`, `$CORE/bin/kit-info`,
    `$CORE/bin/hawthorne`), run under its scratch `HOME`, set `KIT_STATUS_NOW` for dates, and cover both mocks
    (`tests/mocks/web`, `tests/mocks/workspace`) wherever the row reads a repo. Non-default adapter values go in a
    scratch copy of a mock, never in the mock.
  - A deploy command, an env-file name or a hook-skip option in a fixture is built from pieces, as existing tests do.
    Write text that names one with the file tools, or pass it with `--file`.
  - Capture first, then grep (`pipefail`). Never `while … done < <(cmd)` where an empty result would read as "fine".
    List files with `find … -print0`.
  - One git command per Bash call. Commit named paths only. Synthetic data only.
  - Property tests use a fixed seed and print it, and keep each file under about 60 s.
  - Before committing, run the locked tests the task lists, unchanged. `agent-verify fast` then runs them all.

## Tasks

### T2: The three adapter keys, their checks and docs (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-0-7-0-keys.sh && bash tests/test-migration.sh && agent-verify fast`
- goal: `REPO_CONFIG_EDIT`, `REPO_DECISIONS_FILE` and `FORECAST_WORKDAYS` exist with 0.6.2's behaviour as default,
  one validator each, and `kit-info health` FAILs an invalid value
- requirements: R1, R2, R19 (the parse), R33
- size: L (test about 150, code about 80, docs about 20, mock 3 lines)
- milestones: M1
- owns:
  - tests (test-writer, T1): `tests/test-kit-info-0-7-0-keys.sh` (new). Covers the defaults as `kit-info get` and
    `--json` show them, and the web mock's three values (Needs attention 4). Health FAILs `adapter`, naming the key, on
    a `REPO_CONFIG_EDIT` that isn't a `REPO_CONFIG` entry, on `FORECAST_WORKDAYS` values `mon-`, `funday`, `,` and
    empty after trimming, and on a `REPO_DECISIONS_FILE` that is absolute or holds `..`. Each runs in a scratch copy of
    a mock. Health prints no line for these keys when they're valid or unset. `kc_workdays` handles `mon-fri`, `sun-thu`,
    `fri-mon`, `mon,tue,thu` and `MON-FRI` (seven booleans, index 0 = Sunday), and the empty value (all true).
  - code (implementer, T2):
    - `lib/adapter.sh`: the three `KA_KEYS` rows (design §1).
    - `lib/common.sh`: `kc_config_edit`, `kc_config_edit_ok`, `kc_relpath_ok` and `kc_workdays`.
    - `bin/kit-info`: the three `adapter` checks in `cmd_health`. They FAIL on an invalid value and print nothing
      otherwise.
    - `ADAPTER.md`: the rows under "Layout and names", and a new two-row "Status" table for `FORECAST_WORKDAYS`.
    - `MIGRATION.md`: one "New adapter keys" row per key.
    - `tests/mocks/web/kit/adapter.conf`: three added lines.
- locked tests to run before committing: `tests/test-migration.sh`, `tests/test-kit-info*.sh`, `tests/test-contract.sh`,
  `tests/test-contract-fold.sh`, `tests/test-kit-health-precommit.sh`, `tests/test-slots*.sh`,
  `tests/test-enable-personal*.sh`, `tests/test-config-trusted*.sh`
- deps: none
- risk: medium. Health runs in every kit, the web mock feeds about half the suite, and a locked test compares health
  with a pinned copy.

### T4: Both edit hints read one function (tasks.md T3 + T4)
- verify: `bash tests/test-config-edit-hint.sh && agent-verify fast`
- goal: every "edit this file" hint names `REPO_CONFIG_EDIT` when it is set and valid, else the first `REPO_CONFIG`
  entry; ADAPTER.md's "Approved config" says so
- requirements: R3, R4
- size: M (test about 110, code about 15, docs about 5)
- milestones: M1
- owns:
  - tests (test-writer, T3): `tests/test-config-edit-hint.sh` (new). With `REPO_CONFIG_EDIT` set to the second entry
    (in a scratch copy), these each name it: a slot fix (`kit-info slots`), the /onboard e2e brief
    (`kit-info slots brief e2e`), a base-branch error (health) and a report warning (a bad `IDENTIFIER_PATTERNS` under
    `kit-status --report`). Unset, each names the first entry, as in 0.6.2. Set to a file not in `REPO_CONFIG`, each
    names the first entry. ADAPTER.md's "Approved config" holds R4's two sentences. Both mocks.
  - code (implementer, T4): `lib/common.sh` (`kc_config_name`'s body calls `kc_config_edit`, keeping its name);
    `lib/slots.sh` (`ks__repo_cfg`, `:117-121`: `ka_val` and an in-process compare, no subshell, since it runs on every
    slot read); `ADAPTER.md` ("Approved config", `:353`, R4's sentences after its first paragraph).
- locked tests to run before committing: `tests/test-slot*.sh`, `tests/test-slots*.sh`, `tests/test-kit-info*.sh`,
  `tests/test-status-report-adjacent-ids.sh`, `tests/test-hawthorne-report-redaction.sh`,
  `tests/test-base-branch-fallbacks.sh`, `tests/test-kit-health-precommit.sh`
- deps: T2 (`lib/common.sh`, `ADAPTER.md`, `kc_config_edit`)
- risk: medium. Every hint on both mocks flows through it, and six locked files pin the first entry.

### T6: The tasks.md column in the Task index (tasks.md T5 + T6)
- verify: `bash tests/test-status-tasksmd-column.sh && agent-verify fast`
- goal: a plan task can name the tasks.md items it covers, and kit-status ticks, checks and syncs by that mapping
- requirements: R5, R6, R7, R8, R31
- size: L (test about 230 with the 0.6.2 parse kept as a function and the generator; code about 70; planner about 12)
- milestones: M1
- owns:
  - tests (test-writer, T5): `tests/test-status-tasksmd-column.sh` (new). A mapped task is ticked only when all its
    items are. `2.1` and `T2.1` name the same box. An unknown item is a `--check` MISMATCH naming the task and the item.
    An edited mapping asks for `kit-status sync`. A bad item, and a `tasks.md` column before `goal`, are refused with
    the task or the header named. The unmatched-ticked note counts by mapping. `agents/planner.md` describes the sixth
    column (R8). R31: 0.6.2's Task index parse kept in the test as a function, and at least 2000 generated tables
    (fixed seed; ids, sizes, deps, milestones, goals holding `|`, backticks and odd spacing) imported the same by both.
    R31's cases pass before T6; the rest fail until it.
  - code (implementer, T6): `lib/status/write.sh` (`md_header`, and `sync_slug`'s parse, `:54-63`);
    `lib/status/store.sh` (the shared key normaliser, factored out of `boxes_json`, `:188-193`); `lib/status/view.jq`
    (the box match, `:166-177`, `unmatched_ticked`, `missing_boxes`); `lib/status/check.sh` (`check_tasks` and
    `check_sources`); `agents/planner.md` (one paragraph and an example, near `:40`).
- locked tests to run before committing: `tests/test-status-*.sh`, `tests/test-kit-info-status-people.sh`,
  `tests/test-hawthorne-plan-verifies.sh`, `tests/test-pipeline*.sh`, `tests/test-install.sh`,
  `tests/test-install-place.sh`, `tests/test-install-check.sh`, `tests/test-slot-templates.sh`
- deps: none
- risk: medium. `sync` is the import every spec goes through. R31's property test pins the old parse.

### T8: bugfix.md as requirements, and an untracked spec's detail (tasks.md T7 + T8)
- verify: `bash tests/test-status-spec-shapes.sh && agent-verify fast`
- goal: a bugfix spec moves past "finish writing the spec", and `kit-status <slug>` for an untracked spec shows its
  boxes and the next step
- requirements: R16, R17
- size: M (test about 130, code about 45)
- milestones: M1
- owns:
  - tests (test-writer, T7): `tests/test-status-spec-shapes.sh` (new). A bugfix spec's next action, `--check` (the
    requirements mismatch names both files), and `sync` (title and `## Milestones` from bugfix.md). An untracked spec's
    detail and `--line`, with and without tasks.md, exit 0. `--json` still exits 2. The screen's
    `Specs with no status file:` line is unchanged. Both mocks.
  - code (implementer, T8): `lib/status/store.sh` (`spec_reqs`, and `files.requirements` in `view_json`, `:170-172`);
    `lib/status/check.sh` (`check_phase`, `:119-168`); `lib/status/write.sh` (`sync_slug`'s title and milestones read
    `spec_reqs`); `lib/status/render.sh` (`cmd_detail`, `:8-28`); `lib/status/view.jq` (only if the files flag needs
    it).
- locked tests to run before committing: `tests/test-status-*.sh`, `tests/test-config-trusted.sh` (the screen line),
  `tests/test-hawthorne-specs-untracked.sh`, `tests/test-pipeline-specs-untracked.sh`, `tests/test-hawthorne-report*.sh`
- deps: T6 (`view.jq`, `check.sh`, `write.sh`, `store.sh`)
- risk: low to medium. The detail's exit code changes (D-3), and `--json` must keep refusing.

### T10: The READY qualifier, `--all`, and "needs reviewers" (tasks.md T9 + T10)
- verify: `bash tests/test-status-ready-qualifier.sh && bash tests/test-status-all.sh && agent-verify fast`
- goal: a verified spec's caveat shows on its line, screen and report; finished specs can be listed; a pr-open spec
  asks for reviewers in the report
- requirements: R18, R25, R26, R34 (kit-status)
- size: L (tests about 170 in two files, code about 45, header and AGENTS.md 2 lines)
- milestones: M1
- owns:
  - tests (test-writer, T9): `tests/test-status-ready-qualifier.sh` (new). Each dash spelling (`—`, `–`, `-`, `--`),
    only in verified, handoff and pr-open, a plain `READY` adds nothing, and the report's risk line.
    `tests/test-status-all.sh` (new): `--all` lists a closed spec and a spec deployed to every stage under
    `Finished:`. Without `--all` the screen is unchanged. A pr-open spec "needs reviewers" in the report.
    `kit-status --help` lists `--all` and ends at the header's last line (R34).
  - code (implementer, T10): `lib/status/view.jq` (`ready_qualifier`); `lib/status/render.jq` (`line`, `block`);
    `lib/status/report.jq` (`$risks`, `$help`); `lib/status/render.sh` (`cmd_screen`'s `all`); `bin/kit-status` (the
    `--all` dispatch and its header line); `AGENTS.md` (`kit-status`'s `sed -n` range only).
- locked tests to run before committing: `tests/test-status-*.sh`, `tests/test-kit-info-status-people.sh`,
  `tests/test-hawthorne-report*.sh`, `tests/test-steps-report.sh`
- deps: T8 (`view.jq`, `render.sh`)
- risk: low. The changes add text. The help range is the one thing to keep exact.

### T12: Working-day forecasts (tasks.md T11 + T12)
- verify: `bash tests/test-status-workdays.sh && agent-verify fast`
- goal: with `FORECAST_WORKDAYS` set, the pace and the milestone estimates count only working days, and an estimate
  lands on one
- requirements: R19, R20, R21
- size: L (test about 170 with the 5000-triple property, code about 60 jq)
- milestones: M1
- owns:
  - tests (test-writer, T11): `tests/test-status-workdays.sh` (new). With `mon-fri`: the pace over a span holding a
    weekend, a milestone estimate that would land on Saturday, and the note `working days (mon-fri)`. Unset (the
    workspace mock, or a scratch web copy without the line): a fixture's numbers equal 0.6.2's, as literal values in
    the test. Invalid: calendar days. R21: at least 5000 generated (value, start, d) triples (fixed seed), checked
    against a day-by-day count in the test.
  - code (implementer, T12): `lib/status/store.sh` (`view_json` passes `--argjson workdays` and the raw value);
    `lib/status/view.jq` (`workdays_between`, `throughput`'s span and note, `milestone_view`'s walk).
- locked tests to run before committing: `tests/test-status-*.sh`, `tests/test-hawthorne-report*.sh` (milestone
  forecast lines), `tests/test-moab.sh` (slow)
- deps: T2 (`kc_workdays`), T8 (`store.sh`), T10 (`view.jq`)
- risk: medium. It's date arithmetic in jq. The property test and the literal 0.6.2 numbers guard it.

### T14: Milestones done by phase or stage, and at risk on hand-blocked work (tasks.md T13 + T14)
- verify: `bash tests/test-status-milestones-auto.sh && agent-verify fast`
- goal: a milestone with `done when` is done when its phase or stage is reached, and a hand-blocked task puts a
  targeted milestone at risk
- requirements: R22, R23, R24
- size: L (test about 200, code about 80)
- milestones: M1
- owns:
  - tests (test-writer, T13): `tests/test-status-milestones-auto.sh` (new). `done when` covers merged, pr-open, closed
    and `deployed:prod`, each dated by the first history entry. A `mark milestone` date wins. A spec corrected back
    isn't done. A spec closed without ever merging doesn't satisfy `merged`. Bad values are refused, naming the
    milestone. `--check` asks for sync on an edited column. A hand-blocked task makes a milestone at-risk and is named in
    the detail, screen and report. A task only waiting on a decision doesn't.
  - code (implementer, T14): `lib/status/write.sh` (`done_when` in `sync_slug`'s milestone parse);
    `lib/status/check.sh` (`check_sources` compares `[id, target, done_when]`); `lib/status/view.jq` (`auto_done_at`,
    `done_by`, `hand_blocked`, the state order); `lib/status/render.jq` (`ms_status`, the detail's
    `done … (by phase …)`); `lib/status/report.jq` (the risk line).
- locked tests to run before committing: `tests/test-status-*.sh`, `tests/test-hawthorne-report*.sh`,
  `tests/test-moab.sh` (slow)
- deps: T8 (`check.sh`, `write.sh`), T10 (`render.jq`, `report.jq`), T12 (`view.jq`)
- risk: medium. R23 changes a milestone's state for existing specs with no new input (D-3).

### T16: The repo decision log on every surface (tasks.md T15 + T16)
- verify: `bash tests/test-status-repo-log.sh && agent-verify fast`
- goal: one repo-log path (`REPO_DECISIONS_FILE` or the default) for every reader and writer, shown on the screen,
  `--line`, `--check` and the report
- requirements: R12, R13, R14, R15
- size: L (test about 180, code about 85)
- milestones: M1
- owns:
  - tests (test-writer, T15): `tests/test-status-repo-log.sh` (new). `REPO_DECISIONS_FILE` (a scratch copy) moves
    every reader and writer: `decision add|answer|list|show`, `list --all`, `hawthorne questions`. Also covers the
    screen line, the `--line` segment, and the prefix count unchanged. With no active spec and an open repo entry,
    the screen, `--line` and `--line --quiet-if-none` all show the repo line. An `[ask:]` repo entry isn't counted.
    `--check` catches a decided entry with no answer, a deferred one with no default, and a duplicate id, under `repo`.
    The report gets its two sections. Both mocks.
  - code (implementer, T16): `lib/status/decisions.sh` (`dec_repo_rel`, `dec_rel repo`); `lib/status/render.sh`
    (`cmd_screen`, `cmd_repo_line`, keeping the pinned prefix); `lib/status/check.sh` (`check_repo_log`, `cmd_check`'s
    whole-repo branch); `lib/status/report.sh` (`cmd_report` passes `$repo`); `lib/status/report.jq` ("Done" and
    "Decisions or help needed").
- locked tests to run before committing: `tests/test-status-*.sh`, `tests/test-kit-info-status-people.sh`,
  `tests/test-slot-brief*.sh`, `tests/test-config-trusted.sh`, `tests/test-hawthorne-report*.sh`
- deps: T2 (`kc_relpath_ok`), T10 (`render.sh`), T14 (`check.sh`, `report.jq`)
- risk: medium. The session-start line runs in every session. `tests/test-status-decide-floor-0-6-2.sh:288-292` and
  `tests/test-status-people-review-s5-r1.sh` pin its prefix.

### T18: An answer unblocks its task; Hawthorne parks hand-blocked tasks (tasks.md T17 + T18)
- verify: `bash tests/test-status-answer-unblocks.sh && bash tests/test-hawthorne-init-blocked.sh && agent-verify fast`
- goal: answering the one decision a task's reason names unblocks it; a run never starts a hand-blocked task; `questions`
  lists tasks with no verify and tasks already blocked
- requirements: R9, R10, R11, R32
- size: L (tests about 220 in two files with the 1000-reason property, code about 70)
- milestones: M1
- owns:
  - tests (test-writer, T17): `tests/test-status-answer-unblocks.sh` (new). An answer unblocks a task whose reason
    names only that decision (pending, or in_progress when it had started) and prints the line. Deferred-with-default
    and decided-by-hawthorne do too. Superseded and a repo-log answer don't. R32: at least 1000 generated reasons
    (other ids, two ids, `repo-D-n`, `D-nx`, no id; fixed seed), none unblocked. It also runs the look-behind pattern on
    the suite's jq and fails loudly if it can't. `tests/test-hawthorne-init-blocked.sh` (new): init parks a
    hand-blocked task with kind `hand`, and the report gives its reason. `questions` lists tasks with no verify and
    tasks already blocked or waiting. Both mocks.
  - code (implementer, T18): `lib/status/decisions.sh` (`cmd_dec_answer`'s unblock, and "Marked blocked by hand"
    listing only what's still blocked); `lib/hawthorne/run.sh` (init's `scoped` filter, `:404-422`, and
    `cmd_questions`, `:279-303`); `lib/hawthorne/report.sh` (the `hand` case in "Parked because", `:27`).
- locked tests to run before committing: `tests/test-status-decision*.sh`, `tests/test-contract*.sh`,
  `tests/test-hawthorne*.sh`, `tests/test-moab.sh` (slow)
- deps: T16 (`decisions.sh`)
- risk: medium. An answer changes task state from free text. The exact-id match, the history entry and R32's
  property test limit it. Init's park kinds aren't a guard input.

### T20: `kit-info bug-report` and the shared scrubber (tasks.md T19 + T20)
- verify: `bash tests/test-kit-info-bug-report.sh && agent-verify fast`
- goal: a scrubbed bug report under `.agent/bug-reports/`, built from text and output the user gives it, never by running
  the command (D-1 A)
- requirements: R27, R28, R29, R34 (kit-info)
- size: L (test about 200, code about 130)
- milestones: M1
- owns:
  - tests (test-writer, T19): `tests/test-kit-info-bug-report.sh` (new). Covers:
    - the sections, with the output read from `--output-file` and from stdin;
    - a host name, user, home path, repo name, email, IP and an `IDENTIFIER_PATTERNS` match each replaced, with
      `hostname` stubbed on PATH;
    - a bad `IDENTIFIER_PATTERNS` writes nothing and exits 2;
    - a `--cmd` holding a command that would write a marker file is never run;
    - mode 600, `.agent/` excluded, written at a linked worktree's own top, exit 2 outside git, and the closing line;
    - `report_scrub`'s output unchanged on the locked report fixtures;
    - `kit-info --help` lists it and ends at the header's last line (R34).
  - code (implementer, T20): `lib/redact.sh` (`redact_scrub`, added beside `redact_ids`); `lib/status/report.sh`
    (`report_scrub` calls it, with byte-identical output); `bin/kit-info` (`cmd_bug_report`, its dispatch, and its
    header line); `AGENTS.md` (`kit-info`'s `sed -n` range only).
- locked tests to run before committing: `tests/test-status-report*.sh`, `tests/test-redaction-*.sh`,
  `tests/test-hawthorne-report-redaction.sh`, `tests/test-status-ask-tag.sh`, `tests/test-status-answer-label.sh`,
  `tests/test-kit-info*.sh`, `tests/test-contract.sh`
- deps: T2 (`bin/kit-info`), T10 (`AGENTS.md`), T16 (`lib/status/report.sh`)
- risk: medium. It handles the user's machine names and paths, and it moves the report scrubber that both reports use.

### T22: `kit-info notify-test` and one notifier lookup (tasks.md T21 + T22)
- verify: `bash tests/test-kit-info-notify-test.sh && agent-verify fast`
- goal: one lookup and send for the notifier, shared by the heartbeat, health and a new `notify-test` that sends the
  pinned heartbeat line
- requirements: R30, R34 (kit-info)
- size: M (test about 120, code about 70, docs 2 lines)
- milestones: M1
- owns:
  - tests (test-writer, T21): `tests/test-kit-info-notify-test.sh` (new). It covers notifiers that exit 0, exit 3,
    sleep past the timeout (set short with `HW_NOTIFY_SECS`, as the heartbeat tests do), aren't found, or aren't
    executable, and the case with none set. The line the notifier received is exactly the pinned shape, and each case
    has its exit code. `kit-info --help` lists it and ends at the header's last line (R34).
  - code (implementer, T22): `lib/notify.sh` (new: `kn_resolve`, `kn_send`); `lib/hawthorne/session.sh` (`hw_notifier`
    and `hw_heartbeat`, `:19-54`, call it, keeping their variables and notes); `bin/kit-info` (`health_notifier`,
    `:518`, uses `kn_resolve` with its own messages; `notify-test`, its dispatch and header line); `AGENTS.md`
    (`kit-info`'s range only); `ADAPTER.md` (one sentence under "Notifier", `:408`).
- locked tests to run before committing: `tests/test-hawthorne*.sh` (heartbeat-contract, heartbeat-notes,
  notifier-hang-0-6-2 among them), `tests/test-contract.sh`, `tests/test-kit-info*.sh`,
  `tests/test-kit-health-precommit.sh`
- deps: T4 (`ADAPTER.md`), T20 (`bin/kit-info`, `AGENTS.md`)
- risk: medium. The heartbeat is a pinned contract (0.6.2), and `lib/notify.sh` is a new file under shellcheck.

### T23: The skills say what changed
- verify: `agent-verify fast`
- goal: the status, hawthorne and decide skills describe `--all`, the repo line, the qualifier, done-when milestones,
  working days, the `hand` park kind, the new `questions` sections and an answer's unblock
- requirements: R9, R10, R11, R13, R18, R20, R22, R25 (docs)
- size: S (about 40 lines)
- milestones: M1
- owns (docs only; no test-writer, the reviewer checks it): `skills/status/SKILL.md`, `skills/hawthorne/SKILL.md`,
  `skills/decide/SKILL.md`. Only `{{KEY}}`s that `lib/adapter.sh` knows, since an unknown one is an error.
- locked tests to run before committing: `tests/test-pipeline*.sh`, `tests/test-install*.sh`,
  `tests/test-slot-templates.sh`, `tests/test-hawthorne-preflight-stamp.sh`, `tests/test-hawthorne-review-r1.sh`,
  `tests/test-hawthorne-ship-base-sha.sh`, `tests/test-hawthorne-fold-report.sh`, `tests/test-hawthorne-specs-untracked.sh`
- deps: T10, T12, T14, T16, T18 (what the skills describe)
- risk: low. The skills render into every kit, and the render tests pin their shape.

### T24: Release notes (added by this plan; not in tasks.md)
- verify: `agent-verify fast`
- goal: the CHANGELOG lines REL-0.7.0 copies in: every behaviour change and each new key, from the merged `feat(Tn)`
  commits
- requirements: campaign.md Scope limits and S1 exit criterion 6; R1 (keys named); D-1 A; D-3
- size: S (about 50 lines)
- milestones: M1
- owns (docs only; no test-writer, the reviewer checks it): `docs/specs/core-0-7-0-status/release-notes.md` (new), in
  core-0-6-2's shape. It names:
  - the three keys with their defaults and MIGRATION rows;
  - the new commands `kit-status --all`, `kit-info bug-report` (and that it never runs `--cmd`) and
    `kit-info notify-test`;
  - the new optional columns (`tasks.md` in the Task index, `done when` in Milestones) and bugfix.md read as
    requirements;
  - D-3's six behaviour changes with no new input (R9-R11, R17, R23, R26);
  - the new test files.

  No `## Unreleased` heading anywhere (R54, `tests/test-release-files.sh`).
- deps: T22, T23 (and so every id)
- risk: low. It's docs only. The reviewer checks that every behaviour change and key is named.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | L | - | M1 | Three adapter keys, validators, health FAILs, ADAPTER and MIGRATION rows, web mock (tests T1 + code) |
| T4 | M | T2 | M1 | Both edit hints read kc_config_edit; Approved config sentences (tests T3 + code) |
| T6 | L | - | M1 | tasks.md column in the Task index: parse, view, check, planner (tests T5 + code) |
| T8 | M | T6 | M1 | bugfix.md as requirements; an untracked spec's detail and line (tests T7 + code) |
| T10 | L | T8 | M1 | READY qualifier, kit-status --all, pr-open needs reviewers (tests T9 + code) |
| T12 | L | T2,T8,T10 | M1 | Working-day forecasts (tests T11 + code) |
| T14 | L | T8,T10,T12 | M1 | Milestones done by phase or stage; at risk on hand-blocked tasks (tests T13 + code) |
| T16 | L | T2,T10,T14 | M1 | Repo decision log: one path, screen, line, check, report (tests T15 + code) |
| T18 | L | T16 | M1 | Answer unblocks its task; init parks hand-blocked; questions sections (tests T17 + code) |
| T20 | L | T2,T10,T16 | M1 | kit-info bug-report and the shared scrubber (tests T19 + code) |
| T22 | M | T4,T20 | M1 | kit-info notify-test and one notifier lookup (tests T21 + code) |
| T23 | S | T10,T12,T14,T16,T18 | M1 | Skills: status, hawthorne and decide say what changed |
| T24 | S | T22,T23 | M1 | Release notes for REL-0.7.0 (added by the plan) |

Points (S=1, M=2, L=4): 40, all in S1 (campaign D-5 B); T2-T16 are 28 of them and run first. That isn't the roadmap's "about 13 points"
(D-2), which used another scale. Critical path: T6 → T8 → T10 → T12 → T14 → T16 → T20 → T22 → T24, 29 points.

## DAG

```mermaid
graph TD
  subgraph A[S1: runs first]
    T2[T2 keys] --> T4[T4 edit hints]
    T6[T6 tasks.md column] --> T8[T8 spec shapes]
    T8 --> T10[T10 qualifier, --all, reviewers]
    T10 --> T12[T12 working days]
    T2 --> T12
    T8 --> T12
    T12 --> T14[T14 milestones auto]
    T8 --> T14
    T10 --> T14
    T14 --> T16[T16 repo log]
    T2 --> T16
    T10 --> T16
  end
  subgraph B[S1: runs after T16]
    T18[T18 answer unblocks, hand park]
    T20[T20 bug-report]
    T22[T22 notify-test]
    T23[T23 skills]
    T24[T24 release notes]
  end
  T16 --> T18
  T16 --> T20
  T2 --> T20
  T10 --> T20
  T20 --> T22
  T4 --> T22
  T18 --> T23
  T10 --> T23
  T12 --> T23
  T14 --> T23
  T16 --> T23
  T22 --> T24
  T23 --> T24
```
