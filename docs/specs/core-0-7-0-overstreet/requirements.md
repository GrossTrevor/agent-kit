# core-0-7-0-overstreet: `/overstreet` as the default ship skill (IB-7)

Roadmap row IB-7 (v0.7.0), from INBOX-2 item 7 ("ship is now overstreet") and its 2026-11-29 triage. Campaign
core-0-7-0 runs it as stage S2b, on Wednesday night 2026-12-09, after S2 and S2c (tidy) are merged (campaign D-8 B).

**Status:** draft, 2026-12-08, for the user's approval.

**Open decisions** (in this spec's `decisions.md`; answer with `/decide core-0-7-0-overstreet`):
- **D-1:** should `kit-info health` warn when a kit names one of its skills after a Claude Code built-in (`ship`,
  `ship-local`, `steward`)? Blocks T4, T5.
- **D-2:** the target dates for this spec's two milestones. Blocks spec approval.

The spec is written to each recommendation (D-1 A, D-2 A).

**Decided in this spec, no brief needed** (reversible, and inside the campaign's limits; each is the triage's default):
- The name is `overstreet` (roadmap row IB-7, INBOX-2 item 7).
- The internals keep "ship": the `skills/ship/` source folder (the render sums in
  `tests/fixtures/render-0.4.0.sha256` are keyed by that path), the `BRANCH_PREFIX` default `ship/`, Hawthorne's `.ship`
  run field and `--ship` flag, Moab's stage branch names and the `{{SHIP}}` template value. They name a *ship branch*,
  not the skill, and renaming them would break in-flight Moab branches.
- No `/ship` alias. A user skill named `ship` doesn't load in an interactive session (Claude Code's bundled `/ship`
  wins), and nothing headless needs it.
- The default flips at S2b's check-in, attended, in the same commits as the user's one locked edit (T1), because
  neither can land without the other: with only one of them, `tests/test-kit-info.sh` fails, and so would every task's
  `agent-verify fast` that night.

**Already decided:**
- Campaign D-8 B: this spec is S2b, its own stage, after an attended pass over its locked edits at the check-in.
- Campaign D-7 A: no task owns a locked test or a pinned source unless the user edits it at the check-in. Only T1
  touches one: `tests/fixtures/kit-info-defaults.tsv:17`.

## Context

**The problem.** Since Claude Code 2.1.332 (installed here 2026-11-26), the bundled `ship` skill takes precedence over a
user skill of the same name in interactive sessions. Claude Code's docs say a user skill named `ship`, `ship-local` or
`steward` isn't loaded where `/ship` is available (INBOX-2 triage, item 7). The core's pipeline skill installs as
`/ship` by default (`SKILL_SHIP`, `lib/adapter.sh:33`), and kit-status's "next" line tells the user to type
`/ship <slug>` (`lib/status/view.jq:165-181`). Typing it runs Claude Code's built-in, which commits, pushes and opens a
PR. That contradicts WORKFLOW-RULES ("Never push, merge or open a PR yourself"). Headless Hawthorne runs still load the
kit's skill, so overnight work isn't affected; attended work is.

**Who.** Every user of a kit on the core default: they type what kit-status tells them. The user's web kit already
overrides `SKILL_SHIP=overstreet` (the roadmap's stopgap, `docs/specs/roadmap-1-0/plan.md:11-14`); other kits don't.

**Why now.** The clash is live, and the stopgap is per kit. The roadmap puts IB-7 first in 0.7.0 ("the `/ship` clash is
live, and it's mechanical", `docs/specs/roadmap-1-0/plan.md:53`).

**How much changes.** Measured on a scratch copy of main with only the default changed: 3 of 290 test files fail
(`test-kit-info.sh`, `test-migration.sh`, and `test-steps-docs.sh`, which runs `test-kit-info.sh`). The locked fixture
line and MIGRATION.md's two rows turn all three green. Both mock kits set their own `SKILL_SHIP` (`mw-ship`,
`ws-ship`), so no render sum moves.

## Requirements

**The default**
- R1. THE core SHALL default `SKILL_SHIP` to `overstreet` (`lib/adapter.sh`), so with no override `kit-info get
  SKILL_SHIP` prints `overstreet`.
- R2. WHEN a kit sets `SKILL_SHIP`, THE core SHALL use the kit's value, as today. Both mock kits keep their own names,
  and every output made with them is unchanged.
- R3. WHEN `kit-info render skills/ship/SKILL.md` runs with no override, THE rendered skill SHALL be named `overstreet`
  (its `name:` line and its `# /overstreet <spec slug>` heading), and every other source that names the skill through
  `{{SKILL_SHIP}}` (the decide and hawthorne skills) SHALL say `/overstreet`.
- R4. WHEN kit-status computes a next action for the ship skill with no override, THE action SHALL read
  `/overstreet <slug> …`, and neither `kit-status <slug>` nor `kit-status <slug> --line` SHALL contain `/ship `
  (with a space after it) at any phase that names the ship skill (approved through verified).

**What keeps "ship"**
- R5. THE core SHALL keep, unchanged: the `skills/ship/` source folder and the source paths in
  `tests/fixtures/render-0.4.0.sha256`; the `BRANCH_PREFIX` default `ship/`; Hawthorne's `.ship` field and `--ship`
  flag; Moab's stage branch names; the `{{SHIP}}` template value. No render sum SHALL change.
- R6. THE core SHALL add no `/ship` alias, and the installer SHALL place no skill named `ship` for a kit without an
  override.

**Install**
- R7. WHEN `tools/kit-install.sh` installs a kit with no `SKILL_SHIP` override, THE installer SHALL place the pipeline
  skill at `~/.claude/skills/overstreet/SKILL.md`.
- R8. WHEN it installs over an earlier install that placed `~/.claude/skills/ship/SKILL.md` (from the old default),
  THE installer SHALL prune that file and list it under Pruned, unless the user edited it, in which case it SHALL keep
  it and list it under Kept, as it does for any file no longer installed (`lib/install/place.sh`, `ki_prune`). This is
  today's behaviour; T3 pins it for this rename.

**The warning (D-1 A)**
- R9. WHEN a `SKILL_*` key's value is one of the names Claude Code's bundled skills take (`ship`, `ship-local`,
  `steward`), THE `kit-info health` command SHALL print one `WARN skill-name` line per such key, naming the key, its
  value, the key's default, and what to do, adding that it pushes only for `ship`: `WARN skill-name SKILL_SHIP=ship:
  Claude Code's own /ship takes this name in interactive sessions, and it pushes; set another name, or delete the
  override for the default (overstreet)`.
- R10. THE warning SHALL never make health exit 1 or FAIL, SHALL compare whole values exactly (`mw-ship` doesn't
  match), and with no such value health's output SHALL be unchanged. The list of names SHALL live in one place in the
  core.

**Docs and migration**
- R11. MIGRATION.md SHALL have a `SKILL_SHIP` row under "New adapter keys" (default `overstreet`, a changed default)
  saying a kit deletes an override that sets `ship`, because Claude Code's own `/ship` takes that name and pushes; and
  its "Renamed commands" row SHALL give `overstreet` as the default and say `ship` was the default until 0.7.0
  (`tests/test-migration.sh`).
- R12. ADAPTER.md's `SKILL_*` row SHALL give `overstreet` as `SKILL_SHIP`'s default; ADAPTER.md's `HANDOFF_TEMPLATE`
  and `SPECS_TRACKED` rows and `lib/adapter.sh`'s `HANDOFF_TEMPLATE` description SHALL name the skill by its key, not as
  `/ship`; README.md SHALL say the pipeline skill installs as `/overstreet` by default.
- R13. `docs/specs/core-0-7-0-overstreet/release-notes.md` SHALL hold the CHANGELOG lines and MIGRATION text for S4: the
  new default, the plain warning that `/ship` is now Claude Code's command and it pushes, the user's step for kits that
  override `SKILL_SHIP=ship` or `SKILL_SHIP=overstreet` (delete the override, then reinstall), and the health warning.

**Tests and limits**
- R14. Every locked test SHALL pass unchanged, apart from the user's one edit at the check-in:
  `tests/fixtures/kit-info-defaults.tsv:17`, `SKILL_SHIP	ship` → `SKILL_SHIP	overstreet`.
  `tests/fixtures/keys-0.2.3.tsv` keeps `ship`: it records what 0.2.3 shipped.
- R15. New tests go in new files (mode 100755, shellcheck clean under 0.11, no run of twelve digits, no git history
  needed), each on both mock kits where a kit is involved.
- R16. No guard, hook or installer source SHALL change; no adapter key SHALL be added.

## Packages

One package, the core. Changes: `lib/adapter.sh` (one default, one description), `bin/kit-info` (health, D-1 A),
`MIGRATION.md`, `ADAPTER.md`, `README.md`, the one locked fixture line, new test files, and this spec's
`release-notes.md`. Must not change: `skills/`, `agents/`, `rules/`, `templates/`, `hooks/`, `lib/install/`,
`tools/`, `lib/hawthorne/`, `lib/moab/`, the mocks, `tests/fixtures/render-0.4.0.sha256`, and every other test file.

## Out of scope

- Renaming any "ship branch" internal (R5).
- The user's kits: the web kit drops its `SKILL_SHIP=overstreet` override after syncing 0.7.0, and the profiteer kit's
  project-level `ship` skill gets its own rename (INBOX-2 item 7, step 5). Both are outside this repo; release-notes.md
  names them as the user's steps.
- Recording that this supersedes the web kit's decision D-18 (generic names) for `/ship`: that decision lives in the
  web kit's log, so the user files it there.
- Mode entry (IB-8, v0.9.0), where `/overstreet` becomes one of three run modes.
- CHANGELOG.md, VERSION and MIGRATION.md's "0.6.2 to 0.7.0" section: release-0-7-0 (S4) writes them from R13's notes.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, and the check-in's T1 landed on the stage branch | 2026-12-09 |
| M2 | S2b merged: `overstreet` is the default on main | 2026-12-10 |
