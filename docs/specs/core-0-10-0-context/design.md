# core-0-10-0-context: design

## What changes

| part | change | bytes saved (prototype) |
|---|---|---|
| `rules/CORE-RULES.md`, Decision briefs | the format and filing rules move out; a four-line rule stays (R7) | 2,287 |
| the same, Unattended runs | cut to what binds every agent in a run (R9) | about 430 |
| the same, Campaigns | cut to a pointer: the user approves, starts and resumes; quote `moab status` | 425 |
| the same, Status | tightened; the `(Copy-ready steps)` pointer stays, a test pins it | about 280 |
| the same, Copy-ready steps | tightened; every phrase `test-steps-docs.sh` pins stays | about 290 |
| `rules/WORKFLOW-RULES.md` | header and the fast and full lines tightened; the phrases `test-pipeline-review.sh` pins stay | about 300 |
| five `skills/*/SKILL.md` descriptions | shortened (the user's) | about 620 |
| **Total** | 15,330 to 10,697 | **4,633 (30.2%)** |

The wording to start from is `docs/proposals/core-0-10-0-context-rules-draft.patch`. An implementer may reword it, inside R1's
34 spare bytes, but takes it one section and one commit at a time (R2).

## `kit-status decision template`

- **Text:** a new file, `templates/decision-brief.md`, holds the format and filing rules from CORE-RULES.md at 0.9.1, word for
  word, with their `{{KEY}}` placeholders. It is a template of the core, so it ships in the release without an installer change.
- **Command:** a `template` verb in `cmd_decision` (`lib/status/decisions.sh`). It renders the file with the renderer
  `kit-info render` uses and prints it. It calls neither `require_writable` nor `dec_write_guard`, since it only reads.
- **Failure:** a missing or unreadable template, or an unknown key, exits 2 with a message on stderr and nothing on stdout. An
  agent must never take half a format for the whole one.
- **Help:** one line in `bin/kit-status`'s header, under Decisions. The `--help` range and AGENTS.md's note of it move with it.
- **Why a file and not a here-document:** the text has backquotes, `$` and `<...>`, and a test can compare a file with the
  0.9.1 section.

`dec_lint` refuses leftover placeholders such as `<option>`, so an unfilled format is refused today (R6). The planner checks that
every placeholder in the format is one that `dec_lint` knows. If one isn't, the stage records it as a known limit. It doesn't
change `dec_lint`, which R13 holds.

## The overlay line (+1 review)

`lib/hawthorne/overlay.sh` lists the `kit-status` commands a run may use. The new row, exactly `kit-status decision template` with
no wildcard, goes just above `kit-status decision add *`. A locked test (`test-kit-info-overlay-keys-0-9-0.sh`) wants the
`backlog add` row right after `decision show`, so it can't go there. Tests have a case on both sides: the exact command is allowed;
`decision template x`, `decision answer` and a chained command are not.

## Who still finds the format

Twelve places in agents and skills say "decision brief (CORE-RULES.md)". They stay as they are (R13): that section now names the
command. The `hawthorne` skill has the lead write a brief before `hawthorne decide` or `park`, and R8 lets it read the format.

## The sweep

- The baseline (`base-0.9.1`) runs on the v0.9.1 text by day, before this stage.
- The sweep after it runs from main's harness with `--core <the stage branch>`, so both use the same tasks and graders.
- `brief-ask` is the task that would show worse briefs. No task shows a skill picked up less often. That risk is accepted in D-2 A.

## Failure modes

- **An agent skips the command and writes a brief from memory.** `decision add` refuses the wrong shape and names what's missing.
- **An installed kit has the new rules and an old `kit-status`.** They ship and install together. In a kit that vendors by hand, the
  command fails with a usage line.
- **The text shrinks but a rule is lost.** R10's list in the release notes is checked by the reviewer, line by line against 0.9.1.

No state machine, no hosted service and no production action. No part needs a formal model: the new command only reads.
