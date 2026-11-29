# core-enable-personal: enable without touching a team repo's files or git config

Piece g of campaign core-0-4-0 (stage S7), shipping in 0.6.0. Plan item C-13 of `~/kits/core-0.4.0-plan.md`, with its
flag F-5 (never move a user's hook, and never let the secret and `.env` guard be silently absent). Neither file ships;
this spec carries what the work needs. It builds on cuts 1 and 2 (0.4.0, 0.5.0) and core-hawthorne-fold (S6) as
merged.

**Status:** draft, written in a linked worktree on 2026-11-29 while S5 ran, for the user's approval before S7's prep.

**Open decisions** (briefs in `docs/proposals/`, filed at the check-in):
- `core-enable-personal-1.md`: may the user add this spec's two template names to three locked tests' forward-only
  lists before S7, as core-pipeline-places D-2 A did for 0.5.0's? (blocks T7, T8.) Written to its recommendation, A.

**Already decided:** campaign D-1 A (piece g of 0.6.0, in S7) and D-4 A. The plan's (a), (a') and (b) are taken as
written, with F-5's reshaping.

## Context

**The problem.** `tools/kit-enable.sh` writes the core's AGENTS.md and CLAUDE.md at the root, a `.githooks/pre-commit`
in each repo's worktree, and `core.hooksPath` in each repo's git config (`tools/kit-enable.sh:115-160`). In a
team-owned repo, those are changes to tracked files and shared config that the kit's user doesn't own. The work kit
keeps its own enable for that reason (its D-11). /onboard then writes project facts into AGENTS.md
(`skills/onboard/SKILL.md:24-35`), a tracked file too.

**Who uses it:** kits whose repos are team-owned (the work kit), and the user enabling one. Kits that own their repos
keep the defaults.

**Why now:** the work kit's enable switch (its D-11) waits on it, and then its installer and metrics switch.

## Requirements

### The core's files (C-13 a)
- R1. THE core SHALL have an adapter key `ENABLE_CORE_FILES`, `on` (the default) or `off`. `kit-info health` SHALL FAIL
  for any other value.
- R2. WHEN `ENABLE_CORE_FILES=off` THE enable SHALL skip the core's own `ENABLE_FILES` items (the two whose template is
  under the core's `templates/repo/`) and the "CLAUDE.md doesn't import AGENTS.md" note. A kit's items, including one
  for the same destination, SHALL be written as today. The marker check (`kit-enable.sh:93-94`) stays: with `off`, a
  kit item must write `ENABLE_MARKER`, or it must exist.

### The project notes file (C-13 a')
- R3. THE core SHALL have an adapter key `PROJECT_NOTES_FILE`, default `AGENTS.md`: the file /onboard writes project
  facts into, relative to the root. `kit-info health` SHALL FAIL for an empty value, an absolute path or one with a
  `..` segment.
- R4. THE rendered `skills/onboard/SKILL.md`, `skills/spec/SKILL.md` and `agents/implementer.md` SHALL name
  `PROJECT_NOTES_FILE` where they name AGENTS.md as the project's facts. WHEN it isn't `AGENTS.md` THE onboard skill
  SHALL drop its "make CLAUDE.md contain `@AGENTS.md`" step. With the default every rendered file SHALL be
  byte-identical to 0.5.0's.

### The pre-commit hook (C-13 b, F-5)
- R5. THE core SHALL have an adapter key `ENABLE_PRECOMMIT`, `hookspath` (the default) or `gitdir`. `kit-info health`
  SHALL FAIL for any other value. `hookspath` SHALL be as in 0.5.0: `.githooks/pre-commit` and `core.hooksPath`.
- R6. WHEN `ENABLE_PRECOMMIT=gitdir` THE enable SHALL write nothing in a repo's worktree and SHALL NOT change its git
  config. In each repo:
  - WHEN `core.hooksPath` is unset AND `<git-path hooks>/pre-commit` doesn't exist THE enable SHALL write the core's
    rendered hook there, mode 755;
  - otherwise THE enable SHALL write the core's hook as `<git-path hooks>/<KIT_NAME>-pre-commit`, leave the existing
    hook (or the `core.hooksPath` directory) exactly as it was, and print a numbered, copy-ready step: add one line that
    runs that file, given in full, to the hook that runs.
- R7. [PROPERTY] An existing hook SHALL never be moved, overwritten, chmodded or deleted, in either mode, and no file
  outside the repo's git directory, the root's `ENABLE_FILES` and `info/exclude` SHALL change.
- R8. WHEN `ENABLE_PRECOMMIT=gitdir` THE `kit-info health` SHALL FAIL for each repo whose effective pre-commit hook
  (`core.hooksPath`'s, else `<git-path hooks>/pre-commit`) is neither the core's rendered hook nor holds R6's line,
  naming the repo and printing R6's step. With `hookspath` health SHALL be as in 0.5.0.

### Staging
- R9. WHEN a path the enable created is ignored by git THE enable SHALL NOT stage it, and SHALL stage the rest. Today
  `git add` refuses the whole list, and the note tells the user to stage it themselves. With the defaults, what is
  staged SHALL be as in 0.5.0 (the locked `tests/test-enable.sh`).

### Interface and documentation
- R10. `lib/adapter.sh` SHALL have the three keys in `KA_KEYS`. ADAPTER.md ("Install, tools and enable") documents
  them, R6's step and R8's FAIL. MIGRATION.md has `## New adapter keys` rows marked `(0.6.0)`. The fixtures carry them.
  A mock sets each: at its default where another value would change a locked test's result, with the other values in
  scratch copies.
- R11. THE templates SHALL test the keys through names in `bin/kit-info`: `PROJECT_NOTES_FILE` itself, and a derived
  `NOTES_IN_AGENTS` (set when `PROJECT_NOTES_FILE` is `AGENTS.md`). They are the two names brief 1 asks the user to add
  to the locked forward-only lists.
- R12. The spec's CHANGELOG lines SHALL be in `docs/specs/core-enable-personal/release-notes.md`. A test that reads
  them skips without `docs/specs/`.

### Every task
- R13. As core-config-trust R27 to R29: new test files only, mode 100755, `shellcheck -x -S style` clean from the repo
  root, no run of twelve digits, calling the core by path, on both mocks. Enable runs only on scratch repos in `$WORK`,
  under `tests/lib.sh`'s `HOME` (AGENTS.md "Install, enable and release").
- R14. Locked files: one edit, brief 1's, if the user approves it at the check-in before S7. The planner lists, for each
  task, the locked tests it must run unchanged, in particular `tests/test-enable.sh`, `tests/test-enable-templates.sh`,
  every `tests/test-pipeline*.sh`, `tests/test-kit-info*.sh` and `tests/fixtures/render-0.4.0.sha256`.

## What changes, and what must not

Changes:
- `tools/kit-enable.sh` (the core items, the hook placement, staging);
- `bin/kit-info` (health, the derived name), `lib/adapter.sh`;
- `skills/onboard/SKILL.md`, `skills/spec/SKILL.md`, `agents/implementer.md`;
- ADAPTER.md, MIGRATION.md, the fixtures, the mocks (additions only), and new test files.

Must not change:
- what enable writes, stages and configures with the defaults (exit criterion: "with the defaults, enable writes what
  0.3.2 writes");
- `templates/repo/pre-commit`'s checks: the same rendered hook goes in either place;
- the installer (`tools/kit-install.sh`, `lib/install/`);
- any existing test file, apart from brief 1's lines.

## Out of scope
- Chaining or merging an existing hook (F-5: the user adds the one line).
- Moving an already-enabled repo from `hookspath` to `gitdir`: enable never deletes `.githooks/` or unsets the config.
  ADAPTER.md says how the user does it by hand.
- Plan C-28 and C-40 (tier 2).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and brief 1 answered, with its locked edit (before S7's prep) | 2026-11-29 |
| M2 | Every task done on S7's stage branch (S7, Sunday night) | 2026-11-30 |

The dates are the campaign's own schedule (D-4 A, as re-planned); M2 is the end of Sunday night's run, Pacific time.

## Assumptions
- **`<git-path hooks>` is the common directory's** (`git rev-parse --path-format=absolute --git-path hooks`), so the
  hook runs in linked worktrees too.
- **R6's line** is `"$(git rev-parse --path-format=absolute --git-path hooks)/<KIT_NAME>-pre-commit" || exit 1`; the
  planner may change its wording, but health (R8) matches the exact line enable prints.
- **The work kit sets `ENABLE_CORE_FILES=off`, `ENABLE_PRECOMMIT=gitdir` and `PROJECT_NOTES_FILE=CLAUDE.local.md`**,
  and writes its marker where its `ENABLE_EXCLUDES` ignore it (plan C-13; the kit's own choice, unchecked here).
