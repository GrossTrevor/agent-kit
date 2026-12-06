# core-0-7-0-status: v0.7.0's kit-status rows, and three kit-info additions

The v0.7.0 rows repo D-9 A picked for this spec: the kit-status rows of the 0.4.0 plan's tiers 2 and 3 (C-26, C-35 to
C-38, C-45 to C-47) and repo D-8 A's RD-4, RD-6 and RD-7.2. The rest of v0.7.0 (IB-7, IB-5, IB-12, FB-6, IA-3) gets
its own specs, and cutting the release is a separate small spec (roadmap REL-0.7.0), as for 0.4.0 to 0.6.2.

**Status:** draft, 2026-12-06, for the user's approval.

**Open decisions** (briefs in `docs/proposals/core-0-7-0-status-D-*.md`, linted with `dec_lint`; the hand-off's action
script files them into this spec's decisions.md):
- **D-1:** RD-6: should `kit-info bug-report` run the failing command, or only read its output? Blocks T19, T20.
- **D-2:** the target date for this spec's one milestone. Blocks spec approval.

The spec is written to each recommendation (D-1 A, D-2 A).

**Already decided:**
- repo D-9 A: this spec's scope.
- repo D-8 A: RD-4, RD-6 and RD-7.2 land in 0.7.0, a minor release, since they add a key and two commands (roadmap R2).
- repo D-4 A: `REPO_CONFIG_EDIT` (default: the first `REPO_CONFIG` entry), used by both helpers, plus one line in
  ADAPTER.md's "Approved config". Its test case goes in a new file (`tests/test-kit-info.sh` is locked).
- repo D-6 A: `kit-info bug-report` writes a scrubbed report to `.agent/bug-reports/<ts>.md`, ending with a line asking
  the user to read it before carrying it to another machine. D-1 here settles only what `--cmd` does.
- repo D-7 A: `kit-info notify-test` sends one fixed test line and prints the exit code.

## Context

**The problem.** kit-status gets several things wrong or leaves them unseen, each found while running the pipeline on
real specs (0.4.0 plan, tiers 2 and 3):
- A planner whose task ids don't match tasks.md's numbering (`2.1`, `2.2`) loses every ticked box (C-26).
- Answering the decision a task was blocked on leaves the task blocked, a Hawthorne run imports a hand-blocked task as
  ready to start, and `hawthorne questions` doesn't list either (C-35).
- The repo decision log (`docs/specs/decisions.md`) is only visible through `decision list repo`: the screen, the
  session-start line, `--check` and the report never show it (C-36).
- A bugfix spec (`bugfix.md`, which `/spec` writes for bugs) reads "finish writing the spec" forever, and a spec with no
  status file shows nothing but "has a spec but no status file yet" (C-37).
- `READY — <qualifier>` (verified, with a human step left) shows only in the detail view (C-38).
- Forecasts count weekends as working days (C-45).
- Milestones are only done when the user marks them, and a hand-blocked task doesn't put one at risk (C-46).
- Finished specs can't be listed, and the report doesn't say an open pull request needs reviewers (C-47).

Separately, from repo D-4, D-6 and D-7: the core's "edit this file" hints point at the first `REPO_CONFIG` entry,
which a kit may not let the user approve (the work kit's approval loop, RD-4); bugs from other machines arrive as raw
terminal pastes holding machine names and paths (RD-6); and there's no way to test a notifier without starting a run
(RD-7.2).

**Who it's for:** anyone who reads kit-status (the user at session start, a lead deciding what's next, a manager
reading `--report`), Hawthorne runs, and kits whose config approval or notifier differs from the defaults.

**Why now:** v0.7.0 is "start work safely, and track what's left" (roadmap plan.md). These rows are small and separate,
and nothing else is in flight (repo D-9).

**Sources** (read on main at `bb48c55`, 2026-12-06):
- `~/kits/core-0.4.0-plan.md`, rows C-26 (`:556`), C-35 to C-38 (`:565-568`) and C-45 to C-47 (`:580-582`);
- `docs/specs/roadmap-1-0/plan.md:140-152`, and roadmap R2 (minor releases add keys with a default that keeps the
  previous behaviour);
- repo decisions D-4, D-6, D-7, D-8 and D-9 (`docs/specs/decisions.md`);
- the code: `lib/status/`, `lib/hawthorne/run.sh:279-303,404-422`, `lib/hawthorne/session.sh:19-54`,
  `bin/kit-info:517-528`, `lib/slots.sh:118`, `lib/common.sh:147`.

## Requirements

### New adapter keys (C-36, C-45, RD-4)

- R1. THE core SHALL add three adapter keys, each defaulting to 0.6.2's behaviour (roadmap R2): `REPO_CONFIG_EDIT`
  (empty: the first `REPO_CONFIG` entry), `REPO_DECISIONS_FILE` (empty: `<specs dir>/decisions.md`, the specs dir as
  `kc_specs_dir` reads it) and `FORECAST_WORKDAYS` (empty: calendar days). Each SHALL have an ADAPTER.md row, a case in
  a new test file, a value in `tests/mocks/web/kit/adapter.conf` (an addition), and exactly one row in MIGRATION.md's
  "New adapter keys" table, with its default as `(none; <note>)`, a layer and what a kit does (the locked
  `tests/test-migration.sh`, R52, fails `tests/run.sh` without it). None is an `AGENT_*` or `SKILL_*` key, so
  "Renamed commands" gets no row.
- R2. IF `REPO_CONFIG_EDIT` is set and isn't one of the `REPO_CONFIG` entries, or `FORECAST_WORKDAYS` doesn't parse
  (R19), or `REPO_DECISIONS_FILE` is absolute or holds `..` THEN `kit-info health` SHALL FAIL `adapter` naming the key,
  and every command that reads it SHALL use the key's default instead.

### Config edit hints (RD-4, repo D-4 A)

- R3. WHEN the core names the file a user should edit to set a repo key (`kc_config_name`, `ks__repo_cfg`, and every
  message built on them: slot fixes, the /onboard brief, base-branch errors, report warnings) THE core SHALL name
  `REPO_CONFIG_EDIT` when it is set and valid, else the first `REPO_CONFIG` entry. Both helpers SHALL call one function.
- R4. ADAPTER.md's "Approved config" SHALL say that a kit whose `kit_config_file` can answer 2 for a file must offer a
  way to approve that file, and that a kit which approves only some of its `REPO_CONFIG` files sets `REPO_CONFIG_EDIT`
  to one it approves.

### tasks.md items per task (C-26)

- R5. WHERE plan.md's `## Task index` header has a column named `tasks.md` (any case) as its last column, after `goal`,
  THE `sync` SHALL read that column as the tasks.md items each task covers (`2.1, 2.2`, `T3`, `C-26`; `-` or empty for
  none), each item normalised as tasks.md's boxes are (`2.1` and `T2.1` name the same box). It SHALL refuse an item
  that isn't a box id's shape, naming the task, and a header whose `tasks.md` column comes before `goal`. Without the
  column, `sync` SHALL read the table as 0.6.2 does, a goal holding `|` included.
- R6. WHEN a task has the column THE view SHALL count it ticked when it lists at least one item and every item it lists
  is ticked, and the detail's "ticked box matches no plan task" note SHALL count the ticked boxes that no task names (by
  the column, or by its id for a task without one).
- R7. WHEN a task's column names an item that isn't a box in tasks.md THE `--check` SHALL report a MISMATCH naming the
  task and the item. Its comparison of plan.md with the status file SHALL include the column, so an edited mapping asks
  for `kit-status sync`.
- R8. The planner's instructions (`agents/planner.md`) SHALL describe the optional column and when to write it: when
  tasks.md's numbering isn't the plan's task ids.

### Blocked tasks (C-35)

- R9. WHEN `decision answer <slug> D-<n>` records `decided`, `deferred-with-default` or `decided-by-hawthorne` THE
  answer SHALL set back every task of `<slug>` that is blocked by hand with a reason whose decision ids (each
  `D-<digits>` in it, as a word) are exactly `D-<n>`: to `in_progress` when it had started, else `pending`, with its
  reason cleared and a history entry (`by: decision`), and SHALL print `Unblocked by the answer: <ids>`. A reason that
  names another decision as well, or none, SHALL leave the task, and the "Marked blocked by hand" line, as in 0.6.2.
  A `superseded` answer and an answer in the repo log SHALL unblock nothing.
- R10. WHEN `hawthorne init` imports a task that is blocked by hand (status `blocked`, no open decision waiting) THE run
  SHALL park it with kind `hand` and its reason as what it waits on, and the morning report SHALL give the reason
  ("blocked before the run: <reason>"). Today it is imported as pending, so a run can start it.
- R11. WHEN `hawthorne questions <slug>` runs THE output SHALL also list, for each spec, the tasks plan.md gives no
  verify command (as `hw_plan_verifies` reads it) and the tasks already blocked or waiting on a decision, with why.

### The repo decision log (C-36)

- R12. THE `repo` log SHALL be `REPO_DECISIONS_FILE` (relative to the main checkout) when it is set and valid, else
  `<specs dir>/decisions.md`. Every reader and writer of the repo log (`decision add|answer|list|show`, `list --all`,
  `hawthorne questions`, the screen, `--line`, `--check`, `--report`) SHALL use that one path.
- R13. WHEN the repo log has open entries THE screen SHALL show `repo decisions: <n> open, waiting on you: <ids>` after
  its header (with `get D-<n> answered by <who>` for an `[ask:]` entry), and the repo `--line` SHALL add
  ` · repo: <n> decision(s) waiting on you (/decide repo)` after its prefix. The prefix's count SHALL stay the specs'
  count, so `<n> active specs · <n> decisions waiting on you` reads as in 0.6.2. With no active spec, the screen and
  `--line` (also with `--quiet-if-none`) SHALL still show the repo line when the repo log has entries waiting on the user.
- R14. THE whole-repo `--check` SHALL check the repo log as it checks a spec's: a valid status on each entry, a recorded
  answer on a decided one, a default on a deferred one, no two entries with one id. Its findings are under `repo`.
- R15. THE `--report` SHALL list the repo log's open entries under "Decisions or help needed" as
  `Across the project: <question>`, and the entries decided in the period under "Done", worded as a spec's are.

### Spec shapes (C-37)

- R16. WHERE a spec has `bugfix.md` and no `requirements.md` THE kit-status SHALL read bugfix.md as its requirements:
  for the next action (a drafting spec with bugfix.md, design.md and tasks.md waits on the user's approval), for
  `--check`'s "requirements.md isn't there" mismatch, and for `sync`'s title and `## Milestones`.
- R17. WHEN `kit-status <slug>` or `kit-status <slug> --line` names a spec that has a directory but no status file THE
  output SHALL give its tasks.md progress (`<ticked>/<total> boxes ticked in tasks.md`, or `no tasks.md`) and the next
  step, `kit-status init <slug> && kit-status sync <slug>`, and exit 0. `--json` SHALL refuse as in 0.6.2: Hawthorne
  and Moab read that refusal as "not tracked". The screen's `Specs with no status file:` line SHALL stay as it is.

### The evidence qualifier (C-38)

- R18. WHEN the evidence file's first line is `READY` followed by a dash (`—`, `–`, `-` or `--`, with spaces) and a
  qualifier, and the phase is `verified`, `handoff` or `pr-open`, THE spec's `--line` and its screen block SHALL add
  `READY — <qualifier>`, and `--report` SHALL add `<title>: verified, with a caveat: <qualifier>` to its risks. A plain
  `READY` SHALL add nothing.

### Working-day forecasts (C-45)

- R19. `FORECAST_WORKDAYS` SHALL take day names (`mon` to `sun`, any case), single or as ranges, comma-separated:
  `mon-fri`, `sun-thu`, `mon,tue,thu`, `fri-mon` (wrapping). It SHALL name at least one day.
- R20. WHERE `FORECAST_WORKDAYS` is set THE forecast SHALL count only those days: in the span the pace divides by, and
  in the days added to today for a milestone's estimate, which SHALL fall on a working day. The forecast basis SHALL say
  `working days (<value>)`. Unset, every number and note SHALL be 0.6.2's.
- R21. [PROPERTY] For every valid `FORECAST_WORKDAYS`, start date and number of days `d` ≥ 1, the estimate SHALL fall on
  a working day, and exactly `d` working days SHALL lie after the start and up to the estimate.

### Milestones done by phase or stage (C-46)

- R22. WHERE requirements.md's `## Milestones` has a fourth column, `done when`, holding a phase name or
  `deployed:<stage>` (`-` or empty for none), THE view SHALL read the milestone as done once the spec's phase is at or
  past that phase (or `<stage>` is in its `deployed` list), dated by the first history entry that reached it, with no
  `mark milestone`. A `mark milestone` date SHALL win. A spec closed without ever reaching the phase SHALL NOT count
  (`closed` counts only for `done when: closed`). `sync` SHALL refuse any other value, naming the milestone. The view
  SHALL compute this and never write it, so a phase corrected back undoes it.
- R23. WHEN a milestone that isn't done has a target and a remaining task blocked by hand (status `blocked`, not only
  waiting on a decision) THE milestone SHALL be `at-risk` (unless its target has passed), and the detail, screen and
  report SHALL name the blocked tasks.
- R24. `--check`'s comparison of requirements.md with the status file SHALL include the `done when` column.

### Finished specs and pull requests (C-47)

- R25. `kit-status --all` SHALL print the screen with the finished specs too (closed, or deployed to every planned
  stage), after the active ones under a `Finished:` heading. Without `--all` the screen SHALL be 0.6.2's.
- R26. WHEN a spec is in `pr-open` THE `--report` SHALL list it under "Decisions or help needed" as
  `<title>: the pull request needs reviewers`.

### Bug reports (RD-6, repo D-6 A, D-1 A)

- R27. `kit-info bug-report [--cmd <text>] [--output-file <file>]` SHALL write `.agent/bug-reports/<UTC timestamp>.md`
  at the top of the checkout it runs in (a linked worktree's own top: an agent there can't write the main checkout),
  holding: the core's and the kit's versions,
  `kit-info health --no-verify`, `kit-info slots`, and, when given, the command's text and its output, read from
  `--output-file` or from stdin when stdin isn't a terminal. It SHALL never run the command (D-1 A).
- R28. Everything in the file SHALL go through the report scrubber (`report_scrub`, with the kit's
  `IDENTIFIER_PATTERNS`), and then the machine's host name (short and full), user name, home directory, and the
  directory name of the kit root and of each repo SHALL be replaced by `[host]`, `[user]`, `[path]` and `[repo]`. IF
  any step of the scrub fails THEN nothing SHALL be written, and the command SHALL exit 2.
- R29. The file SHALL end with a line asking the user to read it before carrying it to another machine. The command
  SHALL print the file's path and the number of values it replaced, and keep `.agent/` out of git as kit-status does.
  Outside any git repo it SHALL exit 2 without writing.

### Notifier test (RD-7.2, repo D-7 A)

- R30. `kit-info notify-test` SHALL resolve the notifier as a heartbeat does (`$HAWTHORNE_NOTIFY`, else `NOTIFY_CMD` on
  PATH), through one lookup that Hawthorne's heartbeat, `kit-info health` and this command share. It SHALL send one
  line of ADAPTER.md's pinned heartbeat shape, `{"message":"hawthorne: 0/0 tasks done, 0 parked, running","cwd":"/hawthorne"}`,
  with the heartbeat's timeout (20 s, or `HW_NOTIFY_SECS` as for a heartbeat), and print one of `sent (exit 0)`,
  `not sent: exited <n>`, `not sent: timed out after <secs> s` or `not sent: <why the notifier didn't resolve>`. It
  SHALL exit 0 only when sent.

### Every row

- R31. [PROPERTY] For every `## Task index` without a `tasks.md` column (generated: ids, sizes, deps, milestones, and
  goals holding `|`, backticks and odd spacing), `sync` SHALL import the same tasks as 0.6.2's parse, kept as a fixture
  in the test so it needs no git history.
- R32. [PROPERTY] For every hand-blocked task whose reason names any decision id other than the answered one (alone or
  with it), or none, an answer SHALL leave the task blocked with its reason unchanged.
- R33. With none of the new inputs present (no `tasks.md` or `done when` column, the three keys unset, no repo log,
  no `READY —` qualifier, no `--all`), every kit-status, Hawthorne and kit-info output SHALL be 0.6.2's, except the
  six behaviour changes R9, R10, R11, R17, R23 and R26 make by design (D-3 A), which the release notes name. Every
  locked test SHALL pass unchanged (AGENTS.md, D-1 and R45); new cases go in new test files, on both mocks.
- R34. `bin/kit-status` and `bin/kit-info` SHALL list the new flag and subcommands in their header comments, and
  AGENTS.md's `--help` line ranges SHALL match the new headers.

## What changes, and what must not

**Changes:** `lib/status/` (store, write, check, decisions, render, report and the three jq files), `bin/kit-status`,
`bin/kit-info`, `lib/adapter.sh` (the three keys), `lib/common.sh` and `lib/slots.sh` (the edit hint), `lib/redact.sh`
(the scrubber, shared), a new `lib/notify.sh` (the one notifier lookup), `lib/hawthorne/run.sh` (init and questions),
`lib/hawthorne/report.sh` (the `hand` park kind), `lib/hawthorne/session.sh` (calls `lib/notify.sh`; the heartbeat's
behaviour is unchanged), `agents/planner.md`, the `status`, `hawthorne` and `decide` skills where they describe what
changed, ADAPTER.md, AGENTS.md (help ranges), `tests/mocks/web/kit/adapter.conf` (additions), and new test files.

**Must not change:** the guards and hooks (`hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh`,
`lib/hawthorne/policy.sh`), the installer and enable (`tools/`, `lib/install/`), agent-verify (`bin/agent-verify`,
`lib/verify/`, `lib/stacks/`), Moab (`lib/moab/`), the status file's `schema` (stays 1; the new fields are optional),
and every locked test file. No row here is "+1 review".

## Out of scope

- v0.7.0's other rows: IB-7, IB-5, IB-12 (with IB-12.1), FB-6 and IA-3, each its own spec; and REL-0.7.0.
- Working days in Moab's campaign forecast (`lib/moab/view.jq`).
- Unblocking tasks from a repo-log answer, or from a reason that names the decision in other words.
- Writing an auto-done milestone's date into the status file (R22 computes it).
- Running the failing command for a bug report (D-1 A), and any upload or sending of the report.
- A new heartbeat state for the notifier test: it uses the pinned shape, so a kit's notifier that checks the wording
  passes it.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | The status rows and the kit-info additions merged to main | 2026-12-09 |

M1's target is the roadmap's date for all of v0.7.0 (D-2 A). This spec is about 13 of v0.7.0's 25 or so points, and
IB-7, IB-5, IB-12 and the release also need to fit before that date, so `kit-status` will likely show v0.7.0 at risk.
