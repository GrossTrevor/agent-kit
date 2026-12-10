# core-0-8-0-install: extra rules targets and pending copies of kept files

Roadmap rows C-28 and C-42 (v0.8.0; backlog B-12, B-13). Both change the installer, so each is "+1 review" (AGENTS.md;
roadmap R4). Stage S2 of campaign core-0-8-0 (roadmap-1-0 D-5 A).

**Status:** draft, 2026-12-09, for the user's approval.

**Decisions** (this spec's `decisions.md`): **D-1 A**, decided by the user on 2026-12-09: M1 2026-12-10, M2 2026-12-13. **D-2 A**, by
the user on 2026-12-09: the key after `ENABLE_EXCLUDES`, registered at the check-in as `feat(T4)`.

**Decided in this spec, no brief needed** (reversible, and inside the roadmap's limits):
- An item with a header file is the kit's own file: written whole and placed through the manifest. An item without one
  is a shared file: only the kit's marked block is written, as for `INSTALL_CODEX_RULES`. That is the 0.4.0 plan's
  "wholesale when the file is the kit's own", made checkable.
- A kit-owned rules file that is no longer listed is never deleted: the prune deletes only under `~/.claude/agents/`
  and `~/.claude/skills/` (core-install R20). It stays listed, as "no longer installed: remove it yourself".
- C-42's pending copies are written by the installer's placement step, not by `ki_place`: `ki_place`'s locked contract
  takes exactly four arguments and prints exactly one line (`tests/test-install-place.sh`, header).
- No `kit-info health` check for the new key: no `INSTALL_*` key has one; the installer's check phase refuses a bad
  value before any write, as it does for `INSTALL_LINKS` and `INSTALL_RULES`.
- The key sits after `ENABLE_EXCLUDES` in `lib/adapter.sh` (D-2 A: `tests/test-install-keys.sh:80-83` pins the twelve keys after
  `REQUIRED_TOOLS`), so its fixture lines don't depend on whether S1's key
  (appended last) merges first.

**Already decided:** roadmap-1-0 D-5 A (this is S2, one spec a night; no dependency on S1), D-6 A (this spec sets
B-12 and B-13 `specced`; release-0-8-0 ticks the rows). Campaign core-0-7-0 D-7 A: no task owns a locked test or a
pinned source unless the user edits it at the check-in.

## Context

**The problem.** The work kit runs a command of its own after every install to copy the shared rules into a third
rules file (a tool other than Claude Code and Codex reads), which goes stale whenever someone forgets it (C-28, RUL-49).
And when the installer keeps a file the user edited, it says so and nothing more: to see what the kit would have
installed, the user re-renders it by hand, which the kit's wrapper does today (C-42, INS-24).

**Today:**
- `tools/kit-install.sh` step 7 writes the shared-rules block into `~/.claude/CLAUDE.md` (`@` lines) and into
  `INSTALL_CODEX_RULES` (the files inlined), through `ki_block_body` and `ki_put_block` (`lib/install/rules.sh`,
  `block.sh`). Nothing else.
- Step 5 places agents and skills through `ki_place` (`lib/install/place.sh`): an edited one is "kept", listed under
  "Kept (edited files it didn't overwrite)", and the new version is thrown away with the scratch directory.

**Who:** kit authors (the key) and every user of an installed kit (the pending copies). **Why now:** v0.8.0's stage S2;
independent of the other stages, so its two extra review rounds can run by day while later nights go on.

## Requirements

### Extra rules targets (C-28)

- **R1.** THE adapter SHALL have a list key `INSTALL_EXTRA_RULES`, default empty, each item `<target>|<header>`:
  `<target>` an absolute or `~/` path, `<header>` empty or a file in the kit (`@KIT@/…`).
- **R2.** WHEN an item's header is empty, THE installer SHALL write the kit's marked block into `<target>` in step 7,
  with the same body as the Codex block (the rules files inlined, in the block's order), exactly as `ki_put_block`
  writes `INSTALL_CODEX_RULES`, and list it under "Installed".
- **R3.** WHEN an item has a header, THE installer SHALL build the file as the header's bytes, one blank line, then the
  Codex block's body (no markers), and place it at `<target>` in step 5 through `ki_place` and the manifest, so an
  edited copy is kept (R6) and an unedited one is updated.
- **R4.** IF an item is malformed, THEN THE installer SHALL refuse in its check phase, before any write, naming the
  item: not exactly one `|`; a target that isn't absolute or `~/`, or has an empty, `.` or `..` segment, or doesn't
  lie strictly under `$HOME`; a target equal to `~/.claude/CLAUDE.md`, `~/.claude/settings.json` or the
  `INSTALL_CODEX_RULES` file, inside `INSTALL_HOME`, `INSTALL_BIN`, `~/.config/<KIT_NAME>/`, `~/.claude/agents/` or
  `~/.claude/skills/`, or named by two items; a header that `ki_rules_check` would refuse (outside the kit, not a
  readable file); for a header item, a target that exists and isn't a regular file or is a symlink; for a block item,
  a target that isn't a readable regular file once its link is resolved (as for `CLAUDE.md`).
- **R5.** WHEN a header item is no longer listed, THE installer SHALL never delete its file, and SHALL list it under
  "Kept" as "no longer installed: remove it yourself", every install, until the user removes it.

### Pending copies of kept files (C-42)

- **R6.** WHEN `ki_place` keeps a file (step 5: an agent, a skill file, an `INSTALL_CLAUDE_DIR` file or a header item),
  THE installer SHALL write the version it would have installed to `~/.config/<KIT_NAME>/pending/<path under $HOME>`
  and `diff -u` of the kept file against it to the same path plus `.diff`, labelled `<~ path> (yours)` and `<~ path>
  (the kit's)`, with no timestamps.
- **R7.** THE "Kept" line for such a file SHALL name its `.diff` path.
- **R8.** THE installer SHALL replace `pending/` as a whole each install: a file no longer kept (it now matches, was
  updated, or is no longer installed) SHALL have no pending copy or diff afterwards, and with nothing kept `pending/`
  SHALL not exist.
- **R9.** IF `~/.config/<KIT_NAME>/pending` exists and isn't a directory, or is a symlink, THEN THE installer SHALL
  refuse in its check phase, before any write. IF `diff` isn't on PATH, THEN THE installer SHALL write the copy without
  the diff and warn once.
- **R10.** [PROPERTY] For any set of kept, updated, same and pruned files across two installs, `pending/` SHALL hold
  exactly one copy and one diff per file kept by the second install, each copy byte-identical to what the second
  install would have placed (at least 40 generated cases).

### Both

- **R11.** [PROPERTY] A second install with nothing changed SHALL leave every file and link under `$HOME`
  byte-identical (core-install R29), with kept files, pending copies and both kinds of extra rules items present.
- **R12.** With `INSTALL_EXTRA_RULES` unset and no kept file, both mock kits SHALL install exactly as on 0.7.0, and every
  locked test SHALL pass unchanged, apart from the fixture lines the user adds at the check-in before S2 (design.md,
  "Locked edits").
- **R13.** `INSTALL_EXTRA_RULES` SHALL have a default in `lib/adapter.sh`, a row in ADAPTER.md and in MIGRATION.md's
  "New adapter keys", a case in a new `tests/test-kit-info-*` file, and a value in the web mock's `adapter.conf` (a
  block item outside `~/.claude`, so the locked installer tests' manifest stays as they pin it).
- **R14.** THE spec SHALL have `release-notes.md` naming the key, the pending directory, the new "Kept" wording and the
  new refusals.

## What changes, and what must not

- Changes: `tools/kit-install.sh` (its header comment, the check phase, steps 5 and 7, the summary), `lib/install/rules.sh`
  (the item check), `lib/adapter.sh`, ADAPTER.md, MIGRATION.md, `tests/mocks/web/kit/adapter.conf` (one added line),
  new test files.
- Must not change: `ki_place`, `ki_prune` and `ki_put_block`'s contracts, the prune's reach (R20), the manifest's line
  format, `~/.claude/CLAUDE.md`'s and the Codex block's contents, any locked test or existing mock line, and any
  `agents/*.md` or `skills/*/SKILL.md`.

## Out of scope

- Rendering a header file with `kit-info render` (it is copied byte for byte).
- A `kit-info health` or `kit-info tidy` line about pending copies.
- Pending copies for the marked blocks (they are rewritten every install) or for settings.json (which has its backup).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, and the S2 fixture lines in place | 2026-12-10 |
| M2 | core-0-8-0-install merged into main, after both extra review rounds | 2026-12-13 |

Targets per D-1 A (proposed, an estimate): S2 runs on the night of 2026-12-11, then two extra review rounds by day.
