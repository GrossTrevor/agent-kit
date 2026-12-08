# core-0-7-0-overstreet: plan

IB-7 (`/overstreet` as the default ship skill), for Moab campaign core-0-7-0's stage S2b. Campaign D-11 A (the user,
2026-12-08) runs S2b tonight, Tuesday 2026-12-08, a night ahead of D-8 B's Wednesday, with the plan, T1 and prep done
at this check-in. Inputs: requirements.md (R1-R16, milestones M1 and M2), design.md (§1-§4, Failure modes), tasks.md
(T1-T6), decisions.md (D-1 A, D-2 A, both decided), campaign.md (S2b's exit criteria, Scope limits) and campaign
decisions D-7 A, D-8 B and D-11 A. The code was read on main at `4117713`, which is also where the stage branch
`ship/core-0-7-0-s2b-core-0-7-0-overstreet` points.

## Open questions

None. D-1 (the health warning) and D-2 (milestone dates) are decided, and the spec states a default for everything
else it leaves open. No brief was filed.

## Needs attention

1. **T1 is attended: the lead and the user land it at today's check-in, on the stage branch, before prep.** It is in
   the Task index so kit-status counts it and M1 can be met, but the night must not run it. Two commits on
   `ship/core-0-7-0-s2b-core-0-7-0-overstreet` (design §1): first the user's locked edit to
   `tests/fixtures/kit-info-defaults.tsv:17` (`SKILL_SHIP	ship` to `SKILL_SHIP	overstreet`), committed by the user
   as `test(T1): …`; then the default, MIGRATION.md's two rows and ADAPTER.md's `SKILL_*` row, as `feat(T1): …`. Once
   T1's verify passes there, the lead records it done after `kit-status sync`, with
   `kit-status set core-0-7-0-overstreet task T1 done --branch ship/core-0-7-0-s2b-core-0-7-0-overstreet`.
   Hawthorne's init then leaves T1 out of the run (it keeps only tasks whose state isn't done,
   `lib/hawthorne/run.sh:423-426`) and drops T1 from T2, T3, T5 and T6's deps. `hw_unmerged_done` accepts it, since
   that branch is the run's own ship branch. If T1 isn't done by prep, S2b doesn't start: every other task's
   `agent-verify fast` would fail on `tests/test-kit-info.sh` without the fixture edit, or on the default without it
   (requirements.md, "Decided in this spec").
2. **tasks.md's T4 is folded into T5, as every plan here has done.** The user has given the same answer each time:
   core-install D-2, core-verify D-2, capability-slots D-2, core-config-trust D-1 A, and the core-0-6-1, core-0-6-2,
   core-0-7-0-status and core-0-7-0-tidy plans. T4's test fails until T5 lands (tasks.md T4), so merged on its own it
   would turn `agent-verify fast` red on the stage branch (`tests/run.sh` runs every `tests/test-*.sh`). The
   test-writer writes T4's file and commits `test(T5): …`; the implementer commits `feat(T5): …`. T2 and T3 stay
   their own rows: they pin what T1 already gives and pass on their first run (tasks.md, "Order"), so they are
   test-only tasks with no implementer step. The Task index has 5 rows for tasks.md's 6 boxes. kit-status matches boxes
   by id, so a ticked T4 box shows in the "ticked box matches no plan task" note. The index has no `tasks.md` column,
   to stay within the five columns the installed `sync` reads.
3. **Milestone dates stay as D-2 A set them (M1 2026-12-09, M2 2026-12-10).** D-11 A moves the night a day earlier,
   so both should land a day early. D-2's brief named this case ("running S2b tonight … would move both a day
   earlier"). Early isn't late, so kit-status won't flag it, and the dates aren't the planner's to change. If the user
   wants them to match, it is an edit to requirements.md's table and a `kit-status sync`, at the check-in.
4. **The night's estimate is about 4.5 to 6 h.** A guess from the tidy plan's figures (S1c's run file: an M task
   about 44 minutes with `agent-verify fast` at about 15), not this spec's history. T2, T3, T5 and T6 are all M: about
   3 h. The finish (the review with the Codex second opinion, one fix round, evidence) adds 1.5 to 3 h. That leaves
   room in the campaign's 10 h night.
5. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`agent-verify e2e`, `npx playwright
   test`), for UI journeys and HTTP endpoints. This spec changes a default, a health line and docs in a set of
   command-line tools, so it has no UI journey or HTTP endpoint for that slot. Each new test drives `$CORE/bin/kit-info`,
   `$CORE/bin/kit-status` or `tools/kit-install.sh` end to end on scratch copies of both mocks, under `tests/lib.sh`'s
   throwaway `HOME`.
6. **No row needs the +1 review.** None touches a guard, a hook or the installer's source (R16). T3 runs the
   installer under a scratch `HOME` but changes none of it. If a task finds it must touch `hooks/`, `lib/install/`,
   `tools/`, `lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/`, `skills/` or `agents/`, it stops and parks.
7. **The run's guard reads every Bash command line** (CLAUDE.local.md). Health's skip-verify flag is also the name of
   git's hook-skipping flag, so T5's test assembles it as `tests/test-kit-info-tidy-review-fixes.sh:25` does, and no
   Bash call spells it. `claude` in command position is refused too: a test that needs a `claude` stub writes it from
   inside the test file. Start `agent-verify fast` (about 15 minutes) and `full` with `run_in_background` and wait for
   the notification, foreground subagents only.

## Locked-file pre-scan (campaign D-7 A)

Each task's owned files were checked against `git ls-files tests/` at `4117713` (331 files; `PROTECTED_TESTS` in
`.kit/verify.env` is `tests/test-*.sh tests/lib.sh tests/run.sh tests/stub-claude.sh`, and the campaign locks the
rest of `tests/` too) and against the 28 sums in `tests/fixtures/render-0.4.0.sha256`, which pin `agents/*.md` and
`skills/*/SKILL.md` for the web and workspace mocks. Also checked: the guards and hooks (`hooks/`,
`lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/policy.sh`), the installer (`tools/`, `lib/install/`) and
the mocks.

**Result: one locked file is owned, by T1 only: `tests/fixtures/kit-info-defaults.tsv` (line 17), the user's edit at
today's check-in.** No task owns a locked test, `tests/fixtures/render-0.4.0.sha256`, a pinned source, a guard, a
hook or the installer. No render sum moves: both mocks set their own `SKILL_SHIP` (`mw-ship`, `ws-ship`).
- T1: `tests/fixtures/kit-info-defaults.tsv` (tracked, locked: the user's edit), `lib/adapter.sh`, `MIGRATION.md`,
  `ADAPTER.md` (none locked or pinned).
- T2: `tests/test-skill-ship-default.sh`. New: not in `git ls-files tests/`.
- T3: `tests/test-install-skill-rename.sh`. New. It sources `tests/install-fixtures.sh` as it is and doesn't own it.
- T5: `tests/test-kit-info-skill-names.sh` (new), `bin/kit-info` (not a guard, hook or pinned source; S1 and S2
  edited it).
- T6: `ADAPTER.md`, `lib/adapter.sh`, `README.md`, `docs/specs/core-0-7-0-overstreet/release-notes.md` (new).
- Each new test file is locked once its `test(Tn)` commit lands. A wrong test gets a new file, never an edit or a
  `git reset`. `tests/fixtures/keys-0.2.3.tsv` keeps `ship` (R14); nobody owns it.

## Settled by the spec, the code or this plan (noted so nobody asks again)

- *Render paths are absolute.* `kit-info render` takes the template's path; `render skills/ship/SKILL.md` from a
  scratch directory is a usage error. T2 renders `$CORE/skills/ship/SKILL.md`, `$CORE/skills/decide/SKILL.md` and
  `$CORE/skills/hawthorne/SKILL.md`. Tried on a web-mock copy set to `overstreet` (2026-12-08): the ship render names
  it twice, decide once and hawthorne twice, and none has `/ship ` or ``/ship` `` in it.
- *A no-override kit is a copy with its `SKILL_SHIP` line deleted* (design §2). The mocks take no edit.
- *`bin/kit-info`'s help range stays `3,37`* (`bin/kit-info:1010`, AGENTS.md). T5 defines `KI_CC_SKILLS` after the
  header comment, next to `KI_LIBS` (`:47`), never inside lines 3-37, and changes no help text. It adds its loop's
  names to `cmd_health`'s `local` line. If it uses `ka_val` (no subshell), it initialises the variable first:
  shellcheck 0.11 flags SC2154 after `printf -v`.
- *Health output with no listed name is byte-identical* (R10). `tests/test-kit-health-precommit.sh` compares
  health's whole output on both mocks with a pinned copy, so T5 prints nothing for a value not on the list, and no
  PASS line.
- *`lib/adapter.sh:67`'s description and ADAPTER.md's `:236` and `:262`* aren't pinned by any test (design §4, tried
  on a scratch copy). T6 rewords them and runs `tests/test-kit-hooks-keys.sh` and `tests/test-migration.sh` to be sure.
- *The internals keep "ship"* (R5): `skills/ship/`, `BRANCH_PREFIX` `ship/`, `--ship`, `.ship`, Moab's branch names
  and `{{SHIP}}`. Nobody renames them.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 on `bin/*`, `lib/*.sh`, `lib/*/*.sh`, `hooks/*.sh`, `tests/*.sh`,
  `tools/*.sh` and the mocks' scripts.
- **Verify lines.** Each `- verify:` is the first bullet under its `### Tn` heading, as one backticked command
  (`hw_plan_verifies`, `lib/hawthorne/run.sh:315`). They are tasks.md's, with `tests/test-kit-info.sh` and
  `tests/test-migration.sh` (tasks.md, "Every task") and `agent-verify fast` added, as the tidy plan's are. T1's is
  tasks.md's as written: it runs attended, and the lead's prep runs the full check on the stage branch after it.
- **Shared-file chains** (tasks.md "Order"): `lib/adapter.sh` and `ADAPTER.md` T1 → T6; `MIGRATION.md` T1 only;
  `bin/kit-info` T5 only; `README.md` T6 only.
- **Parallel waves**, with owned files disjoint within each wave. A Hawthorne run takes them one at a time,
  foreground only, so the waves show only what may overlap (a test-writer ahead of its turn):
  - wave 0 (attended, at the check-in): T1;
  - wave 1: T2, T3, T5;
  - wave 2: T6.
- **Rules for every task** (tasks.md "Every task", R15, AGENTS.md Traps):
  - A new test file is mode 100755 (`git ls-files -s`), `shellcheck -x -S style` clean from the repo root (0.11),
    passes `bash tests/test-clean.sh` (no run of twelve digits; `@example.com` only), and needs no git history.
  - Tests source `tests/lib.sh`, call the core by path (`$CORE/bin/…`), run under its scratch `HOME`, and cover both
    mocks (`tests/mocks/web`, `tests/mocks/workspace`) copied to `$WORK`.
  - Capture first, then grep (`pipefail`). Never `while … done < <(cmd)` where an empty result would read as "fine".
  - One git command per Bash call. Commit named paths only, never `-A` or `.`. Synthetic data only.
  - Commit subjects `test(Tn): …`, `feat(Tn): …` or `docs(Tn): …`, as `kit-status --check` reads them.

## Tasks

### T1: The default flips to overstreet (attended, at the check-in)
- verify: `bash tests/test-kit-info.sh && bash tests/test-migration.sh && bash tests/test-steps-docs.sh && bash tests/test-kit-hooks-keys.sh`
- attended: done by the lead and the user at the 2026-12-08 check-in on `ship/core-0-7-0-s2b-core-0-7-0-overstreet`,
  before prep, and recorded done (Needs attention 1). The overnight run treats it as done and never starts it.
- goal: with no override, `kit-info get SKILL_SHIP` prints `overstreet`, and MIGRATION.md and ADAPTER.md say so
- requirements: R1, R3 and R4 (through the key, no code change), R11, R12 (ADAPTER.md's `SKILL_*` row), R14
- size: S (about 6 changed lines)
- milestones: M1, M2
- owns:
  - `tests/fixtures/kit-info-defaults.tsv` (line 17 only; the user's locked edit, its own commit, `test(T1): …`)
  - `lib/adapter.sh` (`:33`, the default)
  - `MIGRATION.md` (the new "New adapter keys" row after `SKILL_STATUS`, and the "Renamed commands" row at `:161`,
    as design §4 words them)
  - `ADAPTER.md` (`:53`, the `SKILL_*` row's defaults)
- locked tests to run before committing: the four in its verify, plus `tests/test-release-files.sh` (design §1 says
  it passes with both commits)
- deps: none
- risk: medium. It changes what every kit without an override installs and what kit-status tells its users to type,
  and it needs the user's locked edit in the same sitting. Both halves were measured together on a scratch copy of
  main (design §1).

### T2: Tests for the default's reach (tasks.md T2)
- verify: `bash tests/test-skill-ship-default.sh && bash tests/test-kit-info.sh && bash tests/test-migration.sh && agent-verify fast`
- goal: pin R1 to R6 on both mocks: the default, the renders, kit-status's next actions, the mocks' own names, and
  what keeps "ship"
- requirements: R1, R2, R3, R4, R5, R6
- size: M (one new test file, about 140 lines)
- milestones: M2
- owns (test-writer only; it passes on its first run, since T1 gives the behaviour):
  - `tests/test-skill-ship-default.sh` (new), with tasks.md T2's cases:
    - on each mock copy with no override: `kit-info get SKILL_SHIP` is `overstreet`; the renders of
      `$CORE/skills/ship/SKILL.md` have `name: overstreet` and `# /overstreet <spec slug>`; the decide and hawthorne
      renders say `/overstreet` and never `/ship ` or ``/ship` ``;
    - a scratch spec walked through `kit-status set <slug> phase approved`, then planned, then verified, gives
      `/overstreet <slug>` in `kit-status <slug>` and `--line`, and never `/ship ` (R4);
    - on each mock as it is: the same commands give `mw-ship` and `ws-ship` (R2);
    - R5: `kit-info get BRANCH_PREFIX` is `ship/` with no override; `bin/hawthorne --help` still lists `--ship`;
      `tests/fixtures/render-0.4.0.sha256` still lists `web/skills/ship/SKILL.md` and
      `workspace/skills/ship/SKILL.md`;
    - R6: no rendered or listed skill is named `ship` for a no-override kit.
- locked tests to run before committing: `tests/test-kit-info.sh`, `tests/test-migration.sh`,
  `tests/test-pipeline-isolation.sh` (the render sums), `tests/test-clean.sh`
- deps: T1
- risk: low. Test only, on scratch copies. Its kit-status walk writes only under the scratch spec's own
  `.agent/status/`.

### T3: Tests for install (tasks.md T3)
- verify: `bash tests/test-install-skill-rename.sh && bash tests/test-kit-info.sh && bash tests/test-migration.sh && agent-verify fast`
- goal: pin R6 to R8: a no-override install places `skills/overstreet/` and no `skills/ship/`; an upgrade from the
  old default prunes `skills/ship/SKILL.md`, or keeps it when the user edited it
- requirements: R6, R7, R8
- size: M (one new test file, about 130 lines)
- milestones: M2
- owns (test-writer only; it passes on its first run, since the installer already prunes):
  - `tests/test-install-skill-rename.sh` (new), run like `tests/test-install.sh` (`tests/install-fixtures.sh`'s
    scratch kit and stubs first on PATH, under `tests/lib.sh`'s throwaway `HOME`; never a real install), on both
    mocks:
    - a no-override kit copy installs `~/.claude/skills/overstreet/SKILL.md` and no `~/.claude/skills/ship/`;
    - upgrade: install once with `SKILL_SHIP=ship` appended to the copy, then again without it:
      `skills/ship/SKILL.md` is gone and listed under "Pruned (no longer installed):", and `skills/overstreet/` is
      placed;
    - edited: the same, after editing the installed `skills/ship/SKILL.md`: it is kept and listed under "Kept (edited
      files it didn't overwrite):".
- locked tests to run before committing: `tests/test-install.sh`, `tests/test-install-mocks.sh`,
  `tests/test-clean.sh`
- deps: T1
- risk: medium. It drives the real installer (`tools/kit-install.sh`, `lib/install/place.sh`'s `ki_prune`), so it
  must stay inside the scratch `HOME`. It changes no installer source (R16).

### T5: The health warning on built-in skill names (tasks.md T4 + T5)
- verify: `bash tests/test-kit-info-skill-names.sh && bash tests/test-kit-info.sh && bash tests/test-kit-info-tidy-health.sh && bash tests/test-migration.sh && agent-verify fast`
- goal: `kit-info health` prints one `WARN skill-name` line per `SKILL_*` key whose value is `ship`, `ship-local` or
  `steward`, never FAILs on it, and is otherwise unchanged
- requirements: R9, R10, D-1 A
- size: M (test about 130 lines, code about 12)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T4, committed `test(T5): …`): `tests/test-kit-info-skill-names.sh` (new). Health
    runs with its skip-verify flag, assembled in the test as `tests/test-kit-info-tidy-review-fixes.sh:25` does. On
    each mock copy:
    - `SKILL_SHIP=ship` gives exactly `WARN skill-name SKILL_SHIP=ship: Claude Code's own /ship takes this name in
      interactive sessions, and it pushes; set another name, or delete the override for the default (overstreet)`;
    - `SKILL_SPEC=steward` gives a `WARN skill-name SKILL_SPEC=steward` line without "it pushes", naming `(spec)`;
    - `SKILL_SHIP=ship-local` warns;
    - `SKILL_SHIP=mw-ship`, `shipping`, `my-ship`, and the copies as they are, give no `skill-name` line, and health's
      output is otherwise byte-identical to the run with no override;
    - no `skill-name` line makes the exit 1 or prints FAIL.
    It fails until the implementer's commit.
  - code (implementer, tasks.md T5, committed `feat(T5): …`): `bin/kit-info`: `KI_CC_SKILLS="ship ship-local
    steward"` defined once after the header comment, and design §3's loop in `cmd_health` after the adapter checks
    (`:571-580`), skipping an empty value first.
- locked tests to run before committing: `tests/test-kit-info*.sh`, `tests/test-kit-health-precommit.sh`,
  `tests/test-kit-hooks-health.sh`, `tests/test-contract.sh`, `tests/test-clean.sh`
- deps: T1
- risk: medium. Health runs in every kit and in `moab preflight`, and a locked test compares its whole output with a
  pinned copy. The warning never fails, and neither mock's value is on the list.

### T6: Docs and release notes (tasks.md T6)
- verify: `agent-verify full`
- goal: ADAPTER.md, `lib/adapter.sh` and README.md name the skill by its key or as `/overstreet`, and
  `release-notes.md` holds R13's text for S4
- requirements: R12, R13
- size: M (release notes about 60 lines, four doc lines)
- milestones: M2
- owns (docs only; no test-writer, the reviewer checks it):
  - `ADAPTER.md` (`:236` `HANDOFF_TEMPLATE` and `:262` `SPECS_TRACKED`: "the `SKILL_SHIP` skill" for "/ship")
  - `lib/adapter.sh` (`:67`, `HANDOFF_TEMPLATE`'s description, the same wording)
  - `README.md` (`:18`, "(installed as `/overstreet` unless the kit's `SKILL_SHIP` says otherwise)")
  - `docs/specs/core-0-7-0-overstreet/release-notes.md` (new), in core-0-7-0-tidy's layout: `## CHANGELOG lines`
    (the new default; the health warning), the MIGRATION text (that `/ship` is now Claude Code's command and it
    pushes; delete a `SKILL_SHIP=ship` or `SKILL_SHIP=overstreet` override, then reinstall), `## Test files` (T2's,
    T3's and T5's), `## The user's locked edits` (`tests/fixtures/kit-info-defaults.tsv:17`, at the 2026-12-08
    check-in), `## The user's steps` (the web kit drops its override; the profiteer kit's project `ship` skill is
    renamed; the supersession of the web kit's D-18 for `/ship` is filed in its log), `## Known limits` (design,
    Failure modes: muscle memory, a stale `KI_CC_SKILLS`). No `## Unreleased` heading
    (`tests/test-release-files.sh`).
- locked tests to run before committing: `tests/test-migration.sh`, `tests/test-release-files.sh`,
  `tests/test-kit-hooks-keys.sh`, `tests/test-steps-docs.sh`, `tests/test-kit-info.sh`, `tests/test-clean.sh`
- deps: T1 (`ADAPTER.md`, `lib/adapter.sh`), T2, T3, T5 (the notes name their test files and the warning, and the
  full run covers them)
- risk: low. Docs and one description string. `agent-verify full` runs in the background (about 15 minutes or
  more) on a worktree that holds every merged task, and the lead runs `full` again on the stage branch at the finish.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M1,M2 | ATTENDED at the 2026-12-08 check-in: SKILL_SHIP defaults to overstreet, the user's fixture edit, MIGRATION and ADAPTER rows |
| T2 | M | T1 | M2 | Tests for the default's reach: renders, kit-status next actions, mocks' names, ship internals |
| T3 | M | T1 | M2 | Tests for install: overstreet placed, old ship skill pruned or kept when edited |
| T5 | M | T1 | M2 | kit-info health WARN skill-name on built-in skill names (tests T4 + code) |
| T6 | M | T1,T2,T3,T5 | M2 | ADAPTER, adapter.sh and README wording; release-notes.md; agent-verify full |

Points (S=1, M=2, L=4): 9, of which 8 are overnight. Critical path: T1 → T5 → T6 (T2 and T3 are as long), 5 points.

## DAG

```mermaid
graph TD
  T1[T1 default flip, ATTENDED at check-in] --> T2[T2 default tests]
  T1 --> T3[T3 install tests]
  T1 --> T5[T5 health warning, tests T4]
  T1 --> T6[T6 docs and release notes, full]
  T2 --> T6
  T3 --> T6
  T5 --> T6
```
