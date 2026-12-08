# core-0-7-0-overstreet: release notes

The CHANGELOG lines and MIGRATION text for release-0-7-0 (which owns CHANGELOG.md, VERSION, README.md and
MIGRATION.md), the new test files, the user's locked edit, the user's steps and the known limits. Built from the
requirements (R1 to R16), the decisions D-1 A and D-2 A (`kit-status decision list core-0-7-0-overstreet`) and the
merged `feat(Tn)` commits of this spec.

## CHANGELOG lines

A minor release change: one adapter default changes, and `kit-info health` gains one warning. No new adapter key. A kit
that sets its own `SKILL_SHIP` sees no change in what it installs.

**Changed default**
- `SKILL_SHIP` defaults to `overstreet` (was `ship`) (R1 to R4, R7). With no override, the pipeline skill installs as
  `/overstreet`, its rendered `name:` and heading say `overstreet`, the decide and hawthorne skills say `/overstreet`,
  and kit-status's next actions read `/overstreet <slug> ...`. Claude Code now ships its own `/ship`, which takes that
  name in interactive sessions and commits, pushes and opens a PR, so the old default ran the wrong command.
- An upgrade from a kit that installed `skills/ship/SKILL.md` places `skills/overstreet/SKILL.md` and prunes the old
  file, or keeps it and lists it under Kept if you edited it (R8; the installer already did this).
- Unchanged (R5, R6): the `skills/ship/` source folder, the `BRANCH_PREFIX` default `ship/`, Hawthorne's `--ship` flag
  and `.ship` field, Moab's stage branch names and the `{{SHIP}}` template value. There is no `/ship` alias.

**New health line**
- `kit-info health` prints one `WARN skill-name <KEY>=<value>: Claude Code's own /<value> takes this name in
  interactive sessions[, and it pushes]; set another name, or delete the override for the default (<default>)` per
  `SKILL_*` key whose value is exactly `ship`, `ship-local` or `steward` (R9, R10, D-1 A). ", and it pushes" is added
  for `ship` only. A WARN never makes health exit 1, values are compared whole (`mw-ship` doesn't match), and with no
  such value health's output is unchanged.

**Docs**
- ADAPTER.md's `SKILL_*` row gives `overstreet`, and its `HANDOFF_TEMPLATE` and `SPECS_TRACKED` rows, with
  `lib/adapter.sh`'s `HANDOFF_TEMPLATE` description, name the skill by its key. README.md says the pipeline skill
  installs as `/overstreet` unless the kit's `SKILL_SHIP` says otherwise (R12).

## MIGRATION text

For MIGRATION.md's "0.6.2 to 0.7.0" section.

`/ship` is now Claude Code's own command, and it pushes. Since Claude Code 2.1.332, its bundled `ship` skill takes
precedence over a user skill of the same name in interactive sessions, and it commits, pushes and opens a PR. The
core's pipeline skill therefore defaults to `overstreet` (`SKILL_SHIP`).
- A kit with no `SKILL_SHIP` override: nothing to edit. Reinstall, and `/overstreet` is placed and the old
  `skills/ship/SKILL.md` is pruned (kept and listed if you edited it).
- A kit that sets `SKILL_SHIP=ship`: delete the override, then reinstall. It keeps the clash until you do, and
  `kit-info health` warns.
- A kit that sets `SKILL_SHIP=overstreet`: delete the override, then reinstall. Nothing changes if you keep it; the
  override is only redundant now.
- Reinstall with:

---

**Step 1 — Reinstall the kit** (expect: the installer's summary, with `skills/overstreet/SKILL.md` placed)
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```

---

- Typing `/ship` from habit still runs Claude Code's built-in in an interactive session. The rename can't stop that;
  kit-status no longer suggests it.

## Test files

New, all mode 100755, shellcheck clean, with no twelve-digit run, none needing git history (R15):
- `tests/test-skill-ship-default.sh` (T2): the default, the renders, kit-status's next actions, the mocks' own names
  and what keeps "ship", on both mocks.
- `tests/test-install-skill-rename.sh` (T3): a no-override install places `skills/overstreet/` and no `skills/ship/`,
  and an upgrade from `SKILL_SHIP=ship` prunes the old file or keeps it when edited, on both mocks.
- `tests/test-kit-info-skill-names.sh` (T5, written as T4): the `WARN skill-name` line for `ship`, `ship-local` and
  `steward`, the values that give none, no FAIL and no change to the rest of health's output, on both mocks.
- `tests/test-kit-info-skill-names-exact.sh` (T5's review fix round): a value matches only when it equals a listed name
  (`stew`, `hip`, `ship-loc` and the multi-word `ship ship-local` give no line), on both mocks.

## The user's locked edits

One, made at the 2026-12-08 check-in, in the same sitting as the default (T1):
- `tests/fixtures/kit-info-defaults.tsv:17`: `SKILL_SHIP	ship` became `SKILL_SHIP	overstreet`. The fixture records
  every key's default, so the default and the fixture could not land one without the other.

`tests/fixtures/keys-0.2.3.tsv` keeps `ship`: it records what 0.2.3 shipped. Every other test file passes unchanged.

## The user's steps

After 0.7.0 syncs into each kit. These are outside this repo.
- **The web kit:** delete its `SKILL_SHIP=overstreet` override in `kit/adapter.conf` (the stopgap; the default now says
  the same), then reinstall. Tidiness, not a fix.
- **The profiteer kit:** its project-level `ship` skill is renamed (INBOX-2 item 7, step 5), since the project skill
  loses to Claude Code's `/ship` in the same way.
- **The web kit's decision log:** file the supersession of its D-18 (generic names) for `/ship` with `kit-status
  decision add ... --supersedes D-18`, from a brief written to a file, in that kit's log.
- **Every kit that overrides `SKILL_SHIP=ship`:** delete the override, then reinstall (Step 1 above).

## Known limits

- Muscle memory: a user who types `/ship` in an interactive session runs Claude Code's built-in, as before. The
  release notes and MIGRATION say so, and kit-status stops suggesting it.
- The list of names in `KI_CC_SKILLS` (`ship ship-local steward`) goes stale as Claude Code adds bundled skills: health
  under-warns, never over-warns. It only WARNs, so a stale list breaks nothing. If Claude Code later bundles a skill
  named `overstreet` (none found at the triage), the list gains it in a patch.
- Headless runs always loaded the kit's skill, so overnight Hawthorne runs were never affected; the clash was only in
  attended sessions.
