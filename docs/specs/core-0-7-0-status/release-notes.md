# core-0-7-0-status: release notes

The CHANGELOG lines for release-0-7-0 (which owns CHANGELOG.md, VERSION, README.md and MIGRATION.md's 0.6.2 to 0.7.0
section), the new test files, the user's locked edits, the user's steps and the known limits. Built from the
requirements (R1 to R34), the decisions D-1 to D-7 (`kit-status decision list core-0-7-0-status`) and the merged
`feat(Tn)` commits of this spec.

## CHANGELOG lines

A minor release (repo D-8 A, roadmap R2): it adds three adapter keys, each defaulting to 0.6.2's behaviour, a
`kit-status --all` flag and two `kit-info` commands. With none of the new inputs present, every output is 0.6.2's
except the six behaviour changes listed first (R33, D-3 A).

**Behaviour changes with no new input** (D-3 A: each row states its change, and no locked test pins the old output)
- **R9: answering a decision unblocks the task waiting on it.** `kit-status decision answer <slug> D-<n>` with
  `decided`, `deferred-with-default` or `decided-by-hawthorne` sets back every task of the spec that is blocked by hand
  with a reason naming exactly `D-<n>` and no other decision: to `in_progress` if it had started, else `pending`, with
  its reason cleared and a history entry (`by: decision`). It prints `Unblocked by the answer: <ids>`. A reason naming
  another decision as well, or none, leaves the task blocked, and the "Marked blocked by hand" line lists it as before.
  A `superseded` answer and an answer in the repo log unblock nothing.
- **R10: a Hawthorne run parks a task that was blocked by hand before it started** (park kind `hand`), instead of
  importing it as ready. The morning report says "it was blocked before the run: <reason>".
- **R11: `hawthorne questions` lists two more things per spec:** the tasks plan.md gives no verify command, and the
  tasks already blocked by hand or waiting on a decision, with why.
- **R17: `kit-status <slug>` and `kit-status <slug> --line` for a spec with a directory but no status file** give its
  tasks.md progress (`<ticked>/<total> boxes ticked in tasks.md`, or `no tasks.md`) and the next step
  (`kit-status init <slug> && kit-status sync <slug>`), and **exit 0, not 2**. `--json` still refuses (exit 2), so
  Hawthorne and Moab read such a spec as untracked, as before.
- **R23: a milestone with a target and a remaining task blocked by hand is `at-risk`** (unless its target has passed),
  and the detail, screen and report name the blocked tasks: `at risk: blocked by hand (T4, T7)`.
- **R26: `kit-status --report` lists a spec in `pr-open`** under "Decisions or help needed" as
  `<title>: the pull request needs reviewers`.

**New adapter keys** (R1, R2; each has an ADAPTER.md row, a MIGRATION.md "New adapter keys" row and a value in the
web mock; none is an `AGENT_*` or `SKILL_*` key)
- `REPO_CONFIG_EDIT` (default: the first `REPO_CONFIG` entry): the `REPO_CONFIG` file the core's "edit this file"
  hints name (slot fixes, the /onboard brief, base-branch errors, report warnings), for a kit that approves only some
  of its config files (RD-4, repo D-4 A). ADAPTER.md's "Approved config" says such a kit sets it (R4).
- `REPO_DECISIONS_FILE` (default: `<SPECS_DIR>/decisions.md`): where the repo decision log lives, relative to the main
  checkout. Every reader and writer of the `repo` log uses it (R12).
- `FORECAST_WORKDAYS` (default: every day counts): the days kit-status forecasts count, as day names, ranges and
  commas (`mon-fri`, `sun-thu`, `fri-mon` wraps). The forecast basis then says `working days (<value>)`, and a
  milestone's estimate falls on a working day (R19 to R21).
- An invalid value (`REPO_CONFIG_EDIT` that isn't a `REPO_CONFIG` entry, a `FORECAST_WORKDAYS` that doesn't parse, a
  `REPO_DECISIONS_FILE` that is absolute or holds `..`) FAILs `kit-info health` `adapter` naming the key, and every
  command that reads it uses the default.

**New commands**
- `kit-status --all` (R25): the screen with the finished specs too (closed, or deployed to every planned stage), after
  the active ones under a `Finished:` heading. Without `--all` the screen is 0.6.2's.
- `kit-info bug-report [--cmd <text>] [--output-file <file>]` (R27 to R29, RD-6, repo D-6 A): writes
  `.agent/bug-reports/<UTC timestamp>.md` (mode 600) at the top of the checkout it runs in, holding the core's and the
  kit's versions, `kit-info health --no-verify`, `kit-info slots`, and, when given, the command's text and its output
  (from `--output-file`, or from stdin when stdin isn't a terminal). **It never runs `--cmd`** (D-1 A): the text is
  only recorded. Everything goes through the report scrubber with the kit's `IDENTIFIER_PATTERNS`, then the host name,
  user name, home and core directories, and repo directory names become `[host]`, `[user]`, `[path]` and `[repo]`. If any step of
  the scrub fails, nothing is written and it exits 2; outside a git repo it exits 2. It prints the file's path and the
  number of values replaced, and the file ends with a line asking the user to read it before carrying it to another
  machine.
- `kit-info notify-test` (R30, RD-7.2, repo D-7 A): resolves the notifier as a heartbeat does (`$HAWTHORNE_NOTIFY`,
  else `NOTIFY_CMD` on PATH), sends ADAPTER.md's pinned heartbeat line
  `{"message":"hawthorne: 0/0 tasks done, 0 parked, running","cwd":"/hawthorne"}` with the heartbeat's timeout (20 s,
  or `HW_NOTIFY_SECS`), and prints `sent (exit 0)`, `not sent: exited <n>`, `not sent: timed out after <secs> s` or
  `not sent: <why it didn't resolve>` (`no notifier set` when there is none), on one line, with the notifier's own
  output dropped. It exits 0 when sent and 1 otherwise. The heartbeat, `kit-info health` and this command now share one
  notifier lookup (`lib/notify.sh`); the heartbeat's timeout, notes and messages, and health's wording, are 0.6.2's.

**New optional inputs**
- **A `tasks.md` column in plan.md's Task index** (R5 to R8, C-26), as the last column after `goal`: the tasks.md
  items each task covers (`2.1, 2.2`, `T3`). `sync` reads it, the view counts a task's box ticked when every item it
  lists is ticked, and `--check` reports an item that isn't a box. Without the column, the table reads as in 0.6.2,
  a goal holding `|` included. The planner agent says when to write it: when tasks.md's numbering isn't the plan's.
- **A `done when` column in requirements.md's Milestones** (R22, R24, C-46): a fourth column headed `done when`
  (any case), holding a phase name or `deployed:<stage>`. A fourth column with any other header is ignored, as in 0.6.2.
  The milestone is done once the spec reaches it, dated by the first history entry that did (a redeploy doesn't move
  it), with no `mark milestone` (a `mark milestone` date still wins). The view computes it and never writes it. The
  detail reads `done <date> (phase <p>)` or `(stage <s>)` (D-6 A), and `--json` gives `done_by` only for a milestone
  with a `done when` value. `sync` refuses any other value, naming the milestone.
- **`bugfix.md` read as a spec's requirements** (R16, C-37) when there is no requirements.md: for the next action,
  `--check` and `sync`'s title and milestones.
- **A `READY — <qualifier>` evidence line** (R18, C-38): in `verified`, `handoff` or `pr-open`, the spec's `--line`
  and screen block add `READY — <qualifier>`, and `--report` adds `<title>: verified, with a caveat: <qualifier>` to its
  risks. Plain `READY` adds nothing.
- **The repo decision log on every surface** (R13 to R15, C-36): with open entries, the screen shows
  `repo decisions: <n> open, waiting on you: <ids>` and `--line` adds ` · repo: <n> decision(s) waiting on you
  (/decide repo)`, also with no active spec; `--check` checks the log as a spec's (findings under `repo`); `--report`
  lists its open entries as `Across the project: <question>` and its decided ones under "Done". The prefix's count is
  still the specs' count.

**Docs and skills**
- The status, hawthorne and decide skills describe `--all`, the repo line, the qualifier, done-when milestones, working
  days, the `hand` park kind, the new `questions` sections and an answer's unblock (T23).
- `bin/kit-status`'s and `bin/kit-info`'s headers list the new flag and commands, and AGENTS.md's `--help` ranges match
  (R34). ADAPTER.md's "Notifier" names the shared lookup.

## Test files

New, all mode 100755, shellcheck clean, with no twelve-digit run: `test-kit-info-0-7-0-keys.sh` (T1),
`test-config-edit-hint.sh` (T3), `test-status-tasksmd-column.sh` (T5, with the R31 property: 2000 tables),
`test-status-spec-shapes.sh` (T7), `test-status-ready-qualifier.sh` and `test-status-all.sh` (T9),
`test-status-workdays.sh` (T11, with the R21 property: 5120 triples), `test-status-milestones-auto.sh` (T13),
`test-status-repo-log.sh` (T15), `test-status-answer-unblocks.sh` (T17, with the R32 property: 1000 reasons a mock)
and `test-hawthorne-init-blocked.sh` (T17), `test-kit-info-bug-report.sh` (T19) and `test-kit-info-notify-test.sh`
(T21).

## The user's locked edits

Each made at a check-in, in its own commit naming the decision:
- `tests/fixtures/render-0.4.0.sha256`: the two `agents/planner.md` sums, for T6's `tasks.md` column paragraph (D-5 A),
  and the six `skills/status`, `skills/hawthorne` and `skills/decide` sums, for T23 (campaign core-0-7-0 D-7 A), each
  with its header line.
- `tests/test-kit-info-bug-report.sh` line 273: the corpus email became `ops@example.invalid`, the domain
  `tests/test-clean.sh` allows, so the test's meaning is unchanged (D-7 A).

Every other 0.6.2 test file passes unchanged.

## The user's steps

None beyond release-0-7-0's. A kit that wants the new behaviour sets the keys it needs; with them unset it behaves as
on 0.6.2, apart from the six behaviour changes above.

## Known limits

- design.md §9 writes an auto-done milestone's detail as `(by phase merged)`; the code and the locked test say
  `(phase merged)` (D-6 A). The meaning is the same.
- `kit-info bug-report`'s scrub is pattern-based, like the report's: a machine name or identifier that matches none of
  its patterns and isn't the host, user, home or repo name passes through. A host, user or directory name under three
  characters, and the host name `localhost`, are never replaced (replacing them would mangle ordinary text), so a
  two-letter user name stays in the report. The closing line asks the user to read the file for that reason.
- Piped output is read to its end, and only its last 256 KiB goes in the report, with a note giving the full size.
- `kit-info notify-test` checks that the notifier accepts the line and exits 0, not that a message arrived.
