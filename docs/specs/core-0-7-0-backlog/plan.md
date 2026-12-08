# core-0-7-0-backlog: plan

IB-12 and IB-12.1 (the backlog, one ledger for work found but not done, and its seed), for Moab campaign
core-0-7-0's stage S3. Campaign D-13 A runs S3 tonight, unattended, from main after S2b's merge. Inputs:
requirements.md (R1-R34, milestones M1 and M2), design.md (§1-§11), tasks.md (T1-T10), decisions.md (D-1 A, D-3 A,
D-4 A, D-5 B, which supersedes D-2), campaign.md (S3's exit criteria, Scope limits) and the campaign journal. The code
was read on main at `49249fb`.

## Open questions

None.

No brief was filed. Every decision the spec needs is made (decisions.md), and the pre-scan below finds no task
that needs a locked edit, an adapter key, or a change to `agents/`, `skills/`, `tests/fixtures/` or the overlay.

## Needs attention

1. **Test-only tasks are folded into their implementers, as every plan in this campaign has done** (the
   overstreet, tidy and status plans; the user has approved the same layout each time). tasks.md's T1, T3, T5 and T7
   write tests that fail until T2, T4, T6 and T8 land (tasks.md says so), and `tests/run.sh` runs every
   `tests/test-*.sh`. Merged alone, each would turn `agent-verify fast` red on the stage branch, and a Hawthorne task
   is only done when its verify passes. So the run has six tasks: T2 (tasks.md T1 + T2), T4 (T3 + T4), T6 (T5 + T6),
   T8 (T7 + T8), T9 and T10. The test-writer writes the folded task's test files and commits `test(<row id>): …`; the
   implementer commits `feat(<row id>): …`. The Task index's `tasks.md` column maps each row to its boxes
   (core-0-7-0-status C-26), so ticked boxes T1, T3, T5 and T7 match a plan task.
2. **The installed `kit-status` has no `backlog` verb.** The PATH copy is the installed kit's vendored core 0.6.0
   (`command -v kit-status` resolves to `~/.local/share/web-agent-kit/core/bin/kit-status`). Every `kit-status backlog`
   command the lead runs tonight (T9's seed, R34's review filings, T9's `--check` look) uses this repo's own
   `bin/kit-status` on the stage branch, by path, with the installed kit's adapter:
   `KIT_ADAPTER="$HOME/.local/share/web-agent-kit/kit/adapter.conf" bin/kit-status …`. Without `KIT_ADAPTER` it
   refuses here ("this repo isn't kit-enabled (no .kit/kit.env)"): the core's default marker is `.kit/kit.env`, and
   this repo is enabled by the web kit's `.kit/verify.env`. Tried on main at `49249fb`: `--line` works that way.
3. **T9 is the lead's in part, in the main checkout on the stage branch.** `kit-status backlog add` refuses in a
   linked worktree (R9). The test-writer and implementer write T9's test, `seed.tsv`, the roadmap's B-ids and the
   follow-ups lines in worktrees as usual; the lead then merges them and runs the adds itself (T9's section has the
   exact steps). The lead may: nothing forbids it. `lib/hawthorne/policy.sh:124-125` (and the installed 0.6.0 copy's
   `:73-74`) forbid only `kit-status mark` and `kit-status decision answer`, and a kit-status verb with no rule runs
   in the sandbox (`tests/fixtures/hawthorne-overlay-0.5.0.txt:26-29`); the sandbox lets the lead write the main
   checkout's `docs/specs/` and `.agent/`.
4. **A fact in design.md §11 was wrong, and is fixed here and in design.md.** It said `tests/test-backlog-seed.sh` can
   read `$CORE/docs/specs/` because "a kit's vendored `core/` has the same files". It doesn't:
   `.gitattributes` has `docs/specs/ export-ignore`, so `git archive HEAD` leaves the specs out
   (`tests/test-release-files.sh:8-10`), and `tools/release-check.sh` runs the release's whole `tests/run.sh` on a
   copy without them. T9's test therefore skips its checks with a `# SKIP` note in a vendored copy, the way
   `tests/test-release-files.sh:21-31,126-150` does, and fails as usual in the core's own checkout.
5. **The lead files the review's leftovers in the backlog, not as briefs** (R34, S3 exit criterion 2). Every
   confirmed finding left unfixed, and every out-of-scope `[dropped]` line, is one
   `KIT_ADAPTER=… bin/kit-status backlog add --kind follow-up --title … --text-file .agent/tmp/<name>.md --by lead`
   on the stage branch, in the main checkout, after T9 has landed (never before: T9's ids are fixed by `seed.tsv`'s
   line order). A brief is only for a choice someone must make now.
6. **The release notes' "Test files" list is re-checked after the fix round** (S2b's journal lesson). T10 runs as the
   last task, before the review. After the review's fix round merges, the lead compares `## Test files` with
   `git diff main --name-only -- tests/`, and commits a `docs(T10): …` fix before the verifier if they differ.
7. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`agent-verify e2e`, `npx playwright
   test`), for UI journeys and HTTP endpoints. This spec changes command-line tools and a rules file, with no UI
   journey or HTTP endpoint. Each new test drives `$CORE/bin/kit-status`, `$CORE/bin/hawthorne` or `$CORE/bin/moab`
   end to end on scratch copies of both mocks, under `tests/lib.sh`'s throwaway `HOME`.
8. **The night's estimate is 5.5 to 7.5 h of the 10 h budget.** This is an estimate based on the last two runs' files,
   not on this spec's history. S2b (`.agent/hawthorne/run-20261208T184010Z.json`): four M tasks in 24, 24, 31 and
   16 minutes, 2.3 h in all with the review. S2c (`.agent/hawthorne/run-20261208T001347Z.json`): L 17 and 51 min, M
   21 and 30, S 17, 3.4 h with the review and a fix round. Here: T2 (L, property tests) 60-80 min, T4 40-50, T6
   50-70 (a real `hawthorne start` in its test), T8 20, T9 50-75 (about 59 seed lines checked against the roadmap,
   plus the lead's adds), T10 15-20. That's 4-5 h of tasks. The review with the Codex second opinion, one fix round,
   R34's filings and the verifier add 1.5-2.5 h. `agent-verify fast` takes about 15 minutes, in the background.
9. **No task needs the extra review round.** None touches a guard, a hook or the installer: T6 changes
   `lib/hawthorne/session.sh` and `lib/hawthorne/report.sh`, but not `policy.sh`, `overlay.sh` or any hook.

## Locked-file pre-scan (campaign D-7 A)

Re-run on main at `49249fb`. Checked against `git ls-files tests/` (335 files; `PROTECTED_TESTS` in
`.kit/verify.env:38` is `tests/test-*.sh tests/lib.sh tests/run.sh tests/stub-claude.sh`, and the campaign locks the
rest of `tests/` too), the 28 sums in `tests/fixtures/render-0.4.0.sha256` (every `agents/*.md` and
`skills/*/SKILL.md`, both mocks), `tests/fixtures/kit-info-defaults.tsv` (every adapter key),
`tests/fixtures/hawthorne-overlay-0.5.0.txt` (`hw_needed`, `lib/hawthorne/overlay.sh:126-141`), the guards and hooks,
and the installer.

**Result: no task owns or needs to change a locked test, a fixture, `agents/*`, `skills/*`, `templates/`, `hooks/`,
`lib/install/`, `tools/`, `lib/hawthorne/policy.sh`, `lib/hawthorne/overlay.sh`, `lib/adapter.sh`, ADAPTER.md or
MIGRATION.md, and none adds an adapter key.** None of the eight new test file names exists yet. No file in `tests/`,
`lib/` or `bin/` names a backlog today, and neither mock has a `backlog.md`. The five checks asked for:

- **(a) The morning report's new `## Filed for later` section.** No test compares the whole report.
  - The byte-for-byte checks cut out only the `## Morning actions` section, from its heading to the next `## `
    (`tests/test-status-handoff.sh:129,150` and `tests/test-hawthorne-fold-report.sh:66,195-208` against
    `tests/fixtures/morning-actions-0.4.0.txt`; also `tests/test-hawthorne-fold-review-r1.sh:122`,
    `tests/test-steps-report.sh:67`, `tests/test-steps-report-edges.sh:92` and
    `tests/test-hawthorne-report-redaction.sh:96`). A section placed before it leaves the cut unchanged.
    (requirements.md's pre-scan names only the fold-report test; `test-status-handoff.sh` pins the same fixture.)
  - `tests/test-hawthorne-heartbeat-notes.sh:132-138` needs the Heartbeats line before the first `## ` heading. The
    new section is never first.
  - **The constraint T6 must meet:** `tests/test-redaction-edges.sh:24-29` and
    `tests/test-redaction-scrub-order.sh:86-93` run the real `hw_write_report` with every existing section stubbed,
    `st` stubbed to print `the summary line` for any query, `hw_kit` stubbed to print nothing, and `die` stubbed to
    exit 1. They don't stub a new `hw_section_later`, so it runs for real there. It must treat a
    `backlog_at_start` that isn't a whole number as missing ("Not recorded for this run."), must not call `kit-status`
    then, and must never `die` or return non-zero. Then both tests pass unchanged: they check only that sections
    exist (`:106-117`, `:97-102`), and their "the warning is the report's only addition" comparison
    (`test-redaction-edges.sh:127`) runs both sides with the same section.
- **(b) The check-in's new section.** `tests/test-moab.sh` is the only Moab test, and it checks the check-in with
  `has`/`hasnt` only (`:232-236`, `:289-292`), never a whole-output comparison. `:290` needs no `jq: error` line, so
  T6's section handles a run file without the field and an empty backlog without printing one. The check-in reads
  Hawthorne's Morning actions with `mb_section` (`lib/moab/checkin.sh:6-8,51-52`), which stops at the next `## `.
- **(c) `## Backlog` last in `rules/CORE-RULES.md`.** Its headings today end with `## Status` (`:89`) and
  `## Background work` (`:99`).
  - `tests/test-core-rules-background.sh:48-62` needs `## Background work` to be the first heading after
    `## Status`. A section after it keeps that.
  - Its size and phrase checks (`:64-75`) and `tests/test-kit-info-tidy-review-fixes.sh:143-155` cut the section off
    at the next `##`, so they see the same text.
  - `:126-130` compares the Codex body's tail with the installed CORE-RULES.md, whatever it holds, and `:133-134`
    counts `## Background work` once.
  - `tests/test-steps-docs.sh:91-100` and `tests/test-hawthorne-session-env.sh:143-149` order earlier sections only.
  - The install tests (`tests/test-install*.sh`) check where the file sits in the import order, not what it holds.
  - CORE-RULES.md isn't in `render-0.4.0.sha256`. The new section must use no `{{KEY}}` (an unknown key is an error
    at render).
- **(d) The `backlog` lines in `bin/kit-status`'s header.**
  - `tests/test-status-all.sh:117-128` (R34) needs `--help` to print exactly lines 2 to the header's last comment
    line, a `kit-status [--all]` line in it, and AGENTS.md's `kit-status` range to be `2,<that line>`.
  - `tests/test-release-files.sh:107-121` runs every range on AGENTS.md's `--help` line against `bin/<x> --help`.
  - `tests/test-status-handoff.sh:456-457` needs the `kit-status handoff <slug>` line.
  - So T2 changes three places together: the header, the `sed -n '2,35p'` at `bin/kit-status:52`, and `2,35` at
    `AGENTS.md:32`. They move to the new last header line, and every existing header line stays.
- **(e) `kit-status --check` with no backlog file.** `tests/test-status-check-workspace.sh:34,180-` compares the output
  byte for byte with `tests/fixtures/status-check-ws-0.4.0.txt`, on a workspace the test builds with no `backlog.md`.
  The other `--check` tests build their own specs dirs, with none either.
  - T4's check runs only in `cmd_check`'s all-specs branch, under `CHECK_SLUG=backlog`, next to `check_repo_log`
    (`lib/status/check.sh:256-258`). With no file it returns 0 at once, with no line, no note and no change to the
    `CHECK:` count line (`:276`).

Each task's verify reads these existing files:

- T2: `tests/test-status-all.sh` (locked). It also reads `AGENTS.md` and `bin/kit-status`.
- T4: `tests/test-kit-info-bug-report.sh` (locked; it pins `report_scrub`, which the export calls unchanged) and
  `tests/test-status-all.sh` (locked).
- T6: `tests/test-hawthorne-fold-report.sh` (locked), which reads `tests/fixtures/morning-actions-0.4.0.txt` and
  `tests/fixtures/render-0.4.0.sha256`; `tests/test-redaction-edges.sh` and `tests/test-redaction-scrub-order.sh`
  (locked), added to its verify because of (a).
- T8: `tests/test-core-rules-background.sh` (locked).
- T9: `tests/test-clean.sh` (locked). The new test also reads `docs/specs/roadmap-1-0/tasks.md` and `plan.md` and the
  two follow-ups files, which aren't tests.
- T10: `tests/test-release-files.sh` (locked), which reads `CHANGELOG.md`, `README.md`, `AGENTS.md`, `.gitattributes`
  and `bin/*`.
- Each new test file is locked once its `test(Tn)` commit lands. A wrong test gets a new file, never an edit or a
  `git reset` (AGENTS.md, Kit hooks).

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 over `bin/*`, `lib/**/*.sh`, `hooks/*.sh`, `tests/*.sh`,
  `tools/*.sh` and the mocks' scripts. About 15 minutes: start it with `run_in_background` and wait for the
  notification.
- **The verify lines.** Each task's `- verify:` line is the first bullet under its `### Tn` heading, as one
  backticked command. The installed 0.6.0 reader (`hw_plan_verifies`, `~/.local/share/web-agent-kit/core/lib/hawthorne/run.sh:301-313`)
  takes the task from any heading, bullet or bold line whose first four words name a task id. So no other line in
  this plan starts with that label. The commands are tasks.md's, except:
  - T6 adds the two redaction tests, because of (a);
  - T9's `--check` look moves into its test, because `--check` exits 1 on other specs' mismatches;
  - the four test-only boxes have no verify of their own (Needs attention 1).
  The run's loop adds `agent-verify fast` to every task (the Hawthorne skill, step 5).
- **Shared files are changed one task at a time** (tasks.md "Order"):
  - `lib/status/backlog.sh`: T2, then T4.
  - `bin/kit-status`, `AGENTS.md` and `README.md`: T2 only.
  - `rules/CORE-RULES.md`: T8 only.
  - `lib/hawthorne/*`, `lib/moab/checkin.sh`: T6 only.
  - `lib/status/check.sh`: T4 only.
  - `docs/specs/backlog.md`: T9 (the lead) only, until the review.
- **Parallel waves.** Owned files don't overlap within a wave. A Hawthorne run takes one foreground task at a time, so
  the waves only say what may overlap:
  - wave 1: T2, T8;
  - wave 2: T4, T6;
  - wave 3: T9;
  - wave 4: T10.
- **Commit subjects:** `test(Tn): …`, `feat(Tn): …` or `docs(Tn): …`, with the row's id, since `kit-status --check`
  reads them.

## Every task

- A new test file:
  - is mode 100755 (check with `git ls-files -s`);
  - is `shellcheck -x -S style` clean from the repo root under 0.11 (SC2329 is separate from SC2317, and SC2154
    flags names set by `printf -v`);
  - passes `bash tests/test-clean.sh`: no run of twelve digits (build ids at run time), and emails only
    `@example.com`, `@example.org` or `@example.invalid`;
  - needs no git history.
- Tests:
  - source `tests/lib.sh`, run under its scratch `HOME`, and call the core by path (`$CORE/bin/kit-status`,
    `$CORE/bin/hawthorne`, `$CORE/bin/moab`), never a copy found on PATH;
  - cover both mocks, copied to `$WORK`: `tests/mocks/web` (`docs/specs`) and `tests/mocks/workspace` (`specs`, at
    the workspace root);
  - leave the mocks unedited, fix the date with `KIT_STATUS_NOW` (`HAWTHORNE_NOW`, `MOAB_NOW` where they apply), and
    use synthetic data only;
  - capture output first, then grep (`pipefail`), and never rely on `while … done < <(cmd)` where an empty result
    would read as success.
- Before committing: the task's verify, and `bash tests/test-status-all.sh`.
- Git:
  - one git command per Bash call;
  - commit named paths only, never `-A` or `.` (the sandbox's placeholder files);
  - never `SendMessage` to resume a subagent; start a fresh foreground one.
- The run guard refuses a Bash call that holds the bare word for the Claude CLI, even inside a grep pattern. Read
  such files with the Read tool, and use `tests/stub-claude.sh` for the stub.
- In a worktree, `tests/test-clean.sh` scans untracked files too (`.agent/` logs and scripts included): keep flagged
  values out of them.

## Tasks

### T2: kit-status backlog add, set, list and show (tasks.md T1 + T2)
- verify: `bash tests/test-status-backlog.sh && bash tests/test-status-backlog-props.sh && bash tests/test-status-all.sh`
- goal: the store and its four commands, on both mocks, with the header, AGENTS.md and README.md naming them
- requirements: R1-R11, R14, R15, R19, R32
- size: L (tests about 250 lines, code about 250)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T1, committed `test(T2): …`):
    - `tests/test-status-backlog.sh` (new): design §11's cases for R1-R11, R14, R15 and R19 on both mocks:
      - the file's header and one entry's exact lines (design §2);
      - `B-<n> added to <path>`;
      - ids, with a gap allowed;
      - each refusal with exit 2 and nothing written (R6, R7, R8, and `dropped` with no reason);
      - the refusal in a linked worktree, naming the final message (R9);
      - two adds started together get two ids (R10);
      - `--text-file` and `--reason-file` (R11);
      - `list`'s line and its filters, `--json`'s fields, `show` and its exit 2, and the readers from a linked
        worktree reading the main checkout's file (R19).
    - `tests/test-status-backlog-props.sh` (new): R3 and R4 as properties. Use random sequences of adds and sets with
      a fixed `RANDOM` seed, printed on failure, over generated titles and text (backticks, `#`, spaces at the line
      ends, `### ` inside a line but not at its start).
      - After each add, every byte before the old end of the file is unchanged (`cmp -n`).
      - After each set, only the named entry's status line (or target line) differs.
      - At least 100 operations a mock, and the file under 60 s.
    - Both fail until the code lands.
  - code (implementer, tasks.md T2, committed `feat(T2): …`):
    - `lib/status/backlog.sh` (new): `bl_parse`, the one reader (design §2), plus add, set, list, show and
      `cmd_backlog`'s dispatch of the sub-verbs. Writers call `require_writable`, which takes the lock; R9's message
      says to list the entry in the final message for the lead. It reuses the decision log's title normalising
      (`lib/status/decisions.sh`) for R7.
    - `bin/kit-status`:
      - source `backlog.sh`, and dispatch `backlog)`;
      - header lines for all five verbs (add, set, list, show, export: design §3), keeping every existing line;
      - `sed -n '2,<new last line>p'` at `:52`.
    - `AGENTS.md`: `:32`'s `kit-status` range to the same `2,<n>`, and one clause in the kit-status section (`:63-64`)
      naming `backlog.sh`, the backlog.
    - `README.md`: `:16`'s kit-status bullet names `kit-status backlog`.
    - `export` exits 2 as an unknown sub-verb until T4. T2's tests don't call it.
- locked tests to run before committing: `tests/test-status-all.sh`, `tests/test-release-files.sh`,
  `tests/test-status-handoff.sh`, `tests/test-status-repo-log.sh`, `tests/test-clean.sh`
- deps: none
- risk: medium. A new writer of a tracked file in every kit's repo, and a shared dispatcher. The lock and
  `require_writable` are the decision log's, and the help range is pinned by two locked tests.

### T4: Kit-issue redaction, the export and --check's backlog lines (tasks.md T3 + T4)
- verify: `bash tests/test-status-backlog-export.sh && bash tests/test-status-backlog-check.sh && bash tests/test-kit-info-bug-report.sh && bash tests/test-status-all.sh`
- goal: a `kit-issue` is redacted and carries its versions line; `kit-status backlog export` prints scrubbed markdown
  or nothing; `--check` names each problem in the file
- requirements: R12, R13, R16, R17, R18, R20
- size: M (tests about 200 lines, code about 120)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T3, committed `test(T4): …`):
    - `tests/test-status-backlog-export.sh` (new), on both mocks:
      - a `kit-issue`'s title and text go through `redact_ids`, and it gets the versions line (`core <VERSION>,
        mock-web-kit 1.2.3` and `mock-workspace-kit 0.9.0`, from the mocks' adapters);
      - a bad `IDENTIFIER_PATTERNS` refuses the add with exit 2, names the setting and writes nothing (R13);
      - the export's header line and its filters, with source lines dropped;
      - R17 as a property: generated text with absolute and home paths, `@example.com` addresses, links and a
        mock-pattern id. No line of the export holds one;
      - a failing scrubber gives empty stdout and exit 2 (R18).
    - `tests/test-status-backlog-check.sh` (new), on both mocks:
      - each R20 problem in a hand-written file gives one `MISMATCH backlog:` line and exit 1: a duplicate id, an id
        out of order, an unknown kind, an unknown status, `merged into` a missing id, and a missing kind or status
        line;
      - a clean file gives none;
      - with no file, `--check`'s output is the same as a run before the file existed. Compare two runs of the same
        tree, one with the file moved away; no fixture.
  - code (implementer, tasks.md T4, committed `feat(T4): …`):
    - `lib/status/backlog.sh` (after T2):
      - add's `kit-issue` path (`redact_ids`; exit 3 becomes exit 2);
      - `export` (design §3): the body through `report_scrub` once, into a temp file in `$CTX`, with stdout only on
        success, as `cmd_report` does (`lib/status/report.sh:30`);
      - `bl_check`.
    - `lib/status/check.sh`: in `cmd_check`'s all-specs branch, after `check_repo_log` (`:256-258`),
      `CHECK_SLUG=backlog` and `bl_check`. It returns 0 with no output when the file is missing. `--check <slug>`
      doesn't run it.
- locked tests to run before committing: `tests/test-kit-info-bug-report.sh`, `tests/test-status-check-workspace.sh`,
  `tests/test-status-check-workspace-owns.sh`, `tests/test-status-report-adjacent-ids.sh`,
  `tests/test-redaction-edges.sh`, `tests/test-status-all.sh`, `tests/test-clean.sh`
- deps: T2
- risk: medium. It's the privacy edge: the export leaves the repo, and `redact_ids` guards a tracked file. It calls the
  existing scrubber and redactor and changes neither. `--check`'s byte-pinned output must not move.

### T6: backlog_at_start, the report's Filed for later, and the check-in's section (tasks.md T5 + T6)
- verify: `bash tests/test-hawthorne-report-backlog.sh && bash tests/test-moab-checkin-backlog.sh && bash tests/test-hawthorne-fold-report.sh && bash tests/test-redaction-edges.sh && bash tests/test-redaction-scrub-order.sh`
- goal: a run records the backlog's highest id when it starts, and the morning report and the check-in list what was
  filed during the night
- requirements: R21, R22, R23
- size: M (tests about 220 lines, code about 70)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T5, committed `test(T6): …`):
    - `tests/test-hawthorne-report-backlog.sh` (new), on both mocks:
      - R21: a real `hawthorne start` on a scratch copy with `tests/stub-claude.sh`, modelled on
        `tests/test-hawthorne-ship-base-sha.sh`. `backlog_at_start` is 0 with no file, and the highest id with two
        entries;
      - R22, from a run file written by hand and `hawthorne report`, as `tests/test-hawthorne-fold-report.sh:100-170`
        does:
        - entries above the mark are listed as `- B-<n> (<kind>): <title>`, then the `kit-status backlog list` line;
        - "Nothing was filed for later." when there are none;
        - "Not recorded for this run." with no field;
        - the section comes after `## Decided for you` and before `## Morning actions`;
        - `## Morning actions` is the same with and without backlog entries.
    - `tests/test-moab-checkin-backlog.sh` (new), on both mocks: R23 from a campaign set up by hand, not a real Moab
      night (`tests/test-moab.sh` is slow).
      - Set it up with `moab init` on a scratch copy under `MOAB_NOW`, then one stage marked finished with a run id
        through `jq` on its `campaign.json`, and that run's JSON written by hand.
      - Or source `lib/moab/checkin.sh` and call its helper, as `tests/test-redaction-edges.sh` does for the report.
      - Check: `## Filed for later: <stage>'s night` comes after the "Still open" section and before
        `## Exit criteria`, with the same list and the same two empty wordings, and no `jq: error`.
    - Both fail until the code lands.
  - code (implementer, tasks.md T6, committed `feat(T6): …`):
    - `lib/hawthorne/session.sh`: `cmd_start` (`:140`) reads the highest `num` from
      `hw_kit backlog list --status all --json` and records `backlog_at_start` (0 for no file). If the read fails, it
      leaves the field out and doesn't stop the start. It doesn't render the field in `run-<id>.md`.
    - `lib/hawthorne/report.sh`: `hw_section_later`, called in `hw_write_report` between `hw_section_decided` and
      `hw_section_actions` (`:345-346`), with its lines through `hw_clean`. A missing or non-integer
      `backlog_at_start` gives "Not recorded for this run." without calling kit-status. It never calls `die`, and it
      always returns 0 (pre-scan (a)).
    - `lib/moab/checkin.sh`: `mb_filed_later <run json>` and its section after "Still open" (`:45-47`). It calls
      `"$CORE_HOME/bin/kit-status" backlog list --status all --json` from `$MAIN`, as `mb_open_questions` does, and
      filters with jq.
- locked tests to run before committing: `tests/test-hawthorne-fold-report.sh`, `tests/test-status-handoff.sh`,
  `tests/test-redaction-edges.sh`, `tests/test-redaction-scrub-order.sh`, `tests/test-hawthorne-report-redaction.sh`,
  `tests/test-hawthorne-heartbeat-notes.sh`, `tests/test-steps-report.sh`, `tests/test-steps-report-edges.sh`,
  `tests/test-hawthorne-ship-base-sha.sh`, `tests/test-contract.sh`, `tests/test-clean.sh`. Run `tests/test-moab.sh`
  once, in the background (slow).
- deps: T2
- risk: medium. The morning report is the user's one view of a night, and seven locked tests read parts of it. The
  section sits before the pinned Morning actions, degrades to a fixed line, and can't fail the report or the start.

### T8: CORE-RULES' ## Backlog section, last (tasks.md T7 + T8)
- verify: `bash tests/test-core-rules-backlog.sh && bash tests/test-core-rules-background.sh`
- goal: every agent's rules say what goes in the backlog, who files it, and what to do about a wrong kit tool
- requirements: R24, R25
- size: S (test about 90 lines, rule about 9)
- milestones: M2
- owns:
  - test (test-writer, tasks.md T7, committed `test(T8): …`):
    - `tests/test-core-rules-backlog.sh` (new). In the source and in a scratch install on both mocks, modelled on
      `tests/test-core-rules-background.sh:100-137`:
      - `## Backlog` appears once and is the last `## ` heading;
      - `## Background work` is still the first heading after `## Status`;
      - the section is at most 12 lines;
      - it names, by phrase: the four things that go in (an unfixed review finding, an out-of-scope `[dropped]`
        line, a known limit, a kit bug); not a decision brief unless a choice is needed now;
        `kit-status backlog add`; worktree agents list entries in their final message for the lead; run leads may
        add, and adding never changes an approved spec or plan; a `kit-issue`, a legitimate workaround, and never
        patching the installed kit or the vendored core;
      - it holds no `{{`.
    - It fails until the section lands.
  - text (implementer, tasks.md T8, committed `feat(T8): …`): `rules/CORE-RULES.md`, design §6's section appended
    after `## Background work`, with no `{{KEY}}`.
- locked tests to run before committing: `tests/test-core-rules-background.sh`,
  `tests/test-kit-info-tidy-review-fixes.sh`, `tests/test-steps-docs.sh`, `tests/test-hawthorne-session-env.sh`,
  `tests/test-install-rules.sh`, `tests/test-pipeline-rules.sh`, `tests/test-clean.sh`
- deps: none
- risk: low. One rules section, read by every agent in every kit. Pre-scan (c) found no test it moves.

### T9: The seed, IB-12.1 (tasks.md T9; the lead runs the adds)
- verify: `bash tests/test-backlog-seed.sh && bash tests/test-clean.sh`
- goal: the backlog on the stage branch holds every unreleased roadmap row and the other seed items, and the roadmap
  and the follow-ups files name their B-ids
- requirements: R26, R27, R28, R29
- size: M (seed about 60 lines, test about 150, about 60 one-line edits)
- milestones: M2
- owns:
  - test (test-writer, in a worktree, committed `test(T9): …`): `tests/test-backlog-seed.sh` (new). It reads
    `$CORE/docs/specs/` and `$CORE/docs/proposals/`, never the current directory's.
    - In a vendored copy (a `MANIFEST` at `$CORE`, or `$CORE` not its own git top level) it prints
      `# SKIP docs/specs/ isn't shipped in a release` and finishes with 0 tests, as `tests/test-release-files.sh`
      does. It proves that once on a copy in `$WORK` without `docs/specs/` and with a `MANIFEST` (Needs attention 4).
    - Otherwise it checks the following.
      - `seed.tsv`: a `#` header line, then one line per entry with six tab-separated non-empty fields (kind, size,
        target, source, title, text). Kinds and sizes are R5's, and titles are at most 120 characters and unique.
      - The k-th data line of `seed.tsv` is entry B-k in `$CORE/docs/specs/backlog.md`, with the same kind, size,
        target, source and title. Entries after the seed's are allowed: the review files more (R34).
      - R26: every open row (`- [ ] <id> …`) under `## v0.8.0`, `## v0.9.0`, `## v0.10.0`, `## v1.0.0` and `## v1.x`
        of `roadmap-1-0/tasks.md` ends with ` (B-<n>)`, and B-<n> has source `roadmap-1-0 <id>` and target that
        heading's version. Its size is the row's in `roadmap-1-0/plan.md`'s Task index. Its kind is `idea` for an
        `IA-` or `IB-` row, and `follow-up` or `limit` for any other.
      - No row under an earlier heading has a `(B-<n>)`, and no two rows name the same B-id.
      - R28: the non-roadmap entries are there, found by source (below).
      - R29: each follow-ups file has, within its first five lines, a `**Backlog:**` line naming each numbered item
        (`1.` to the last) with a `B-<n>`, a roadmap row id, or `fixed in <where>`.
      - `--check` on the seed: copy `backlog.md` into a scratch copy of the web mock's `docs/specs/` and run
        `$CORE/bin/kit-status --check` there. No `MISMATCH backlog:` line.
  - seed (implementer, in a worktree, committed `feat(T9): …`):
    - `docs/specs/core-0-7-0-backlog/seed.tsv` (new), in this order:
      1. The 49 roadmap rows (on 2026-12-08: v0.8.0 14, v0.9.0 14, v0.10.0 7, v1.0.0 10, v1.x 4), in the roadmap's
         order, recounted from the file. For each:
         - title: `<row id>: <the row's words>`, cut to 120 characters;
         - text: the whole row, then ` Detail: docs/specs/roadmap-1-0/plan.md, row <id>, and the row's source.`;
         - source `roadmap-1-0 <id>`; target its heading's version; size from plan.md's Task index (`?` if it has
           none);
         - kind `idea` for `IA-` and `IB-` rows, `limit` for a row about a known limit, and `follow-up` otherwise.
      2. Campaign D-7 A's two entries, source `campaign core-0-7-0 D-7 A`: the planner and `--check` flag for a task
         owning a locked test or pinned source (target `none`), and v0.8.0's bounded locked edit for recomputed sum
         lines (target `v0.8.0`).
      3. `/triage`, source `core-0-7-0-backlog D-5 B`, target `v0.8.0`.
      4. The reconcile entry (the 32 unticked v0.6.1 and v0.6.2 rows against CHANGELOG.md), source
         `core-0-7-0-backlog D-3 A`.
      5. The five other *entry* items in requirements.md's "Out of scope", one each, source
         `core-0-7-0-backlog out of scope`: the pinned texts; kit issues recorded automatically; exports collected
         across repos and fixed kit issues turned into tests; `moab close`'s later-task lessons; the overlay allow
         rule.
      6. The S2b nit (`set +f` in `kit-info health` turns globbing on whatever it was), kind `follow-up`, source
         `core-0-7-0-overstreet evidence`.
      7. Any follow-ups item that is neither fixed nor a roadmap row, source
         `docs/proposals/<file> item <n>`. Check each item again: design §7 found none.
      - No field is empty: write `none` or `?`. The text is one line. Fields are tab-separated, with no tab inside a
        field.
    - `docs/specs/roadmap-1-0/tasks.md`: ` (B-<k>)` at the end of each seeded row, k being its data line in
      `seed.tsv` (rows come first, so k runs from 1). Nothing else changes (R27).
    - `docs/proposals/core-0-4-0-followups.md` and `docs/proposals/capability-slots-followups.md`: one `**Backlog:**`
      line under the title. Per item, it gives its B-id, its roadmap row (K-1, K-2, K-3, G-12, G-13), or
      `fixed in <where>`, checked against CHANGELOG.md and the code (R29).
    - The implementer can't run `kit-status backlog add` (R9). Its own check is `bash tests/test-clean.sh` and
      shellcheck. `tests/test-backlog-seed.sh` should fail only on the missing `docs/specs/backlog.md` and its
      entries.
  - `docs/specs/backlog.md` (new): written only by the lead's adds, below.
- **The lead's steps,** after both branches merge into the stage branch, in the main checkout, on the stage branch,
  with a clean tree:
  1. Check that `docs/specs/backlog.md` doesn't exist. If it does, the ids won't match the roadmap's: fail the task
     and say so.
  2. `mkdir -p .agent/tmp .agent/logs`, then run the adds in one Bash call, one `add` per data line:
     ```bash
     n=0; while IFS=$'\t' read -r kind size target source title text; do case "$kind" in ''|'#'*) continue ;; esac; n=$((n + 1)); printf '%s\n' "$text" > .agent/tmp/seed-text.md || break; KIT_ADAPTER="$HOME/.local/share/web-agent-kit/kit/adapter.conf" bin/kit-status backlog add --kind "$kind" --size "$size" --target "$target" --source "$source" --title "$title" --text-file .agent/tmp/seed-text.md --by lead || { echo "STOPPED at seed line $n"; break; }; done < docs/specs/core-0-7-0-backlog/seed.tsv > .agent/logs/seed-T9.log 2>&1
     ```
  3. Read the log's last lines. The last must be `B-<N> added to docs/specs/backlog.md`, with N the number of data
     lines (`grep -vc '^#' docs/specs/core-0-7-0-backlog/seed.tsv`), and no `STOPPED` line.
  4. If anything stopped:
     - delete the partial, untracked `docs/specs/backlog.md`, and never hand-edit it;
     - `hawthorne task core-0-7-0-backlog T9 fail --log .agent/logs/seed-T9.log`, and do what it prints. A bad seed
       line goes back to an implementer.
  5. `git add docs/specs/backlog.md`, then `git commit -m "docs(T9): seed the backlog from seed.tsv, B-1 to B-<N>"`.
  6. Run the verify and `agent-verify fast`, then `hawthorne task … done` as usual.
  - The text goes through a file, so no command line holds a row's words (the guards scan command lines).
- locked tests to run before committing: `tests/test-clean.sh`, `tests/test-release-files.sh`
- deps: T2, T4
- risk: medium. It's data, so a wrong id or kind is a visible mistake rather than a crash, and the test pins every
  link. The seed's ids depend on an empty backlog when it starts (step 1). R26's check makes a later v0.8.0-and-up
  roadmap row need its entry too: that's the backlog's rule from now on.
  - The reviewer checks that `git diff main -- docs/specs/roadmap-1-0/tasks.md` only adds ` (B-<n>)` suffixes.

### T10: release-notes.md for S4 (tasks.md T10)
- verify: `bash tests/test-release-files.sh && bash tests/test-clean.sh`
- goal: `release-notes.md` holds R33's CHANGELOG lines, and its Test files list matches the branch's new tests
- requirements: R33
- size: S (about 50 lines)
- milestones: M2
- owns (docs only; no test-writer, the reviewer checks it):
  - `docs/specs/core-0-7-0-backlog/release-notes.md` (new), in core-0-7-0-overstreet's layout:
    - `## CHANGELOG lines`: the backlog and its commands; the export; the report's and the check-in's sections;
      CORE-RULES' section; `--check`'s new lines; the seed;
    - a MIGRATION note with no key row;
    - `## Test files`: exactly `git diff main --name-only -- tests/` at the time of writing;
    - `## Known limits`: R34's filings aren't enforced; the overlay allow rule is an entry; a later roadmap row needs
      its entry.
    - No `## Unreleased` heading anywhere.
  - The list is checked again after the review's fix round (Needs attention 6).
- locked tests to run before committing: `tests/test-release-files.sh`, `tests/test-clean.sh`
- deps: T2, T4, T6, T8, T9
- risk: low. Docs only. `agent-verify full` runs at the spec's end (the Hawthorne skill, `spec` step), not here.

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T2 | L | - | M2 | kit-status backlog add, set, list, show; header, AGENTS and README (tests T1 + code) | T1, T2 |
| T4 | M | T2 | M2 | Kit-issue redaction, backlog export, --check's backlog lines (tests T3 + code) | T3, T4 |
| T6 | M | T2 | M2 | backlog_at_start, the report's Filed for later, the check-in's section (tests T5 + code) | T5, T6 |
| T8 | S | - | M2 | CORE-RULES ## Backlog, last (tests T7 + text) | T7, T8 |
| T9 | M | T2,T4 | M2 | The seed: seed.tsv, roadmap B-ids, follow-ups lines; the lead runs the adds | T9 |
| T10 | S | T2,T4,T6,T8,T9 | M2 | release-notes.md for S4; Test files re-checked after the fix round | T10 |

M1 (the user's approval of the spec and this plan) has no task on its path.

Points (S=1, M=2, L=4): 12. Critical path: T2 → T4 → T9 → T10, 9 points.

## DAG

```mermaid
graph TD
  T2[T2 backlog store and commands, tests T1] --> T4[T4 kit issues, export, check, tests T3]
  T2 --> T6[T6 run start, report and check-in, tests T5]
  T8[T8 CORE-RULES Backlog, tests T7]
  T2 --> T9[T9 seed, the lead's adds]
  T4 --> T9
  T2 --> T10[T10 release notes]
  T4 --> T10
  T6 --> T10
  T8 --> T10
  T9 --> T10
```
