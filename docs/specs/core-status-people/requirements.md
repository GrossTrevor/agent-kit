# core-status-people: who answered, workspace checks, and a decide floor the script enforces

Piece e of campaign core-0-4-0 (stage S5), shipping in 0.5.0. Plan items C-11, C-12 and C-19 of `~/kits/core-0.4.0-plan.md`,
with its flag F-17 (a custom label must not slip the run guard). Neither file ships; this spec carries what the work
needs. It builds on cut 1 (0.4.0) and core-pipeline-places (S4) as merged.

**Status:** draft, written in a linked worktree on 2026-11-27 while S2b ran, for the user's approval before S5's prep.

**Open decisions** (briefs in `docs/proposals/`, filed at the check-in):
- `core-status-people-1.md`: is C-19's floor on for every kit, or opt-in? (blocks T6, and CHANGELOG's wording.)
  campaign.md names this question: "Whether C-19's floor applies to every kit is asked in core-status-people's spec,
  before S5." The spec is written to its recommendation, A: on for every kit.

**Already decided:** campaign D-1 A (piece e of 0.5.0, in S5), D-4 A and D-10 A. The plan's "taken as defaults" line
(campaign.md "Decisions up front"): C-19 stays in tier 1.

## Context

**The problem.**
- **C-11.** `decision answer` writes `**Answer (user):**` (`lib/status/decisions.sh:168`), and `--check` accepts a
  decided entry only with `^\*\*Answer \([A-Za-z]+\):\*\*` (`lib/status/check.sh:130`). A kit whose logs carry
  `**Answer (<name>, <date>):**`, or a `**Status:** decided <date> (<opt>)` line, reads as a MISMATCH on every
  decision, and those entries drop out of the report.
- **C-12.** In a multi-repo workspace, `--check` skips the git checks (task commits, branches, merges) and says so
  (`lib/status/check.sh:165,185`). Every place being a workspace, the phase gate checks almost nothing.
- **C-19.** `hawthorne decide` enforces reversibility and risk (`lib/hawthorne/run.sh:525-563`). The other parts of the
  delegation's floor are only text in the skill: high or medium confidence, the brief's own recommendation, never the
  deferral option, never a question addressed to someone else.

**Who uses it:** the user (their label, "waiting on you"), a run's lead (the floor), and kits with existing logs.

**Why now:** the work kit's kit-status and Hawthorne switches (its D-9, D-10) wait on these.

## Requirements

### Who answered (C-11)
- R1. THE core SHALL have an adapter key `USER_LABEL`, default `user`, matching `^[A-Za-z][A-Za-z0-9._-]{0,31}$`.
  `kit-info health` SHALL FAIL for any other value.
- R2. WHEN `kit-status decision answer` records the user's answer THE entry SHALL carry `**Answer (<USER_LABEL>):**`.
  With the default, every byte of the log SHALL be as in 0.4.0.
- R3. THE reader (`--check`, `view_json`, the report) SHALL also accept, as a decided entry:
  - `**Answer (<label>):**` for any label R1 allows;
  - `**Answer (<name>, <anything without ")">):**`, the legacy form;
  - a `**Status:** decided <YYYY-MM-DD> (<option>)` line with no `**Decided:**` line.
  Accepting them widens only parsing: no guard reads these lines.
- R4. A label SHALL map to who answered: `USER_LABEL` or `user` is the user; `hawthorne`, in any case, is a run; any
  other name is someone else (R13). The report and `/decide` SHALL show the name.
- R5. [PROPERTY] (F-17) The run guard SHALL still refuse `kit-status decision answer` from a run's lead whatever
  `USER_LABEL` is. The test pins that the guard matches the command (`lib/hawthorne/policy.sh:66`), and that no edit
  rule matches the literal `Answer (user)`.

### Workspace checks (C-12)
- R6. THE core SHALL have an adapter key `CHECK_WORKSPACE_REPOS`, `off` (the default) or `on`. `off` SHALL be as in
  0.4.0: the skip and its note.
- R7. WHEN `CHECK_WORKSPACE_REPOS=on` AND `kc_multi` THE `--check` SHALL:
  - run `check_phase`'s file checks once, at the workspace root;
  - run `check_tasks`' git checks in each repo `kc_repos` lists: the `feat(<id>)` and `test(<id>)` subjects, the
    branches and the merges;
  - find a task done when its commits are in any repo;
  - report a ship branch present in one repo the plan's tasks touch but missing in another as a MISMATCH naming both.
- R8. WHEN `CHECK_WORKSPACE_REPOS=on` THE "plan.md without a status file" case SHALL be a MISMATCH, not a note.
- R9. `kit-info health` SHALL FAIL for a value other than `off` or `on`.

### The decide floor (C-19)
- R10. `hawthorne decide` SHALL also refuse, with exit 3 and the park step it prints today:
  - when the brief's `Confidence:` isn't `high` or `medium`, or the brief has none;
  - when the answer file's `Option:` isn't the brief's `Recommendation:` letter;
  - when the chosen option is the deferral option: its text starts with `defer`, in any case, or the option is listed
    in parentheses;
  - when the brief's header carries `[ask: <who>]` naming anyone other than `USER_LABEL` or `user`.
  It checks the brief as filed in the log as well as the file passed, as it does for reversibility (`run.sh:552-556`).
- R11. [PROPERTY] The floor SHALL only narrow. Every answer 0.4.0's `hawthorne decide` refused, it still refuses, and
  nothing it adds can make a refused answer pass. Under brief 1's A it is on for every kit; under B, it is on unless a
  kit sets the opt-out.
- R12. THE core SHALL parse `[ask: <who>]` in a decision header, as `blocks` and `reversible` are parsed. With no entry
  carrying the tag, every kit-status output SHALL be byte-identical to 0.4.0's.
- R13. WHEN an open decision carries `[ask: <who>]` naming someone else THE status views SHALL NOT count it as waiting
  on the user. They SHALL say `get D-<n> answered by <who>` instead.
- R14. `skills/decide/SKILL.md` and `skills/hawthorne/SKILL.md` SHALL describe the floor as the script's rule, and the
  delegation text SHALL stop being the only place it lives (AGENTS.md: the script owns what must hold).
- R15. A forbidden-list or run-rule case SHALL go in a new test file with a case on both sides (plan F-16, AGENTS.md).

### Interface and documentation
- R16. `lib/adapter.sh` SHALL have the two keys in `KA_KEYS`, plus brief 1 B's key if B is chosen. ADAPTER.md documents
  them. MIGRATION.md has a `## New adapter keys` row for each, marked `(0.5.0)`. The fixtures carry them, and a mock
  sets each: the workspace mock `CHECK_WORKSPACE_REPOS=on` and the web mock `USER_LABEL=demo-user` (synthetic). A
  mock value that would change a locked test's result goes in a scratch copy.
- R17. `bin/kit-status` and `bin/hawthorne` `--help` ranges SHALL change with their headers, in the same commit as
  AGENTS.md.
- R18. The spec's CHANGELOG lines SHALL be in `docs/specs/core-status-people/release-notes.md`, naming C-19's floor as a
  tightening for every kit, or as opt-in under brief 1 B. A test that reads them skips without `docs/specs/`.

### Every task
- R19. As core-config-trust R27 to R29.
- R20. Locked files: no edit is expected. The planner lists, for each task, the locked tests it must run unchanged, in
  particular:
  - `tests/test-status-*.sh` and `tests/test-decide*.sh`, which pin the log format;
  - every caller of `hawthorne decide`. The locked `tests/stub-claude.sh` (lines 31-43 and 94-101) is the one found
    on 2026-11-27. Its brief has `Recommendation: A … Confidence: medium`, and its in-rules answer is `Option: A`, so
    R10 still lets it through, and its out-of-rules case is still refused on reversibility. The planner re-checks for
    callers added in S3 and S4. One that R10 would refuse becomes a brief for the user's locked edit at S5's
    check-in.

## What changes, and what must not

Changes:
- `lib/status/decisions.sh`, `check.sh`, `view.jq`, `render.jq`, `report.jq` and `store.sh` (the root's branch, C-12);
- `lib/hawthorne/run.sh` (`cmd_decide`);
- `skills/decide/SKILL.md`, `skills/hawthorne/SKILL.md`;
- `lib/adapter.sh`, `bin/kit-info` (health), ADAPTER.md, MIGRATION.md, the fixtures, the mocks (additions only), and new
  test files.

Must not change:
- decision output with `USER_LABEL` unset;
- `--check` with `CHECK_WORKSPACE_REPOS=off`;
- the run's forbidden list;
- any existing test file.

## Out of scope
- Rewriting existing `decisions.md` files: the reader takes them as they are.
- Asking someone other than the user through any tool. `[ask:]` only routes and counts.
- C-33's ask-rule handling (tier 2; plan F-11).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and brief 1 answered (before S5's prep) | 2026-11-28 |
| M2 | Every task done on S5's stage branch (S5, Saturday night) | 2026-11-29 |

The dates are the campaign's own schedule (D-4 A, as re-planned by D-10 A), not new ones.

## Assumptions
- **The deferral option is recognised by its text** (`defer…`, or the option in parentheses, as the brief template
  writes `(C. defer — …)`). A brief that names it otherwise isn't caught, which is a known limit noted in the skill.
- **`USER_LABEL`'s pattern** has no spaces or commas, so a written label can't be read as the legacy `(name, date)`
  form.
- **A task done in any repo counts** (R7). Per-repo completeness is the merge check's job, not the subject check's.
