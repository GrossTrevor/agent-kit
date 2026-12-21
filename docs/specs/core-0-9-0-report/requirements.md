# core-0-9-0-report: the morning report's run notes, wip branches, action scripts, review units and the lead's structured output

Stage S4 of the campaign `docs/specs/core-0-9-0/campaign.md`: roadmap row C-34 (backlog B-18), and backlog B-138, B-74
and B-180. It builds on core-0-9-0-approve (S2, merged), and starts from main. It doesn't need S3
(core-0-9-0-locked), but both change `bin/hawthorne`, `lib/hawthorne/run.sh` and `lib/hawthorne/session.sh`. If S3 is
merged before tonight's start, preflight merges it in; if it's merged after, its PR or this one may need a merge by hand.

B-74 changes the run launcher, so it is +1 review (B-74, AGENTS.md): its fix round gets its own review before the merge.

Decisions, in `decisions.md`:
- D-1 A: with no `--json-schema` in the CLI, the launcher falls back and records `json_schema: off` (R27).
- D-2 A: the user applies the hawthorne skill's text for notes, wip branches and action scripts (a pinned
  source) at S6's check-in, with FB-5's text and one sums update.

## Context

The morning report (`lib/hawthorne/report.sh`) is what the user reads at the check-in. Four gaps:

- **C-34 (B-18), from the core-0.4.0 plan.** The lead has no place to leave facts the user's morning steps need, such
  as a stack's name or a review's id. A parked task's unfinished work is on a branch nobody records. Action scripts the
  night wrote (`ACTIONS_DIR`, CORE-RULES "Copy-ready steps") are in a directory the user has to search for themselves.
  The plan's proposal: `hawthorne spec <slug>` notes with template variables, `task park --branch`, and the report
  listing the night's action scripts.
- **B-138, from a kit's triage.** A kit that splits one spec into several named review units can't name them in the
  morning-actions template. One report told the user to open a stack named after the spec slug in each of three
  packages. The spec's real units had other names, and one was already open. In a workspace the template prints once
  per repo (`report.sh`, `hw_section_actions`), so a kit has no step that belongs to the spec only once.
- **B-74 (roadmap-1-0 D-7 A, IA-6.1's run half).** Lead sessions run as `claude -p` (`lib/hawthorne/session.sh`,
  `hw_segment`), and the supervisor only reads the last result event for limits. It records nothing the lead says about
  why a session ended. Claude Code's `--json-schema` makes that answer structured.
- **B-180 (core-0-9-0-approve reviews r1 to r3).** `report.sh:74` (`gate_lines_at_start`) and `:311` (`budget_seconds`
  and `used_seconds`, through `hw_duration`, `run.sh:71`) put run-file values into bash arithmetic. There an array
  subscript runs a command substitution, outside the sandbox. `hawthorne report` run by hand resets nothing first. It is
  the last known way around C-32's approved copy, and 0.8.3 has it too.

The users are the user, who reads the report and runs its steps; the night's lead, who records notes and wip branches;
and kits, whose template and adapter functions shape the steps.

## Requirements

### Run-file numbers in the report (B-180)

- R1. WHEN the report reads a number from the run file for bash arithmetic THE report SHALL read it through `hw_int`
  (`run.sh`), so a value that isn't 1 to 10 digits counts as 0.
- [PROPERTY] R2. For any run-file value of `gate_lines_at_start`, `budget_seconds` or `used_seconds`, the report SHALL
  run no command the value names, and its output SHALL stay well-formed. The cases include a command substitution in an
  array subscript, and epoch-sized values up to 10 digits.
- R3. WHEN `hw_duration` gets anything but a whole number of seconds THE function SHALL print `?` and run no arithmetic
  on it.

### Run notes (C-34)

- R4. WHEN the lead runs `hawthorne spec <slug> note <KEY> (--text <t> | --text-file <f>)` THE script SHALL record the
  note on that spec in the run file, replacing an earlier note with the same key.
- R5. IF `<KEY>` isn't `[A-Z][A-Z0-9_]{0,31}`, the text is empty or longer than 200 characters after cleaning, the spec
  isn't in the run, or the spec already has 20 other notes, THEN the script SHALL refuse (exit 2), and the run file SHALL
  stay unchanged.
- R6. THE script SHALL clean a note's text before storing it: control characters, C1 characters (U+0080 to U+009F) and
  Unicode direction marks become a space, and newlines are joined into one line.
- R7. WHEN a morning-actions template line names `{{NOTE_<KEY>}}` THE report SHALL put in the note's text: shell-quoted
  (`printf %q`) on a command line, and with quotes, `$`, backquotes and backslashes removed on a `step:` or `note:`
  line, as `{{TITLE}}` is.
- R8. WHEN a template line names a note the spec doesn't have THE report SHALL leave the line out. A line starting
  `{{?NOTE_<KEY>}}` stays only when the note is set, and `{{!NOTE_<KEY>}}` only when it isn't.
- R9. `kit-info render` SHALL accept `{{NOTE_<KEY>}}` and its `?` and `!` forms in a template, and render them as an
  unset note.
- R10. THE report SHALL list each spec's notes under its morning actions, one line each, cleaned.

### Wip branches (C-34)

- R11. WHEN the lead parks a task with `--branch <b>` THE script SHALL record `<b>` as where the task's unfinished
  work is committed.
- R12. IF `<b>` isn't a valid branch name, doesn't exist in a repo of the run, or is the spec's ship branch or a base
  branch, THEN `park` SHALL refuse (exit 2) and park nothing.
- R13. WHEN a parked task has a wip branch THE report SHALL show it with the parked task, with the repo in a workspace
  and its commits ahead of the ship branch.
- R14. THE report's cleanup step SHALL never delete a parked task's wip branch, or remove the worktree that has it
  checked out.

### The night's action scripts (C-34)

- R15. WHEN a file in `ACTIONS_DIR` (the main checkout's, or a night's worktree's) was changed during the run THE report
  SHALL list it as a step: its header comment as prose, and `bash <absolute path>` as its block.
- R16. WHEN such a script has a header line `# spec: <slug>` naming a spec of the run THE report SHALL list it under that
  spec's morning actions; other scripts go under their own heading after every spec.
- R17. THE report SHALL say, with every listed script, that the night wrote it and the user reads it before running it.
  It SHALL print the path shell-quoted and the prose cleaned, and never run, source or copy the script.
- R18. WHEN a listed script sits in a worktree that the cleanup step removes THE report SHALL say so, and that the
  script is lost unless the user copies it out first.

### Review units (B-138)

- R19. THE core SHALL offer an optional adapter function `kit_review_units <slug> <ship> <base>`. It prints the spec's
  planned review units that aren't open yet, one a line: `<unit><TAB><repo><TAB><branch><TAB><onto><TAB><title>`.
- R20. WHEN `kit_review_units` is undefined, or exits 3, THE report and `kit-status handoff` SHALL print exactly what
  0.8.3 prints for the same run and template.
- R21. WHEN the template has a `unit-step: <title>` line THE report SHALL repeat that step, with the lines up to the
  next `step:`, `unit-step:` or `spec-step:`, once for each unit the function printed. Inside it, `{{UNIT}}`,
  `{{UNIT_REPO}}`, `{{UNIT_BRANCH}}`, `{{UNIT_ONTO}}` and `{{UNIT_TITLE}}` take that unit's fields.
- R22. WHEN the template has a `spec-step: <title>` line THE report SHALL print that step once per spec. In a workspace
  that is after the per-repo steps, never once per repo. Unit steps print the same way, once per spec.
- R23. WHEN the function exits 0 with no lines THE report SHALL print no unit step, and say that the kit lists no
  review unit left to open.
- R24. IF the function exits with anything but 0 or 3, prints a line that doesn't have five fields, or prints a field
  that holds a control character, THEN the report SHALL print the template's steps without the unit steps, and say that
  the kit's review units couldn't be read. A unit field is shell-quoted on a command line, as R7 does for notes.
- R25. `kit-info render` SHALL accept the `UNIT*` variables and the `unit-step:` and `spec-step:` prefixes.

### The lead's structured output (B-74, +1 review)

- R26. WHILE the installed CLI lists `--json-schema` in its `--help` THE launcher SHALL start each lead session with
  `--json-schema` and the core's schema for the lead's result: `outcome` (one of `stop-said`, `checkpoint`, `halted`,
  `context`, `other`), `summary` (at most 500 characters) and `tasks` (at most 50 `<slug>/<id>` strings).
- R27. WHEN the CLI doesn't list `--json-schema` THE launcher SHALL start the session as 0.8.3 does, and record
  `json_schema: "off"` in the run file. The report SHALL print nothing new for it, so R32 holds (D-1).
- R28. WHEN a session ends THE supervisor SHALL read the structured result from the session's last result event, check
  its shape with jq, and record `outcome`, the cleaned `summary` and `tasks` with the session's number. A missing or
  ill-formed result is recorded as `none`.
- [PROPERTY] R29. For any structured result, or none, the supervisor's decision to start another session or stop
  SHALL be the one it makes from the run file alone. The run file stays the only authority.
- R30. WHEN a session's recorded outcome disagrees with the run file THE report SHALL say so on that session's line, for
  example the lead said `stop-said` while `hawthorne next` would have given it a task.
- R31. THE report SHALL list the sessions' recorded results in its Timeline only when at least one session has one, so
  a run with none prints as 0.8.3 does.

### Unchanged

- R32. WITH no notes, no wip branch, no action script changed during the run, `kit_review_units` undefined, and a CLI
  without `--json-schema`, THE morning report SHALL be byte-identical to 0.8.3's on both mock kits.
- R33. No commit on the stage branch SHALL change a locked test, a fixture, a render sum or a pinned source
  (`agents/*.md`, `skills/*/SKILL.md`), unless the user made it at the check-in.

## Apps and packages

Changes: `lib/hawthorne/report.sh`, `lib/hawthorne/run.sh` (`hw_duration`, `cmd_spec`, `task_park`),
`lib/hawthorne/session.sh` (`hw_segment`), `lib/steps.sh` (`steps_from_template`), `bin/kit-info` (render's variables),
`lib/status/` (the handoff's units only), `bin/hawthorne` (its `--help`), a new
`lib/hawthorne/lead-result.schema.json`, ADAPTER.md, MIGRATION.md, and new test files. Mocks get additions only.

Must not change: the guards and hooks (`hooks/`), `lib/hawthorne/policy.sh` (the overlay already allows
`hawthorne spec *` and `hawthorne task *`), the overlay and approval code, any adapter key, and any pinned source.

## Out of scope

- The hawthorne skill's text that tells the lead about notes, `--branch` and `# spec:` headers: a pinned source, applied
  by the user at a check-in (D-2). design.md quotes it.
- Resuming a parked task from its wip branch in a later run: the branch is recorded and shown, nothing more.
- Opening review units, or asking a forge which ones are open: the kit's function answers that.
- Acting on the lead's structured result (R29): it is recorded and reported only. IA-11.1's reviewer dispatch and the
  agent-kit-result schema for reviews are 0.8.0's and unchanged.
- B-185, B-186 and B-198: the approval in the run file and the C1 range in `hw_clean` stay as they are. R6 cleans notes
  itself.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-21 |
| M2 | S4 merged on main after its reviews | 2026-12-23 |
