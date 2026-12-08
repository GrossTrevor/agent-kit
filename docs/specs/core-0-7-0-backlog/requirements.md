# core-0-7-0-backlog: the backlog, one ledger for work found but not done (IB-12, IB-12.1)

Roadmap rows IB-12 and IB-12.1 (v0.7.0), from INBOX-2 items 12 and 9 and their 2026-11-29 triage. Campaign core-0-7-0
runs it as stage S3, on Wednesday night 2026-12-09, from main after S2b's merge (campaign D-12 A).

**Status:** draft, 2026-12-08, for the user's approval.

**Open decisions:** none. Everything below is decided in this spec's `decisions.md`:
- **D-1 A:** the backlog is `<SPECS_DIR>/backlog.md`, written only by `kit-status backlog`.
- **D-2 A, superseded by D-5 B:** `/triage` moves to v0.8.0 as a backlog entry. S3 has no locked edit and no attended task.
- **D-3 A:** the seed is the unreleased milestones' roadmap rows (v0.8.0 to v1.x), the open follow-up items that aren't
  already roadmap rows, and campaign D-7 A's two entries. Roadmap rows stay, each gaining its B-id.
- **D-4 A:** M1 2026-12-09, M2 2026-12-10.

**Decided in this spec, no brief needed** (reversible, inside the campaign's limits; each is the triage's default,
`~/kits/INBOX-2.md:1018-1024` and `:808-813`):
- One ledger, not two: INBOX-2 item 9's kit issues are a kind (`kit-issue`) in the same file.
- Run leads may add entries unattended. Adding is append-only and never changes an approved spec or plan.
- The lead files a reviewer's out-of-scope `[dropped]` lines and unfixed findings at the end of the stage.
- The export is per repo and prints to stdout. Carrying it to the core, and filing any GitHub issue, stay the user's
  steps.
- No new adapter key. The path is fixed at `<SPECS_DIR>/backlog.md`, and `SPECS_TRACKED` governs it as it does the
  repo decision log.

**Already decided:**
- Campaign D-7 A: no task owns a locked test or a pinned source unless the user edits it at the check-in. This spec
  needs none (pre-scan below), so no task touches `agents/`, `skills/`, `tests/fixtures/` or an existing test file.
- Campaign scope limits: every IB-12 follow-up the backlog turns up is out of scope (`campaign.md:40`). It becomes an
  entry instead.

## Context

**The problem.** Work found but not done is spread over more than seven places, and nothing brings it back up
(INBOX-2 item 12, "Today"): two follow-ups files in `docs/proposals/`, reviewers' `[dropped]` lines in `.agent/review/`,
evidence bundles, Moab journals, the roadmap's rows and the decision logs. Review follow-ups that need no choice get
filed as decision briefs, so they show as questions waiting on the user (the "Still open" section of every check-in).
Kit problems found while running land in whichever repo hit them, and only the user carries them back (item 9).

**Who it's for.**
- The user: one place to see what's left, and an export of kit issues to carry to the core.
- Leads (attended, Hawthorne and Moab): one command to file what they found, instead of a brief or a note in a file.
- Worktree agents: they list entries in their final message, and the lead files them, as with briefs.

**Why now.** v0.7.0 is "start work safely and track what's left" (roadmap requirements.md, milestones). IB-11
(ideation, v0.10.0) and FB-6 need the backlog as their sink, and `/triage` (v0.8.0) reads it.

## Requirements

**The store**
- R1. THE core SHALL keep the backlog in `<SPECS_DIR>/backlog.md` of the main checkout (a workspace: its root's
  `SPECS_DIR`), a markdown file with a fixed header and one `### B-<n>: <title>` entry per item (design.md, section 2).
- R2. WHEN `kit-status backlog add` runs THE core SHALL append one entry with the next free id (one more than the
  highest id in the file, 1 for none), its kind, status `open`, the date, who filed it (`--by`, optional), and its
  source, target, size, revisit trigger and text, and SHALL print `B-<n> added to <path>`.
- R3. [PROPERTY] `kit-status backlog add` SHALL leave every byte before the end of the file as it was: an add only
  appends.
- R4. [PROPERTY] `kit-status backlog set` SHALL change only the status line, or the target line, of the one entry
  named. Every other line of the file stays byte for byte.
- R5. THE kinds SHALL be exactly `follow-up`, `idea`, `kit-issue` and `limit`, and the statuses exactly `open`,
  `specced <slug>`, `done <where>`, `merged into B-<n>` and `dropped: <why>`. Sizes are `S`, `M`, `L` or `?`.
- R6. IF an add's kind, size or title is missing or invalid, its text is empty, or any field or line of text would
  start a new entry (a line beginning `### `) THEN `kit-status backlog add` SHALL refuse with exit 2, name each
  problem, and write nothing.
- R7. IF an add's title, normalised as the decision log normalises questions, matches an entry that isn't `dropped`
  THEN `kit-status backlog add` SHALL refuse with exit 2 and name that entry's id.
- R8. IF `set` names an id that isn't in the file, a `merged into` id that isn't, or an entry merged into itself THEN
  `kit-status backlog set` SHALL refuse with exit 2 and write nothing. `dropped` needs `--reason` or `--reason-file`.

**Who writes**
- R9. WHILE the checkout is a linked worktree, `kit-status backlog add` and `set` SHALL refuse as every other
  kit-status writer does (`require_writable`), and the message SHALL say to list the entry in the final message for
  the lead.
- R10. Every write SHALL hold kit-status' lock (`lock_acquire`), so two adds at once get two different ids.
- R11. Text SHALL be passed with `--text` or `--text-file`, and a reason with `--reason` or `--reason-file`, so text
  that names a deploy command or env file never needs to be on a command line.

**Kit issues** (INBOX-2 item 9)
- R12. WHEN the kind is `kit-issue` THE core SHALL pass the title and text through `redact_ids` before writing, and
  SHALL add a versions line: the core's `VERSION`, and the kit's `KIT_NAME` and `KIT_VERSION`.
- R13. IF `redact_ids` can't apply the kit's `IDENTIFIER_PATTERNS` (exit 3) THEN `kit-status backlog add` SHALL refuse
  with exit 2, name the setting, and write nothing.

**Reading and export**
- R14. `kit-status backlog list` SHALL print the open entries, one line each (id, kind, size, target, title), oldest
  first. `--kind`, `--target` and `--status open|all|<status word>` filter, and `--json` prints an array of
  `{id, num, title, kind, status, filed, by, source, target, size, revisit}`.
- R15. `kit-status backlog show B-<n>` SHALL print the whole entry, and exit 2 when there's no such id.
- R16. `kit-status backlog export` SHALL print the entries (open by default; `--kind` and `--status` filter) as
  markdown to stdout, with every line passed through the report scrubber (`report_scrub`, `lib/status/report.sh:11`).
- R17. [PROPERTY] No line of `kit-status backlog export` SHALL contain an absolute path, a home path, an email address,
  a link or a string the kit's `IDENTIFIER_PATTERNS` matches.
- R18. IF the report scrubber fails THEN `kit-status backlog export` SHALL print nothing to stdout, and exit 2 with
  the reason, as `kit-status --report` does.
- R19. Readers (`list`, `show`, `export`) SHALL work from any checkout, a linked worktree included, and SHALL read the
  main checkout's file. A missing file reads as an empty backlog.

**Checks**
- R20. WHEN `<SPECS_DIR>/backlog.md` exists, `kit-status --check` SHALL report each problem as a `MISMATCH backlog:`
  line and exit 1: a duplicate id, an id out of order, an unknown kind or status, a `merged into` an id that doesn't
  exist, or an entry missing its kind or status line. With no backlog file, `--check`'s output is unchanged.

**Wiring into the runs**
- R21. WHEN `hawthorne start` starts a run THE core SHALL record the backlog's highest id in the run file
  (`backlog_at_start`, 0 for none).
- R22. THE morning report SHALL have a `## Filed for later` section, after `## Decided for you` and before
  `## Morning actions`. It lists each entry above `backlog_at_start` (id, kind, title), or says "Nothing was filed for
  later.", or, for a run file without the field, "Not recorded for this run."
- R23. `moab checkin` SHALL show a `## Filed for later: <stage>'s night` section, after the "Still open" section, with
  the same list for the last stage's run.

**The rule**
- R24. `rules/CORE-RULES.md` SHALL gain a `## Backlog` section, placed last. It says what goes into the backlog
  (anything found but not done: an unfixed review finding, a reviewer's out-of-scope `[dropped]` line, a known limit, a
  kit bug), that it goes there and not into a decision brief unless it needs a choice now, that worktree agents list
  entries in their final message for the lead to file, that run leads may add and adding never changes an approved
  spec or plan, and that when a kit tool, guard or hook is wrong, an agent files a `kit-issue`, uses a legitimate
  workaround, and never patches the installed kit or the vendored core.
- R25. The `## Background work` section SHALL stay the first `##` heading after `## Status`
  (`tests/test-core-rules-background.sh`).

**The seed** (IB-12.1, D-3 A)
- R26. THE backlog on the stage branch SHALL hold one entry for each open row of `docs/specs/roadmap-1-0/tasks.md`
  under `## v0.8.0`, `## v0.9.0`, `## v0.10.0`, `## v1.0.0` and `## v1.x` (49 rows on 2026-12-08), each with source
  `roadmap-1-0 <row id>`, target its milestone, and size from the row in plan.md's Task index. Its kind is `idea` for
  an `IA-` or `IB-` row, `limit` for a row about a known limit, and `follow-up` otherwise.
- R27. Each of those rows in the roadmap's tasks.md SHALL end with ` (B-<n>)`, naming its entry; nothing else in the
  roadmap changes.
- R28. THE backlog SHALL also hold: campaign D-7 A's two entries (a planner and `--check` flag for a task owning a
  locked test or a pinned source; v0.8.0's bounded locked edit for recomputed sum lines); `/triage` (D-5 B, target
  v0.8.0); this spec's out-of-scope items that are real work (see "Out of scope", each marked *entry*); one entry to
  reconcile the 32 unticked v0.6.1 and v0.6.2 rows against CHANGELOG.md; and each item of
  `docs/proposals/core-0-4-0-followups.md` and `docs/proposals/capability-slots-followups.md` that is neither fixed nor
  already a roadmap row.
- R29. Each follow-ups file SHALL gain a line under its title naming, per item, its B-id, its roadmap row, or "fixed in
  <where>".

**Tests, docs and limits**
- R30. Every locked test SHALL pass unchanged, with no locked edit (pre-scan below). No file under `agents/`,
  `skills/`, `templates/`, `hooks/`, `lib/install/` or `tests/fixtures/` SHALL change, and no adapter key is added.
- R31. New tests go in new files (mode 100755, shellcheck clean under 0.11 from the repo root, no run of twelve digits,
  no git history needed), calling the core by path, on both mock kits (`tests/mocks/web` with `docs/specs`,
  `tests/mocks/workspace` with `specs`).
- R32. `bin/kit-status`'s header SHALL list the `backlog` verbs, and AGENTS.md's `kit-status` `--help` range SHALL
  match the new header (`tests/test-status-all.sh` R34).
- R33. `docs/specs/core-0-7-0-backlog/release-notes.md` SHALL hold the CHANGELOG lines for S4: the backlog, its
  commands, the export, the report and check-in sections, the CORE-RULES section, `--check`'s new lines, and the seed;
  and its "Test files" list SHALL match `git diff main --name-only -- tests/` after the review's fix round (S2b's
  journal lesson).
- R34. WHEN S3's own review leaves a confirmed finding unfixed, or drops a candidate as out of scope, THE lead SHALL
  file it with `kit-status backlog add`, not as a decision brief; a brief is only for a choice someone must make now
  (campaign S3 exit criterion 2).

## Locked-file pre-scan (campaign D-7 A)

Checked 2026-12-08, against main at 1d63831:
- `tests/fixtures/render-0.4.0.sha256` pins every `agents/*.md` and `skills/*/SKILL.md` render
  (`tests/test-kit-info-render-stack.sh:234-256`). Nothing here changes those files: the reviewer, Hawthorne, Moab and
  ship texts keep their wording, and CORE-RULES carries the rule (R24). Changing them is an *entry* (Out of scope).
- `tests/fixtures/kit-info-defaults.tsv` lists every adapter key (`tests/test-kit-info.sh:22-25`): no key is added.
- `tests/test-hawthorne-fold-report.sh` pins the morning report's `## Morning actions` section byte for byte
  (`tests/fixtures/morning-actions-0.4.0.txt`). R22's section comes before it, so that section is unchanged.
- `tests/test-kit-info-bug-report.sh` pins `report_scrub`'s output: the export calls it and doesn't change it.
- `tests/test-core-rules-background.sh` pins `## Background work` as the first heading after `## Status`: R24 puts
  `## Backlog` last.
- `tests/fixtures/status-check-ws-0.4.0.txt` pins `--check`'s output on the workspace mock, which has no backlog file:
  R20 adds nothing there.
- `tests/fixtures/hawthorne-overlay-0.5.0.txt` pins the run's needed rules (`lib/hawthorne/overlay.sh:126-141`): no
  rule is added. A run executes `kit-status backlog add` in the sandbox with no rule, as it does `kit-status set`
  (fixture line 26). An allow rule for it is an *entry*.
- The planner re-runs this pre-scan against the night's base, and lists each locked file a task's verify reads.

## Packages

One package, the core. Changes: `bin/kit-status` (dispatch, header), a new `lib/status/backlog.sh`,
`lib/status/check.sh` (R20), `lib/hawthorne/session.sh` (R21), `lib/hawthorne/report.sh` (R22), `lib/moab/checkin.sh`
(R23), `rules/CORE-RULES.md` (R24), `AGENTS.md` (R32 and a backlog line in the kit-status section), `README.md` (the
command list), the new `<SPECS_DIR>/backlog.md` of this repo (`docs/specs/backlog.md`), the roadmap's `tasks.md` (R27),
the two follow-ups files (R29), new test files, and this spec's `release-notes.md`.

Must not change: `agents/`, `skills/`, `templates/`, `hooks/`, `lib/install/`, `tools/`, `lib/hawthorne/policy.sh`, `lib/hawthorne/overlay.sh`,
`lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`, the mocks, `tests/fixtures/`, every existing test file, and
`CHANGELOG.md` and `VERSION` (S4 writes those).

## Out of scope

Each item marked *entry* is filed in the backlog by the seed (R28), so it isn't lost.
- `/triage`, the skill that researches a batch of entries and sends the user's picks to `/spec` (D-5 B). *entry*,
  target v0.8.0.
- Naming the backlog in the pinned texts: the reviewer's step 8, Hawthorne's "anything else in a subagent's output",
  Moab's "Still open" and the ship skill's review step. Each needs its render sums, a locked edit. *entry*.
- Recording kit issues automatically from `hawthorne halt verify-broken`, `task fail --infra`, `gate.log` and Moab
  `quirk` lines, with counts in the report and the check-in (INBOX-2 item 9, step 3). *entry*.
- Collecting exports across repos into the core's `docs/proposals/` (item 9, step 4), and turning each fixed kit issue
  into a test case (step 5). *entry*.
- `moab close` splitting "later task" lessons into the backlog (item 12, step 3). *entry*.
- Reconciling the 32 unticked v0.6.1 and v0.6.2 roadmap rows (D-3 A). *entry*.
- An overlay allow rule for `kit-status backlog add` (changes the locked `hawthorne-overlay-0.5.0.txt`). *entry*.
- A backlog line on the `kit-status` screen and in `--report`.
- IB-11 (ideation), FB-6 (kit patches in project repos) and every v0.8.0 or later row: they're in the backlog after
  the seed, as entries.
- CHANGELOG.md, VERSION and MIGRATION.md: release-0-7-0 (S4) writes them from R33's notes. MIGRATION needs no key row.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, and the plan approved at Wednesday's check-in | 2026-12-09 |
| M2 | S3 merged: the backlog and its seed are on main | 2026-12-10 |
