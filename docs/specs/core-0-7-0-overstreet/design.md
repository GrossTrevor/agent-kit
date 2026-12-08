# core-0-7-0-overstreet: design

Requirements R1 to R16 in `requirements.md`. Written to D-1 A and D-2 A.

## 1. The default (R1 to R4, T1)

`lib/adapter.sh:33` becomes:
```
  "SKILL_SHIP|s|overstreet|the skill that runs a spec through the pipeline"
```
Everything that names the skill already reads the key, so nothing else in code changes for R3 and R4:
- the skill's own `name:` and heading (`skills/ship/SKILL.md:2,6`), and the decide and hawthorne skills
  (`skills/decide/SKILL.md:66`, `skills/hawthorne/SKILL.md:86,155-156`), through `{{SKILL_SHIP}}` at render time;
- kit-status's next actions (`lib/status/store.sh:193` `names_json`, `lib/status/view.jq:165-181`);
- `lib/status/check.sh:162` and `lib/status/handoff.sh:14` (`ka_get SKILL_SHIP`).

Neither mock kit relies on the default (`tests/mocks/web/kit/adapter.conf:17` `mw-ship`,
`tests/mocks/workspace/kit/adapter.conf:14` `ws-ship`), so the pinned render sums
(`tests/fixtures/render-0.4.0.sha256`, keyed `<mock>/skills/ship/SKILL.md`) are unchanged (R5).

**T1 lands at the check-in, attended,** as two commits on the stage branch before the night:
1. the user's locked edit, `tests/fixtures/kit-info-defaults.tsv:17` → `SKILL_SHIP	overstreet`;
2. the default (`lib/adapter.sh:33`), MIGRATION.md's two rows (section 4) and ADAPTER.md's `SKILL_*` row.

Measured on a scratch copy of main (2026-12-08): the default alone fails `tests/test-kit-info.sh` (the defaults
fixture), `tests/test-migration.sh` (the rows) and `tests/test-steps-docs.sh` (which runs `test-kit-info.sh`). With
both commits, those and `tests/test-kit-hooks-keys.sh` and `tests/test-release-files.sh` pass, and the rest of the 290
files passed with the default alone.

## 2. Install (R7, R8, T3)

No installer change (R16). `tools/kit-install.sh` places each skill at `~/.claude/skills/<rendered name>/SKILL.md` and
records it in the manifest (`$CFG/installed.sha256`). On the next install, `ki_prune` (`lib/install/place.sh:100`)
removes a manifest file that wasn't placed this time, unless its hash shows the user edited it, in which case it's
kept and listed. So upgrading a default kit from 0.6.2 to 0.7.0 places `skills/overstreet/SKILL.md` and prunes
`skills/ship/SKILL.md`. T3 pins both, and the edited case, under `tests/lib.sh`'s throwaway `HOME`.

A test kit with no override is a scratch copy of a mock kit (`cp -R tests/mocks/<mock>/kit`) with its `SKILL_SHIP`
line deleted from the copy. The mocks themselves take no edit.

## 3. The health warning (R9, R10, D-1 A, T4 and T5)

In `cmd_health` (`bin/kit-info:561`), after the adapter checks (`:571-580`):
```
  # Claude Code's bundled skills take these names in interactive sessions (R9): one list, here.
  for e in "${KA_KEYS[@]}"; do
    k=${e%%|*}; [[ $k == SKILL_* ]] || continue
    v=$(ka_get "$k"); [[ -n "$v" ]] || continue
    d=${e#*|*|}; d=${d%|*}                         # the KA_KEYS default, as tests/test-migration.sh splits it
    p=""; [[ $v == ship ]] && p=", and it pushes"
    case " $KI_CC_SKILLS " in *" $v "*) hline WARN skill-name "$k=$v: Claude Code's own /$v takes this name in interactive sessions$p; set another name, or delete the override for the default ($d)" ;; esac
  done
```
- `KI_CC_SKILLS="ship ship-local steward"`, defined once at the top of `bin/kit-info` (R10's one place).
- An empty value is skipped first (it would match `*" "*`).
- The message names the default from the KA_KEYS entry (there's no `ka_default`; `ka_source` only says where a value
  came from), so it says `overstreet` for `SKILL_SHIP` and `kit-status` for `SKILL_STATUS`.
- Every `SKILL_*` key is checked, so a key added later is covered. `AGENT_*` keys aren't: subagent names don't clash
  with skills.
- ", and it pushes" is added only for `ship`, the one built-in known to push.

Health's output with the mock kits is unchanged (neither value is on the list), so
`tests/test-kit-info-tidy-health.sh`'s "no change to the rest of health's output" and every other health test hold.

## 4. Docs and migration (R11 to R13, T1 and T6)

MIGRATION.md, "New adapter keys", after the `SKILL_STATUS` row:
```
| `SKILL_SHIP` (changed in 0.7.0) | `overstreet` | core | delete an override that sets `ship`: Claude Code's own `/ship` takes that name, and it pushes (see "Renamed commands") |
```
"Renamed commands", the row becomes:
```
| `SKILL_SHIP` | `overstreet` | `ship` until 0.7.0 (often kit-prefixed before 0.3.0, e.g. `/<prefix>-ship`) |
```
ADAPTER.md: the `SKILL_*` row (`:53`) default becomes `spec`, `overstreet`, `verify`, `onboard`; the
`HANDOFF_TEMPLATE` (`:236`) and `SPECS_TRACKED` (`:262`) rows say "the `SKILL_SHIP` skill" for "/ship"; so does
`lib/adapter.sh:67`'s description (tried on the scratch copy: no test pins it). README.md:18 gains "(installed as
`/overstreet` unless the kit's `SKILL_SHIP` says otherwise)".

release-notes.md (T6) carries R13's text for S4's CHANGELOG and MIGRATION "0.6.2 to 0.7.0" section.

## State machine

None: a default and a warning. The one sequence that matters is an upgrade: a kit on 0.6.2 with no override syncs
0.7.0, reinstalls, and its `/ship` file is pruned while `/overstreet` is placed (section 2). A kit that overrides
`SKILL_SHIP=ship` keeps the clash; health warns until the override goes (section 3). A kit that overrides
`SKILL_SHIP=overstreet` (the web kit's stopgap) sees no change; deleting the override is tidiness, not a fix.

## Authorization

Nothing new. `kit-info health` and `kit-info get` read only. The installer and the locked fixture are the user's to run
and edit.

## Failure modes

- A user with muscle memory types `/ship`: in an interactive session that runs Claude Code's built-in, as it does
  today. The rename can't stop that; the release notes and MIGRATION say it plainly, and kit-status stops suggesting it.
- Claude Code later bundles a skill named `overstreet`: unlikely (a trail name; the triage found none), and health's
  list would gain it in a patch.
- The list in `KI_CC_SKILLS` goes stale as Claude Code adds bundled skills: health under-warns, never over-warns. It
  WARNs only, so a stale list can't break anything.

## Security and privacy

The change removes a path where following kit-status's own advice pushes and opens a PR. No secrets, data or network.

## Production actions

None. The user's steps after 0.7.0 syncs into a kit are in release-notes.md (R13): reinstall, and delete a
`SKILL_SHIP` override that sets `ship` or `overstreet`.

## Formal model

None: no concurrency or state.
