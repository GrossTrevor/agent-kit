# core-0-9-0-approve: release notes

The CHANGELOG lines and MIGRATION text for release 0.9.0 (S9, which owns CHANGELOG.md, VERSION and README.md), the test
files and the known limits. Built from requirements.md (R1-R28), plan.md's "Defaults taken" and the code on the stage
branch. It closes C-32 (B-16) and C-39 (B-19).

## CHANGELOG lines

A run now works from a private copy of the overlay you approved, checked before every session, and a long night can be
split into several lead sessions. With no new flag, these differ from 0.8.3:
- `start` and `resume` write a file outside the repo, and refuse when they can't.
- `resume` after a re-approval that changed something needs `--new-overlay`.
- A run whose overlay, copy or recorded approval changed stops before its next session.
- `hawthorne start`, `moab start` and `moab resume` refuse a flag they don't know; they ignored it before.

**New: the approved overlay copy (C-32; R1 to R16)**
- `hawthorne approve` records in the run file whether it ran inside Claude Code (`.approved.in_claude_code`). It doesn't
  refuse there. `start` and `resume` print when the approval was given and where.
- `hawthorne start` copies the overlay, byte for byte, to
  `~/.local/state/<KIT_NAME>/hawthorne/approved/<key>/<run>/settings.json`, with a `record.json` beside it that holds the
  approval hash and the copy's sha256. `<key>` is the first 16 hex characters of the sha256 of the main checkout's path.
  The three levels from `approved/` down are mode 700, and the files 600. `XDG_STATE_HOME` isn't read.
- `start` refuses, naming the path, when the copy can't be written or doesn't read back, when `HOME` is empty or not
  absolute, or when a directory from `<KIT_NAME>` down is a symlink.
- Every lead session runs with `--settings` on the copy. Before each one the supervisor checks the copy against its
  record, the record against the run file's approval, and the live overlay against the copy. If a check fails, no
  session starts: the run stops with reason `other`, and the report names the check.
- The gate answers from the copy, whose path it gets in `HAWTHORNE_APPROVED`. While that is set, even to nothing, a file
  that isn't one readable JSON object denies every request. Unset, the gate reads the live overlay, as in 0.8.3.
- `hawthorne resume` refuses when the live overlay or the approval isn't the one in the copy and its record. With
  `--new-overlay` it prints the allow rules added (`+`) and removed (`-`), and takes the approved overlay.
- `hawthorne resume --budget` checks the copy and its record before it adds time, then records the new approval hash. It
  never copies the live overlay again.
- A run with no copy (one started before 0.9.0) gets one at `resume`. When another run of the same repo has a copy, that
  needs `--new-overlay`, which then prints every allow rule as added (D-6 A).
- For a campaign stage, a refused resume names `moab resume <campaign> --new-overlay`.

**Fixed: the supervisor no longer evaluates what the lead wrote (review r1, finding 1)**
- A run's lead can write the files in `.agent/hawthorne/`. The supervisor put the text of `stop.grace`, and of numbers in
  the run file, into bash arithmetic, which runs a command hidden in them, outside the sandbox. 0.8.3 and earlier have
  this too. Now `stop.grace` must be digits, and the supervisor checks each run-file number where it uses it. It also
  resets one that is missing or out of range to a safe default, around each session and before the report. A budget that
  isn't a number becomes 0, which stops the run. The report's own two lines are a known limit, below.

**New: per-session checkpoints (C-39; R17 to R24)**
- `hawthorne start --per-session N` starts a fresh lead session after every N tasks that end done or parked. It is off by
  default. `resume` takes it too: `0` turns it off, and without the flag the run keeps its value.
- Past N, `hawthorne next` answers `{"action": "checkpoint", "finished": <count>, "then": "<what to do>"}` in place of a
  `task` or a `spec`. A stop comes first. With no session going it never answers `checkpoint`.
- The supervisor notes `checkpoint after <n> tasks; starting a fresh session`. A checkpoint never counts towards the three
  stalls that stop a run, and it resets the count.
- The hawthorne skill says what the lead does at a checkpoint.

**Changed: Moab passes the flags on (R25, R26)**
- `moab start` and `moab resume` take `--per-session N`, and `moab resume` takes `--new-overlay`. Hawthorne checks the
  values. When `moab resume` has no stopped stage to continue, it says that the flags weren't used.

## New keys

None. The run file gains `.approved.in_claude_code`, `.per_session` and `.finished_at_launch`. None of the three is part
of the approval hash, whose inputs are unchanged.

## MIGRATION text

Already in MIGRATION.md's `## 0.8.3 to 0.9.0` section: the copy and its path, `--new-overlay`, `--per-session`, and the
refusal of unknown flags. S9 completes that section.

## Test files

From `git diff --name-only main HEAD -- tests/`. New:
- `tests/test-hawthorne-approved-copy.sh`
- `tests/test-hawthorne-approved-copy-sessions.sh`
- `tests/test-hawthorne-per-session.sh`
- `tests/test-hawthorne-resume-budget-record.sh` (the lead's finding on T1: `--budget` recorded a forged approval)
- `tests/test-hawthorne-approve-review-r1-0-9-0.sh` (review r1's findings 1 to 7)
- `tests/test-hawthorne-approve-review-r2-0-9-0.sh` (review r2's findings 1 to 4)
- `tests/test-hawthorne-session-time-0-9-0.sh` (the lead's finding on r1's fix round: it dropped each session's time)
- `tests/test-moab-flags-0-9-0.sh`

The user's locked edits, in 136283e: `tests/fixtures/render-0.4.0.sha256` and `tests/lib.sh` (D-5 A), with
`skills/hawthorne/SKILL.md`.

Check this list against the diff again after any fix round.

## Known limits

- Nothing checks whether the user's own sandbox write list reaches `~/.local/state/<KIT_NAME>/`. If it does, a lead's
  sandboxed command could write the copy and its record (for the backlog).
- Old copies are never removed. Each holds only rule bodies and settings that the repo's `.agent/` holds too (for the
  backlog).
- `--new-overlay` shows the allow rules that changed, not a changed scope, budget or sandbox block.
- A run that stops on a failed check before its first session may finish before `hawthorne start` sees it alive. `start`
  then says that the run didn't start, while the report has the reason. Read from the code, not seen in a test (for the
  backlog).
- A run started by an installed 0.8.3 has no copy until it is resumed under 0.9.0.
- The approved scope (budget, spend cap, delegation, tasks) isn't recomputed before each session, only the overlay is
  compared. The next `resume` refuses a changed scope (review r1, for the backlog).
- A lead that writes a later `.segment_started` into the run file during its session can outlast the time budget, as in
  0.8.3 (for the backlog).
- The morning report (`lib/hawthorne/report.sh:74` and `:311`) still evaluates `.gate_lines_at_start` and
  `.budget_seconds` from the run file. The supervisor resets both just before its report, but a process the lead left
  running can put a command back in between, and it then runs outside the sandbox. `hawthorne report` by hand has no
  reset at all, on any run. report.sh belongs to stage S4, and 0.8.3 has this too (review r1 to r3, for the backlog; fix
  it in S4).
- The supervisor doesn't look for a stop between two lead sessions, so a stop asked for in that pause (5 seconds by
  default) starts one more session. After a checkpoint as after any session, as in 0.8.3 (review r3, for the backlog).
- The run's hooks and supervisor write `gate.log` and other files in `.agent/hawthorne/` through a symlink the lead can
  make, as in 0.8.3 (review r1, for the backlog).
- `--new-overlay`'s diff strips control characters, but not the C1 range (U+0080 to U+009F), which some terminals act on
  (review r2, for the backlog).
- A campaign stage whose time is used up is told to run `hawthorne resume <run> --budget 2h`, which refuses for a stage,
  and `moab resume` has no `--budget`. 0.8.3 does the same (review r2, for the backlog).
- `moab`'s preflight puts `.budget.days` from campaign.json into bash arithmetic (`lib/moab/stage.sh:222`). By reading
  only, and 0.8.3 has it (review r2, for the backlog).
- `start` trusts the approval in the run file it is given. A run file forged overnight under a new id is caught by
  `resume`, not by `start` (for the backlog).
