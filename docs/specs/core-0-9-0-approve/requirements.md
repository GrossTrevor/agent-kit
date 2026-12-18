# core-0-9-0-approve: the approved overlay copy and per-session checkpoints

Stage S2 of the campaign `docs/specs/core-0-9-0/campaign.md`: C-32 and C-39 from the roadmap (backlog B-16, B-19).
C-32 changes what a run runs under and what its gate answers from, so it is +1 review: its fix round gets its own
review before the merge. It builds on core-0-9-0-overlay (S1 and S1b), which must be merged first.

Decisions, in `decisions.md`, none open:
- D-1 A: `start` and `resume` write the approved copy under `~/.local/state`.
- D-2 A: `resume` refuses a changed overlay without `--new-overlay`.
- D-3 A: a checkpoint counts tasks that ended done or parked, and moab passes the flag on.
- D-4 A: one checkpoint condition, shared by `hawthorne next` and the supervisor (R21).
- D-5 A: the user adds `HAWTHORNE_APPROVED` to the `unset` list in `tests/lib.sh:10`, in tonight's locked-edit commit.

## Context

A Hawthorne run works all night under an overlay the user approved at prep: `.agent/hawthorne/settings.json`, one
file per repo. Approval records a hash of the overlay and the run's scope in the run file
(`lib/hawthorne/overlay.sh` `cmd_approve`, `hw_approval_hash`), and `start` and `resume` re-check it
(`hw_check_approved`). Two gaps remain, both from the 0.4.0 plan:

- **C-32 (HAW-36, HAW-37).** After `start`, nothing checks the overlay again. Each lead session is launched with
  `--settings .agent/hawthorne/settings.json` (`lib/hawthorne/session.sh` `hw_segment`), and the gate hook answers
  permission prompts from the allow list in that same live file (`hooks/hawthorne-gate.sh:31`). The only thing that
  keeps the lead from widening its own allow list is the run guard's text match on the path
  (`lib/hawthorne/policy.sh:126`), and a command that writes the file without one of the matched verbs (an
  interpreter's `open(..., 'w')`, for one) gets past it. The 0.4.0 plan's fix: approval stores a private copy outside
  the workspace, each session runs on the copy, and the approval is re-checked before every session. The plan also
  had `approve` refuse inside Claude Code; roadmap-1-0 D-9 A dropped that, keeping the copy and its re-checks and
  recording in the run file whether `approve` ran inside Claude Code. Starting a run stays the user's.
- **C-39 (HAW-13).** A long night runs in one lead session until it ends its own turn, so its context fills up with
  every task's hand-offs and every review round. `hawthorne halt context` stops the whole run. The plan's fix:
  `hawthorne start --per-session N`, after which `hawthorne next` returns a checkpoint every N finished tasks and the
  supervisor starts a fresh session. Default: off.

The users are the user, who approves at prep and starts and resumes the run from their own shell, and the night's
lead, which works under the overlay and reads `hawthorne next`.

## Requirements

### C-32 (B-16): the approved copy

- R1. WHEN `hawthorne approve` records an approval, THE run file SHALL hold `.approved.in_claude_code`: `true` when
  `CLAUDECODE` is set and not empty, else `false`. `approve` SHALL NOT refuse on that account (roadmap-1-0 D-9 A).
- R2. WHEN `hawthorne start` or `hawthorne resume` launches a run, THE launcher SHALL print when the approval was
  given and whether it was given inside Claude Code, from `.approved`, before it launches.
- R3. WHEN `hawthorne start` has passed `hw_check_approved`, THE launcher SHALL write the approved copy, a
  byte-for-byte copy of the live overlay, and a record beside it holding the approval hash and the copy's sha256, to
  the run's directory under `~/.local/state/<KIT_NAME>/hawthorne/approved/` (D-1 A; design.md, "The approved copy"),
  with the directories mode 700 and the files mode 600.
- R4. WHEN the launcher has written the copy, THE launcher SHALL recompute the approval hash over the copy (not the
  live file) and the run file, AND SHALL refuse to launch, naming both files, unless that hash equals
  `.approved.sha` and the copy's bytes equal the live overlay's.
- R5. IF the approved copy or its record can't be written or read back THEN THE launcher SHALL refuse to launch,
  naming the path (fail-closed).
- R6. WHEN `hawthorne resume` runs, and the run's approved copy exists, THE launcher SHALL refuse unless the live
  overlay's bytes equal the copy's, naming the fix: `hawthorne resume <run> --new-overlay` (D-2 A).
- R7. WHEN `hawthorne resume --new-overlay` runs, and `hw_check_approved` passes on the live overlay, THE launcher
  SHALL replace the copy and its record from the live overlay as in R3 and R4, AND SHALL print the allow rules the new
  copy adds and removes against the old.
- R8. WHEN `hawthorne resume --budget` changes the approval hash (as it does in 0.8.3), THE launcher SHALL rewrite the
  copy's record with the new hash.
- R9. WHEN `hawthorne resume` runs, and the run has no approved copy (a run started before 0.9.0, or one whose copy
  was removed), THE launcher SHALL write one as `start` does (R3 to R5).
- R10. WHILE a run is going, THE supervisor SHALL launch every lead session with `--settings <the approved copy>`,
  never the live overlay.
- R11. WHEN the supervisor is about to launch a lead session, THE supervisor SHALL check that the copy's sha256
  equals the one in its record, that the record's approval hash equals the run file's `.approved.sha`, and that the
  live overlay's bytes equal the copy's.
- R12. IF any check of R11 fails THEN THE supervisor SHALL NOT launch the session, AND SHALL stop the run with stop
  reason `other` and a `stop_detail` naming the check that failed, AND the morning report SHALL show it as it shows any
  stop (no new stop reason: there are still 12).
- R13. WHEN the supervisor launches a lead session, THE supervisor SHALL pass the copy's absolute path to Claude Code
  in `HAWTHORNE_APPROVED`, so the hooks inherit it.
- R14. WHILE `HAWTHORNE_APPROVED` is set, THE gate hook SHALL read the allow list and the overlay's other settings
  from that file only, AND IF that file can't be read or isn't a JSON object THEN SHALL deny every request, saying
  why. WHILE `HAWTHORNE_APPROVED` is unset, THE gate SHALL read the live overlay exactly as 0.8.3 does.
- R15. [PROPERTY] For any sequence of writes to the live overlay made after `start` and before a session launch, the
  allow list the session runs under and the one the gate answers from SHALL be the approved one, or the run SHALL stop
  before that session (R12).
- R16. THE run's controls SHALL keep refusing `hawthorne approve`, `start`, `resume` and `overlay` overnight
  (`lib/hawthorne/policy.sh:122`), unchanged.

### C-39 (B-19): per-session checkpoints

- R17. THE commands `hawthorne start` and `hawthorne resume` SHALL take `--per-session N`, N a whole number. On
  `start`, N SHALL be 1 or more; on `resume`, 0 SHALL turn checkpoints off. The value SHALL be stored in the run file
  as `.per_session` (null when off). Without the flag, `start` leaves it off and `resume` keeps the stored value.
- R18. WHEN the supervisor launches a lead session, THE supervisor SHALL record in the run file how many of the run's
  tasks were finished at that moment. A task counts as finished when its status is `done` or `parked` (D-3 A).
- R19. WHILE `.per_session` is N and a lead session is going, WHEN `hawthorne next` would return a `task` or a `spec`
  action, and N or more tasks have been finished since that session launched, THE command SHALL instead return
  `{"action": "checkpoint", "finished": <count>, "then": "<what to do>"}`, the `then` text telling the lead to commit
  what passed and end its turn.
- R20. A `stop` SHALL take precedence over a checkpoint: WHEN `hawthorne next` would stop, it SHALL return the stop.
- R21. WHEN a lead session ends at a checkpoint (R19's condition met by that session, read by the supervisor from
  `.finished_at_launch` through the same definition `hawthorne next` uses, D-4 A) and `hawthorne next` doesn't stop,
  THE supervisor SHALL launch a fresh lead
  session (R10 to R13 first), add a note to the run file that it checkpointed after <count> tasks, and SHALL NOT count
  it towards the three stalls that stop a run.
- R22. WHILE `.per_session` is null, `hawthorne next` and the supervisor SHALL behave exactly as in 0.8.3.
- R23. WHEN `hawthorne next` runs with no lead session going (no `segment_started`), THE command SHALL NOT return a
  checkpoint.
- R24. THE hawthorne skill SHALL tell the lead what to do on `checkpoint` (design.md, "Locked edits": a pinned text the
  user applies with its sums at the check-in before the stage).
- R25. THE commands `moab start` and `moab resume` SHALL pass `--per-session N` through to `hawthorne start` and
  `resume`, and `moab resume` SHALL pass `--new-overlay` through to `hawthorne resume` (D-3 A).

### Both

- R26. THE `--help` of `bin/hawthorne` and `bin/moab` SHALL list the new flags, on the lines they already have (the
  `sed -n` ranges in AGENTS.md stay the same).
- R27. `release-notes.md` SHALL list the behaviour changes, the approved copy's path, the new flags, MIGRATION.md's
  lines and the known limits.
- R28. With no new flag given, every locked test SHALL pass unchanged, apart from the locked edits the user makes at
  the check-in (design.md, "Locked edits").

## What changes, and what must not

Changes: `lib/hawthorne/overlay.sh` (`cmd_approve`, new copy functions), `lib/hawthorne/session.sh` (`cmd_start`,
`cmd_resume`, `hw_segment`, `hw_supervise`), `lib/hawthorne/run.sh` (`cmd_next`), `hooks/hawthorne-gate.sh`,
`bin/hawthorne` and `bin/moab` (help lines only), `lib/moab/stage.sh` (`cmd_start`, `cmd_resume`), `MIGRATION.md`,
new test files, and `skills/hawthorne/SKILL.md` through the user's locked edit only.

Must not change: the overlay's contents and its lint, the run guard (`hooks/hawthorne-guard.sh`) and
`lib/hawthorne/policy.sh`, the 12 stop reasons, the approval hash's inputs, the morning report's code (S4 owns
`lib/hawthorne/report.sh`), any adapter key, and any locked test, fixture or pinned source except as "Locked edits"
names.

## Out of scope

- Refusing `approve` inside Claude Code (roadmap-1-0 D-9 A).
- Removing old approved copies. They are small; `kit-info tidy` could list them later (a backlog entry).
- Checking that the user's sandbox write list doesn't reach `~/.local/state/<KIT_NAME>/` (a known limit; design.md).
- Turning `hawthorne halt context` into a checkpoint, and checkpoints counted in time or spend rather than tasks.
- The morning report showing checkpoints or the approval's origin (S4 may add it).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, the skill's locked edit in on the stage branch | 2026-12-18 |
| M2 | S2 merged on main after its reviews | 2026-12-20 |

M1 is tonight's night (core-0-9-0 check-in, 2026-12-18: S2 in order). M2 leaves a day for C-32's fix rounds by day,
as core-0-9-0-overlay's D-2 B did; S3 and S4 depend on S2, so a later M2 moves them too.
